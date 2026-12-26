# ============================================================================
# test-uv-error-0176.R  (patch 0176)
#
# Error in unit values of BACI's kind, and panels with gaps:
#   1. validation/synthetic_baci.R: a goods list of one's own, and
#      add_one_off_error(): quantities only, one draw per pair and year, large
#      in the stated share of the years, larger for pairs whose prices move
#      more;
#   2. validation/known_truth_product_ranking.R: product medians, the Stage-1
#      prior, the reading;
#   3. analysis/stage1_prior_census.R: the prior's cells, its reliability
#      between halves of the importers, the reading;
#   4. validation/known_truth_uv_noise.R --gap-share: which pairs are thinned,
#      the rows that lose their estimate, the rule;
#   5. analysis/sigma_update_window_census.R: a run as it ships and the same
#      run without shrinkage give the same census;
#   6. analysis/moment_window_census.R --by-trim: the table is
#      unit_value_error()'s, and recovers the lasting variance;
#   7. scripts/build_readme.R: beside what products recover at known truth, the
#      README and the record say what error of this kind leaves of it, and the
#      sigma row which way the published level is off; the card's corrections.
# ============================================================================

.ue_root <- function() dirname(locate_source_dir())
.ue_env <- function(...) { e <- new.env(); for (f in c(...)) sys.source(file.path(.ue_root(), f), envir = e); e }
.ue_c7 <- c(842L, 276L, 392L, 156L, 251L, 826L, 380L)
.ue_read <- function(d) data.table::rbindlist(lapply(sort(list.files(d, full.names = TRUE)), data.table::fread, colClasses = list(character = "k")))

test_that("add_one_off_error(): quantities only, one draw per pair and year, large in the stated share of years, growing with the pair", {
  skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); b <- .ue_env("validation/synthetic_baci.R")
  w <- tempfile("ue_"); tr <- b$make_synthetic_baci_dir(w, n_goods = 2L, countries = .ue_c7, years = 1995:2024, seed = 7L, shock_scale = 3)
  mk <- function(...) { d <- tempfile("ue_"); p <- b$add_one_off_error(w, d, 5L, ...); list(d = d, p = p) }
  md5 <- function(d) unname(tools::md5sum(sort(list.files(d, full.names = TRUE)))); x0 <- .ue_read(w)
  a <- mk(); expect_identical(md5(mk()$d), md5(a$d)); expect_identical(basename(sort(list.files(a$d))), basename(sort(list.files(w))))
  none <- merge(x0, .ue_read(mk(c0 = 0)$d), by = c("t", "i", "j", "k"), suffixes = c("0", "1")); expect_equal(none$q1, pmax(none$q0, 0.001)); expect_equal(nrow(none), nrow(x0))
  # power 1, no product or pair factor: the error's variance is c0 times the pair's own, a tenth of the years at 5 times the s.d.
  e <- mk(c0 = 0.5, power = 1, good_sd = 0, pair_sd = 0, share = 0.1, ratio = 5); x <- merge(x0, .ue_read(e$d), by = c("t", "i", "j", "k"), suffixes = c("0", "1"))
  expect_equal(nrow(x), nrow(x0)); expect_equal(x$v1, x$v0); expect_identical(is.na(x$q1), is.na(x$q0))
  x[, `:=`(e = log(q1 / q0), hs4 = substr(formatC(as.integer(k), width = 6, flag = "0"), 1, 4))]; x <- x[is.finite(e) & q0 > 5]
  two <- dcast(x[hs4 == "0101"], t + i + j ~ k, value.var = "e"); two <- two[complete.cases(two)]; expect_gt(nrow(two), 100L); expect_lt(max(abs(two[[4]] - two[[5]])), 0.01)
  y <- merge(unique(x[, .(hs4, i, j, t, e = round(e, 2))], by = c("hs4", "i", "j", "t")), e$p, by = c("hs4", "i", "j")); expect_equal(e$p$s, sqrt(0.5 * e$p$v))
  z <- y$e / y$s; expect_equal(sd(z), 1, tolerance = 0.12); small <- 1 / sqrt(0.9 + 0.1 * 25)
  expect_equal(mean(abs(z) > 3 * small), 0.9 * 2 * pnorm(-3) + 0.1 * 2 * pnorm(-3 / 5), tolerance = 0.25)   # a mixture, not one normal (0.0027 against ~0.06)
  expect_lt(abs(cor(y$e[-1], y$e[-nrow(y)])), 0.05)                              # new every year
  own <- data.table(hs4 = c("1111", "1111", "2222"), hs6 = c("111110", "111190", "222200"), uv_rel = c(1, 0.5, 1)); d <- tempfile("ue_")
  t2 <- b$make_synthetic_baci_dir(d, countries = .ue_c7, years = 2000:2008, seed = 7L, lines = own)
  expect_setequal(unique(.ue_read(d)$k), own$hs6); expect_identical(t2$meta$n_goods, 2L)
})

test_that("known_truth_product_ranking.R: product medians and the Stage-1 prior against the truth, and the reading", {
  skip_if_not_installed("data.table"); skip_if_not_installed("jsonlite"); suppressPackageStartupMessages(library(data.table)); k <- .ue_env("validation/known_truth_product_ranking.R")
  expect_equal(uniqueN(k$ktp_lines()$hs4), 36L); expect_equal(uniqueN(k$KTP_COUNTRIES), 45L); expect_identical(names(k$KTP_ARMS), c("shipped", "window", "window_both"))
  tab <- CJ(good = c("0101", "0202"), importer = 1:3, exporter = 11:14)[, `:=`(gamma = 1, sigma = 3, opt_tariff = 0.5, avg_trade = 10, tier = 1L, convergence = 0L, trim_reason = NA_character_)]
  tab[good == "0202", `:=`(gamma = 2, opt_tariff = 0.9)]; tab[exporter == 14L, `:=`(tier = 3L, convergence = -1L, gamma = 50)]; tab[importer == 3L & exporter == 13L, `:=`(trim_reason = "gamma_high", gamma = 99)]
  truth <- list(sigma = CJ(importer = 1:3, good = c("0101", "0202"))[, sigma_true := 3], gamma = copy(tab)[, .(importer, exporter, good, gamma_true = fifelse(good == "0101", 0.8, 1.6))])
  p <- k$ktp_products(tab, truth, function(g, s, w) weighted.mean(g, w) / s)
  expect_equal(p$gamma, c(1, 2)); expect_equal(p$rows, c(8L, 8L)); expect_equal(p$tariff, c(0.5, 0.9)); expect_equal(p$gamma_true, c(0.8, 1.6)); expect_equal(p$tariff_true, c(0.8, 1.6) / 3)
  set.seed(2); G <- 60L; t0 <- exp(rnorm(G)); g <- sprintf("%04d", seq_len(G)); mk <- function(sd) data.table(good = g, gamma = t0 * exp(rnorm(G, 0, sd)), tariff = t0 * exp(rnorm(G, 0, sd)), gamma_true = t0, tariff_true = t0)
  a <- list(mk(0.1), mk(0.1)); b <- list(mk(1.5), mk(1.5)); expect_identical(k$ktp_compare(b, a, 199L)$reading, "HELPS"); expect_identical(k$ktp_compare(a, b, 199L)$reading, "HURTS"); expect_identical(k$ktp_compare(a, a, 199L)$reading, "NO CLEAR DIFFERENCE")
  z <- k$ktp_compare(b, a, 19L); expect_equal(c(z$seeds, z$goods), c(2L, 2L * G)); expect_equal(z$gamma, mean(vapply(1:2, function(i) cor(log(a[[i]]$gamma), log(t0)) - cor(log(b[[i]]$gamma), log(t0)), 1)))   # the seeds' mean
  # the prior: capped, floored and adjust-5 omegas supply none
  s1 <- CJ(good = c("0101", "0202", "0303"), importer = 1:5)[, `:=`(sigma = 3, gamma = rep(c(0.5, 1, 2), each = 5L), convergence = 0L, adjust = 0L, omega_floored = FALSE, omega_capped = FALSE)]
  s1[importer == 1L, `:=`(gamma = 10, omega_capped = TRUE)]; s1[importer == 2L, `:=`(gamma = 1e-4, omega_floored = TRUE)]
  z <- k$ktp_prior(s1[, status := "ok"], list(gamma = data.table(good = rep(c("0101", "0202", "0303"), each = 2L), gamma_true = rep(c(1, 2, 4), each = 2L))), .ue_env("analysis/stage1_prior_census.R"), function(x, ...) list(clean = x))
  expect_equal(z$prior_r, 1); expect_equal(z$prior_level, log(0.5)); expect_equal(z$prior_cells, 3)
})

test_that("stage1_prior_census.R: the runner's cells, halves of the importers, Spearman-Brown, and the reading", {
  skip_if_not_installed("data.table"); skip_if_not_installed("jsonlite"); suppressPackageStartupMessages(library(data.table)); m <- .ue_env("analysis/stage1_prior_census.R")
  # the same filter as scripts/run_estimation.R's (its lines, read from the file)
  src <- readLines(file.path(.ue_root(), "scripts/run_estimation.R")); i <- grep("^feenstra_gamma_clean <- sigma_clean\\[", src)[1]; blk <- paste(src[i:(i + 3L)], collapse = " ")
  for (cond in c("adjust != 5L", "!(omega_floored %in% TRUE)", "!(omega_capped %in% TRUE)")) expect_true(grepl(cond, blk, fixed = TRUE))
  id <- function(x, ...) list(clean = x); G <- 150L; J <- 40L; good <- sprintf("%04d", 100L + seq_len(G)); set.seed(1); mu <- rnorm(G)
  tb <- function(sd, seed) { set.seed(seed); CJ(good = good, importer = seq_len(J))[, `:=`(sigma = 3, gamma = exp(mu[match(good, ..good)] + rnorm(.N, 0, sd)), convergence = 0L, status = "ok", adjust = 0L, omega_floored = FALSE, omega_capped = FALSE)] }
  z <- m$s1p_cells(tb(1, 2)[importer == 1L, omega_capped := TRUE][importer == 2L, adjust := 5L], id); expect_equal(z$cells[, .N, by = good]$N, rep(J - 2L, G)); expect_equal(c(z$ok, z$clean), c(G * J, G * J))
  # reliability: the prior is a median of J cells around the product's value, so noise of variance about (pi / 2) sd^2 / J
  a <- m$s1p_cells(tb(4, 10), id); b <- m$s1p_cells(tb(1.5, 20), id); want <- function(sd) { v <- pi / 2 * sd^2 / J; stats::var(mu) / (stats::var(mu) + v) }
  h <- m$s1p_halves(a$cells, good, as.character(seq_len(J)), 60L); expect_identical(dim(h$a), c(G, 60L)); ra <- m$s1p_reliability(h); expect_equal(ra$whole, 2 * ra$half / (1 + ra$half)); expect_equal(ra$whole, want(4), tolerance = 0.15)
  expect_equal(ra$half, mean(vapply(1:60, function(s) cor(h$a[, s], h$b[, s]), 1)))                                       # the weighted form with weights of one
  w <- c(2, 0, rep(1, G - 2L)); k <- rep(seq_len(G), w); expect_equal(m$s1p_reliability(h, matrix(w))$half, mean(vapply(1:60, function(s) cor(h$a[k, s], h$b[k, s]), 1)))   # and with a draw's counts
  hi <- m$s1p_halves(a$cells[!(good == "0101" & as.integer(importer) > 4L)], good, as.character(seq_len(J)), 20L); expect_true(anyNA(hi$a[1, ]) || anyNA(hi$b[1, ])); expect_true(is.finite(m$s1p_reliability(hi)$half))
  x <- m$s1p_compare(a, b, 10L, 60L, 299L); expect_identical(x$reading, "ADVANCES"); expect_equal(unname(x$reliability["arm"]), want(1.5), tolerance = 0.1); expect_equal(unname(x$reliability["base"]), ra$whole, tolerance = 0.03)   # other halves
  expect_identical(m$s1p_compare(b, a, 10L, 60L, 299L)$reading, "FALLS BACK"); same <- m$s1p_compare(b, b, 10L, 20L, 99L); expect_identical(same$reading, "NO CLEAR DIFFERENCE"); expect_equal(c(same$gain, same$ci, same$level_shift), rep(0, 4)); expect_equal(same$r_between, 1)
  expect_error(m$s1p_compare(a, b, 41L), "fewer than ten products")
  t <- m$s1p_md(x, list(base = a, arm = b), list(min_cells = 10L, splits = 60L, base = "s1.rds", label = "window", git_rev = "x", timestamp = "t")); expect_true(any(grepl("**`window` against the published Stage 1: ADVANCES.**", t, fixed = TRUE)))
})

test_that("--gap-share: the smallest exporters lose their four-year runs, and the rows that lose their estimate are read", {
  skip_if_not_installed("data.table"); skip_if_not_installed("jsonlite"); suppressPackageStartupMessages(library(data.table)); b <- .ue_env("validation/synthetic_baci.R"); k <- .ue_env("validation/known_truth_uv_noise.R")
  src <- tempfile("ue_"); dst <- tempfile("ue_"); b$make_synthetic_baci_dir(src, n_goods = 2L, countries = .ue_c7, years = 1995:2014, seed = 9L); r <- k$ktn_thin_world(src, dst, 9L, 0.4)
  key <- c("i", "j", "g"); f <- function(d) { x <- .ue_read(d); x[, g := substr(formatC(as.integer(k), width = 6, flag = "0"), 1, 4)]; x }
  x0 <- f(src); x1 <- f(dst); n0 <- x0[, .(years = uniqueN(t), v = sum(v)), by = key]; n1 <- x1[, .(years1 = uniqueN(t), run = max(rle(diff(sort(unique(t))) == 1L)$lengths[rle(diff(sort(unique(t))) == 1L)$values], 0L) + 1L), by = key]
  m <- merge(n0, n1, by = key, all.x = TRUE); m[, `:=`(small = frank(v) / .N <= 0.4), by = .(j, g)]
  expect_equal(r$thinned, sum(m$small)); expect_true(all(m[small == FALSE]$years1 == m[small == FALSE]$years)); expect_lte(max(m[small == TRUE]$run, na.rm = TRUE), 3L)
  expect_equal(nrow(fsetdiff(x1[, .(t, i, j, k, v)], x0[, .(t, i, j, k, v)])), 0L)   # rows are only removed

  rows <- CJ(importer = 1:4, exporter = 1:6, good = "0101"); truth <- list(gamma = copy(rows)[, gamma_true := exp(0.1 * exporter)])
  s <- copy(rows)[, `:=`(gamma = exp(0.1 * exporter + 0.3), tier = 1L, convergence = 0L, trim_reason = NA_character_)]
  w <- copy(s)[, gamma := exp(0.1 * exporter + 0.2)]; w[exporter <= 2L, `:=`(gamma = 1, tier = 3L, convergence = -1L)]
  l <- k$ktn_lost_rows(s, w, truth, function(tier, convergence) tier < 3L & convergence == 0L)
  expect_equal(c(l$own_shipped, l$lost, l$kept), c(24L, 8L, 16L)); expect_equal(l$lost_error_shipped, 0.3); expect_equal(l$lost_error_window, 0.15); expect_equal(c(l$kept_error_shipped, l$kept_error_window), c(0.3, 0.2)); expect_equal(l$lost_within_r_shipped, 1)
  runs <- function(sw, tw) data.table(seed = 1L, scale = 3, noise = 0.1, arm = c("shipped", "window"), sigma_error = c(0.3, sw), tariff_error = c(0.7, tw))
  lost <- data.table(as.data.table(l), seed = 1L, scale = 3, noise = 0.1)
  expect_identical(k$ktn_gap_rule(lost, runs(0.2, 0.5))$verdict, "PASSES"); expect_identical(k$ktn_gap_rule(lost, runs(0.2, 0.8))$verdict, "DOES NOT PASS")
  expect_identical(k$ktn_gap_rule(copy(lost)[, lost_error_window := 0.36], runs(0.2, 0.5))$verdict, "DOES NOT PASS")
})

test_that("sigma_update_window_census.R reads the update from a shrunk run", {
  skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table))
  ex <- parse(file.path(.ue_root(), "analysis/sigma_update_window_census.R")); i <- which(vapply(ex, function(e) is.call(e) && identical(as.character(e[[1]]), "<-") && identical(as.character(e[[2]]), "unshrunk_sigma"), TRUE))
  expect_length(i, 1L); f <- eval(ex[[i]][[3]], new.env(parent = globalenv()))
  raw <- data.table(importer = 1:4, sigma = c(2, 3, 2.7, 4), sigma_source = c("updated_import", "updated_import", "fallback_no_estimate", "estimated"))
  shipped <- data.table(importer = 1:4, sigma = c(2.5, 2.8, 2.7, 2.7), sigma_source = c("updated_import_shrunk", "updated_import_shrunk", "updated_level", "updated_level"), sigma_update = c(2, 3, NA, NA))
  keep <- copy(shipped); z <- f(shipped); expect_equal(z[sigma_source == "updated_import", .(importer, sigma)], raw[sigma_source == "updated_import", .(importer, sigma)])
  expect_equal(z[3:4], keep[3:4]); expect_identical(shipped, keep)                # the caller's table is left alone
  expect_identical(f(raw), raw)
})

test_that("moment_window_census.R --by-trim: unit_value_error()'s numbers at its trim, and the lasting variance under an error that is large in some years", {
  skip_if_not_installed("data.table"); skip_if_not_installed("jsonlite"); suppressPackageStartupMessages(library(data.table)); m <- .ue_env("analysis/moment_window_census.R")
  set.seed(6); d <- CJ(good = c("0101", "0202"), importer = 1:15, exporter = 1:12, year = 1995:2024)
  d[, lp := cumsum(rnorm(.N, 0, 0.3)), by = .(good, importer, exporter)]; d[, e := rnorm(.N, 0, fifelse(runif(.N) < 0.2, 1, 0.05))]
  x <- d[runif(.N) > 0.04, .(importer, exporter, good, year, cusval = 1000, quantity = 1000 * exp(-lp - e))]; clean <- d[, .(importer, exporter, good, year, cusval = 1000, quantity = 1000 * exp(-lp))]
  b <- m$unit_value_error_by_trim(x); u <- m$unit_value_error(x)[pairs == "all"]; z <- b[trim == 2]
  expect_equal(c(z$changes, z$variance, z$r1, z$r2), c(u$changes, u$variance, u$r1, u$r2)); expect_equal(b$trim, c(1, 1.5, 2, 3, Inf)); expect_equal(b[trim == Inf]$kept, 1, tolerance = 0.01)
  expect_true(all(diff(b$kept) >= 0) && all(diff(b$variance) > 0) && all(diff(b$r1) < 0))   # the looser the trim, the more error
  w <- 0.09 * 11 / 12; expect_equal(b[trim == Inf]$lasting_window, w, tolerance = 0.12); expect_lt(abs(b[trim == 2]$lasting_window - w), abs(b[trim == 2]$lasting_annual - w))   # net of the year's mean over 12 exporters
  k <- m$unit_value_error_by_trim(clean); expect_equal(k$variance[2:5], rep(w, 4), tolerance = 0.05); expect_lt(max(abs(k$r1)), 0.03)
  f <- tempfile("ue_"); dir.create(f); saveRDS(x, file.path(f, "raw.rds")); o <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), c(shQuote(file.path(.ue_root(), "analysis/moment_window_census.R")), "--raw-cache", shQuote(file.path(f, "raw.rds")), "--by-trim", "--product-sample", "1",
    "--md", shQuote(file.path(f, "t.md")), "--json", shQuote(file.path(f, "t.json"))), stdout = TRUE, stderr = TRUE))
  expect_true(file.exists(file.path(f, "t.md")), info = paste(tail(o, 5), collapse = "\n")); expect_length(grep("^\\| (1|1.5|2|3|none) \\|", readLines(file.path(f, "t.md"))), 5L); expect_equal(jsonlite::fromJSON(file.path(f, "t.json"))$by_trim$r1, b$r1, tolerance = 1e-6)
})

test_that("the card's correction of 2026-12-23: the level of v0.15.0's sigma is more likely too low than too high, with the record's numbers", {
  skip_if_not_installed("jsonlite"); k <- jsonlite::fromJSON(file.path(.ue_root(), "results/known_truth_product_ranking.json"), simplifyVector = FALSE); z <- Filter(function(x) identical(x$error, "baci"), k$scores)
  bias <- function(a) vapply(Filter(function(x) identical(x$arm, a), z), function(x) (x$sigma_median - 1) / (x$sigma_true - 1) - 1, 1); s <- bias("shipped"); expect_true(all(s < 0))
  card <- gsub("\\s+", " ", paste(readLines(file.path(.ue_root(), "docs", "hf_dataset_card.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n"))
  expect_match(card, "**Corrections (2026-12-23, patches 0175\u20130176; no estimate changes).**", fixed = TRUE); expect_match(card, "Read the (published \u03c3|\u03c3 of v0[.]15[.]0 and earlier releases) as more likely too low than too high[.]")
  expect_match(card, sprintf("%.0f\u2013%.0f%% too low at the median", 100 * min(abs(s)), 100 * max(abs(s))), fixed = TRUE)
})
