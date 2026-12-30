#!/usr/bin/env Rscript
# ============================================================================
# scripts/make_data_files.R  (patch 0204)
#
# From a run of the pipeline to the published data files, in one step: puts each
# table where data/manifest.csv has it, splits the country table into the main table
# and the supply file, makes the product tables and writes the Parquet copies. With
# --compare it says how far each table is from the published one. Nothing is
# estimated here; docs/replication.md, section 2, has the run that comes before.
#
# Usage (repo root; about 10 minutes and 10 GB of memory on the full tables):
#   Rscript scripts/make_data_files.R --run RUN_DIR --out DIR [--compare data/derived]
# RUN_DIR is the --out-dir of scripts/run_estimation.R. DIR gets the folders that
# data/derived has (stage1, stage2a, stage2b, product), and records/ with what the
# steps wrote down. It must not be data/derived: the downloaded files stay as they are.
# The files under validation/ come from validation/*.R, not from a run.
# ============================================================================

suppressPackageStartupMessages(library(data.table))

#' Which file of a run becomes which published file. @param run the run's folder. @param prefix such as baci_hs92_v202601_elast.
#' @return data.table (from, to): paths in the run and under the output folder; the country table itself is split, not copied.
mdf_plan <- function(run, prefix) {
  ctry <- paste0(prefix, "_country_hs4"); reg <- paste0(prefix, "_regional_hs4_fixed_sigma")
  upd <- list.files(run, sprintf("^%s_sigmaupd[0-9]+[.]rds$", reg)); u <- as.integer(sub("^.*_sigmaupd([0-9]+)[.]rds$", "\\1", upd))
  data.table(from = c(paste0(ctry, "_feenstra_sigma.rds"), if (length(upd)) upd[which.max(u)] else paste0(reg, ".rds"),   # Stage 2a is run again at the updated sigma; the last one is published
                      paste0(ctry, c("_summary.rds", "_summary.txt", "_sigma_update_passes.csv", "_gamma_v_refresh.csv", "_sigma_track.csv", "_sigma_by_product.csv"))),
             to = c(file.path("stage1", paste0(ctry, "_feenstra_sigma.rds")), file.path("stage2a", paste0(reg, ".rds")),
                    file.path("stage2b", paste0(ctry, c("_summary.rds", "_summary.txt", "_sigma_update_passes.csv", "_gamma_v_refresh.csv", "_sigma_track.csv", "_sigma_by_product.csv")))))
}

#' How far one table is from another with the same keys. @param tol relative differences above it count.
#' @return list: rows (in both), only_a, only_b, and columns: name, share of the common rows that differ, the median relative difference of those.
mdf_compare <- function(a, b, keys = intersect(c("importer", "exporter", "good"), names(a)), tol = 0.001) {
  a <- as.data.table(a); b <- as.data.table(b); code <- function(x) if (is.numeric(x)) as.character(as.integer(x)) else sub("^0+(?=.)", "", as.character(x), perl = TRUE)
  ka <- do.call(paste, lapply(keys, function(k) code(a[[k]]))); kb <- do.call(paste, lapply(keys, function(k) code(b[[k]]))); m <- match(ka, kb); ia <- which(!is.na(m)); ib <- m[ia]
  cols <- setdiff(intersect(names(a), names(b)), keys)
  one <- function(k) { x <- a[[k]][ia]; y <- b[[k]][ib]; if (is.factor(x)) x <- as.character(x); if (is.factor(y)) y <- as.character(y)
    if (is.numeric(x) && is.numeric(y)) { r <- abs(x - y) / pmax(abs(y), 1e-9); r[is.na(x) & is.na(y)] <- 0; r[is.na(r)] <- Inf; d <- r > tol } else { d <- !(is.na(x) & is.na(y)) & (is.na(x) | is.na(y) | as.character(x) != as.character(y)); r <- rep(NA_real_, length(d)) }
    data.table(column = k, share = if (length(d)) mean(d) else 0, size = if (any(d)) as.numeric(stats::median(r[d])) else 0) }
  list(rows = length(ia), only_a = sum(is.na(m)), only_b = nrow(b) - length(unique(ib)), columns = rbindlist(lapply(cols, one)), missing = setdiff(names(b), names(a)))
}

mdf_read <- function(f) if (grepl("[.]rds$", f)) readRDS(f) else fread(f, colClasses = list(character = if ("good" %in% names(fread(f, nrows = 0L))) "good" else character(0)))

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag) { i <- match(flag, args); if (is.na(i) || i == length(args)) NULL else args[i + 1L] }
  run <- get_arg("--run"); out <- get_arg("--out"); pub <- get_arg("--compare")
  if (is.null(run) || !dir.exists(run) || is.null(out)) stop("usage: Rscript scripts/make_data_files.R --run RUN_DIR --out DIR [--compare data/derived]", call. = FALSE)
  abs_path <- function(p) normalizePath(p, winslash = "/", mustWork = FALSE); if (identical(abs_path(out), abs_path("data/derived"))) stop("--out is data/derived itself: choose another folder, so that the published files stay as they are", call. = FALSE)
  if (!is.null(pub) && !dir.exists(pub)) stop("--compare: no folder ", pub, " (Rscript scripts/download_outputs.R fills data/derived)", call. = FALSE)
  tab <- list.files(run, "_country_hs4_fixed_sigma[.]rds$"); if (length(tab) != 1L) stop("no finished country table (*_country_hs4_fixed_sigma.rds) in ", run, call. = FALSE)
  prefix <- sub("_country_hs4_fixed_sigma[.]rds$", "", tab); plan <- mdf_plan(run, prefix); gone <- plan$from[!file.exists(file.path(run, plan$from))]
  if (length(gone)) stop("the run has no ", paste(gone, collapse = ", "), ": were its settings those of a release?", call. = FALSE)
  for (d in c("stage1", "stage2a", "stage2b", "product", "records")) dir.create(file.path(out, d), recursive = TRUE, showWarnings = FALSE)
  if (!all(file.copy(file.path(run, plan$from), file.path(out, plan$to), overwrite = TRUE))) stop("could not copy into ", out, call. = FALSE)
  main <- file.path(out, "stage2b", tab); prod <- file.path(out, "product", paste0(prefix, "_hs4_product_summary.csv")); rec <- function(f) file.path(out, "records", f)
  step <- function(...) { a <- c(...); cat("Rscript", a, "\n"); s <- system2(file.path(R.home("bin"), "Rscript"), shQuote(a)); if (!identical(as.integer(s), 0L)) stop(a[1L], " failed", call. = FALSE) }
  step("scripts/split_supply_side.R", "--in", file.path(run, tab), "--out", main, "--json", rec("country_table_split.json"))
  step("analysis/product_summary.R", "--stage2b", main, "--table", prod, "--json", rec("product_summary_census.json"), "--md", rec("product_summary_census.md"))
  pq <- new.env(); sys.source("scripts/export_parquet.R", envir = pq); src <- sub("^data/derived/", "", pq$PQ_SOURCES); src <- file.path(out, sub("baci_hs92_v202601_elast", prefix, src, fixed = TRUE))
  for (f in src) { r <- pq$pq_export_one(f); cat(sprintf("wrote %s: %s rows, %d columns\n", basename(r$parquet), format(r$rows, big.mark = ","), r$cols)) }
  if (!is.null(pub)) {
    cat("\nAgainst ", pub, " (a value differs if it is more than 0.1% away):\n", sep = "")
    for (f in c(src, file.path(out, plan$to[grepl("[.]csv$", plan$to)]))) { rel <- substring(f, nchar(out) + 2L); g <- file.path(pub, rel); if (!file.exists(g)) { cat("  ", rel, ": not there\n", sep = ""); next }
      a <- mdf_read(f); b <- mdf_read(g); keys <- intersect(c("importer", "exporter", "good", "pass", "refresh"), intersect(names(a), names(b))); if (!length(keys)) { a$row <- seq_len(nrow(a)); b$row <- seq_len(nrow(b)); keys <- "row" }
      z <- mdf_compare(a, b, keys); w <- z$columns[share > 0][order(-share)]
      cat(sprintf("  %s: %s rows in both, %s only here, %s only there; %s\n", rel, format(z$rows, big.mark = ","), format(z$only_a, big.mark = ","), format(z$only_b, big.mark = ","),
                  if (!nrow(w)) sprintf("all %d columns agree", nrow(z$columns)) else paste0(nrow(w), " of ", nrow(z$columns), " columns differ: ", paste(sprintf("%s in %.2f%% of rows", utils::head(w$column, 6L), 100 * utils::head(w$share, 6L)), collapse = ", ")))) }
  }
}
