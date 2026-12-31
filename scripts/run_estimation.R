#!/usr/bin/env Rscript
#' ===========================================================================
#' scripts/run_estimation.R
#'
#' The three-stage estimation, from BACI's yearly files to the country table.
#' The defaults are the settings of the current release (docs/methodology/
#' estimator.md); docs/replication.md, section 2, says what comes after it.
#'
#' USAGE:
#'   Rscript scripts/run_estimation.R --data /path/to/BACI_HS92_V202601 \
#'                                    --out-dir results/2026-05 \
#'                                    --ncores 8 \
#'                                    --stage all
#'
#'   Rscript scripts/run_estimation.R --help     # full option listing
#'
#' SOURCE FILE LOCATION:
#'   Path resolution for feen94_het_baci.R and the two .cpp files follows
#'   the same env-var pattern as the test suite:
#'     1. TRADE_ELAST_SRC, if set
#'     2. Falls back to a path relative to this script
#'   If neither resolves, the runner errors before parsing CLI args (the
#'   message tells the user which env var to set).
#' ===========================================================================


# ---- 1. Locate source files ------------------------------------------------
# We need feen94_het_baci.R, the two .cpp files, AND R/parse_cli.R + R/build_config.R.
# They are in this repository's R/ and src/ folders.

.locate_source_dir <- function() {
  env_dir <- Sys.getenv("TRADE_ELAST_SRC", unset = "")
  if (nzchar(env_dir) && dir.exists(env_dir) &&
      file.exists(file.path(env_dir, "feen94_het_baci.R"))) {
    return(normalizePath(env_dir))
  }
  # B10 FIX (v0.3.0): fall back to this repo's R/ directory, where the
  # feen94_het_baci.R wrapper has lived since the step-3 refactor. The
  # README's replication instructions (`Rscript scripts/run_estimation.R
  # --data <dir>`) never mention TRADE_ELAST_SRC, so a fresh clone
  # previously failed here before parsing CLI args. The env var still
  # takes precedence for non-standard layouts.
  args <- commandArgs(trailingOnly = FALSE)
  file_arg <- grep("^--file=", args, value = TRUE)
  script_dir <- if (length(file_arg) == 1L) {
    dirname(sub("^--file=", "", file_arg))
  } else {
    "."
  }
  repo_r <- normalizePath(file.path(script_dir, "..", "R"), mustWork = FALSE)
  if (dir.exists(repo_r) && file.exists(file.path(repo_r, "feen94_het_baci.R"))) {
    return(repo_r)
  }
  # Sourced interactively from the repo root
  cwd_r <- normalizePath(file.path(".", "R"), mustWork = FALSE)
  if (dir.exists(cwd_r) && file.exists(file.path(cwd_r, "feen94_het_baci.R"))) {
    return(cwd_r)
  }
  stop("Cannot locate feen94_het_baci.R. Set TRADE_ELAST_SRC to the ",
       "source directory:\n  ",
       "Sys.setenv(TRADE_ELAST_SRC = '/path/to/source')\nor in PowerShell:\n  ",
       "$env:TRADE_ELAST_SRC = 'C:\\path\\to\\source'",
       call. = FALSE)
}

.locate_repo_root <- function() {
  args <- commandArgs(trailingOnly = FALSE)
  file_arg <- grep("^--file=", args, value = TRUE)
  if (length(file_arg) == 1L) {
    script_path <- sub("^--file=", "", file_arg)
    return(normalizePath(file.path(dirname(script_path), ".."),
                          mustWork = FALSE))
  }
  # Sourced interactively — assume cwd
  normalizePath(".")
}

src_dir  <- .locate_source_dir()
repo_dir <- .locate_repo_root()

# Source consolidated package dependencies first (C3, D14), then the CLI
# parser and config builder from the repo's R/ directory.
source(file.path(repo_dir, "R", "dependencies.R"))
source(file.path(repo_dir, "R", "parse_cli.R"))
source(file.path(repo_dir, "R", "build_config.R"))


# ---- 2. Parse CLI before doing anything expensive --------------------------
opts <- parse_cli()

cat("Three-stage pipeline\n")
cat(sprintf("  Data:             %s\n", opts$data))
cat(sprintf("  Output:           %s (run records too, patch 0111)\n", opts$out_dir))
cat(sprintf("  Years:            %d -- %s\n",
            opts$minyear,
            if (is.na(opts$maxyear)) "max" else as.character(opts$maxyear)))
cat(sprintf("  Aggregation:      %s\n", opts$agg_level))
cat(sprintf("  Cores:            %d\n", opts$ncores))
if (!is.null(opts$defaults_of)) cat(sprintf("  Defaults of:      %s (--defaults-of, patch 0182)\n", opts$defaults_of))
cat(sprintf("  Shrinkage lambda: %g (Stage 2a: %g)\n", opts$shrinkage_lambda, if (is.null(opts$stage2a_lambda)) 0.05 else opts$stage2a_lambda))   # patch 0177
cat(sprintf("  Stage:            %s\n", opts[["stage"]]))
cat(sprintf("  BW lag mode:      %s | exporter weight: %s | reference rule: %s | export total: %s\n", opts$bw_lag, opts$exporter_weight, opts$stage2_reference_rule, opts$stage2_export_total))   # patch 0091 / 0105 / 0107
cat(sprintf("  Export moment:    %s | Stage-2a handoff rows: %s\n", opts$stage2_export_moment, opts$stage2a_handoff_rows))   # patch 0110
cat(sprintf("  Stage-1 HLIML:    %s\n", opts$stage1_hliml))
cat(sprintf("  Experiment flags: Stage-1 reference rule %s | Stage-2b ridge scale %s%s\n", opts$stage1_reference_rule,
            opts$stage2_ridge_scale,
            if (identical(opts$stage2_ridge_scale, "cell")) sprintf(" (tau2 %g)", opts$stage2_ridge_tau2) else ""))   # patch 0132 (parse_cli sets both defaults; %||% is not defined yet here)
cat(sprintf("  Moment window:    Stage 1 %d | Stage 2 and the sigma update %d (1 = annual changes, 3 = annual x three-year products)\n",   # patch 0175
            opts$stage1_moment_window, opts$stage2_moment_window))
cat(sprintf("  Stage-1 CF rule:  %s\n", opts$stage1_cf_admissibility))
cat(sprintf("  Stage-1 neg-omega: %s\n", opts$stage1_negative_omega))
cat(sprintf("  Stage-1 edge SE:  %s\n", opts$stage1_edge_se))
cat(sprintf("  Stage-1 Step-2 VCE: %s\n", opts$stage1_step2_vce))
cat(sprintf("  Stage-1 sigma cap: %g | capped-cell omega in priors: %s | sigma fallback pin: %s\n",   # patch 0084
            opts$stage1_sigma_cap, opts$stage1_capped_omega,
            if (is.na(opts$stage2_sigma_fallback_pin)) "none" else format(opts$stage2_sigma_fallback_pin, digits = 17)))
cat(sprintf("  Stage-1 UV trim:  %s\n", if (is.na(opts$stage1_uv_trim)) "off" else sprintf("|d ln p| < %.1f", opts$stage1_uv_trim)))
cat(sprintf("  Stage-2 gradient: %s\n", opts$stage2_gradient))
cat(sprintf("  Stage-2 ridge domain: %s\n", if (is.null(opts$stage2_ridge_domain)) "legacy" else opts$stage2_ridge_domain))
cat(sprintf("  Stage-2 SE form: %s\n", if (is.null(opts$stage2_se)) "legacy" else opts$stage2_se))
cat(sprintf("  Stage-2 fallback: %s\n", if (is.null(opts$stage2_fallback)) "best" else opts$stage2_fallback))   # patch 0077/0080
cat(sprintf("  Stage-2b prior rows: %s\n", if (is.null(opts$stage2b_prior_source)) "estimated" else opts$stage2b_prior_source))   # patch 0079/0080
cat(sprintf("  Stage-2 trim: %s\n", if (is.null(opts[["stage2_trim"]])) "v2" else opts[["stage2_trim"]]))   # patch 0083; absent == v2 since v0.9.0 (patch 0116: the header said legacy)
cat(sprintf("  Stage-2 sigma update: %s%s%s\n", opts$stage2_sigma_update_mode,   # patch 0152
            if (identical(opts$stage2_sigma_update_mode, "import")) sprintf(" (passes: %d, scope: %s, floor 1.02, cap = --stage1-sigma-cap)", as.integer(opts$stage2_sigma_update_passes), opts$stage2_sigma_update_scope) else "",
            if (identical(opts$stage2_sigma_update_mode, "import") && !is.null(opts$stage2_sigma_target) && opts$stage2_sigma_target != "cell")   # patch 0179
              sprintf(" | target: %s", if (opts$stage2_sigma_target == "level") paste0("one sigma for every cell", if (identical(opts$stage2_sigma_publish, "product")) sprintf("; published: one per good, weight n / (n + %g) against the level (patch 0181)", opts$stage2_sigma_product_k) else "") else sprintf("one sigma per good, weight n / (n + %g) against the level", opts$stage2_sigma_product_k))
            else if (identical(opts$stage2_sigma_update_mode, "import") && !is.null(opts$stage2_sigma_shrink_b) && is.finite(opts$stage2_sigma_shrink_b) && opts$stage2_sigma_shrink_b > 0)
              sprintf(" | shrink: B = %.3f (half-window), b_full = %.3f", opts$stage2_sigma_shrink_b, 2 * opts$stage2_sigma_shrink_b / (1 + opts$stage2_sigma_shrink_b))
            else if (identical(opts$stage2_sigma_update_mode, "import")) " | shrink: off" else ""))   # patch 0154/0155
if (isTRUE(opts$stage2_sigma_only)) cat("  Stops at sigma:   --stage2-sigma-only (no table is written)\n")   # patch 0177
if (identical(opts$stage2_sigma_update_mode, "import")) {   # patch 0165
  .gvr_cap <- if (is.null(opts$stage2_gamma_v_refresh)) 8L else as.integer(opts$stage2_gamma_v_refresh)            # patch 0169: the absent defaults of
  .gvr_tol <- if (is.null(opts$stage2_refresh_until)) 0.01 else as.numeric(opts$stage2_refresh_until)   # parse_cli() (closed, 8, 0.01)
  .gvr_damp <- if (is.null(opts$stage2_damp_weight)) 1 else as.numeric(opts$stage2_damp_weight)          # patch 0170: 1 = undamped
  .gvr_dfrom <- if (is.null(opts$stage2_damp_from)) 3L else as.integer(opts$stage2_damp_from)
  .gvr_sticky <- if (is.null(opts$stage2_sticky_lookup)) TRUE else isTRUE(opts$stage2_sticky_lookup)   # patch 0172; on by default since 0173
  .gvr_sfrom <- if (is.null(opts$stage2_sticky_from)) 3L else as.integer(opts$stage2_sticky_from)
  cat(sprintf("  Stage-2 sigma profile: %s | gamma_V refreshes: %s | trim-grid diagnostic: %s\n",   # (%||% is not defined yet here)
              if (is.null(opts$stage2_sigma_profile)) "closed" else opts$stage2_sigma_profile,
              paste0(if (.gvr_cap == 0L) "none" else if (.gvr_tol > 0) sprintf("up to %d, stopping at the first that moves fewer than %s of rows and of cells' opt_tariff by more than 1%%", .gvr_cap, sprintf("%g%%", 100 * .gvr_tol))
                     else sprintf("exactly %d (no stop rule)", .gvr_cap),
                     if (.gvr_cap > 0L && .gvr_damp < 1) sprintf("; damped from refresh %d (weight %g)", .gvr_dfrom, .gvr_damp) else "",   # patch 0170
                     if (.gvr_cap > 0L && .gvr_sticky) sprintf("; sticky lookup from refresh %d (a row that leaves the lookup keeps its last value)", .gvr_sfrom)   # patch 0172
                     else if (.gvr_cap > 0L) "; lookup not sticky (--stage2-gamma-v-refresh-no-sticky: the rule through v0.14.0)" else ""),   # patch 0173
              if (is.null(opts$stage2_sigma_update_trim_grid)) "off" else opts$stage2_sigma_update_trim_grid))
}
if (identical(opts$stage2_sigma_update_mode, "import"))   # patch 0167
  cat(sprintf("  Stage-2 sigma tail of the trim: %s | unprofiled cells with a Stage-1 sigma: %s | resume from: %s | refreshes continued from: %s\n",
              if (is.null(opts$stage2_trim_sigma_tail)) "auto" else opts$stage2_trim_sigma_tail,
              if (is.null(opts$stage2_sigma_update_unprofiled)) "level" else opts$stage2_sigma_update_unprofiled,
              if (is.null(opts$stage2b_resume_from)) "off (gamma_V passes run)" else opts$stage2b_resume_from,
              if (is.null(opts$stage2b_refresh_from)) "off" else opts$stage2b_refresh_from))   # patch 0169
cat(sprintf("  Stage-2 gamma_V source: %s%s | passes: %s | export period count: %s | sigma edge: %s | sigma pole: %s\n",   # patch 0085/0086/0099
            opts$stage2_gamma_v_source, if (identical(opts$stage2_gamma_v_source, "table")) paste0(" (", opts$stage2_gamma_v_table, ")") else "",
            if (is.null(opts$stage2_gamma_v_passes)) 1L else opts$stage2_gamma_v_passes, opts$stage2_export_period_count,
            if (is.null(opts$stage2_sigma_edge)) "fallback" else opts$stage2_sigma_edge,
            if (is.null(opts$stage2_sigma_pole_rule) || identical(opts$stage2_sigma_pole_rule, "none")) "none"
            else sprintf("%s (c = %s SE)", opts$stage2_sigma_pole_rule, if (is.null(opts$stage2_sigma_pole_se)) 1 else opts$stage2_sigma_pole_se)))
cat(sprintf("  Stage-2 Tier-1 min destinations: %s\n", if (!is.null(opts$stage2_tier1_min_dests) && opts$stage2_tier1_min_dests >= .Machine$integer.max) "Inf (every exporter but the reference import-only; arm D)" else if (is.null(opts$stage2_tier1_min_dests)) "2" else as.character(opts$stage2_tier1_min_dests)))   # patch 0159 (the header prints before the library, so no %||% here)
cat(sprintf("  Stage-2 prior: %s (eps %s) | maxit: %s | ref export moment: %s | import constant: %s | product sample: %s | t-parity: %s\n\n",
            if (is.null(opts[["stage2_prior"]])) "log" else opts[["stage2_prior"]], if (is.null(opts$stage2_prior_eps)) 0.01 else opts$stage2_prior_eps,
            if (is.null(opts$stage2_maxit)) 5000L else opts$stage2_maxit,
            if (is.null(opts$stage2_ref_export_moment)) "on" else opts$stage2_ref_export_moment,
            if (is.null(opts$stage2_import_constant)) "on" else opts$stage2_import_constant,
            if (is.null(opts$product_sample)) 1 else opts$product_sample, if (is.null(opts$t_parity)) "all" else opts$t_parity))


# ---- 3. Source library ----------------------------------------------------
# feen94_het_baci.R resolves its own location via .this_file_dir() and
# locates the .cpp files relative to that (CWD-independent), so we source
# it by absolute path with no setwd() (C2, D13).
source(file.path(src_dir, "feen94_het_baci.R"))


# ---- 4. Build config from CLI options -------------------------------------
config <- build_config(opts)
# (patch 0111) the run's records -- checkpoints, the optimizer-fallback table,
# the tail-trim record -- go to --out-dir beside the outputs (every derived
# stage config copies `config`); through patch 0110 they went to the working
# directory. run_record_base() in R/output_paths.R.
config$run_record_dir <- opts$out_dir
ncores <- opts$ncores

# Output prefixes include --out-dir so all downstream concatenations
# (paste0(out_base_*, "_feenstra_sigma.rds")) land in the right place.
out_base_country  <- build_output_path(config, opts$out_dir, scope = "country")
out_base_regional <- build_output_path(config, opts$out_dir, scope = "regional")

cat(sprintf("  Country output base:  %s\n", out_base_country))
cat(sprintf("  Regional output base: %s\n\n", out_base_regional))


# ---- 5. Stage gating helper ------------------------------------------------
# Encodes which stages to run given --stage. 'all' delegates to the
# downstream file.exists() checks (current behavior — resume from cache).
# Specific stages bypass those checks and force a recompute, but error
# if upstream outputs don't exist.

#' Decide whether a stage should run, and assert upstream outputs exist
#' when a specific stage is requested.
should_run <- function(stage, opts, paths) {
  if (opts[["stage"]] == "all") return(TRUE)
  if (opts[["stage"]] != stage) return(FALSE)

  # Specific stage requested: assert upstream files exist
  upstream <- switch(
    stage,
    "1"  = character(0),
    "2a" = paths$sigma_file,
    "2b" = c(paths$sigma_file, paths$regional_file)
  )
  missing <- upstream[!file.exists(upstream)]
  if (length(missing) > 0L) {
    stop(sprintf("--stage %s requires upstream output(s) that do not exist:\n  %s",
                 stage, paste(missing, collapse = "\n  ")),
         call. = FALSE)
  }
  TRUE
}


# ===========================================================================
#  DATA PREPARATION — LOAD ONCE, REUSE EVERYWHERE
# ===========================================================================
# Same as the original runner. Skip when --stage 2a or 2b are requested
# and the per-stage prepared_dt isn't needed (rare; safer to just always
# prepare since prepare_data is cheap relative to the cache file load).

raw_cache_file <- paste0(out_base_country, "_raw_cache.rds")

if (file.exists(raw_cache_file)) {
  cat("Loading cached raw data...\n")
  raw_cache <- readRDS(raw_cache_file)
  cat(sprintf("  %s obs from cache\n\n", format(nrow(raw_cache), big.mark = ",")))
} else {
  config_raw <- config
  config_raw$use_regions <- FALSE
  raw_cache <- prepare_raw_data(config_raw)
  part <- paste0(raw_cache_file, ".part"); saveRDS(raw_cache, part)   # patch 0211: a run cut short while it writes leaves no half cache behind for the next to load
  if (!file.rename(part, raw_cache_file)) stop("could not give the raw cache its name: ", raw_cache_file)
  cat(sprintf("  Cached to: %s\n\n", raw_cache_file))
}

# (patch 0107) --stage2-export-total all: read the all-value export totals once
# for both panels (prepare_data() maps them to regions for Stage 2a).
if (identical(opts$stage2_export_total, "all")) {
  .et_path <- if (!is.null(opts$export_totals_path) && nzchar(opts$export_totals_path)) opts$export_totals_path else paste0(out_base_country, "_export_totals.rds")
  if (!file.exists(.et_path)) stop("--stage2-export-total all: export-totals table not found at ", .et_path, " (build it with scripts/build_export_totals.R)")
  config$export_totals_tbl <- data.table::as.data.table(readRDS(.et_path))
  cat(sprintf("Export totals (all value, incl. flows without a quantity): %s rows from %s\n\n", format(nrow(config$export_totals_tbl), big.mark = ","), .et_path))
}

cat("Preparing country-level estimation data...\n")
config_country <- config
config_country$use_regions <- FALSE
# (patch 0071) --product-sample FRAC --product-seed N: exact for Stage 2
# (patch 0166) drawn from the whole panel's products (the cache's "goods_universe"), so two year
# windows get the same products; a cache written before patch 0166 falls back to its own products.
if (!is.null(opts$product_sample) && is.finite(opts$product_sample) && opts$product_sample < 1) {
  .ps <- sample_products_universe(raw_cache, opts$product_sample, opts$product_seed)
  data.table::setDT(raw_cache)
  raw_cache <- raw_cache[good %in% .ps$keep]
  cat(sprintf("Product sample: %d of %d goods kept (frac %.4f, seed %d)%s%s; %s obs\n\n",
              length(.ps$keep), .ps$n_universe, opts$product_sample, as.integer(opts$product_seed),
              if (.ps$from_universe) "" else " [drawn from this cache's own products: it predates patch 0166]",
              if (.ps$n_absent > 0L) sprintf("; %d of them have no trade in this window", .ps$n_absent) else "",
              format(nrow(raw_cache), big.mark = ",")))
}
prep_country <- prepare_data(config_country, raw_cache = raw_cache)
# (patch 0074) --t-parity odd|even: keep half the differenced observations by t
# parity, AFTER prepare_data (lags and shares already attached), for same-period
# split-half experiments; the Stage-2a priors/lookups come from a full-panel 2a
# table, so this is for --stage 2b passes.
if (!is.null(opts$t_parity) && opts$t_parity != "all") {
  .n0 <- nrow(prep_country$dt)
  # (patch 0133) t_parity_keep() in R/utils_general.R: odd / even by t (as
  # before), or the block halves, whose first level year is the panel's
  .y0 <- min(prep_country$dt$t) - 1L
  prep_country$dt <- prep_country$dt[t_parity_keep(t, opts$t_parity, y0 = .y0)]
  cat(sprintf("t-parity filter (%s): %s of %s differenced observations kept\n\n", opts$t_parity,
              format(nrow(prep_country$dt), big.mark = ","), format(.n0, big.mark = ",")))
  if (moment_window_on(config_country))   # patch 0175
    cat("  NOTE: under --stage2-moment-window 3 a kept difference reads its neighbours' years too, so the two halves share data; compare\n",
        "  two year windows (--minyear / --maxyear) for reliability, not the halves\n\n", sep = "")
}
dt_country <- prep_country$dt
cat(sprintf("  Country data: %s obs\n\n",
            format(nrow(dt_country), big.mark = ",")))

cat("Preparing regional estimation data...\n")
config_regional <- config
config_regional$use_regions <- TRUE
prep_regional <- prepare_data(config_regional, raw_cache = raw_cache)
dt_regional <- prep_regional$dt
cat(sprintf("  Regional data: %s obs\n\n",
            format(nrow(dt_regional), big.mark = ",")))


# Paths used by both stage gating and the stage bodies below
paths <- list(
  sigma_file    = paste0(out_base_country,  "_feenstra_sigma.rds"),
  regional_file = paste0(out_base_regional, "_fixed_sigma.rds"),
  country_file  = paste0(out_base_country,  "_fixed_sigma.rds")
)


# ===========================================================================
#  STAGE 1: FEENSTRA (1994) SIGMA + GAMMA_COMMON
# ===========================================================================

if (should_run("1", opts, paths)) {
  sigma_file <- paths$sigma_file
  
  if (file.exists(sigma_file) && opts[["stage"]] == "all") {
    cat("\n========== STAGE 1: LOADING SIGMA ESTIMATES ==========\n")
    cat(sprintf("  Found: %s\n\n", sigma_file))
    sigma_estimates <- readRDS(sigma_file)
  } else {
    cat("\n========== STAGE 1: HLIML (Grant & Soderbery 2024) ==========\n")
    cat("  Estimator: HLIML with Fuller LIML feasibility fallback\n")
    cat(sprintf("  HLIML method: %s%s\n", opts$stage1_hliml,
                switch(opts$stage1_hliml,
                       closed = " (closed-form eigenvector; boundary routing for cells failing both HLIML and Step 2)",
                       bfgs   = " (v0.5.x wall-penalized BFGS; bit-for-bit reproducer)",
                       both   = " (census mode: bfgs routing + closed form alongside)", "")))
    cat("  Diagnostics: Kleibergen-Paap F, Sargan J, Stock-Yogo screening\n\n")
    
    # run_stage1_liml expects raw BACI columns: (importer, exporter, good, t, value, quantity)
    # prepare_raw_data() returns:               (importer, exporter, good, year, cusval, quantity)
    # Rename to match the wrapper's expected schema.
    baci_for_liml <- copy(raw_cache)
    setnames(baci_for_liml,
             old = c("year", "cusval"),
             new = c("t",    "value"))
    # (patch 0119) the year window reaches Stage 1 as it reaches Stage 2: through
    # patch 0118 --maxyear was applied to the cached panel only inside
    # prepare_data(), so a 1995-2009 run estimated sigma through the cache's last
    # year. A no-op for the production window (the cache's own).
    .n_s1 <- nrow(baci_for_liml)
    baci_for_liml <- year_window(baci_for_liml, config_country$minyear, config_country$maxyear, col = "t")
    if (nrow(baci_for_liml) != .n_s1)
      cat(sprintf("  Year window applied to Stage 1: %d-%s (%s obs dropped)\n", config_country$minyear,
                  if (is.null(config_country$maxyear) || is.na(config_country$maxyear)) "max" else as.character(config_country$maxyear),
                  format(.n_s1 - nrow(baci_for_liml), big.mark = ",")))
    
    # Stage 1 output file from run_stage1_liml is the "rich" 30-column LIML output.
    # We write it to a sibling path so the legacy filename is preserved for traceability.
    liml_output_path <- sub("_feenstra_sigma\\.rds$",
                            "_feenstra_sigma_liml.rds",
                            sigma_file)
    
    run_stage1_liml(
      baci_dt       = baci_for_liml,
      output_path   = liml_output_path,
      n_cores       = ncores,
      min_year      = config_country$minyear,
      min_exporters = config_country$min_exporters,
      min_periods   = config_country$min_periods,
      hliml_method  = opts$stage1_hliml,
      cf_admissibility = opts$stage1_cf_admissibility,   # patch 0043
      negative_omega   = opts$stage1_negative_omega,      # patch 0046
      edge_se          = opts$stage1_edge_se,             # patch 0049
      uv_outlier_threshold = opts$stage1_uv_trim,         # patch 0057 (NA = off)
      reference_rule   = opts$stage1_reference_rule,      # patch 0132 (default "levels" from parse_cli)
      moment_window    = config_country$stage1_moment_window,   # patch 0175 (1 = every release)
      step2_vce        = opts$stage1_step2_vce,           # patch 0061
      sigma_cap        = opts$stage1_sigma_cap,           # patch 0084 (10 = <= v0.8.3)
      verbose       = TRUE
    )
    
    # ---- Translate LIML schema → Stage 2 schema ------------------------------
    # Stage 2 reads `sigma`, `gamma`, `convergence`. The LIML output names them
    # `sigma`, `gamma_common`, and `status` ("ok" / various failure strings).
    # Rename + derive convergence here so Stage 2 doesn't need to know about
    # the upstream schema.
    #
    # B5 FIX (v0.3.0): Stage 2's `gamma` must be on the omega scale — the
    # inverse export-supply elasticity that het_obj_fixed_sigma optimizes
    # (its Eq. 10/11 coefficients are gamma/(1+gamma)/(sigma-1), i.e.
    # Soderbery's parameterization; cf. build_config's Soderbery-Table-2
    # defaults gamma_start = gamma_V_default = 0.69). The previous
    # translation renamed the wrapper's `gamma_common` = omega/(1+omega)
    # — a BOUNDED transform — into `gamma`, so the Stage 2a shrinkage
    # anchor (ln_gamma_prior), the plateau fallback, gamma_V_default, and
    # the Tier-3 imputations were all built on the wrong scale,
    # systematically pulling gamma down (by ~ln(1+omega) in logs). Use the
    # omega column directly; gamma_common stays in the rich LIML output.
    cat("\nTranslating LIML schema -> Stage 2 schema...\n")
    sigma_estimates <- readRDS(liml_output_path)
    setDT(sigma_estimates)
    sigma_estimates[, gamma := omega]
    sigma_estimates[, convergence := fifelse(status == "ok", 0L, -99L)]
    sigma_estimates[, good     := as.character(good)]
    sigma_estimates[, importer := as.integer(importer)]
    saveRDS(finalize_saved_output(sigma_estimates), sigma_file)
    cat(sprintf("  LIML output (rich): %s\n", liml_output_path))
    cat(sprintf("  Stage 2 input:      %s\n", sigma_file))
  }
} else {
  # --stage 2a or 2b — load existing Stage 1 output
  sigma_estimates <- readRDS(paths$sigma_file)
  cat(sprintf("Loaded Stage 1 output: %s\n", paths$sigma_file))
}
# (patch 0175) a Stage-1 table built from annual x three-year products says so in
# a column; a loaded table keeps its own moments whatever the flag says.
.s1_mw <- if ("stage1_moment_window" %in% names(sigma_estimates)) 3L else 1L
if (.s1_mw != as.integer(config_country$stage1_moment_window))
  cat(sprintf("  NOTE: this Stage-1 table was built with --stage1-moment-window %d, not %d\n", .s1_mw, as.integer(config_country$stage1_moment_window)))

# The clean set: converged Stage-1 cells with sigma > 1, then (patch 0086)
# --stage2-sigma-edge fallback -- cells whose sigma is a box edge leave it --
# then (patch 0099) --stage2-sigma-pole-rule fallback -- cells whose sigma is
# within --stage2-sigma-pole-se SEs of the pole leave it; both take the
# fallback sigma, supply no sigma_V and leave the priors. Built by
# stage2_sigma_clean() (patch 0103), which also returns each cell's sigma
# provenance for the sigma_source column -- the same code path
# scripts/add_sigma_source.R uses on an existing table.
.sc <- stage2_sigma_clean(sigma_estimates,
                          edge_rule = if (is.null(opts$stage2_sigma_edge)) "fallback" else opts$stage2_sigma_edge,               # patch 0087: absent == fallback
                          pole_rule = if (is.null(opts$stage2_sigma_pole_rule)) "fallback" else opts$stage2_sigma_pole_rule,     # patch 0101: absent == fallback
                          pole_c    = if (is.null(opts$stage2_sigma_pole_se)) 1 else opts$stage2_sigma_pole_se)
sigma_clean <- .sc$clean
sigma_source_lookup <- .sc$source
if (isTRUE(.sc$n_edge_dropped > 0L)) {
  cat(sprintf("  sigma-edge cells dropped from the clean set (fallback sigma, no sigma_V, out of the priors): %s\n",
              format(.sc$n_edge_dropped, big.mark = ",")))
}
if (isTRUE(.sc$n_pole_dropped > 0L)) {
  cat(sprintf("  sigma-pole cells dropped from the clean set (sigma - 1 < %s * SE; fallback sigma, no sigma_V, out of the priors): %s\n",
              if (is.null(opts$stage2_sigma_pole_se)) 1 else opts$stage2_sigma_pole_se, format(.sc$n_pole_dropped, big.mark = ",")))
}
sigma_fallback <- median(sigma_clean$sigma, na.rm = TRUE)
# (patch 0084) --stage2-sigma-fallback-pin: hold the fallback sigma at a given
# value instead of the clean-cell median, so an experiment that changes the
# clean-cell population (a different Stage-1 cap) does not also move the
# sigma of every fallback row through the median. NA (default) = computed.
if (!is.null(opts$stage2_sigma_fallback_pin) && !is.na(opts$stage2_sigma_fallback_pin)) {
  cat(sprintf("  sigma fallback pinned: %.17g (computed median would be %.17g)\n",
              opts$stage2_sigma_fallback_pin, sigma_fallback))
  sigma_fallback <- opts$stage2_sigma_fallback_pin
}

cat(sprintf("\nStage 1: %s clean cells (of %s)\n",
            format(nrow(sigma_clean), big.mark = ","),
            format(nrow(sigma_estimates), big.mark = ",")))
cat(sprintf("  sigma median=%.3f, IQR=[%.3f, %.3f]\n",
            median(sigma_clean$sigma),
            quantile(sigma_clean$sigma, 0.25),
            quantile(sigma_clean$sigma, 0.75)))
cat(sprintf("  gamma (omega-scale) median=%.3f (used as Stage 2a prior)\n\n",
            median(sigma_clean$gamma, na.rm = TRUE)))


# Build Stage-1 priors (used by Stage 2a).
# B5 FIX (v0.3.0): gamma is now omega-scale (see schema translation above).
# Exclude cells where omega is a boundary artifact rather than an estimate:
# adjust == 5 reports the omega cap (10), and omega_floored cells sit at the
# 1e-4 admissibility floor (log = -9.2, which would drag per-good log-medians
# toward the floor for heavily-floored goods). Both are documented in the
# README's Known Limitations as caps/floors, not estimates.
# F2 (v0.4.0): also exclude omega_capped -- under B9 semantics, adjust == 4
# covers sigma-at-cap cells whose omega may ALSO sit at the cap (~0.6% of ok
# cells); without this clause those omega = 10 values leak into the priors.
feenstra_gamma_clean <- sigma_clean[!is.na(gamma) & gamma > 0 &
                                      adjust != 5L &
                                      !(omega_floored %in% TRUE) &
                                      !(omega_capped %in% TRUE)]
# (patch 0084) --stage1-capped-omega drop: a sigma-capped cell (adjust 4, or a
# boundary optimum on the sigma edge) has no sigma estimate, and on an
# adjust-4 cell the published omega was computed at the UNCAPPED Step-2 sigma
# and sits beside sigma = cap -- not a point of the inversion. Under "drop"
# such cells' omega stays out of the Stage-2a priors; "keep" (default) is
# the rule through v0.8.3.
if (identical(opts$stage1_capped_omega, "drop") && "sigma_capped" %in% names(feenstra_gamma_clean)) {
  n_before <- nrow(feenstra_gamma_clean)
  feenstra_gamma_clean <- feenstra_gamma_clean[!(sigma_capped %in% TRUE)]
  cat(sprintf("  Capped-cell omega dropped from the Stage-2a priors: %s of %s cells\n",
              format(n_before - nrow(feenstra_gamma_clean), big.mark = ","), format(n_before, big.mark = ",")))
}
feenstra_priors <- feenstra_gamma_clean[, .(
  ln_gamma_prior = median(log(gamma), na.rm = TRUE)
), by = good]

cat(sprintf("Stage 2a starting values from Feenstra: %d products, median gamma=%.3f\n\n",   # patch 0103: the plateau replacement was retired in v0.9.0
            nrow(feenstra_priors),
            exp(median(feenstra_priors$ln_gamma_prior))))

# Exit cleanly if only Stage 1 was requested.
# Without this, the script falls through to Stage 2a code at line 326,
# which tries to readRDS the regional_file that doesn't exist when stages
# 2a/2b haven't been run yet.
if (opts[["stage"]] == "1") {
  cat("========== STAGE 1 ONLY: PIPELINE EXITING ==========\n")
  cat(sprintf("  Stage 1 output:   %s\n", paths$sigma_file))
  cat(sprintf("  Rich LIML output: %s\n", liml_output_path))
  quit(save = "no", status = 0L)
}

# ===========================================================================
#  STAGE 2a: REGIONAL GAMMA (fixed sigma)
# ===========================================================================

# (patch 0163) What each stage's summary file reports as its structural defaults
# and starting value. Through patch 0162 both summaries were written from the
# base `config`, i.e. build_config()'s placeholders (sigma_V 2.88, gamma_V 0.69:
# Soderbery's Table 2 medians), which no Stage-2 pass uses -- the published
# v0.12.0 summary says so beside a run whose sigma_V default was the level
# sigma and whose gamma_V default was the median good-level prior. Each stage
# that is ESTIMATED in this run replaces its entry with the config it ran
# under (stage2_summary_cfg(), R/summary.R); a stage whose table is loaded from
# a file reports "not recorded".
summary_cfg_regional <- stage2_summary_cfg(config, NULL)
summary_cfg_country  <- stage2_summary_cfg(config, NULL)

if (should_run("2a", opts, paths)) {
  regional_file <- paths$regional_file

  if (file.exists(regional_file) && opts[["stage"]] == "all") {
    cat("========== STAGE 2a: LOADING REGIONAL ESTIMATES ==========\n")
    cat(sprintf("  Found: %s\n\n", regional_file))
    regional_results <- readRDS(regional_file)
  } else {
    # Stage 2a shrinkage lambda: light ridge pull toward the Stage-1
    # good-level priors. Defined BEFORE the banner so the banner cannot
    # drift from the value actually used (the pre-v0.3.1 banner claimed
    # lambda=0 while the config used 0.05). Whether 2a should be fully
    # unshrunk (lambda=0) is a methodological choice, not a display fix;
    # v0.2.0 and v0.3.0 both published with 0.05, so it stays.
    lambda_2a <- opts$stage2a_lambda %||% 0.05   # patch 0177: --stage2a-lambda

    cat("========== STAGE 2a: REGIONAL GAMMA (fixed sigma, light shrinkage) ==========\n")
    cat(sprintf("  Shrinkage lambda=%g (ridge pull toward Stage-1 good-level priors)\n",
                lambda_2a))
    cat(if (identical(opts[["stage2_trim"]], "v2")) "  Plateau fallback: off under --stage2-trim v2 (the gamma tail trim handles the extremes)\n\n"
        else "  Plateau fallback: gamma > 20 replaced by Feenstra anchor\n\n")

    config_2a <- config_regional
    config_2a$shrinkage_lambda <- lambda_2a
    config_2a$ridge_scale <- "none"                    # patch 0132: the ridge-scale experiment is Stage 2b's only
    config_2a$shrinkage_priors <- feenstra_priors

    rmap <- build_region_map()
    sigma_wr <- copy(sigma_clean)
    sigma_wr[, region := assign_regions(as.integer(importer), rmap)]
    regional_sigma <- sigma_wr[, .(sigma = median(sigma, na.rm = TRUE)),
                                by = .(importer = region, good)]
    config_2a$sigma_lookup   <- regional_sigma
    config_2a$sigma_fallback <- sigma_fallback

    config_2a$sigma_V_default <- sigma_fallback
    # (patch 0092) 'clean': the median omega over the whole clean set,
    # floored / capped / sigma-edge cells included (every release through
    # v0.9.1); 'priors': the median over the rows the good-level priors use
    # (feenstra_gamma_clean), so the Stage-2a default gamma_V and the gamma
    # start share the priors' population -- the default since v0.10.0
    # (patch 0101; build_config(): absent == 'priors'). Comment corrected in
    # patch 0147; it still described 'clean' as the default.
    config_2a$gamma_V_default <- stage2a_gamma_v_default(sigma_clean, feenstra_gamma_clean,
                                                         config$stage2a_gamma_v_default)
    config_2a$sigma_start     <- sigma_fallback
    config_2a$gamma_start     <- config_2a$gamma_V_default

    config_2a$sigma_V_lookup <- regional_sigma
    config_2a$gamma_V_lookup <- NULL

    regional_results <- estimate_all_fixed_sigma(
      config_2a, ncores = ncores, prepared_dt = dt_regional)
    summary_cfg_regional <- stage2_summary_cfg(config, config_2a)   # patch 0163: the values this Stage 2a used

    # Plateau fallback.
    # B6 FIX (v0.3.0): three repairs to the replacement step —
    #   (1) only replace rows whose good actually has a prior (a missing
    #       prior previously wrote gamma := NA silently);
    #   (2) invalidate the stale gamma_se / gamma_se_total for replaced rows
    #       (the SE belonged to the pre-replacement blow-up) and tag the
    #       status so the rows are filterable downstream;
    #   (3) recompute opt_tariff / opt_tariff_all per (importer, good) cell
    #       after replacement (they were previously left at values derived
    #       from the replaced gamma).
    # The prior itself is now omega-scale (B5).
    # (patch 0083) the plateau replacement is a level-ridge-era rule (v0.3.0 B6):
    # under the log ridge gamma is bounded and the tail trim handles the
    # extremes, and the rows it imputes at the Stage-1 prior read as estimated
    # downstream (they entered the Stage-2b prior medians). Off under v2.
    if (identical(opts[["stage2_trim"]], "v2")) {
      cat("  Plateau fallback: off under --stage2-trim v2\n")
    } else {
    plateau_threshold <- 20
    has_tier <- "tier" %in% names(regional_results)
    plateau_idx <- if (has_tier) {
      regional_results$gamma > plateau_threshold &
        regional_results$tier != 3L &
        !is.na(regional_results$tier)
    } else {
      regional_results$gamma > plateau_threshold
    }

    n_plateau <- sum(plateau_idx, na.rm = TRUE)
    if (n_plateau > 0L) {
      fb <- feenstra_priors[regional_results[plateau_idx], on = "good"]
      has_prior <- !is.na(fb$ln_gamma_prior)
      n_no_prior <- sum(!has_prior)
      if (n_no_prior > 0L) {
        cat(sprintf("  Plateau fallback: %d cells lack a prior for their good; left at the plateau estimate\n",
                    n_no_prior))
      }
      repl_idx <- which(plateau_idx)[has_prior]
      cat(sprintf("  Plateau fallback: %d cells with gamma > %d replaced by the good-level prior\n",
                  length(repl_idx), plateau_threshold))
      if (length(repl_idx) > 0L) {
        regional_results[repl_idx, gamma := exp(fb$ln_gamma_prior[has_prior])]
        if ("gamma_se" %in% names(regional_results))
          regional_results[repl_idx, gamma_se := NA_real_]
        if ("gamma_se_total" %in% names(regional_results))
          regional_results[repl_idx, gamma_se_total := NA_real_]
        if ("gamma_se_status" %in% names(regional_results))
          regional_results[repl_idx, gamma_se_status := "plateau_fallback"]

        # Recompute optimal tariffs after the replacement -- for every cell,
        # through the published-row definition (patch 0081; only the touched
        # cells can change, since estimate_all_fixed_sigma() already applied
        # the same function after the trim).
        ot <- recompute_opt_tariff(regional_results)
        cat(sprintf("  Plateau fallback: opt_tariff recomputed over published rows, %s cells changed\n",
                    format(ot$n_changed, big.mark = ",")))
      }
    }
    }   # patch 0083: end of the legacy plateau block

    saveRDS(finalize_saved_output(regional_results), regional_file)
  }
} else {
  regional_results <- readRDS(paths$regional_file)
  cat(sprintf("Loaded Stage 2a output: %s\n", paths$regional_file))
}

# Save regional summary + CSV (cheap; run regardless of stage gating)
cat("\nSaving regional summary...\n")
# (patch 0110) --stage2a-handoff-rows: which Stage-2a rows build Stage 2b's
# priors, regional gamma_V and starting values ('all' = every release).
regional_handoff <- stage2a_handoff_rows(regional_results, opts$stage2a_handoff_rows)
if (nrow(regional_handoff) < nrow(regional_results))
  cat(sprintf("  Stage-2a handoff: %s published rows (%s flagged rows left out)\n",
              format(nrow(regional_handoff), big.mark = ","),
              format(nrow(regional_results) - nrow(regional_handoff), big.mark = ",")))
regional_clean <- regional_handoff[!is.na(sigma) & !is.na(gamma) & gamma > 0]
write_estimation_summary(regional_results, summary_cfg_regional, out_base_regional,   # patch 0163
                         step1_results = NULL, scope = "regional")
fwrite(regional_results, paste0(out_base_regional, "_fixed_sigma.csv"))
cat(sprintf("  CSV: %s_fixed_sigma.csv\n\n", out_base_regional))


# ===========================================================================
#  STAGE 2b PRIORS (built from Stage 2a output)
# ===========================================================================

# (patch 0079/0080) --stage2b-prior-source {estimated|all}: which Stage-2a rows
# the good-level prior and the reference-destination gamma_V are medians over.
# "estimated" (v0.8.3 default) uses directly estimated rows only
# (is_estimated_row()); "all" (every release through v0.8.2) includes the
# Tier-3 rows Stage 2a imputed at the Stage-1 prior. See
# stage2b_priors_from_regional().
prior_rows_rule <- if (is.null(opts$stage2b_prior_source)) "estimated" else opts$stage2b_prior_source
s2b_priors <- stage2b_priors_from_regional(regional_clean, rows = prior_rows_rule)
country_priors <- s2b_priors$country_priors

cat(sprintf("Stage 2b priors (from Stage 2a, rows = %s: %s of %s rows): %d products, median gamma=%.3f\n\n",
            prior_rows_rule,
            format(s2b_priors$n_rows_used, big.mark = ","), format(s2b_priors$n_rows_all, big.mark = ","),
            nrow(country_priors),
            exp(median(country_priors$ln_gamma_prior))))

# Exit cleanly if only Stage 2a was requested. Same crash pattern as
# above: Stage 2b's else-branch tries to readRDS a country_file that
# doesn't exist when Stage 2b hasn't been run.
if (opts[["stage"]] == "2a") {
  cat("========== STAGE 2a ONLY: PIPELINE EXITING ==========\n")
  cat(sprintf("  Stage 2a output: %s\n", paths$regional_file))
  quit(save = "no", status = 0L)
}

# ===========================================================================
#  STAGE 2b: COUNTRY GAMMA (fixed sigma + shrinkage toward Stage 2a)
# ===========================================================================

if (should_run("2b", opts, paths)) {
  country_file <- paths$country_file

  if (file.exists(country_file) && opts[["stage"]] == "all") {
    cat("========== STAGE 2b: LOADING COUNTRY ESTIMATES ==========\n")
    cat(sprintf("  Found: %s\n\n", country_file))
    country_results <- readRDS(country_file)
  } else {
    cat("========== STAGE 2b: COUNTRY GAMMA (fixed sigma + shrinkage) ==========\n")
    cat(sprintf("  Shrinkage lambda=%.3f, prior=Stage 2a regional gamma\n\n",
                config$shrinkage_lambda))

    config_2b <- config_country
    # F7 (v0.4.0): character keys throughout -- dt_country's importer is
    # character, so stop relying on integer-to-string coercion in the joins.
    # (patch 0090) The sigma, sigma_se and adjust lookups are built from the
    # SAME clean set, so a cell that left it (no Stage-1 estimate, or a sigma
    # on a box edge under --stage2-sigma-edge fallback) carries no Stage-1
    # SE or adjust code into Stage 2b. Through v0.9.0 the SE and adjust
    # lookups were built from the FULL Stage-1 table: the 13,810 edge cells
    # took the fallback sigma while the propagation step still read their
    # Stage-1 SE -- finite on the omega-edge corner cells (adjust 6/8) -- so
    # sigma_se, dgamma_dsigma, gamma_se_total and sigma_robust were published
    # for a sigma the table does not carry. stage2b_sigma_lookups() in
    # R/iteration_helpers.R; scripts/apply_sigma_edge_se_rule.R corrects an
    # existing table.
    .lk <- stage2b_sigma_lookups(sigma_clean)
    config_2b$sigma_lookup        <- .lk$sigma_lookup
    config_2b$sigma_se_lookup     <- .lk$sigma_se_lookup
    config_2b$sigma_adjust_lookup <- .lk$sigma_adjust_lookup
    config_2b$sigma_fallback   <- sigma_fallback
    config_2b$shrinkage_priors <- country_priors
    config_2b$shrinkage_lambda <- config$shrinkage_lambda
    config_2b$tier1_min_periods <- config$tier1_min_periods
    config_2b$tier1_min_dests   <- config$tier1_min_dests
    config_2b$tier2_min_periods <- config$tier2_min_periods

    config_2b$sigma_V_default <- sigma_fallback
    # (patch 0211) --pooled-from: what a run on some of the products cannot know, from the log of a run on all of them
    pooled <- read_pooled(opts$pooled_from)
    if (!is.null(pooled)) cat(sprintf("  Taken over all products, from %s: default gamma_V %.4f, then %.4f; level of sigma %.4f; gamma kept from %.3g to %.3g\n\n", opts$pooled_from, pooled$log$prior_median_before[1L], pooled$log$prior_median_after[1L], pooled$log$level_sigma[1L], pooled$tails[1L], pooled$tails[2L]))
    config_2b$gamma_V_default <- if (is.null(pooled)) exp(median(country_priors$ln_gamma_prior)) else pooled$log$prior_median_before[1L]
    config_2b$sigma_start     <- sigma_fallback
    config_2b$gamma_start     <- config_2b$gamma_V_default

    config_2b$sigma_V_lookup <- .lk$sigma_V_lookup   # patch 0090: the same clean set

    rmap_2b <- build_region_map()
    gam_V_regional <- s2b_priors$gam_V_regional   # patch 0079: same row rule as the prior
    country_codes_2b <- unique(as.integer(dt_country$importer))
    cty_to_region <- data.table(
      cty_code = country_codes_2b,
      region   = assign_regions(country_codes_2b, rmap_2b))
    gam_V_country <- merge(cty_to_region, gam_V_regional, by = "region",
                            allow.cartesian = TRUE)
    config_2b$gamma_V_lookup <- gam_V_country[, .(
      importer = as.character(cty_code), good, gamma)]
    # (patch 0085) --stage2-gamma-v-source table: exporter-specific gamma_V from a
    # previous Stage-2b pass (directly estimated, converged rows), used ahead
    # of the regional median where (V, j, good) is present.
    if (identical(opts$stage2_gamma_v_source, "table")) {
      gv_tab <- readRDS(opts$stage2_gamma_v_table); setDT(gv_tab)
      gv_tab <- gv_tab[is_estimated_row(tier, convergence) & convergence == 0L & is.finite(gamma) & gamma > 0 & is_published_row(gv_tab),   # patch 0093
                       .(importer = as.character(importer), exporter = as.character(exporter),
                         good = as.character(good), gamma)]
      config_2b$gamma_V_exporter_lookup <- gv_tab
      cat(sprintf("  gamma_V source: exporter-specific table, %s usable rows from %s (regional median where absent)\n",
                  format(nrow(gv_tab), big.mark = ","), opts$stage2_gamma_v_table))
    }

    config_2b <- init_from_regional(config_2b, regional_handoff)   # patch 0110 ('all' == regional_results)
    if (identical(opts$stage2_trim_sigma_tail, "off")) config_2b$stage2_trim_sigma <- FALSE   # patch 0167: never a sigma tail

    # (patch 0167) --stage2b-resume-from PATH: the gamma_V passes are skipped and the run resumes from an
    # earlier run's gamma_V-final table, checked first against this run's panel and Stage-1 sigma
    # (check_resume_table(), R/iteration_helpers.R). With the update pass's lookup rebuilt from that table
    # (below), the run from here on is the one a full run makes: the sandbox test reproduces it exactly.
    cont <- NULL   # patch 0169: --stage2b-refresh-from
    if (!is.null(opts$stage2b_resume_from)) {
      gv_passes <- if (is.null(opts$stage2_gamma_v_passes)) 1L else as.integer(opts$stage2_gamma_v_passes)
      t_res <- Sys.time()
      res_chk <- check_resume_table(readRDS(opts$stage2b_resume_from), dt_country, config_2b)
      country_results <- res_chk$table
      cat(sprintf("\n--- Stage 2b resumed from %s: the gamma_V-final table (pass %d), %s rows, %s cells (%.1f%% of this run's panel cells); %s rows checked against this run's Stage-1 sigma; gamma_V passes 1-%d not re-run (%.1f s) ---\n",
                  opts$stage2b_resume_from, gv_passes, format(nrow(country_results), big.mark = ","), format(res_chk$cells, big.mark = ","),
                  100 * res_chk$cover, format(res_chk$sigma_checked, big.mark = ","), gv_passes, as.numeric(Sys.time() - t_res, units = "secs")))
      # (patch 0169) --stage2b-refresh-from DIR: the earlier run's refreshes, opened and checked for the rule and
      # the cap before anything is estimated; its Stage-1 and Stage-2a tables must be the ones loaded here
      if (!is.null(opts$stage2b_refresh_from)) {
        cont <- refresh_continuation_open(opts$stage2b_refresh_from, basename(out_base_country), basename(out_base_regional),
                                          cap = as.integer(opts$stage2_gamma_v_refresh %||% 8L), tol = as.numeric(opts$stage2_refresh_until %||% 0.01),
                                          scope = opts$stage2_sigma_update_scope %||% "2a2b",
                                          damp = as.numeric(opts$stage2_damp_weight %||% 1), damp_from = as.integer(opts$stage2_damp_from %||% 3L),   # patch 0170
                                          sticky = isTRUE(opts$stage2_sticky_lookup %||% TRUE), sticky_from = as.integer(opts$stage2_sticky_from %||% 3L))   # patch 0172; on by default since 0173
        refresh_continuation_inputs(cont, paths$sigma_file, paths$regional_file)
        cat(sprintf("--- gamma_V refreshes continued from %s: its update pass and refreshes 1-%d are taken over once the state rebuilt below matches its records (Stage-1 and Stage-2a tables: the same files) ---\n",
                    opts$stage2b_refresh_from, cont$K))
      }
    } else {
    country_results <- estimate_all_fixed_sigma(
      config_2b, ncores = ncores, prepared_dt = dt_country)
    # (patch 0134) a Stage 2b in which every cell failed stops here: no real run
    # estimates nothing, and 0133's first real-data runs (every cell failed on
    # PSOCK workers, see stage2_worker_fns) finished "successfully" with no rows.
    if (nrow(country_results) && !any(is_estimated_row(country_results$tier, country_results$convergence), na.rm = TRUE))
      stop("Stage 2b estimated no rows: every cell failed. The cell failure reasons are in this log.", call. = FALSE)
    # (patch 0086) native exporter-specific gamma_V iteration: pass 1 above
    # (regional median, or the table named by --stage2-gamma-v-table); each
    # further pass takes gamma_jV from the previous pass's own table, under the
    # same flags. The pass tables, the fallback / trimmed tables of every pass
    # and the step log are kept beside the final table, so the published table
    # reproduces from this one command and each step is on record.
    gv_passes <- if (is.null(opts$stage2_gamma_v_passes)) 1L else as.integer(opts$stage2_gamma_v_passes)
    if (gv_passes > 1L) {
      prefix_country <- run_record_base(config_2b)   # patch 0111: the records live under --out-dir
      # (patch 0116) the fallback CSV, the trim CSV and the trim .rds twin rotate
      # together (through 0115 the .rds was not renamed and each pass overwrote it)
      rotate_csvs <- function(k) rotate_pass_records(prefix_country, k)
      rotate_csvs(1L)
      saveRDS(finalize_saved_output(country_results), paste0(out_base_country, "_fixed_sigma_pass1.rds"))
      pass_log <- list()
      for (k in 2:gv_passes) {
        prev <- country_results
        gv_tab <- prev[is_estimated_row(tier, convergence) & convergence == 0L & is.finite(gamma) & gamma > 0 & is_published_row(prev),   # patch 0093
                       .(importer = as.character(importer), exporter = as.character(exporter),
                         good = as.character(good), gamma)]
        config_2b$gamma_V_exporter_lookup <- gv_tab
        cat(sprintf("\n--- gamma_V pass %d of %d: exporter-specific gamma_jV from pass %d (%s usable rows) ---\n",
                    k, gv_passes, k - 1L, format(nrow(gv_tab), big.mark = ",")))
        country_results <- estimate_all_fixed_sigma(config_2b, ncores = ncores, prepared_dt = dt_country)
        step <- gamma_v_step(prev, country_results)
        pass_log[[length(pass_log) + 1L]] <- data.table(pass = k, from_pass = k - 1L, usable_rows = nrow(gv_tab),
                                                         tier1_rows = step[["n"]], abs_dlng_p50 = step[["p50"]], abs_dlng_p90 = step[["p90"]],
                                                         abs_dlng_p99 = step[["p99"]], abs_dlng_max = step[["max"]], share_lt_1e2 = step[["share_lt_1e2"]])
        cat(sprintf("  gamma_V pass %d step from pass %d: Tier-1 rows %s | abs d ln gamma p50 %.4g p90 %.4g p99 %.4g | share < 1e-2 %.1f%%\n",
                    k, k - 1L, format(step[["n"]], big.mark = ","), step[["p50"]], step[["p90"]], step[["p99"]], 100 * step[["share_lt_1e2"]]))
        rotate_csvs(k)
        if (k < gv_passes) saveRDS(finalize_saved_output(country_results), paste0(out_base_country, sprintf("_fixed_sigma_pass%d.rds", k)))
      }
      # (patch 0093) gamma_v_resid on the final table: |ln gamma - ln gamma_prev|
      # against the previous pass, NA where either pass has no published
      # directly estimated converged gamma for the row. scripts/add_gamma_v_resid.R
      # applies the same function to an existing final table and its pass table.
      gvr <- attach_gamma_v_resid(country_results, prev)
      cat(sprintf("  gamma_v_resid (pass %d vs %d): filled on %s of %s rows | p50 %.2e p90 %.3f p99 %.3f max %.3f | %.1f%% below 1e-2\n",
                  gv_passes, gv_passes - 1L, format(gvr$n_filled, big.mark = ","), format(gvr$n_rows, big.mark = ","),
                  gvr$p50, gvr$p90, gvr$p99, gvr$max, 100 * gvr$share_lt_1e2))
      fwrite(rbindlist(pass_log), paste0(out_base_country, "_gamma_v_passes.csv"))
      cat(sprintf("  gamma_V pass log: %s_gamma_v_passes.csv (final table = pass %d)\n", out_base_country, gv_passes))
    }
    }   # patch 0167: end of the gamma_V passes (skipped under --stage2b-resume-from)
    # (patch 0152) --stage2-sigma-update import: after the gamma_V passes, sigma
    # is re-solved per cell from the Eq. (10) block at the final pass's
    # gamma-hats (R/sigma_update.R) and Stage 2b runs once more at the updated
    # sigma and sigma_V, --stage2-sigma-update-passes times. Every cell with
    # import rows is profiled, fallback cells included; a profile at the floor
    # or the cap is a failed update and the cell keeps its sigma and its label;
    # cells without import rows never enter. An updated cell has no Stage-1
    # SE: sigma_se NA, sigma_robust FALSE, gamma_se_total NA. The Stage-2a
    # priors stay on the Stage-1 omega (scope 2b). Known truth: arm S of
    # docs/results/known_truth_eq11.md. Default off: nothing below runs.
    sigma_updated_cells <- NULL; sigma_update_cols <- NULL
    if (identical(opts$stage2_sigma_update_mode, "import")) {
      su_passes <- as.integer(opts$stage2_sigma_update_passes %||% 1L)
      su_b <- if (is.null(opts$stage2_sigma_shrink_b) || !is.finite(opts$stage2_sigma_shrink_b) || opts$stage2_sigma_shrink_b <= 0) NA_real_ else opts$stage2_sigma_shrink_b   # patch 0154/0155: 0 = off
      # (patch 0179) --stage2-sigma-target: 'level' and 'product' set one sigma for every cell, or one per good, in place
      # of a shrunk sigma per cell (sigma_targets() in R/sigma_update.R); --stage2-sigma-shrink is then not read.
      su_target <- if (is.null(opts$stage2_sigma_target)) "cell" else opts$stage2_sigma_target
      su_k <- if (is.null(opts$stage2_sigma_product_k) || su_target != "product") NA_real_ else as.numeric(opts$stage2_sigma_product_k)
      if (su_target != "cell") su_b <- NA_real_
      su_pulled <- is.finite(su_b) || su_target != "cell"   # the cells' sigmas are pulled toward something: the level is the fallback
      prefix_country <- run_record_base(config_2b)
      if (gv_passes == 1L) rotate_pass_records(prefix_country, 1L)
      saveRDS(finalize_saved_output(country_results), paste0(out_base_country, sprintf("_fixed_sigma_pass%d.rds", gv_passes)))
      sigma_stage1_tab <- unique(country_results[, .(importer = as.character(importer), good = as.character(good), sigma_stage1 = sigma)])
      gv_final_tab <- data.table::copy(country_results)   # patch 0155: the gamma_V final table, for gamma_v_resid
      # (patch 0167) the update pass's exporter gamma_V lookup is rebuilt from the gamma_V-final table (the rule
      # of the gamma_V passes). Through patch 0166 it kept the lookup of the last gamma_V pass, built from the
      # pass before it -- immaterial once the passes converge, and the one input a resumed run could not rebuild.
      if (gv_passes > 1L) {
        config_2b$gamma_V_exporter_lookup <- refresh_gv_lookup(gv_final_tab)   # patch 0169: the one definition (R/iteration_helpers.R)
        cat(sprintf("  update pass: exporter gamma_V lookup rebuilt from the gamma_V-final table (%s usable rows)\n", format(nrow(config_2b$gamma_V_exporter_lookup), big.mark = ",")))
      }
      su_unprof <- if (is.null(opts$stage2_sigma_update_unprofiled)) "level" else opts$stage2_sigma_update_unprofiled   # patch 0167
      su_trim_tail <- if (is.null(opts$stage2_trim_sigma_tail)) "auto" else opts$stage2_trim_sigma_tail                  # patch 0167
      su_log <- list()
      for (u in seq_len(su_passes)) {
        prev <- country_results
        n_unprof_level <- NA_integer_   # patch 0167
        gam_tab <- prev[is.finite(gamma) & gamma > 0, .(importer = as.character(importer), exporter = as.character(exporter),
                                                        good = as.character(good), gamma)]
        t_prof <- Sys.time()
        prof <- sigma_update_import(config_2b, dt_country, gam_tab, floor = 1.02, ceiling = config_2b$stage1_sigma_cap, ncores = ncores,   # patch 0155: parallel over goods
                                    method = opts$stage2_sigma_profile %||% "closed")                                                  # patch 0165; absent == closed since 0167
        cat(sprintf("  sigma profile: %s cells in %.1f min on %d core(s)\n", format(nrow(prof), big.mark = ","), as.numeric(Sys.time() - t_prof, units = "mins"), ncores))
        ok <- prof[status == "ok"]
        cat(sprintf("\n--- sigma update pass %d of %d (Eq. (10) block at the gamma-hats of %s): %s cells profiled | updated %s | at the floor %s | at the cap %s | no profile %s | sigma median before %.3f after %.3f ---\n",
                    u, su_passes, if (u == 1L) sprintf("gamma_V pass %d", gv_passes) else sprintf("update pass %d", u - 1L),
                    format(nrow(prof), big.mark = ","), format(nrow(ok), big.mark = ","), sum(prof$status == "floor"), sum(prof$status == "ceiling"),
                    sum(!prof$status %in% c("ok", "floor", "ceiling")), median(prof$sigma_before), median(ok$sigma)))
        # (patch 0154) --stage2-sigma-shrink B: the updated sigma shrunk toward the
        # full-panel level L (median of ln(sigma_update - 1) over the updated cells) by
        # b_full = 2B / (1 + B) (Spearman-Brown on the half-window reliability B of the
        # two-window census); cells with no updated sigma take the level, which also
        # becomes the fallback and sigma_V default. Measured: docs/results/
        # sigma_update_window_census.md (gain over the level 0.011, CI [0.004, 0.016]).
        level_sigma <- NA_real_; b_full <- NA_real_
        prof[, sigma_shrunk := NA_real_]
        if (is.finite(su_b) && nrow(ok)) {
          L <- median(log(ok$sigma - 1)); b_full <- 2 * su_b / (1 + su_b); level_sigma <- 1 + exp(L)
          prof[status == "ok", sigma_shrunk := 1 + exp(L + b_full * (log(sigma - 1) - L))]
          prof[status != "ok", sigma_shrunk := level_sigma]
          cat(sprintf("  shrink: B = %.3f, b_full = %.3f, level L = %.4f (sigma %.3f) | updated-cell sigma median before shrink %.3f after %.3f | %d cells with no updated sigma set to the level; fallback and sigma_V default = level\n",
                      su_b, b_full, L, level_sigma, median(ok$sigma), median(prof[status == "ok", sigma_shrunk]), sum(prof$status != "ok")))
          config_2b$sigma_fallback <- level_sigma; config_2b$sigma_V_default <- level_sigma
          if (!identical(su_trim_tail, "on")) config_2b$stage2_trim_sigma <- FALSE   # patch 0167: no sigma tail on the shrunk sigma
        }
        su_tg <- NULL; su_prod <- list(products_own = NA_integer_, product_weight_p50 = NA_real_, product_sigma_p10 = NA_real_, product_sigma_p50 = NA_real_, product_sigma_p90 = NA_real_)
        if (su_target != "cell" && nrow(ok)) {   # patch 0179
          su_tg <- sigma_targets(prof, su_target, product_k = su_k, level = if (is.null(pooled)) NULL else pooled$log$level_sigma[u]); level_sigma <- su_tg$level; prof[, sigma_shrunk := su_tg$sigma]
          cat(sprintf("  target: %s | level %.3f, the median over %s solved cells\n", if (su_target == "level") "one sigma for every cell" else "one sigma per good", level_sigma, format(nrow(ok), big.mark = ",")))
          if (su_target == "product") {
            q <- stats::quantile(su_tg$by_good$sigma, c(0.1, 0.5, 0.9), names = FALSE)
            su_prod <- list(products_own = nrow(su_tg$by_good), product_weight_p50 = stats::median(su_tg$by_good$weight), product_sigma_p10 = q[1], product_sigma_p50 = q[2], product_sigma_p90 = q[3])
            fwrite(su_tg$by_good, paste0(out_base_country, sprintf("_sigma_by_product_pass%d.csv", u)))
            cat(sprintf("  %s of %s goods have a solved cell; median weight of their own sigma %.2f (n / (n + %g)); their sigma at the 10th, 50th and 90th percentile %.2f / %.2f / %.2f\n", format(su_prod$products_own, big.mark = ","),
                        format(uniqueN(prof$good), big.mark = ","), su_prod$product_weight_p50, su_k, q[1], q[2], q[3]))
          }
          config_2b$sigma_fallback <- level_sigma; config_2b$sigma_V_default <- level_sigma
          if (!identical(su_trim_tail, "on")) config_2b$stage2_trim_sigma <- FALSE
        }
        fwrite(prof, paste0(out_base_country, sprintf("_sigma_update_pass%d.csv", u)))
        # (patch 0177) --stage2-sigma-only: a run made for its sigma ends here. The profile (one row per cell, the
        # shrunk sigma beside the unshrunk one) and its pass log are on disk; scripts/apply_sigma_track.R sets them
        # beside another run's gammas. This run's own gammas were only there to solve sigma at.
        if (isTRUE(opts$stage2_sigma_only) && u == su_passes) {
          fwrite(data.table(update_pass = u, cells_profiled = nrow(prof), cells_updated = nrow(ok), at_floor = sum(prof$status == "floor"), at_cap = sum(prof$status == "ceiling"),
                            sigma_median_before = median(prof$sigma_before), sigma_median_after = median(ok$sigma), shrink_b_half = su_b, shrink_b_full = b_full, level_sigma = level_sigma,
                            moment_window = if (moment_window_on(config_2b)) 3L else 1L, gamma_v_passes = gv_passes,
                            sigma_target = su_target, sigma_product_k = su_k, as.data.table(su_prod)),   # patch 0179
                 paste0(out_base_country, "_sigma_update_passes.csv"))
          cat("\n========== SIGMA ONLY: PIPELINE EXITING ==========\n")
          cat(sprintf("  Sigma by cell: %s\n", paste0(out_base_country, sprintf("_sigma_update_pass%d.csv", u))))
          quit(save = "no", status = 0L)
        }
        if (nrow(ok)) {
          upd <- if (!is.null(su_tg)) {   # patch 0179: every cell of the panel and every cell Stage 1 gave a sigma, by its good
            ck <- function(d) if (is.null(d) || !nrow(d)) NULL else unique(data.table(importer = as.character(d$importer), good = as.character(d$good)))
            ac <- unique(rbind(ck(dt_country), ck(prof), ck(config_2b$sigma_lookup))); v <- sigma_target_of(ac$good, su_tg)
            data.table(ac, sigma = v$sigma, sigma_source_new = v$sigma_source)
          } else if (is.finite(su_b)) prof[, .(importer = as.character(importer), good = as.character(good), sigma = sigma_shrunk,
                                               sigma_source_new = fifelse(status == "ok", "updated_import_shrunk", "updated_level"))]
                 else ok[, .(importer = as.character(importer), good = as.character(good), sigma, sigma_source_new = "updated_import")]
          upd_prof <- upd   # the profiled cells (Stage 2a's re-run under 2a2b takes its region medians from these)
          # (patch 0167) --stage2-sigma-update-unprofiled level: a cell with a Stage-1 sigma that the profile never
          # reached (no fitted exporter: every row imputed) takes the level, like every other cell without an update;
          # through patch 0166 it kept its Stage-1 sigma (4,646 rows of v0.12.0). Cells without a Stage-1 sigma
          # already take the level through the fallback.
          if (is.finite(su_b) && identical(su_unprof, "level") && !is.null(config_2b$sigma_lookup) && nrow(config_2b$sigma_lookup)) {
            k_prof <- paste(as.character(prof$importer), as.character(prof$good), sep = "\r")
            sl <- config_2b$sigma_lookup; k_sl <- paste(as.character(sl$importer), as.character(sl$good), sep = "\r")
            k_done <- if (is.null(sigma_updated_cells)) character(0) else paste(sigma_updated_cells$importer, sigma_updated_cells$good, sep = "\r")
            np_cells <- unique(sl[!(k_sl %in% k_prof) & !(k_sl %in% k_done), .(importer = as.character(importer), good = as.character(good))])
            n_unprof_level <- nrow(np_cells)
            if (n_unprof_level) upd <- rbind(upd, np_cells[, .(importer, good, sigma = level_sigma, sigma_source_new = "updated_level")])
            cat(sprintf("  unprofiled cells with a Stage-1 sigma set to the level: %s\n", format(n_unprof_level, big.mark = ",")))
          }
          k_upd <- paste(upd$importer, upd$good, sep = "\r")
          sigma_update_cols <- merge(prof[status == "ok", .(importer = as.character(importer), good = as.character(good), sigma_update = sigma)],
                                     sigma_stage1_tab, by = c("importer", "good"), all = TRUE)
          replace_sigma <- function(tab) {
            if (is.null(tab)) return(upd[, .(importer, good, sigma)])
            keep <- tab[!paste(as.character(importer), as.character(good), sep = "\r") %in% k_upd, .(importer = as.character(importer), good = as.character(good), sigma)]
            rbind(keep, upd[, .(importer, good, sigma)])
          }
          config_2b$sigma_lookup <- replace_sigma(config_2b$sigma_lookup)
          config_2b$sigma_V_lookup <- replace_sigma(config_2b$sigma_V_lookup)
          drop_cells <- function(tab) if (is.null(tab)) NULL else tab[!paste(as.character(importer), as.character(good), sep = "\r") %in% k_upd]
          config_2b$sigma_se_lookup <- drop_cells(config_2b$sigma_se_lookup)
          config_2b$sigma_adjust_lookup <- drop_cells(config_2b$sigma_adjust_lookup)
          sigma_updated_cells <- if (is.null(sigma_updated_cells)) upd[, .(importer, good, sigma_source_new)] else
            unique(rbind(sigma_updated_cells[!paste(importer, good, sep = "\r") %in% k_upd], upd[, .(importer, good, sigma_source_new)]))   # NULL on the first pass
        }
        # (patch 0161) scope 2a2b: between the profile and the final pass, Stage 2a is re-estimated at the
        # region medians of the updated sigma (the runner's rule for Stage 2a's sigma, applied to the updated
        # table) and the good-level priors and regional gamma_V medians are rebuilt from it, so the priors
        # Stage 2b shrinks toward condition on the same sigma it does. The Stage-1-sigma Stage 2a keeps its
        # table; its trim / fallback records rotate to _pass<u>; the re-run is saved beside it. Known truth:
        # arm Q, docs/results/known_truth_eq11.md section 13 (equal to the 2b scope where sigma has no importer
        # structure, better where it has).
        su_scope <- opts$stage2_sigma_update_scope %||% "2a2b"   # patch 0167: absent == 2a2b
        prior_med_before <- exp(median(config_2b$shrinkage_priors$ln_gamma_prior)); prior_med_after <- NA_real_; n_reg_u <- NA_integer_
        regional_results_u <- NULL   # patch 0169: the re-run below, checked under --stage2b-refresh-from
        if (identical(su_scope, "2a2b") && nrow(ok)) {
          t2a <- Sys.time()
          rmap_u <- build_region_map()
          upd_r <- data.table::copy(upd_prof)[, region := assign_regions(as.integer(importer), rmap_u)]   # patch 0167: the profiled cells
          regional_sigma_u <- upd_r[, .(sigma = median(sigma, na.rm = TRUE)), by = .(importer = region, good)]
          level_u <- if (su_pulled) level_sigma else median(upd_prof$sigma)
          cfg_2a <- config_regional
          cfg_2a$shrinkage_lambda <- opts$stage2a_lambda %||% 0.05; cfg_2a$ridge_scale <- "none"; cfg_2a$shrinkage_priors <- feenstra_priors
          cfg_2a$sigma_lookup <- regional_sigma_u; cfg_2a$sigma_V_lookup <- regional_sigma_u
          cfg_2a$sigma_fallback <- level_u; cfg_2a$sigma_V_default <- level_u; cfg_2a$sigma_start <- level_u
          cfg_2a$gamma_V_default <- stage2a_gamma_v_default(sigma_clean, feenstra_gamma_clean, config$stage2a_gamma_v_default)
          cfg_2a$gamma_start <- cfg_2a$gamma_V_default; cfg_2a$gamma_V_lookup <- NULL; cfg_2a$gamma_tails <- pooled$tails_2a   # patch 0211: NULL but under --pooled-from
          if (su_pulled && !identical(su_trim_tail, "on")) cfg_2a$stage2_trim_sigma <- FALSE   # patch 0167: region medians of the shrunk sigma
          rotate_pass_records(run_record_base(cfg_2a), u)
          regional_results_u <- estimate_all_fixed_sigma(cfg_2a, ncores = ncores, prepared_dt = dt_regional)
          saveRDS(finalize_saved_output(regional_results_u), paste0(out_base_regional, sprintf("_fixed_sigma_sigmaupd%d.rds", u)))
          hand_u <- stage2a_handoff_rows(regional_results_u, opts$stage2a_handoff_rows)
          clean_u <- hand_u[!is.na(sigma) & !is.na(gamma) & gamma > 0]
          pri_u <- stage2b_priors_from_regional(clean_u, rows = prior_rows_rule)
          config_2b$shrinkage_priors <- pri_u$country_priors
          config_2b$gamma_V_default <- if (is.null(pooled)) exp(median(pri_u$country_priors$ln_gamma_prior)) else pooled$log$prior_median_after[u]; config_2b$gamma_start <- config_2b$gamma_V_default
          gam_V_country_u <- merge(cty_to_region, pri_u$gam_V_regional, by = "region", allow.cartesian = TRUE)
          config_2b$gamma_V_lookup <- gam_V_country_u[, .(importer = as.character(cty_code), good, gamma)]
          prior_med_after <- exp(median(pri_u$country_priors$ln_gamma_prior)); n_reg_u <- nrow(regional_results_u)
          cat(sprintf("  scope 2a2b: Stage 2a re-estimated at the updated sigma in %.1f min (%s regional rows; %s good priors; median prior gamma %.3f -> %.3f); priors and regional gamma_V medians rebuilt; saved %s_fixed_sigma_sigmaupd%d.rds\n",
                      as.numeric(Sys.time() - t2a, units = "mins"), format(n_reg_u, big.mark = ","), format(nrow(pri_u$country_priors), big.mark = ","),
                      prior_med_before, prior_med_after, out_base_regional, u))
        }
        # (patch 0169) under --stage2b-refresh-from the state above -- the profile, the shrinkage, the Stage-2a re-run -- is
        # checked against the earlier run's records, and its update-pass table is taken instead of estimated (~35 min on the box)
        config_2b$gamma_tails <- pooled$tails   # patch 0211: from the update pass on, whose tables lend each other their gammas; NULL but under --pooled-from
        country_results <- if (!is.null(cont)) refresh_continuation_update(cont, config_2b, prof, regional_results_u) else
          estimate_all_fixed_sigma(config_2b, ncores = ncores, prepared_dt = dt_country)
        step <- gamma_v_step(prev, country_results)
        su_log[[length(su_log) + 1L]] <- data.table(update_pass = u, cells_profiled = nrow(prof), cells_updated = nrow(ok),
                                                     at_floor = sum(prof$status == "floor"), at_cap = sum(prof$status == "ceiling"),
                                                     sigma_median_before = median(prof$sigma_before), sigma_median_after = median(ok$sigma),
                                                     shrink_b_half = su_b, shrink_b_full = b_full, level_sigma = level_sigma,   # patch 0154
                                                     scope = su_scope, prior_median_before = prior_med_before, prior_median_after = prior_med_after, stage2a_rows = n_reg_u,   # patch 0161
                                                     unprofiled = su_unprof, cells_unprofiled_level = n_unprof_level,   # patch 0167
                                                     trim_sigma_tail = !identical(config_2b$stage2_trim_sigma, FALSE),                                                 # patch 0167
                                                     sigma_median_shrunk = if (su_pulled) median(prof[status == "ok", sigma_shrunk]) else NA_real_,
                                                     moment_window = if (moment_window_on(config_2b)) 3L else 1L, gamma_v_passes = gv_passes, sigma_target = su_target, sigma_product_k = su_k, as.data.table(su_prod),   # patch 0179
                                                     tier1_rows = step[["n"]], abs_dlng_p50 = step[["p50"]], abs_dlng_p90 = step[["p90"]], abs_dlng_max = step[["max"]])
        if (!is.null(cont)) refresh_continuation_passes(cont, su_log[[length(su_log)]])   # patch 0169
        rotate_pass_records(prefix_country, gv_passes + u)
        if (u < su_passes) saveRDS(finalize_saved_output(country_results), paste0(out_base_country, sprintf("_fixed_sigma_sigmaupd%d.rds", u)))
      }
      fwrite(rbindlist(su_log), paste0(out_base_country, "_sigma_update_passes.csv"))   # patch 0169: before the refreshes too, so a run stopped during one keeps it
      # (patch 0165) --stage2-gamma-v-refresh N: the update pass ran with the exporter gamma_V lookup of the last
      # gamma_V pass (built from the pass before it, at the Stage-1 sigma); each refresh pass rebuilds the lookup
      # from the table before it -- the rule of the gamma_V passes -- and runs Stage 2b once more at the same
      # sigma. The table before each refresh is kept, and the steps (rows and cells, gamma and opt_tariff) go to
      # _gamma_v_refresh.csv for analysis/sigma_update_sensitivity_census.R. Default 0 through patch 0166, 1 in 0167,
      # 2 in 0168 (the v0.13.0 table: the second refresh still moved 5.8% of rows by more than 1%).
      # (patch 0169) N is a cap: the refreshes stop at the first that meets --stage2-gamma-v-refresh-until (fewer than
      # TOL of the rows and of the cells' opt_tariff moved by more than 1%; 0 = exactly N), fixed before the v0.14.0
      # run in docs/measurement_log.md. The log is written after every refresh, so a run stopped during one keeps
      # the refreshes that finished; under --stage2b-refresh-from the earlier run's refreshes 1..K open the log.
      gvr_n <- as.integer(opts$stage2_gamma_v_refresh %||% 8L)                # patch 0169: absent == 8, a cap (2 in 0168)
      gvr_tol <- as.numeric(opts$stage2_refresh_until %||% 0.01)      # patch 0169: the stop rule; 0 = none
      # (patch 0170) damping: from refresh gvr_dfrom on, each refresh's lookup is (1 - A) * the previous lookup
      # + A * the lookup from the table before it, in logs (R/iteration_helpers.R refresh_damp_lookup()); 1 = off
      gvr_damp <- as.numeric(opts$stage2_damp_weight %||% 1); gvr_dfrom <- as.integer(opts$stage2_damp_from %||% 3L)
      # (patch 0172) the sticky lookup: from refresh gvr_sfrom on, a row of the previous refresh's lookup that the
      # newest lookup lacks keeps its value (R/iteration_helpers.R refresh_sticky_lookup()); the default since patch 0173
      # (--stage2-gamma-v-refresh-no-sticky: the rule through v0.14.0)
      gvr_sticky <- isTRUE(opts$stage2_sticky_lookup %||% TRUE); gvr_sfrom <- as.integer(opts$stage2_sticky_from %||% 3L)
      gvr_done <- 0L; gvr_met <- FALSE; gv_prev <- NULL
      if (gvr_n > 0L) {
        refresh_log <- list(); k0 <- 0L
        refresh_csv <- paste0(out_base_country, "_gamma_v_refresh.csv")
        if (!is.null(cont)) {
          rc <- refresh_continuation_refreshes(cont, country_results, config_2b, until = gvr_tol, cap = gvr_n)
          refresh_log <- rc$log; k0 <- cont$K; country_results <- rc$cur; gv_prev <- rc$lookup; rm(rc)
          refresh_continuation_carry(cont, out_base_country)   # the tables before refreshes 1..K, so this folder can be continued in turn
          fwrite(rbindlist(refresh_log, fill = TRUE), refresh_csv)
          cat(sprintf("--- gamma_V refreshes 1-%d taken from %s (their tables copied here); continuing at refresh %d ---\n", k0, opts$stage2b_refresh_from, k0 + 1L))
        }
        for (r in seq_len(gvr_n)[seq_len(gvr_n) > k0]) {
          prev_r <- country_results
          saveRDS(finalize_saved_output(prev_r), paste0(out_base_country, sprintf("_fixed_sigma_prerefresh%d.rds", r)))
          a_r <- refresh_damp_at(r, gvr_damp, gvr_dfrom)                                         # patch 0170
          gv_tab_r <- refresh_damp_lookup(gv_prev, refresh_gv_lookup(prev_r), a_r)
          gv_tab_r <- refresh_sticky_lookup(gv_prev, gv_tab_r, refresh_sticky_at(r, gvr_sticky, gvr_sfrom))   # patch 0172 (= refresh_lookup_at())
          config_2b$gamma_V_exporter_lookup <- gv_tab_r
          cat(sprintf("\n--- gamma_V refresh %d (of at most %d): exporter-specific gamma_jV from the table before it%s%s (%s usable rows), sigma as updated ---\n",
                      r, gvr_n, if (a_r < 1) sprintf(", damped with the previous lookup (weight %g)", a_r) else "",
                      if (refresh_lookup_sticky(gv_tab_r)) sprintf(", sticky: %s rows kept from the previous lookup", format(refresh_lookup_carried(gv_tab_r), big.mark = ",")) else "",
                      format(nrow(gv_tab_r), big.mark = ",")))
          country_results <- estimate_all_fixed_sigma(config_2b, ncores = ncores, prepared_dt = dt_country)
          z <- refresh_log_row(r, prev_r, country_results, until = gvr_tol, cap = gvr_n, lookup = gv_tab_r, damp = a_r)
          gv_prev <- gv_tab_r
          refresh_log[[r]] <- z
          cat(sprintf("  refresh %d: %s directly estimated rows | abs d ln gamma p50 %.3g p90 %.3g p99 %.3g | rows moved > 1%%: %.1f%% | cells whose opt_tariff moved > 1%%: %.1f%% of %s\n",
                      r, format(z$rows, big.mark = ","), z$abs_dlng_p50, z$abs_dlng_p90, z$abs_dlng_p99, 100 * z$share_rows_gt_1pct, 100 * z$share_cells_tariff_gt_1pct,
                      format(z$cells, big.mark = ",")))
          rotate_pass_records(prefix_country, gv_passes + su_passes + r)
          fwrite(rbindlist(refresh_log, fill = TRUE), refresh_csv)   # patch 0169: after every refresh
          if (isTRUE(z$rule_met)) {
            gvr_met <- TRUE
            cat(sprintf("  refresh %d meets the stop rule (fewer than %s of rows and of cells moved by more than 1%%): no further refresh\n", r, sprintf("%g%%", 100 * gvr_tol)))
            break
          }
        }
        gvr_done <- length(refresh_log)
        fwrite(rbindlist(refresh_log, fill = TRUE), refresh_csv)
        cat(sprintf("  gamma_V refresh log: %s (final table = refresh %d; %s)\n", refresh_csv, gvr_done,
                    if (gvr_tol <= 0) "no stop rule" else if (gvr_met) "the stop rule met"
                    else sprintf("the stop rule NOT met within the cap of %d refreshes -- the last refresh's table ships", gvr_n)))
      }
      # (patch 0155) gamma_v_resid is the gamma_V iteration's residual (pass K vs K-1); the update-pass
      # table is a fresh estimation, so carry it over by key from the gamma_V final table
      # (patch 0167) after a gamma_V refresh the column is the last refresh's step instead: the published gamma
      # against the table before it, i.e. the published table's own distance from its gamma_V fixed point.
      if (gvr_done > 0L) {
        gvr_f <- attach_gamma_v_resid(country_results, prev_r)
        cat(sprintf("  gamma_v_resid (refresh %d vs the table before it): filled on %s of %s rows | p50 %.2e p90 %.3f p99 %.3f max %.3f | %.1f%% below 1e-2\n",
                    gvr_done, format(gvr_f$n_filled, big.mark = ","), format(gvr_f$n_rows, big.mark = ","), gvr_f$p50, gvr_f$p90, gvr_f$p99, gvr_f$max, 100 * gvr_f$share_lt_1e2))
      } else if ("gamma_v_resid" %in% names(gv_final_tab)) {
        kk <- paste(as.character(country_results$importer), as.character(country_results$exporter), as.character(country_results$good), sep = "\r")
        mm <- match(kk, paste(as.character(gv_final_tab$importer), as.character(gv_final_tab$exporter), as.character(gv_final_tab$good), sep = "\r"))
        data.table::setDT(country_results); data.table::set(country_results, j = "gamma_v_resid", value = gv_final_tab$gamma_v_resid[mm])
      }
      fwrite(rbindlist(su_log), paste0(out_base_country, "_sigma_update_passes.csv"))
      cat(sprintf("  sigma update log: %s_sigma_update_passes.csv (final table = update pass %d; the gamma_V final table is _fixed_sigma_pass%d.rds)\n",
                  out_base_country, su_passes, gv_passes))
      # (patch 0165) --stage2-sigma-update-trim-grid: since v0.12.0 the published sigma is identified on the
      # Stage-2 panel, which drops differenced observations with |d ln p| >= 2, while Stage 1 uses the untrimmed
      # panel; inside Stage 1 that rule moved the median sigma from 2.50 to 3.78 with no plateau
      # (docs/methodology/sample_rule_decision.md). This re-profiles sigma at the final gammas on the panel
      # prepared at each threshold -- the gammas held at their published values, so it measures the profile's
      # sensitivity, not a re-estimation -- and writes one row per cell and threshold. Nothing published changes.
      if (!is.null(opts$stage2_sigma_update_trim_grid)) {
        tg <- parse_trim_grid(opts$stage2_sigma_update_trim_grid)
        gam_fin <- country_results[is.finite(gamma) & gamma > 0, .(importer = as.character(importer), exporter = as.character(exporter),
                                                                   good = as.character(good), gamma)]
        tg_rows <- list()
        for (thr in tg) {
          t_tg <- Sys.time()
          cfg_t <- config_country; cfg_t$uv_outlier_threshold <- thr
          dt_t <- prepare_data(cfg_t, raw_cache = raw_cache)$dt
          if (!is.null(opts$t_parity)) { y0_t <- min(dt_t$t) - 1L; dt_t <- dt_t[t_parity_keep(t, opts$t_parity, y0 = y0_t)] }
          pt <- sigma_update_import(config_2b, dt_t, gam_fin, floor = 1.02, ceiling = config_2b$stage1_sigma_cap, ncores = ncores,
                                    method = opts$stage2_sigma_profile %||% "closed")
          pt[, threshold := if (is.na(thr)) "off" else format(thr)]
          tg_rows[[length(tg_rows) + 1L]] <- pt
          cat(sprintf("  trim-grid diagnostic: |d ln p| %s -- %s observations, %s cells profiled, %s ok, median sigma (ok) %.3f, in %.1f min\n",
                      if (is.na(thr)) "untrimmed" else sprintf("< %s", format(thr)), format(nrow(dt_t), big.mark = ","), format(nrow(pt), big.mark = ","),
                      format(sum(pt$status == "ok"), big.mark = ","), median(pt$sigma[pt$status == "ok"]), as.numeric(Sys.time() - t_tg, units = "mins")))
          rm(dt_t)
        }
        fwrite(rbindlist(tg_rows, fill = TRUE), paste0(out_base_country, "_sigma_update_trimgrid.csv"))
        cat(sprintf("  trim-grid diagnostic: %s_sigma_update_trimgrid.csv (the run's own threshold: %s)\n", out_base_country,
                    if (is.na(config_country$uv_outlier_threshold)) "off" else format(config_country$uv_outlier_threshold)))
      }
    }
    # (patch 0103) sigma_source: where each row's sigma comes from
    data.table::setDT(country_results)   # patch 0114: restore the over-allocation the passes may have lost
    sigma_source_final <- sigma_source_lookup
    if (!is.null(sigma_updated_cells) && nrow(sigma_updated_cells)) {   # patch 0152: updated cells, Stage-1 label kept beside them
      k_upd <- paste(sigma_updated_cells$importer, sigma_updated_cells$good, sep = "\r")
      sigma_source_final <- data.table::copy(sigma_source_lookup)[, `:=`(importer = as.character(importer), good = as.character(good))]
      missing <- sigma_updated_cells[!k_upd %in% paste(sigma_source_final$importer, sigma_source_final$good, sep = "\r")]
      if (nrow(missing)) sigma_source_final <- rbind(sigma_source_final, missing[, .(importer, good, sigma_source = "fallback_no_estimate")], fill = TRUE)
      sigma_source_final[paste(importer, good, sep = "\r") %in% k_upd,
                         sigma_source := sigma_updated_cells$sigma_source_new[match(paste(importer, good, sep = "\r"), k_upd)]]   # patch 0154: the label of the last update pass
      ss1 <- attach_sigma_source(country_results, sigma_source_lookup, col = "sigma_source_stage1")
      country_results <- ss1$table
      if (!is.null(sigma_update_cols)) {   # patch 0154: sigma_update (unshrunk profile) and sigma_stage1 (the sigma before the update) beside sigma
        kk <- paste(as.character(country_results$importer), as.character(country_results$good), sep = "\r")
        mm <- match(kk, paste(sigma_update_cols$importer, sigma_update_cols$good, sep = "\r"))
        data.table::set(country_results, j = "sigma_update", value = sigma_update_cols$sigma_update[mm])
        data.table::set(country_results, j = "sigma_stage1", value = sigma_update_cols$sigma_stage1[mm])
      }
    }
    ssr <- attach_sigma_source(country_results, sigma_source_final)
    country_results <- ssr$table; ssc <- ssr$census   # patch 0114: the labelled table, assigned back
    cat(sprintf("  sigma_source (published rows): estimated %s | fallback_no_estimate %s | fallback_sigma_edge %s | fallback_sigma_pole %s%s\n",
                format(ssc$estimated, big.mark = ","), format(ssc$fallback_no_estimate, big.mark = ","),
                format(ssc$fallback_sigma_edge, big.mark = ","), format(ssc$fallback_sigma_pole, big.mark = ","),
                if (!is.null(sigma_updated_cells) && nrow(sigma_updated_cells))
                  sprintf(" | updated_import %s | updated_import_shrunk %s | updated_level %s%s", format(ssc$updated_import, big.mark = ","),
                          format(ssc$updated_import_shrunk, big.mark = ","), format(ssc$updated_level, big.mark = ","),
                          if (ssc$updated_product > 0L) sprintf(" | updated_product %s", format(ssc$updated_product, big.mark = ",")) else "") else ""))   # patch 0179
    # (patch 0188) the elasticities under plain names: substitution (sigma), the demand each exporter faces (sigma and its
    # share of the importer's imports over the run's years), the supply each importer faces (1 / gamma). The step below
    # sets another sigma and takes them along (apply_sigma_track()), so the table before it is still that of a run without it.
    # (patch 0189) the cache can hold more years than --minyear / --maxyear keep. Patch 0188 took the shares over all of
    # it, so import_share and demand_elasticity of a run on part of the period were not that period's.
    country_results <- attach_elasticities(country_results, import_shares(year_window(raw_cache, config_country$minyear, config_country$maxyear)))
    # (patch 0181) --stage2-sigma-publish product: every gamma above was estimated at one sigma; the table takes one per
    # product from the run's own profile (R/sigma_update.R apply_sigma_track(), the step scripts/apply_sigma_track.R makes on a
    # finished run). The table before it stays on disk, for a run that continues this one's refreshes.
    if (identical(opts$stage2_sigma_publish, "product") && !is.null(sigma_updated_cells) && nrow(sigma_updated_cells)) {
      saveRDS(finalize_saved_output(country_results), paste0(out_base_country, "_fixed_sigma_level.rds"))
      sp_k <- as.numeric(opts$stage2_sigma_product_k); tr <- apply_sigma_track(country_results, prof, target = "product", product_k = sp_k, level = if (is.null(pooled)) NULL else pooled$log$level_sigma[su_passes]); country_results <- tr$table
      fwrite(sigma_track_record(prof, tr, "product", product_k = sp_k, run_log = rbindlist(su_log), gammas = basename(country_file)), paste0(out_base_country, "_sigma_track.csv"))
      fwrite(tr$by_good, paste0(out_base_country, "_sigma_by_product.csv"))
      cat(sprintf("  published sigma: one per good from the run's profile, weight n / (n + %g) of its own (%s goods; 10th, 50th and 90th percentile %s; the passes ran at %.3f); the table before the step: %s_fixed_sigma_level.rds\n",
                  sp_k, format(nrow(tr$by_good), big.mark = ","), paste(sprintf("%.2f", stats::quantile(tr$by_good$sigma, c(0.1, 0.5, 0.9))), collapse = " / "), tr$level, out_base_country))
    }
    cat(sprintf("  elasticities, medians over rows: substitution (sigma) %.3f | demand an exporter faces %.3f | supply an importer faces (1 / gamma) %.3f; %s rows without an import share\n",
                median(country_results$substitution_elasticity, na.rm = TRUE), median(country_results$demand_elasticity, na.rm = TRUE), median(country_results$supply_elasticity, na.rm = TRUE),
                format(sum(is.na(country_results$import_share)), big.mark = ",")))
    saveRDS(finalize_saved_output(country_results), country_file)
    # (patch 0163) the config the FINAL Stage-2b pass ran under: after the sigma
    # update its sigma_V default is the level sigma and, under scope 2a2b, its
    # gamma_V default and gamma start are the rebuilt priors' median.
    summary_cfg_country <- stage2_summary_cfg(config, config_2b)
  }
} else {
  # No Stage 2b run requested (e.g. --stage 2a) — done after Stage 2a.
  cat("\nStage 2b skipped per --stage flag.\n")
  quit(status = 0L)
}


# ===========================================================================
#  SAVE COUNTRY SUMMARY + CSV
# ===========================================================================

cat("\nSaving country summary...\n")
write_estimation_summary(country_results, summary_cfg_country, out_base_country,   # patch 0163
                         step1_results = NULL, scope = "country")
fwrite(country_results, paste0(out_base_country, "_fixed_sigma.csv"))
cat(sprintf("  CSV: %s_fixed_sigma.csv\n", out_base_country))


# ===========================================================================
#  FINAL REPORT
# ===========================================================================

cat("\n================================================================\n")
cat("  THREE-STAGE ESTIMATION COMPLETE\n")
# (patch 0102) the summary below is over the PUBLISHED rows: under the v0.10.0
# default --stage2-trim-action flag the tables carry the trimmed rows with
# trim_reason set, and through patch 0101 this block counted them (the 2b
# line read 6,892,008 estimates and Tier 0 232,246 where 6,801,807 / 222,804
# were published). The saved summary files always used the published rows.
regional_results <- regional_results[is_published_row(regional_results)]
country_results  <- country_results[is_published_row(country_results)]
cat("================================================================\n\n")

cat(sprintf("  Stage 1 (Feenstra sigma):    %s cells, sigma=%.3f, gamma_common=%.3f\n",
            format(nrow(sigma_clean), big.mark = ","),
            median(sigma_clean$sigma),
            median(sigma_clean$gamma, na.rm = TRUE)))
cat(sprintf("  Stage 2a (Regional gamma):   %s estimates, gamma=%.3f, tariff=%.3f\n",
            format(nrow(regional_results), big.mark = ","),
            median(regional_results$gamma, na.rm = TRUE),
            median(regional_results$opt_tariff, na.rm = TRUE)))
cat(sprintf("  Stage 2b (Country gamma):    %s estimates, gamma=%.3f, tariff=%.3f\n",
            format(nrow(country_results), big.mark = ","),
            median(country_results$gamma, na.rm = TRUE),
            median(country_results$opt_tariff, na.rm = TRUE)))

cr <- country_results[!is.na(sigma) & !is.na(gamma) & gamma > 0]
cat("\n  Structural ratios (country):\n")
cat(sprintf("    gamma/(1+gamma):              %.3f  (Soderbery: 0.408)\n",
            median(cr$gamma / (1 + cr$gamma))))
cat(sprintf("    1/(sigma-1):                  %.3f  (Soderbery: 0.532)\n",
            median(1 / (cr$sigma - 1))))
cat(sprintf("    gamma/((1+g)(s-1)):           %.3f  (Soderbery: 0.217)\n",
            median(cr$gamma / ((1 + cr$gamma) * (cr$sigma - 1)))))
cat(sprintf("    Convergence (code=0):         %.1f%%\n",
            100 * mean(cr$convergence == 0)))

rr <- regional_results[!is.na(sigma) & !is.na(gamma) & gamma > 0]
cat("\n  Structural ratios (regional):\n")
cat(sprintf("    gamma/(1+gamma):              %.3f\n",
            median(rr$gamma / (1 + rr$gamma))))
cat(sprintf("    1/(sigma-1):                  %.3f\n",
            median(1 / (rr$sigma - 1))))
cat(sprintf("    gamma/((1+g)(s-1)):           %.3f\n",
            median(rr$gamma / ((1 + rr$gamma) * (rr$sigma - 1)))))

if ("tier" %in% names(cr)) {
  cat("\n  Tier distribution (country):\n")
  tier_tab <- cr[, .N, by = tier]
  setorder(tier_tab, tier)
  for (i in seq_len(nrow(tier_tab))) {
    lbl <- switch(as.character(tier_tab$tier[i]),
                  "0" = "Reference exporter",
                  "1" = "Full (import+export)",
                  "2" = "Import-side only",
                  "3" = "Good-level prior, not estimated",
                  paste("Tier", tier_tab$tier[i]))
    cat(sprintf("    Tier %s (%s): %s (%.1f%%)\n",
                tier_tab$tier[i], lbl,
                format(tier_tab$N[i], big.mark = ","),
                100 * tier_tab$N[i] / nrow(cr)))
  }
}

cat("\n  Output files:\n")
cat(sprintf("    Stage 1:  %s\n", paths$sigma_file))
cat(sprintf("    Stage 2a: %s\n", paths$regional_file))
cat(sprintf("    Stage 2a: %s_summary.rds\n", out_base_regional))
cat(sprintf("    Stage 2b: %s\n", paths$country_file))
cat(sprintf("    Stage 2b: %s_summary.rds\n", out_base_country))

cat("\nDone.\n")



# (patch 0125) The run no longer ends by hashing the files named in
# data/manifest.csv. Those are the published release files in the repo's
# data/derived, not the outputs this run just wrote to --out-dir: the check
# said nothing about the run, printed "matches manifest" lines a reader could
# take for a check of it, and re-hashed ~250 MB after every local run.
# scripts/download_outputs.R verifies a release against its manifest, and
# scripts/rehash_manifest.R records a new one.

