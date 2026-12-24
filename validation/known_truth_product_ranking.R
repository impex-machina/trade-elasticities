#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_product_ranking.R  (patch 0176)
#
# Do product medians rank products when unit values carry error of BACI's
# kind, and what does --stage2-moment-window 3 do to the ranking, alone and
# with --stage1-moment-window 3?
#
# docs/results/known_truth_uv_noise_good_importer.md (patch 0175) found that
# error cuts the between-product correlation with the truth from about 0.94 to
# 0.5-0.65. Its worlds are unlike BACI in two ways: 15 importers per product,
# and a normal error of the same s.d. for every line and year. BACI's is large
# in some years and small in the others. That matters twice. Stage 1 squares
# annual changes without a trim, so a few large errors dominate it, and its
# omegas centre the prior of every product's gammas. And an annual change
# times the three-year change around it cancels an error that stands alone in
# its own pair, where the square of an annual change keeps it.
#
# Worlds (validation/synthetic_baci.R, shock scale 3; three seeds): 36 goods
# that differ in gamma, as importers do (good s.d. 0.7, importer 0.5, within
# 0.35), 45 importers per good, 10 to 11 exporters per cell; without error, and
# with add_one_off_error()'s, whose defaults were chosen so that, with gamma at
# the truth, sigma moves with the unit-value trim and with annual x three-year
# products as it does in BACI (docs/results/moment_window_census.md).
# Arms, all without gamma_V refreshes (they move product medians by about 1%):
#   shipped      the published configuration;
#   window       --stage2-moment-window 3, on the shipped arm's Stage-1 table;
#   window_both  --stage1-moment-window 3 as well, with its own Stage 1.
#
# Read: the product medians as the product table defines them (gamma over
# directly estimated rows, opt_tariff over cells) against the medians of the
# true values over all of the product's trading pairs and cells; and the
# Stage-1 prior, the median omega of the cells that supply it, with what
# analysis/stage1_prior_census.R would make of it without the truth: the root
# of its reliability between halves of the importers.
#
# READING (fixed 2026-12-23 with seed 20261018 seen and the seeds it is read on
# not yet run: 20261019 and 20261020): an arm HELPS the ranking if its
# correlation with the truth (logs) less the shipped arm's, averaged over the
# two seeds, has a 95% interval above 0 for gamma or opt_tariff and not below 0
# for the other; HURTS if the reverse; else NO CLEAR DIFFERENCE. Intervals
# resample each seed's goods. Seed 20261018 is reported beside them; it alone
# has the run without error.
#
# Not BACI's size: a product there has about 90 clean Stage-1 cells and 30
# exporters per cell on average, against about 20 and 10 here, so the
# correlations are not BACI's.
#
# Usage (repo root; local, no EC2; ~25-40 min per run on one core, 10 runs;
# finished runs under DIR are reused):
#   Rscript validation/known_truth_product_ranking.R --out DIR
#       [--seeds 20261018,20261019,20261020] [--arms shipped,window,window_both]
#       [--importers 45] [--ncores 1]
#       [--json results/known_truth_product_ranking.json] [--md docs/results/known_truth_product_ranking.md]
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KTP_COUNTRIES <- c(842L, 276L, 392L, 156L, 251L, 826L, 380L, 124L, 484L, 410L, 528L, 724L, 752L, 32L, 710L,   # the 15 of synthetic_baci.R
                   36L, 76L, 757L, 56L, 40L, 616L, 203L, 348L, 792L, 699L, 360L, 458L, 702L, 764L, 704L, 376L, 682L, 784L, 818L, 504L, 566L, 404L, 152L, 170L, 604L, 554L, 208L, 579L, 372L, 620L)
KTP_BASE <- c("--stage2-gamma-v-refresh", "0")
KTP_ARMS <- list(shipped = KTP_BASE, window = c(KTP_BASE, "--stage2-moment-window", "3"), window_both = c(KTP_BASE, "--stage2-moment-window", "3", "--stage1-moment-window", "3"))
KTP_DESIGN <- 20261018L                                                     # seen when the reading was fixed

#' 36 goods, every third with two HS6 lines.
ktp_lines <- function() {
  h4 <- c("0101", "8703", "2709", "6109", "8471", "3004", "7208", "9403", "8517", "0901", "3901", "6403", "0402", "0803", "1001", "1701", "2203", "2402",
          "2523", "2711", "2815", "3002", "3105", "3304", "3907", "4011", "4407", "4801", "5201", "6110", "6204", "7108", "7601", "8408", "8528", "8708")
  rbindlist(lapply(seq_along(h4), function(k) if (k %% 3 == 1) data.table(hs4 = h4[k], hs6 = paste0(h4[k], c("10", "90")), uv_rel = c(1, 0.8)) else data.table(hs4 = h4[k], hs6 = paste0(h4[k], "00"), uv_rel = 1)))
}

#' Product medians of a published table beside the true ones.
#' @param tab a Stage-2b table; @param truth list(sigma, gamma); @param opt_tariff_fun optimal_tariff().
ktp_products <- function(tab, truth, opt_tariff_fun) {
  key <- c("importer", "exporter", "good"); x <- as.data.table(tab); for (k in key) set(x, j = k, value = as.character(x[[k]]))
  tg <- as.data.table(truth$gamma)[, .(importer = as.character(importer), exporter = as.character(exporter), good = as.character(good), gt = gamma_true)]
  ts <- as.data.table(truth$sigma)[, .(importer = as.character(importer), good = as.character(good), st = sigma_true)]
  all <- merge(merge(x[, .(importer, exporter, good, avg_trade)], tg, by = key), ts, by = c("importer", "good"))
  cells <- all[, .(ot = opt_tariff_fun(gt, st[1], avg_trade)), by = .(importer, good)]
  tr <- merge(tg[, .(gamma_true = stats::median(gt)), by = good], cells[, .(tariff_true = stats::median(ot)), by = good], by = "good")
  if ("trim_reason" %in% names(x)) x <- x[is.na(trim_reason)]
  est <- merge(x[tier < 3 & convergence == 0, .(gamma = stats::median(gamma), rows = .N), by = good],
               unique(x[, .(importer, good, opt_tariff)])[is.finite(opt_tariff), .(tariff = stats::median(opt_tariff)), by = good], by = "good")
  merge(est, tr, by = "good")
}

ktp_scores <- function(m) {
  s <- function(a, b) stats::cor(rank(a), rank(b))
  list(goods = nrow(m), gamma_r = stats::cor(log(m$gamma), log(m$gamma_true)), gamma_rank_r = s(m$gamma, m$gamma_true), tariff_r = stats::cor(log(m$tariff), log(m$tariff_true)), tariff_rank_r = s(m$tariff, m$tariff_true),
       gamma_level = stats::median(log(m$gamma / m$gamma_true)), tariff_level = stats::median(log(m$tariff / m$tariff_true)), gamma_spread = stats::sd(log(m$gamma)) / stats::sd(log(m$gamma_true)), rows = sum(m$rows))
}

#' The Stage-1 prior of each good, as scripts/run_estimation.R builds it (the median ln omega of the clean cells whose
#' omega is an estimate), against the true median, and the root of its reliability between halves of the importers.
#' @param pc the functions of analysis/stage1_prior_census.R; @param clean_fun stage2_sigma_clean().
ktp_prior <- function(stage1, truth, pc, clean_fun) {
  z <- pc$s1p_cells(stage1, clean_fun); p <- z$cells[, .(x = stats::median(x), n = .N), by = good]
  m <- merge(p, as.data.table(truth$gamma)[, .(gt = stats::median(gamma_true)), by = .(good = as.character(good))], by = "good")
  rel <- pc$s1p_reliability(pc$s1p_halves(z$cells, sort(p$good), sort(unique(z$cells$importer)), min_half = 2L))$whole
  list(prior_r = stats::cor(m$x, log(m$gt)), prior_level = stats::median(m$x - log(m$gt)), prior_cells = stats::median(m$n), prior_rel_root = sqrt(max(0, rel)), sigma_fallback = z$fallback)
}

#' An arm less another on the same goods, averaged over seeds, with a bootstrap of each seed's goods, and the reading of
#' the header. @param base,arm a list with one ktp_products() table per seed.
ktp_compare <- function(base, arm, boot = 4999L, seed = 1L) {
  a <- Map(function(b, x) merge(b, x[, .(good, gw = gamma, tw = tariff)], by = "good"), base, arm)
  one <- function(b) c(stats::cor(log(b$gw), log(b$gamma_true)) - stats::cor(log(b$gamma), log(b$gamma_true)), stats::cor(log(b$tw), log(b$tariff_true)) - stats::cor(log(b$tariff), log(b$tariff_true)))
  f <- function(L) rowMeans(vapply(L, one, numeric(2L))); o <- f(a); set.seed(seed)
  B <- replicate(boot, f(lapply(a, function(z) z[sample.int(.N, replace = TRUE)]))); q <- apply(B, 1, stats::quantile, c(0.025, 0.975), na.rm = TRUE)
  up <- q[1, ] > 0; down <- q[2, ] < 0
  list(seeds = length(a), goods = sum(vapply(a, nrow, 1L)), gamma = o[1], gamma_ci = unname(q[, 1]), tariff = o[2], tariff_ci = unname(q[, 2]),
       reading = if (any(up) && !any(down)) "HELPS" else if (any(down) && !any(up)) "HURTS" else "NO CLEAR DIFFERENCE")
}

ktp_md <- function(scores, compare, meta) {
  f <- function(x, d = 2) ifelse(is.na(x), "--", formatC(x, digits = d, format = "f")); fs <- function(x, d = 2) ifelse(is.na(x), "--", sprintf(paste0("%+.", d, "f"), x))
  s <- as.data.table(scores)[order(seed, error == "baci", match(arm, names(KTP_ARMS)))]
  lab <- c(none = "none", baci = "BACI's kind")
  line <- function(z) sprintf("`%s` against `%s`: **%s.** Change in r: gamma %s [%s, %s], opt_tariff %s [%s, %s].", z$arm, z$base, z$reading, fs(z$gamma, 3), fs(z$gamma_ci[1], 3), fs(z$gamma_ci[2], 3), fs(z$tariff, 3), fs(z$tariff_ci[1], 3), fs(z$tariff_ci[2], 3))
  held <- Filter(function(z) identical(z$set, "held out"), compare); design <- Filter(function(z) identical(z$set, "design"), compare)
  c("# Ranking products at known truth, with error of BACI's kind (patch 0176)", "",
    sprintf("Synthetic BACI worlds (`validation/synthetic_baci.R`, seeds %s, 36 goods, %d importers per good, 10 to 11 exporters per cell, shock scale 3, 1995-2024); rev %s, %s. The worlds, the error, the arms and the reading: the header of `validation/known_truth_product_ranking.R`.", paste(meta$seeds, collapse = ", "), meta$importers, meta$git_rev, meta$timestamp), "",
    "## The reading", "",
    if (length(held)) c(sprintf("On seeds %s, which had not been run when it was fixed:", paste(setdiff(meta$seeds, KTP_DESIGN), collapse = " and ")), "", vapply(held, function(z) paste("-", line(z)), ""), "") else c("Not read: no seed but the one seen when it was fixed.", ""),
    if (length(design)) c(sprintf("On seed %d, seen when it was fixed (described, not read):", KTP_DESIGN), "", vapply(design, function(z) paste("-", line(z)), ""), ""),
    "## Every world", "",
    "Correlations are across goods, between a product's published median and the median of its true values, in logs; `level` is the median log ratio of the two. sigma - 1 and the cells' opt_tariff: median absolute error, in logs.", "",
    "| seed | error | arm | gamma: r | rank r | level | opt_tariff: r | rank r | level | sigma - 1 | median sigma (true) | cells' opt_tariff | rows estimated |", "|---|---|---|---|---|---|---|---|---|---|---|---|---|",
    sprintf("| %d | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s (%s) | %s | %s |", s$seed, lab[s$error], s$arm, f(s$gamma_r), f(s$gamma_rank_r), fs(s$gamma_level), f(s$tariff_r), f(s$tariff_rank_r), fs(s$tariff_level),
            f(s$sigma_error), f(s$sigma_median), f(s$sigma_true), f(s$cell_tariff_error), format(s$rows, big.mark = ",")), "",
    "The Stage-1 prior each arm starts from:", "",
    "| seed | error | arm | prior's r with the true median gamma | root of its reliability between halves of the importers | level | cells per good that supply it | fallback sigma |", "|---|---|---|---|---|---|---|---|",
    sprintf("| %d | %s | %s | %s | %s | %s | %s | %s |", s$seed, lab[s$error], s$arm, f(s$prior_r), f(s$prior_rel_root), fs(s$prior_level), format(s$prior_cells), f(s$sigma_fallback)), "",
    "These worlds satisfy the model apart from the error, and have fewer importers per product and fewer exporters per cell than BACI.")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  out <- get_arg("--out", NA_character_)
  if (is.na(out)) stop("usage: Rscript validation/known_truth_product_ranking.R --out DIR [--seeds 20261018,20261019,20261020] [--arms shipped,window,window_both] [--ncores N]")
  dir.create(out, recursive = TRUE, showWarnings = FALSE); out <- normalizePath(out, winslash = "/")
  seeds <- as.integer(strsplit(get_arg("--seeds", "20261018,20261019,20261020"), ",")[[1]]); arms <- union("shipped", strsplit(get_arg("--arms", paste(names(KTP_ARMS), collapse = ",")), ",")[[1]])
  if (length(setdiff(arms, names(KTP_ARMS)))) stop("--arms takes ", paste(names(KTP_ARMS), collapse = ", "))
  n <- as.integer(get_arg("--importers", "45")); ncores <- as.integer(get_arg("--ncores", "1")); if (is.na(n) || n < 12L || n > length(KTP_COUNTRIES)) stop("--importers takes 12 to ", length(KTP_COUNTRIES))
  json <- get_arg("--json", file.path(root, "results/known_truth_product_ranking.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_product_ranking.md"))
  kt <- new.env(); sys.source(file.path(root, "validation/known_truth_stage2.R"), envir = kt); kt$kt_source(root, kt)
  pc <- new.env(); sys.source(file.path(root, "analysis/stage1_prior_census.R"), envir = pc)
  pre <- kt$KT_PREFIX; scores <- list(); products <- list(); pr <- list()
  for (seed in seeds) {
    wd <- function(er) file.path(out, sprintf("s%d_c%d_%s", seed, n, er)); clean <- wd("none")
    if (!file.exists(file.path(clean, "truth.rds")))
      saveRDS(kt$make_synthetic_baci_dir(file.path(clean, "BACI_HS92_V202601"), countries = KTP_COUNTRIES[seq_len(n)], seed = seed, shock_scale = 3, p_trade = 10.5 / (n - 1), good_sd = 0.7, importer_sd = 0.5, within_sd = 0.35, lines = ktp_lines()),
              file.path(clean, "truth.rds"))
    for (er in c(if (seed == KTP_DESIGN) "none", "baci")) {
      w <- wd(er); baci <- file.path(w, "BACI_HS92_V202601"); tp <- file.path(w, "truth.rds")
      if (!file.exists(tp)) { truth <- readRDS(file.path(clean, "truth.rds")); truth$error_by_pair <- kt$add_one_off_error(file.path(clean, "BACI_HS92_V202601"), baci, seed); saveRDS(truth, tp) }
      truth <- readRDS(tp)
      for (a in if (er == "none") "shipped" else arms) {
        adir <- file.path(w, a)
        if (!file.exists(file.path(adir, paste0(pre, "_summary.txt")))) {
          cat(sprintf("[%s] seed %d, error %s: %s\n", format(Sys.time(), "%H:%M:%S"), seed, er, a)); dir.create(adir, recursive = TRUE, showWarnings = FALSE)
          if (a != "shipped") file.copy(file.path(w, "shipped", paste0(pre, c("_raw_cache.rds", if (a == "window") "_feenstra_sigma.rds"))), adir, overwrite = TRUE)
          kt$kt_run(root, baci, adir, KTP_ARMS[[a]], ncores)
        }
        tab <- readRDS(file.path(adir, paste0(pre, "_fixed_sigma.rds"))); k <- kt$kt_metrics(adir, truth); p <- ktp_products(tab, truth, kt$optimal_tariff)
        if (er == "baci") pr[[a]][[as.character(seed)]] <- p
        scores[[length(scores) + 1L]] <- c(list(seed = seed, error = er, arm = a), ktp_scores(p), list(sigma_error = k$sigma_err, cell_tariff_error = k$opt_tariff_err,
          sigma_median = stats::median(unique(as.data.table(tab)[, .(importer, good, sigma)])$sigma), sigma_true = stats::median(truth$sigma$sigma_true)),
          ktp_prior(readRDS(file.path(adir, paste0(pre, "_feenstra_sigma.rds"))), truth, pc, kt$stage2_sigma_clean))
        products[[length(products) + 1L]] <- cbind(seed = seed, error = er, arm = a, p)
      }
    }
  }
  compare <- list(); sets <- list(`held out` = as.character(setdiff(seeds, KTP_DESIGN)), design = as.character(intersect(seeds, KTP_DESIGN)))
  for (s in names(sets)) if (length(sets[[s]])) for (z in list(c("window", "shipped"), c("window_both", "shipped"), c("window_both", "window"))) if (all(z %in% arms))
    compare[[length(compare) + 1L]] <- c(list(set = s, arm = z[1], base = z[2]), ktp_compare(pr[[z[2]]][sets[[s]]], pr[[z[1]]][sets[[s]]]))
  scores <- rbindlist(scores)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "validation/known_truth_product_ranking.R", seeds = seeds, design_seed = KTP_DESIGN, importers = n, arms = arms, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, scores = scores, compare = compare, products = rbindlist(products)), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  writeLines(enc2utf8(ktp_md(scores, compare, meta)), md, useBytes = TRUE)
  cat(paste(vapply(compare, function(z) sprintf("%s: %s against %s %s (r gamma %+.3f, opt_tariff %+.3f)", z$set, z$arm, z$base, z$reading, z$gamma, z$tariff), ""), collapse = " | "), " -> ", md, ", ", json, "\n", sep = "")
}
