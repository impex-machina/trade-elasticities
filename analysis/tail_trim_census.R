#!/usr/bin/env Rscript
# ============================================================================
# analysis/tail_trim_census.R  (patch 0183, fresh-eyes audit of 2026-12-22)
#
# Two things about the published Stage-2b table that the README did not say.
#
# 1. What the tail trim does to a cell. It takes out the lowest and the highest
#    0.5% of the directly estimated gammas of the whole table, whatever the
#    exporter's size. Cells here: importer x good with at least one directly
#    estimated row before the trim. The tariff without the trim is the same
#    formula at the same sigma with the flagged rows put back; they stay in the
#    table with trim_reason set (--stage2-trim-action flag).
# 2. How far from the prior a row with a ridge weight near 1 can lie.
#    gamma_shrink_wt is the ridge's share of the curvature at the estimate:
#    where the moments are flat it is near 1, also when they pull gamma far from
#    the prior. The prior is the gamma of the good's Tier-3 rows. A good whose
#    estimated rows all lack a standard error has no weight (goods_without_weight).
#
# The published tariff is rebuilt from the published gammas on the way; the
# largest relative difference is in the record and should be zero.
#
# Usage (repo root; local, no EC2, under a minute; on each release through
# scripts/refresh_table_censuses.R):
#   Rscript analysis/tail_trim_census.R --stage2b PATH [--label v0160]
#       [--out results/tail_trim_census_v0160.json] [--md docs/results/tail_trim_census_v0160.md]
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

#' @param t a Stage-2b table with importer, exporter, good, sigma, gamma, avg_trade, tier, convergence, opt_tariff, gamma_shrink_wt, trim_reason.
#' @param is_est is_estimated_row() of R/utils_general.R.
#' @return list(trim, ridge); shares are fractions, distances are |ln gamma - ln prior|.
tail_trim_census <- function(t, is_est, high = 0.9, low = 0.5) {
  need <- c("importer", "good", "sigma", "gamma", "avg_trade", "tier", "convergence", "opt_tariff", "gamma_shrink_wt", "trim_reason"); miss <- setdiff(need, names(t))
  if (length(miss)) stop("tail_trim_census(): missing columns: ", paste(miss, collapse = ", "))
  d <- as.data.table(t)[is_est(tier, convergence) & is.finite(gamma) & gamma > 0, .(importer, good, sigma, gamma, a = avg_trade, ot = opt_tariff, w = gamma_shrink_wt, cut = !is.na(trim_reason), why = trim_reason)]
  d[, `:=`(k = a / (1 + gamma * sigma), kg = a * gamma / (1 + gamma * sigma))]; setorder(d, importer, good, -a)
  c1 <- d[, .(all_n = sum(kg), all_d = sum(k), pub_n = sum(kg[!cut]), pub_d = sum(k[!cut]), n_cut = sum(cut), top = cut[1L], ot = ot[!cut][1L], a = sum(a), a_hi = sum(a[why %in% "gamma_hi"]), a_lo = sum(a[why %in% "gamma_lo"])), by = .(importer, good)]
  c1[, `:=`(without = all_n / all_d, with = fifelse(pub_d > 0, pub_n / pub_d, NA_real_))]; touched <- c1[n_cut > 0L]; s <- touched[!is.na(with), abs(log(without / with))]; far <- !is.na(touched$with) & abs(log(touched$without / touched$with)) > 0.1; q <- function(v, p) if (length(v)) unname(stats::quantile(v, p, na.rm = TRUE)) else NA_real_
  trim <- list(rows_flagged = sum(d$cut), rows_high = sum(d$why %in% "gamma_hi"), rows_low = sum(d$why %in% "gamma_lo"), cells = nrow(c1), cells_touched = nrow(touched), share_touched = nrow(touched) / nrow(c1),
               cells_largest_out = sum(c1$top), share_largest_out = mean(c1$top), cells_moved = sum(far), share_moved = sum(far) / nrow(c1), trade_share_moved = sum(touched$a[far]) / sum(c1$a), cells_left_without = sum(is.na(c1$with)),
               abs_dln_p50 = q(s, 0.5), abs_dln_p90 = q(s, 0.9), tariff_median_with = q(c1$with, 0.5), tariff_median_without = q(c1$without, 0.5), trade_share_high = sum(c1$a_hi) / sum(c1$a), trade_share_low = sum(c1$a_lo) / sum(c1$a),
               rebuilt_max_diff = max(abs(c1$with - c1$ot) / pmax(1, abs(c1$ot)), na.rm = TRUE), tariff_max_published = max(d$ot[!d$cut], na.rm = TRUE), tariff_max_flagged = if (any(d$cut)) max(d$ot[d$cut], na.rm = TRUE) else NA_real_)
  p <- as.data.table(t)[tier %in% 3L & is.finite(gamma) & gamma > 0, .(prior = gamma[1L]), by = good]; r <- merge(d[is.finite(w)], p, by = "good"); r[, dist := abs(log(gamma / prior))]; kept <- r[cut == FALSE]; h <- kept[w >= high]; o <- r[cut == TRUE]
  ridge <- list(high = high, low = low, rows = nrow(kept), rows_high = nrow(h), share_high = nrow(h) / nrow(kept), dist_p50 = q(h$dist, 0.5), dist_p90 = q(h$dist, 0.9), dist_p99 = q(h$dist, 0.99), share_beyond_2x = mean(h$dist > log(2)),
                dist_low_p50 = q(kept[w < low]$dist, 0.5), flagged = nrow(o), flagged_high = sum(o$w >= high), flagged_high_dist_p50 = q(o[w >= high]$dist, 0.5), goods_without_prior = length(setdiff(unique(d$good), p$good)), goods_without_weight = length(setdiff(unique(d$good), d[is.finite(w), unique(good)])))
  list(trim = trim, ridge = ridge)
}

ttc_md <- function(x, meta) {
  z <- x$trim; r <- x$ridge; fi <- function(v) format(v, big.mark = ",", scientific = FALSE); pc <- function(v, d = 1) sprintf("%.*f%%", d, 100 * v); up <- function(v) pc(exp(v) - 1); f3 <- function(v) sprintf("%.3f", v)
  c(sprintf("# What the tail trim does to a cell, and what a ridge weight near 1 means (%s)", meta$label), "", sprintf("Table `%s` (sha256 %s...; rev %s, %s). Definitions: the header of `analysis/tail_trim_census.R`.", meta$stage2b, substr(meta$stage2b_sha256, 1, 16), meta$git_rev, meta$timestamp), "",
    sprintf("- The trim takes %s rows out of %s cells with an estimate, %s at the low end and %s at the high one; they carry %s and %s of the trade of the directly estimated rows.", fi(z$rows_flagged), fi(z$cells), fi(z$rows_low), fi(z$rows_high), pc(z$trade_share_low), pc(z$trade_share_high)),
    sprintf("- It reaches %s cells (%s), takes out the largest supplier in %s (%s) and leaves %s without an estimate.", fi(z$cells_touched), pc(z$share_touched), fi(z$cells_largest_out), pc(z$share_largest_out), fi(z$cells_left_without)),
    sprintf("- It moves `opt_tariff` by more than 10%% in %s cells (%s, with %s of trade); in a cell it reaches by a factor of %.2f at the median and %.2f at the 90th percentile. The median over all cells is %s with the trim and %s without.", fi(z$cells_moved), pc(z$share_moved), pc(z$trade_share_moved), exp(z$abs_dln_p50), exp(z$abs_dln_p90), f3(z$tariff_median_with), f3(z$tariff_median_without)),
    sprintf("- `opt_tariff` rebuilt from the published rows: largest relative difference %.1e. Its maximum is %.1f on published rows and %.1f on flagged ones, which keep the cell's value from before the trim.", z$rebuilt_max_diff, z$tariff_max_published, z$tariff_max_flagged), "",
    sprintf("- %s of the %s published rows with a ridge weight have one of %.1f or more. Half of these lie within %s of the good's prior and 90%% within %s; %s are more than a factor of two away. Below a weight of %.1f half are more than %s away.", pc(r$share_high), fi(r$rows), r$high, up(r$dist_p50), up(r$dist_p90), pc(r$share_beyond_2x), r$low, up(r$dist_low_p50)),
    sprintf("- Of the %s flagged rows with a weight, %s have one of %.1f or more, and lie a factor of %.0f from the prior at the median.", fi(r$flagged), fi(r$flagged_high), r$high, exp(r$flagged_high_dist_p50)), "")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default) { w <- which(args == flag); if (length(w) == 1L && length(args) > w) args[w + 1L] else default }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  s2b <- get_arg("--stage2b", "data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds"); label <- get_arg("--label", "run")
  out <- get_arg("--out", sprintf("results/tail_trim_census_%s.json", label)); md <- get_arg("--md", sprintf("docs/results/tail_trim_census_%s.md", label))
  if (!file.exists(s2b)) stop("Stage-2b table not found: ", s2b)
  u <- new.env(); for (f in c("utils_general.R", "country_table.R")) sys.source(file.path(root, "R", f), envir = u)
  sha <- function(p) { con <- file(p, "rb"); on.exit(close(con)); tolower(unclass(as.character(openssl::sha256(con)))) }
  t <- u$read_country_table(s2b); x <- tail_trim_census(t, u$is_estimated_row)
  meta <- list(stage2b = s2b, stage2b_sha256 = sha(s2b), label = label, git_rev = tryCatch(system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_), timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(out, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(c(list(meta = meta), x), out, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ttc_md(x, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); cat(L[5:length(L)], sep = "\n"); cat("->", md, "\n")
}
