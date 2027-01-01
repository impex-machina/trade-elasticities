#!/usr/bin/env Rscript
# ============================================================================
# scripts/subsample_runs.R  (patch 0204)
#
# The runs on 2% of the products, and what is read from them: whether products
# come back in other years, whether exporters within a cell do, how sigma moves with
# the unit-value rule, and whether sigma differs by product at all. Until patch 0204
# they were started by hand; this script makes them from BACI in one go, writes the
# records into a folder of its own and says how far they are from the committed ones.
#
# The runs, at the runner's defaults, which are the release's settings (25 of the
# 1,240 products, --product-seed 20260926):
#   full                      all years, from the published Stage 1; at the end sigma is
#                             solved again at four unit-value thresholds
#   odd, even                 the changes of odd and of even years: Stage 2b alone, with
#                             Stages 1 and 2a of `full`
#   early, late               1995-2009 and 2010-2024, each with Stages 1 and 2a of its own
#   early_sigma, late_sigma   the two periods once more, stopped at the products' sigma,
#                             solved after three passes of Stage 2b instead of one (the
#                             setting of patch 0180, when the question was read)
#
# Usage (repo root; the published files in data/derived; 1 1/2 hours with 10 cores, about
# 10 GB of disk):
#   Rscript scripts/subsample_runs.R --data ../BACI_HS92_V202601 --out ../te_2pct [--ncores N]
#       [--only full,odd] [--read-only] [--stage1 FILE] [--product-sample 0.02] [--published data/derived]
# A finished run is not made again, so the script can be stopped and started. `full`
# leaves a raw cache of all products and years behind, which the measurements on BACI
# itself start from (docs/replication.md, 3.3). --read-only makes no run.
# ============================================================================

SSR_PREFIX <- "baci_hs92_v202601_elast_country_hs4"; SSR_REGIONAL <- "baci_hs92_v202601_elast_regional_hs4"
SSR_FLAGS <- list(full = c("--stage2-sigma-update-trim-grid", "1.5,2,3,off"),
                  odd = c("--stage", "2b", "--t-parity", "odd"), even = c("--stage", "2b", "--t-parity", "even"),
                  early = c("--minyear", "1995", "--maxyear", "2009"), late = c("--minyear", "2010", "--maxyear", "2024"),
                  early_sigma = c("--minyear", "1995", "--maxyear", "2009", "--stage2-gamma-v-passes", "3", "--stage2-sigma-only"),
                  late_sigma = c("--minyear", "2010", "--maxyear", "2024", "--stage2-gamma-v-passes", "3", "--stage2-sigma-only"))
SSR_FROM <- list(odd = "full", even = "full", early_sigma = "early", late_sigma = "late")   # whose Stage 1 a run starts from

ssr_done <- function(dir, run) file.exists(file.path(dir, paste0(SSR_PREFIX, if (grepl("_sigma$", run)) "_sigma_update_pass1.csv" else "_fixed_sigma.rds")))

#' The files a run starts from. @return data.table-free list(from, to) of paths; `link`: large, linked instead of copied.
ssr_inputs <- function(run, out, stage1) {
  here <- function(r, f) file.path(out, r, f); s1 <- paste0(SSR_PREFIX, "_feenstra_sigma.rds"); src <- SSR_FROM[[run]]
  from <- if (run == "full") stage1 else if (!is.null(src)) here(src, s1); to <- if (length(from)) here(run, s1)
  if (run %in% c("odd", "even")) { f <- paste0(SSR_REGIONAL, "_fixed_sigma.rds"); from <- c(from, here("full", f)); to <- c(to, here(run, f)) }
  list(from = from, to = to)
}

#' What is read from the runs. @return list of (name, script, args, needs): the record's name, the runs it needs.
ssr_readings <- function(out, rec, published, stage1) {
  at <- function(r, f = "_fixed_sigma.rds") file.path(out, r, paste0(SSR_PREFIX, f)); dir <- function(r) file.path(out, r); s1 <- "_feenstra_sigma.rds"; main <- file.path(published, "stage2b", paste0(SSR_PREFIX, "_fixed_sigma.rds"))
  J <- function(n) c("--json", file.path(rec, paste0(n, ".json")), "--md", file.path(rec, paste0(n, ".md"))); O <- function(n) c("--out", file.path(rec, paste0(n, ".json")), "--md", file.path(rec, paste0(n, ".md")))
  R <- function(name, script, args, needs, file = NULL) list(name = name, script = script, args = args, needs = needs, file = file)
  four <- c("odd", "even", "early", "late")
  list(R("product_window_census", "analysis/product_window_census.R", c("--w0", dir("early"), "--w1", dir("late"), "--pairs", paste0(dir("odd"), ",", dir("even"), ";", dir("early"), ",", dir("late")), J("product_window_census")), four),
       R("product_summary_census", "analysis/product_summary.R", c("--stage2b", main, "--odd", at("odd"), "--even", at("even"), "--early", at("early"), "--late", at("late"), "--table", file.path(rec, "product_summary.csv"), J("product_summary_census")), four, main),
       R("stage2_reliability_v0160_cfg", "analysis/stage2_reliability.R", c("--runs", file.path(rec, "reliability_runs.csv"), "--stage2a", file.path(out, "full", paste0(SSR_REGIONAL, "_fixed_sigma.rds")), O("stage2_reliability_v0160_cfg")), c("full", four)),
       R("sigma_update_sensitivity_census_0181", "analysis/sigma_update_sensitivity_census.R", c("--run", dir("full"), J("sigma_update_sensitivity_census_0181")), "full"),
       R("sigma_product_census_0180", "analysis/sigma_product_census.R", c("--early", dir("early_sigma"), "--late", dir("late_sigma"), J("sigma_product_census_0180")), c("early_sigma", "late_sigma")),
       R("sigma_window_census_v0110", "analysis/sigma_window_census.R", c("--early", at("early", s1), "--late", at("late", s1), "--full", stage1, "--label", "v0110", O("sigma_window_census_v0110")), c("early", "late")),
       R("sigma_eb_period_census_v0110", "analysis/sigma_eb_period_census.R", c("--early", at("early", s1), "--late", at("late", s1), "--label", "v0110", O("sigma_eb_period_census_v0110")), c("early", "late")))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  data <- get_arg("--data"); out <- get_arg("--out"); read_only <- "--read-only" %in% args; pub <- get_arg("--published", "data/derived"); s1 <- get_arg("--stage1", file.path(pub, "stage1", paste0(SSR_PREFIX, "_feenstra_sigma.rds")))
  runs <- strsplit(get_arg("--only", paste(names(SSR_FLAGS), collapse = ",")), ",", fixed = TRUE)[[1L]]; rec <- if (is.null(out)) "" else file.path(out, "records")
  if (is.null(out) || (is.null(data) && !read_only) || !all(runs %in% names(SSR_FLAGS))) stop("usage: Rscript scripts/subsample_runs.R --data ../BACI_HS92_V202601 --out ../te_2pct [--ncores N] [--only full,odd,even,early,late,early_sigma,late_sigma] [--read-only]", call. = FALSE)
  if (!file.exists(s1)) stop("no published Stage-1 table at ", s1, ": Rscript scripts/download_outputs.R gets it", call. = FALSE)
  if (!is.null(data) && !dir.exists(data)) stop("no folder ", data, call. = FALSE)
  rs <- file.path(R.home("bin"), "Rscript"); say <- function(...) { cat(format(Sys.time(), "%H:%M"), " ", ..., "\n", sep = ""); utils::flush.console() }; dir.create(rec, recursive = TRUE, showWarnings = FALSE)
  if (!read_only) for (r in runs) {
    d <- file.path(out, r); if (ssr_done(d, r)) { say(r, ": there already"); next }
    dir.create(d, recursive = TRUE, showWarnings = FALSE); p <- ssr_inputs(r, out, s1); if (length(p$from)) { gone <- p$from[!file.exists(p$from)]; if (length(gone)) stop(r, " starts from ", paste(gone, collapse = ", "), ", which is not there", call. = FALSE); if (!all(file.copy(p$from, p$to, overwrite = TRUE))) stop("could not copy into ", d, call. = FALSE) }
    cache <- file.path(out, names(SSR_FLAGS), paste0(SSR_PREFIX, "_raw_cache.rds")); mine <- file.path(d, basename(cache[1L])); have <- setdiff(cache[file.exists(cache)], mine)   # read from BACI once, then linked from run to run
    if (!file.exists(mine) && length(have) && !suppressWarnings(file.link(have[1L], mine))) file.copy(have[1L], mine)
    say(r, ": started; log in ", file.path(d, "run.log")); t0 <- Sys.time()
    a <- c("scripts/run_estimation.R", "--data", data, "--out-dir", d, "--product-sample", get_arg("--product-sample", "0.02"), "--product-seed", "20260926", if (!is.null(get_arg("--ncores"))) c("--ncores", get_arg("--ncores")), SSR_FLAGS[[r]])
    s <- suppressWarnings(system2(rs, shQuote(a), stdout = file.path(d, "run.log"), stderr = file.path(d, "run.log"))); if (!identical(as.integer(s), 0L) || !ssr_done(d, r)) stop(r, " did not finish: see ", file.path(d, "run.log"), call. = FALSE)
    say(sprintf("%s: done in %.0f minutes", r, as.numeric(difftime(Sys.time(), t0, units = "mins"))))
  }
  t <- paste0(SSR_PREFIX, "_fixed_sigma.rds"); writeLines(c("config,split,path", sprintf("%s,%s,%s", rep(c("v0160_cfg", "v0160_period"), each = 2L), c("A", "B"), file.path(out, c("odd", "even", "early", "late"), t))), file.path(rec, "reliability_runs.csv"))
  cmr <- new.env(); sys.source("scripts/compare_record.R", envir = cmr); parse <- function(f) jsonlite::fromJSON(paste(readLines(f, warn = FALSE, encoding = "UTF-8"), collapse = "\n"), simplifyVector = FALSE)
  for (x in ssr_readings(out, rec, pub, s1)) {
    miss <- x$needs[!vapply(x$needs, function(r) ssr_done(file.path(out, r), r), TRUE)]; if (length(miss)) { say(x$name, ": waits for ", paste(miss, collapse = ", ")); next }
    if (!is.null(x$file) && !file.exists(x$file)) { say(x$name, ": needs ", x$file); next }
    log <- file.path(rec, paste0(x$name, ".log")); s <- suppressWarnings(system2(rs, shQuote(c(x$script, x$args)), stdout = log, stderr = log)); if (!identical(as.integer(s), 0L)) { say(x$name, ": stopped, see ", log); next }
    old <- file.path("results", paste0(x$name, ".json")); m <- cmr$cmr_moved(parse(old), parse(file.path(rec, paste0(x$name, ".json"))), 0.01)
    say(x$name, ": ", if (!nrow(m)) sprintf("as committed (%d values within 1%%)", attr(m, "values")) else sprintf("%d of %d values are more than 1%% from the committed ones; the furthest: %s, %s -> %s", nrow(m), attr(m, "values"), m$at[1L], m$old[1L], m$new[1L]))
  }
}
