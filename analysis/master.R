#!/usr/bin/env Rscript
# ============================================================================
# analysis/master.R
#
# From the published files to the numbers that the texts rest on, and to the
# paper's tables and figures:
#
#   1. analysis/00_setup.R reads data/derived and writes results/stage1_summary.json,
#      stage2b_summary.json, pillar2_summary.json (the first stage where the truth is
#      known), pillar3_summary.json (standard errors where the truth is known) and
#      bootstrap_se_summary.json;
#   2. paper/exhibits.R makes the tables and figures from these and the other records.
#
# scripts/build_readme.R then fills README and record of limitations in from the
# same records.
#
# Usage (repo root; data/derived filled by scripts/download_outputs.R; a few minutes):
#   Rscript analysis/master.R [--rerun-validation]
# --rerun-validation: first run the two simulations behind the Tables A5 and A6 again,
#   validation/capture_liml_validation.R and validation/monte_carlo_se.R (10 minutes),
#   and put their files into docs/methodology and data/derived/validation.
#
# (patch 0206) Until then this ran six more scripts, 01 to 06, whose figures were
# those of a plan for the paper from before v0.3.0. They are in the tag v0.17.0.
# ============================================================================

args <- commandArgs(trailingOnly = TRUE)
if (length(bad <- setdiff(args, "--rerun-validation"))) stop("unknown: ", paste(bad, collapse = " "), "\nusage: Rscript analysis/master.R [--rerun-validation]", call. = FALSE)

source("R/dependencies.R")
source("R/load_outputs.R")
source("R/utils_general.R")

# stops where a file of the manifest is missing
verify_manifest_complete()

if ("--rerun-validation" %in% args) {
  source("validation/capture_liml_validation.R", local = TRUE)
  source("validation/monte_carlo_se.R", local = TRUE)
  # 00_setup.R reads docs/methodology; the copies beside the other data files follow
  dir.create("data/derived/validation", showWarnings = FALSE, recursive = TRUE)
  for (f in c("liml_validation_tier1a.csv", "liml_validation_tier1b.csv",
              "se_calibration_mc_summary.csv", "se_calibration_mc_per_param.csv"))
    file.copy(file.path("docs/methodology", f), file.path("data/derived/validation", f), overwrite = TRUE)
}

source("analysis/00_setup.R")            # in the global environment, as 00_setup.R expects
rm(stage1, stage2b, stage2b_flagged); invisible(gc())

status <- system2(file.path(R.home("bin"), "Rscript"), "paper/exhibits.R")
if (!identical(as.integer(status), 0L)) stop("paper/exhibits.R failed", call. = FALSE)
message("Done: the summaries are in results/, the tables and figures in paper/exhibits.md and paper/exhibits/. ",
        "README and record of limitations: Rscript scripts/build_readme.R")
