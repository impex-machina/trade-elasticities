#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_sigma_second_update.R  (patch 0182)
#
# Should sigma be solved a second time?
#
# The pipeline solves sigma once, at the gammas of the first pass, which were
# estimated at Stage 1's sigma. Under the moments of v0.16.0 that one solution
# is far from where a second one would land: on the 2% subsample the level is
# 3.62, and 4.06 when it is solved again at the run's final gammas
# (docs/results/sigma_update_sensitivity_census_0181.md, threshold 2). Which of
# the two is closer to the truth?
#
# Worlds: the three of validation/known_truth_release.R with BACI's kind of
# error. Arms, both under the defaults, with that script's ridge weights and at
# most 3 refreshes:
#   u1  sigma solved once, as released;
#   u2  --stage2-sigma-update-passes 2.
# Both with --stage2-sigma-update-trim-grid 2, which solves sigma once more at
# the run's final gammas and changes nothing else.
#
# Read: the level, median ln(sigma - 1) over the solved cells less the true
# median over the profiled ones; the products' medians against their true ones;
# the finished tables as in known_truth_release.R.
#
# RULE (fixed 2026-12-26, before any run). A second update is WARRANTED if the
# level's absolute error falls by 0.03 or more on average between the first
# solution and the one at u1's final gammas and rises in no world, and u2's
# products are no worse: sigma's error over cells at most 0.005 higher, the
# level of their opt_tariff closer to 0 by 0.03 or more, their r of sigma, gamma
# and opt_tariff not lower by more than 0.02. It is HARMFUL if the level's
# absolute error rises by 0.03 or more on average. NO DIFFERENCE otherwise. Only
# WARRANTED changes the pipeline.
#
# Usage (repo root; local, no EC2; ~35 min a world on one core, seconds to read):
#   Rscript validation/known_truth_sigma_second_update.R --out DIR [--run] [--seeds 20261021,20261022,20261023]
#       [--ncores 1] [--baci-run ../te_2pct/full] [--json results/known_truth_sigma_second_update.json] [--md docs/results/known_truth_sigma_second_update.md]
# DIR may be known_truth_sigma_target.R's, whose worlds it uses (--run makes missing ones). --baci-run reads BACI's own two levels
# again from the run on 2% of the products (scripts/subsample_runs.R); without it they stay as the record has them.
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KTU_FLAGS <- c("--shrinkage-lambda", "0.04", "--stage2a-lambda", "0.02", "--stage2-gamma-v-refresh", "3", "--stage2-sigma-update-trim-grid", "2")
KTU_ARMS <- list(u1 = KTU_FLAGS, u2 = c(KTU_FLAGS, "--stage2-sigma-update-passes", "2"))

#' One solution of sigma against the truth. @param p a profile (importer, good, sigma, status); @param truth ktt_truth() of known_truth_sigma_target.R.
ktu_level <- function(p, truth) {
  p <- as.data.table(p)[status %in% c("ok", "ceiling", "floor")]; p[, yt := truth$yt[match(paste(as.integer(importer), as.integer(good)), truth[, paste(importer, good)])]]; p <- p[is.finite(yt)]
  ok <- p[status == "ok"]; ok[, y := log(sigma - 1)]; g <- ok[, .(y = median(y), yt = median(yt)), by = good]
  data.table(level_sigma = 1 + exp(median(ok$y)), level_error = median(ok$y) - median(p$yt), at_cap = mean(p$status == "ceiling"), products_r = if (nrow(g) > 2L && sd(g$y) > 1e-8) cor(g$y, g$yt) else NA_real_, products_error = median(abs(g$y - g$yt)))
}

#' The rule. @param l one row per seed and solution ("first", "again"); @param s one row per seed and arm (known_truth_release.R's ktl_score()).
ktu_reading <- function(l, s) {
  a <- l[solution == "first"][order(seed)]; b <- l[solution == "again"][order(seed)]; u1 <- s[arm == "u1"][order(seed)]; u2 <- s[arm == "u2"][order(seed)]
  if (nrow(a) < 3L || !identical(a$seed, b$seed)) return(list(worlds = nrow(a), reading = "NOT READ"))
  d <- abs(b$level_error) - abs(a$level_error); better <- nrow(u2) == nrow(u1) && identical(u1$seed, u2$seed) && nrow(u2) >= 3L &&
    mean(u2$sigma_err - u1$sigma_err) <= 0.005 && mean(abs(u1$products_tariff_level) - abs(u2$products_tariff_level)) >= 0.03 && all(vapply(c("products_sigma_r", "products_gamma_r", "products_tariff_r"), function(k) mean(u2[[k]] - u1[[k]]) >= -0.02, logical(1)))
  list(worlds = nrow(a), level_error_first = mean(a$level_error), level_error_again = mean(b$level_error), change = mean(d), worse_in = sum(d > 0), products_no_worse = better,
       reading = if (mean(d) <= -0.03 && all(d <= 0) && better) "WARRANTED" else if (mean(d) >= 0.03) "HARMFUL" else "NO DIFFERENCE")
}

#' BACI's own two levels on the 2% subsample. With `run`, the folder `full` of scripts/subsample_runs.R: the level of the
#' run's one solution, and beside it the level at the final gammas from the committed census of the same run. Without it the
#' levels of the record `json` that is there already stay; NULL if there is none.
ktu_baci <- function(root, run = NULL, json = file.path(root, "results/known_truth_sigma_second_update.json")) {
  if (is.null(run)) return(if (file.exists(json)) jsonlite::fromJSON(json)$baci_2pct)
  f <- list.files(run, pattern = "_sigma_update_passes[.]csv$", full.names = TRUE); j <- file.path(root, "results/sigma_update_sensitivity_census_0181.json"); if (length(f) != 1L || !file.exists(j)) stop("--baci-run: no list of sigma's passes in ", run, ", or no ", j, call. = FALSE)
  p <- fread(f); cv <- jsonlite::fromJSON(j)$trim_grid$curve
  list(level_first = p$level_sigma[p$update_pass == 1L], level_again = as.numeric(cv$median_sigma[cv$threshold == "2"]), sources = c("the run full of scripts/subsample_runs.R", "results/sigma_update_sensitivity_census_0181.json"))
}

ktu_md <- function(l, s, r, b, meta) {
  f <- function(x, d = 2) ifelse(is.na(x), "--", formatC(x, digits = d, format = "f")); fs <- function(x, d = 2) ifelse(is.na(x), "--", sprintf(paste0("%+.", d, "f"), x)); nm <- c(stage1 = "Stage 1's", first = "solved once, as released", again = "again at the final gammas", second = "u2's second", third = "again at u2's final gammas"); an <- c(u1 = "solved once, as released", u2 = "solved twice")
  L <- c("solution of sigma", "level", "its error in ln(sigma - 1)", "products: r with the truth", "their median error", "cells at the cap"); row <- function(z, lab) sprintf("| %s | %s | %s | %s | %s | %.0f%% |", lab, f(z$level_sigma), fs(z$level_error), f(z$products_r), f(z$products_error), 100 * z$at_cap)
  m <- l[, lapply(.SD, mean), by = solution, .SDcols = c("level_sigma", "level_error", "products_r", "products_error", "at_cap")]; m <- m[order(match(solution, names(nm)))]
  sr <- function(z, lab) sprintf("| %s | %s | %s | %s | %s | %s | %s | %s |", lab, f(z$products_sigma_r), f(z$products_gamma_r), f(z$products_tariff_r), sprintf("%+.0f%%", 100 * (exp(z$products_tariff_level) - 1)), f(z$within_good_tariff_r), f(z$sigma_err), f(z$opt_tariff_err)); sm <- s[, lapply(.SD, mean), by = arm, .SDcols = c("products_sigma_r", "products_gamma_r", "products_tariff_r", "products_tariff_level", "within_good_tariff_r", "sigma_err", "opt_tariff_err")]
  c("# Sigma solved once or twice, at known truth (patch 0182)", "", sprintf("%d panels of `validation/known_truth_release.R` with BACI's kind of error; rev %s, %s. The arms, the definitions and the rule: the header of `validation/known_truth_sigma_second_update.R`.", length(unique(l$seed)), meta$git_rev, meta$timestamp), "",
    if (r$reading == "NOT READ") "**Rule not read**: it needs three panels." else sprintf("**A second update: %s.** The level of ln(sigma - 1) is off by %s when sigma is solved once and by %s when it is solved again at the final gammas; the error grows in %d of %d panels.%s", r$reading, fs(r$level_error_first), fs(r$level_error_again), r$worse_in, r$worlds, if (r$reading == "WARRANTED") "" else " Sigma stays solved once."), "",
    if (!is.null(b)) c(sprintf("On BACI's 2%% subsample the first solution is %s and the one at the final gammas %s, %s in ln(sigma - 1); on these panels the step is %s.", f(b$level_first), f(b$level_again), fs(log((b$level_again - 1) / (b$level_first - 1))), fs(mean(l[solution == "again"][order(seed)]$level_error - l[solution == "first"][order(seed)]$level_error))), ""),
    "Means over the panels:", "", sprintf("| %s |", paste(L, collapse = " | ")), "|---|---|---|---|---|---|", row(m, nm[m$solution]), "",
    "The finished tables, means over the panels:", "", "| sigma | products: r of sigma | of gamma | of opt_tariff | their opt_tariff's level | importers within a product: r of opt_tariff | sigma's error, cells | opt_tariff's |", "|---|---|---|---|---|---|---|---|", sr(sm, an[sm$arm]), "",
    "Panel by panel:", "", sprintf("| seed, %s |", paste(L, collapse = " | ")), "|---|---|---|---|---|---|", { z <- l[order(seed, match(solution, names(nm)))]; row(z, sprintf("%d, %s", z$seed, nm[z$solution])) })
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_sigma_second_update.R --out DIR [--run] [--seeds S,S,S] [--ncores 1]")
  seeds <- as.integer(strsplit(get_arg("--seeds", "20261021,20261022,20261023"), ",")[[1]]); ncores <- as.integer(get_arg("--ncores", "1")); run <- "--run" %in% args
  json <- get_arg("--json", file.path(root, "results/known_truth_sigma_second_update.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_sigma_second_update.md"))
  kt <- new.env(); sys.source(file.path(root, "validation/known_truth_stage2.R"), envir = kt); kt$kt_source(root, kt); sys.source(file.path(root, "R/sigma_update.R"), envir = kt)
  h <- new.env(); sys.source(file.path(root, "validation/known_truth_product_ranking.R"), envir = h); t <- new.env(); sys.source(file.path(root, "validation/known_truth_sigma_target.R"), envir = t); k <- new.env(); sys.source(file.path(root, "validation/known_truth_release.R"), envir = k)
  rd <- function(f) if (file.exists(f)) fread(f, colClasses = list(character = c("importer", "good"))) else NULL; lv <- list(); sc <- list()
  for (seed in seeds) {
    w <- if (run) t$ktt_world(out, seed, h, kt) else t$ktt_world_dir(out, seed); if (!file.exists(file.path(w, "truth.rds"))) { cat(seed, ": no world here (--run makes it)\n"); next }
    truth <- readRDS(file.path(w, "truth.rds")); tr <- t$ktt_truth(truth)
    for (a in names(KTU_ARMS)) {
      d <- file.path(w, a); b <- file.path(d, kt$KT_PREFIX); done <- file.exists(paste0(b, "_sigma_update_trimgrid.csv")) && file.exists(paste0(b, "_summary.txt"))
      if (run && !done) {
        cat(sprintf("[%s] %d %s\n", format(Sys.time(), "%H:%M:%S"), seed, a)); dir.create(d, showWarnings = FALSE); s1 <- file.path(w, "u1", paste0(kt$KT_PREFIX, c("_raw_cache.rds", "_feenstra_sigma.rds"))); if (a != "u1" && all(file.exists(s1))) file.copy(s1, d, overwrite = TRUE)
        kt$kt_run(root, file.path(w, "BACI_HS92_V202601"), d, KTU_ARMS[[a]], ncores, defaults_of = NULL); done <- TRUE
      }
      if (!done) next
      add <- function(what, p) if (!is.null(p)) lv[[length(lv) + 1L]] <<- data.table(seed = seed, arm = a, solution = what, ktu_level(p, tr))
      if (a == "u1") { s1t <- as.data.table(readRDS(paste0(b, "_fixed_sigma_pass1.rds"))); add("stage1", unique(s1t[, .(importer = as.character(importer), good = as.character(good), sigma)])[, status := "ok"]); add("first", rd(paste0(b, "_sigma_update_pass1.csv"))); add("again", rd(paste0(b, "_sigma_update_trimgrid.csv"))) }
      else { add("second", rd(paste0(b, "_sigma_update_pass2.csv"))); add("third", rd(paste0(b, "_sigma_update_trimgrid.csv"))) }
      sc[[length(sc) + 1L]] <- as.data.table(c(list(seed = seed, arm = a), k$ktl_score(d, truth, t, h, kt)))
    }
  }
  if (!length(lv)) stop("no finished run under ", out); l <- rbindlist(lv); s <- rbindlist(sc); r <- ktu_reading(l, s); b <- ktu_baci(root, get_arg("--baci-run"))
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "validation/known_truth_sigma_second_update.R", seeds = sort(unique(l$seed)), flags = paste(KTU_FLAGS, collapse = " "), git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, rule = r, baci_2pct = b, levels = l, runs = s), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ktu_md(l, s, r, b, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); cat(L[5:18], sep = "\n"); cat("\n->", md, "\n")
}
