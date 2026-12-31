# ============================================================================
# test-year-window-shares-0189.R
#
# (patch 0189) A run on part of the period (--minyear, --maxyear) that starts
# from the raw cache of a longer run took its import shares, and with them the
# demand elasticities, over all years of the cache. scripts/add_elasticities.R
# did the same unless it was told the years.
#   1. year_window(): the years kept, and no copy where none is dropped;
#   2. the runner on a cache with more years than it keeps: the shares are those
#      of its own years, and the script gives the same table from the same files;
#   3. the script by itself: the years come from the run's summary, --years names
#      them where there is none and cannot go beyond the run's, a longer cache is
#      cut, a shorter one is refused;
#   4. what README, card and stage2_country.md say about gamma_shrink_wt is what
#      the estimator does; the README's sentence on gamma's level and sigma;
#   5. validation/known_truth_eq11_price_index.R by hand, and on a small world.
# ============================================================================

.yw_root <- function() normalizePath(dirname(locate_source_dir()), winslash = "/")
.yw_env <- function(...) { skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); e <- new.env(); for (f in c(...)) sys.source(file.path(.yw_root(), f), envir = e); e$.datatable.aware <- TRUE; e }
.yw_rd <- function(...) paste(readLines(file.path(.yw_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
.yw_run <- function(..., wd = .yw_root()) {
  args <- c(...); old <- setwd(wd); on.exit(setwd(old)); out <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), args, stdout = TRUE, stderr = TRUE))          # the paths before the move
  list(out = paste(out, collapse = "\n"), status = if (is.null(attr(out, "status"))) 0L else attr(out, "status"))
}
.yw_shares <- function(raw, first, last) {          # by hand: value over the years, over the market's total
  x <- raw[year >= first & year <= last, .(v = sum(cusval)), by = .(importer = as.integer(importer), exporter = as.integer(exporter), good = as.integer(good))]
  x[, share := v / sum(v), by = .(importer, good)][]
}
.yw_at <- function(t, s) s[data.table::data.table(importer = as.integer(t$importer), exporter = as.integer(t$exporter), good = as.integer(t$good)), on = c("importer", "exporter", "good")]$share

test_that("year_window() keeps the years asked for, and hands back the table itself where it drops none", {
  e <- .yw_env("R/utils_general.R"); d <- data.table::data.table(year = c(2003L, 2001L, NA, 2002L), v = 1:4)
  expect_identical(e$year_window(d, 2001, 2002)$v, c(2L, 4L)); expect_identical(e$year_window(d, 2002)$v, c(1L, 4L)); expect_identical(nrow(e$year_window(d, 2010)), 0L)          # a row without a year is in no window
  f <- d[!is.na(year)]; for (last in list(NULL, NA, 2003)) expect_identical(data.table::address(e$year_window(f, 2001, last)), data.table::address(f))
  expect_false(identical(data.table::address(e$year_window(f, 2002)), data.table::address(f)))
  s <- e$import_shares(f[, .(importer = 4L, exporter = c(1L, 1L, 2L), good = "0101", year, cusval = c(10, 30, 60))]); expect_equal(s[order(exporter)]$import_share, c(0.4, 0.6)); expect_identical(names(f), c("year", "v"))
})

test_that("a run on part of the period takes its shares from its own years, whatever the cache holds", {
  skip_if(nzchar(Sys.getenv("TE_SKIP_E2E")), "TE_SKIP_E2E is set"); for (p in c("optparse", "Rcpp")) skip_if_not_installed(p)
  sb <- .yw_env("validation/synthetic_baci.R"); td <- normalizePath(tempfile("te_yw_"), winslash = "/", mustWork = FALSE); on.exit(unlink(td, recursive = TRUE)); out <- file.path(td, "out"); dir.create(out, recursive = TRUE)
  baci <- file.path(td, "BACI_HS92_V202601"); sb$make_synthetic_baci_dir(baci, n_goods = 2L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 124L), years = 1995:2012, seed = 191L)
  raw <- data.table::rbindlist(lapply(list.files(baci, "^BACI_.*_Y[0-9]{4}_.*[.]csv$", full.names = TRUE), data.table::fread, colClasses = c(q = "character")))[, q := suppressWarnings(as.numeric(q))][v > 0 & !is.na(q) & q > 0]
  raw <- raw[, .(cusval = sum(v), quantity = sum(q)), by = .(year = t, good = substr(sprintf("%06d", as.integer(k)), 1, 4), importer = j, exporter = i)]; pre <- file.path(out, "baci_hs92_v202601_elast_country_hs4_"); saveRDS(raw, paste0(pre, "raw_cache.rds"))
  r <- .yw_run(shQuote(file.path(.yw_root(), "scripts", "run_estimation.R")), "--data", shQuote(baci), "--out-dir", shQuote(out), "--ncores", "1", "--minyear", "1997", "--maxyear", "2008", "--stage2-gamma-v-refresh", "1", wd = td)
  expect_identical(r$status, 0L, info = substring(r$out, max(1, nchar(r$out) - 3000))); expect_match(r$out, "Year window applied to cache: keep 1997-2008", fixed = TRUE)
  t <- data.table::as.data.table(readRDS(paste0(pre, "fixed_sigma.rds"))); expect_gt(nrow(t), 20L)
  own <- .yw_at(t, .yw_shares(raw, 1997, 2008)); all <- .yw_at(t, .yw_shares(raw, 1995, 2012)); expect_gt(max(abs(own - all)), 0.01)          # the two differ here, so the next line can tell them apart
  expect_equal(t$import_share, own, tolerance = 1e-12); expect_equal(t$demand_elasticity, t$sigma - (t$sigma - 1) * own, tolerance = 1e-12)
  p <- readRDS(paste0(pre, "summary.rds"))$provenance; expect_equal(c(p$minyear, p$maxyear), c(1997, 2008))
  # which rows have no ridge weight and no count of moment rows, as README, card and stage2_country.md say (below)
  expect_identical(is.na(t$gamma_shrink_wt), t$gamma_se_status %in% c("tier3_prior", "non_converged", "insufficient_df")); expect_identical(is.na(t$gamma_exposure), t$gamma_se_status %in% c("tier3_prior", "non_converged")); expect_identical(is.na(t$gamma_se), t$gamma_se_status != "ok")
  # the script on the run's own files, for a table with the shares patch 0188 would have written
  old <- data.table::copy(t)[, import_share := all][, demand_elasticity := sigma - (sigma - 1) * all]; saveRDS(old, paste0(pre, "fixed_sigma.rds")); z <- file.path(td, "again.rds")
  a <- .yw_run("--vanilla", "scripts/add_elasticities.R", "--raw-cache", shQuote(paste0(pre, "raw_cache.rds")), "--in", shQuote(paste0(pre, "fixed_sigma.rds")), "--out", shQuote(z))
  expect_identical(a$status, 0L, info = a$out); expect_match(a$out, "the table's years: 1997-2008 (baci_hs92_v202601_elast_country_hs4_summary.rds); the trade data hold 1995-2012 and are cut to them", fixed = TRUE); expect_equal(data.table::as.data.table(readRDS(z)), t, tolerance = 1e-12, ignore_attr = TRUE)
})

test_that("the script for an existing table takes the years of its run", {
  e <- .yw_env("R/utils_general.R", "scripts/add_elasticities.R"); d <- tempfile("yw"); dir.create(d); on.exit(unlink(d, recursive = TRUE)); f <- file.path(d, "x_fixed_sigma.rds"); s <- file.path(d, "x_summary.rds")
  run <- function(min, max) saveRDS(list(provenance = c(list(minyear = min), if (is.null(max)) list(maxyear = NULL) else list(maxyear = max))), s)
  expect_error(e$years_of_table(f), "x_summary.rds is not beside it or does not hold them. Give them with --years", fixed = TRUE); expect_error(e$years_of_table(file.path(d, "table.rds")), "its name is not <prefix>_fixed_sigma.rds", fixed = TRUE); expect_identical(e$years_of_table(f, "1995-2024"), list(years = c(1995L, 2024L), from = "--years"))
  run(1995, 2009); expect_identical(e$years_of_table(f), list(years = c(1995L, 2009L), from = "x_summary.rds")); expect_identical(e$years_of_table(file.path(d, "x_fixed_sigma_level.rds"))$years, c(1995L, 2009L))
  expect_error(e$years_of_table(f, "1995-2024"), "--years 1995-2024 goes beyond the years the table's run kept: 1995-2009 (x_summary.rds)", fixed = TRUE); expect_error(e$years_of_table(f, "1994-2009"), "goes beyond"); expect_identical(e$years_of_table(f, "1996-2009")$years, c(1996L, 2009L))          # data that start later than --minyear
  run(1995, NULL); expect_identical(e$years_of_table(f)$years, c(1995L, NA)); expect_identical(e$years_of_table(f, "1995-2024")$years, c(1995L, 2024L)); run(2010, NA); expect_identical(e$years_of_table(f)$years, c(2010L, NA)); expect_error(e$years_of_table(f, "1995-2024"), "2010-the last", fixed = TRUE)
  for (y in c("1995", "2024-1995", "1995:2024", "95-24")) expect_error(e$years_of_table(f, y), "--years takes a first and a last year", fixed = TRUE)
  # four years of flows, a table estimated on two of them: exporter 1 grows from 25% to 75% of the market
  raw <- data.table::data.table(year = rep(2001:2004, each = 2), importer = 4L, exporter = rep(1:2, 4), good = "0101", cusval = c(10, 30, 10, 30, 30, 10, 30, 10), quantity = 1); rc <- file.path(d, "raw_cache.rds"); saveRDS(raw, rc)
  t <- data.table::data.table(importer = "4", exporter = c("1", "2"), good = "0101", total_trade = c(20, 60), sigma = 3, gamma = 0.5); saveRDS(t, f); o <- file.path(d, "out.rds")
  go <- function(...) .yw_run("--vanilla", "scripts/add_elasticities.R", "--raw-cache", shQuote(rc), "--in", shQuote(f), "--out", shQuote(o), ...)
  run(2001, 2002); r <- go(); expect_identical(r$status, 0L, info = r$out); expect_match(r$out, "the table's years: 2001-2002 (x_summary.rds); the trade data hold 2001-2004 and are cut to them", fixed = TRUE); expect_equal(readRDS(o)$import_share, c(0.25, 0.75)); expect_equal(readRDS(o)$demand_elasticity, c(2.5, 1.5)); unlink(o)
  r <- go("--years", "2001-2004"); expect_true(r$status != 0L); expect_match(r$out, "goes beyond the years the table's run kept", fixed = TRUE); expect_false(file.exists(o))
  run(2000, 2002); r <- go(); expect_true(r$status != 0L); expect_match(r$out, "the trade data cover the table's years               NO", fixed = TRUE); expect_match(r$out, "a check failed -- nothing written", fixed = TRUE); expect_false(file.exists(o))
  run(1990, 1995); r <- go(); expect_match(r$out, "the trade data hold 2001-2004, none of 1990-1995 (x_summary.rds)", fixed = TRUE); unlink(s); r <- go(); expect_match(r$out, "the table's years are not known", fixed = TRUE); expect_false(file.exists(o))
})

test_that("README, card and stage2_country.md: where the ridge weight is missing, and what gamma's level rests on", {
  readme <- generated_docs_text(.yw_root()); card <- .yw_rd("docs", "hf_dataset_card.md"); s2 <-          # patch 0210: with the codebook
    .yw_rd("docs", "methodology", "stage2_country.md")
  expect_match(readme, "`NA` where `gamma_se_status` is `tier3_prior`, `non_converged` or `insufficient_df`; a row at one of \u03b3's extremes (`boundary`, `plateau`) has a weight although it has no standard error.", fixed = TRUE)
  expect_match(card, "missing where `gamma` is that value, where the estimation did not converge and where it had too few moment rows for a variance. |", fixed = TRUE)      # the methodology's own list of columns went with the texts on the run of May 2026 (patch 0204); README has them
  expect_false(grepl("0 none, 1 all; missing without a standard error", card, fixed = TRUE)); expect_false(grepl("are the optimum of the stated objective", s2, fixed = TRUE))
  skip_if_not_installed("jsonlite"); b <- new.env(); for (x in parse(file.path(.yw_root(), "scripts", "build_readme.R"), keep.source = FALSE)) if (is.call(x) && identical(x[[1]], as.name("<-")) && is.call(x[[3]]) && identical(x[[3]][[1]], as.name("function"))) eval(x, b)
  # demand x = b p^-sigma, supply p = x^gamma: how far p rises when b rises by 1%, and the gamma that gives the same rise at another sigma
  rise <- function(g, s) { p <- function(b) stats::uniroot(function(lp) lp - g * (log(b) - s * lp), c(-5, 5), tol = 1e-13)$root; (p(exp(1e-3)) - p(1)) / 1e-3 }
  expect_equal(rise(0.5, 3), 0.2, tolerance = 1e-6); expect_equal(b$same_response_gamma(0.5, 3, c(2.5, 3, 4)), c(0.4, 0.5, 1)); expect_equal(rise(0.4, 2.5), 0.2, tolerance = 1e-6); expect_equal(rise(1, 4), 0.2, tolerance = 1e-6); expect_identical(is.na(b$same_response_gamma(1, 3, c(2.5, 4, 5))), c(FALSE, TRUE, TRUE))
  z <- list(gamma_median = 0.5, sigma_update = list(level_sigma = 3)); expect_match(b$gamma_level_text(z), "without fixing either: behind the median \u03b3, 0.500, stands a price that rises by 0.20% when demand rises by 1%, \u03b3 / (1 + \u03c3\u03b3), and the same rise would mean a \u03b3 of 0.40 at \u03c3 = 2.5 and of 1.00 at \u03c3 = 4.", fixed = TRUE)
  z$gamma_median <- 1; expect_match(b$gamma_level_text(z), "a \u03b3 of 0.67 at \u03c3 = 2.5 and no finite one at \u03c3 = 4.", fixed = TRUE); expect_error(b$gamma_level_text(list(gamma_median = 0.5)), "needs the median gamma and the sigma")
  js <- function(f) jsonlite::fromJSON(file.path(.yw_root(), "results", f), simplifyVector = FALSE); s2b <- js("stage2b_summary.json"); expect_true(grepl(b$gamma_level_text(s2b), readme, fixed = TRUE)); r <- .yw_rd("docs", "known_limitations_record.md")
  expect_match(r, "**The level of \u03b3 depends on \u03c3 as well**", fixed = TRUE); expect_match(b$gamma_level_record(s2b, list(data = list(q1 = list(shrink_wt = list(p50 = 0.9)))), NULL), "(`docs/results/known_truth_eq11.md`, section 11). A level of", fixed = TRUE)
  expect_match(.yw_rd("docs", "results", "known_truth_eq11.md"), "gamma moved by a median 3.6% (p90 48%)", fixed = TRUE)          # the two numbers the record types
})

test_that("Eq. (11)'s error without the price index: by hand, and on a small world", {
  e <- .yw_env("validation/known_truth_eq11_price_index.R"); set.seed(7); x <- data.table::CJ(importer = 1:3, exporter = 1:4, year = 2001:2004)[, `:=`(value = exp(rnorm(.N)), quantity = exp(rnorm(.N)))]
  g <- data.table::CJ(importer = 1:3, exporter = 1:4)[, gamma := 0.2 * importer + 0.1 * exporter]; s <- data.table::data.table(importer = 1:3, sigma = c(2, 3, 4)); r <- e$eq11_rows(x, g, s, 5L)
  expect_equal(nrow(r), 36L); expect_true(all(r$V != r$importer)); expect_true(all(r[, data.table::uniqueN(V), by = .(exporter, importer)]$V1 == 1L)); expect_true(data.table::uniqueN(r$V) > 1L)
  ch <- function(i, j, t, f) { v <- x[importer == i & exporter == j]; f(v[year == t]) - f(v[year == t - 1L]) }; lp <- function(z) log(z$value / z$quantity); lv <- function(z) log(z$value)
  u <- function(i, j, t) { k <- g[importer == i & exporter == j]$gamma; ch(i, j, t, lp) - k / (1 + k) * ch(i, j, t, lv) }; D <- function(i, j, t) ch(i, j, t, lv) + (s$sigma[i] - 1) * ch(i, j, t, lp)
  for (n in c(1L, 17L, 36L)) { a <- r[n]; net <- function(i) D(i, a$exporter, a$year) - mean(vapply(1:4, function(j) D(i, j, a$year), 0))
    expect_equal(a$q, u(a$importer, a$exporter, a$year) - u(a$V, a$exporter, a$year)); expect_equal(a$eps, D(a$importer, a$exporter, a$year) - D(a$V, a$exporter, a$year)); expect_equal(a$eps_net, net(a$importer) - net(a$V)) }
  expect_equal(r[importer == 2L & exporter == 1L]$share[1], x[importer == 2L, .(w = value[exporter == 1L] / sum(value)), by = year][, mean(w)])
  y <- data.table::copy(x)[importer == 2L & year == 2003L, value := value * 3][importer == 2L & year == 2003L, quantity := quantity * 3]; z <- e$eq11_rows(y, g, s, 5L); expect_equal(z$eps_net, r$eps_net); expect_false(isTRUE(all.equal(z$eps, r$eps)))          # what a whole market has in common goes
  w <- .yw_run("--vanilla", "validation/known_truth_eq11_price_index.R", "--sizes", "8", "--worlds", "2", "--draws", "2"); expect_identical(w$status, 0L, info = w$out); expect_match(w$out, "\\| 8 \\| 2 \\| [0-9,]+ \\| [+-][0-9.]+ \\(t ")
})
