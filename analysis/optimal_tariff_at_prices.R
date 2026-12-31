#!/usr/bin/env Rscript
# ============================================================================
# analysis/optimal_tariff_at_prices.R  (patch 0206)
#
# The optimal tariffs at the supply that prices show.
#
# analysis/price_response_census.R measures how much an exporter's price rises
# when a market buys more from it, and finds the estimated supply curves far too
# steep. It also says by what number every gamma would have to be multiplied for
# the two to agree: `factor$response`, and `factor$hi` at the upper end of the
# 95% interval. This script works out what is left of the optimal tariffs then.
#
# The tariff of a market (importer x product) is Soderbery's (2018),
#   sum(w * g / (1 + g * sigma)) / sum(w / (1 + g * sigma)),
# with g the gammas times the factor, sigma as published and w the average yearly
# value (`avg_trade`), over the rows that the table's own `opt_tariff` is taken
# over: estimated from the pair's own trade, and not flagged by the trim. At the
# factor 1 it has to be the table's `opt_tariff`, which is checked on the way.
#
# One factor for all gammas is the simplest way to reach the level that prices
# show, not an estimate of each curve: whether the curves differ as published is
# another question (docs/results/price_response_census_v0161.md, "Products").
#
# Usage (repo root; local, about a minute; needs the main table and its supply
# file, Rscript scripts/download_outputs.R):
#   Rscript analysis/optimal_tariff_at_prices.R [--stage2b PATH]
#       [--factors results/price_response_census_v0161.json] [--label v0170]
#       [--out results/optimal_tariff_at_prices_v0170.json] [--md docs/results/optimal_tariff_at_prices_v0170.md]
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

#' The optimal tariff of every market at gamma times each factor. @param t a country table: importer, good, sigma, gamma,
#' avg_trade, tier, convergence, trim_reason. @return data.table(importer, good, one column f1, f2, ... per factor).
market_tariffs <- function(t, factors) {
  need <- c("importer", "good", "sigma", "gamma", "avg_trade", "tier", "convergence", "trim_reason"); miss <- setdiff(need, names(t)); if (length(miss)) stop("market_tariffs(): missing columns: ", paste(miss, collapse = ", "), call. = FALSE)
  d <- t[tier < 3L & !convergence %in% -1L & is.na(trim_reason) & is.finite(gamma) & gamma > 0 & avg_trade > 0, .(importer, good, sigma, gamma, w = avg_trade)]
  o <- NULL
  for (i in seq_along(factors)) { d[, `:=`(g = factors[[i]] * gamma, k = sprintf("f%d", i))]; z <- d[, .(v = sum(w * g / (1 + g * sigma)) / sum(w / (1 + g * sigma))), by = .(importer, good)]; if (is.null(o)) o <- z[, .(importer, good)]; set(o, j = sprintf("f%d", i), value = z$v) }
  o[]
}

#' @param own the table's opt_tariff by market (importer, good, opt_tariff), against which the factor 1 is checked.
tariffs_at_prices <- function(t, factors, own = NULL) {
  stopifnot(length(factors) >= 1L, factors[[1L]] == 1, !is.null(names(factors))); m <- market_tariffs(t, factors); q <- function(x, p) stats::quantile(x, p, names = FALSE)
  gap <- NA_real_; if (!is.null(own)) { z <- own[m, on = c("importer", "good")]; if (anyNA(z$opt_tariff) || nrow(z) != nrow(m)) stop("tariffs_at_prices(): not the same markets as the table's opt_tariff"); gap <- max(abs(z$opt_tariff - m$f1)) }
  list(markets = nrow(m), largest_difference = gap,
       tariffs = rbindlist(lapply(seq_along(factors), function(i) { x <- m[[sprintf("f%d", i)]]; data.table(what = names(factors)[i], factor = factors[[i]], p10 = q(x, .1), p25 = q(x, .25), p50 = q(x, .5), p75 = q(x, .75), p90 = q(x, .9), mean = mean(x), above_1pct = mean(x > 0.01), above_5pct = mean(x > 0.05), above_10pct = mean(x > 0.1)) })))
}

ot_md <- function(x, meta) {
  pc <- function(v, d = 1L) sprintf("%.*f%%", d, 100 * v); lab <- c(as_estimated = "as estimated", upper = "at the most that prices allow", point = "at what prices show"); T <- as.data.table(x$tariffs)
  c(sprintf("# The optimal tariffs at the supply that prices show (%s)", meta$label), "",
    sprintf("Table `%s` (sha256 %s...; rev %s, %s); factors from `%s`. Definitions: the header of `analysis/optimal_tariff_at_prices.R`.", basename(meta$stage2b), substr(meta$stage2b_sha256, 1, 12), meta$git_rev, meta$timestamp, meta$factors), "",
    sprintf("Soderbery's optimal tariff of %s markets (importer x product), with every gamma multiplied by one number. The factor 1 gives the table's own `opt_tariff` (largest difference %.1e).", format(x$markets, big.mark = ","), x$largest_difference), "",
    "| gamma | times | 10th percentile | median market | 90th percentile | markets above 1% | above 5% | above 10% |", "|---|---|---|---|---|---|---|---|",
    T[, sprintf("| %s | %s | %s | %s | %s | %s | %s | %s |", ifelse(what %in% names(lab), lab[what], what), formatC(factor, digits = 3L, format = "f"), pc(p10), pc(p50), pc(p90), pc(above_1pct, 0L), pc(above_5pct, 0L), pc(above_10pct, 0L))])
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default) { w <- which(args == flag); if (length(w) == 1L && length(args) > w) args[w + 1L] else default }
  if (length(bad <- setdiff(grep("^--", args, value = TRUE), c("--stage2b", "--factors", "--label", "--out", "--md")))) stop("unknown: ", paste(bad, collapse = " "), call. = FALSE)
  s2b <- get_arg("--stage2b", "data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds"); fac <- get_arg("--factors", "results/price_response_census_v0161.json"); label <- get_arg("--label", "v0170")
  out <- get_arg("--out", sprintf("results/optimal_tariff_at_prices_%s.json", label)); md <- get_arg("--md", sprintf("docs/results/optimal_tariff_at_prices_%s.md", label))
  for (f in c(s2b, fac)) if (!file.exists(f)) stop("not found: ", f, if (f == s2b) " (Rscript scripts/download_outputs.R)", call. = FALSE)
  source(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1])), "..", "R", "country_table.R"))
  p <- fromJSON(fac)$factor; t <- read_country_table(s2b); own <- t[tier < 3L & !convergence %in% -1L & is.na(trim_reason) & !is.na(opt_tariff), .(opt_tariff = opt_tariff[1L]), by = .(importer, good)]
  x <- tariffs_at_prices(t, list(as_estimated = 1, upper = p$hi, point = p$response), own)
  if (x$largest_difference > 1e-6) stop(sprintf("the factor 1 does not give the table's opt_tariff: largest difference %.2e", x$largest_difference), call. = FALSE)
  sha <- function(p) { con <- file(p, "rb"); on.exit(close(con)); tolower(as.vector(unclass(as.character(openssl::sha256(con))))) }
  meta <- list(stage2b = s2b, stage2b_sha256 = sha(s2b), factors = fac, label = label, git_rev = tryCatch(system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_), timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (f in c(out, md)) dir.create(dirname(f), recursive = TRUE, showWarnings = FALSE)
  write_json(c(list(meta = meta), x), out, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ot_md(x, meta); con <- file(md, "wb"); writeLines(enc2utf8(L), con, sep = "\n", useBytes = TRUE); close(con); cat(L[5:length(L)], sep = "\n"); cat("->", md, "\n")
}
