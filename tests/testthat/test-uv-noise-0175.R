# ============================================================================
# test-uv-noise-0175.R  (patch 0175)
#
# One-off error in quantities, at known truth and on BACI:
#   1. validation/synthetic_baci.R's uv_noise: only quantities change, the
#      world, its random stream and its missing rows do not, and two noise
#      levels are the same draws, scaled;
#   2. analysis/moment_window_census.R: the traces one-off error, temporary
#      prices and slow adjustment leave in unit values and trade values, the
#      reading built on them, the levels by threshold and the coverage;
#   3. validation/known_truth_uv_noise.R: the accuracy measures and the rule;
#   4. the runner and the census end to end on a small noisy world.
# The moment algebra and the flags are in test-moment-window-0175.R.
# ============================================================================

.un_root <- function() dirname(locate_source_dir())
.un_env <- function(...) { e <- new.env(); for (f in c(...)) sys.source(file.path(.un_root(), f), envir = e); e }

test_that("uv_noise changes quantities only, and leaves the noise-free world and the random stream alone", {
  skip_if_not_installed("data.table"); b <- .un_env("validation/synthetic_baci.R")
  rd <- function(d) data.table::rbindlist(lapply(sort(list.files(d, full.names = TRUE)), data.table::fread, colClasses = list(character = "k")))
  mk <- function(...) { d <- tempfile("un_"); tr <- b$make_synthetic_baci_dir(d, n_goods = 4L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 380L), years = 2000:2011, seed = 7L, ...)
                        list(x = rd(d), tr = tr, seed = get(".Random.seed", envir = globalenv()), files = unname(tools::md5sum(sort(list.files(d, full.names = TRUE))))) }
  w0 <- mk(); z <- mk(uv_noise = 0); w1 <- mk(uv_noise = 0.1); w2 <- mk(uv_noise = 0.2)
  expect_identical(z$files, w0$files); expect_identical(w0$tr$meta$uv_noise, 0); expect_identical(w1$tr$meta$uv_noise, 0.1)
  expect_identical(w1$seed, w0$seed)
  k <- c("t", "i", "j", "k", "v")
  expect_identical(w1$x[, k, with = FALSE], w0$x[, k, with = FALSE]); expect_identical(is.na(w1$x$q), is.na(w0$x$q))
  expect_identical(w1$tr$sigma, w0$tr$sigma); expect_identical(w1$tr$gamma, w0$tr$gamma)
  big <- which(w0$x$q > 1)                                              # quantities are written to three decimals
  e1 <- log(w1$x$q / w0$x$q)[big]; e2 <- log(w2$x$q / w0$x$q)[big]
  expect_equal(sd(e1), 0.1, tolerance = 0.05); expect_lt(abs(mean(e1)), 0.01); expect_equal(e2, 2 * e1, tolerance = 0.01)
  expect_error(mk(uv_noise = -0.1), "uv_noise")
})

test_that("unit_value_error(): one-off error, temporary prices and slow adjustment leave different traces", {
  skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); m <- .un_env("analysis/moment_window_census.R")
  panel <- function(kind, sig = 3) { set.seed(11); d <- CJ(importer = 1:250, exporter = 1:8, year = 2000L + 1:25); d[, good := "0101"]
    d[, `:=`(lasting = cumsum(rnorm(.N, 0, 0.35)), brief = rnorm(.N, 0, 0.2), dem = cumsum(rnorm(.N, 0, 0.3))), by = .(importer, exporter)]
    d[, `:=`(lp = lasting + switch(kind, none = 0, brief), lv = dem + (1 - sig) * switch(kind, price = lasting + brief, slow = 0.6 * lasting + 0.4 * shift(lasting, fill = lasting[1L]), lasting)), by = .(importer, exporter)]
    d[, .(importer, exporter, good, year, cusval = exp(lv + 8), quantity = exp(lv + 8 - lp))] }
  one <- function(kind) { e <- m$unit_value_error(panel(kind)); c(as.list(e[pairs == "all"]), reading = m$unit_value_error_reading(e, 3)$reading) }
  r1 <- -0.2^2 / (0.35^2 + 2 * 0.2^2)
  n <- one("none"); expect_lt(max(abs(unlist(n[c("r1", "r2", "r3", "value_year_before", "value_year_after")]))), 0.03); expect_identical(n$reading, "NOT ONE-OFF")
  e <- one("error"); expect_equal(e$r1, r1, tolerance = 0.05); expect_lt(max(abs(unlist(e[c("r2", "r3", "value_year_before", "value_year_after")]))), 0.03)
  expect_equal(e$error_share, -2 * e$r1); expect_identical(e$reading, "ONE-OFF")
  p <- one("price"); expect_equal(p$r1, r1, tolerance = 0.05); expect_equal(c(p$value_year_before, p$value_year_after), rep(-2 * r1, 2), tolerance = 0.08); expect_identical(p$reading, "NOT ONE-OFF")
  s <- one("slow"); expect_lt(abs(s$value_year_before), 0.03); expect_lt(s$value_year_after, -0.4); expect_identical(s$reading, "NOT ONE-OFF")
  # error that lasts fails on its second autocorrelation
  lasting_error <- data.table(pairs = "all", r1 = -0.2, r2 = -0.06, r3 = -0.02, value_year_before = 0, value_year_after = 0)
  expect_identical(m$unit_value_error_reading(lasting_error, 3)$reading, "NOT ONE-OFF")
  # a missing year is not bridged, a change at or above the trim is left out, thin importer-good-years are left out
  x <- CJ(exporter = 1:4, year = c(2000:2003, 2005:2008))[, `:=`(importer = 1L, good = "0101", cusval = 1, quantity = exp(-0.1 * exporter * (year - 2000)))]
  x[exporter == 4L & year == 2008L, quantity := quantity * exp(5)]
  expect_equal(m$unit_value_error(x, min_exporters = 1L)$changes[1], 4L * 6L - 1L); expect_equal(m$unit_value_error(x)$changes[1], 4L * 5L)
})

test_that("the census: levels by threshold, and coverage", {
  skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table))
  m <- .un_env("R/utils_general.R", "R/iteration_helpers.R", "analysis/moment_window_census.R"); s <- .un_env("analysis/sigma_update_sensitivity_census.R")
  set.seed(2); base <- rnorm(200, 0.5, 0.3); step <- c(`1.5` = 0.5, `2` = 0.2, `3` = -0.5, off = -0.6)
  g <- rbindlist(lapply(c(1L, 3L), function(w) rbindlist(lapply(names(step), function(t) data.table(importer = as.character(1:200), good = "0101", status = "ok", window = w, threshold = t,
         sigma = 1 + exp(base + (w == 3L) * 0.6 + step[[t]] * (if (w == 1L) 0.4 else 0.1)))))))
  r <- m$moment_window_levels(g, s$trim_grid_reading)
  expect_equal(c(r$gap_annual, r$gap_three_year), c(0.4, 0.1), tolerance = 1e-8); expect_equal(r$at_2$level_shift, 0.6 + 0.2 * (0.1 - 0.4), tolerance = 1e-8); expect_equal(r$at_2$cells, 200L)
  expect_true(is.na(m$moment_window_levels(g[threshold != "3"], s$trim_grid_reading)$gap_annual))
  # coverage: exporter 11 shares four window years with reference 10, exporter 12 only two; 13 was imputed already
  dt <- data.table(importer = "1", good = "0101", exporter = rep(c("10", "11", "12", "13"), c(6L, 5L, 4L, 6L)), t = c(1:6, 2:6, 3:6, 1:6))
  dt[, lp_win := 0.1]; dt[exporter == "11" & t == 6L, lp_win := NA_real_]; dt[exporter == "12" & t < 5L, lp_win := NA_real_]
  tab <- data.table(importer = "1", good = "0101", exporter = c("10", "11", "12", "13"), ref_exporter = "10", tier = c(0L, 1L, 2L, 3L), convergence = c(0L, 0L, 0L, -1L), total_trade = c(50, 96, 4, 7))
  k <- m$moment_window_coverage(dt, tab)
  expect_equal(c(k$rows, k$rows_kept), c(2L, 1L)); expect_equal(k$share_trade, 0.96); expect_identical(k$reading, "KEPT")
  tab[exporter == "12", total_trade := 40]; expect_identical(m$moment_window_coverage(dt, tab)$reading, "LOST")
})

test_that("the known-truth harness: accuracy, the rule of its header, the report", {
  skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table))
  u <- .un_env("R/utils_general.R", "R/iteration_helpers.R", "validation/known_truth_uv_noise.R")
  tr <- list(sigma = data.table(importer = 1:2, good = "0101", sigma_true = c(3, 4)),
             gamma = data.table(importer = c(1L, 1L, 2L, 2L), exporter = c(5L, 6L, 5L, 6L), good = "0101", gamma_true = c(0.5, 1, 0.7, 0.9)))
  tab <- merge(tr$gamma, tr$sigma, by = c("importer", "good"))[, .(importer, exporter, good, gamma = gamma_true * exp(0.2), sigma = 1 + (sigma_true - 1) * exp(-0.3),
           sigma_update = 1 + (sigma_true - 1) * exp(-0.5), tier = c(0L, 1L, 0L, 1L), convergence = 0L, avg_trade = 10, trim_reason = NA_character_)]
  tab[, opt_tariff := 2 * u$optimal_tariff(gamma * exp(-0.2), 1 + (sigma[1] - 1) * exp(0.3), avg_trade), by = importer]
  a <- u$ktn_accuracy(tab, tr, u$optimal_tariff, u$is_estimated_row)
  expect_equal(unlist(a[c("sigma_bias", "sigma_error", "update_bias", "gamma_bias", "tariff_bias")], use.names = FALSE), c(-0.3, 0.3, -0.5, 0.2, log(2)), tolerance = 1e-10)
  g <- CJ(seed = 1:2, scale = c(1, 3), noise = c(0, 0.1, 0.2)); g[, id := .I]
  runs <- function(ds, dt, ds0 = 0, dt0 = 0) rbind(copy(g)[, `:=`(arm = "shipped", sigma_error = 0.4, tariff_error = 0.8)],
                                                  copy(g)[, `:=`(arm = "window", sigma_error = 0.4 + ifelse(noise > 0, ds, ds0), tariff_error = 0.8 + ifelse(noise > 0, dt, dt0))])
  v <- function(...) { r <- u$ktn_rule(runs(...)); c(r$verdict, r$K1$holds, r$K2$holds, r$K3$holds) }
  expect_identical(v(-0.1, -0.1), c("PASSES", "TRUE", "TRUE", "TRUE"))
  expect_identical(v(0.1, -0.1), c("DOES NOT PASS", "FALSE", "TRUE", "TRUE"))
  expect_identical(v(-0.1, -0.02), c("DOES NOT PASS", "TRUE", "FALSE", "TRUE"))
  expect_identical(v(-0.1, -0.1, ds0 = 0.06), c("DOES NOT PASS", "TRUE", "TRUE", "FALSE")); expect_identical(v(-0.1, -0.1, dt0 = 0.06)[4], "FALSE")
  one <- runs(-0.1, -0.1); one[arm == "window" & noise == 0.1 & seed == 1 & scale == 1, sigma_error := 0.5]; expect_true(u$ktn_rule(one)$K1$holds)    # 7 of 8
  one[arm == "window" & noise == 0.2 & seed == 1 & scale == 1, sigma_error := 0.5]; expect_false(u$ktn_rule(one)$K1$holds)                            # 6 of 8
  bad <- runs(-0.2, -0.2); bad[arm == "window" & noise == 0.1 & seed == 2 & scale == 3, tariff_error := 0.95]; expect_false(u$ktn_rule(bad)$K2$holds)  # one world much worse
  expect_identical(u$ktn_rule(runs(-0.1, -0.1)[noise > 0])$verdict, "not measured")
  # the report prints every world and arm
  full <- runs(-0.1, -0.1)[, `:=`(sigma_bias = -0.3, update_bias = -0.4, update_error = 0.4, gamma_bias = 0.1, gamma_error = 0.6, tariff_bias = 0.5, within_r = 0.1, between_good_gamma_r = 0.8,
                                  between_good_tariff_r = 0.7, sigma_median = 2.5, gamma_median = 0.8, gamma_true_median = 0.7, rows_estimated = 100L)]
  w <- unique(full[, .(seed, scale, noise)])[, r1 := -0.2]
  mt <- list(goods = 12L, seeds = 1:2, git_rev = "x", timestamp = "t", structure = "none")
  md <- u$ktn_md(list(runs = full, worlds = w), u$ktn_rule(full), NULL, mt)
  expect_equal(sum(grepl("^\\| [12] \\| [13] \\| [0-9.]+ \\| -0.20 \\|", md)), 24L); expect_true(any(grepl("`window` PASSES", md, fixed = TRUE))); expect_false(any(grepl("NA", md, fixed = TRUE)))
  mt$structure <- "good"; ms <- u$ktn_md(list(runs = full, worlds = w), NULL, NULL, mt)
  expect_false(any(grepl("## The rule", ms, fixed = TRUE))); expect_true(any(grepl("between-good r, gamma", ms, fixed = TRUE)))
})

test_that("runner and census end to end on a small noisy world", {
  skip_if(nzchar(Sys.getenv("TE_SKIP_E2E")), "TE_SKIP_E2E is set")
  for (p in c("data.table", "optparse", "Rcpp", "jsonlite")) skip_if_not_installed(p)
  root <- .un_root(); td <- normalizePath(tempfile("te_un_"), winslash = "/", mustWork = FALSE); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  b <- .un_env("validation/synthetic_baci.R"); baci <- file.path(td, "BACI_HS92_V202601"); pre <- "baci_hs92_v202601_elast_country_hs4"
  b$make_synthetic_baci_dir(baci, n_goods = 3L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 124L, 410L, 528L, 724L), years = 1995:2019, seed = 20261015L, shock_scale = 3, uv_noise = 0.4)
  rs <- function(script, ...) { old <- setwd(td); on.exit(setwd(old), add = TRUE)
    o <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), c(shQuote(file.path(root, script)), ...), stdout = TRUE, stderr = TRUE))
    list(out = paste(o, collapse = "\n"), status = if (is.null(attr(o, "status"))) 0L else attr(o, "status"), tail = paste(utils::tail(o, 20), collapse = "\n")) }
  o <- file.path(td, "w"); run <- function(...) rs("scripts/run_estimation.R", "--data", shQuote(baci), "--out-dir", shQuote(o), "--ncores", "1", "--defaults-of", "v0.15.0", "--stage2-gamma-v-passes", "2", "--stage2-gamma-v-refresh", "1", ...)
  r <- run("--stage2-moment-window", "3"); expect_equal(r$status, 0L, info = r$tail)
  expect_match(r$out, "Moment window:    Stage 1 1 | Stage 2 and the sigma update 3", fixed = TRUE)
  expect_match(r$out, "Stage-2 moment window 3: [0-9,]+ of [0-9,]+ differenced observations carry a three-year change")
  expect_false(grepl("NOTE: this Stage-1 table", r$out, fixed = TRUE))
  s1 <- readRDS(file.path(o, paste0(pre, "_feenstra_sigma.rds"))); expect_false("stage1_moment_window" %in% names(s1))
  tab <- data.table::as.data.table(readRDS(file.path(o, paste0(pre, "_fixed_sigma.rds"))))
  expect_gt(nrow(tab), 100L); expect_true(all(is.finite(tab$gamma) & tab$gamma > 0)); expect_gt(sum(tab$tier < 3L), 100L)
  # Stage 1 on its own flag: another table, marked; a later run that asks for annual products says what it loaded
  s <- run("--stage", "1", "--stage1-moment-window", "3"); expect_equal(s$status, 0L, info = s$tail)
  s3 <- readRDS(file.path(o, paste0(pre, "_feenstra_sigma.rds"))); expect_true(all(s3$stage1_moment_window == 3L)); expect_false(isTRUE(all.equal(s1$sigma, s3$sigma)))
  n <- run("--stage", "2a", "--t-parity", "odd", "--stage2-moment-window", "3"); expect_equal(n$status, 0L, info = n$tail)
  expect_match(n$out, "NOTE: this Stage-1 table was built with --stage1-moment-window 3, not 1", fixed = TRUE)
  expect_match(n$out, "the two halves share data", fixed = TRUE)
  # the census on the run's own table
  md <- file.path(td, "census.md"); js <- file.path(td, "census.json")
  c1 <- rs("analysis/moment_window_census.R", "--data", shQuote(baci), "--raw-cache", shQuote(file.path(o, paste0(pre, "_raw_cache.rds"))), "--table", shQuote(file.path(o, paste0(pre, "_fixed_sigma.rds"))),
           "--product-sample", "1", "--md", shQuote(md), "--json", shQuote(js))
  expect_equal(c1$status, 0L, info = c1$tail); expect_match(c1$out, "error: ONE-OFF", fixed = TRUE)
  j <- jsonlite::fromJSON(js); expect_lt(j$error$r1, -0.15); expect_equal(nrow(j$error$by_size), 4L); expect_gt(j$coverage$rows, 100); expect_gt(j$levels$at_2$level_shift, 0)
  expect_true(any(grepl("## 3. Coverage", readLines(md), fixed = TRUE)))
})
