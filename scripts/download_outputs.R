#!/usr/bin/env Rscript
# scripts/download_outputs.R
#
# Downloads published outputs from HuggingFace to data/derived/.
# Verifies SHA-256 checksums against data/manifest.csv.
# Wall time: depends on bandwidth; ~5-15 min on residential broadband.
#
# Usage: Rscript scripts/download_outputs.R [--force] [--no-verify]
#        Rscript scripts/download_outputs.R --release TAG --dir DIR
#        Rscript scripts/download_outputs.R [--revision REV] [--manifest PATH] [--dir DIR]
#
#   --force       re-download even if the local file already exists
#   --no-verify   skip SHA-256 verification (not recommended: the manifest
#                 has carried real checksums since v0.2.0, and verification
#                 is the point of the manifest)
#   --release     an earlier release: its files, checked against its own
#                 manifest (patch 0204; the tags must be in this clone:
#                 git fetch --tags)
#   --dir         put the files under this folder instead of here, e.g.
#                 --release v0.10.2 --dir ../te_v0.10.2 gives
#                 ../te_v0.10.2/data/derived/...
#   --revision    fetch at a hub revision (tag, 40-hex revision or branch)
#   --manifest    verify against another manifest
#
# Every release whose card entry carries a 40-hex data revision has a hub tag
# of the same name (created by patch 0116's runbook; each release creates its
# own since). The manifests of tags through v0.11.0 name `main`; --release
# fetches at the tag instead.
#
# This script intentionally does NOT use R/parse_cli.R: that parser is the
# estimation pipeline's CLI (it requires --data to be a valid BACI directory
# and validates --stage/--agg-level), which is the wrong contract for a
# download utility. Its flags and options are parsed inline.

source("R/dependencies.R")
source("R/load_outputs.R")

args <- commandArgs(trailingOnly = TRUE)

# (patch 0116) A typo fails loudly rather than being silently ignored.
usage <- "Usage: Rscript scripts/download_outputs.R [--force] [--no-verify] [--release TAG --dir DIR] [--revision REV] [--manifest PATH]"
flags <- c("--force", "--no-verify"); opts_with_value <- c("--release", "--dir", "--revision", "--manifest")
val <- list(); seen <- character(0); i <- 1L
while (i <= length(args)) {
  a <- args[i]
  if (a %in% flags) { seen <- c(seen, a); i <- i + 1L; next }
  if (a %in% opts_with_value) {
    if (i == length(args) || startsWith(args[i + 1L], "--")) stop(a, " needs a value\n", usage, call. = FALSE)
    val[[a]] <- args[i + 1L]; i <- i + 2L; next
  }
  stop("Unknown argument: ", a, "\n", usage, call. = FALSE)
}

if (!is.null(val[["--release"]])) {
  if (is.null(val[["--dir"]])) stop("--release needs --dir, a folder of its own: here its files would take the place of the current ones\n", usage, call. = FALSE)
  if (any(c("--revision", "--manifest") %in% names(val))) stop("--release already says which manifest and revision\n", usage, call. = FALSE)
  val[["--manifest"]] <- release_manifest(val[["--release"]]); val[["--revision"]] <- val[["--release"]]
}

load_outputs(
  force         = "--force" %in% seen,
  verify        = !("--no-verify" %in% seen),
  revision      = val[["--revision"]],
  manifest_path = if (is.null(val[["--manifest"]])) "data/manifest.csv" else val[["--manifest"]],
  dir           = if (is.null(val[["--dir"]])) "." else val[["--dir"]]
)
