#' R/dependencies.R
#'
#' Consolidated CRAN package dependencies for the trade-elasticities pipeline.
#' All unconditional library() calls live here; R/ files do not call library()
#' at top level. (Exception: worker-scoped library() inside clusterEvalQ blocks
#' in estimate_parallel.R and stage1_liml_wrapper.R load packages into PSOCK
#' worker sessions and are intentionally not consolidated here.)
#'
#' Sourced by: scripts/*.R, analysis/*.R, validation/*.R.
#' Required packages are pinned in renv.lock (see Section 5 of the plan).
#'
#' Namespace-qualified dependencies, used via :: and NOT force-loaded here.
#' renv still pins each in the lockfile.
#'   Required (the calling code always needs them when its path runs):
#'     openssl — SHA-256 checksums in R/load_outputs.R (openssl::sha256),
#'              called namespace-qualified. Needed whenever outputs are
#'              downloaded/verified (scripts/download_outputs.R).
#'   Optional (Suggests-style; only some input paths need them):
#'     haven   — only when reading Stata .dta input (R/load_baci.R). The .rds
#'              and .csv input paths need no haven.
#'
#' parallel ships with R but is NOT attached by default; the pipeline calls
#' detectCores(), makeCluster(), parLapply(), mclapply() etc. UNqualified,
#' so it must be attached here (library below), not merely installed.
#'
#' ggplot2 draws the paper's figures (paper/exhibits.R, namespace-qualified) and
#' is not attached here (patch 0206).
#'
#' Other base/recommended packages used via :: (stats, utils, methods, tools)
#' are attached by default or namespace-qualified, and are NOT declared here.
#'
#' Depends on: none
suppressPackageStartupMessages({
  library(data.table)
  library(parallel)
  library(Rcpp)
  library(optparse)
})
