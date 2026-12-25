#!/usr/bin/env Rscript
# ===========================================================================
# analysis/stage2_search_census.R  (patch 0180)
#
# Does the search in ln gamma (--stage2-gradient log) find what the search in
# gamma with finite differences ('numeric', every release) finds, or better? Two
# Stage-2b tables of ONE pass on the same inputs -- the same Stage-1 and Stage-2a
# tables, flags and data (--stage 2b --stage2-gamma-v-passes 1
# --stage2-gamma-v-refresh 0 --stage2-sigma-update off) -- differ in the search
# alone, so their objective values compare cell by cell: lower is better.
#
# RULE P1 (fixed 2026-12-24, before any run of the pipeline with the new
# search). The new search is as good if its objective is above the old one's by
# more than 1e-4 (relative) in at most 1% of cells, and it leaves no more cells
# without convergence. Described: how often it is lower, and how far gamma moves.
#
# Usage (repo root; seconds):
#   Rscript analysis/stage2_search_census.R --old TABLE.rds|DIR --new TABLE.rds|DIR
#       [--json results/stage2_search_census.json] [--md docs/results/stage2_search_census.md]
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

#' Two tables of one pass, cell by cell and row by row. @return one row of numbers.
ssc_compare <- function(old, new) {
  est <- function(t) as.data.table(t)[tier < 3 & convergence >= 0, .(importer = as.character(importer), exporter = as.character(exporter), good = as.character(as.integer(good)), sigma, gamma, code = convergence, obj = obj_value)]
  o <- est(old); n <- est(new); cl <- function(t) t[, .(sigma = sigma[1L], obj = obj[1L], code = code[1L], J = .N), by = .(importer, good)]; oc <- cl(o); nc <- cl(n)
  m <- merge(oc, nc, by = c("importer", "good"), suffixes = c("_o", "_n")); if (!nrow(m)) stop("no cell estimated in both tables"); if (max(abs(m$sigma_o - m$sigma_n)) > 1e-9) stop("the two tables were not estimated at the same sigmas: their objectives do not compare")
  rel <- (m$obj_n - m$obj_o) / pmax(abs(m$obj_o), 1e-12); g <- merge(o, n, by = c("importer", "exporter", "good"), suffixes = c("_o", "_n")); d <- abs(log(g$gamma_n) - log(g$gamma_o)); big <- merge(g, m[, .(importer, good, J_o)], by = c("importer", "good"))$J_o > 20
  data.table(cells = nrow(m), only_old = nrow(oc) - nrow(m), only_new = nrow(nc) - nrow(m), higher = mean(rel > 1e-4), lower = mean(rel < -1e-4), lower_1pc = mean(rel < -0.01), failed_old = sum(m$code_o != 0), failed_new = sum(m$code_n != 0),
             rows = nrow(g), moved_1pc = mean(d > 0.01), moved_10pc = mean(d > 0.1), moved_1pc_large = if (any(big)) mean(d[big] > 0.01) else NA_real_, dln_p50 = median(d), dln_p99 = quantile(d, 0.99, names = FALSE))
}

#' Rule P1. @param x ssc_compare()'s row (or several: each must pass).
ssc_reading <- function(x) if (all(x$higher <= 0.01) && all(x$failed_new <= x$failed_old)) "AS GOOD OR BETTER" else "NOT AS GOOD"

ssc_row <- function(x, lab) { p <- function(v, d = 1) ifelse(is.na(v), "--", sprintf(paste0("%.", d, "f%%"), 100 * v)); sprintf("| %s | %s | %s | %s | %s | %d -> %d | %s | %s | %s |", lab, format(x$cells, big.mark = ",", trim = TRUE), p(x$higher, 2), p(x$lower), p(x$lower_1pc), x$failed_old, x$failed_new, p(x$moved_1pc), p(x$moved_10pc), p(x$moved_1pc_large)) }
ssc_head <- c("| | cells | objective higher | lower | lower by > 1% | not converged | gamma moves > 1%, rows | > 10% | > 1%, cells with > 20 rows |", "|---|---|---|---|---|---|---|---|---|")

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  po <- get_arg("--old"); pn <- get_arg("--new"); if (is.null(po) || is.null(pn)) stop("usage: Rscript analysis/stage2_search_census.R --old TABLE.rds|DIR --new TABLE.rds|DIR [--json F] [--md F]")
  json <- get_arg("--json", file.path(root, "results/stage2_search_census.json")); md <- get_arg("--md", file.path(root, "docs/results/stage2_search_census.md"))
  pick <- function(p) { if (dir.exists(p)) { f <- list.files(p, pattern = "_country_hs4_fixed_sigma\\.rds$", full.names = TRUE); if (length(f) != 1L) stop("expected one Stage-2b table in ", p, ", found ", length(f)); p <- f }; if (!file.exists(p)) stop("no table at ", p); p }
  x <- ssc_compare(readRDS(pick(po)), readRDS(pick(pn))); r <- ssc_reading(x); rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "analysis/stage2_search_census.R", old = basename(pick(po)), new = basename(pick(pn)), git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z")); for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, reading = r, cells = x), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  writeLines(enc2utf8(c("# The search in ln gamma against the search in gamma, on BACI (patch 0180)", "", sprintf("One Stage-2b pass on the same inputs with `--stage2-gradient numeric` (`%s`) and `log` (`%s`); rev %s, %s. The rule: the header of `analysis/stage2_search_census.R`.", meta$old, meta$new, rev, meta$timestamp), "",
    sprintf("**The search in ln gamma: %s.** Its objective is above the other's by more than 1e-4 in %.2f%% of %s cells and below it by as much in %.1f%%; cells without convergence %d -> %d. The median row's gamma moves by %.1e in logs, %.1f%% of rows by more than 1%%.", r, 100 * x$higher, format(x$cells, big.mark = ","), 100 * x$lower, x$failed_old, x$failed_new, x$dln_p50, 100 * x$moved_1pc), "", ssc_head, ssc_row(x, "BACI"))), md, useBytes = TRUE)
  cat(sprintf("search in ln gamma: %s | objective higher in %.2f%% of %s cells, lower in %.1f%% (by > 1%% in %.1f%%) | not converged %d -> %d | gamma moves by > 1%% in %.1f%% of rows, %.1f%% in cells with more than 20 -> %s\n", r, 100 * x$higher, format(x$cells, big.mark = ","), 100 * x$lower, 100 * x$lower_1pc, x$failed_old, x$failed_new, 100 * x$moved_1pc, 100 * x$moved_1pc_large, md))
}
