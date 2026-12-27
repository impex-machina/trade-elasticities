# ============================================================================
# test-sigma-track-0177.R
#
# (patch 0177) Sigma on its own track: a sigma solved from moments without
# one-off quantity error beside the published gammas.
#   1. apply_sigma_track(): every cell takes the sigma run's value, the level
#      where that run has none; gammas and everything else untouched; the
#      tariffs recomputed; another shrinkage weight on request;
#   2. --stage2-sigma-only: the runner stops at the profile, and the profile is
#      the one a full run makes;
#   3. scripts/apply_sigma_track.R on the two runs;
#   4. analysis/sigma_update_window_census.R reads a run that stopped at sigma;
#   5. validation/known_truth_sigma_track.R: worlds, scores and the reading;
#   6. the methodology note quotes the record.
# ============================================================================

.st_root <- function() dirname(locate_source_dir())
.st_run <- function(args, wd) { old <- setwd(wd); on.exit(setwd(old), add = TRUE); out <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), args, stdout = TRUE, stderr = TRUE)); list(out = paste(out, collapse = "\n"), status = if (is.null(attr(out, "status"))) 0L else attr(out, "status")) }
.st_env <- function() { skip_if_not_installed("data.table"); e <- new.env(); for (f in c("R/utils_general.R", "R/sigma_update.R")) sys.source(file.path(.st_root(), f), envir = e); e$.datatable.aware <- TRUE; e }
.st_table <- function() {
  t <- data.table::CJ(importer = c("4", "8"), good = c("0101", "8703"), exporter = as.character(1:4)); n <- nrow(t); set.seed(3)
  t[, `:=`(gamma = exp(rnorm(n, -0.3, 0.6)), gamma_se = 0.1, tier = rep(c(0L, 1L, 2L, 3L), 4), convergence = rep(c(0L, 0L, 0L, -1L), 4), avg_trade = runif(n, 1, 9), total_trade = runif(n, 10, 90), sigma_stage1 = 2.4, trim_reason = NA_character_, opt_tariff = NA_real_, opt_tariff_all = NA_real_, opt_tariff_total = NA_real_)]
  cells <- unique(t[, .(importer, good)])[, `:=`(sigma = c(2.6, 2.7, 2.678, 2.678), sigma_update = c(2.3, 2.9, NA, NA), sigma_source = c("updated_import_shrunk", "updated_import_shrunk", "updated_level", "fallback_no_estimate"))]
  merge(t, cells, by = c("importer", "good"), sort = FALSE)[]
}

test_that("apply_sigma_track(): the sigma run's sigma cell by cell, the level elsewhere, the tariffs at it, and nothing else", {
  e <- .st_env(); t <- .st_table(); e$recompute_opt_tariff(t); before <- data.table::copy(t)
  L <- mean(log(c(3.2, 5) - 1)); b <- 0.255; sh <- function(s) 1 + exp(L + b * (log(s - 1) - L)); lev <- 1 + exp(L)
  # three cells profiled (one at the cap), the fourth not reached; importer and good as fread() would leave them
  prof <- data.table::data.table(importer = c(4L, 4L, 8L), good = c("101", "8703", "101"), sigma = c(3.2, 50, 5), status = c("ok", "ceiling", "ok"), sigma_shrunk = c(sh(3.2), lev, sh(5)))
  r <- e$apply_sigma_track(t, prof); x <- r$table; cell <- function(i, g) unique(x[importer == i & good == g, .(sigma, sigma_update, sigma_source, sigma_used_for_gamma)])
  expect_identical(t, before)                                                                                   # the input is not touched
  expect_equal(cell("4", "0101")$sigma, sh(3.2)); expect_equal(cell("4", "0101")$sigma_update, 3.2); expect_identical(cell("4", "0101")$sigma_source, "updated_import_shrunk"); expect_equal(cell("4", "0101")$sigma_used_for_gamma, 2.6)
  expect_equal(cell("4", "8703")$sigma, lev); expect_true(is.na(cell("4", "8703")$sigma_update)); expect_identical(cell("4", "8703")$sigma_source, "updated_level")
  expect_identical(cell("8", "0101")$sigma_source, "updated_import_shrunk")                                     # a cell the first run could not update
  expect_equal(cell("8", "8703")$sigma, lev); expect_identical(cell("8", "8703")$sigma_source, "fallback_no_estimate")   # not reached: the level under its own label
  expect_equal(r$level, lev); expect_equal(r$b_full, b, tolerance = 1e-12)
  same <- setdiff(names(t), c("sigma", "sigma_update", "sigma_source", "opt_tariff", "opt_tariff_all", "opt_tariff_total")); expect_identical(x[, ..same], t[, ..same]); expect_identical(setdiff(names(x), names(t)), "sigma_used_for_gamma")
  y <- x[importer == "4" & good == "0101"]; expect_equal(y$opt_tariff[1], e$optimal_tariff(y$gamma[1:3], sh(3.2), y$avg_trade[1:3])); expect_equal(y$opt_tariff_all[1], e$optimal_tariff(y$gamma, sh(3.2), y$avg_trade)); expect_equal(y$opt_tariff_total[1], e$optimal_tariff(y$gamma[1:3], sh(3.2), y$total_trade[1:3]))
  z <- e$apply_sigma_track(t, prof, shrink_b = 0); expect_equal(unique(z$table$sigma), lev)                     # B = 0: the level everywhere
  z <- e$apply_sigma_track(t, prof, shrink_b = 0.1); expect_equal(z$b_full, 0.2 / 1.1); expect_equal(unique(z$table[importer == "8" & good == "0101"]$sigma), 1 + exp(L + 0.2 / 1.1 * (log(4) - L)))
  expect_error(e$apply_sigma_track(t, prof[, !"status"]), "missing columns: status"); expect_error(e$apply_sigma_track(t, rbind(prof, prof[1])), "more than one row"); expect_error(e$apply_sigma_track(t, data.table::copy(prof)[, status := "ceiling"]), "updated no cell")
  expect_error(e$apply_sigma_track(t, data.table::copy(prof)[status != "ok", sigma_shrunk := NA_real_]), "pass --shrink")
})

test_that("a run stops at its sigma with the full run's profile, and the script sets it beside other gammas", {
  skip_if(nzchar(Sys.getenv("TE_SKIP_E2E")), "TE_SKIP_E2E is set"); for (p in c("data.table", "optparse", "Rcpp")) skip_if_not_installed(p)
  root <- .st_root(); td <- normalizePath(tempfile("te_st_"), winslash = "/", mustWork = FALSE); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  e0 <- new.env(); sys.source(file.path(.st_root(), "R/parse_cli.R"), envir = e0); expect_false(e0$parse_cli(args = c("--data", td, "--out-dir", td))$stage2_sigma_only)
  expect_error(e0$parse_cli(args = c("--data", td, "--out-dir", td, "--stage2-sigma-only", "--stage2-sigma-update", "off")), "needs --stage2-sigma-update import")
  sb <- new.env(); sys.source(file.path(root, "validation/synthetic_baci.R"), envir = sb); baci <- file.path(td, "BACI_HS92_V202601")
  sb$make_synthetic_baci_dir(baci, n_goods = 3L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 124L, 410L, 528L, 724L), years = 1995:2014, seed = 20261015L)
  P <- "baci_hs92_v202601_elast_country_hs4"; run <- function(d, ...) { dir.create(file.path(td, d), showWarnings = FALSE); r <- .st_run(c(shQuote(file.path(root, "scripts/run_estimation.R")), "--data", shQuote(baci), "--out-dir", shQuote(file.path(td, d)), "--ncores", "1", "--defaults-of", "v0.15.0", "--stage2-gamma-v-passes", "1", "--stage2-gamma-v-refresh", "0", ...), td); expect_equal(r$status, 0L, info = r$out); r }
  full <- run("full", "--stage2-moment-window", "3"); only <- run("only", "--stage2-moment-window", "3", "--stage2-sigma-only"); pub <- run("pub")
  f <- function(d, s) file.path(td, d, paste0(P, s)); rd <- function(d) paste(readLines(f(d, "_sigma_update_pass1.csv")), collapse = "\n")
  expect_match(only$out, "SIGMA ONLY: PIPELINE EXITING", fixed = TRUE); expect_false(file.exists(f("only", "_fixed_sigma.rds"))); expect_identical(rd("only"), rd("full"))
  lg <- data.table::fread(f("only", "_sigma_update_passes.csv")); lf <- data.table::fread(f("full", "_sigma_update_passes.csv")); expect_identical(lg$moment_window, 3L); expect_identical(lg$gamma_v_passes, 1L); expect_equal(lg$level_sigma, lf$level_sigma, tolerance = 1e-12); expect_equal(lg$cells_updated, lf$cells_updated)
  # the script
  sc <- function(...) .st_run(c(shQuote(file.path(root, "scripts/apply_sigma_track.R")), ...), td); o <- file.path(td, "track.rds")
  r <- sc("--table", shQuote(file.path(td, "pub")), "--sigma", shQuote(file.path(td, "only")), "--out", shQuote(o), "--md", shQuote(file.path(td, "track.md"))); expect_equal(r$status, 0L, info = r$out)
  a <- data.table::as.data.table(readRDS(f("pub", "_fixed_sigma.rds"))); b <- data.table::as.data.table(readRDS(f("full", "_fixed_sigma.rds"))); x <- data.table::as.data.table(readRDS(o))
  expect_identical(x$gamma, a$gamma); expect_identical(x$sigma_used_for_gamma, a$sigma); cs <- function(t) unique(data.table::data.table(k = paste(t$importer, t$good), s = t$sigma)); m <- merge(cs(x), cs(b), by = "k"); expect_gt(nrow(m), 20L); expect_equal(m$s.x, m$s.y, tolerance = 1e-10)   # the full run's sigma
  expect_match(r$out, "The gammas do not change.", fixed = TRUE); expect_match(paste(readLines(file.path(td, "track.md"), warn = FALSE), collapse = "\n"), sprintf("Level %.3f, shrinkage weight 0.255 (the sigma run's own)", lg$level_sigma), fixed = TRUE)
  expect_match(sc("--table", shQuote(o), "--sigma", shQuote(file.path(td, "only")), "--out", shQuote(o))$out, "--out is the input table"); one <- data.table::fread(f("only", "_sigma_update_pass1.csv")); dir.create(file.path(td, "one")); data.table::fwrite(one[good == one$good[1]], f("one", "_sigma_update_pass1.csv"))
  expect_match(sc("--table", shQuote(file.path(td, "pub")), "--sigma", shQuote(file.path(td, "one")), "--out", shQuote(o))$out, "pass --common-goods"); r1 <- sc("--table", shQuote(file.path(td, "pub")), "--sigma", shQuote(file.path(td, "one")), "--out", shQuote(o), "--common-goods"); expect_equal(r1$status, 0L, info = r1$out); expect_identical(data.table::uniqueN(readRDS(o)$good), 1L)
  # the window census reads runs that stopped at sigma as it reads full ones
  cen <- function(x) .st_run(c(shQuote(file.path(root, "analysis/sigma_update_window_census.R")), "--early", shQuote(file.path(td, x)), "--late", shQuote(file.path(td, x))), root); u <- cen("only"); v <- cen("full"); g <- function(z) regmatches(z$out, regexpr("cells updated in both windows: [0-9]+ \\| global medians [0-9.]+ / [0-9.]+", z$out)); expect_length(g(u), 1L); expect_identical(g(u), g(v))
})

test_that("known_truth_sigma_track.R: worlds by name, the scores and the reading", {
  skip_if_not_installed("data.table"); skip_if_not_installed("jsonlite"); h <- new.env(); sys.source(file.path(.st_root(), "validation/known_truth_sigma_track.R"), envir = h)
  k <- h$kst_world("s20261018_c45_baci"); expect_identical(k$error, "BACI's kind"); expect_true(k$products); expect_false(k$read); expect_identical(h$kst_world("s20261018_c45_none")$error, "none"); expect_null(h$kst_world("runs"))
  k <- h$kst_world("w20261016_x3_n0.1_gaps"); expect_identical(k$error, "normal, 0.1 x scale 3, gaps"); expect_true(k$read); expect_identical(k$seed, 20261016L); expect_false(h$kst_world("w20261016_x3_n0")$read); g <- h$kst_world("w20261017_x3_n0.2_good_importer"); expect_true(g$products && !g$read)
  w <- function(n, ds, dt, dr) data.table::data.table(read = TRUE, sigma_error_published = 0.5, sigma_error_track = 0.5 + ds, tariff_error_published = 0.8, tariff_error_track = 0.8 + dt, product_r_published = 0.7, product_r_track = 0.7 + dr)[rep(1L, n)]
  expect_identical(h$kst_reading(w(10, -0.1, 0, 0))$reading, "CONFIRMED"); expect_identical(h$kst_reading(w(9, -0.1, 0, 0))$reading, "NOT READ"); expect_identical(h$kst_reading(rbind(w(8, -0.1, 0, 0), w(2, 0.1, 0, 0)))$reading, "NOT CONFIRMED")
  expect_identical(h$kst_reading(rbind(w(9, -0.1, 0, 0), w(1, -0.1, 0.05, 0)))$reading, "NOT CONFIRMED"); expect_identical(h$kst_reading(w(10, -0.1, 0, -0.02))$reading, "NOT CONFIRMED")
  tab <- data.table::data.table(importer = rep(c("4", "8"), each = 2), good = "0101", exporter = c("1", "2", "1", "2"), tier = 1L, convergence = 0L, gamma = 1, sigma = rep(c(3, 5), each = 2), avg_trade = 1, opt_tariff = rep(c(0.5, 0.25), each = 2))
  tr <- list(gamma = tab[, .(importer, exporter, good, gamma_true = 1)], sigma = unique(tab[, .(importer, good)])[, sigma_true := 3]); s <- h$kst_score(tab, tr, function(...) NULL, function(...) list(tariff_r = 0.5, tariff_level = 0.1, gamma_r = 0.4), function(g, s, w) 0.25)
  expect_equal(s$sigma_error, log(2) / 2); expect_equal(s$tariff_error, log(2) / 2); expect_equal(s$product_r, 0.5)
})

test_that("the methodology note quotes the record's numbers", {
  skip_if_not_installed("jsonlite"); root <- .st_root(); d <- jsonlite::fromJSON(file.path(root, "results/known_truth_sigma_track.json")); expect_identical(d$reading$reading, "CONFIRMED"); expect_true(all(d$one_pass$ok))
  s <- paste(readLines(file.path(root, "docs/methodology/stage2_country.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n"); s <- substring(s, regexpr("## Sigma on its own track", s, fixed = TRUE)); b <- d$worlds[d$worlds$error == "BACI's kind", ]; f <- function(x, k) formatC(mean(x), digits = k, format = "f")
  expect_match(s, sprintf("| error of σ − 1 | %s | %s | %s |", f(b$sigma_error_published, 2), f(b$sigma_error_flag, 2), f(b$sigma_error_track, 2)), fixed = TRUE)
  expect_match(s, sprintf("| products' r of `opt_tariff` with the truth | %s | %s | %s |", f(b$product_r_published, 2), f(b$product_r_flag, 2), f(b$product_r_track, 2)), fixed = TRUE)
})
