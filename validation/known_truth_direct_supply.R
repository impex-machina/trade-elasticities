#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_direct_supply.R  (patch 0190)
#
# The direct estimate of gamma (R/direct_supply.R) beside the released
# configuration, where the truth is known. The rule is in
# docs/next_session_queue.md, (f), step 1.
#
# Two kinds of panel, both with 36 products, 45 importers, 1995-2024 and one-off
# errors of BACI's kind in their quantities:
#   assumed: the estimator's assumptions hold. known_truth_release.R's panels.
#   harder:  the same draws with three things BACI is likely to have
#            (validation/synthetic_baci.R, patch 0190): what a market spends on a
#            product moves (s.d. 0.2 a year), half of the variance of an
#            exporter's cost shocks is common to its destinations (loading 0.7),
#            and a pair's demand and cost shocks are correlated (0.2).
# On each the pipeline runs as a release does (known_truth_release.R's settings).
# The direct estimate takes that run's sigma by product and its raw cache; its
# gamma goes into that run's table, opt_tariff is computed again from it, and
# both tables are scored by the same functions on the same rows.
#
# On the harder panels the outside check of analysis/direct_supply_trial.R is
# tried as it is used there: a table of the true gammas, the release's and the
# direct one are read against how prices answer to market-wide demand, the
# direct one always made from the other half of the years. (Where spending is
# constant, as on the other panels, there is little such demand to read.)
#
# Usage (repo root; local, no EC2; ~15 min a panel on one core, a minute to read):
#   Rscript validation/known_truth_direct_supply.R --out DIR [--run] [--seeds 20261024,20261025,20261026]
#       [--panels assumed,harder] [--ncores 1] [--json results/known_truth_direct_supply.json]
#       [--md docs/results/known_truth_direct_supply.md]
# --run makes missing panels and runs; without it finished ones are read.
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KTD_DESIGN <- 20261021:20261023                                             # seen when the rule was fixed
KTD_HARDER <- list(demand_sd = 0.2, common_cost = 0.7, shock_cor = 0.2)
KTD_COLS <- c("products_gamma_r", "products_tariff_r", "products_tariff_level", "within_good_gamma_r", "within_good_tariff_r", "within_r", "opt_tariff_err")

#' The harder panel of a seed: known_truth_sigma_target.R's world with KTD_HARDER added. @param t,h,kt the sourced scripts.
ktd_harder_world <- function(out, seed, t, h, kt) {
  w <- sub("_baci$", "_harder", t$ktt_world_dir(out, seed)); if (file.exists(file.path(w, "truth.rds"))) return(w)
  tmp <- file.path(out, sprintf("tmp_harder_%d", seed)); on.exit(unlink(tmp, recursive = TRUE), add = TRUE)
  truth <- do.call(kt$make_synthetic_baci_dir, c(list(file.path(tmp, "BACI_HS92_V202601"), countries = h$KTP_COUNTRIES[seq_len(t$KTT_IMPORTERS)], seed = seed, shock_scale = 3, p_trade = 10.5 / (t$KTT_IMPORTERS - 1),
                                                      good_sd = 0.7, importer_sd = 0.5, within_sd = 0.35, lines = h$ktp_lines(), sigma_good_sd = t$KTT_SIGMA_GOOD_SD), KTD_HARDER))
  truth$error_by_pair <- kt$add_one_off_error(file.path(tmp, "BACI_HS92_V202601"), file.path(w, "BACI_HS92_V202601"), seed); saveRDS(truth, file.path(w, "truth.rds")); w
}

#' The direct estimate in a finished run's own table. @return list: table, fit, raw, rows (the rows that count: published and estimated).
ktd_direct <- function(dir, kt, ds, prefix = kt$KT_PREFIX) {
  tab <- as.data.table(readRDS(file.path(dir, paste0(prefix, "_fixed_sigma.rds")))); tab[, `:=`(importer = as.integer(importer), exporter = as.integer(exporter), good = as.character(good))]; s <- unique(tab[, .(good, sigma)]); if (anyDuplicated(s$good)) stop(dir, ": more than one sigma in a product")
  raw <- as.data.table(readRDS(file.path(dir, paste0(prefix, "_raw_cache.rds")))); fit <- ds$direct_supply(raw, stats::setNames(s$sigma, s$good))
  rows <- kt$is_estimated_row(tab$tier, tab$convergence) & is.na(tab$trim_reason); list(release = tab, table = ds$direct_supply_fill(tab, fit, kt$optimal_tariff, rows), fit = fit, raw = raw, rows = rows, sigma = stats::setNames(s$sigma, s$good))
}

#' Products' price response, gamma / (1 + gamma), against the truth: a table's median pair, and the slope on market-wide demand, which needs no sigma.
ktd_products <- function(by_product, tabs) {
  half <- lapply(tabs, function(t) t[, .(v = stats::median(gamma / (1 + gamma))), by = .(good = as.character(good))]); half$slope <- by_product[, .(good, v = response)]
  rbindlist(lapply(setdiff(names(half), "truth"), function(k) { m <- merge(half$truth, half[[k]], by = "good"); data.table(what = k, products = nrow(m), r = stats::cor(m$v.x, m$v.y, method = "spearman"), level = stats::median(log(pmax(m$v.y, 1e-3) / m$v.x))) }))
}

#' The rule's three parts and the check's own, from the scores, the importers' gains and the products' correlations with their price response.
ktd_reading <- function(s, gains = NULL, seen = NULL) {
  m <- s[, lapply(.SD, mean), by = .(panel, arm), .SDcols = KTD_COLS]; d <- merge(m[arm == "direct"], m[arm == "release"], by = "panel", suffixes = c("", "_0"))
  parts <- d[, .(panel, products = pmin(products_gamma_r - products_gamma_r_0, products_tariff_r - products_tariff_r_0), importers = pmin(within_good_gamma_r - within_good_gamma_r_0, within_good_tariff_r - within_good_tariff_r_0), error = opt_tariff_err - opt_tariff_err_0)]
  k <- list(k1 = all(parts$products >= -0.02), k2 = all(parts$importers >= 0.05), k3 = all(parts$error <= -0.05)); chk <- NULL
  if (!is.null(gains) && nrow(gains)) { ok <- function(g) g[what == "truth"]$lo > 0 && g[what == "difference"]$lo > 0; chk <- list(importers = ok(gains[part == "markets"]), products = ok(seen)) }
  list(parts = parts, rule = k, holds = all(unlist(k)), check_works = chk)
}

ktd_md <- function(s, gains, r, meta, resp = NULL, seen = NULL) {
  f <- function(x, d = 2) formatC(x, digits = d, format = "f"); pc <- function(x) sprintf("%+.0f%%", 100 * (exp(x) - 1)); pn <- c(assumed = "assumptions hold", harder = "harder"); an <- c(release = "the released configuration", direct = "the direct estimate")
  hd <- c("| %s | products: r of gamma | of opt_tariff | their opt_tariff's level | importers within a product: r of gamma | of opt_tariff | exporters within a cell: r of gamma | opt_tariff's error |", "|---|---|---|---|---|---|---|---|")
  row <- function(z, lab) sprintf("| %s | %s | %s | %s | %s | %s | %s | %s |", lab, f(z$products_gamma_r), f(z$products_tariff_r), pc(z$products_tariff_level), f(z$within_good_gamma_r), f(z$within_good_tariff_r), f(z$within_r), f(z$opt_tariff_err))
  a <- s[, c(list(n = .N), lapply(.SD, mean)), by = .(panel, arm), .SDcols = KTD_COLS]; ok <- function(b) if (isTRUE(b)) "holds" else "does not hold"
  L <- c("# The direct estimate of gamma at known truth (patch 0190)", "", sprintf("Generated by `validation/known_truth_direct_supply.R` (rev %s, %s; seeds %s). Panels and settings: its header. The measures are those of `docs/results/known_truth_release.md`; sigma is the same in both arms, so it is not shown.", meta$git_rev, meta$timestamp, paste(meta$seeds, collapse = ", ")), "",
    sprintf("**Reading by the rule (`docs/next_session_queue.md`, (f), step 1): %s**", if (r$holds) "it holds." else "it does not hold."), "",
    sprintf("- K1, no loss between products (both correlations at most 0.02 lower): %s.", ok(r$rule$k1)), sprintf("- K2, importers ordered better (both correlations at least 0.05 higher): %s.", ok(r$rule$k2)), sprintf("- K3, `opt_tariff` closer to the truth (error at least 0.05 lower): %s.", ok(r$rule$k3)))
  if (!is.null(r$check_works)) L <- c(L, sprintf("- K4, the outside check sees the true order and which of the two tables is nearer to it: for importers it %s, for products it %s.", if (r$check_works$importers) "does" else "does not", if (r$check_works$products) "does" else "does not"))
  L <- c(L, "", "Means over the panels:", "", sprintf(hd[1], "panels, estimate"), hd[2], row(a, sprintf("%s (%d), %s", pn[a$panel], a$n, an[a$arm])), "", "Panel by panel:", "", sprintf(hd[1], "seed, panel, estimate"), hd[2], row(s, sprintf("%d, %s, %s", s$seed, pn[s$panel], an[s$arm])))
  if (!is.null(gains) && nrow(gains)) L <- c(L, "", "The outside check on the harder panels (`analysis/direct_supply_trial.R`, header): the rise in the price response to market-wide demand, gamma / (1 + gamma), per standard deviation of a table's ln gamma, and the rank correlation of the products' median gamma with their own price response. The direct estimate is from the other half of the years. 95% intervals, products drawn again:", "", "| table | importers within a product | exporters within a cell | products |", "|---|---|---|---|",
    vapply(c("truth", "release", "direct", "difference"), function(w) { z <- gains[what == w]; g <- function(k) { q <- z[part == k]; sprintf("%s [%s, %s]", f(q$gain, 3), f(q$lo, 3), f(q$hi, 3)) }; q <- seen[what == w]; sprintf("| %s | %s | %s | %s [%s, %s] |", c(truth = "the true gammas", release = an[["release"]], direct = an[["direct"]], difference = "direct less released")[[w]], g("markets"), g("pairs"), f(q$r), f(q$lo), f(q$hi)) }, ""))
  if (!is.null(resp)) { q <- resp[, .(r = mean(r), level = mean(level)), by = what]; w <- function(k) sprintf("%s and %s", f(q[what == k]$r), pc(q[what == k]$level))
    L <- c(L, "", sprintf("Between the products of these panels, the slope of prices on market-wide demand is itself an estimate of gamma / (1 + gamma), and the only one here that needs no sigma. Its rank correlation with the truth and its level: %s. The median pair's gamma / (1 + gamma) in the direct estimate: %s; in the released configuration: %s. (Means over the seeds; nothing is decided by them.)", w("slope"), w("direct"), w("release"))) }
  L
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_direct_supply.R --out DIR [--run] [--seeds S,S,S] [--panels assumed,harder] [--ncores 1]")
  seeds <- as.integer(strsplit(get_arg("--seeds", "20261024,20261025,20261026"), ",")[[1]]); panels <- strsplit(get_arg("--panels", "assumed,harder"), ",")[[1]]; ncores <- as.integer(get_arg("--ncores", "1")); run <- "--run" %in% args
  json <- get_arg("--json", file.path(root, "results/known_truth_direct_supply.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_direct_supply.md"))
  src <- function(...) { e <- new.env(); for (f in c(...)) sys.source(file.path(root, f), envir = e); e }
  kt <- src("validation/known_truth_stage2.R"); kt$kt_source(root, kt); sys.source(file.path(root, "R/sigma_update.R"), envir = kt); h <- src("validation/known_truth_product_ranking.R"); t <- src("validation/known_truth_sigma_target.R"); l <- src("validation/known_truth_release.R"); ds <- src("R/utils_general.R", "R/direct_supply.R", "analysis/direct_supply_trial.R")
  done <- function(d) file.exists(file.path(d, paste0(kt$KT_PREFIX, "_summary.txt"))); res <- list(); fits <- list(); sums <- list(); resp <- list(); seen <- list()
  for (p in panels) for (seed in seeds) {
    w <- t$ktt_world_dir(out, seed); if (p == "harder") w <- sub("_baci$", "_harder", w); if (run) w <- if (p == "harder") ktd_harder_world(out, seed, t, h, kt) else t$ktt_world(out, seed, h, kt)
    if (!file.exists(file.path(w, "truth.rds"))) { cat(seed, p, ": no panel here (--run makes it)\n"); next }
    d <- file.path(w, "release"); if (run && !done(d)) { cat(sprintf("[%s] %d %s: the released configuration\n", format(Sys.time(), "%H:%M:%S"), seed, p)); kt$kt_run(root, file.path(w, "BACI_HS92_V202601"), d, l$KTL_FLAGS, ncores, defaults_of = NULL) }
    if (!done(d)) { cat(seed, p, ": no finished run here (--run makes it)\n"); next }
    truth <- readRDS(file.path(w, "truth.rds")); z <- ktd_direct(d, kt, ds); e <- file.path(w, "direct"); dir.create(e, showWarnings = FALSE); saveRDS(z$table, file.path(e, paste0(kt$KT_PREFIX, "_fixed_sigma.rds")))
    for (a in c("release", "direct")) res[[length(res) + 1L]] <- as.data.table(c(list(seed = seed, panel = p, arm = a), l$ktl_score(file.path(w, a), truth, t, h, kt)))
    fits[[length(fits) + 1L]] <- as.data.table(c(list(seed = seed, panel = p, level_factor = z$fit$level_factor), as.list(z$fit$spreads)))
    if (p == "harder") {
      true <- copy(z$release)[as.data.table(truth$gamma)[, .(importer = as.integer(importer), exporter = as.integer(exporter), good = as.character(good), g = gamma_true)], on = c("importer", "exporter", "good"), gamma := i.g]
      a <- ds$dst_apart(list(dir = d, table = z$release, rows = z$rows, sigma = z$sigma), z$raw, more = list(truth = true)); sums[[length(sums) + 1L]] <- a$sums[, good := paste(seed, good)]
      seen <- c(seen, lapply(a$products, function(q) cbind(good = paste(seed, q$good), q[, lapply(.SD, function(v) frank(v) / .N), .SDcols = c("response", "release", "direct", "truth")])))          # ranks within a panel, so that panels can be put together
      resp[[length(resp) + 1L]] <- cbind(seed = seed, ktd_products(ds$dst_by_product(ds$dst_market_demand(z$raw)), list(truth = true[z$rows], release = z$release[z$rows], direct = z$table[z$rows])))
    }
  }
  if (!length(res)) stop("no finished run under ", out); s <- rbindlist(res); gains <- if (length(sums)) ds$dst_gains(rbindlist(sums)) else NULL
  seen <- if (length(seen)) ds$dst_products_seen(lapply(1:2, function(k) rbindlist(seen[seq(k, length(seen), 2L)])), c("truth", "release", "direct")) else NULL; r <- ktd_reading(s, gains, seen)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "validation/known_truth_direct_supply.R", seeds = sort(unique(s$seed)), harder = KTD_HARDER, flags = paste(l$KTL_FLAGS, collapse = " "), git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, reading = r, runs = s, gains = gains, products_seen = seen, fits = rbindlist(fits), products = if (length(resp)) rbindlist(resp) else NULL), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ktd_md(s, gains, r, meta, if (length(resp)) rbindlist(resp), seen); writeLines(enc2utf8(L), md, useBytes = TRUE); cat(L[-(1:4)], sep = "\n"); cat("\n->", md, "\n")
}
