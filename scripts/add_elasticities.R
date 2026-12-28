#!/usr/bin/env Rscript
# ============================================================================
# scripts/add_elasticities.R  (patch 0188, release v0.16.1)
#
# Puts the elasticities of an existing Stage-2b table under plain names, without
# re-estimation:
#
#   substitution_elasticity  sigma, one per product
#   demand_elasticity        what the row's exporter faces in the row's market:
#                            sigma - (sigma - 1) * import_share
#   supply_elasticity        what the row's importer faces from the exporter:
#                            1 / gamma
#   import_share             the exporter's share of the importer's imports of
#                            the product, value summed over the years of the data
#
# exactly as scripts/run_estimation.R writes them since patch 0188
# (import_shares() and attach_elasticities(), R/utils_general.R), and renames
# v0.16.0's `sigma_gamma`, which reads like a mixture of two parameters, to
# `sigma_used_for_gamma`. The trade data are a raw cache (<prefix>_raw_cache.rds):
# BACI's flows with a value and a quantity, by year, importer, exporter and
# product.
#
# The shares belong to the years the table was estimated on (patch 0189): those
# its run recorded in <prefix>_summary.rds, beside the table, or --years where
# that file is missing or the run's data start later. Without either the script
# stops. A cache with more years, as a full-period run leaves for one on part of
# the period, is cut to them.
#
# Nothing is written unless every check passes:
#
#   - sigma is one number per product, above 1, and every published row has a
#     gamma above 0;
#   - the trade data cover the table's years;
#   - every pair of the table is in them, with at least the trade the table has
#     for it (total_trade counts the years of the estimation panel only);
#   - demand lies between 1 and the product's sigma, and supply times gamma is 1;
#   - every other column is unchanged, and so is the order of the rows.
#
# Usage (repo root; about 5 minutes and 10 GB of memory on the full cache):
#   Rscript scripts/add_elasticities.R --raw-cache FILE --in S2B.rds [--out S2B.rds] [--years 1995-2024]
# --out defaults to --in (overwrite), --years to what the summary beside --in says.
# ============================================================================

suppressPackageStartupMessages(library(data.table))

#' @param dt the table; @param shares import_shares(); @param years the years of the trade data; @param want c(first, last).
#' @return list(table, checks, covered, markets): checks are named TRUE / FALSE, covered is the share of the imports of
#'   the table's markets that its exporters supply.
add_elasticities <- function(dt, shares, years, want = NULL, tol = 1e-6) {
  d <- data.table::copy(data.table::as.data.table(dt)); if ("sigma_gamma" %in% names(d)) data.table::setnames(d, "sigma_gamma", "sigma_used_for_gamma")
  own <- setdiff(names(d), c("substitution_elasticity", "demand_elasticity", "supply_elasticity", "import_share")); int <- function(v) as.integer(as.character(v))
  x <- finalize_saved_output(attach_elasticities(d, shares)); pub <- if ("trim_reason" %in% names(x)) is.na(x$trim_reason) else rep(TRUE, nrow(x))
  k <- data.table::data.table(importer = int(x$importer), exporter = int(x$exporter), good = int(x$good)); there <- shares[k, on = c("importer", "exporter", "good")]$value
  m <- unique(k[, .(importer, good)]); m <- shares[m, on = c("importer", "good"), .(value = sum(value), share = sum(import_share)), by = .EACHI]
  checks <- c(
    "sigma is one number per product, above 1" = isTRUE(d[, data.table::uniqueN(sigma), by = good][, all(V1 == 1L)]) && isTRUE(all(d$sigma > 1)),
    "every published row has a gamma above 0" = isTRUE(all(x$gamma[pub] > 0)),
    "the trade data cover the table's years" = is.null(want) || setequal(years, want[1]:want[2]),
    "every pair is in them, with its total_trade or more" = isTRUE(all(there >= x$total_trade * (1 - tol))),
    "the shares of a market add up to 1" = isTRUE(all(abs(m$share - 1) < tol)),
    "demand lies between 1 and sigma" = isTRUE(all(x$demand_elasticity >= 1 - tol & x$demand_elasticity <= x$sigma)),
    "supply times gamma is 1" = isTRUE(all(abs(x$supply_elasticity[pub] * x$gamma[pub] - 1) < tol)),
    "every other column and the rows' order unchanged" = identical(as.list(x[, ..own]), as.list(d[, ..own])))
  list(table = x, checks = checks, covered = sum(there) / sum(m$value), markets = nrow(m))
}

#' The first and last year of a Stage-2b table's data (patch 0189): --years, or what its run recorded in the summary beside it.
#' --years may name fewer years than the run was allowed (its data may start later than --minyear), never others.
#' @param table path of the table, <prefix>_fixed_sigma*.rds; @param asked --years, "first-last", or NA.
#' @return list(years = c(first, last), from = where they come from). `last` is NA for a run without --maxyear: through
#'   the last year of its data.
years_of_table <- function(table, asked = NA_character_) {
  f <- sub("_fixed_sigma[^/\\\\]*[.]rds$", "_summary.rds", table); p <- if (!identical(f, table) && file.exists(f)) readRDS(f)$provenance
  run <- if (!is.null(p$minyear)) as.integer(c(p$minyear, if (is.null(p$maxyear)) NA else p$maxyear))
  if (is.na(asked)) {
    if (is.null(run)) stop("the table's years are not known: ", if (identical(f, table)) "its name is not <prefix>_fixed_sigma.rds, so its run's summary cannot be looked up" else paste(basename(f), "is not beside it or does not hold them"), ". Give them with --years, such as --years 1995-2024", call. = FALSE)
    return(list(years = run, from = basename(f)))
  }
  y <- if (grepl("^[0-9]{4}-[0-9]{4}$", asked)) as.integer(strsplit(asked, "-", fixed = TRUE)[[1]]) else c(1L, 0L); if (y[1] > y[2]) stop("--years takes a first and a last year, such as 1995-2024", call. = FALSE)
  if (!is.null(run) && (y[1] < run[1] || isTRUE(y[2] > run[2]))) stop(sprintf("--years %s goes beyond the years the table's run kept: %d-%s (%s)", asked, run[1], if (is.na(run[2])) "the last" else run[2], basename(f)), call. = FALSE)
  list(years = y, from = "--years")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  rc <- get_arg("--raw-cache", NA_character_); inp <- get_arg("--in", NA_character_); out <- get_arg("--out", inp); yr <- get_arg("--years", NA_character_)
  if (is.na(rc) || is.na(inp) || !all(file.exists(c(rc, inp)))) stop("usage: Rscript scripts/add_elasticities.R --raw-cache FILE --in S2B.rds [--out S2B.rds] [--years 1995-2024]")
  yrs <- years_of_table(inp, yr); want <- yrs$years          # before the cache is read: that takes minutes
  source("R/utils_general.R")
  t0 <- Sys.time(); mins <- function() as.numeric(difftime(Sys.time(), t0, units = "mins")); fi <- function(v) format(v, big.mark = ",")
  dt <- readRDS(inp); raw <- readRDS(rc); setDT(raw); had <- range(as.integer(raw$year)); if (is.na(want[2])) want[2] <- had[2]
  raw <- year_window(raw, want[1], want[2]); if (!nrow(raw)) stop(sprintf("the trade data hold %d-%d, none of %d-%d (%s)", had[1], had[2], want[1], want[2], yrs$from), call. = FALSE)
  years <- sort(unique(as.integer(raw$year))); n <- nrow(raw)
  shares <- import_shares(raw); rm(raw); invisible(gc())
  cat(sprintf("the table's years: %d-%d (%s)%s\n", want[1], want[2], yrs$from, if (had[1] < want[1] || had[2] > want[2]) sprintf("; the trade data hold %d-%d and are cut to them", had[1], had[2]) else ""))
  cat(sprintf("%s flows, %d-%d, %s pairs of a market and an exporter (%.1f min)\n", fi(n), min(years), max(years), fi(nrow(shares)), mins()))
  r <- add_elasticities(dt, shares, years, want)
  for (k in names(r$checks)) cat(sprintf("  %-52s %s\n", k, if (r$checks[[k]]) "yes" else "NO"))
  if (!all(r$checks)) stop("a check failed -- nothing written", call. = FALSE)
  part <- paste0(out, ".part"); saveRDS(r$table, part); if (!file.rename(part, out)) stop("could not write ", out, call. = FALSE)   # never half a table under the final name
  cat(sprintf("wrote %s: %s rows, %d columns; its exporters supply %.1f%% of the imports of its %s markets (%.1f min)\n", out, fi(nrow(r$table)), ncol(r$table), 100 * r$covered, fi(r$markets), mins()))
}
