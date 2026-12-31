#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_release.R  (patch 0182)
#
# What the released configuration recovers when the truth is known.
#
# The pipeline runs as a release does -- scripts/run_estimation.R under its
# defaults, sigma's update, the refreshes to their stop rule, one sigma per
# product at the end -- on synthetic panels built to the estimator's own
# assumptions: 36 products, 45 importers, 1995-2024, products, importers and
# exporters that differ in gamma (s.d. of ln gamma 0.7, 0.5, 0.35) and products
# that differ in sigma (0.3 on ln(sigma - 1)). Each panel comes twice: with the
# one-off errors in its quantities that BACI's unit values show
# (validation/synthetic_baci.R add_one_off_error()) and without them.
#
# One setting is not the release's. The ridge weight depends on how noisy the
# data are, so the same lambda weighs differently here and on BACI. The release
# took the lambda that leaves the ridge the weight it had in v0.15.0 (0.017 for
# 0.1); on these panels that is 0.04 for 0.1, and 0.04 and 0.02 are used
# (validation/known_truth_sigma_target.R).
#
# Read at the three levels the README speaks of: between products (their median
# gamma and opt_tariff, their sigma), between the importers of a product, and
# between the exporters of a cell. The `published` runs of
# known_truth_sigma_target.R (v0.15.0's moments and ridge) stand beside them.
# Nothing is decided here; the rules that chose the configuration are in the
# records named in docs/methodology/stage2_country.md.
#
# Usage (repo root; local, no EC2; ~15 min a run on one core, seconds to read):
#   Rscript validation/known_truth_release.R --out DIR [--run] [--seeds 20261021,20261022,20261023]
#       [--errors baci,none] [--ncores 1] [--json results/known_truth_release.json] [--md docs/results/known_truth_release.md]
# DIR is known_truth_sigma_target.R's, whose worlds it uses (--run makes missing ones).
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KTL_FLAGS <- c("--shrinkage-lambda", "0.04", "--stage2a-lambda", "0.02")   # everything else: the defaults

#' The panel of a seed without the errors, beside ktt_world()'s: the same truth. @param t known_truth_sigma_target.R.
ktl_clean_world <- function(out, seed, t, h, kt) {
  w <- sub("_baci$", "_none", t$ktt_world_dir(out, seed)); if (file.exists(file.path(w, "truth.rds"))) return(w)
  truth <- kt$make_synthetic_baci_dir(file.path(w, "BACI_HS92_V202601"), countries = h$KTP_COUNTRIES[seq_len(t$KTT_IMPORTERS)], seed = seed, shock_scale = 3, p_trade = 10.5 / (t$KTT_IMPORTERS - 1),
                                      good_sd = 0.7, importer_sd = 0.5, within_sd = 0.35, lines = h$ktp_lines(), sigma_good_sd = t$KTT_SIGMA_GOOD_SD)
  saveRDS(truth, file.path(w, "truth.rds")); w
}

#' (patch 0210) The median product's gamma and sigma in a run, and the true ones on the same products.
ktl_medians <- function(products, tab, truth) {
  x <- as.data.table(tab); if ("trim_reason" %in% names(x)) x <- x[is.na(trim_reason)]; by_good <- function(d, v) d[, .(v = stats::median(get(v))), by = .(good = as.integer(as.character(good)))]
  s <- merge(by_good(x, "sigma"), by_good(as.data.table(truth$sigma), "sigma_true"), by = "good"); m <- stats::median
  list(gamma = m(products$gamma), gamma_true = m(products$gamma_true), sigma = m(s$v.x), sigma_true = m(s$v.y))
}

#' One finished run against the truth, at every level.
ktl_score <- function(dir, truth, t, h, kt) {
  tab <- as.data.table(readRDS(file.path(dir, paste0(kt$KT_PREFIX, "_fixed_sigma.rds")))); m <- kt$kt_metrics(dir, truth)
  g <- h$ktp_products(tab, truth, kt$optimal_tariff); p <- h$ktp_scores(g); s <- t$ktt_products(tab, truth); rf <- file.path(dir, paste0(kt$KT_PREFIX, "_gamma_v_refresh.csv")); rl <- if (file.exists(rf)) fread(rf) else NULL
  c(list(products_gamma_r = p$gamma_r, products_tariff_r = p$tariff_r, products_gamma_level = p$gamma_level, products_tariff_level = p$tariff_level, products_sigma_r = s$sigma_product_r, products_sigma_error = s$sigma_product_error),
    m[c("within_good_gamma_r", "within_good_gamma_sd_ratio", "within_good_tariff_r", "within_r", "within_rank_r", "within_sd_ratio", "opt_tariff_r", "opt_tariff_err", "sigma_err", "shrink_wt_median", "converged_share", "cells", "rows")],
    ktl_medians(g, tab, truth), list(refreshes = if (is.null(rl) || !nrow(rl)) 0L else max(rl$refresh), rule_met = if (is.null(rl) || !nrow(rl)) NA else as.logical(rl$rule_met[nrow(rl)])))
}

ktl_md <- function(s, meta) {
  f <- function(x, d = 2) ifelse(is.na(x), "--", formatC(x, digits = d, format = "f")); pc <- function(x) ifelse(is.na(x), "--", sprintf("%+.0f%%", 100 * (exp(x) - 1)))
  nm <- c(release = "v0.16.0's configuration", published = "v0.15.0's moments and ridge"); er <- c(baci = "with BACI's kind of error", none = "without error")
  a <- s[, c(list(worlds = .N), lapply(.SD, mean)), by = .(error, arm), .SDcols = c("products_sigma_r", "products_gamma_r", "products_tariff_r", "products_tariff_level", "within_good_gamma_r", "within_good_tariff_r", "within_r", "sigma_err", "opt_tariff_err", "shrink_wt_median")]
  hd <- c("| %s | products: r of sigma | of gamma | of opt_tariff | their opt_tariff's level | importers within a product: r of gamma | of opt_tariff | exporters within a cell: r of gamma | sigma's error | opt_tariff's | ridge weight |", "|---|---|---|---|---|---|---|---|---|---|---|")
  row <- function(z, lab) sprintf("| %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |", lab, f(z$products_sigma_r), f(z$products_gamma_r), f(z$products_tariff_r), pc(z$products_tariff_level), f(z$within_good_gamma_r), f(z$within_good_tariff_r), f(z$within_r), f(z$sigma_err), f(z$opt_tariff_err), f(z$shrink_wt_median))
  c("# What the released configuration recovers at known truth (patch 0182)", "", sprintf("Generated by `validation/known_truth_release.R` (rev %s, %s). Settings and panels: its header. Correlations are of logs; a product's value is its median, an importer's the mean over the cell (`opt_tariff`: the cell's); errors are median absolute differences in ln(sigma - 1) and ln `opt_tariff` over cells.", meta$git_rev, meta$timestamp), "",
    "Means over the panels:", "", sprintf(hd[1], "configuration, panels"), hd[2], row(a, sprintf("%s, %s (%d)", nm[a$arm], er[a$error], a$worlds)), "",
    if (all(c("gamma", "gamma_true", "sigma", "sigma_true") %in% names(s))) { m <- s[arm == "release" & error == "baci", lapply(.SD, mean), .SDcols = c("gamma", "gamma_true", "sigma", "sigma_true")]          # patch 0210
      c(sprintf("The median product with BACI's kind of error: a gamma of %s where the truth is %s, a sigma of %s where it is %s.", f(m$gamma), f(m$gamma_true), f(m$sigma), f(m$sigma_true)), "") },
    "Panel by panel:", "", sprintf(sub("\\| ridge weight \\|$", "| ridge weight | refreshes |", hd[1]), "seed, panel, configuration"), paste0(hd[2], "---|"),
    paste(row(s, sprintf("%d, %s, %s", s$seed, er[s$error], nm[s$arm])), ifelse(s$refreshes > 0, sprintf("%d%s |", s$refreshes, ifelse(s$rule_met %in% TRUE, ", rule met", ", rule not met")), "-- |")), "",
    "These panels have 45 importers and BACI has 233, and their Stage-1 prior for a product's gamma is poorer than BACI's (`docs/results/known_truth_ridge_weight.md`), so the products' correlations are not BACI's own figures.")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_release.R --out DIR [--run] [--seeds S,S,S] [--errors baci,none] [--ncores 1]")
  seeds <- as.integer(strsplit(get_arg("--seeds", "20261021,20261022,20261023"), ",")[[1]]); errors <- strsplit(get_arg("--errors", "baci,none"), ",")[[1]]; ncores <- as.integer(get_arg("--ncores", "1"))
  json <- get_arg("--json", file.path(root, "results/known_truth_release.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_release.md"))
  kt <- new.env(); sys.source(file.path(root, "validation/known_truth_stage2.R"), envir = kt); kt$kt_source(root, kt); sys.source(file.path(root, "R/sigma_update.R"), envir = kt)
  h <- new.env(); sys.source(file.path(root, "validation/known_truth_product_ranking.R"), envir = h); t <- new.env(); sys.source(file.path(root, "validation/known_truth_sigma_target.R"), envir = t)
  done <- function(d) file.exists(file.path(d, paste0(kt$KT_PREFIX, "_summary.txt"))); res <- list(); run <- "--run" %in% args
  for (e in errors) for (seed in seeds) {
    w <- t$ktt_world_dir(out, seed); if (e == "none") w <- sub("_baci$", "_none", w)
    if (run) w <- if (e == "none") ktl_clean_world(out, seed, t, h, kt) else t$ktt_world(out, seed, h, kt)
    if (!file.exists(file.path(w, "truth.rds"))) { cat(seed, e, ": no world here (--run makes it)\n"); next }
    d <- file.path(w, "release")
    if (run && !done(d)) {
      cat(sprintf("[%s] %d %s: the release's configuration\n", format(Sys.time(), "%H:%M:%S"), seed, e)); dir.create(d, showWarnings = FALSE)
      s1 <- file.path(w, "published", paste0(kt$KT_PREFIX, c("_raw_cache.rds", "_feenstra_sigma.rds"))); if (all(file.exists(s1))) file.copy(s1, d, overwrite = TRUE)   # Stage 1 is the same
      kt$kt_run(root, file.path(w, "BACI_HS92_V202601"), d, KTL_FLAGS, ncores, defaults_of = NULL)
    }
    truth <- readRDS(file.path(w, "truth.rds"))
    for (a in c("release", "published")) if (done(file.path(w, a))) res[[length(res) + 1L]] <- as.data.table(c(list(seed = seed, error = e, arm = a), ktl_score(file.path(w, a), truth, t, h, kt)))
  }
  if (!length(res)) stop("no finished run under ", out); s <- rbindlist(res)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "validation/known_truth_release.R", seeds = sort(unique(s$seed)), products = 36L, importers = t$KTT_IMPORTERS, flags = paste(KTL_FLAGS, collapse = " "), git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, runs = s), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ktl_md(s, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); cat(L[5:(9 + uniqueN(s[, .(error, arm)]))], sep = "\n"); cat("\n->", md, "\n")
}
