#!/usr/bin/env Rscript
# ============================================================================
# scripts/split_supply_side.R  (patch 0196, release v0.17.0)
#
# A release step: makes the two published files out of a run's country table
# (R/country_table.R says which column goes where, and why):
#
#   <prefix>_fixed_sigma.rds            the main table, the demand side
#   <prefix>_supply_for_comparison.rds  the supply side, under the same keys
#
# Nothing is estimated and no value changes. Nothing is written under the final
# names unless every check passes:
#
#   - the two files, read back and joined, are the table, value for value;
#   - every row has a substitution elasticity, a demand elasticity, a share and
#     a trade value, and the demand elasticity is sigma - (sigma - 1) * share;
#   - the main table has no column of the supply side.
#
# The record, results/country_table_split.json, has the sha256 of all three
# files. With --from it also says which release's table this is: what was
# measured on that release's gamma then holds for this one's, and
# scripts/build_readme.R reads it so.
#
# Usage (repo root; a few minutes and about 5 GB of memory on the full table):
#   Rscript scripts/split_supply_side.R --in RUN_TABLE.rds
#       [--out data/derived/stage2b/<prefix>_fixed_sigma.rds] [--from v0.16.1]
#       [--json results/country_table_split.json]
# --in must be another file than --out: the run's table is not to be lost.
# ============================================================================

suppressPackageStartupMessages(library(data.table))
source(file.path("R", "country_table.R"))

#' What has to hold before the files get their names. Column by column, without putting the table together a second time:
#' the full table takes 1.5 GB. @param x the run's table; @param main,supply the two files, read back.
split_checks <- function(x, main, supply, tol = 1e-12) {
  same <- function(d) all(vapply(names(d), function(k) identical(d[[k]], x[[k]]), NA)); full <- c("substitution_elasticity", "demand_elasticity", "import_share", "avg_trade", "total_trade", "sigma")
  c("the two files together are the run's table" = identical(names(main), MAIN_COLUMNS) && identical(names(supply), c(COUNTRY_KEYS, setdiff(names(x), MAIN_COLUMNS))) && same(main) && same(supply),
    "every row has its elasticities, share and trade" = all(vapply(full, function(k) all(is.finite(main[[k]])), NA)),
    "demand is sigma - (sigma - 1) x share on every row" = isTRUE(all(abs(main$demand_elasticity - (main$sigma - (main$sigma - 1) * main$import_share)) < tol)) && identical(main$substitution_elasticity, main$sigma),
    "the main table has no supply column" = !any(grepl("gamma|supply|tariff|tier|trim|ref_exporter|convergence|obj_value", names(main))))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  inp <- get_arg("--in", NA_character_); from <- get_arg("--from", NA_character_); json <- get_arg("--json", "results/country_table_split.json")
  if (is.na(inp) || !file.exists(inp)) stop("usage: Rscript scripts/split_supply_side.R --in RUN_TABLE.rds [--out MAIN_TABLE.rds] [--from vX.Y.Z] [--json FILE]", call. = FALSE)
  out <- get_arg("--out", file.path("data/derived/stage2b", basename(inp))); sup <- supply_path(out)
  if (!is.na(from) && !grepl("^v[0-9]+[.][0-9]+[.][0-9]+$", from)) stop("--from takes a release tag, such as v0.16.1", call. = FALSE)
  if (identical(normalizePath(inp, winslash = "/"), normalizePath(out, winslash = "/", mustWork = FALSE))) stop("--in and --out are the same file: move the run's table out of the way first", call. = FALSE)
  t0 <- Sys.time(); mins <- function() as.numeric(difftime(Sys.time(), t0, units = "mins")); fi <- function(v) format(v, big.mark = ",")
  sha <- function(p) { con <- file(p, "rb"); on.exit(close(con)); tolower(as.vector(unclass(as.character(openssl::sha256(con))))) }
  x <- setDT(readRDS(inp)); if (!"gamma" %in% names(x)) stop(basename(inp), " has no gamma: it is a published main table already, not a run's", call. = FALSE)
  cat(sprintf("%s: %s rows, %d columns (%.1f min)\n", inp, fi(nrow(x)), ncol(x), mins()))
  p <- split_country_table(x); part <- paste0(c(out, sup), ".part"); dir.create(dirname(out), recursive = TRUE, showWarnings = FALSE)
  saveRDS(p$main, part[1]); saveRDS(p$supply, part[2]); n <- lapply(p, names); rm(p); invisible(gc())
  main <- setDT(readRDS(part[1])); supply <- setDT(readRDS(part[2])); ok <- split_checks(x, main, supply)
  for (k in names(ok)) cat(sprintf("  %-52s %s\n", k, if (ok[[k]]) "yes" else "NO"))
  if (!all(ok)) { unlink(part); stop("a check failed: nothing written", call. = FALSE) }
  if (!file.rename(part[2], sup) || !file.rename(part[1], out)) stop("could not write ", out, " and ", basename(sup), call. = FALSE)
  rec <- list(meta = list(from = if (is.na(from)) NULL else from, from_sha256 = sha(inp), git_rev = tryCatch(system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_), timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z")),
              rows = nrow(x), flagged = if ("trim_reason" %in% names(x)) sum(!is.na(x$trim_reason)) else 0L, products = uniqueN(x$good), markets = uniqueN(x, by = c("importer", "good")),
              main = list(file = basename(out), sha256 = sha(out), columns = n$main), supply = list(file = basename(sup), sha256 = sha(sup), columns = n$supply))
  rec$meta <- Filter(Negate(is.null), rec$meta); dir.create(dirname(json), recursive = TRUE, showWarnings = FALSE); jsonlite::write_json(rec, json, auto_unbox = TRUE, pretty = TRUE)
  cat(sprintf("wrote %s (%d columns) and %s (%d columns), %s rows each, %s of them flagged for their gamma; %s (%.1f min)\n", out, length(n$main), basename(sup), length(n$supply), fi(rec$rows), fi(rec$flagged), json, mins()))
}
