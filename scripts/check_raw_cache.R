#!/usr/bin/env Rscript
# ============================================================================
# scripts/check_raw_cache.R  (patch 0204)
#
# Is a raw cache what BACI's yearly files give? The cache is where most measurements
# start (docs/replication.md, 1). This reads the files one at a time, cleans them and
# adds them up as the pipeline does, and sets each year beside the cache, row for row.
#
# Usage (repo root; about 10 minutes, about 7 GB of memory):
#   Rscript scripts/check_raw_cache.R --data ../BACI_HS92_V202601 --raw FILE
# FILE: a raw cache of all products and years (*_raw_cache.rds).
# Exit status: 0 the same in every year, 2 not, 1 a file is missing.
# ============================================================================

suppressPackageStartupMessages(library(data.table))

#' One year of the cache against one file's. @return list(rows, same, note): note says what differs.
crc_year <- function(cache, fresh) {
  n <- c("year", "good", "importer", "exporter", "cusval", "quantity"); a <- as.list(cache)[n]; b <- as.list(fresh)[n]; if (identical(a, b)) return(list(rows = nrow(fresh), same = TRUE, note = ""))
  if (nrow(cache) != nrow(fresh)) return(list(rows = nrow(fresh), same = FALSE, note = sprintf("%s rows in the cache, %s from the file", format(nrow(cache), big.mark = ","), format(nrow(fresh), big.mark = ","))))
  key <- function() all(mapply(function(u, v) identical(as.character(u), as.character(v)), a[1:4], b[1:4])); moved <- !key()
  if (moved) { sorted <- function(x) { x[2:4] <- lapply(x[2:4], as.character); o <- do.call(order, c(unname(x[1:4]), list(method = "radix"))); lapply(x, `[`, o) }; a <- sorted(a); b <- sorted(b); if (!key()) return(list(rows = nrow(fresh), same = FALSE, note = "other exporters, importers or products")) }
  d <- max(abs(a$cusval / b$cusval - 1), abs(a$quantity / b$quantity - 1)); list(rows = nrow(fresh), same = d < 1e-9, note = sprintf("the same rows%s; values within %.0e", if (moved) " in another order" else "", d))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag) { i <- match(flag, args); if (is.na(i) || i == length(args)) NULL else args[i + 1L] }
  dir <- get_arg("--data"); raw <- get_arg("--raw"); if (is.null(dir) || is.null(raw)) stop("usage: Rscript scripts/check_raw_cache.R --data ../BACI_HS92_V202601 --raw FILE", call. = FALSE)
  if (!dir.exists(dir) || !file.exists(raw)) stop("no ", if (!dir.exists(dir)) dir else raw, call. = FALSE)
  e <- new.env(parent = globalenv()); for (f in c("R/hs_codes.R", "R/utils_general.R", "R/load_baci.R", "R/prepare_data.R")) sys.source(f, envir = e)
  cache <- readRDS(raw); setDT(cache); cat(sprintf("%s: %s rows, %d products\n", basename(raw), format(nrow(cache), big.mark = ","), uniqueN(cache$good))); ok <- TRUE; seen <- integer(0); rows <- 0
  cfg <- list(value = "v", quan = "q", good = "k", importer = "j", exporter = "i", time = "t", minyear = -Inf, maxyear = NA, agg_level = "hs4")
  for (f in e$baci_files(dir)) { utils::capture.output(x <- e$prepare_raw_data(c(list(filepath = f), cfg))); y <- unique(x$year); z <- crc_year(cache[year %in% y], x); seen <- c(seen, y); rows <- rows + z$rows; ok <- ok && z$same
    cat(sprintf("  %s: %s rows, %s\n", paste(y, collapse = ", "), format(z$rows, big.mark = ","), if (nzchar(z$note)) z$note else "the same")); utils::flush.console(); rm(x) }
  more <- setdiff(unique(cache$year), seen); if (length(more)) { ok <- FALSE; cat("  in the cache and not among the files:", paste(more, collapse = ", "), "\n") }
  cat(if (ok) sprintf("The cache is what the %d files give, %s rows.\n", length(seen), format(rows, big.mark = ",")) else "The cache is NOT what the files give.\n"); quit(save = "no", status = if (ok) 0L else 2L)
}
