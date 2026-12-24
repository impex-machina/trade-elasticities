#!/usr/bin/env Rscript
# ===========================================================================
# scripts/apply_sigma_track.R  (patch 0177)
#
# Sets the sigma of one run beside the gammas of another. The published gammas
# are estimated on products of annual changes; the sigma of a run on annual x
# three-year products (--stage2-moment-window 3 --stage2-sigma-only) carries no
# one-off quantity error. Why the two are taken from different moments, and
# what known truth says about it: docs/methodology/stage2_country.md, "Sigma on
# its own track".
#
# In the output table sigma, sigma_update, sigma_source and the three optimal
# tariffs are new; sigma_gamma holds the sigma each row's gamma was estimated
# at; every other column is the input table's. apply_sigma_track() in
# R/sigma_update.R does it.
#
# Usage (repo root):
#   Rscript scripts/apply_sigma_track.R --table data/derived/stage2b --sigma RUN_DIR --out FILE.rds
#       [--shrink B] [--common-goods] [--md FILE.md]
# --table: a Stage-2b table or the folder that holds one. --sigma: the sigma
# run's folder or its <prefix>_sigma_update_pass1.csv. --shrink: the half-window
# reliability B of the new sigma (analysis/sigma_update_window_census.R);
# default: the shrinkage the sigma run applied. --common-goods: keep only the
# products the sigma run holds (a run on --product-sample).
# ===========================================================================
suppressPackageStartupMessages(library(data.table))
args <- commandArgs(trailingOnly = TRUE)
get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
tab_path <- get_arg("--table"); sig_path <- get_arg("--sigma"); out <- get_arg("--out"); md <- get_arg("--md"); b <- get_arg("--shrink")
if (is.null(tab_path) || is.null(sig_path) || is.null(out)) stop("usage: Rscript scripts/apply_sigma_track.R --table FILE_OR_DIR --sigma RUN_DIR --out FILE.rds [--shrink B] [--common-goods] [--md FILE.md]")
pick <- function(p, pattern, what) { if (dir.exists(p)) { f <- list.files(p, pattern = pattern, full.names = TRUE); if (length(f) != 1L) stop("expected one ", what, " in ", p, ", found ", length(f)); p <- f }; if (!file.exists(p)) stop("no ", what, " at ", p); p }
tab_path <- pick(tab_path, "_country_hs4_fixed_sigma\\.rds$", "Stage-2b table"); sig_path <- pick(sig_path, "_country_hs4_sigma_update_pass1\\.csv$", "sigma profile")
if (!is.null(b)) { b <- suppressWarnings(as.numeric(b)); if (is.na(b) || b < 0 || b > 1) stop("--shrink takes a number from 0 to 1") }
if (normalizePath(out, mustWork = FALSE) == normalizePath(tab_path, mustWork = FALSE)) stop("--out is the input table; write the new one beside it")
sink(tempfile()); source(file.path(root, "R", "feen94_het_baci.R")); sink()

tab <- as.data.table(readRDS(tab_path)); prof <- fread(sig_path, colClasses = list(character = c("importer", "good")))
if ("--common-goods" %in% args) { g <- unique(as.integer(prof$good)); tab <- tab[as.integer(good) %in% g] }
share <- mean(unique(paste(as.integer(tab$importer), as.integer(tab$good))) %in% paste(as.integer(prof$importer), as.integer(prof$good)))
if (share < 0.5) stop(sprintf("the sigma run holds %.0f%% of the table's cells; for a run on a product sample pass --common-goods", 100 * share))
r <- apply_sigma_track(tab, prof, b)
dir.create(dirname(out), recursive = TRUE, showWarnings = FALSE); saveRDS(finalize_saved_output(r$table), out)

pub <- if ("trim_reason" %in% names(r$table)) r$table[is.na(trim_reason)] else r$table; old <- if ("trim_reason" %in% names(tab)) tab[is.na(trim_reason)] else tab
cell <- function(t) unique(t[, .(importer = as.integer(importer), good = as.integer(good), sigma, opt_tariff)]); m <- merge(cell(old), cell(pub), by = c("importer", "good"), suffixes = c("_old", "_new"))
q <- function(x) paste(sprintf("%.3f", stats::quantile(x, c(.25, .5, .75), na.rm = TRUE)), collapse = " / ")
prod <- m[is.finite(opt_tariff_old) & is.finite(opt_tariff_new), .(old = stats::median(opt_tariff_old), new = stats::median(opt_tariff_new)), by = good]
src <- pub[, .(cells = uniqueN(paste(importer, good)), rows = .N), by = sigma_source][order(-rows)]
lines <- c("# Sigma on its own track: what changes in the table (patch 0177)", "",
  sprintf("Gammas: `%s`. Sigma: `%s`. Level %.3f, shrinkage weight %.3f%s. %s cells, %s products, %s published rows.", basename(tab_path), basename(sig_path), r$level, r$b_full, if (is.null(b)) " (the sigma run's own)" else sprintf(" (B = %.3f)", b), format(nrow(m), big.mark = ","), format(uniqueN(m$good), big.mark = ","), format(nrow(pub), big.mark = ",")), "",
  "| | input table | output table |", "|---|---|---|",
  sprintf("| sigma, quartiles over cells | %s | %s |", q(m$sigma_old), q(m$sigma_new)), sprintf("| opt_tariff, quartiles over cells | %s | %s |", q(m$opt_tariff_old), q(m$opt_tariff_new)),
  sprintf("| opt_tariff, median over products of the product median | %.3f | %.3f |", stats::median(prod$old), stats::median(prod$new)), "",
  sprintf("ln(sigma - 1) moves by %+.3f at the median cell; a product's median opt_tariff by %+.1f%% at the median product, and products rank as before (Spearman %.3f). The gammas do not change.", stats::median(log(m$sigma_new - 1) - log(m$sigma_old - 1)), 100 * (stats::median(prod$new / prod$old) - 1), if (nrow(prod) > 2L) stats::cor(prod$old, prod$new, method = "spearman") else NA), "",
  "| sigma_source | cells | rows |", "|---|---|---|", sprintf("| `%s` | %s | %s |", src$sigma_source, format(src$cells, big.mark = ",", trim = TRUE), format(src$rows, big.mark = ",", trim = TRUE)))
if (!is.null(md)) { dir.create(dirname(md), recursive = TRUE, showWarnings = FALSE); writeLines(enc2utf8(lines), md, useBytes = TRUE) }
cat(lines[-(1:2)], sep = "\n"); cat(sprintf("\nWritten: %s%s\n", out, if (is.null(md)) "" else paste0(", ", md)))
