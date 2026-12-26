#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_sigma_track.R  (patch 0177)
#
# The published gammas beside a sigma solved from moments that carry no
# one-off quantity error (scripts/apply_sigma_track.R), where the truth is
# known. Three tables of every world are scored against it:
#   published  the shipped configuration;
#   flag       all of Stage 2 on annual x three-year products
#              (--stage2-moment-window 3), gammas included;
#   track      the published table with the flag's sigma, its optimal tariffs
#              recomputed, its gammas untouched.
# Nothing is estimated for them: the worlds and both runs come from the --out
# folders of validation/known_truth_uv_noise.R (normal error in every year;
# --gap-share: thin exporters with gaps) and
# validation/known_truth_product_ranking.R (error of BACI's kind).
#
# Metrics, medians in absolute value and in logs: sigma - 1 over cells and
# opt_tariff over cells; for products, the correlation of the median
# opt_tariff with the true one and its level (median log ratio).
#
# RULE (fixed 2026-12-24, after the three worlds with BACI's kind of error had
# suggested the track and before any other world was read this way). On the ten
# other worlds with error whose products do not differ by design (seeds
# 20261016 and 20261017: normal error of 0.1 and 0.2 at shock scales 1 and 3,
# and the two with gaps) the track is CONFIRMED if
#   T1 its sigma error is below the published one's in at least 9 of the 10;
#   T2 its opt_tariff error is above the published one's by at most 0.01 on
#      average and by more than 0.03 in none;
#   T3 its products' r of opt_tariff is below the published one's by at most
#      0.01 on average.
# The worlds without error, and those with products that differ by design
# (_good_importer), are described.
#
# The run that gives the sigma can be short: the profile needs gammas, not
# gammas at their fixed point. --run-sigma makes it as it would be made on
# BACI, from the world's published Stage 1:
#   --stage2-moment-window 3 --stage2-sigma-only --stage2-gamma-v-passes 1
# RULE (fixed 2026-12-24 before it was run): one pass is enough if in each
# world with BACI's kind of error the level, the median of ln(sigma - 1), is
# within 0.02 of the three-pass run's and the shrunk sigma's error within 0.01.
#
# Usage (repo root; seconds, plus ~5-10 min a world on one core with --run-sigma):
#   Rscript validation/known_truth_sigma_track.R --worlds DIR[,DIR...] [--run-sigma] [--ncores 1]
#       [--json results/known_truth_sigma_track.json] [--md docs/results/known_truth_sigma_track.md]
# DIR: the --out folder of one of the two harnesses.
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

#' What a world's folder name says about it; NULL for a folder that is not a world.
kst_world <- function(name) {
  if (grepl("^s[0-9]+_c[0-9]+_(baci|none)$", name)) return(list(seed = as.integer(sub("^s([0-9]+)_.*$", "\\1", name)), error = if (endsWith(name, "baci")) "BACI's kind" else "none", products = TRUE, read = FALSE))
  if (!grepl("^w[0-9]+_x[0-9.]+_n[0-9.]+(_good_importer)?(_gaps)?$", name)) return(NULL)
  s <- as.numeric(sub("^.*_n([0-9.]+).*$", "\\1", name)); gi <- grepl("_good_importer", name); gap <- grepl("_gaps$", name)
  list(seed = as.integer(sub("^w([0-9]+)_.*$", "\\1", name)), error = if (s == 0) "none" else sprintf("normal, %g x scale %s%s", s, sub("^.*_x([0-9.]+)_.*$", "\\1", name), if (gap) ", gaps" else ""), products = gi, read = s > 0 && !gi)
}

#' One table against the truth. @param tab a Stage-2b table; @param truth list(sigma, gamma);
#' @param products ktp_products() and @param scores ktp_scores() of validation/known_truth_product_ranking.R; @param ot_fun optimal_tariff().
kst_score <- function(tab, truth, products, scores, ot_fun) {
  key <- c("importer", "exporter", "good"); x <- as.data.table(tab); if ("trim_reason" %in% names(x)) x <- x[is.na(trim_reason)]; x <- copy(x); for (k in key) set(x, j = k, value = as.character(x[[k]]))
  g <- as.data.table(truth$gamma)[, .(importer = as.character(importer), exporter = as.character(exporter), good = as.character(good), gt = gamma_true)]; s <- as.data.table(truth$sigma)[, .(importer = as.character(importer), good = as.character(good), st = sigma_true)]
  m <- merge(merge(x[tier < 3 & convergence == 0 & is.finite(gamma) & gamma > 0], g, by = key), s, by = c("importer", "good"))
  cl <- m[, .(s = sigma[1], st = st[1], ot = opt_tariff[1], tt = ot_fun(gt, st[1], avg_trade)), by = .(importer, good)]; p <- scores(products(tab, truth, ot_fun))
  list(sigma_error = cl[, stats::median(abs(log((s - 1) / (st - 1))))], sigma_bias = cl[, stats::median(log((s - 1) / (st - 1)))], tariff_error = cl[is.finite(ot), stats::median(abs(log(ot / tt)))], product_r = p$tariff_r, product_level = p$tariff_level, gamma_r = p$gamma_r)
}

#' The rule of the header. @param w one row per world: read, and <metric>_<table> columns.
kst_reading <- function(w) {
  r <- w[read == TRUE]; if (nrow(r) < 10L) return(list(worlds = nrow(r), reading = "NOT READ"))
  t1 <- sum(r$sigma_error_track < r$sigma_error_published); d2 <- r$tariff_error_track - r$tariff_error_published; d3 <- r$product_r_track - r$product_r_published
  ok <- c(T1 = t1 >= ceiling(0.9 * nrow(r)), T2 = mean(d2) <= 0.01 && max(d2) <= 0.03, T3 = mean(d3) >= -0.01)
  list(worlds = nrow(r), T1 = t1, T2_mean = mean(d2), T2_worst = max(d2), T3_mean = mean(d3), passed = as.list(ok), reading = if (all(ok)) "CONFIRMED" else "NOT CONFIRMED")
}

kst_md <- function(w, rd, one, meta) {
  f <- function(x, d = 2) ifelse(is.na(x), "--", formatC(x, digits = d, format = "f")); fs <- function(x, d = 2) ifelse(is.na(x), "--", sprintf(paste0("%+.", d, "f"), x))
  row <- function(z) sprintf("| %d | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |", z$seed, z$error, f(z$sigma_error_published), f(z$sigma_error_flag), f(z$sigma_error_track), f(z$tariff_error_published), f(z$tariff_error_flag), f(z$tariff_error_track),
                             ifelse(z$products, f(z$product_r_published), "--"), ifelse(z$products, f(z$product_r_flag), "--"), ifelse(z$products, f(z$product_r_track), "--"), ifelse(z$products, fs(z$product_level_published), "--"), ifelse(z$products, fs(z$product_level_track), "--"))
  w <- w[order(match(sub(",.*$", "", error), c("BACI's kind", "normal", "none")), products == FALSE, seed)]; bk <- w[error == "BACI's kind"]
  c("# Published gammas beside a sigma from moments without one-off error, at known truth (patch 0177)", "",
    sprintf("%d worlds of `validation/known_truth_uv_noise.R` and `validation/known_truth_product_ranking.R`; rev %s, %s. The three tables, the metrics and the rules: the header of `validation/known_truth_sigma_track.R`.", nrow(w), meta$git_rev, meta$timestamp), "",
    if (rd$reading == "NOT READ") sprintf("**Not read**: %d of the ten worlds the rule is read on.", rd$worlds) else
      sprintf("**%s** on the %d worlds the rule is read on. T1: its sigma error is below the published one's in %d. T2: its opt_tariff error less the published one's is %s on average and %s at worst. T3: its products' r of opt_tariff less the published one's is %s on average.", rd$reading, rd$worlds, rd$T1, fs(rd$T2_mean, 3), fs(rd$T2_worst, 3), fs(rd$T3_mean, 3)), "",
    if (nrow(bk)) c(sprintf("On the %d worlds with BACI's kind of error, which suggested it, means of published, flag and track: sigma error %s, %s and %s; cells' opt_tariff error %s, %s and %s; products' r of opt_tariff %s, %s and %s; its level %s, %s and %s.", nrow(bk),
      f(mean(bk$sigma_error_published)), f(mean(bk$sigma_error_flag)), f(mean(bk$sigma_error_track)), f(mean(bk$tariff_error_published), 3), f(mean(bk$tariff_error_flag), 3), f(mean(bk$tariff_error_track), 3),
      f(mean(bk$product_r_published)), f(mean(bk$product_r_flag)), f(mean(bk$product_r_track)), fs(mean(bk$product_level_published)), fs(mean(bk$product_level_flag)), fs(mean(bk$product_level_track))), ""),
    "p, f and t: published, flag and track. Errors are median absolute ones, in logs. Products only where they differ by design.", "",
    "| seed | error | sigma - 1: p | f | t | cells' opt_tariff: p | f | t | products' r of opt_tariff: p | f | t | its level: p | t |", "|---|---|---|---|---|---|---|---|---|---|---|---|---|", vapply(seq_len(nrow(w)), function(i) row(w[i]), ""), "",
    if (!is.null(one)) c("## One pass instead of three", "", sprintf("**%s.** The run that gives the sigma, from the published Stage 1, with one Stage-2b pass, against the three passes of the flag's run:", if (all(one$ok)) "One pass is enough" else "One pass is not enough"), "",
      "| seed | level, one pass | three passes | error of the shrunk sigma, one pass | three passes |", "|---|---|---|---|---|", sprintf("| %d | %s | %s | %s | %s |", one$seed, f(one$level_1, 3), f(one$level_3, 3), f(one$error_1, 3), f(one$error_3, 3)), ""),
    "The track repairs sigma and leaves the rest where it was: the published gammas keep what error does to them, and so does the level of opt_tariff. Using the new moments for the gammas too lowers the cells' opt_tariff error further and, where products differ, ranks them worse.")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  dirs <- get_arg("--worlds"); if (is.null(dirs)) stop("usage: Rscript validation/known_truth_sigma_track.R --worlds DIR[,DIR...] [--run-sigma] [--ncores 1]")
  json <- get_arg("--json", file.path(root, "results/known_truth_sigma_track.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_sigma_track.md")); ncores <- as.integer(get_arg("--ncores", "1"))
  kt <- new.env(); sys.source(file.path(root, "validation/known_truth_stage2.R"), envir = kt); kt$kt_source(root, kt); sys.source(file.path(root, "R/sigma_update.R"), envir = kt); h <- new.env(); sys.source(file.path(root, "validation/known_truth_product_ranking.R"), envir = h)
  P <- kt$KT_PREFIX; out <- list(); one <- list()
  for (w in unlist(lapply(strsplit(dirs, ",")[[1]], list.dirs, recursive = FALSE))) {
    k <- kst_world(basename(w)); need <- file.path(w, c("truth.rds", file.path("shipped", paste0(P, "_fixed_sigma.rds")), file.path("window", paste0(P, c("_fixed_sigma.rds", "_sigma_update_pass1.csv")))))
    if (is.null(k) || !all(file.exists(need))) next
    truth <- readRDS(need[1]); a <- as.data.table(readRDS(need[2])); b <- as.data.table(readRDS(need[3])); prof <- fread(need[4], colClasses = list(character = c("importer", "good")))
    s <- lapply(list(published = a, flag = b, track = kt$apply_sigma_track(a, prof)$table), kst_score, truth = truth, products = h$ktp_products, scores = h$ktp_scores, ot_fun = kt$optimal_tariff)
    out[[length(out) + 1L]] <- as.data.table(c(list(world = basename(w)), k, unlist(lapply(names(s), function(n) stats::setNames(s[[n]], paste0(names(s[[n]]), "_", n))), recursive = FALSE)))
    if (k$error == "BACI's kind") {
      d <- file.path(w, "sigma_run"); f1 <- file.path(d, paste0(P, "_sigma_update_pass1.csv"))
      if (!file.exists(f1) && "--run-sigma" %in% args) {
        cat(sprintf("[%s] %s: the sigma run\n", format(Sys.time(), "%H:%M:%S"), basename(w))); dir.create(d, showWarnings = FALSE)
        file.copy(file.path(w, "shipped", paste0(P, c("_raw_cache.rds", "_feenstra_sigma.rds"))), d, overwrite = TRUE)
        log <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), c(shQuote(file.path(root, "scripts/run_estimation.R")), "--data", shQuote(file.path(w, "BACI_HS92_V202601")), "--out-dir", shQuote(d), "--ncores", ncores, "--defaults-of", "v0.15.0", "--stage2-moment-window", "3", "--stage2-sigma-only", "--stage2-gamma-v-passes", "1"), stdout = TRUE, stderr = TRUE))
        if (!file.exists(f1)) stop("the sigma run failed:\n", paste(utils::tail(log, 20), collapse = "\n"))
      }
      if (file.exists(f1)) {
        ts <- as.data.table(truth$sigma)[, .(k = paste(as.integer(as.character(importer)), as.integer(as.character(good))), st = sigma_true)]
        rd1 <- function(p) { x <- copy(p); m <- match(paste(as.integer(x$importer), as.integer(x$good)), ts$k); c(level = stats::median(log(x$sigma[x$status == "ok"] - 1)), error = stats::median(abs(log((x$sigma_shrunk - 1) / (ts$st[m] - 1))), na.rm = TRUE)) }
        u <- rd1(fread(f1, colClasses = list(character = c("importer", "good")))); v <- rd1(prof)
        one[[length(one) + 1L]] <- data.table(seed = k$seed, level_1 = u[["level"]], level_3 = v[["level"]], error_1 = u[["error"]], error_3 = v[["error"]], ok = abs(u[["level"]] - v[["level"]]) < 0.02 && abs(u[["error"]] - v[["error"]]) < 0.01)
      }
    }
  }
  if (!length(out)) stop("no world with a published and a flag run under ", dirs)
  w <- rbindlist(out); one <- if (length(one)) rbindlist(one) else NULL; rd <- kst_reading(w)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "validation/known_truth_sigma_track.R", git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, reading = rd, worlds = w, one_pass = one), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  writeLines(enc2utf8(kst_md(w, rd, one, meta)), md, useBytes = TRUE)
  cat(sprintf("%s on %d worlds%s -> %s\n", rd$reading, rd$worlds, if (is.null(one)) "" else sprintf("; one pass %s", if (all(one$ok)) "is enough" else "is not enough"), md))
}
