#!/usr/bin/env Rscript
# ============================================================================
# scripts/compare_record.R  (patch 0204)
#
# Does a record made again say the same as the committed one? The scripts behind the
# README write their numbers to results/NAME.json, over the committed file (the validation
# scripts to docs/methodology/NAME.csv); this one sets the file beside the version in
# Git and lists the numbers that moved. When and
# where a record was made (its `meta`: revision, time, minutes, paths) is left out.
#
# A number counts as moved if it is more than --tolerance of its size away (0.001 by
# default) and by more than a hundredth of that in absolute terms, so that a p-value
# of 1e-9 does not count beside one of 2e-9. Simulated and estimated numbers can move
# a little from one processor or R version to the next; see docs/replication.md.
#
# Usage (repo root; seconds):
#   Rscript scripts/compare_record.R results/NAME.json [more files] [--ref HEAD] [--tolerance 0.001] [--with OTHER]
# --with compares one file with another instead of with Git's version.
# Exit status: 0 nothing moved, 2 something did, 1 a file is missing.
# ============================================================================

CMR_META <- c("meta", "timestamp", "generated", "git_rev", "rev", "minutes", "elapsed", "paths", "run", "seconds")

#' Every value of a parsed JSON file by its place, "a$b[3]". @param x fromJSON(simplifyVector = FALSE). @return a named list of single values.
cmr_leaves <- function(x, at = "") {
  if (!is.list(x)) return(stats::setNames(list(x), at)); if (!length(x)) return(list())
  n <- names(x); here <- if (is.null(n)) sprintf("%s[%d]", at, seq_along(x)) else paste0(at, if (nzchar(at)) "$", n)
  keep <- if (is.null(n)) rep(TRUE, length(x)) else !n %in% CMR_META
  do.call(c, unname(Map(cmr_leaves, x[keep], here[keep])))
}

#' @param a the committed record. @param b the one made again.
#' @return data.frame (at, old, new, away): what moved, the furthest first; attribute "values": how many were compared.
cmr_moved <- function(a, b, tol = 0.001) {
  a <- cmr_leaves(a); b <- cmr_leaves(b); show <- function(v) if (is.null(v)) "nothing" else if (is.numeric(v)) format(v, digits = 7) else as.character(v); all <- union(names(a), names(b))
  path <- function(v) is.character(v) && grepl("[/\\\\]", v)                     # where an input lay is not a result
  one <- function(k) { x <- a[[k]]; y <- b[[k]]
    away <- if (is.null(x) && is.null(y) || path(x) && path(y)) 0 else if (is.null(x) || is.null(y)) Inf else if (is.numeric(x) && is.numeric(y)) { d <- abs(x - y); if (isTRUE(d > tol * max(abs(x), abs(y)) && d > tol / 100)) d / max(abs(x), abs(y)) else 0 } else if (identical(as.character(x), as.character(y))) 0 else Inf
    if (away > 0) data.frame(at = k, old = show(x), new = show(y), away = away) }
  r <- do.call(rbind, lapply(all, one)); if (is.null(r)) r <- data.frame(at = character(0), old = character(0), new = character(0), away = numeric(0))
  r <- r[order(-r$away), , drop = FALSE]; attr(r, "values") <- length(all); r
}

#' A record as nested lists. @param text its lines. @param csv a table instead of JSON: one list per column.
cmr_parse <- function(text, csv = FALSE) if (csv) lapply(utils::read.csv(text = text, stringsAsFactors = FALSE, check.names = FALSE), as.list) else jsonlite::fromJSON(paste(text, collapse = "\n"), simplifyVector = FALSE)

#' A file as Git has it, as lines. It goes through a file: on Windows R cuts the lines that it reads from a program at 8,095
#' bytes, and a record can be one long line (patch 0213). @param ref a revision. @param file its path in the repository.
cmr_git <- function(ref, file) {
  to <- tempfile(); on.exit(unlink(to)); s <- suppressWarnings(system2("git", c("show", shQuote(paste0(ref, ":", gsub("\\\\", "/", file)))), stdout = to, stderr = FALSE))
  if (!identical(as.integer(s), 0L)) stop("Git has no ", file, " at ", ref, call. = FALSE); sub("\r$", "", readLines(to, warn = FALSE, encoding = "UTF-8"))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); opt <- c("--ref", "--tolerance", "--with"); i <- match(opt, args); val <- function(k, default) if (is.na(i[k])) default else args[i[k] + 1L]
  files <- args[setdiff(seq_along(args), c(i, i + 1L))]; if (!length(files)) stop("usage: Rscript scripts/compare_record.R results/NAME.json [more files] [--ref HEAD] [--tolerance 0.001] [--with OTHER]", call. = FALSE)
  other <- val(3L, NA_character_); if (!is.na(other) && length(files) != 1L) stop("--with goes with one file", call. = FALSE); tol <- as.numeric(val(2L, "0.001")); moved <- FALSE
  read <- function(f) cmr_parse(readLines(f, warn = FALSE, encoding = "UTF-8"), grepl("[.]csv$", f))
  for (f in files) {
    if (!file.exists(f)) stop("no file ", f, call. = FALSE)
    a <- if (!is.na(other)) read(other) else cmr_parse(cmr_git(val(1L, "HEAD"), f), grepl("[.]csv$", f))
    r <- cmr_moved(a, read(f), tol); n <- attr(r, "values"); moved <- moved || nrow(r) > 0L
    cat(sprintf("%s: %s\n", f, if (!nrow(r)) sprintf("all %d values agree (within %g)", n, tol) else sprintf("%d of %d values moved by more than %g", nrow(r), n, tol)))
    for (k in seq_len(min(nrow(r), 20L))) cat(sprintf("  %s: %s -> %s\n", r$at[k], r$old[k], r$new[k])); if (nrow(r) > 20L) cat(sprintf("  and %d more\n", nrow(r) - 20L))
  }
  quit(save = "no", status = if (moved) 2L else 0L)
}
