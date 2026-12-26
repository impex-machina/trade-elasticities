# ============================================================================
# test-stage2-deal-0181.R
#
# (patch 0181) Products go to the workers by size, and a pass with the search in
# ln gamma runs in one batch without a checkpoint. Neither may change a number:
#   1. deal_products(): every product once, the loads even;
#   2. Stage 2b and the sigma profile forked over two workers are identical() to
#      one process, under both searches; no checkpoint is left or waited for;
#   3. the PSOCK branch (Windows; elsewhere with the test for it switched) gives
#      the same table, and its functions do not carry the panel along;
#   4. a checkpoint of another batch size, or one that a pass in one batch finds,
#      is not spliced in;
#   5. a product that fails on a worker still stops the run.
# ============================================================================

.dl_lib <- function() { s <- tempfile(); sink(s); on.exit({ sink(); unlink(s) }, add = TRUE); suppressMessages(suppressWarnings({ source(file.path(locate_source_dir(), "feen94_het_baci.R"), local = FALSE); source(file.path(locate_source_dir(), "build_config.R"), local = FALSE) })); invisible(TRUE) }
.dl_panel <- local({ got <- NULL; function() { if (is.null(got)) { sb <- new.env(); sys.source(file.path(dirname(locate_source_dir()), "validation/synthetic_baci.R"), envir = sb); td <- tempfile("te_dl_"); b <- file.path(td, "BACI_HS92_V202601"); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  sb$make_synthetic_baci_dir(b, n_goods = 5L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 124L, 410L, 528L), years = 1995:2010, seed = 20261225L, p_trade = 0.7); cfg <- build_config(list(data = b, minyear = 1995L, maxyear = NA_integer_, agg_level = "hs4", shrinkage_lambda = 0.017, bw_lag = "calendar", stage2_moment_window = 3L)); cfg$use_regions <- FALSE; cfg$tail_trim_pct <- NA_real_
  utils::capture.output(raw <- suppressMessages(prepare_raw_data(cfg)), dt <- prepare_data(cfg, raw_cache = raw)$dt); g <- unique(dt$good); dt <- dt[!(good == g[2] & as.integer(importer) > 300L) & !(good == g[4] & as.integer(exporter) > 400L)]   # products of different size
  cl <- unique(dt[, .(importer, good)]); cl[, sigma := 2 + (seq_len(.N) %% 5) / 4]; cfg$sigma_lookup <- cl; cfg$sigma_fallback <- 2.8; cfg$sigma_V_lookup <- data.table::copy(cl); cfg$sigma_V_default <- 2.8; cfg$gamma_V_default <- 0.7; cfg$gamma_start <- 0.6; cfg$gamma_V_lookup <- data.table::copy(cl)[, `:=`(gamma = 0.6, sigma = NULL)]; cfg$shrinkage_priors <- data.table::data.table(good = g, ln_gamma_prior = -0.4)
  got <<- list(cfg = cfg, dt = dt) }; got } })
.dl_est <- function(cfg, dt, ncores, fun = estimate_all_fixed_sigma) { td <- tempfile("te_dlr_"); dir.create(td); old <- setwd(td); on.exit({ setwd(old); unlink(td, recursive = TRUE) }, add = TRUE); out <- utils::capture.output(r <- suppressMessages(fun(cfg, ncores = ncores, prepared_dt = dt))); t <- data.table::copy(data.table::as.data.table(if (is.data.frame(r)) r else r$results)); for (a in setdiff(names(attributes(t)), c("names", "row.names", "class", ".internal.selfref"))) data.table::setattr(t, a, NULL); list(t = t, out = out, files = list.files(td, recursive = TRUE)) }

test_that("deal_products() gives every product to one worker and evens the loads", {
  .dl_lib(); set.seed(1); s <- stats::setNames(round(exp(stats::rnorm(300, 5, 1.5))), sprintf("%04d", 1:300)); for (w in c(1L, 7L, 62L, 400L)) { h <- deal_products(s, w); expect_setequal(unlist(h), names(s)); expect_length(unlist(h), 300L); expect_lte(length(h), w); l <- vapply(h, function(x) sum(s[x]), numeric(1)); expect_lte(max(l), max(max(s), sum(s) / w) + stats::median(s)) }
  rr <- split(names(s), rep_len(1:62, 300)); worst <- function(h) max(vapply(h, function(x) sum(s[x]), numeric(1))); expect_lt(worst(deal_products(s, 62L)), worst(rr)); expect_identical(deal_products(s, 5L), deal_products(rev(s), 5L)); expect_identical(vapply(deal_products(s, 5L), `[`, "", 1L), names(sort(s, decreasing = TRUE))[1:5])
})

test_that("forked workers give the table and the profile of one process, and leave no checkpoint", {
  skip_on_os("windows"); for (p in c("data.table", "Rcpp", "parallel")) skip_if_not_installed(p); skip_if(parallel::detectCores() < 2L, "one core"); .dl_lib(); z <- .dl_panel(); expect_gt(max(z$dt[, .N, by = good]$N) / min(z$dt[, .N, by = good]$N), 1.3)
  for (k in c("log", "numeric")) { cfg <- z$cfg; cfg$stage2_gradient <- k; one <- .dl_est(cfg, z$dt, 1L); two <- .dl_est(cfg, z$dt, 2L); expect_gt(nrow(one$t), 150L); expect_identical(two$t, one$t); expect_false(any(grepl("checkpoint", two$files))); expect_true(any(grepl("5 products in 1 batches", two$out, fixed = TRUE))) }
  gt <- one$t[, .(importer, exporter, good, gamma)]; a <- sigma_update_import(cfg, z$dt, gt, ncores = 1L, method = "closed"); b <- sigma_update_import(cfg, z$dt, gt, ncores = 2L, method = "closed"); expect_gt(nrow(a), 30L); expect_identical(b, a)
})

test_that("the PSOCK branch gives the same table and profile, and sends its functions without the panel", {
  for (p in c("data.table", "Rcpp", "parallel")) skip_if_not_installed(p); .dl_lib(); z <- .dl_panel(); cfg <- z$cfg; cfg$stage2_gradient <- "log"; est <- estimate_all_fixed_sigma; upd <- sigma_update_import
  if (.Platform$OS.type != "windows") { sw <- function(f) { e <- new.env(parent = environment(f)); e$.Platform <- utils::modifyList(.Platform, list(OS.type = "windows")); environment(f) <- e; f }; est <- sw(est); upd <- sw(upd) }
  sent <- new.env(); e <- new.env(parent = environment(est)); e$clusterApplyLB <- function(cl, x, fun, ...) { sent$fun <- fun; sent$x <- x; parallel::clusterApplyLB(cl, x, fun, ...) }; environment(est) <- e; one <- .dl_est(cfg, z$dt, 1L); two <- .dl_est(cfg, z$dt, 2L, est); expect_identical(two$t, one$t); expect_false(any(grepl("checkpoint", two$files)))
  expect_identical(environment(sent$fun), globalenv()); n <- z$dt[, .N, by = good]; expect_identical(sent$x, n[order(-N, good)]$good); gt <- one$t[, .(importer, exporter, good, gamma)]; expect_identical(upd(cfg, z$dt, gt, ncores = 2L, method = "closed"), sigma_update_import(cfg, z$dt, gt, ncores = 1L, method = "closed"))
})

test_that("a checkpoint counted in other batches is refused, and a pass in one batch does not use one", {
  skip_on_os("windows"); for (p in c("data.table", "Rcpp", "parallel")) skip_if_not_installed(p); skip_if(parallel::detectCores() < 2L, "one core"); .dl_lib(); z <- .dl_panel(); td <- tempfile("te_dlc_"); dir.create(td); old <- setwd(td); on.exit({ setwd(old); unlink(td, recursive = TRUE) }, add = TRUE)
  cfg <- z$cfg; f <- paste0(run_record_base(cfg), "_fs_checkpoint.rds"); plant <- function(size) { st <- list(config = .fs_cfg_stamp(cfg, z$dt), batch_size = size); saveRDS(list(results = list(NULL), next_batch = 2L, cfg_stamp = st), f) }; go <- function() utils::capture.output(suppressMessages(r <<- estimate_all_fixed_sigma(cfg, ncores = 2L, prepared_dt = z$dt))); r <- NULL
  cfg$stage2_gradient <- "numeric"; plant(10); expect_error(go(), "different estimation config"); cfg$stage2_gradient <- "log"; plant(5); out <- go(); expect_true(any(grepl("this pass starts afresh", out, fixed = TRUE))); expect_identical(data.table::uniqueN(data.table::as.data.table(if (is.data.frame(r)) r else r$results)$good), 5L); expect_false(file.exists(f))
})

test_that("a product that fails on a worker stops the run", {
  skip_on_os("windows"); for (p in c("data.table", "Rcpp", "parallel")) skip_if_not_installed(p); skip_if(parallel::detectCores() < 2L, "one core"); .dl_lib(); z <- .dl_panel(); bad <- unique(z$dt$good)[3]; est <- estimate_all_fixed_sigma; e <- new.env(parent = environment(est)); e$estimate_product_fixed_sigma <- function(g, d, cfg) if (g == bad) stop("broken product") else estimate_product_fixed_sigma(g, d, cfg); environment(est) <- e
  cfg <- z$cfg; cfg$stage2_gradient <- "log"; expect_error(suppressWarnings(.dl_est(cfg, z$dt, 2L, est)), "broken product")
})
