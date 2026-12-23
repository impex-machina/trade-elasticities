#' R/stage1_liml_wrapper.R
#'
#' Stage 1 HLIML orchestration: drives R/liml_estimator.R across all cells,
#' in parallel over PSOCK workers, and assembles the Stage 1 sigma table.
#'
#' C3 NOTE: the suppressPackageStartupMessages(library(data.table)) inside
#' the clusterEvalQ() block is worker-scoped (loads data.table into each
#' PSOCK worker) and is intentionally not consolidated into R/dependencies.R.
#'
#' C4 NOTE: the sample() at the cell-subsetting step is self-seeded
#' (set.seed(20250511)) and fires only on the optional sample_cells testing
#' path; production runs (sample_cells = NULL) draw no random numbers.
#'
#' Exported functions:
#'   (see file for the Stage 1 orchestration entry points)  — Stage 1 HLIML driver
#'
#' Depends on: liml_estimator.R; utils_general.R (boundary_flags on
#'   workers; assert_forked_results on the forked path, patch 0150); parallel (base)


#' Provision a PSOCK worker with the Stage 1 estimation environment.
#'
#' (patch 0039, 2026-08-20 fresh-eyes audit.) The Windows PSOCK branch of
#' run_stage1_liml() originally sourced ONLY liml_estimator.R on workers.
#' estimate_cell_liml()'s boundary-routing site (default hliml_method =
#' "closed") calls boundary_flags(), which lives in utils_general.R — so on
#' Windows with n_cores > 1 every boundary-routable cell silently became an
#' est_error status row ("could not find function boundary_flags" swallowed
#' by the per-cell tryCatch). The Linux fork path inherits master memory and
#' never hit it, which is why the EC2 production runs were unaffected.
#' (estimate_stage1_feenstra.R's export list gained boundary_flags in patch
#' 0033; this wrapper was missed.)
#'
#' The bootstrap now lives in one named helper so the worker environment is
#' testable on any OS: test-stage1-worker-env.R calls this exact function on
#' a real PSOCK cluster and drives a seeded boundary-routed cell through it.
#' Keep every worker-side source() HERE, not inline in the branch, so the
#' test and the production path can never drift apart.
#'
#' @param cl A cluster from parallel::makePSOCKcluster().
#' @param r_dir Directory containing liml_estimator.R and utils_general.R
#'   (the wrapper passes .R_dir).
stage1_psock_bootstrap <- function(cl, r_dir) {
  parallel::clusterEvalQ(cl, {
    suppressPackageStartupMessages(library(data.table))
    data.table::setDTthreads(1)
  })
  boot_paths <- c(
    normalizePath(file.path(r_dir, "liml_estimator.R"), mustWork = TRUE),
    # boundary_flags() + %||% and friends; required by the boundary-routing
    # site inside estimate_cell_liml() under hliml_method = "closed".
    normalizePath(file.path(r_dir, "utils_general.R"), mustWork = TRUE)
  )
  parallel::clusterExport(cl, "boot_paths", envir = environment())
  parallel::clusterEvalQ(cl, for (p in boot_paths) source(p))
  invisible(cl)
}



# (patch 0140) Everything process_one_cell() reads from run_stage1_liml()'s
# frame, exported to PSOCK workers by name (test-stage1-psock-batch-0140.R
# checks the list is complete). The worker copy of process_one_cell has the
# global environment; sent with its defining frame it carried the whole input
# panel with every task.
stage1_worker_vars <- c("min_year", "min_exporters", "min_periods", "hliml_method", "cf_admissibility",
                        "negative_omega", "edge_se", "uv_outlier_threshold", "reference_rule", "moment_window", "step2_vce",
                        "sigma_cap", "%||%")

run_stage1_liml <- function(baci_dt,
                            output_path,
                            n_cores = parallel::detectCores() - 1,
                            min_year = 1995,
                            min_exporters = 4,
                            min_periods = 3,
                            sample_cells = NULL,
                            verbose = TRUE,
                            hliml_method = "closed",
                            cf_admissibility = "legacy",
                            negative_omega = "reject",
                            edge_se = "hncs",
                            uv_outlier_threshold = NA_real_,
                            reference_rule = "levels",                # patch 0132
                            moment_window = 1L,                       # patch 0175
                            step2_vce = "kclass",
                            sigma_cap) {
  # sigma_cap (patch 0084; NO DEFAULT since patch 0142): estimate_cell_liml()'s sigma_start_cap, which is
  # the ONE number behind the closed-form HLIML admissibility (sigma < cap),
  # the sigma edge of the boundary box, and the Step-2 clamp (a Step-2 sigma
  # at or above it is published AT the cap, adjust 4). 10 reproduces every
  # release through v0.8.3. The 2026-09-29 census of the shipped Stage-1
  # table (docs/results/stage1_sigma_cap_census.md) found the cap censoring a
  # continuous right tail -- half of the adjust-4 cells have an uncapped
  # Step-2 sigma <= 20 and 80% <= 50, with the closed-form HLIML agreeing on
  # the magnitude -- which is what --stage1-sigma-cap is for.
  # (patch 0142, fresh-eyes audit #9) The wrapper carried `sigma_cap = 10` as
  # its library default after v0.9.0 shipped at 50, so a harness or script
  # that called it without the argument silently ran the pre-v0.9.0
  # estimator (analysis/sigma_uv_trim_sensitivity.R did). The cap is now an
  # explicit argument with no default: the runner passes --stage1-sigma-cap
  # (build_config()$stage1_sigma_cap, 50 since v0.9.0; 10 reproduces every
  # release through v0.8.3). estimate_cell_liml(sigma_start_cap = 10), the
  # Stata-faithful primitive, keeps its default.
  if (missing(sigma_cap) || is.null(sigma_cap))
    stop("run_stage1_liml(): sigma_cap must be passed explicitly -- the shipped Stage 1 uses ",
         "build_config()$stage1_sigma_cap (50 since v0.9.0; --stage1-sigma-cap); 10 reproduces ",
         "every release through v0.8.3 (patch 0142)", call. = FALSE)
  sigma_cap <- suppressWarnings(as.numeric(sigma_cap))
  if (length(sigma_cap) != 1L || !is.finite(sigma_cap) || sigma_cap <= 1)
    stop("run_stage1_liml(): sigma_cap must be one finite number greater than 1 (got ",
         paste(format(sigma_cap), collapse = ", "), ")", call. = FALSE)
  # step2_vce (patch 0061; default "kclass" from v0.7.3, patch 0064):
  # sandwich behind the Step-2 SEs, "kclass" (k-class meat) or "legacy" (OLS
  # meat, the reproducer of tables shipped through v0.7.2); see
  # estimate_cell_liml().
  # moment_window (patch 0175, --stage1-moment-window): 1 = products of annual changes
  # (every release), 3 = annual x three-year; see prepare_cell_moments().
  # uv_outlier_threshold (patch 0057): Stage-2's |d ln p| trim applied inside
  # prepare_cell_moments(); NA = off (v0.7.x, bit-preserving).
  # edge_se (patch 0049; default "hncs" from patch 0051 / v0.7.1 reference
  # configuration): see estimate_cell_liml(). "none" reproduces v0.7.0 SEs.
  # negative_omega (patch 0046; default "reject" from patch 0047 / v0.7.0):
  # see invert_structural() and estimate_cell_liml(). "floor" reproduces
  # v0.6.1.
  # cf_admissibility (patch 0043): "legacy" | "strict"; see
  # estimate_cell_liml(). Default legacy is bit-preserving.
  # baci_dt: data.table with (importer, exporter, good, t, value, quantity)
  # output_path: where to write _feenstra_sigma.rds
  # n_cores: number of parallel workers (Linux/Mac: mclapply; Windows: PSOCK)
  # min_year: earliest year of data to use
  # min_exporters / min_periods: skip cells too thin to identify
  # sample_cells: integer, if non-NULL, only process this many cells (for testing)
  
  setDT(baci_dt)
  
  if (verbose) {
    cat(sprintf("Stage 1 LIML driver starting.\n"))
    cat(sprintf("  Input panel: %d rows\n", nrow(baci_dt)))
    cat(sprintf("  n_cores: %d\n", n_cores))
    cat(sprintf("  sigma cap: %g\n", sigma_cap))                        # patch 0084
  }
  
  # Identify cells
  cells <- unique(baci_dt[, .(importer, good)])
  if (!is.null(sample_cells)) {
    if (verbose) cat(sprintf("  Sampling %d cells for testing\n", sample_cells))
    set.seed(20250511)
    cells <- cells[sample(.N, min(sample_cells, .N))]
  }
  if (verbose) cat(sprintf("  Cells to process: %d\n", nrow(cells)))
  
  # Key the panel for fast subsetting
  setkey(baci_dt, importer, good)
  
  # ----- Pre-split data per cell -----
  # On Windows PSOCK, exporting the full 117M-row baci_dt to each worker
  # is hugely expensive (24+GB copies). Instead, pre-split into per-cell
  # data.frames on the master and send only the slice each worker needs.
  if (verbose) cat("  Pre-splitting panel into per-cell slices...\n")
  t_split0 <- Sys.time()
  # Build a list keyed by (importer, good) with each cell's rows
  # We loop with vapply-style indexing for predictable memory use
  cell_keys <- paste(cells$importer, cells$good, sep = "_")
  cell_data_list <- vector("list", nrow(cells))
  for (i in seq_len(nrow(cells))) {
    imp <- cells$importer[i]
    gd  <- cells$good[i]
    cell_data_list[[i]] <- baci_dt[.(imp, gd),
                                   .(exporter, t, value, quantity),
                                   nomatch = 0L]
  }
  names(cell_data_list) <- cell_keys
  t_split1 <- Sys.time()
  if (verbose) {
    cat(sprintf("  Split done in %.1f sec (memory of slices ~ %.0f MB)\n",
                as.numeric(difftime(t_split1, t_split0, units = "secs")),
                as.numeric(object.size(cell_data_list)) / 1024^2))
  }
  
  # ----- Worker function -----
  # Takes a pre-extracted cell data.frame + key metadata. No need to access
  # the global baci_dt from within the worker.
  process_one_cell <- function(idx, cell_data, imp, gd) {
    data.table::setDTthreads(1)
    
    if (is.null(cell_data) || nrow(cell_data) == 0)
      return(list(importer = imp, good = gd, status = "no_data"))
    
    n_exp <- data.table::uniqueN(cell_data$exporter)
    n_per <- data.table::uniqueN(cell_data$t)
    if (n_exp < min_exporters || n_per < min_periods)
      return(list(importer = imp, good = gd,
                  status = sprintf("thin_panel_e%d_t%d", n_exp, n_per),
                  n_obs = nrow(cell_data),
                  n_exporters = n_exp))
    
    # Prepare moments. NOTE: prepare_cell_moments returns
    #   list(moments = data.frame, ref_exporter, n_obs, n_exporters)
    # and does NOT set a $status field. We validate by $n_obs.
    prep <- tryCatch(
      prepare_cell_moments(
        as.data.frame(cell_data),
        exporter_col = "exporter", time_col = "t",
        value_col = "value", quantity_col = "quantity",
        min_year = min_year,
        uv_outlier_threshold = uv_outlier_threshold,
        reference_rule = reference_rule,                                   # patch 0132
        moment_window = moment_window),                                    # patch 0175
      error = function(e) list(moments = NULL, n_obs = 0,
                               err = sprintf("prep_error_%s",
                                             substr(conditionMessage(e), 1, 40)))
    )
    if (is.null(prep$moments) || is.null(prep$n_obs) || prep$n_obs < 5)
      return(list(importer = imp, good = gd,
                  status = if (!is.null(prep$err)) prep$err else
                    sprintf("prep_thin_n%d",
                            if (is.null(prep$n_obs)) 0L else prep$n_obs),
                  n_obs = nrow(cell_data)))
    
    fit <- tryCatch(
      estimate_cell_liml(prep$moments, ref_exporter = prep$ref_exporter,
                         sigma_start_cap = sigma_cap,                    # patch 0084
                         hliml_method = hliml_method,
                         cf_admissibility = cf_admissibility,
                         negative_omega = negative_omega,
                         edge_se = edge_se,
                         step2_vce = step2_vce),
      error = function(e) list(status = sprintf("est_error_%s",
                                                substr(conditionMessage(e), 1, 40)))
    )
    
    if (!isTRUE(fit$status == "ok"))
      return(list(importer = imp, good = gd, status = fit$status,
                  n_obs = nrow(prep$moments),
                  # patches 0025/0027: keep the HLIML provenance and the
                  # closed-form / boundary fields on non-ok rows too (NA when
                  # the cell never reached Step 3), so the census can see
                  # all_inversions_failed cells.
                  hliml_status = fit$hliml_status %||% NA_character_,
                  hliml_method = fit$hliml_method %||% hliml_method,
                  hliml_cf_admissibility = fit$hliml_cf_admissibility %||% cf_admissibility,
                  hliml_negative_omega = fit$hliml_negative_omega %||% negative_omega,
                  edge_se_method = fit$edge_se_method %||% edge_se,
                  step2_vce_method = fit$step2_vce_method %||% step2_vce,   # patch 0061
                  stage1_uv_trim = uv_outlier_threshold,
                  edge_se_status = NA_character_,
                  boundary_corner = FALSE,
                  sigma_hliml_cf = fit$sigma_hliml_cf %||% NA_real_,
                  omega_hliml_cf = fit$omega_hliml_cf %||% NA_real_,
                  rho_hliml_cf = fit$rho_hliml_cf %||% NA_real_,
                  hliml_cf_status = fit$hliml_cf_status %||% NA_character_,
                  hliml_cf_admissible = fit$hliml_cf_admissible %||% NA,
                  hliml_cf_inversion = fit$hliml_cf_inversion %||% NA_character_,
                  hliml_Q_cf = fit$hliml_Q_cf %||% NA_real_,
                  sigma_hliml_bd = fit$sigma_hliml_bd %||% NA_real_,
                  omega_hliml_bd = fit$omega_hliml_bd %||% NA_real_,
                  hliml_bd_edge = fit$hliml_bd_edge %||% NA_character_,
                  hliml_bd_usable = fit$hliml_bd_usable %||% NA,
                  hliml_Q_bd = fit$hliml_Q_bd %||% NA_real_))
    
    # Build output row
    list(
      importer = imp,
      good = gd,
      sigma = fit$sigma,
      omega = fit$omega,
      rho = fit$rho,
      gamma_common = if (!is.na(fit$omega)) fit$omega / (1 + fit$omega) else NA_real_,
      omega_floored = isTRUE(fit$omega_floored),
      sigma_capped  = isTRUE(fit$sigma_capped),
      omega_capped  = isTRUE(fit$omega_capped),
      sigma_se = fit$sigma_se,
      omega_se = fit$omega_se,
      rho_se = fit$rho_se,
      fstat_kp = fit$fstat_kp,
      fstat_het = fit$fstat_het,
      jstat = fit$jstat,
      jstat_pval = fit$jstat_pval,
      jstat_h = fit$jstat_h,
      stockyogo_pass = fit$stockyogo_pass,
      stockyogo_cv = fit$stockyogo_cv,
      stockyogo_pass_gs25 = fit$stockyogo_pass_gs25,
      stockyogo_cv_gs25 = fit$stockyogo_cv_gs25,
      sargan_pass = fit$sargan_pass,
      jstat_h_pval_gs = fit$jstat_h_pval_gs,
      sargan_pass_gs = fit$sargan_pass_gs,
      gs_pass_both = fit$gs_pass_both,
      adjust = fit$adjust,
      final_source = fit$final_source,
      hliml_status = fit$hliml_status,
      # patch 0025: HLIML estimator provenance + closed form alongside (NA
      # unless hliml_method is "closed" or "both")
      hliml_method = fit$hliml_method %||% hliml_method,
      hliml_cf_admissibility = fit$hliml_cf_admissibility %||% cf_admissibility,  # patch 0043
      hliml_negative_omega = fit$hliml_negative_omega %||% negative_omega,        # patch 0046
      boundary_corner = isTRUE(fit$boundary_corner),                                # patch 0047
      edge_se_method = fit$edge_se_method %||% edge_se,                              # patch 0049
      step2_vce_method = fit$step2_vce_method %||% step2_vce,                        # patch 0061
      stage1_uv_trim = uv_outlier_threshold,                                          # patch 0057 (NA = off)
      edge_se_status = fit$edge_se_status %||% NA_character_,
      hliml_boundary_edge = fit$hliml_boundary_edge %||% NA_character_,
      hliml_Q = fit$hliml_Q %||% NA_real_,
      sigma_hliml_cf = fit$sigma_hliml_cf %||% NA_real_,
      omega_hliml_cf = fit$omega_hliml_cf %||% NA_real_,
      rho_hliml_cf = fit$rho_hliml_cf %||% NA_real_,
      hliml_cf_status = fit$hliml_cf_status %||% NA_character_,
      hliml_cf_admissible = fit$hliml_cf_admissible %||% NA,
      hliml_cf_inversion = fit$hliml_cf_inversion %||% NA_character_,
      hliml_Q_cf = fit$hliml_Q_cf %||% NA_real_,
      sigma_hliml_bd = fit$sigma_hliml_bd %||% NA_real_,
      omega_hliml_bd = fit$omega_hliml_bd %||% NA_real_,
      hliml_bd_edge = fit$hliml_bd_edge %||% NA_character_,
      hliml_bd_usable = fit$hliml_bd_usable %||% NA,
      hliml_Q_bd = fit$hliml_Q_bd %||% NA_real_,
      sigma_step2 = fit$sigma_step2,
      omega_step2 = fit$omega_step2,
      rho_step2 = fit$rho_step2,
      # patch 0046: the Step-2 inversion's own status (invert_structural on
      # eta_step2) -- distinguishes a beyond-Inf Step-2 point from a genuine
      # sub-floor omega; the estimator has always returned it, the wrapper
      # never carried it.
      step2_inversion_status = fit$inversion_status %||% NA_character_,
      sigma_hliml = fit$sigma_hliml,
      omega_hliml = fit$omega_hliml,
      rho_hliml = fit$rho_hliml,
      n_obs = fit$n,
      n_exporters = fit$n_exporters,
      kappa = fit$kappa,
      lambda_min = fit$lambda_min,
      status = "ok"
    )
  }
  
  # ----- Run -----
  t0 <- Sys.time()
  # Build per-cell argument tuples for clusterMap / Map
  imp_vec <- cells$importer
  good_vec <- cells$good
  idx_vec <- seq_len(nrow(cells))
  
  # (patch 0140) TE_STAGE1_PSOCK=1 takes the PSOCK branch on any OS (tests)
  use_psock <- n_cores > 1L && (.Platform$OS.type == "windows" || identical(Sys.getenv("TE_STAGE1_PSOCK"), "1"))
  if (use_psock) {
    # PSOCK cluster on Windows
    # outfile captures worker stdout/stderr so that crashes are diagnosable.
    # Without this, worker output is silently discarded on Windows.
    worker_log <- file.path(dirname(output_path), "stage1_workers.log")
    dir.create(dirname(worker_log), showWarnings = FALSE, recursive = TRUE)
    cl <- parallel::makePSOCKcluster(n_cores, outfile = worker_log)
    on.exit(parallel::stopCluster(cl), add = TRUE)
    # (patch 0039) Worker environment provisioning lives in
    # stage1_psock_bootstrap() so test-stage1-worker-env.R exercises the
    # exact production bootstrap. Do not source files inline here.
    stage1_psock_bootstrap(cl, .R_dir)
    # (patch 0140) a worker copy of process_one_cell with the global environment,
    # and the frame variables it reads, exported by name. Until 0140 the closure
    # went out with its frame -- the whole input panel and every cell's data --
    # on every one of the ~280,000 tasks, and sigma_cap reached workers only that
    # way (it was not in the export list).
    wenv <- new.env(parent = emptyenv())
    wenv$process_one_cell <- process_one_cell
    environment(wenv$process_one_cell) <- globalenv()
    for (v in stage1_worker_vars) assign(v, get(v, envir = environment()), envir = wenv)
    parallel::clusterExport(cl, c("process_one_cell", stage1_worker_vars), envir = wenv)
    # (patch 0140) cells in contiguous batches, about 20 per worker, balanced
    # dynamically: one task per cell made the per-task overhead dominate.
    # Results come back in input order.
    n_batch <- min(length(idx_vec), n_cores * 20L)
    batches <- split(idx_vec, sort(rep_len(seq_len(n_batch), length(idx_vec))))
    run_batch <- function(b) Map(process_one_cell, b$ix, b$cd, b$imp, b$gd)
    environment(run_batch) <- globalenv()
    res_b <- parallel::clusterApplyLB(cl, lapply(batches, function(ix)
      list(ix = ix, cd = cell_data_list[ix], imp = imp_vec[ix], gd = good_vec[ix])), run_batch)
    results <- unlist(res_b, recursive = FALSE, use.names = FALSE)
  } else if (n_cores > 1L) {
    # preschedule=TRUE: fork once per core, each worker burns through its
    # chunk of cells. Far faster than preschedule=FALSE for many short tasks.
    # The cost: if one worker hits a slow cell it can't be load-balanced.
    # Acceptable here since per-cell time is reasonably uniform.
    # mc.silent = FALSE keeps worker stderr connected to master's terminal,
    # so per-cell errors and crashes are visible in the run log.
    results <- parallel::mcmapply(process_one_cell,
                                  idx = idx_vec,
                                  cell_data = cell_data_list,
                                  imp = imp_vec,
                                  gd = good_vec,
                                  SIMPLIFY = FALSE,
                                  mc.cores = n_cores,
                                  mc.preschedule = TRUE,
                                  mc.silent = FALSE)
    # (patch 0150) a forked worker that died returns NULL for every cell of its
    # chunk (a warning only); rbindlist(fill = TRUE) below would skip them and
    # the status census would never see them. process_one_cell() always
    # returns a list, so a NULL here can only be a lost worker: stop.
    assert_forked_results(results, cell_keys, what = "Stage 1 cell")
  } else {
    results <- vector("list", nrow(cells))
    for (i in idx_vec) {
      if (verbose && i %% 500 == 0)
        cat(sprintf("  [%d / %d]\n", i, nrow(cells)))
      results[[i]] <- process_one_cell(i, cell_data_list[[i]],
                                       imp_vec[i], good_vec[i])
    }
  }
  t1 <- Sys.time()
  if (verbose) {
    cat(sprintf("Cells processed in %.1f minutes.\n",
                as.numeric(difftime(t1, t0, units = "mins"))))
  }
  
  # ----- Bind & write -----
  # Convert each result list to a data.table row with all columns,
  # using fill = TRUE so missing fields become NA.
  out_dt <- rbindlist(results, fill = TRUE, use.names = TRUE)
  # (patch 0050) Boolean flags are FALSE, never NA, on rows the estimator
  # never reached (thin panels return before the row constructor and
  # rbindlist(fill = TRUE) leaves NA). The character provenance fields
  # (hliml_method, hliml_negative_omega, edge_se_method, ...) keep NA there
  # by convention; a flag that says "this cell is not a corner" should say
  # so. Matches what scripts/patch_stage1_boundary_corner.R wrote on the
  # shipped v0.7.0 table, so native and post-hoc columns agree row for row.
  if ("boundary_corner" %in% names(out_dt))
    out_dt[is.na(boundary_corner), boundary_corner := FALSE]
  # (patch 0175) a table built from annual x three-year products says so; the
  # default table keeps every release's columns.
  if (isTRUE(as.integer(moment_window) == 3L)) out_dt[, stage1_moment_window := 3L]
  
  # Summary diagnostics
  if (verbose) {
    n_total  <- nrow(out_dt)
    n_ok     <- sum(out_dt$status == "ok", na.rm = TRUE)
    n_hliml  <- sum(out_dt$final_source == "hliml", na.rm = TRUE)
    n_step2  <- sum(out_dt$final_source == "step2_weighted", na.rm = TRUE)
    n_bd     <- sum(out_dt$final_source == "hliml_boundary", na.rm = TRUE)
    cat(sprintf("\n--- Stage 1 LIML summary ---\n"))
    cat(sprintf("  Total cells:        %d\n", n_total))
    cat(sprintf("  Successful (ok):    %d (%.1f%%)\n",
                n_ok, 100 * n_ok / n_total))
    cat(sprintf("    HLIML primary:    %d (%.1f%% of ok)\n",
                n_hliml, if (n_ok>0) 100 * n_hliml / n_ok else 0))
    cat(sprintf("    Step 2 fallback:  %d (%.1f%% of ok)\n",
                n_step2, if (n_ok>0) 100 * n_step2 / n_ok else 0))
    cat(sprintf("    Boundary optima:  %d (%.1f%% of ok)\n",
                n_bd, if (n_ok>0) 100 * n_bd / n_ok else 0))
    if (n_ok > 0) {
      cat(sprintf("  Sigma quartiles:    %s\n",
                  paste(sprintf("%.2f", quantile(out_dt$sigma, c(.25,.5,.75),
                                                 na.rm = TRUE)),
                        collapse = ", ")))
      cat(sprintf("  Omega quartiles:    %s\n",
                  paste(sprintf("%.4f", quantile(out_dt$omega, c(.25,.5,.75),
                                                 na.rm = TRUE)),
                        collapse = ", ")))
      cat(sprintf("  F_kp quartiles:     %s\n",
                  paste(sprintf("%.1f", quantile(out_dt$fstat_kp, c(.25,.5,.75),
                                                 na.rm = TRUE)),
                        collapse = ", ")))
    }
  }
  
  if (verbose) cat(sprintf("\nWriting output: %s\n", output_path))
  saveRDS(finalize_saved_output(out_dt), output_path)
  if (verbose) cat("Done.\n")
  invisible(out_dt)
}

# Small helper used in worker
# `%||%` lives in R/utils_general.R (patch 0053); exported to PSOCK workers by name as before.
