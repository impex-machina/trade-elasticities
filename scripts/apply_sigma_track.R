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
# (patch 0179) The two runs can be one: a run estimated at one sigma for every
# cell (--stage2-sigma-target level) gets one per product here, from its own
# profile (--table RUN_DIR --sigma RUN_DIR --target product --product-k K). At
# known truth its products rank better than when the gammas are estimated at the
# products' sigmas (validation/known_truth_sigma_target.R). Beside --out the
# script writes <out>_sigma_track.csv, the row that analysis/gate_release.R
# takes as --update-log.
#
# Usage (repo root):
#   Rscript scripts/apply_sigma_track.R --table data/derived/stage2b --sigma RUN_DIR --out FILE.rds
#       [--target cell|level|product] [--product-k K] [--shrink B] [--common-goods] [--md FILE.md]
# --table: a Stage-2b table or the folder that holds one. --sigma: the sigma
# run's folder or its <prefix>_sigma_update_pass1.csv. --target (patch 0179):
# one sigma per cell, shrunk toward the level ("cell"); the level for every cell
# ("level"); one per product ("product", with --product-k from
# analysis/sigma_product_census.R). Default: the sigma run's own target, from
# its _sigma_update_passes.csv. --shrink: with "cell", the half-window
# reliability B of the new sigma (analysis/sigma_update_window_census.R);
# default: the shrinkage the sigma run applied. --common-goods: keep only the
# products the sigma run holds (a run on --product-sample).
# ===========================================================================
suppressPackageStartupMessages(library(data.table))
args <- commandArgs(trailingOnly = TRUE)
get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
tab_path <- get_arg("--table"); sig_path <- get_arg("--sigma"); out <- get_arg("--out"); md <- get_arg("--md"); b <- get_arg("--shrink")
if (is.null(tab_path) || is.null(sig_path) || is.null(out)) stop("usage: Rscript scripts/apply_sigma_track.R --table FILE_OR_DIR --sigma RUN_DIR --out FILE.rds [--target cell|level|product] [--product-k K] [--shrink B] [--common-goods] [--md FILE.md]")
pick <- function(p, pattern, what) { if (dir.exists(p)) { f <- list.files(p, pattern = pattern, full.names = TRUE); if (length(f) != 1L) stop("expected one ", what, " in ", p, ", found ", length(f)); p <- f }; if (!file.exists(p)) stop("no ", what, " at ", p); p }
tab_path <- pick(tab_path, "_country_hs4_fixed_sigma\\.rds$", "Stage-2b table"); sig_path <- pick(sig_path, "_country_hs4_sigma_update_pass1\\.csv$", "sigma profile")
if (!is.null(b)) { b <- suppressWarnings(as.numeric(b)); if (is.na(b) || b <= 0 || b > 1) stop("--shrink takes a number above 0 and up to 1; for the level in every cell pass --target level") }
# (patch 0179) the target: given, or the sigma run's own, from the pass log beside its profile (a log without the column: one sigma per cell)
target <- get_arg("--target"); k <- get_arg("--product-k"); own <- list(target = "cell", k = NA_real_); lp <- sub("_sigma_update_pass1\\.csv$", "_sigma_update_passes.csv", sig_path)
if (file.exists(lp)) { ul <- fread(lp); if ("sigma_target" %in% names(ul)) own <- list(target = as.character(ul$sigma_target[nrow(ul)]), k = as.numeric(ul$sigma_product_k[nrow(ul)])) }
if (is.null(target)) target <- own$target; if (!target %in% c("cell", "level", "product")) stop("--target takes cell, level or product")
if (target != "product" && !is.null(k)) stop("--product-k is read with --target product")
k <- if (target != "product") NA_real_ else if (is.null(k)) own$k else suppressWarnings(as.numeric(k)); if (target == "product" && !(is.finite(k) && k >= 0)) stop("--target product needs --product-k, a number >= 0 (analysis/sigma_product_census.R)")
if (target != "cell" && !is.null(b)) stop("--shrink is read with --target cell")
if (target == "cell" && own$target != "cell" && is.null(b)) stop("the sigma run set one sigma per ", if (own$target == "product") "product" else "table", "; for a sigma per cell pass --shrink B")
if (normalizePath(out, mustWork = FALSE) == normalizePath(tab_path, mustWork = FALSE)) stop("--out is the input table; write the new one beside it")
sink(tempfile()); source(file.path(root, "R", "feen94_het_baci.R")); sink()

tab <- as.data.table(readRDS(tab_path)); prof <- fread(sig_path, colClasses = list(character = c("importer", "good")))
if ("--common-goods" %in% args) { g <- unique(as.integer(prof$good)); tab <- tab[as.integer(good) %in% g] }
share <- mean(unique(paste(as.integer(tab$importer), as.integer(tab$good))) %in% paste(as.integer(prof$importer), as.integer(prof$good)))
if (share < 0.5) stop(sprintf("the sigma run holds %.0f%% of the table's cells; for a run on a product sample pass --common-goods", 100 * share))
r <- apply_sigma_track(tab, prof, b, target = target, product_k = k)
dir.create(dirname(out), recursive = TRUE, showWarnings = FALSE); saveRDS(finalize_saved_output(r$table), out)
# (patch 0179) the record of what was set, in the columns of the runner's _sigma_update_passes.csv
ok <- prof$status == "ok"; sp <- if (target == "product") stats::quantile(r$by_good$sigma, c(0.1, 0.5, 0.9), names = FALSE) else rep(NA_real_, 3L); of <- function(k) if (exists("ul") && k %in% names(ul)) ul[[k]][nrow(ul)] else NA
rec <- data.table(update_pass = 1L, cells_profiled = nrow(prof), cells_updated = sum(ok), at_floor = sum(prof$status == "floor"), at_cap = sum(prof$status == "ceiling"), sigma_median_before = stats::median(prof$sigma_before), sigma_median_after = stats::median(prof$sigma[ok]),
                  shrink_b_half = if (target != "cell") NA_real_ else if (is.null(b)) as.numeric(of("shrink_b_half")) else b, shrink_b_full = r$b_full, level_sigma = r$level, unprofiled = "level", moment_window = of("moment_window"), gamma_v_passes = of("gamma_v_passes"), sigma_target = target, sigma_product_k = k,
                  products_own = if (target == "product") nrow(r$by_good) else NA_integer_, product_weight_p50 = if (target == "product") stats::median(r$by_good$weight) else NA_real_, product_sigma_p10 = sp[1], product_sigma_p50 = sp[2], product_sigma_p90 = sp[3], track = TRUE, gammas = basename(tab_path))
lg_path <- paste0(sub("\\.rds$", "", out), "_sigma_track.csv"); fwrite(rec, lg_path)

pub <- if ("trim_reason" %in% names(r$table)) r$table[is.na(trim_reason)] else r$table; old <- if ("trim_reason" %in% names(tab)) tab[is.na(trim_reason)] else tab
cell <- function(t) unique(t[, .(importer = as.integer(importer), good = as.integer(good), sigma, opt_tariff)]); m <- merge(cell(old), cell(pub), by = c("importer", "good"), suffixes = c("_old", "_new"))
q <- function(x) paste(sprintf("%.3f", stats::quantile(x, c(.25, .5, .75), na.rm = TRUE)), collapse = " / ")
prod <- m[is.finite(opt_tariff_old) & is.finite(opt_tariff_new), .(old = stats::median(opt_tariff_old), new = stats::median(opt_tariff_new)), by = good]
src <- pub[, .(cells = uniqueN(paste(importer, good)), rows = .N), by = sigma_source][order(-rows)]
lines <- c("# Sigma on its own track: what changes in the table (patch 0177)", "",
  sprintf("Gammas: `%s`. Sigma: `%s`. Level %.3f, %s. %s cells, %s products, %s published rows.", basename(tab_path), basename(sig_path), r$level,
          if (target == "level") "for every cell" else if (target == "product") sprintf("one sigma per product with weight n / (n + %g) for its own (median weight %.2f)", k, stats::median(r$by_good$weight)) else sprintf("shrinkage weight %.3f%s", r$b_full, if (is.null(b)) " (the sigma run's own)" else sprintf(" (B = %.3f)", b)), format(nrow(m), big.mark = ","), format(uniqueN(m$good), big.mark = ","), format(nrow(pub), big.mark = ",")), "",
  "| | input table | output table |", "|---|---|---|",
  sprintf("| sigma, quartiles over cells | %s | %s |", q(m$sigma_old), q(m$sigma_new)), sprintf("| opt_tariff, quartiles over cells | %s | %s |", q(m$opt_tariff_old), q(m$opt_tariff_new)),
  sprintf("| opt_tariff, median over products of the product median | %.3f | %.3f |", stats::median(prod$old), stats::median(prod$new)), "",
  sprintf("ln(sigma - 1) moves by %+.3f at the median cell; a product's median opt_tariff by %+.1f%% at the median product, and products rank as before (Spearman %.3f). The gammas do not change.", stats::median(log(m$sigma_new - 1) - log(m$sigma_old - 1)), 100 * (stats::median(prod$new / prod$old) - 1), if (nrow(prod) > 2L) stats::cor(prod$old, prod$new, method = "spearman") else NA), "",
  "| sigma_source | cells | rows |", "|---|---|---|", sprintf("| `%s` | %s | %s |", src$sigma_source, format(src$cells, big.mark = ",", trim = TRUE), format(src$rows, big.mark = ",", trim = TRUE)))
if (!is.null(md)) { dir.create(dirname(md), recursive = TRUE, showWarnings = FALSE); writeLines(enc2utf8(lines), md, useBytes = TRUE) }
cat(lines[-(1:2)], sep = "\n"); cat(sprintf("\nWritten: %s, %s%s\n", out, lg_path, if (is.null(md)) "" else paste0(", ", md)))
