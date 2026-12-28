#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_eq11_price_index.R  (patch 0189)
#
# What is left of E[q^J eps^J] when Eq. (11)'s reference destination is drawn
# at random (docs/results/known_truth_eq11.md, section 3)?
#
# Eq. (9)'s error for an exporter in destination i is its taste shock there plus
# (sigma_i - 1) dln P_i, the change of i's price index. P_i holds the exporter's
# own price with its market share as the weight, and that price carries the
# supply shock that is in q^J. So q^J and eps^J move together by construction,
# the more so the larger the share, whichever destination is the reference.
#
# The test takes the index out. All exporters of a market share its dln P_i, so
# subtracting the market-year mean from
#   D = dln(value) + (sigma_i - 1) dln p     (taste shock + (sigma_i - 1) dln P_i)
# leaves taste shocks alone. If the index is all there is, the mean of
# q^J eps^J is zero after that.
#
# No estimation: gamma and sigma at the truth, on the synthetic worlds behind
# section 3 (validation/synthetic_baci.R, within_sd 0.7) and ten seeds from its
# 20261015 on. Good 2709, whose one HS6 line makes the unit value the price.
# Eq. (8) on export values, as the pipeline reads it since v0.11.0.
#
# Usage (from the repo root; about a minute):
#   Rscript validation/known_truth_eq11_price_index.R [--sizes 15,30] [--worlds 10] [--draws 5]
# ===========================================================================

suppressPackageStartupMessages(library(data.table))

EQ11_COUNTRIES <- c(842L, 276L, 392L, 156L, 251L, 826L, 380L, 124L, 484L, 410L, 528L, 724L, 752L, 32L, 710L,          # known_truth_eq11_shares.R's
                    36L, 76L, 152L, 170L, 203L, 208L, 246L, 300L, 348L, 356L, 360L, 372L, 376L, 458L, 554L)

#' The two residuals at the truth, by exporter, destination and year, against a reference destination drawn at random.
#' @param flows one product: importer, exporter, year, value, quantity.
#' @param gamma importer, exporter, gamma; @param sigma importer, sigma: the true parameters.
#' @param seed of the draw. One reference destination per exporter and destination, for all years.
#' @return data.table: q; eps as in Eq. (9); eps_net, the same with each destination's market-year mean taken out; share,
#'   the exporter's mean share of the destination's imports.
eq11_rows <- function(flows, gamma, sigma, seed = 1L) {
  x <- merge(merge(as.data.table(flows), gamma, by = c("importer", "exporter")), sigma, by = "importer")
  setorder(x, exporter, importer, year)
  x[, `:=`(p = log(value / quantity), v = log(value))][, share := value / sum(value), by = .(importer, year)]
  x[, `:=`(dp = p - shift(p), dv = v - shift(v), gap = year - shift(year), share = mean(share)), by = .(exporter, importer)]
  x <- x[gap == 1L][, `:=`(u = dp - gamma / (1 + gamma) * dv, D = dv + (sigma - 1) * dp)]
  x[, `:=`(n = .N, D_net = D - mean(D)), by = .(importer, year)]
  x <- x[n >= 3L]                                                              # a mean over fewer is mostly the exporter's own shock
  p <- unique(x[, .(exporter, importer)])[, k := .N, by = exporter][k >= 2L]
  set.seed(seed); p[, V := importer[vapply(seq_len(.N), function(i) seq_len(.N)[-i][sample.int(.N - 1L, 1L)], 1L)], by = exporter]
  x <- merge(x, p[, .(exporter, importer, V)], by = c("exporter", "importer"))
  r <- merge(x, x[, .(exporter, V = importer, year, u_V = u, D_V = D, D_net_V = D_net)], by = c("exporter", "V", "year"))
  r[, .(exporter, importer, V, year, q = u - u_V, eps = D - D_V, eps_net = D_net - D_net_V, share)]
}

#' One world's means of q eps: with the price index, without it, and either one below and above the median share.
eq11_world <- function(flows, gamma, sigma, draws = 5L) {
  r <- rbindlist(lapply(seq_len(draws), function(s) eq11_rows(flows, gamma, sigma, s))); m <- r$share < median(r$share)
  c(rows = nrow(r) / draws, eps = mean(r$q * r$eps), net = mean(r$q * r$eps_net), eps_small = mean((r$q * r$eps)[m]), eps_large = mean((r$q * r$eps)[!m]),
    net_small = mean((r$q * r$eps_net)[m]), net_large = mean((r$q * r$eps_net)[!m]), share_small = mean(r$share[m]), share_large = mean(r$share[!m]))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  sizes <- as.integer(strsplit(get_arg("--sizes", "15,30"), ",")[[1]]); worlds <- as.integer(get_arg("--worlds", "10")); draws <- as.integer(get_arg("--draws", "5"))
  if (max(sizes) > length(EQ11_COUNTRIES)) stop("at most ", length(EQ11_COUNTRIES), " countries")
  sb <- new.env(); sys.source(file.path("validation", "synthetic_baci.R"), envir = sb); int <- function(v) as.integer(as.character(v)); tmp <- tempfile("eq11_"); t0 <- Sys.time()
  cat("| countries | worlds | rows a world | E[q eps] | exporters with small shares | with large | the price index out: E[q eps] | small | large |\n|---|---|---|---|---|---|---|---|---|\n")
  for (n in sizes) {
    w <- rbindlist(lapply(seq_len(worlds), function(k) {
      d <- file.path(tmp, "BACI_HS92_V202601")
      tr <- sb$make_synthetic_baci_dir(d, n_goods = 4L, countries = EQ11_COUNTRIES[seq_len(n)], seed = 20261014L + k, within_sd = 0.7, good_sd = 0, importer_sd = 0)
      x <- rbindlist(lapply(list.files(d, "^BACI_.*_Y[0-9]{4}.*[.]csv$", full.names = TRUE), fread, colClasses = c(q = "character")))[int(k) == 270900L]
      x <- x[, .(importer = j, exporter = i, year = t, value = v, quantity = suppressWarnings(as.numeric(q)))][value > 0 & quantity > 0]; unlink(tmp, recursive = TRUE)
      as.list(eq11_world(x, tr$gamma[good == "2709", .(importer = int(importer), exporter = int(exporter), gamma = gamma_true)], tr$sigma[good == "2709", .(importer = int(importer), sigma = sigma_true)], draws))
    }))
    f <- function(v) sprintf("%+.4f (t %.1f)", mean(v), mean(v) / (sd(v) / sqrt(length(v))))          # worlds are independent, rows are not
    cat(sprintf("| %d | %d | %s | %s | %s | %s | %s | %s | %s |\n", n, worlds, format(round(mean(w$rows)), big.mark = ","), f(w$eps), f(w$eps_small), f(w$eps_large), f(w$net), f(w$net_small), f(w$net_large)))
    cat(sprintf("mean share below and above the median, %d countries: %.2f and %.2f\n", n, mean(w$share_small), mean(w$share_large)), file = stderr())
  }
  cat(sprintf("%.1f min\n", as.numeric(Sys.time() - t0, units = "mins")), file = stderr())
}
