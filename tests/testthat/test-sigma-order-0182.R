# ============================================================================
# test-sigma-order-0182.R
#
# (patch 0182) What the products' sigma measures: their order against outside
# measures of substitution, the error in their unit values, and panels at known
# truth whose products differ in how volatile their shocks are.
#
# Locks:
#   1. analysis/unit_value_error_by_product.R recovers a known share of one-year
#      error, over four consecutive years only;
#   2. analysis/sigma_order_census.R: the partial rank correlation, Rauch's
#      classes by HS4, the rule's readings, the comparison at face value;
#   3. the simulator's shock_good_sd leaves sigma and gamma as they are, and
#      validation/known_truth_shock_variances.R reads its rules as written;
#   4. the records are the real ones, and README and record say what they say.
# ============================================================================

.so_root <- function() dirname(locate_source_dir())
.so_env <- function(f) { e <- new.env(parent = globalenv()); for (x in parse(file.path(.so_root(), f), keep.source = FALSE)) if (is.call(x) && identical(x[[1]], as.name("<-")) && (is.call(x[[3]]) && identical(x[[3]][[1]], as.name("function")) || grepl("^KSV_", as.character(x[[2]])[1]))) eval(x, e); e }
.so_js <- function(f) jsonlite::fromJSON(file.path(.so_root(), "results", f), simplifyVector = FALSE)
.so_rd <- function(...) paste(readLines(file.path(.so_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")

test_that("a product's share of one-year error is recovered, from four consecutive years only", {
  skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); u <- .so_env("analysis/unit_value_error_by_product.R")
  set.seed(1); d <- CJ(good = 101:102, importer = 1:20, exporter = 21:50, year = 1995:2020); s <- c(0.2, 0.3); e <- c(0.2, 0.1)                       # lasting changes and errors of known size
  d[, lp := cumsum(rnorm(.N, 0, s[good[1] - 100L])) + rnorm(.N, 0, e[good[1] - 100L]), by = .(good, importer, exporter)]; d[, `:=`(quantity = 1, cusval = exp(lp))]
  z <- u$uvp_by_product(d, trim = Inf); expect_equal(z$error_share, 2 * e^2 / (s^2 + 2 * e^2), tolerance = 0.05); expect_identical(z$rows, rep(20L * 30L * 23L, 2L)); expect_identical(z$pairs, rep(600L, 2L))
  g <- d[!(year == 2005L)]; expect_identical(u$uvp_by_product(g, trim = Inf)$rows, rep(20L * 30L * (7L + 12L), 2L))                                     # no change across the gap
  expect_null(u$uvp_by_product(d[exporter < 24L])); expect_lt(u$uvp_by_product(d, trim = 0.5)$rows[1], z$rows[1])
})

test_that("order census: partial rank correlation, Rauch's classes, the rule, the comparison at face value", {
  skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); u <- .so_env("analysis/sigma_order_census.R")
  set.seed(2); g <- rnorm(2000); a <- g + rnorm(2000); b <- g + rnorm(2000); expect_gt(u$soc_rank(a, b), 0.4); expect_lt(abs(u$soc_partial(a, b, g)), 0.1); expect_equal(u$soc_rank(a, exp(a)), 1)
  h <- u$soc_rauch(data.table(HS0_4d = c("0101", "0101", "0102", "0102", "0103"), SITC2_4d = c("1", "2", "1", "3", "3")), data.table(SITC2 = c("1", "2", "3"), CON = c("w", "r", "n")))
  expect_equal(h[order(good)]$homogeneous, c(1, 0.5, 0)); expect_equal(h[order(good)]$exchange, c(0.5, 0.5, 0)); expect_identical(h[order(good)]$class, c("reference price", "mixed", "differentiated"))
  s <- function(err_hi, dg_hi) list(err = list(hi = err_hi), diff_given = list(hi = dg_hi)); r <- function(a, b) u$soc_reading(list(cepii = a, rauch = b))
  expect_identical(r(s(-0.1, 0.01), s(-0.1, 0.02)), "ERROR"); expect_identical(r(s(-0.1, -0.01), s(0.1, -0.02)), "LOST"); expect_identical(r(s(-0.1, -0.01), s(-0.1, 0.02)), "MIXED"); expect_identical(r(s(0.1, 0.01), s(-0.1, 0.02)), "MIXED")
  expect_identical(r(s(-0.1, 0.01), NULL), "NOT READ"); expect_null(u$soc_one(data.table(old = 1:10, new = 1:10, err = 1:10, y = 1:10)))
  x <- data.table(new = exp(rnorm(300, 1, 0.3))); x[, `:=`(old = exp(rnorm(300, 1, 0.3)), y = 2 * new)]; f <- u$soc_face(x, draws = 50L)
  expect_equal(f$skill_new$est, 1); expect_equal(f$slope_new$est, 1); expect_lt(f$skill_old$est, 0)                                                      # the same differences at another level; differences of the right size and no link
})

test_that("the simulator: products' shock volatility is drawn apart from sigma and gamma; the rules are read as written", {
  skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); b <- .so_env("validation/synthetic_baci.R"); u <- .so_env("validation/known_truth_shock_variances.R")
  mk <- function(s) { d <- tempfile("so_"); on.exit(unlink(d, recursive = TRUE)); t <- b$make_synthetic_baci_dir(d, n_goods = 3L, countries = c(842L, 276L, 392L, 156L, 251L), years = 2000:2006, seed = 5L, shock_good_sd = s); list(t = t, f = fread(file.path(d, "BACI_HS92_Y2006_V202601.csv"))) }
  p <- mk(0); q <- mk(0.25); expect_equal(p$t$sigma, q$t$sigma); expect_equal(p$t$gamma, q$t$gamma); expect_true(all(p$t$meta$demand_shock_effects == 0)); expect_true(all(q$t$meta$supply_shock_effects != 0)); expect_false(isTRUE(all.equal(p$f$v, q$f$v)))
  tr <- list(sigma = CJ(importer = 1:9, good = c("0101", "0102", "0103")), meta = list(demand_shock_effects = c(`0101` = 0.1, `0102` = 0.2, `0103` = 0.4), supply_shock_effects = c(`0101` = 0, `0102` = 0, `0103` = 0))); tr$sigma[, sigma_true := 1 + as.integer(good) - 100]
  pr <- tr$sigma[, .(importer, good = as.integer(good), sigma = 1 + 1.1 * (sigma_true - 1), status = "ok")]; pr[1, `:=`(sigma = 50, status = "ceiling")]; z <- u$ksv_score(pr, tr)
  expect_equal(z$level_error, log(1.1)); expect_equal(z$r, 1); expect_equal(z$rank_r, 1); expect_equal(z$at_cap, 1 / 27); expect_equal(z$sd_solved, z$sd_true); expect_gt(z$with_demand_less_supply, 0.9)
  x <- function(fl, new, old) data.table(panel = c("flat", "flat", rep(c("diff", "prop"), each = 4)), seed = c(1L, 2L, rep(c(1L, 1L, 2L, 2L), 2)), arm = c("new", "new", rep(c("new", "old"), 4)), sd_solved = fl, r = 0.7, rank_r = c(NA, NA, rep(c(new, old), 4)))
  expect_identical(u$ksv_reading(x(0.22, 0.7, 0.5))$spread, "SPURIOUS"); expect_identical(u$ksv_reading(x(0.12, 0.7, 0.5))$spread, "CLEAN"); expect_identical(u$ksv_reading(x(0.17, 0.7, 0.5))$spread, "PARTLY")
  expect_identical(u$ksv_reading(x(0.17, 0.5, 0.5))$proportional, "EXPLAINS"); expect_identical(u$ksv_reading(x(0.17, 0.53, 0.5))$proportional, "UNDECIDED"); expect_identical(u$ksv_reading(x(0.17, 0.7, 0.5))$proportional, "DOES NOT")
  expect_identical(unlist(u$ksv_reading(x(0.17, 0.7, 0.5)[panel == "diff"])[c("spread", "proportional")], use.names = FALSE), rep("NOT READ", 2))
})

test_that("the records are the real ones, and README and record say what they say", {
  skip_if_not_installed("jsonlite"); so <- .so_js("sigma_order_census.json"); sv <- .so_js("known_truth_shock_variances.json"); ce <- .so_js("sigma_cepii_check.json"); n <- function(x) sprintf("%.2f", as.numeric(x$est))
  expect_length(sv$runs, 10L); expect_identical(unlist(sv$meta$seeds), c(20261021L, 20261022L)); expect_gt(so$orders$cepii$products, 1000L); expect_gt(so$orders$rauch$products, 1000L); expect_equal(as.numeric(so$orders$cepii$new$est), as.numeric(ce$products$spearman), tolerance = 1e-6)
  e <- utils::read.csv(file.path(.so_root(), "docs", "results", "unit_value_error_by_product.csv"), colClasses = c(good = "character")); expect_gt(nrow(e), 1200L); expect_true(all(nchar(e$good) == 4L)); expect_gt(mean(e$error_share > 0 & e$error_share < 1), 0.99); expect_equal(unname(stats::quantile(e$error_share, 0.5)), as.numeric(so$described$q[[2]]), tolerance = 0.01)
  b <- .so_env("scripts/build_readme.R"); expect_identical(b$sigma_outside_text(NULL, NULL, NULL), b$sigma_meaning_sentence(NULL)); expect_identical(b$sigma_order_record(NULL, sv), "")
  w <- so; w$reading <- "LOST"; expect_error(b$sigma_outside_text(ce, w, sv), "has to be written again"); w <- sv; w$reading$spread <- "CLEAN"; expect_error(b$sigma_outside_text(ce, so, w), "has to be written again")
  x <- b$sigma_outside_text(ce, so, sv); readme <- .so_rd("README.md"); expect_true(grepl(x, readme, fixed = TRUE)); expect_match(x, "a loose guide to substitution, not as a ranking", fixed = TRUE)
  for (k in c(n(so$orders$cepii$new), n(so$orders$rauch$new), sprintf("against %s and %s for v0.15.0", n(so$orders$cepii$old), n(so$orders$rauch$old)))) expect_true(grepl(k, x, fixed = TRUE), info = k)
  expect_true(grepl(trimws(b$sigma_order_record(so, sv)), .so_rd("docs", "known_limitations_record.md"), fixed = TRUE)); expect_match(b$sigma_order_record(so, sv), "for exchange-traded, ", fixed = TRUE); expect_false(grepl("can be read as easier substitution", readme, fixed = TRUE)); expect_match(.so_rd("docs", "hf_dataset_card.md"), "to compare products, as a loose guide and not as a ranking", fixed = TRUE); expect_match(.so_rd("docs", "releases.md"), "read a product's σ as a loose guide", fixed = TRUE)
  expect_match(.so_rd("docs", "results", "sigma_order_census.md"), sprintf("**%s.**", so$reading), fixed = TRUE); expect_match(.so_rd("docs", "results", "known_truth_shock_variances.md"), sprintf("**%s.**", sv$reading$spread), fixed = TRUE)
  skip_if_not_installed("data.table"); u <- .so_env("validation/known_truth_shock_variances.R"); r <- u$ksv_reading(data.table::rbindlist(sv$runs, fill = TRUE)); expect_identical(r$spread, sv$reading$spread); expect_identical(r$proportional, sv$reading$proportional)
  expect_identical(b$sigma_order_record(so, NULL), "")
})
