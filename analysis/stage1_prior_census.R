#!/usr/bin/env Rscript
# ===========================================================================
# analysis/stage1_prior_census.R  (patch 0176)
#
# How much of the prior Stage 1 hands to Stage 2 is noise, and does another
# way of running Stage 1 carry less?
#
# Every product's gammas are shrunk toward one number from Stage 1: the median
# ln omega of the product's clean cells whose omega is an estimate. Stage 1
# squares annual unit-value changes without a trim, and in BACI most of what
# that square holds is error that is gone the next year. At known truth, error
# of BACI's kind makes the prior rank products badly, and
# --stage1-moment-window 3 improves it on average, not in every world
# (docs/results/known_truth_product_ranking.md). There is no truth on BACI,
# but there are two hundred importers: split them at random in two halves, take
# each product's prior from each half, and the correlation of the two across
# products says how much of the prior is a property of the product. With r the
# mean over many splits, the whole prior's reliability is 2r / (1 + r), and its
# square root is the prior's correlation with its noise-free value. Averaged
# over the known-truth worlds that root is close to the correlation with the
# truth (same record).
#
# READING (fixed in patch 0176, before any number for another Stage 1 on
# BACI): on the products both tables have, a Stage 1 ADVANCES if its prior's
# reliability is higher than the published one's and the 95% interval of the
# gain, products resampled, lies above 0; FALLS BACK if the interval lies
# below 0; otherwise NO CLEAR DIFFERENCE. Both are read on the same splits.
#
# Usage (repo root; a few minutes, once the other Stage-1 table exists):
#   Rscript analysis/stage1_prior_census.R --arm FILE_OR_RUN_DIR
#       [--base data/derived/stage1/baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds]
#       [--min-cells 10] [--splits 200] [--boot 1999] [--label window]
#       [--md docs/results/stage1_prior_census.md] [--json results/stage1_prior_census.json]
# The other table: scripts/run_estimation.R --stage 1 --data BACI --out-dir DIR
#   --product-sample 0.3 --product-seed 20260926 --stage1-moment-window 3   (~30-45 min at 10 cores from a raw cache)
# A sample of 0.3 (372 products), not 0.1: at the published prior's reliability
# a gain of 0.06 is found half of the time with 124 products and nearly always
# with 372 (simulated, 24 draws each).
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

#' The cells that supply the Stage-2a prior, as scripts/run_estimation.R picks them, and what the clean set looks like.
#' @param clean_fun stage2_sigma_clean() (R/iteration_helpers.R).
s1p_cells <- function(stage1, clean_fun) {
  z <- clean_fun(as.data.table(stage1), edge_rule = "fallback", pole_rule = "fallback", pole_c = 1)$clean
  list(cells = z[!is.na(gamma) & gamma > 0 & adjust != 5L & !(omega_floored %in% TRUE) & !(omega_capped %in% TRUE), .(importer = as.character(importer), good = as.character(good), x = log(gamma))],
       ok = sum(stage1$status %in% "ok"), clean = nrow(z), fallback = stats::median(z$sigma))
}

#' Each product's prior from two random halves of the importers, `splits` times.
#' @param cells s1p_cells()$cells; @param goods the products, in order; @param importers all importers, so that two tables
#'   can be read on the same splits. @return list(a, b): matrices goods x splits; NA where a half has fewer than `min_half` cells.
s1p_halves <- function(cells, goods, importers, splits = 200L, min_half = 3L, seed = 20261223L) {
  set.seed(seed); n <- length(importers); a <- b <- matrix(NA_real_, length(goods), splits)
  d <- cells[good %in% goods]; gi <- match(d$good, goods); ii <- match(d$importer, importers)
  med <- function(k) { z <- data.table(g = gi[k], x = d$x[k])[, .(m = if (.N >= min_half) stats::median(x) else NA_real_), by = g]; o <- rep(NA_real_, length(goods)); o[z$g] <- z$m; o }
  for (s in seq_len(splits)) { h <- logical(n); h[sample.int(n, n %/% 2L)] <- TRUE; k <- h[ii]; a[, s] <- med(k); b[, s] <- med(!k) }
  list(a = a, b = b)
}

#' Mean over splits of the halves' correlation, and the reliability of the whole prior (Spearman-Brown).
#' @param w weights on the products (a bootstrap draw's counts), one column per draw.
s1p_reliability <- function(h, w = matrix(1, nrow(h$a), 1L)) {
  r <- vapply(seq_len(ncol(h$a)), function(s) { x <- h$a[, s]; y <- h$b[, s]; k <- is.finite(x) & is.finite(y); W <- w[k, , drop = FALSE]; x <- x[k]; y <- y[k]
    n <- colSums(W); mx <- colSums(W * x) / n; my <- colSums(W * y) / n
    (colSums(W * (x * y)) / n - mx * my) / sqrt((colSums(W * x^2) / n - mx^2) * (colSums(W * y^2) / n - my^2)) }, numeric(ncol(w)))
  r <- if (is.matrix(r)) rowMeans(r, na.rm = TRUE) else mean(r, na.rm = TRUE)
  list(half = r, whole = 2 * r / (1 + r))
}

#' Two Stage-1 tables on the products both have. @param base,arm s1p_cells().
s1p_compare <- function(base, arm, min_cells = 10L, splits = 200L, boot = 1999L, seed = 20261223L) {
  n <- merge(base$cells[, .(nb = .N), by = good], arm$cells[, .(na = .N), by = good], by = "good")[nb >= min_cells & na >= min_cells]; goods <- n$good
  if (length(goods) < 10L) stop("fewer than ten products with ", min_cells, " supplying cells in both tables")
  imp <- sort(union(base$cells$importer, arm$cells$importer)); hb <- s1p_halves(base$cells, goods, imp, splits, seed = seed); ha <- s1p_halves(arm$cells, goods, imp, splits, seed = seed)
  set.seed(seed); W <- stats::rmultinom(boot, length(goods), rep(1, length(goods))); rb <- s1p_reliability(hb); ra <- s1p_reliability(ha)
  B <- s1p_reliability(ha, W)$whole - s1p_reliability(hb, W)$whole; ci <- unname(stats::quantile(B, c(0.025, 0.975), na.rm = TRUE))
  prior <- function(z) z$cells[good %in% goods, .(x = stats::median(x)), keyby = good]$x
  list(products = length(goods), cells = c(base = stats::median(n$nb), arm = stats::median(n$na)), half = c(base = rb$half, arm = ra$half), reliability = c(base = rb$whole, arm = ra$whole),
       gain = ra$whole - rb$whole, ci = ci, reading = if (ci[1] > 0) "ADVANCES" else if (ci[2] < 0) "FALLS BACK" else "NO CLEAR DIFFERENCE",
       r_between = stats::cor(prior(base), prior(arm)), level_shift = stats::median(prior(arm) - prior(base)))
}

s1p_md <- function(z, info, meta) {
  f <- function(x, d = 2) formatC(x, digits = d, format = "f"); fs <- function(x, d = 2) sprintf(paste0("%+.", d, "f"), x); n <- function(x) format(x, big.mark = ",")
  row <- function(k, lab) sprintf("| %s | %s | %.0f%% | %s | %s | %s | %s | %s |", lab, n(info[[k]]$ok), 100 * info[[k]]$clean / info[[k]]$ok, f(info[[k]]$fallback), format(z$cells[[k]]), f(z$half[[k]]), f(z$reliability[[k]]), f(sqrt(max(0, z$reliability[[k]]))))
  c("# The Stage-1 prior by product: how much of it is noise (patch 0176)", "",
    sprintf("%d products with at least %d supplying cells in both tables; %d random halves of the importers; published table `%s`; rev %s, %s. Definitions and the reading: the header of `analysis/stage1_prior_census.R`.", z$products, meta$min_cells, meta$splits, meta$base, meta$git_rev, meta$timestamp), "",
    "| Stage 1 | cells with an estimate | clean | fallback sigma | cells per product that supply the prior | r between halves of the importers | reliability of the whole prior | its root |", "|---|---|---|---|---|---|---|---|", row("base", "published"), row("arm", meta$label), "",
    sprintf("**`%s` against the published Stage 1: %s.** Reliability changes by %s [%s, %s], products resampled. The two priors correlate at %s across products, and the level of ln omega moves by %s at the median.", meta$label, z$reading, fs(z$gain, 3), fs(z$ci[1], 3), fs(z$ci[2], 3), f(z$r_between), fs(z$level_shift)), "",
    "The root is the prior's correlation with its noise-free value. That value need not be the truth: what error adds to every cell of a product alike agrees between the halves too. The cell counts are over the products of each table that both hold.")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  arm_path <- get_arg("--arm"); if (is.null(arm_path)) stop("usage: Rscript analysis/stage1_prior_census.R --arm FILE_OR_RUN_DIR [--base FILE] [--min-cells 10] [--splits 200]")
  base_path <- get_arg("--base", file.path(root, "data/derived/stage1/baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds"))
  tab <- function(p) { if (dir.exists(p)) { f <- list.files(p, pattern = "_country_hs4_feenstra_sigma\\.rds$", full.names = TRUE); if (length(f) != 1L) stop("expected one Stage-1 table in ", p); p <- f }
                       if (!file.exists(p)) stop("no Stage-1 table at ", p); x <- as.data.table(readRDS(p)); x[, good := as.character(good)][] }
  min_cells <- as.integer(get_arg("--min-cells", "10")); splits <- as.integer(get_arg("--splits", "200")); boot <- as.integer(get_arg("--boot", "1999"))
  md <- get_arg("--md", file.path(root, "docs/results/stage1_prior_census.md")); js <- get_arg("--json", file.path(root, "results/stage1_prior_census.json"))
  h <- new.env(); for (f in c("R/utils_general.R", "R/iteration_helpers.R")) sys.source(file.path(root, f), envir = h)
  b <- tab(base_path); a <- tab(arm_path); g <- intersect(unique(b$good), unique(a$good)); if (!length(g)) stop("the two tables share no product")
  info <- list(base = s1p_cells(b[good %in% g], h$stage2_sigma_clean), arm = s1p_cells(a[good %in% g], h$stage2_sigma_clean))
  z <- s1p_compare(info$base, info$arm, min_cells, splits, boot)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "analysis/stage1_prior_census.R", base = basename(base_path), label = get_arg("--label", "window"), min_cells = min_cells, splits = splits, boot = boot, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(md, js)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, result = lapply(z, function(x) if (is.null(names(x))) x else as.list(x)), tables = lapply(info, function(x) x[c("ok", "clean", "fallback")])), js, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  writeLines(enc2utf8(s1p_md(z, info, meta)), md, useBytes = TRUE)
  cat(sprintf("%s against the published Stage 1: %s | reliability %.2f against %.2f, gain %+.3f [%+.3f, %+.3f], %d products -> %s\n", meta$label, z$reading, z$reliability[["arm"]], z$reliability[["base"]], z$gain, z$ci[1], z$ci[2], z$products, md))
}
