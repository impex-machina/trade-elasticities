#!/usr/bin/env Rscript
# ===========================================================================
# analysis/unit_value_error_by_product.R  (patch 0182)
#
# How much of a product's annual unit-value variance is error that lasts one
# year? The annual x three-year moments of v0.16.0 leave that part out, and it
# is what separates the products' sigma of v0.16.0 from v0.15.0's. If it is
# larger in products that are hard to substitute, v0.15.0's order of products
# had a reason to look like substitution without measuring it
# (docs/next_session_queue.md, (e), step 13).
#
# For a pair (importer, exporter, product) that traded in the four years
# t-2 .. t+1: a the change of ln unit value from t-1 to t, c the change from
# t-2 to t+1, both net of their importer-product-year mean (at least 4
# exporters). A lasting change enters both once, an error in one year's
# quantity only a, twice. So
#   error_share = 1 - sum(a c) / sum(a a)
# is the part of the annual variance that the new moments do not count. A
# temporary price change that trade did not answer to reads the same.
# Observations with |d ln unit value| >= 2 in any of the three years are left
# out, as Stage 2 does with the year itself.
#
# Described; the rule that reads it is in docs/next_session_queue.md.
#
# Usage (repo root; local, no EC2; ~5-10 min, most of it reading the cache):
#   Rscript analysis/unit_value_error_by_product.R --raw-cache FILE [--trim 2] [--goods-per-step 40]
#       [--csv docs/results/unit_value_error_by_product.csv]
# FILE: the raw cache of a full-period run (<prefix>_raw_cache.rds).
# ===========================================================================

suppressPackageStartupMessages(library(data.table))

#' One row per product. @param raw (year, good, importer, exporter, cusval, quantity), one row per pair and year.
uvp_by_product <- function(raw, trim = 2, min_exporters = 4L) {
  d <- as.data.table(raw)[cusval > 0 & quantity > 0, .(importer, exporter, good, year = as.integer(year), lp = log(cusval / quantity))]
  setorder(d, good, importer, exporter, year)
  d[, pair := rleid(good, importer, exporter)]
  d[, `:=`(a = lp - shift(lp), before = shift(lp) - shift(lp, 2L), after = shift(lp, -1L) - lp, c3 = shift(lp, -1L) - shift(lp, 2L),
           ok = pair == shift(pair, 2L) & pair == shift(pair, -1L) & year - shift(year) == 1L & year - shift(year, 2L) == 2L & shift(year, -1L) - year == 1L)]
  d <- d[ok %in% TRUE]
  if (is.finite(trim)) d <- d[abs(a) < trim & abs(before) < trim & abs(after) < trim]
  d[, n := .N, by = .(good, importer, year)]; d <- d[n >= min_exporters]
  if (!nrow(d)) return(NULL)
  d[, `:=`(a = a - mean(a), c3 = c3 - mean(c3), after = after - mean(after)), by = .(good, importer, year)]
  d[, .(rows = .N, pairs = uniqueN(pair), var_annual = mean(a * a), var_lasting = mean(a * c3), r1 = sum(a * after) / sum(a * a)), by = good][, error_share := 1 - var_lasting / var_annual][]
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  rc <- get_arg("--raw-cache"); if (is.null(rc) || !file.exists(rc)) stop("usage: Rscript analysis/unit_value_error_by_product.R --raw-cache FILE [--trim 2] [--csv F]")
  trim <- suppressWarnings(as.numeric(get_arg("--trim", "2"))); step <- as.integer(get_arg("--goods-per-step", "40")); csv <- get_arg("--csv", file.path(root, "docs/results/unit_value_error_by_product.csv"))
  t0 <- Sys.time(); raw <- readRDS(rc); setDT(raw)
  need <- c("importer", "exporter", "good", "cusval", "quantity"); yr <- intersect(c("year", "t"), names(raw))[1]
  if (!all(need %in% names(raw)) || is.na(yr)) stop("the cache has the columns ", paste(names(raw), collapse = ", "), "; needed: year, ", paste(need, collapse = ", "))
  drop <- setdiff(names(raw), c(need, yr)); if (length(drop)) raw[, (drop) := NULL]; if (yr != "year") setnames(raw, yr, "year"); invisible(gc())
  cat(sprintf("%s rows read in %.1f min\n", format(nrow(raw), big.mark = ","), as.numeric(difftime(Sys.time(), t0, units = "mins"))))
  goods <- sort(unique(raw$good)); parts <- split(goods, (seq_along(goods) - 1L) %/% step); out <- vector("list", length(parts))
  for (i in seq_along(parts)) { out[[i]] <- uvp_by_product(raw[good %in% parts[[i]]], trim); if (i %% 5L == 0L || i == length(parts)) cat(sprintf("%d of %d products, %.1f min\n", sum(lengths(parts[seq_len(i)])), length(goods), as.numeric(difftime(Sys.time(), t0, units = "mins")))) }
  z <- rbindlist(out); z[, good := sprintf("%04d", as.integer(as.character(good)))]; setorder(z, good); nm <- setdiff(names(z), c("good", "rows", "pairs")); z[, (nm) := lapply(.SD, signif, 6), .SDcols = nm]
  dir.create(dirname(csv), recursive = TRUE, showWarnings = FALSE); fwrite(z, csv)
  q <- stats::quantile(z$error_share, c(.1, .5, .9), names = FALSE, na.rm = TRUE)
  cat(sprintf("error share of the annual unit-value variance over %d products: %.2f at the 10th percentile, %.2f at the median, %.2f at the 90th -> %s\n", nrow(z), q[1], q[2], q[3], csv))
}
