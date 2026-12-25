#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_stage2_search.R  (patch 0180)
#
# Every release searches Stage 2's objective in gamma with finite differences
# (--stage2-gradient numeric). The exporters of one cell differ in scale by
# orders of magnitude there, and under a weak ridge the search stops short of
# the optimum in large cells, mostly with convergence code 0. `log` searches the
# same objective, from the same start and with the same bounds, in ln gamma with
# the exact gradient. Which is better, and does it matter for what is published?
#
# Worlds: the three of validation/known_truth_sigma_target.R (45 importers, about
# 10 exporters a cell, error of BACI's kind), and one of the same kind with three
# goods and about 40 exporters a cell.
#
# One pass on identical inputs (--stage 2b from one Stage-1 and Stage-2a table),
# in the first world and in the one with large cells, under
#   published  annual moments, --shrinkage-lambda 0.1;
#   new        --stage2-moment-window 3 with 0.04, the published balance of these
#              worlds, and with large cells also 0.017, BACI's.
# The whole short run (one gamma_V pass, sigma at one number) in all four worlds:
# arm `level` of known_truth_sigma_target.R and the same with `log`.
#
# RULES (fixed 2026-12-24, before any run of the pipeline with `log`; the cells
# of four passes had been solved with both offline):
#   P1 the header of analysis/stage2_search_census.R, for each of the passes;
#   P2 over the three worlds, the errors of the cells' opt_tariff and of gamma
#      (rows) are not above `numeric`'s by more than 0.01 on average, and the
#      products' r of gamma and of opt_tariff not below by more than 0.01.
# The whole run with large cells was added after both had been read; described.
#
# Usage (repo root; local, no EC2; --run makes what is missing, about 15 min a
# world, and needs known_truth_sigma_target.R's worlds and arms in DIR):
#   Rscript validation/known_truth_stage2_search.R --out DIR [--run] [--ncores 1]
#       [--json results/known_truth_stage2_search.json] [--md docs/results/known_truth_stage2_search.md]
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KSS_SEEDS <- c(20261021L, 20261022L, 20261023L); KSS_LARGE <- "large_s20261031"
KSS_ONE <- c("--stage", "2b", "--stage2-gamma-v-passes", "1", "--stage2-gamma-v-refresh", "0", "--stage2-sigma-update", "off")
KSS_NEW <- function(lambda) c("--stage2-moment-window", "3", "--shrinkage-lambda", lambda)

#' The world with large cells: three goods, 45 importers, nine in ten pairs trade.
kss_large_world <- function(out, h, kt) {
  w <- file.path(out, KSS_LARGE); if (file.exists(file.path(w, "truth.rds"))) return(w); tmp <- file.path(out, "tmp_large"); on.exit(unlink(tmp, recursive = TRUE), add = TRUE); L <- h$ktp_lines()
  truth <- kt$make_synthetic_baci_dir(file.path(tmp, "BACI_HS92_V202601"), countries = h$KTP_COUNTRIES[1:45], seed = 20261031L, shock_scale = 3, p_trade = 0.9, good_sd = 0.7, importer_sd = 0.5, within_sd = 0.35, lines = L[L$hs4 %in% c("8703", "2709", "6109"), ])
  truth$error_by_pair <- kt$add_one_off_error(file.path(tmp, "BACI_HS92_V202601"), file.path(w, "BACI_HS92_V202601"), 20261031L); saveRDS(truth, file.path(w, "truth.rds")); w
}

#' Rule P2. @param s one row per world and search ("numeric", "log").
kss_reading <- function(s) {
  s <- s[seed %in% KSS_SEEDS]; a <- s[search == "log"][order(seed)]; b <- s[search == "numeric"][order(seed)]; if (nrow(a) < 3L || !identical(a$seed, b$seed)) return(list(worlds = nrow(a), reading = "NOT READ"))
  d <- lapply(stats::setNames(nm = c("tariff_error", "gamma_error", "gamma_r", "product_r")), function(k) mean(a[[k]] - b[[k]]))
  c(list(worlds = nrow(a)), d, list(reading = if (d$tariff_error <= 0.01 && d$gamma_error <= 0.01 && d$gamma_r >= -0.01 && d$product_r >= -0.01) "NO LOSS" else "LOSS"))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_stage2_search.R --out DIR [--run] [--ncores 1]"); run <- "--run" %in% args; ncores <- as.integer(get_arg("--ncores", "1"))
  json <- get_arg("--json", file.path(root, "results/known_truth_stage2_search.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_stage2_search.md"))
  kt <- new.env(); sys.source(file.path(root, "validation/known_truth_stage2.R"), envir = kt); kt$kt_source(root, kt); h <- new.env(); for (f in c("known_truth_product_ranking.R", "known_truth_sigma_track.R", "known_truth_sigma_target.R")) sys.source(file.path(root, "validation", f), envir = h)
  ssc <- new.env(); sys.source(file.path(root, "analysis/stage2_search_census.R"), envir = ssc); P <- kt$KT_PREFIX; R2 <- sub("_country_", "_regional_", P); done <- function(d) file.exists(file.path(d, paste0(P, "_summary.txt")))
  estimate <- function(w, d, from, flags) { if (done(d) || !run) return(invisible(done(d))); cat(sprintf("[%s] %s\n", format(Sys.time(), "%H:%M:%S"), d)); dir.create(d, showWarnings = FALSE); file.copy(from, d, overwrite = TRUE); kt$kt_run(root, file.path(w, "BACI_HS92_V202601"), d, flags, ncores) }
  s1 <- function(d) file.path(d, paste0(P, c("_raw_cache.rds", "_feenstra_sigma.rds"))); s2a <- function(d) file.path(d, paste0(R2, "_fixed_sigma.rds"))
  # one pass on identical inputs
  w1 <- h$ktt_world_dir(out, KSS_SEEDS[1]); wl <- if (run) kss_large_world(out, h, kt) else file.path(out, KSS_LARGE)
  estimate(wl, file.path(wl, "published"), character(0), h$KTT_ARMS$published); estimate(wl, file.path(wl, "level"), s1(file.path(wl, "published")), h$KTT_ARMS$level)
  sets <- list(list(lab = "published settings, usual cells", w = w1, key = "one_pub", from = "published", f = c("--shrinkage-lambda", "0.1")), list(lab = "published settings, large cells", w = wl, key = "one_pub", from = "published", f = c("--shrinkage-lambda", "0.1")),
               list(lab = "new settings, usual cells", w = w1, key = "one_new", from = "level", f = KSS_NEW("0.04")), list(lab = "new settings, large cells", w = wl, key = "one_new", from = "level", f = KSS_NEW("0.04")),
               list(lab = "new settings, large cells, BACI's ridge", w = wl, key = "one_new17", from = "level", f = KSS_NEW("0.017")))
  one <- rbindlist(lapply(sets, function(z) { d <- file.path(z$w, paste0(z$key, c("_numeric", "_log"))); for (k in 1:2) estimate(z$w, d[k], c(s1(file.path(z$w, "published")), s2a(file.path(z$w, z$from))), c(KSS_ONE, z$f, "--stage2-gradient", c("numeric", "log")[k]))
    if (!all(done(d))) return(NULL); tb <- function(p) readRDS(file.path(p, paste0(P, "_fixed_sigma.rds"))); data.table(pass = z$lab, ssc$ssc_compare(tb(d[1]), tb(d[2]))) }))
  # the whole short run
  res <- list(); goods <- list()
  for (seed in c(KSS_SEEDS, 20261031L)) { large <- !seed %in% KSS_SEEDS; w <- if (large) wl else h$ktt_world_dir(out, seed); if (!file.exists(file.path(w, "truth.rds"))) next; estimate(w, file.path(w, "level_log"), s1(file.path(w, "published")), c(h$KTT_ARMS$level, "--stage2-gradient", "log")); truth <- readRDS(file.path(w, "truth.rds"))
    tg <- as.data.table(truth$gamma)[, .(importer = as.integer(importer), exporter = as.integer(exporter), good = as.integer(good), gt = gamma_true)]
    for (a in c("numeric", "log")) { d <- file.path(w, c(numeric = "level", log = "level_log")[[a]]); if (!done(d)) next; t <- as.data.table(readRDS(file.path(d, paste0(P, "_fixed_sigma.rds")))); x <- h$kst_score(t, truth, h$ktp_products, h$ktp_scores, kt$optimal_tariff); if (!large) goods[[a]][[as.character(seed)]] <- h$ktp_products(t, truth, kt$optimal_tariff)
      g <- merge(t[is.na(trim_reason) & tier < 3 & convergence >= 0, .(importer = as.integer(importer), exporter = as.integer(exporter), good = as.integer(good), gamma)], tg, by = c("importer", "exporter", "good"))
      res[[length(res) + 1L]] <- data.table(seed = seed, search = a, tariff_error = x$tariff_error, gamma_error = median(abs(log(g$gamma / g$gt))), gamma_r = if (large) NA_real_ else x$gamma_r, product_r = if (large) NA_real_ else x$product_r, product_level = x$product_level, failed = t[tier < 3 & convergence > 0, uniqueN(paste(importer, good))]) } }
  s <- rbindlist(res); if (!nrow(one) || !nrow(s)) stop("no finished runs under ", out); r1 <- ssc$ssc_reading(one); r2 <- kss_reading(s); z <- if (r2$reading != "NOT READ") h$ktp_compare(goods$numeric, goods$log)[c("gamma", "gamma_ci", "tariff", "tariff_ci")] else NULL
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); meta <- list(script = "validation/known_truth_stage2_search.R", git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE); f <- function(x, d = 3) formatC(x, digits = d, format = "f"); fs <- function(x, d = 3) sprintf(paste0("%+.", d, "f"), x)
  write_json(list(meta = meta, one_pass_reading = r1, one_pass = one, short_run_reading = r2, short_run = s, products_r = z), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  writeLines(enc2utf8(c("# Stage 2's search: in gamma, or in ln gamma (patch 0180)", "", sprintf("Rev %s, %s. The worlds, the runs and the rules: the headers of `validation/known_truth_stage2_search.R` and `analysis/stage2_search_census.R`.", rev, meta$timestamp), "",
    sprintf("**One pass on identical inputs: %s.** `log` against `numeric`:", r1), "", ssc$ssc_head, ssc$ssc_row(one, one$pass), "",
    if (r2$reading == "NOT READ") "**The short run: not read** (three worlds with both searches are needed)." else sprintf("**The whole short run, new settings, against the truth: %s.** On average over the three worlds the error of cells' opt_tariff differs by %s, of gamma by %s, the products' r of gamma by %s [%s, %s] and of opt_tariff by %s [%s, %s] (goods resampled).", r2$reading, fs(r2$tariff_error), fs(r2$gamma_error), fs(z$gamma), fs(z$gamma_ci[1]), fs(z$gamma_ci[2]), fs(z$tariff), fs(z$tariff_ci[1]), fs(z$tariff_ci[2])), "",
    "| seed | search | cells' opt_tariff | gamma, rows | products' r of gamma | of opt_tariff | cells not converged |", "|---|---|---|---|---|---|---|", s[order(seed, -(search == "numeric")), sprintf("| %d%s | %s | %s | %s | %s | %s | %d |", seed, ifelse(seed %in% KSS_SEEDS, "", ", large cells"), search, f(tariff_error), f(gamma_error), ifelse(is.na(gamma_r), "--", f(gamma_r)), ifelse(is.na(product_r), "--", f(product_r)), failed)])), md, useBytes = TRUE)
  cat(sprintf("one pass: %s; short run: %s -> %s\n", r1, r2$reading, md))
}
