#!/usr/bin/env Rscript
# ===========================================================================
# analysis/moment_window_census.R  (patch 0175)
#
# Is the error in BACI's unit values the kind --stage2-moment-window 3
# removes? A reading that re-estimates nothing.
#
# At known truth (validation/known_truth_uv_noise.R) products of an annual
# change and the three-year change around it give a better sigma and opt_tariff
# than products of annual changes when quantities carry one-off error. Whether
# BACI's error is one-off is a question about BACI:
#
#   1. The error. Annual changes of unit values, net of their importer-good-
#      year mean. A lasting price change leaves no autocorrelation; one-off
#      error of variance s^2 leaves -s^2 / (v + 2 s^2) at lag 1 (v the variance
#      of the true change) and nothing beyond. Error with persistence rho has
#      a second autocorrelation of rho times the first, and rho is also the
#      share of its effect that an annual x three-year product keeps.
#      A temporary PRICE change reverses the next year too, but it moves
#      trade: values are off by (1 - sigma) times the price for that year, so
#      the changes in value the year before and the year after a unit-value
#      change both have slope (1 - sigma) r1 on it (r1 the first
#      autocorrelation; about +0.45 at sigma 2.7 and r1 -0.27). An error in a
#      quantity moves no value: both slopes are 0. Trade that adjusts to a
#      price over two years gives a negative slope the year after only. The
#      slopes can reject the error explanation; they cannot prove it
#      (temporary supply and demand shocks can offset each other).
#   2. sigma at the published gammas, from both products, on one panel per
#      unit-value threshold. Described, not read. gamma is held at values
#      estimated from annual products, so this is not the level a
#      re-estimation would publish. If trade adjusts to prices over more than
#      a year, the annual x three-year products also pick up some of the
#      second year, so a higher sigma can be error removed, adjustment
#      included, or both. And a slope over the thresholds is no evidence
#      against the products: the trim selects on price changes, and in a
#      synthetic world with heavy-tailed one-off error their level still moved
#      by 0.16 in ln(sigma - 1) between 1.5 and 3 (annual products: 0.18).
#   3. Coverage. A year enters an annual x three-year product if the exporter
#      and its reference both have four consecutive years around it.
#
# --by-trim (patch 0176) stops after the error and tabulates it at five
# unit-value trims instead. A normal error of one size would look nearly the
# same at 2, 3 and none; one that is large in some years weighs more the
# looser the trim, and most of all in Stage 1, which has none. Described, not
# read
# (docs/methodology/stage2_country.md, "Noise in unit values").
#
# READINGS (fixed in patch 0175, before any of these numbers was computed on
# BACI; docs/next_session_queue.md):
#   error      ONE-OFF if the first autocorrelation is -0.10 or below, the
#              second is at most a quarter of it, and both value slopes are
#              within half of (1 - sigma) r1 of 0, sigma the published level;
#              NOT ONE-OFF otherwise (then the known-truth result does not
#              carry over and the flag stays off).
#   coverage   KEPT if the rows that stay directly estimated carry at least
#              95% of the directly estimated trade; LOST otherwise.
#
# Usage (repo root; local, no EC2; the 2% sample takes ~10-15 min, most of it
# reading the 30 yearly files -- a raw cache of a full-period run skips that):
#   Rscript analysis/moment_window_census.R --data ../BACI_HS92_V202601 [--raw-cache FILE]
#       [--table data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds]
#       [--product-sample 0.02] [--product-seed 20260926] [--thresholds 1.5,2,3,off] [--ncores 1]
#       [--md docs/results/moment_window_census.md] [--json results/moment_window_census.json]
#   --by-trim (with --data or --raw-cache alone; a few minutes on a 10% sample from a raw cache)
#       writes docs/results/unit_value_error_by_trim.md and its JSON, and nothing else
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

#' 1. The error in unit values: autocorrelations of their annual changes, and the slopes on them of the changes in
#' trade value the year before and the year after; over all pairs and by tercile of the pair's mean annual value.
#' @param raw (year, good, importer, exporter, cusval, quantity), one row per pair and year.
#' @param trim changes with |d ln p| at or above it are left out (NA = none), as in Stage 2.
#' @param min_exporters importer-good-years with fewer changes are left out (their mean is subtracted).
unit_value_error <- function(raw, trim = 2, min_exporters = 4L) {
  d <- as.data.table(raw)[cusval > 0 & quantity > 0, .(importer, exporter, good, year = as.integer(year), lv = log(cusval), lp = log(cusval / quantity))]
  setorder(d, importer, exporter, good, year)
  d[, `:=`(size = mean(exp(lv)), dp = lp - shift(lp), dv = lv - shift(lv), ok = year - shift(year) == 1L), by = .(importer, exporter, good)]
  d <- d[ok %in% TRUE]
  if (is.finite(trim)) d <- d[abs(dp) < trim]
  d[, `:=`(n = .N, p = dp - mean(dp), v = dv - mean(dv)), by = .(importer, good, year)]
  d <- d[n >= min_exporters]
  if (!nrow(d)) return(NULL)
  d[, `:=`(p1 = p[match(year + 1L, year)], p2 = p[match(year + 2L, year)], p3 = p[match(year + 3L, year)],
           v_next = v[match(year + 1L, year)], v_last = v[match(year - 1L, year)]), by = .(importer, exporter, good)]
  q <- unique(d[, .(importer, exporter, good, size)])
  d[, tercile := findInterval(size, stats::quantile(q$size, c(1/3, 2/3), names = FALSE)) + 1L]
  r <- function(a, b) { ok <- is.finite(b); if (sum(ok) < 3L) NA_real_ else stats::cor(a[ok], b[ok]) }
  slope <- function(y, x) { ok <- is.finite(y); if (sum(ok) < 3L) NA_real_ else stats::cov(y[ok], x[ok]) / stats::var(x[ok]) }
  one <- function(z, label) {
    r1 <- r(z$p, z$p1); r2 <- r(z$p, z$p2)
    list(pairs = label, changes = nrow(z), variance = stats::var(z$p), r1 = r1, r2 = r2, r3 = r(z$p, z$p3), persistence = r2 / r1,
         value_year_before = slope(z$v_last, z$p), value_year_after = slope(z$v_next, z$p), error_share = min(max(-2 * r1, 0), 1))
  }
  rbindlist(c(list(one(d, "all")), lapply(1:3, function(k) one(d[tercile == k], c("smallest third by value", "middle third", "largest third")[k]))))
}

#' (patch 0176) The error at different unit-value trims: annual changes of unit values net of their importer-good-year mean.
#' @return one row per trim: kept (share of all annual changes), changes, variance, r1, r2 (autocorrelations), and two
#'   estimates of the variance of lasting changes: lasting_annual (the variance plus twice the first autocovariance: exact
#'   without a trim, too high under one) and lasting_window (the mean annual x three-year product).
unit_value_error_by_trim <- function(raw, trims = c(1, 1.5, 2, 3, Inf), min_exporters = 4L) {
  d <- as.data.table(raw)[cusval > 0 & quantity > 0, .(good, importer, exporter, year = as.integer(year), lp = log(cusval / quantity))]
  setorder(d, good, importer, exporter, year); id <- rleidv(d, cols = c("good", "importer", "exporter")); y <- d$year; n <- nrow(d)
  d[, `:=`(id = id, dp = c(NA_real_, diff(lp)))]; d <- d[c(FALSE, id[-1L] == id[-n] & y[-1L] - y[-n] == 1L)]; d[, lp := NULL]; all <- nrow(d)
  rbindlist(lapply(trims, function(k) {
    z <- d[abs(dp) < k]; z[, `:=`(p = dp - mean(dp), m = .N), by = .(good, importer, year)]; z <- z[m >= min_exporters]; n <- nrow(z)
    nxt <- function(h) { o <- rep(NA_real_, n)                                  # the same pair's change h years on, at most h rows below
      for (j in seq_len(h)) { i <- seq_len(n) + j; ok <- i <= n; ok[ok] <- z$id[i[ok]] == z$id[ok] & z$year[i[ok]] - z$year[ok] == h; o[ok] <- z$p[i[ok]] }; o }
    p1 <- nxt(1L); p2 <- nxt(2L); prev <- c(NA_real_, z$p[-n]); prev[c(TRUE, is.na(p1[-n]))] <- NA_real_
    list(trim = k, kept = n / all, changes = n, variance = stats::var(z$p), r1 = stats::cor(z$p, p1, use = "complete.obs"), r2 = stats::cor(z$p, p2, use = "complete.obs"),
         lasting_annual = mean(z$p^2) + 2 * mean(z$p * p1, na.rm = TRUE), lasting_window = mean(z$p * (prev + z$p + p1), na.rm = TRUE))
  }))
}

#' The error reading of the header. @param e unit_value_error(); @param sigma_level the published level of sigma.
unit_value_error_reading <- function(e, sigma_level) {
  z <- as.data.table(e)[pairs == "all"]; price <- (1 - sigma_level) * z$r1
  a <- isTRUE(z$r1 <= -0.10); b <- isTRUE(z$r2 / z$r1 <= 0.25); k <- isTRUE(max(abs(c(z$value_year_before, z$value_year_after))) < abs(price) / 2)
  list(r1 = z$r1, persistence = z$r2 / z$r1, value_year_before = z$value_year_before, value_year_after = z$value_year_after, sigma_level = sigma_level,
       slope_if_prices = price, reverses = a, one_year = b, moves_no_value = k, reading = if (a && b && k) "ONE-OFF" else "NOT ONE-OFF")
}

#' 2. The sigma profile at held gammas, by product (window 1 / 3) and threshold.
#' @param cfg build_config() output for a country panel; @param raw the raw panel;
#' @param gam (importer, exporter, good, gamma, sigma): the published rows.
#' @return one row per cell, window and threshold: importer, good, sigma, status, window, threshold ("off" = untrimmed).
moment_window_profiles <- function(cfg, raw, gam, thresholds = c(1.5, 2, 3, NA), ncores = 1L) {
  gam <- as.data.table(gam); cells <- unique(gam[, .(importer, good, sigma)])
  cfg$use_regions <- FALSE; cfg$stage2_moment_window <- 3L
  out <- list()
  for (thr in thresholds) {
    cfg_t <- cfg; cfg_t$uv_outlier_threshold <- thr
    utils::capture.output(dt <- prepare_data(cfg_t, raw_cache = raw)$dt)        # carries the annual columns too
    cfg_t$sigma_lookup <- cells; cfg_t$sigma_fallback <- stats::median(cells$sigma)
    cfg_t$shrinkage_lambda <- 0; cfg_t$shrinkage_priors <- NULL
    for (w in c(1L, 3L)) {
      cfg_t$stage2_moment_window <- w
      p <- sigma_update_import(cfg_t, dt, gam, floor = 1.02, ceiling = cfg_t$stage1_sigma_cap, ncores = ncores, method = "closed")
      out[[length(out) + 1L]] <- p[, .(importer, good, sigma, status, window = w, threshold = if (is.na(thr)) "off" else format(thr))]
      cat(sprintf("  window %d, |d ln p| %s: %s cells profiled, median sigma (interior) %.3f\n", w, if (is.na(thr)) "untrimmed" else paste("<", format(thr)),
                  format(nrow(p), big.mark = ","), stats::median(p[status == "ok"]$sigma)))
    }
  }
  rbindlist(out)
}

#' sigma by product and threshold: trim_grid_reading() (sigma_update_sensitivity_census.R) for each, and the two compared.
moment_window_levels <- function(prof, trim_grid_reading) {
  tg <- lapply(c(`1` = 1L, `3` = 3L), function(w) trim_grid_reading(prof[window == w, .(importer, good, sigma, status, threshold)]))
  gap <- vapply(tg, function(z) { g <- z$between_1.5_and_3$level_gap; if (is.null(g)) NA_real_ else g }, 0)
  lr <- function(s) log(s - 1)
  m <- merge(prof[window == 1L & threshold == "2" & status == "ok", .(importer, good, s1 = sigma)],
             prof[window == 3L & threshold == "2" & status == "ok", .(importer, good, s3 = sigma)], by = c("importer", "good"))
  list(by_window = tg, gap_annual = gap[["1"]], gap_three_year = gap[["3"]],
       at_2 = list(cells = nrow(m), median_annual = stats::median(m$s1), median_three_year = stats::median(m$s3),
                   level_shift = stats::median(lr(m$s3)) - stats::median(lr(m$s1)), spearman = if (nrow(m) < 3L) NA_real_ else stats::cor(m$s1, m$s3, method = "spearman")))
}

#' 3. Directly estimated rows that keep min_years years in which they and their reference exporter have a three-year change.
#' @param dt a panel prepared with the window columns; @param tab published rows with tier, convergence, ref_exporter, total_trade.
moment_window_coverage <- function(dt, tab, min_years = 3L) {
  w <- dt[!is.na(lp_win), .(importer, exporter, good, t)]
  e <- as.data.table(tab)[is_estimated_row(tier, convergence) & exporter != ref_exporter]
  e[, id := .I]
  x <- merge(e[, .(id, importer, exporter, good, ref_exporter)], w, by = c("importer", "exporter", "good"), allow.cartesian = TRUE)
  x <- merge(x, w[, .(importer, ref_exporter = exporter, good, t)], by = c("importer", "ref_exporter", "good", "t"))
  n <- x[, .N, by = id]; e[, years := n$N[match(id, n$id)]]; e[is.na(years), years := 0L]
  keep <- e$years >= min_years; tr <- if ("total_trade" %in% names(e)) e$total_trade else e$avg_trade
  st <- sum(tr[keep], na.rm = TRUE) / sum(tr, na.rm = TRUE)
  list(rows = nrow(e), rows_kept = sum(keep), share_rows = mean(keep), share_trade = st, min_years = min_years,
       reading = if (st >= 0.95) "KEPT" else "LOST")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  data_dir <- get_arg("--data"); cache <- get_arg("--raw-cache"); by_trim <- "--by-trim" %in% args
  if (is.null(data_dir) && !(by_trim && !is.null(cache))) stop("usage: Rscript analysis/moment_window_census.R --data BACI_DIR [--raw-cache FILE] [--table RDS] [--product-sample 0.02] [--ncores N]")
  table_path <- get_arg("--table", file.path(root, "data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds"))
  if (!by_trim && !file.exists(table_path)) stop("no published table at ", table_path, " (--table)")
  frac <- as.numeric(get_arg("--product-sample", "0.02")); seed <- as.integer(get_arg("--product-seed", "20260926")); ncores <- as.integer(get_arg("--ncores", "1"))
  thr <- strsplit(get_arg("--thresholds", "1.5,2,3,off"), ",")[[1]]; thr <- ifelse(thr == "off", NA_real_, suppressWarnings(as.numeric(thr)))
  rec <- if (by_trim) "unit_value_error_by_trim" else "moment_window_census"
  md <- get_arg("--md", file.path(root, sprintf("docs/results/%s.md", rec))); js <- get_arg("--json", file.path(root, sprintf("results/%s.json", rec)))
  t0 <- Sys.time()
  utils::capture.output(source(file.path(root, "R", "feen94_het_baci.R")))
  for (f in c("parse_cli.R", "build_config.R")) source(file.path(root, "R", f))
  s <- new.env(); sys.source(file.path(root, "analysis/sigma_update_sensitivity_census.R"), envir = s)
  cfg <- build_config(parse_cli(c("--data", if (is.null(data_dir)) dirname(cache) else data_dir, "--out-dir", tempdir(), "--stage2-moment-window", "3"))); cfg$use_regions <- FALSE
  if (is.null(cache)) raw <- prepare_raw_data(cfg) else { cat("reading ", cache, "\n", sep = ""); raw <- as.data.table(readRDS(cache)) }
  if (frac < 1) { ps <- sample_products_universe(raw, frac, seed); setDT(raw); raw <- raw[good %in% ps$keep]
                  cat(sprintf("  %d of %d goods (frac %g, seed %d)\n", length(ps$keep), ps$n_universe, frac, seed)) }
  if (by_trim) {                                                                # patch 0176
    e <- unit_value_error_by_trim(raw); f <- function(x, d = 3) formatC(x, digits = d, format = "f")
    rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
    meta <- list(script = "analysis/moment_window_census.R --by-trim", goods = uniqueN(raw$good), product_sample = frac, product_seed = seed, years = range(raw$year), git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
    for (p in c(md, js)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
    write_json(list(meta = meta, by_trim = e[, trim := fifelse(is.finite(trim), vapply(trim, format, ""), "none")]), js, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
    writeLines(enc2utf8(c("# One-off error in unit values, by trim (patch 0176)", "",
      sprintf("%d goods (`--product-sample %g --product-seed %d`), years %d-%d; rev %s, %s. Annual changes of unit values net of their importer-good-year mean, cells of at least four exporters.", meta$goods, frac, seed, meta$years[1], meta$years[2], rev, meta$timestamp), "",
      "| trim, absolute d ln p below | changes kept | variance | lag 1 | lag 2 | variance of lasting changes: variance + 2 x first autocovariance | mean annual x three-year product |", "|---|---|---|---|---|---|---|",
      sprintf("| %s | %.1f%% | %s | %s | %s | %s | %s |", e$trim, 100 * e$kept, f(e$variance), f(e$r1), f(e$r2), f(e$lasting_annual), f(e$lasting_window)), "",
      "With a normal error of one size the rows for 2, 3 and none would be nearly the same. Without a trim the two estimates of the lasting variance agree if every change has a neighbour; under one the first is too high, because the trim drops the years in which a large error reverses.")), md, useBytes = TRUE)
    cat(paste(sprintf("|d ln p| < %s: variance %.3f, lag 1 %.3f, lasting %.3f / %.3f", e$trim, e$variance, e$r1, e$lasting_annual, e$lasting_window), collapse = "\n"), "\n -> ", md, "\n", sep = "")
    quit(save = "no", status = 0L)
  }
  raw[, good := as.character(good)]
  if (length(unique(raw$year)) < 25L) stop(sprintf("the raw panel has %d years: a cache cut to a year window? Use a full-period one or --data alone", uniqueN(raw$year)))
  tab <- as.data.table(readRDS(table_path)); for (k in c("importer", "exporter", "good", "ref_exporter")) set(tab, j = k, value = as.character(tab[[k]]))
  tab <- tab[good %in% unique(raw$good) & is.finite(gamma) & gamma > 0]; if ("trim_reason" %in% names(tab)) tab <- tab[is.na(trim_reason)]
  cat(sprintf("  published rows of these goods: %s\n", format(nrow(tab), big.mark = ",")))
  uve <- unit_value_error(raw); er <- unit_value_error_reading(uve, stats::median(unique(tab[, .(importer, good, sigma)])$sigma))
  prof <- moment_window_profiles(cfg, raw, tab[, .(importer, exporter, good, gamma, sigma)], thr, ncores)
  rd <- moment_window_levels(prof, s$trim_grid_reading)
  utils::capture.output(dt2 <- prepare_data(cfg, raw_cache = raw)$dt)
  cov <- moment_window_coverage(dt2, tab)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "analysis/moment_window_census.R", goods = uniqueN(raw$good), product_sample = frac, product_seed = seed, years = range(raw$year), table = basename(table_path),
               git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), minutes = round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1))
  for (p in c(md, js)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, error = c(er, list(by_size = uve)), levels = rd, coverage = cov), js, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  f <- function(x, d = 3) ifelse(is.na(x), "--", formatC(x, digits = d, format = "f")); n <- function(x) format(x, big.mark = ",")
  cv <- merge(rd$by_window[["1"]]$curve[, .(threshold, ok1 = ok, s1 = median_sigma, l1 = level_ln)], rd$by_window[["3"]]$curve[, .(threshold, ok3 = ok, s3 = median_sigma, l3 = level_ln)], by = "threshold")
  o <- suppressWarnings(as.numeric(cv$threshold)); o[cv$threshold == "off"] <- Inf; cv <- cv[order(o)]
  L <- c("# Annual x three-year moments on BACI, gammas held (patch 0175)", "",
         sprintf("%d goods (`--product-sample %g --product-seed %d`), years %d-%d, published table `%s`; rev %s, %s, %.1f min. Rules: the header of `analysis/moment_window_census.R`, fixed before the numbers.",
                 meta$goods, frac, seed, meta$years[1], meta$years[2], meta$table, rev, meta$timestamp, meta$minutes), "",
         "## 1. The error in unit values", "",
         "Annual changes (|d ln p| < 2) net of their importer-good-year mean. Persistence is the second autocorrelation over the first. The value columns are the slopes, on a unit-value change, of the change in trade value the year before and the year after it: 0 for an error in the quantity, (1 - sigma) times the first autocorrelation for a temporary price change.", "",
         "| pairs | changes | variance | lag 1 | lag 2 | lag 3 | persistence | value, year before | value, year after | error share of the variance, if one-off |", "|---|---|---|---|---|---|---|---|---|---|",
         sprintf("| %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |", uve$pairs, n(uve$changes), f(uve$variance), f(uve$r1), f(uve$r2), f(uve$r3), f(uve$persistence, 2),
                 f(uve$value_year_before), f(uve$value_year_after), f(uve$error_share, 2)), "",
         sprintf("**Error: %s.** First autocorrelation %s (needed: -0.10 or below); persistence %s (0.25 or below); value slopes %s and %s (within %s of 0, half the %s that temporary price changes would give at the published sigma level %s).",
                 er$reading, f(er$r1), f(er$persistence, 2), f(er$value_year_before), f(er$value_year_after), f(abs(er$slope_if_prices) / 2), f(er$slope_if_prices), f(er$sigma_level)), "",
         "## 2. sigma at the published gammas (described, not read)", "",
         "| unit-value threshold | annual: interior cells | median sigma | level ln(sigma - 1) | annual x three-year: interior cells | median sigma | level ln(sigma - 1) |", "|---|---|---|---|---|---|---|",
         sprintf("| %s | %s | %s | %s | %s | %s | %s |", cv$threshold, n(cv$ok1), f(cv$s1), f(cv$l1), n(cv$ok3), f(cv$s3), f(cv$l3)), "",
         sprintf("At the shipped threshold, on the %s cells interior under both: median sigma %s with annual products and %s with annual x three-year products (level shift %s in ln(sigma - 1), Spearman %s). Between 1.5 and 3 the level moves by %s and %s.",
                 n(rd$at_2$cells), f(rd$at_2$median_annual), f(rd$at_2$median_three_year), f(rd$at_2$level_shift), f(rd$at_2$spearman), f(rd$gap_annual), f(rd$gap_three_year)), "",
         "## 3. Coverage", "",
         sprintf("**Coverage: %s.** %s of %s directly estimated rows (%.1f%%) keep %d years in which the exporter and its reference both have a three-year change; they carry %.1f%% of the directly estimated trade (the rule asks for at least 95%%). The others would be imputed.",
                 cov$reading, n(cov$rows_kept), n(cov$rows), 100 * cov$share_rows, cov$min_years, 100 * cov$share_trade))
  writeLines(enc2utf8(L), md, useBytes = TRUE)
  cat(sprintf("error: %s (lag 1 %.2f, persistence %.2f, value slopes %.2f and %.2f) | coverage: %s (%.1f%% of rows, %.1f%% of trade) | sigma at the published gammas %.2f -> %.2f -> %s, %s\n",
              er$reading, er$r1, er$persistence, er$value_year_before, er$value_year_after, cov$reading, 100 * cov$share_rows, 100 * cov$share_trade, rd$at_2$median_annual, rd$at_2$median_three_year, md, js))
}
