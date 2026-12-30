# ============================================================================
# test-second-update-0182.R
#
# (patch 0182) Sigma is solved once per run. validation/known_truth_sigma_second_update.R
# measures at known truth what a second solution would do.
#
# Locks:
#   1. the level's error and the products' are read against the truth of the
#      same cells, cells at a bound left out of the solutions;
#   2. the rule's three readings, and none with fewer than three panels;
#   3. the record is the real one, its reading leaves the pipeline as it is, and
#      the README says what a second solution would give.
# ============================================================================

.su_root <- function() dirname(locate_source_dir())
.su_env <- function(f) { e <- new.env(parent = globalenv()); for (x in parse(file.path(.su_root(), f), keep.source = FALSE)) if (is.call(x) && identical(x[[1]], as.name("<-")) && is.call(x[[3]]) && identical(x[[3]][[1]], as.name("function"))) eval(x, e); e }

test_that("a solution is read against the truth of its own cells", {
  skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); u <- .su_env("validation/known_truth_sigma_second_update.R")
  tr <- CJ(importer = 1:20, good = 101:104); tr[, yt := log(1 + (good - 100) / 2)]; p <- tr[, .(importer = as.character(importer), good = as.character(good), sigma = 1 + exp(yt + 0.1), status = "ok")]
  z <- u$ktu_level(p, tr); expect_equal(z$level_error, 0.1); expect_equal(z$products_r, 1); expect_equal(z$products_error, 0.1); expect_equal(z$at_cap, 0)
  p[1:8, `:=`(sigma = 50, status = "ceiling")]; z <- u$ktu_level(p, tr); expect_equal(z$at_cap, 0.1); expect_equal(z$products_error, 0.1)      # the cap does not enter a product's median
  expect_true(is.na(u$ktu_level(p[, sigma := 3], tr)$products_r))
})

test_that("the rule: harmful, warranted, no difference, not read", {
  skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); u <- .su_env("validation/known_truth_sigma_second_update.R")
  l <- function(a, b, n = 3L) rbind(data.table(seed = seq_len(n), solution = "first", level_error = a), data.table(seed = seq_len(n), solution = "again", level_error = b))
  s <- function(lv = c(0.3, 0.2), r = c(0.8, 0.8)) data.table(seed = rep(1:3, 2), arm = rep(c("u1", "u2"), each = 3), sigma_err = 0.25, products_tariff_level = rep(lv, each = 3), products_sigma_r = rep(r, each = 3), products_gamma_r = 0.5, products_tariff_r = 0.7)
  expect_identical(u$ktu_reading(l(0.02, 0.13), s())$reading, "HARMFUL"); expect_identical(u$ktu_reading(l(-0.20, -0.05), s())$reading, "WARRANTED"); expect_identical(u$ktu_reading(l(0.02, 0.04), s())$reading, "NO DIFFERENCE")
  expect_identical(u$ktu_reading(l(-0.20, -0.05), s(r = c(0.8, 0.7)))$reading, "NO DIFFERENCE"); expect_identical(u$ktu_reading(l(c(-0.2, -0.2, 0.01), c(-0.05, -0.05, 0.03)), s())$reading, "NO DIFFERENCE")      # worse products; worse in one panel
  expect_identical(u$ktu_reading(l(0, 0.2, 2L), s())$reading, "NOT READ")
})

test_that("the record is the real one, sigma stays solved once, and the README says what a second solution would give", {
  skip_if_not_installed("jsonlite"); root <- .su_root(); d <- jsonlite::fromJSON(file.path(root, "results", "known_truth_sigma_second_update.json"), simplifyVector = FALSE)
  expect_identical(unlist(d$meta$seeds), c(20261021L, 20261022L, 20261023L)); expect_null(d[["rehearsal"]]); expect_true(d$rule$reading %in% c("HARMFUL", "NO DIFFERENCE")); expect_identical(as.integer(d$rule$worlds), 3L)
  md <- paste(readLines(file.path(root, "docs", "results", "known_truth_sigma_second_update.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n"); expect_match(md, sprintf("**A second update: %s.**", d$rule$reading), fixed = TRUE)
  b <- .su_env("scripts/build_readme.R"); expect_identical(b$second_update_sentence(NULL), ""); x <- b$second_update_sentence(d); w <- d; w$rule$reading <- "WARRANTED"; expect_error(b$second_update_sentence(w), "solves sigma once")
  expect_match(x, sprintf("would be %.2f instead of %.2f", d$baci_2pct$level_again, d$baci_2pct$level_first), fixed = TRUE)
  readme <- paste(readLines(file.path(root, "README.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n"); expect_true(grepl(trimws(x), readme, fixed = TRUE))
  skip_if_not_installed("optparse"); e <- new.env(parent = globalenv()); for (f in c("utils_general.R", "parse_cli.R")) sys.source(file.path(root, "R", f), envir = e); td <- tempdir()
  expect_identical(as.integer(e$parse_cli(args = c("--data", td, "--out-dir", td))$stage2_sigma_update_passes), 1L)
})

test_that("BACI's own two levels come from the run on 2% of the products, or stay as the record has them (patch 0204)", {
  skip_if_not_installed("data.table"); skip_if_not_installed("jsonlite"); suppressPackageStartupMessages(library(data.table)); root <- .su_root(); u <- .su_env("validation/known_truth_sigma_second_update.R")
  d <- jsonlite::fromJSON(file.path(root, "results", "known_truth_sigma_second_update.json"), simplifyVector = FALSE)$baci_2pct; b <- u$ktu_baci(root); expect_equal(b$level_first, d$level_first); expect_equal(b$level_again, d$level_again)
  run <- tempfile("full_"); dir.create(run); on.exit(unlink(run, recursive = TRUE)); expect_error(u$ktu_baci(root, run), "no list of sigma's passes"); fwrite(data.table(update_pass = 1:2, level_sigma = c(3.6, 4.2)), file.path(run, "x_sigma_update_passes.csv"))
  b <- u$ktu_baci(root, run); expect_identical(b$level_first, 3.6); expect_equal(b$level_again, d$level_again); expect_null(u$ktu_baci(root, json = file.path(run, "none.json")))
})
