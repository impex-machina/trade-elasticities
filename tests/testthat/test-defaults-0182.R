# ============================================================================
# test-defaults-0182.R
#
# (patch 0182) The defaults of v0.16.0 and the way back to v0.15.0's:
#   1. annual x three-year moments, the ridge that goes with them, the search
#      in ln gamma, one gamma_V pass and at most 12 refreshes, one sigma for
#      every cell in the passes and one per product in the finished table;
#   2. the sigma options' defaults follow one another;
#   3. --defaults-of v0.15.0 gives the former ones, and a flag beside it wins;
#   4. the known-truth harnesses, whose records are of v0.15.0's settings, run
#      under them.
# ============================================================================

.d82_cli <- function() { e <- new.env(); for (f in c("utils_general.R", "parse_cli.R", "build_config.R")) sys.source(file.path(locate_source_dir(), f), envir = e); td <- tempdir(); e$cli <- function(...) e$parse_cli(args = c("--data", td, "--out-dir", td, ...)); e }
.d82_keys <- c("stage2_moment_window", "shrinkage_lambda", "stage2a_lambda", "stage2_gradient", "stage2_gamma_v_passes", "stage2_gamma_v_refresh", "stage2_sigma_target", "stage2_sigma_publish", "stage2_sigma_product_k")

test_that("the defaults of v0.16.0", {
  skip_if_not_installed("optparse"); e <- .d82_cli(); o <- e$cli()
  expect_equal(o[.d82_keys], list(stage2_moment_window = 3L, shrinkage_lambda = 0.017, stage2a_lambda = 0.0085, stage2_gradient = "log", stage2_gamma_v_passes = 1L, stage2_gamma_v_refresh = 12L,
                                  stage2_sigma_target = "level", stage2_sigma_publish = "product", stage2_sigma_product_k = 5.3))
  expect_equal(o$stage2_refresh_until, 0.01); expect_true(o$stage2_sticky_lookup); expect_identical(o$stage2_sigma_update_mode, "import"); expect_identical(o$stage2_sigma_update_scope, "2a2b"); expect_identical(o$stage1_moment_window, 1L)
  cfg <- e$build_config(o); expect_identical(cfg$stage2_moment_window, 3L); expect_identical(cfg$stage2_sigma_target, "level"); expect_equal(cfg$shrinkage_lambda, 0.017)
})

test_that("the sigma options' defaults follow one another", {
  skip_if_not_installed("optparse"); e <- .d82_cli(); z <- function(...) unlist(e$cli(...)[c("stage2_sigma_target", "stage2_sigma_publish", "stage2_sigma_product_k")], use.names = FALSE)
  expect_identical(z("--stage2-sigma-update", "off"), c("cell", "passes")); expect_identical(z("--stage2-sigma-target", "cell"), c("cell", "passes")); expect_identical(z("--stage2-sigma-only"), c("level", "passes"))
  expect_identical(z("--stage2-sigma-target", "product"), c("product", "passes", "5.3")); expect_identical(z("--stage2-sigma-publish", "passes"), c("level", "passes")); expect_identical(z("--stage2-sigma-product-k", "4"), c("level", "product", "4"))
})

test_that("--defaults-of v0.15.0 gives that release's defaults, and any flag beside it wins", {
  skip_if_not_installed("optparse"); e <- .d82_cli(); o <- e$cli("--defaults-of", "v0.15.0")
  expect_equal(o[.d82_keys[1:8]], list(stage2_moment_window = 1L, shrinkage_lambda = 0.1, stage2a_lambda = 0.05, stage2_gradient = "numeric", stage2_gamma_v_passes = 3L, stage2_gamma_v_refresh = 8L, stage2_sigma_target = "cell", stage2_sigma_publish = "passes"))
  expect_null(o$stage2_sigma_product_k); expect_identical(o$defaults_of, "v0.15.0"); expect_equal(o$stage2_sigma_shrink_b, 0.146); expect_null(e$cli()$defaults_of)
  for (a in list(c("--stage2-gradient", "log", "--defaults-of", "v0.15.0"), c("--defaults-of=v0.15.0", "--stage2-gradient", "log"))) { p <- do.call(e$cli, as.list(a)); expect_identical(p$stage2_gradient, "log"); expect_identical(p$stage2_moment_window, 1L) }
  expect_error(e$cli("--defaults-of", "v0.9.0"), "takes one release: v0.15.0"); expect_error(e$cli("--defaults-of"), "takes one release"); expect_error(e$cli("--defaults-of", "v0.15.0", "--defaults-of", "v0.15.0"), "takes one release")
  # every option it sets exists, so a renamed flag cannot leave the way back behind
  f <- e$RELEASE_DEFAULTS[["v0.15.0"]]; src <- paste(readLines(file.path(locate_source_dir(), "parse_cli.R"), warn = FALSE), collapse = "\n"); for (k in f[c(TRUE, FALSE)]) expect_match(src, sprintf("c(\"%s\")", k), fixed = TRUE, info = k)
})

test_that("the known-truth harnesses run under the settings their records are of", {
  root <- dirname(locate_source_dir()); rd <- function(f) paste(readLines(file.path(root, "validation", f), warn = FALSE), collapse = "\n")
  expect_match(rd("known_truth_stage2.R"), "defaults_of = \"v0.15.0\")", fixed = TRUE); for (f in c("known_truth_sigma_track.R", "known_truth_eq11_worlds.R")) expect_match(rd(f), "\"--defaults-of\", \"v0.15.0\"", fixed = TRUE, info = f)
  for (f in c("known_truth_stage2_arms.R", "known_truth_sigma_update.R", "known_truth_sigma_se.R")) expect_match(rd(f), "stop(\"add --defaults-of v0.15.0", fixed = TRUE, info = f)
  expect_match(rd("known_truth_release.R"), "defaults_of = NULL", fixed = TRUE)                       # the release's own record runs under today's
})

test_that("the restart and convergence sentences on a table that needed no restart", {
  skip_if_not_installed("jsonlite"); root <- dirname(locate_source_dir()); e <- new.env(parent = globalenv())
  for (x in parse(file.path(root, "scripts", "build_readme.R"), keep.source = FALSE)) if (is.call(x) && identical(x[[1]], as.name("<-")) && is.call(x[[3]]) && identical(x[[3]][[1]], as.name("function"))) eval(x, e)
  p <- function(key, d) list(data = d, key = key, fresh = TRUE, vintage = "v0.16.0")
  expect_match(e$convergence_clause(p("stage2b_convergence_census_v0160", list(census = list(n_nonconverged = 0L, n_estimated = 10L, n_cells_nonconverged = 0L, n_cells_estimated = 211313L)))),
               " The cell optimizer converged on every one of the 211,313 fitted cells (`docs/results/stage2b_convergence_census_v0160.md`).", fixed = TRUE)
  expect_match(e$fallback_clause(p("stage2_fallback_census_v0160", list(n_cells = 0L))), "On the shipped table no cell needed the restart (`docs/results/stage2_fallback_census_v0160.md`).", fixed = TRUE)
  # the census without a table to read: --csv none
  td <- tempfile("te_r182f_"); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE); f <- function(x) shQuote(file.path(td, x))
  o <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), c(shQuote(file.path(root, "analysis", "stage2_fallback_census.R")), "--csv", "none", "--out", f("f.json"), "--md", f("f.md")), stdout = TRUE, stderr = TRUE))
  expect_true(file.exists(file.path(td, "f.json")), info = paste(utils::tail(o, 5), collapse = "\n"))
  expect_identical(jsonlite::fromJSON(file.path(td, "f.json"))$n_cells, 0L); expect_match(paste(readLines(file.path(td, "f.md")), collapse = " "), "No cell of the run's last pass needed the Nelder-Mead restart", fixed = TRUE)
})

test_that("the record of the released configuration at known truth: its table is the mean of its runs", {
  skip_if_not_installed("jsonlite"); root <- dirname(locate_source_dir()); k <- jsonlite::fromJSON(file.path(root, "results", "known_truth_release.json")); r <- k$runs
  expect_identical(k$meta$flags, "--shrinkage-lambda 0.04 --stage2a-lambda 0.02"); expect_identical(sort(unique(r$arm)), c("published", "release")); expect_true(all(c("baci", "none") %in% r$error))
  z <- r[r$arm == "release" & r$error == "baci", ]; expect_identical(nrow(z), 3L); expect_true(all(z$refreshes > 0))
  md <- paste(readLines(file.path(root, "docs", "results", "known_truth_release.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_match(md, sprintf("| v0.16.0's configuration, with BACI's kind of error (3) | %.2f | %.2f | %.2f |", mean(z$products_sigma_r), mean(z$products_gamma_r), mean(z$products_tariff_r)), fixed = TRUE)
})

test_that("what a product's sigma may be read as follows the comparison with CEPII's elasticities, and says nothing without one", {
  root <- dirname(locate_source_dir()); e <- new.env(parent = globalenv())
  for (x in parse(file.path(root, "scripts", "build_readme.R"), keep.source = FALSE)) if (is.call(x) && identical(x[[1]], as.name("<-")) && is.call(x[[3]]) && identical(x[[3]][[1]], as.name("function"))) eval(x, e)
  z <- function(r, s, lo, hi) list(reading = r, products = list(products = 1200L, spearman = s, lo = lo, hi = hi)); none <- e$sigma_meaning_sentence(NULL)
  expect_match(none, "for want of a comparison with an independent source", fixed = TRUE); expect_identical(e$sigma_meaning_sentence(z("NOT READ", NULL, NULL, NULL)), none)      # fewer than ten products in common
  expect_match(e$sigma_meaning_sentence(z("SUBSTITUTION", 0.41, 0.35, 0.47)), "0.41 (95% interval 0.35 to 0.47, 1,200 products; `docs/results/sigma_cepii_check.md`). So a higher \u03c3 can be read as easier substitution between origins.", fixed = TRUE)
  w <- e$sigma_meaning_sentence(z("SUBSTITUTION", 0.21, 0.15, 0.27)); expect_match(w, "goes only weakly with CEPII", fixed = TRUE); expect_match(w, "at most a loose sign", fixed = TRUE)   # an interval above zero is no sign of size
  expect_match(e$sigma_meaning_sentence(z("REPRODUCES ONLY", 0.02, -0.04, 0.08)), "not as its ease of substitution", fixed = TRUE)
})
