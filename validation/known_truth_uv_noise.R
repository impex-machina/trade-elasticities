#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_uv_noise.R  (patch 0175)
#
# What one-off error in quantities does to the published sigma, gamma and
# opt_tariff, and what products of an annual and a three-year change
# (--stage2-moment-window 3) do about it, where the truth is known.
#
# Every other known-truth world is free of measurement error. Here
# validation/synthetic_baci.R multiplies each HS6 line's quantity by exp(e),
# e ~ N(0, s^2), new every year (values stay exact), and the whole pipeline
# runs on the result. The error enters the square of a unit value's annual
# change twice; the model reads it as price variation.
#
# Worlds: seeds x shock scales x noise, s = noise x scale, so a noise level is
# the same share of price variance at every scale. noise 0.1 gives annual
# unit-value changes, net of their importer-good-year mean, a first
# autocorrelation of about -0.26 and noise 0.2 about -0.41; BACI's is -0.29 on a
# public extract (all exporters to 55 African importers, 259 HS4 goods;
# docs/methodology/stage2_country.md, "Noise in unit values"). A seed's worlds
# share parameters, shocks, values and trade pattern, and two noise levels are
# the same draws, scaled.
# Arms, all on the world's own files:
#   shipped    the published configuration;
#   window     --stage2-moment-window 3, on the shipped arm's Stage-1 table;
#   window_s1  --stage2-moment-window 3 --stage1-moment-window 3 (only when named:
#              on seed 20261015 it did no better than window, see
#              docs/methodology/stage2_country.md).
#
# Metrics (published rows; medians over cells or directly estimated rows),
# each as a bias (signed) and an error (absolute), in logs: sigma - 1; the
# unshrunk sigma update; gamma; opt_tariff (the truth's uses the true gamma and
# sigma with the published exporters and weights). And within-cell r of ln gamma.
#
# RULE (fixed in patch 0175 with seed 20261015 seen and the seeds it is read on
# not yet run: 20261016 and 20261017, scales 1 and 3, noise 0, 0.1 and 0.2).
# The window PASSES if all three hold:
#   K1 sigma    its error is below the shipped arm's in at least 7 of the 8
#               noisy worlds;
#   K2 tariff   over the 8 noisy worlds its opt_tariff error is lower by at
#               least 0.05 on average, and higher by more than 0.10 in none;
#   K3 no noise over the 4 worlds without noise neither its sigma nor its
#               opt_tariff error is higher by more than 0.05 on average.
# PASS sends the flag to BACI (analysis/moment_window_census.R, then a 2% run);
# it does not change a default.
# --structure good_importer (goods and importers differ in gamma, as in
# known_truth_stage2.R) asks a further question, without a rule: does noise
# blur the differences BETWEEN goods, which is what the product table reports,
# and does the window cost any of them?
#
# Usage (repo root; local, no EC2; ~4-9 min per run on one core, 24 runs by
# default; finished runs under DIR are reused):
#   Rscript validation/known_truth_uv_noise.R --out DIR
#       [--seeds 20261016,20261017] [--scales 1,3] [--noise 0,0.1,0.2]
#       [--arms shipped,window] [--structure none] [--goods 12] [--ncores 1]
#       [--json results/known_truth_uv_noise.json] [--md docs/results/known_truth_uv_noise.md]
#   (under another --structure the default file names end in _<structure>)
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KTN_ARMS <- list(shipped   = character(),
                 window    = c("--stage2-moment-window", "3"),
                 window_s1 = c("--stage2-moment-window", "3", "--stage1-moment-window", "3"))

ktn_world_dir <- function(out, seed, scale, noise, structure = "none")
  file.path(out, sprintf("w%d_x%s_n%s%s", seed, format(scale), format(noise), if (identical(structure, "none")) "" else paste0("_", structure)))

#' Signed bias and absolute error of the published table, in logs.
#' @param opt_tariff_fun optimal_tariff() (R/utils_general.R).
ktn_accuracy <- function(tab, truth, opt_tariff_fun, is_est) {
  x <- as.data.table(tab); if ("trim_reason" %in% names(x)) x <- x[is.na(trim_reason)]
  for (k in c("importer", "exporter", "good")) set(x, j = k, value = as.character(x[[k]]))
  ts <- as.data.table(truth$sigma)[, .(importer = as.character(importer), good = as.character(good), st = sigma_true)]
  tg <- as.data.table(truth$gamma)[, .(importer = as.character(importer), exporter = as.character(exporter), good = as.character(good), gt = gamma_true)]
  e <- merge(merge(x[is_est(tier, convergence) & is.finite(gamma) & gamma > 0], tg, by = c("importer", "exporter", "good")), ts, by = c("importer", "good"))
  cells <- e[, .(s = sigma[1], su = if ("sigma_update" %in% names(e)) sigma_update[1] else NA_real_, st = st[1],
                 ot = opt_tariff[1], ott = opt_tariff_fun(gt, st[1], avg_trade)), by = .(importer, good)]
  lr <- function(a) log(a - 1)
  two <- function(d) { d <- d[is.finite(d)]; if (length(d)) c(stats::median(d), stats::median(abs(d))) else c(NA_real_, NA_real_) }
  s <- two(lr(cells$s) - lr(cells$st)); u <- two(lr(cells$su) - lr(cells$st)); g <- two(log(e$gamma / e$gt)); t <- two(log(cells$ot / cells$ott))
  list(sigma_bias = s[1], sigma_error = s[2], update_bias = u[1], update_error = u[2], gamma_bias = g[1], gamma_error = g[2],
       tariff_bias = t[1], tariff_error = t[2], sigma_median = stats::median(cells$s), gamma_median = stats::median(e$gamma),
       rows_estimated = nrow(e), cells = nrow(cells))
}

#' The rule of the header. @param runs one row per world and arm: seed, scale, noise, arm, sigma_error, tariff_error.
ktn_rule <- function(runs, arm = "window") {
  runs <- as.data.table(runs)
  arm_ <- arm
  w <- merge(runs[arm == arm_, .(seed, scale, noise, sw = sigma_error, tw = tariff_error)],
             runs[arm == "shipped", .(seed, scale, noise, s0 = sigma_error, t0 = tariff_error)], by = c("seed", "scale", "noise"))
  noisy <- w[noise > 0]; clean <- w[noise == 0]
  if (!nrow(noisy) || !nrow(clean)) return(list(arm = arm, verdict = "not measured"))
  need <- ceiling(7 / 8 * nrow(noisy))
  k1 <- sum(noisy$sw < noisy$s0); d <- noisy$tw - noisy$t0
  ds <- mean(clean$sw - clean$s0); dt <- mean(clean$tw - clean$t0)
  K1 <- k1 >= need; K2 <- mean(d) <= -0.05 && max(d) <= 0.10; K3 <- ds <= 0.05 && dt <= 0.05
  list(arm = arm, verdict = if (isTRUE(K1 && K2 && K3)) "PASSES" else "DOES NOT PASS",
       K1 = list(holds = isTRUE(K1), noisy_worlds = nrow(noisy), sigma_error_lower_in = k1, needed = need),
       K2 = list(holds = isTRUE(K2), tariff_error_change_mean = mean(d), tariff_error_change_max = max(d)),
       K3 = list(holds = isTRUE(K3), clean_worlds = nrow(clean), sigma_error_change = ds, tariff_error_change = dt))
}

#' Run the grid, reusing finished runs. @param kt the functions of validation/known_truth_stage2.R; @param uve unit_value_error() (analysis/moment_window_census.R).
ktn_grid <- function(root, out, seeds, scales, noises, arms, goods, ncores, kt, uve, structure = "none") {
  pre <- kt$KT_PREFIX; runs <- list(); worlds <- list(); st <- kt$KT_STRUCTURES[[structure]]
  if (is.null(st)) stop("unknown structure: ", structure, call. = FALSE)
  for (seed in seeds) for (sc in scales) for (nz in noises) {
    wdir <- ktn_world_dir(out, seed, sc, nz, structure); baci <- file.path(wdir, "BACI_HS92_V202601"); tpath <- file.path(wdir, "truth.rds")
    if (file.exists(tpath)) {
      truth <- readRDS(tpath)
      if (!isTRUE(all.equal(c(seed, sc, nz * sc, goods, st$good_sd, st$importer_sd, st$within_sd),
                            unlist(truth$meta[c("seed", "shock_scale", "uv_noise", "n_goods", "good_sd", "importer_sd", "within_sd")]), check.attributes = FALSE)))
        stop(wdir, " holds a world generated with other settings; delete it or choose another --out", call. = FALSE)
    } else {
      truth <- kt$make_synthetic_baci_dir(baci, n_goods = goods, seed = seed, shock_scale = sc, uv_noise = nz * sc,
                                          good_sd = st$good_sd, importer_sd = st$importer_sd, within_sd = st$within_sd)
      saveRDS(truth, tpath)
    }
    for (a in unique(c("shipped", arms))) {
      adir <- file.path(wdir, a); done <- file.path(adir, paste0(pre, "_summary.txt"))              # the runner's last file
      if (!file.exists(done)) {
        cat(sprintf("[%s] seed %d, scale %s, noise %s: %s\n", format(Sys.time(), "%H:%M:%S"), seed, format(sc), format(nz), a))
        dir.create(adir, recursive = TRUE, showWarnings = FALSE)
        if (a != "shipped") {
          carry <- c("_raw_cache.rds", if (a == "window") "_feenstra_sigma.rds")
          file.copy(file.path(wdir, "shipped", paste0(pre, carry)), adir, overwrite = TRUE)
        }
        kt$kt_run(root, baci, adir, KTN_ARMS[[a]], ncores)
      }
      tab <- readRDS(file.path(adir, paste0(pre, "_fixed_sigma.rds"))); m <- kt$kt_metrics(adir, truth)
      runs[[length(runs) + 1L]] <- c(list(seed = seed, scale = sc, noise = nz, arm = a), ktn_accuracy(tab, truth, kt$optimal_tariff, kt$is_estimated_row),
                                     m[c("within_r", "opt_tariff_r", "between_good_gamma_r", "between_good_tariff_r", "gamma_true_median")])
    }
    er <- uve(readRDS(file.path(wdir, "shipped", paste0(pre, "_raw_cache.rds"))))
    worlds[[length(worlds) + 1L]] <- c(list(seed = seed, scale = sc, noise = nz, dir = basename(wdir)), as.list(er[pairs == "all", .(variance, r1, r2, r3)]))
  }
  list(runs = rbindlist(runs, fill = TRUE), worlds = rbindlist(worlds))
}

ktn_md <- function(res, rule, rule_s1, meta) {
  structured <- !identical(meta$structure, "none")
  f <- function(x, d = 2) ifelse(is.na(x), "--", formatC(x, digits = d, format = "f")); fs <- function(x, d = 2) ifelse(is.na(x), "--", sprintf(paste0("%+.", d, "f"), x))
  be <- function(b, e) sprintf("%s (%s)", fs(b), f(e))
  r <- merge(res$runs, res$worlds[, .(seed, scale, noise, r1)], by = c("seed", "scale", "noise"))[order(scale, noise, seed, match(arm, names(KTN_ARMS)))]
  s <- res$runs[, lapply(.SD, stats::median, na.rm = TRUE), by = .(scale, noise, arm), .SDcols = c("sigma_bias", "sigma_error", "update_bias", "update_error", "gamma_bias", "gamma_error", "tariff_bias", "tariff_error", "within_r", "between_good_gamma_r", "between_good_tariff_r")][order(scale, noise, match(arm, names(KTN_ARMS)))]
  yn <- function(x) if (isTRUE(x)) "holds" else "fails"
  line <- function(z) if (identical(z$verdict, "not measured")) sprintf("- `%s`: not measured.", z$arm) else
    sprintf("- **`%s` %s.** K1 %s: sigma error below the shipped arm's in %d of %d noisy worlds (needed: %d). K2 %s: opt_tariff error changes by %s on average over them, %s at worst (needed: -0.05 or less, +0.10 at most). K3 %s: over the %d worlds without noise the sigma error changes by %s and the opt_tariff error by %s (needed: +0.05 at most).",
            z$arm, z$verdict, yn(z$K1$holds), z$K1$sigma_error_lower_in, z$K1$noisy_worlds, z$K1$needed, yn(z$K2$holds), fs(z$K2$tariff_error_change_mean, 3), fs(z$K2$tariff_error_change_max, 3),
            yn(z$K3$holds), z$K3$clean_worlds, fs(z$K3$sigma_error_change, 3), fs(z$K3$tariff_error_change, 3))
  c("# One-off error in quantities, and annual x three-year moments (patch 0175)", "",
    sprintf("Synthetic BACI worlds with a known truth (`validation/synthetic_baci.R`, %d goods, 15 countries, 1995-2024); seeds %s; the s.d. of the log error in each line's quantity is the noise level times the shock scale; rev %s, %s.",
            meta$goods, paste(meta$seeds, collapse = ", "), meta$git_rev, meta$timestamp), "",
    paste0("Arms: `shipped` is the published configuration; `window` adds `--stage2-moment-window 3`", if ("window_s1" %in% res$runs$arm) "; `window_s1` also builds Stage 1 from annual x three-year products" else "",
           ". Every entry is a bias with the median absolute error in parentheses, in logs, against the true value."), "",
    if (structured) c(sprintf("In these worlds ln gamma differs between goods and between importers (`--structure %s`); there is no rule for them. The last two columns are correlations across the %d goods with the true good-level values: of the log median gamma and of the mean ln opt_tariff.", meta$structure, meta$goods), "")
    else c("## The rule", "", "Fixed in the script's header before these worlds were run.", "", line(rule), if (!is.null(rule_s1)) line(rule_s1), ""),
    "## Medians over seeds", "",
    paste0("| shock scale | noise | arm | sigma - 1 | sigma update, before shrinkage | gamma | opt_tariff | within-cell r of ln gamma |", if (structured) " between-good r, gamma | between-good r, opt_tariff |"),
    paste0("|---|---|---|---|---|---|---|---|", if (structured) "---|---|"),
    paste0(sprintf("| %s | %s | %s | %s | %s | %s | %s | %s |", format(s$scale), format(s$noise), s$arm, be(s$sigma_bias, s$sigma_error), be(s$update_bias, s$update_error), be(s$gamma_bias, s$gamma_error),
                   be(s$tariff_bias, s$tariff_error), f(s$within_r)), if (structured) sprintf(" %s | %s |", f(s$between_good_gamma_r), f(s$between_good_tariff_r))), "",
    "## Every world", "",
    "Lag-1 autocorrelation: of the annual changes of HS4 unit values in the world's own data, net of their importer-good-year mean (`unit_value_error()`, `analysis/moment_window_census.R`).", "",
    "| seed | shock scale | noise | lag-1 autocorrelation | arm | sigma - 1 | gamma | opt_tariff | median sigma | median gamma (true) | rows estimated |", "|---|---|---|---|---|---|---|---|---|---|---|",
    sprintf("| %d | %s | %s | %s | %s | %s | %s | %s | %s | %s (%s) | %s |", r$seed, format(r$scale), format(r$noise), f(r$r1), r$arm, be(r$sigma_bias, r$sigma_error), be(r$gamma_bias, r$gamma_error),
            be(r$tariff_bias, r$tariff_error), f(r$sigma_median), f(r$gamma_median), f(r$gamma_true_median), format(r$rows_estimated, big.mark = ",")), "",
    "These worlds satisfy the model's assumptions apart from the error, which is independent across lines and years; BACI's may last longer or be larger for some pairs.")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  out <- get_arg("--out", NA_character_)
  if (is.na(out)) stop("usage: Rscript validation/known_truth_uv_noise.R --out DIR [--seeds a,b] [--scales 1,3] [--noise 0,0.1,0.2] [--arms shipped,window[,window_s1]] [--ncores N]")
  dir.create(out, recursive = TRUE, showWarnings = FALSE); out <- normalizePath(out, winslash = "/")
  num <- function(s) as.numeric(strsplit(s, ",")[[1]])
  seeds <- as.integer(num(get_arg("--seeds", "20261016,20261017"))); scales <- num(get_arg("--scales", "1,3")); noises <- num(get_arg("--noise", "0,0.1,0.2"))
  arms <- strsplit(get_arg("--arms", "shipped,window"), ",")[[1]]
  if (length(setdiff(arms, names(KTN_ARMS)))) stop("unknown arm(s): ", paste(setdiff(arms, names(KTN_ARMS)), collapse = ", "))
  goods <- as.integer(get_arg("--goods", "12")); ncores <- as.integer(get_arg("--ncores", "1"))
  structure <- get_arg("--structure", "none"); suf <- if (structure == "none") "" else paste0("_", structure)
  json <- get_arg("--json", file.path(root, sprintf("results/known_truth_uv_noise%s.json", suf))); md <- get_arg("--md", file.path(root, sprintf("docs/results/known_truth_uv_noise%s.md", suf)))
  kt <- new.env(); sys.source(file.path(root, "validation/known_truth_stage2.R"), envir = kt); kt$kt_source(root, kt)
  ce <- new.env(); sys.source(file.path(root, "analysis/moment_window_census.R"), envir = ce)
  t0 <- Sys.time()
  res <- ktn_grid(root, out, seeds, scales, noises, arms, goods, ncores, kt, ce$unit_value_error, structure)
  rule <- if (structure == "none") ktn_rule(res$runs, "window") else NULL
  rule_s1 <- if (structure == "none" && "window_s1" %in% arms) ktn_rule(res$runs, "window_s1") else NULL
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "validation/known_truth_uv_noise.R", seeds = seeds, scales = scales, noise = noises, arms = arms, structure = structure, goods = goods, git_rev = rev,
               timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), minutes = round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, rule = rule, rule_window_s1 = rule_s1, runs = res$runs, worlds = res$worlds), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  writeLines(enc2utf8(ktn_md(res, rule, rule_s1, meta)), md, useBytes = TRUE)
  cat(sprintf("%s%s -> %s, %s\n", if (is.null(rule)) paste("structure", structure) else paste("window:", rule$verdict), if (is.null(rule_s1)) "" else paste0(" | window_s1: ", rule_s1$verdict), md, json))
}
