# ============================================================================
# test-direct-supply-0190.R
#
# (patch 0190) gamma from one regression per pair (R/direct_supply.R), a trial
# beside the pipeline, and the two scripts that read it by rules written down in
# docs/next_session_queue.md, (f).
#   1. the estimate: near the truth where its assumptions hold; the numbers of a
#      separate version in Python; what must not move it does not;
#   2. pairs with too few years take their market's value, a market without any
#      its product's; in the pipeline's table only gamma and the tariff change;
#   3. the outside check: by hand on a few flows, and a known gain found again;
#   4. the panels with moving demand, shared costs and correlated shocks keep
#      the parameters of the plain ones, and the plain ones are as before;
#   5. both rules, at their thresholds;
#   6. the trial script from end to end on small runs, and what it refuses;
#   7. the record at known truth says what its numbers say.
# ============================================================================

.ds_root <- function() normalizePath(dirname(locate_source_dir()), winslash = "/")
.ds_env <- function(...) { skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); e <- new.env(); for (f in c(...)) sys.source(file.path(.ds_root(), f), envir = e); e$.datatable.aware <- TRUE; e }
.ds_raw <- function(dir) {                                                  # a synthetic BACI folder as the runner's raw cache holds it
  x <- data.table::rbindlist(lapply(list.files(dir, "^BACI_.*[.]csv$", full.names = TRUE), data.table::fread, colClasses = list(character = "k")))[v > 0 & !is.na(q) & q > 0]
  x[, .(cusval = sum(v), quantity = sum(q)), by = .(importer = j, exporter = i, good = substr(formatC(as.integer(k), width = 6, flag = "0"), 1, 4), year = t)]
}
.ds_world <- function(..., years = 1995:2024, seed = 190L) {
  sb <- .ds_env("validation/synthetic_baci.R"); d <- tempfile("te_ds_"); on.exit(unlink(d, recursive = TRUE)); w <- sb$make_synthetic_baci_dir(d, n_goods = 4L, years = years, seed = seed, shock_scale = 3, good_sd = 0.7, importer_sd = 0.5, within_sd = 0.35, ...)
  s <- data.table::as.data.table(w$sigma)[, .(s = stats::median(sigma_true)), by = good]; list(raw = .ds_raw(d), truth = data.table::as.data.table(w$gamma), sigma = stats::setNames(s$s, s$good), world = w)
}

test_that("the direct estimate finds the gammas where its assumptions hold, and does not depend on units or order", {
  e <- .ds_env("R/direct_supply.R"); w <- .ds_world(); f <- e$direct_supply(w$raw, w$sigma); m <- merge(f$pairs, w$truth, by = c("importer", "exporter", "good"))
  expect_gt(nrow(m), 500L); expect_gt(m[, cor(log(gamma), log(gamma_true))], 0.65)
  p <- m[, .(a = stats::median(gamma), b = stats::median(gamma_true)), by = good]; expect_gt(cor(log(p$a), log(p$b)), 0.95); expect_lt(max(abs(log(p$a / p$b))), 0.7)
  expect_equal(stats::median(log(merge(f$products, m[n >= 6L, .(g = stats::median(gamma)), by = good], by = "good")$g)), stats::median(log(f$products$gamma_pooled)), tolerance = 1e-8)          # what sets the level
  set.seed(1); r <- data.table::copy(w$raw)[sample.int(.N)][good == "0101", quantity := quantity * 1000][good == "8703", cusval := cusval * 7]; g <- e$direct_supply(r, w$sigma)
  expect_equal(g$pairs[order(good, importer, exporter)]$gamma, f$pairs[order(good, importer, exporter)]$gamma, tolerance = 1e-6)
  s <- e$direct_supply(w$raw, w$sigma, chunk = 1L); expect_equal(s$pairs, f$pairs, tolerance = 1e-10)                                                       # products one at a time: the same
  # a product left out of sigma is left out of the estimate
  expect_setequal(unique(e$direct_supply(w$raw, w$sigma[-1])$pairs$good), names(w$sigma)[-1]); expect_error(e$dse_moments(e$dse_panel(w$raw), w$sigma[-1]), "every product needs a sigma above 1", fixed = TRUE)
})

test_that("R and a separate version in Python give the same moments and the same gammas", {
  # /validation world of 4 products, 15 importers, 1995-2012, seed 190, error in the quantities; sigma 2.4, 3.1, 2.8, 4.0 (patch 0190, 2026-12-28)
  e <- .ds_env("R/direct_supply.R"); w <- .ds_world(years = 1995:2012, uv_noise = 0.2); s <- c(`0101` = 2.4, `2709` = 3.1, `6109` = 2.8, `8703` = 4.0); t <- e$dse_moments(e$dse_panel(w$raw), s); f <- e$direct_supply(w$raw, s)
  py <- data.table::data.table(importer = c(32L, 380L, 826L, 410L, 251L, 752L), exporter = c(392L, 528L, 724L, 710L, 124L, 124L), good = c("0101", "0101", "0101", "2709", "6109", "6109"), n = c(13L, 14L, 15L, 15L, 12L, 9L),
                               num = c(0.020078, 0.133868, 0.226539, -0.154107, 0.648484, 0.236681), den = c(0.070581, 0.455021, 1.169661, -0.340989, 2.647548, 0.627855), v = c(0.005255, 0.008645, 0.003187, 0.011548, 0.015074, 0.001530), gamma = c(0.566450, 1.292133, 0.472488, 1.906758, 0.764305, 1.452383))
  t[, v := e$.dse_error(t)]; a <- t[py, on = c("importer", "exporter", "good")]; expect_equal(a$n, py$n); for (k in c("num", "den", "v")) expect_equal(a[[k]], py[[k]], tolerance = 1e-3, info = k)
  expect_equal(f$pairs[py, on = c("importer", "exporter", "good")]$gamma, py$gamma, tolerance = 0.002); expect_equal(unname(f$spreads), c(0.09, 0.7233, 0.3255), tolerance = 0.01); expect_equal(f$level_factor, 0.6598, tolerance = 0.002); expect_equal(f$log_likelihood, -411.4544, tolerance = 1e-4)
})

test_that("pairs and markets without enough years take the next level's gamma, and only gamma and the tariff change in a table", {
  e <- .ds_env("R/utils_general.R", "R/direct_supply.R"); w <- .ds_world(years = 1995:2012); r <- w$raw[!(good == "0101" & importer == 842L & year > 2001L)]; f <- e$direct_supply(r, w$sigma)
  short <- f$pairs[n < 6L]; expect_gt(nrow(short), 3L); at <- f$cells[short, on = c("importer", "good")]$gamma; at <- ifelse(is.na(at), f$products$gamma[match(short$good, f$products$good)], at); expect_equal(short$gamma, at)
  expect_identical(nrow(f$cells[importer == 842L & good == "0101"]), 0L); expect_true(all(f$pairs[importer == 842L & good == "0101"]$gamma == f$products[good == "0101"]$gamma)); expect_true(all(is.finite(f$pairs$gamma)))
  t <- w$raw[, .(avg_trade = mean(cusval)), by = .(importer = as.character(importer), exporter = as.character(exporter), good)]; t[, `:=`(sigma = w$sigma[good], gamma = 0.5, opt_tariff = 9, tier = rep(1:3, length.out = .N), gamma_se = 0.1, gamma_se_status = "ok", supply_elasticity = 2)]; k <- data.table::copy(t); u <- t$tier < 3L
  x <- e$direct_supply_fill(t, f, e$optimal_tariff, u); expect_equal(t, k); expect_identical(names(x), names(t)); same <- setdiff(names(t), c("gamma", "opt_tariff", "gamma_se", "gamma_se_status", "supply_elasticity")); expect_equal(x[, ..same], t[, ..same])
  expect_true(all(is.na(x$gamma_se)) && all(is.na(x$gamma_se_status))); expect_equal(x$supply_elasticity, 1 / x$gamma)          # nothing left that was said of the other gamma
  one <- x[importer == "276" & good == "2709"]; own <- f$pairs[importer == 276L & good == "2709"]; expect_equal(one[as.character(own$exporter), on = "exporter"]$gamma, own$gamma); expect_equal(unique(one$opt_tariff), e$optimal_tariff(one$gamma[one$tier < 3L], w$sigma[["2709"]], one$avg_trade[one$tier < 3L]))
})

test_that("the outside check measures what a market's other purchases do to a price", {
  e <- .ds_env("analysis/direct_supply_trial.R")
  # two markets, six exporters, two years; exporter 6 sells half of market 1, exporter 5 leaves market 2
  r <- data.table::CJ(importer = 1:2, exporter = 1:6, year = 2001:2002)[, `:=`(good = "0101", cusval = c(10, 12, 10, 11, 10, 10, 10, 9, 10, 8, 50, 60, 10, 20, 10, 20, 10, 20, 10, 20, 10, 20, 10, 20), quantity = 1)][!(importer == 2L & exporter == 5L & year == 2002L)]
  x <- e$dst_market_demand(r, max_share = 0.3); expect_setequal(x[importer == 1L]$exporter, 1:4); expect_setequal(x[importer == 2L]$exporter, 1:4)                          # 5 has one market left, 6's share is too large there and so it has one market, too
  expect_equal(x[importer == 1L & exporter == 1L]$z, log((110 - 12) / (100 - 10))); expect_equal(x[importer == 2L & exporter == 3L]$z, log(2)); expect_equal(x[importer == 1L & exporter == 2L]$dr, log(1.1)); expect_equal(x$dp, x$dr)
  # prices that rise by (0.3 + 0.1 a) of the sales' rise, a the market's place in standard deviations: the gain is 0.1 for the table with that order, and less for another
  set.seed(4); d <- data.table::CJ(good = c("0101", "0102", "0103"), importer = 1:12, exporter = 1:15, year = 2001:2008); d[, big := stats::rnorm(1, 0, 0.3), by = .(good, importer, year)]; d[, `:=`(z = big, dr = big + stats::rnorm(.N, 0, 0.3)), by = .(good, importer, year)]
  t <- unique(d[, .(importer, exporter, good)]); t[, m := stats::rnorm(1), by = .(good, importer)]; t[, gamma := exp(m + stats::rnorm(.N, 0, 0.2))]; p <- e$dst_parts(t); expect_equal(p[!duplicated(p[, .(importer, good)]), mean(markets), by = good]$V1, rep(0, 3)); expect_equal(p[!duplicated(p[, .(importer, good)]), mean(markets^2)], 1)
  d <- merge(d, p, by = c("importer", "exporter", "good")); d[, dp := (0.3 + 0.1 * markets) * dr]; d[, c("markets", "pairs") := NULL]; d[, vgt := .GRP, by = .(exporter, good, year)]; o <- data.table::copy(t)[, gamma := gamma[sample.int(.N)], by = good]
  g <- e$dst_gains(e$dst_check(d, list(release = o, direct = t)), B = 200L); h <- g[part == "markets"]; expect_equal(h[what == "direct"]$gain, 0.1, tolerance = 1e-8); expect_equal(h[what == "direct"]$lo, 0.1, tolerance = 1e-8); expect_lt(abs(h[what == "release"]$gain), 0.05); expect_equal(h[what == "difference"]$gain, 0.1 - h[what == "release"]$gain)
  # what an exporter has in all its markets in a year, a cost that goes with its sales, does not reach the slope
  v <- data.table::copy(d)[, w := stats::rnorm(1, 0, 0.3), by = .(exporter, good, year)][, `:=`(z = z + w, dr = dr + w)][, dp := 0.3 * dr + 2 * w]; expect_equal(e$dst_by_product(v)$response, rep(0.3, 3))
  # a product whose sales hardly follow the market's demand is not read
  q <- data.table::copy(d)[good == "0102", z := stats::rnorm(.N)]; expect_setequal(e$dst_by_product(q)$good, c("0101", "0103")); expect_identical(unique(e$dst_gains(e$dst_check(q, list(release = o, direct = t)), B = 10L)$products), 2L); expect_identical(unique(g$products), 3L); expect_error(e$dst_gains(e$dst_check(q[good == "0102"], list(release = o, direct = t)), B = 10L), "no product with a first stage", fixed = TRUE)
  expect_equal(e$dst_by_product(d[, dp := 0.25 * dr])$response, rep(0.25, 3)); expect_equal(e$dst_gains(e$dst_check(d, list(direct = t)), B = 20L)$gain, c(0, 0), tolerance = 1e-8)               # one response for everybody: no table can order it
})

test_that("the harder panels keep the plain ones' parameters, and nothing changes where the options are off", {
  sb <- .ds_env("validation/synthetic_baci.R"); go <- function(...) { d <- tempfile("te_dsw_"); on.exit(unlink(d, recursive = TRUE)); set.seed(5); w <- sb$make_synthetic_baci_dir(d, n_goods = 2L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 124L, 410L), years = 2001:2012, seed = 7L, shock_scale = 3, ...); list(raw = .ds_raw(d), sigma = w$sigma, gamma = w$gamma, meta = w$meta) }
  a <- go(); z <- go(demand_sd = 0, common_cost = 0, shock_cor = 0); expect_equal(z, a); key <- c("importer", "exporter", "good", "year")
  for (o in list(list(demand_sd = 0.3), list(common_cost = 0.8), list(shock_cor = 0.5))) { b <- do.call(go, o); expect_equal(b[c("sigma", "gamma")], a[c("sigma", "gamma")], info = names(o)); expect_equal(b$raw[, ..key], a$raw[, ..key], info = names(o)); expect_false(isTRUE(all.equal(b$raw$cusval, a$raw$cusval)), info = names(o)); expect_identical(b$meta[[names(o)]], o[[1]]) }
  total <- function(w) w$raw[, .(v = sum(cusval)), by = .(importer, good, year)][order(importer, good, year), .(s = stats::sd(diff(log(v)))), by = .(importer, good)]$s; expect_lt(stats::median(total(a)), 0.02); expect_gt(stats::median(total(go(demand_sd = 0.3))), 0.2)          # what a market spends: constant (a few flows have no quantity), or moving
  expect_error(go(common_cost = 1), "common_cost and shock_cor between -1 and 1", fixed = TRUE)
  # a quantity too long for fread() to read as a number is written shorter
  d <- file.path(tempfile("te_dsq_"), c("a", "b")); dir.create(d[1], recursive = TRUE); on.exit(unlink(dirname(d[1]), recursive = TRUE)); data.table::fwrite(data.table::data.table(t = 2001L, i = 842L, j = 276L, k = "10110", v = c(5.5, 2), q = c(8.5e17, 3.25)), file.path(d[1], "BACI_HS92_Y2001_V202601.csv"))
  sb$add_one_off_error(d[1], d[2], seed = 1L); x <- data.table::fread(file.path(d[2], "BACI_HS92_Y2001_V202601.csv")); expect_true(is.numeric(x$q)); expect_lte(max(x$q), 9e17)
})

test_that("rank correlations are averaged over the halves, a product drawn for both together", {
  e <- .ds_env("analysis/direct_supply_trial.R"); set.seed(2); n <- 30L; g <- sprintf("%04d", 1:n); t <- function() data.table::data.table(good = g, release = stats::rnorm(n), direct = stats::rnorm(n)); x <- list(t(), t()[sample.int(n)][1:25]); y <- list(t(), NULL); y[[2]] <- t()[match(x[[2]]$good, good)]
  r <- e$dst_rank(x, y, B = 50L); one <- function(k, c) cor(x[[k]][[c]], y[[k]][[c]], method = "spearman"); expect_equal(r[what == "direct"]$r, mean(c(one(1, "direct"), one(2, "direct")))); expect_equal(r[what == "difference"]$r, r[what == "direct"]$r - r[what == "release"]$r); expect_true(all(r$lo < r$r & r$r < r$hi))
  expect_equal(e$dst_rank(x[[1]], y[[1]], B = 5L)$r[1:2], c(one(1, "release"), one(1, "direct"))); expect_equal(e$dst_rank(x[[1]], x[[1]], B = 20L)$lo, c(1, 1, 0))
  p <- list(data.table::data.table(good = g, response = 1:n, release = n:1, direct = 1:n)); expect_equal(e$dst_products_seen(p, B = 5L)$r, c(-1, 1, 2))
})

test_that("both rules read as they are written in the queue", {
  e <- .ds_env("analysis/direct_supply_trial.R", "validation/known_truth_direct_supply.R"); q <- paste(readLines(file.path(.ds_root(), "docs", "next_session_queue.md"), warn = FALSE, encoding = "UTF-8"), collapse = " ")
  for (x in c("are at most 0.02 lower; K2, the importers' within a product are at least 0.05 higher, both; K3, the error of a cell's `opt_tariff` is at least 0.05 lower", "both rank correlations at least 0.50", "**DOES NOT ADVANCE** if both correlations of B1 are below 0.30, if B2 fails, or if the published order is seen better for one of the two and the direct one for neither", "Step 2 uses the check only for what K4 holds for")) expect_true(grepl(x, q, fixed = TRUE), info = x)
  s <- function(p = -0.01, i = 0.06, t = -0.06) data.table::rbindlist(lapply(c("assumed", "harder"), function(k) data.table::data.table(panel = k, arm = c("release", "direct"), products_gamma_r = c(0.6, 0.9), products_tariff_r = c(0.8, 0.8 + if (k == "harder") p else 0), products_tariff_level = 0, within_good_gamma_r = c(0.3, 0.5), within_good_tariff_r = c(0.2, 0.2 + i), within_r = 0.1, opt_tariff_err = c(0.5, 0.5 + t))))
  k <- function(...) unlist(e$ktd_reading(s(...))$rule); expect_true(e$ktd_reading(s())$holds); expect_equal(unname(k(p = -0.03)), c(FALSE, TRUE, TRUE)); expect_equal(unname(k(i = 0.04)), c(TRUE, FALSE, TRUE)); expect_equal(unname(k(t = -0.04)), c(TRUE, TRUE, FALSE)); expect_false(e$ktd_reading(s(t = -0.04))$holds); expect_null(e$ktd_reading(s())$check_works)
  tab <- function(direct = 0.01, diff = 0.01, top = 0.03, truth = 0.05) data.table::data.table(what = c("truth", "release", "direct", "difference"), gain = 0.02, r = 0.5, lo = c(truth, 0.01, direct, diff), hi = c(0.09, 0.03, 0.05, top)); works <- function(g, p) unlist(e$ktd_reading(s(), g[, part := "markets"][], p)$check_works)
  expect_equal(works(tab(), tab()), c(importers = TRUE, products = TRUE)); expect_equal(works(tab(diff = -0.01), tab()), c(importers = FALSE, products = TRUE)); expect_equal(works(tab(), tab(truth = -0.01)), c(importers = TRUE, products = FALSE))
  r <- function(back = c(0.5, 0.7), i = tab(), p = tab(), two = tab(), ...) e$dst_reading(back, i, p, two[what == "difference"], ...)$result; even <- tab(diff = -0.01); worse <- tab(diff = -0.03, top = -0.01)
  expect_identical(r(), "ADVANCES"); expect_identical(r(i = even), "ADVANCES"); expect_identical(r(p = even), "ADVANCES"); expect_identical(r(two = even), "ADVANCES"); expect_identical(r(c(0.49, 0.7)), "NO CLEAR DIFFERENCE"); expect_identical(r(i = even, p = even), "NO CLEAR DIFFERENCE"); expect_identical(r(i = worse), "NO CLEAR DIFFERENCE"); expect_identical(r(two = worse), "NO CLEAR DIFFERENCE")
  expect_identical(r(c(0.29, 0.2)), "DOES NOT ADVANCE"); expect_identical(r(c(0.29, 0.31)), "NO CLEAR DIFFERENCE"); expect_identical(r(i = tab(direct = -0.01)), "DOES NOT ADVANCE"); expect_identical(r(i = worse, p = even), "DOES NOT ADVANCE")
  # only what step 1 allows the check for
  expect_identical(r(i = tab(direct = -0.01), use = "products"), "ADVANCES"); expect_identical(r(two = worse, use = "products"), "ADVANCES"); expect_identical(r(use = character()), "NO CLEAR DIFFERENCE"); expect_identical(r(c(0.1, 0.1), use = character()), "DOES NOT ADVANCE")
})

test_that("the trial script reads its runs from end to end, never the direct estimate against its own years, and refuses what it cannot use", {
  u <- .ds_env("R/utils_general.R", "R/country_table.R", "R/direct_supply.R", "analysis/product_summary.R", "analysis/direct_supply_trial.R"); w <- .ds_world(demand_sd = 0.2, common_cost = 0.5); td <- normalizePath(tempfile("te_dst_"), winslash = "/", mustWork = FALSE); on.exit(unlink(td, recursive = TRUE)); set.seed(3)
  run <- function(name, years) {                                            # what the script needs of a run of the pipeline: the table and the summary
    d <- file.path(td, name); dir.create(d, recursive = TRUE); r <- w$raw[year >= years[1] & year <= years[2]]; t <- merge(r[, .(avg_trade = mean(cusval), n = .N), by = .(importer, exporter, good)][n > 3L], w$truth, by = c("importer", "exporter", "good"))
    t[, `:=`(sigma = w$sigma[good], gamma = gamma_true * exp(stats::rnorm(.N, 0, 0.6)), tier = 1L, convergence = 0L, trim_reason = NA_character_)][seq(1L, .N, 9L), tier := 3L]; t[, `:=`(gamma_true = NULL, n = NULL)]; t[, opt_tariff := u$optimal_tariff(gamma[tier < 3L], sigma[1L], avg_trade[tier < 3L]), by = .(importer, good)]
    if (name == "pub") t[, trim_reason := NULL]; f <- function(x) file.path(d, paste0(u$DST_PREFIX, x)); saveRDS(t[, importer := as.character(importer)][], f("_fixed_sigma.rds")); saveRDS(list(provenance = list(minyear = years[1], maxyear = if (name == "pub") NA else years[2])), f("_summary.rds")); d
  }
  a <- run("early", c(1995, 2009)); b <- run("late", c(2010, 2024)); pub <- run("pub", c(1995, 2024)); js <- file.path(td, "o.json"); md <- file.path(td, "o.md"); rc <- file.path(td, "cache.rds"); saveRDS(w$raw, rc); root <- .ds_root()
  go <- function(...) { x <- c(...); old <- setwd(root); on.exit(setwd(old)); o <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), c("--vanilla", "analysis/direct_supply_trial.R", x), stdout = TRUE, stderr = TRUE)); list(out = paste(o, collapse = "\n"), status = if (is.null(attr(o, "status"))) 0L else attr(o, "status")) }
  arg <- function(e = a, l = b, r = rc, p = pub) c("--early", shQuote(e), "--late", shQuote(l), "--raw", shQuote(r), "--published", shQuote(p), "--share", "1", "--json", shQuote(js), "--md", shQuote(md))
  o <- go(arg()); expect_identical(o$status, 0L, info = o$out); z <- jsonlite::fromJSON(js); t <- paste(readLines(md, warn = FALSE), collapse = "\n"); expect_identical(z$products, 4L); expect_identical(z$published$of, 4L); expect_false(grepl("NaN|NULL|\\bNA\\b", t))
  expect_true(z$reading$result %in% c("ADVANCES", "NO CLEAR DIFFERENCE", "DOES NOT ADVANCE")); expect_true(grepl(paste0("**Reading by the rule (`docs/next_session_queue.md`, (f), step 2): ", z$reading$result, ".**"), t, fixed = TRUE)); expect_equal(nrow(z$gains), 6L); expect_equal(nrow(z$published$gains), 6L)
  # the same numbers from the functions, one period's table against the other period's prices
  R <- lapply(c(early = a, late = b), u$dst_run); P <- lapply(R, function(r) { x <- w$raw[year >= r$years[1] & year <= r$years[2]]; f <- u$direct_supply(x, r$sigma); list(r = r, x = u$dst_market_demand(x), t = u$direct_supply_fill(r$table, f, u$optimal_tariff, r$rows)) }); both <- function(p) list(release = P[[p]]$r$table, direct = P[[p]]$t)
  g <- u$dst_gains(rbind(u$dst_check(P$late$x, both("early"), P$early$r$rows), u$dst_check(P$early$x, both("late"), P$late$r$rows))); expect_equal(z$gains$gain, g$gain, tolerance = 1e-6); expect_equal(z$gains$lo, g$lo, tolerance = 1e-6)
  m <- lapply(P, function(p) u$product_summary(p$t)[order(good)]$gamma_median); expect_equal(z$between$r[z$between$measure == "gamma" & z$between$what == "direct"], cor(m$early, m$late, method = "spearman")); expect_equal(z$levels$t_direct[2], stats::median(u$product_summary(P$early$t)$opt_tariff_median), tolerance = 1e-6)
  # the published table: its own gamma against both halves' prices, the direct one of a half against the other's
  q <- u$dst_run(pub); half <- function(y) { x <- w$raw[year >= y[1] & year <= y[2]]; list(x = u$dst_market_demand(x), t = u$direct_supply_fill(q$table, u$direct_supply(x, q$sigma), u$optimal_tariff, q$rows)) }; H <- lapply(u$DST_YEARS, half)
  g <- u$dst_gains(rbind(u$dst_check(H$late$x, list(release = q$table, direct = H$early$t), q$rows), u$dst_check(H$early$x, list(release = q$table, direct = H$late$t), q$rows))); expect_equal(z$published$gains$gain, g$gain, tolerance = 1e-6)
  s <- function(tab, x) { y <- merge(u$dst_by_product(x), as.data.table(tab)[q$rows][, .(m = stats::median(gamma)), by = good], by = "good"); cor(y$response, y$m, method = "spearman") }; expect_equal(z$published$by_product$r[2], mean(c(s(H$early$t, H$late$x), s(H$late$t, H$early$x)))); expect_equal(z$published$by_product$r[1], mean(c(s(q$table, H$late$x), s(q$table, H$early$x))))
  # what it refuses
  o <- go(arg(b, a)); expect_true(o$status != 0L); expect_match(o$out, "is a run of 2010-2024, not of 1995-2009", fixed = TRUE); expect_match(go(arg(a, file.path(td, "none")))$out, "no finished run in", fixed = TRUE)
  bad <- file.path(td, "short.rds"); saveRDS(w$raw[year < 2020], bad); expect_match(go(arg(r = bad))$out, "does not hold the products and years of the run", fixed = TRUE); saveRDS(w$raw[good != "0101"], bad); expect_match(go(arg(r = bad))$out, "does not hold the products and years of the run", fixed = TRUE)
  if (!file.exists(file.path(root, "data", "derived", "stage2b", paste0(u$DST_PREFIX, "_fixed_sigma.rds")))) expect_match(go(arg()[-(7:8)])$out, "is not the table data/manifest.csv names", fixed = TRUE)
  f <- file.path(a, paste0(u$DST_PREFIX, "_fixed_sigma.rds")); saveRDS(readRDS(f)[1, sigma := 9], f); expect_match(go(arg())$out, "more than one sigma in a product", fixed = TRUE)
})

test_that("the record at known truth is what its runs say, on seeds the rule had not seen", {
  e <- .ds_env("analysis/direct_supply_trial.R", "validation/known_truth_direct_supply.R"); z <- jsonlite::fromJSON(file.path(.ds_root(), "results", "known_truth_direct_supply.json")); md <- paste(readLines(file.path(.ds_root(), "docs", "results", "known_truth_direct_supply.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_length(intersect(z$meta$seeds, e$KTD_DESIGN), 0L); expect_equal(nrow(z$runs), 12L); r <- e$ktd_reading(data.table::as.data.table(z$runs), data.table::as.data.table(z$gains), data.table::as.data.table(z$products_seen))
  expect_identical(unlist(r$rule), unlist(z$reading$rule)); expect_identical(r$holds, z$reading$holds); expect_identical(unlist(r$check_works), unlist(z$reading$check_works)); expect_true(grepl(sprintf("step 1): it %s.**", if (r$holds) "holds" else "does not hold"), md, fixed = TRUE))
  s <- data.table::as.data.table(z$runs); expect_identical(uniqueN(s[, .(seed, panel, sigma_err)]), 6L)                                                       # both arms at one sigma
})
