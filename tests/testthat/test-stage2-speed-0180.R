# ============================================================================
# test-stage2-speed-0180.R
#
# (patch 0180) A Stage-2 pass without its two wastes: the export moments of a
# product built once, and the search for gamma in ln gamma.
#   1. export_moment_table() + export_moments_of() are identical() to
#      build_export_moments() on every pair, whatever the window, the lag, the
#      period count and the lookups;
#   2. a product estimated through them is identical() to one estimated as
#      through v0.15.0;
#   3. --stage2-gradient log: the option; a cell where the search in gamma stops
#      short of the optimum; a product;
#   4. a new worker loads the session's compiled code instead of compiling it;
#   5. the censuses' readings, and the known-truth record;
#   6. the notes quote the record.
# ============================================================================

.sp_root <- function() dirname(locate_source_dir())
.sp_env <- function(...) { h <- new.env(); for (f in c(...)) sys.source(file.path(.sp_root(), f), envir = h); h$.datatable.aware <- TRUE; h }
.sp_lib <- function() { s <- tempfile(); sink(s); on.exit({ sink(); unlink(s) }, add = TRUE); suppressMessages(suppressWarnings({ source(file.path(locate_source_dir(), "feen94_het_baci.R"), local = FALSE); source(file.path(locate_source_dir(), "build_config.R"), local = FALSE) })); invisible(TRUE) }
.sp_panel <- local({ got <- NULL; function() { if (is.null(got)) { sb <- .sp_env("validation/synthetic_baci.R"); td <- tempfile("te_sp_"); b <- file.path(td, "BACI_HS92_V202601"); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  sb$make_synthetic_baci_dir(b, n_goods = 2L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 124L, 410L, 528L, 724L, 752L, 36L), years = 1995:2012, seed = 20261031L, p_trade = 0.7); cfg <- build_config(list(data = b, minyear = 1995L, maxyear = NA_integer_, agg_level = "hs4", shrinkage_lambda = 0.017, bw_lag = "calendar")); cfg$use_regions <- FALSE; cfg$stage2_moment_window <- 3L   # attaches the window columns; the tests then choose the window
  utils::capture.output(raw <- suppressMessages(prepare_raw_data(cfg)), dt <- prepare_data(cfg, raw_cache = raw)$dt); got <<- list(cfg = cfg, dt = dt) }; got } })
.sp_cfg <- function(cfg, d, window = 1L, lag = "calendar", count = "panel", own_v = FALSE) { cfg$stage2_moment_window <- window; cfg$bw_lag <- lag; cfg$stage2_export_period_count <- count; i <- sort(unique(as.character(d$importer))); g <- as.character(d$good[1]); set.seed(4)
  cfg$sigma_lookup <- data.table::data.table(importer = i, good = g, sigma = 1.5 + seq_along(i) / 4); cfg$sigma_fallback <- 3; cfg$sigma_V_lookup <- data.table::copy(cfg$sigma_lookup)[c(2, 3), sigma := c(NA, 1)]; cfg$sigma_V_default <- 2.9; cfg$gamma_V_default <- 0.7; cfg$gamma_start <- 0.6
  cfg$gamma_V_lookup <- data.table::data.table(importer = i[-1], good = g, gamma = exp(seq_along(i[-1]) / 9)); cfg$shrinkage_priors <- data.table::data.table(good = g, ln_gamma_prior = -0.4)
  if (own_v) { p <- unique(d[, .(importer = as.character(importer), exporter = as.character(exporter))]); p[, `:=`(good = g, gamma = exp(stats::rnorm(.N)))]; p <- p[seq(1, .N, 2)][3, gamma := NA]; data.table::setkeyv(p, c("importer", "exporter")); cfg$gamma_V_exporter_lookup <- p }; cfg }

test_that("the export moments of a product at once are build_export_moments()'s, to the last bit", {
  for (p in c("data.table", "Rcpp", "optparse")) skip_if_not_installed(p); .sp_lib(); z <- .sp_panel(); n <- 0L
  sets <- list(list(1L, "calendar", "panel", FALSE), list(3L, "calendar", "panel", TRUE), list(1L, "raw", "rows", TRUE), list(3L, "legacy", "rows", FALSE))
  for (g in unique(z$dt$good)) { d <- z$dt[good == g]; d <- d[!(exporter == "36" & importer != "842")]                                      # one exporter with a single destination
    for (s in sets) for (min_dest in c(1L, 3L)) { cfg <- .sp_cfg(z$cfg, d, s[[1]], s[[2]], s[[3]], s[[4]]); cfg$min_destinations <- min_dest; tab <- export_moment_table(d, cfg); lk <- compute_exporter_lookup(d)
      for (i in unique(d$importer)) { ex <- rev(c(unique(d[importer == i]$exporter), "999")); a <- build_export_moments(ex, i, d, cfg, exp_lookup = lk); b <- export_moments_of(tab, ex, i); expect_identical(b, a); n <- n + a$M } } }
  expect_gt(n, 500L); expect_identical(export_moments_of(tab, "999", "842")$M, 0L); d0 <- data.table::copy(d)[, lp_win := NULL]; cfg$stage2_moment_window <- 3L; expect_error(export_moment_table(d0, cfg), "lp_win")
})

test_that("a product estimated through the table is the product estimated cell by cell", {
  for (p in c("data.table", "Rcpp", "optparse")) skip_if_not_installed(p); .sp_lib(); z <- .sp_panel(); g <- unique(z$dt$good)[1]; d <- z$dt[good == g]
  for (w in c(1L, 3L)) { cfg <- .sp_cfg(z$cfg, d, w, own_v = w == 3L); one <- estimate_product_fixed_sigma(g, d, cfg); cfg$stage2_export_table <- FALSE; each <- estimate_product_fixed_sigma(g, d, cfg); for (k in c("one", "each")) assign(k, { x <- data.table::copy(get(k)); data.table::setattr(x, "timing", NULL); x }); expect_gt(nrow(one), 60L); expect_identical(one, each) }
  expect_true(all(c("export_moment_table", "export_moments_of", "optim_ln_gamma") %in% stage2_worker_fns)); arms <- paste(readLines(file.path(.sp_root(), "validation/known_truth_stage2_arms.R"), warn = FALSE), collapse = "\n"); expect_match(arms, "cfg$stage2_export_table <- FALSE", fixed = TRUE)   # an arm that swaps the builder must have it called
})

test_that("--stage2-gradient log: the option, a cell where the search in gamma stops short, and a product", {
  for (p in c("data.table", "Rcpp", "optparse", "jsonlite")) skip_if_not_installed(p); .sp_lib(); e <- .sp_env("R/parse_cli.R", "R/build_config.R", "R/validate_config.R"); td <- tempdir(); o <- e$parse_cli(args = c("--data", td, "--out-dir", td, "--stage2-gradient", "log")); cfg <- e$build_config(o); expect_identical(cfg$stage2_gradient, "log")
  cfg$stage2_gradient <- "logs"; expect_error(e$validate_config(cfg), "'numeric', 'analytic' or 'log'"); expect_error(e$parse_cli(args = c("--data", td, "--out-dir", td, "--stage2-gradient", "logs")), "'numeric', 'analytic' or 'log'"); expect_identical(e$parse_cli(args = c("--data", td, "--out-dir", td))$stage2_gradient, "numeric")
  z <- jsonlite::fromJSON(file.path(.sp_root(), "tests/testthat/fixtures/large_cell_0180.json")); m <- z$exp_mom; a <- list(sigma = z$sigma, imp_Y = z$imp_Y, imp_X = z$imp_X, exp_Y = m$exp_Y, exp_X = m$exp_X, exp_jmap = as.integer(m$jmap), exp_sig_V = m$sig_V, exp_gam_V = m$gam_V, wt_imp = z$wt_imp, wt_exp = m$wt_exp, ln_gamma_prior = z$ln_gamma_prior,
    shrinkage_lambda = z$lambda, paper_exact_eq11 = z$pe11, ridge_all_coords = z$ridge_all, prior_form = as.integer(z$prior_code), import_constant = z$imp_const, prior_eps = z$prior_eps); lo <- rep(1e-6, length(z$start)); expect_length(z$start, 40L)
  now <- do.call(stats::optim, c(list(par = z$start, fn = het_obj_fixed_sigma, method = "L-BFGS-B", lower = lo, control = list(maxit = z$maxit)), a)); new <- do.call(optim_ln_gamma, c(list(z$start, lo, z$maxit), a))
  expect_identical(new$convergence, 0L); expect_lt(new$value, 0.85 * now$value); expect_true(all(new$par >= 1e-6)); expect_equal(do.call(het_obj_fixed_sigma, c(list(new$par), a)), new$value, tolerance = 1e-10)
  gr <- do.call(het_grad_fixed_sigma, c(list(new$par), a)) * new$par; expect_lt(max(abs(gr)), 1e-3 * new$value)                                                                            # the optimum: no slope left in ln gamma
  again <- do.call(optim_ln_gamma, c(list(new$par * exp(rep(c(-0.3, 0.3), 20)), lo, z$maxit), a)); expect_equal(again$value, new$value, tolerance = 1e-6); expect_equal(log(again$par), log(new$par), tolerance = 1e-2)     # and the same one from elsewhere
  p <- .sp_panel(); g <- unique(p$dt$good)[2]; d <- p$dt[good == g]; cfg <- .sp_cfg(p$cfg, d, 3L); r <- lapply(c(numeric = "numeric", log = "log"), function(k) { cfg$stage2_gradient <- k; estimate_product_fixed_sigma(g, d, cfg) }); q <- lapply(r, function(t) t[tier < 3 & convergence >= 0, .(obj = obj_value[1], code = convergence[1]), by = importer])
  expect_identical(q$log$importer, q$numeric$importer); expect_true(all(q$log$code == 0L)); expect_true(all(q$log$obj <= q$numeric$obj * (1 + 1e-4))); expect_identical(r$log$sigma, r$numeric$sigma); expect_identical(r$log[tier == 3]$gamma, r$numeric[tier == 3]$gamma); expect_true(all(is.finite(r$log[tier < 3]$gamma_se)))
})

test_that("a new worker loads what the session compiled", {
  for (p in c("data.table", "Rcpp", "parallel")) skip_if_not_installed(p); .sp_lib(); skip_if_not(length(list.files(tempdir(), "^sourceCpp-")) > 0L, "nothing compiled in this session"); here <- .resolve_cpp_dir()
  cl <- parallel::makePSOCKcluster(1L); on.exit(parallel::stopCluster(cl), add = TRUE); stage2_psock_provision(cl, here, env = environment()); w <- parallel::clusterEvalQ(cl, list(loaded = c(.het_obj_fs_rcpp_loaded, .het_jac_rcpp_loaded), built = list.files(tempdir(), "[.](so|dll)$", recursive = TRUE), value = het_obj_fixed_sigma(c(0.5, 0.6), 2.5, 0.1, matrix(0.1, 1, 5), numeric(0), matrix(0, 0, 9), integer(0), numeric(0), numeric(0), 1, numeric(0), 0, 0.1)))[[1]]
  expect_true(all(w$loaded)); expect_identical(w$built, character(0)); expect_equal(w$value, het_obj_fixed_sigma(c(0.5, 0.6), 2.5, 0.1, matrix(0.1, 1, 5), numeric(0), matrix(0, 0, 9), integer(0), numeric(0), numeric(0), 1, numeric(0), 0, 0.1))
})

test_that("stage2_search_census.R and known_truth_stage2_search.R: the readings, and the record reads as its numbers say", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); h <- .sp_env("analysis/stage2_search_census.R"); k <- .sp_env("validation/known_truth_stage2_search.R")
  t <- data.table::CJ(importer = c("4", "8"), good = c("101", "102"), exporter = as.character(1:25)); t[, `:=`(sigma = 2.7, gamma = 0.5, tier = 1L, convergence = 0L, obj_value = 10)]; b <- data.table::copy(t)[importer == "4" & good == "101", `:=`(obj_value = 9, gamma = 0.6)]; x <- h$ssc_compare(t, b)
  expect_identical(x$cells, 4L); expect_equal(c(x$higher, x$lower, x$lower_1pc, x$moved_1pc, x$moved_1pc_large), c(0, 0.25, 0.25, 0.25, 0.25)); expect_identical(h$ssc_reading(x), "AS GOOD OR BETTER"); expect_identical(h$ssc_reading(h$ssc_compare(b, t)), "NOT AS GOOD"); expect_identical(h$ssc_reading(h$ssc_compare(t, data.table::copy(b)[importer == "8", convergence := 52L])), "NOT AS GOOD")
  expect_error(h$ssc_compare(t, data.table::copy(t)[, sigma := 3]), "do not compare"); s <- function(d) data.table::CJ(seed = k$KSS_SEEDS, search = c("log", "numeric"))[, `:=`(tariff_error = 0.5 + d[1] * (search == "log"), gamma_error = 0.6 + d[2] * (search == "log"), gamma_r = 0.6 + d[3] * (search == "log"), product_r = 0.8 + d[4] * (search == "log"))][]
  expect_identical(k$kss_reading(s(c(0, 0, 0, 0)))$reading, "NO LOSS"); for (i in 1:4) { d <- c(0, 0, 0, 0); d[i] <- if (i < 3) 0.02 else -0.02; expect_identical(k$kss_reading(s(d))$reading, "LOSS") }; expect_identical(k$kss_reading(s(c(0, 0, 0, 0))[seed != k$KSS_SEEDS[3]])$reading, "NOT READ"); expect_identical(k$kss_reading(rbind(s(c(0, 0, 0, 0)), s(c(1, 1, -1, -1))[, seed := 20261031L]))$reading, "NO LOSS")   # the world with large cells is described only
  j <- jsonlite::fromJSON(file.path(.sp_root(), "results/known_truth_stage2_search.json")); expect_identical(nrow(j$one_pass), 5L); expect_setequal(j$short_run$seed, c(k$KSS_SEEDS, 20261031L)); expect_identical(h$ssc_reading(data.table::as.data.table(j$one_pass)), j$one_pass_reading); expect_identical(k$kss_reading(data.table::as.data.table(j$short_run))$reading, j$short_run_reading$reading); expect_true(all(j$one_pass$failed_new == 0))
})

test_that("the notes quote the record", {
  skip_if_not_installed("jsonlite"); rd <- function(f) paste(readLines(file.path(.sp_root(), f), warn = FALSE, encoding = "UTF-8"), collapse = "\n"); j <- jsonlite::fromJSON(file.path(.sp_root(), "results/known_truth_stage2_search.json")); doc <- rd("docs/methodology/stage2_country.md"); pc <- function(v) sprintf("%.1f%%", 100 * v)
  for (i in seq_len(nrow(j$one_pass))) { x <- j$one_pass[i, ]; expect_true(grepl(sprintf("| %s | %s | %s | %d \u2192 %d | %s |", format(x$cells, big.mark = ","), pc(x$higher), pc(x$lower), x$failed_old, x$failed_new, pc(x$moved_1pc)), doc, fixed = TRUE), info = x$pass) }
  big <- function(s, v) sprintf("%.2f", j$short_run[j$short_run$seed == 20261031 & j$short_run$search == s, v]); expect_true(grepl(sprintf("the two errors are %s and %s against %s and %s.", big("log", "tariff_error"), big("log", "gamma_error"), big("numeric", "tariff_error"), big("numeric", "gamma_error")), doc, fixed = TRUE))
  expect_true(grepl("**AS GOOD OR BETTER**", doc, fixed = TRUE)); expect_true(grepl("**NO LOSS**", doc, fixed = TRUE)); q <- rd("docs/next_session_queue.md"); expect_true(grepl("14. *The search for gamma* (patch 0180", q, fixed = TRUE)); expect_true(grepl("P1 as good or better, P2 no loss", q, fixed = TRUE))
  k <- jsonlite::fromJSON(file.path(.sp_root(), "results/sigma_product_census_0178.json")); expect_true(grepl(sprintf("K is %.1f for a window and %.1f for the full period", k$k$window, k$k$full), doc, fixed = TRUE))
})
