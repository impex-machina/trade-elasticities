# ============================================================================
# test-elasticities-0188.R
#
# (patch 0188) sigma is one number per product and gamma is an inverse: neither
# says by itself what an importer and an exporter face. Since v0.16.1 the table
# starts with three elasticities under plain names, and README and dataset card
# open with which number varies by what and how the names work.
#   1. the formulas are the slopes of the paper's demand and supply equations
#      (Eqs. (1)-(3));
#   2. import_shares() and attach_elasticities() on a table done by hand;
#   3. scripts/add_elasticities.R: adds the columns to an existing table, writes
#      nothing when a check fails;
#   4. the runner attaches them before it sets the products' sigma, and a new
#      sigma in a table takes them along;
#   5. the summary file and analysis/elasticities_census.R by hand;
#   6. the names: three columns end in _elasticity, the product table has them
#      too, and no name but one documented as an ingredient mixes the letters;
#   7. README and card: the same table and the same naming rule, every column
#      described, the card's numbers are the results', the levels the table's;
#   8. release v0.16.1: the card's entry, and censuses that did not move.
# ============================================================================

.de_root <- function() dirname(locate_source_dir())
.de_rd <- function(...) paste(readLines(file.path(.de_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
.de_u <- function(...) { skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); e <- new.env(); for (f in c("R/utils_general.R", ...)) sys.source(file.path(.de_root(), f), envir = e); e$.datatable.aware <- TRUE; e }
.de_flows <- function() data.table::data.table(year = rep(2000:2001, each = 6), good = c("0101", "0101", "0101", "0101", "8703", "8703"), importer = c(4L, 4L, 4L, 8L, 4L, 4L), exporter = c(1L, 2L, 3L, 1L, 1L, 2L),
                                               cusval = c(60, 20, 10, 5, 3, 1, 40, 30, 40, 5, 3, 1), quantity = 1)
.de_table <- function() data.table::data.table(exporter = c("1", "2", "1", "1", "2"), importer = c("4", "4", "8", "4", "4"), good = c("0101", "0101", "0101", "8703", "8703"), total_trade = c(90, 50, 10, 6, 2), sigma = c(3, 3, 3, 5, 5), gamma = c(0.5, 0.25, 2, 1, 0.8))
.de_card_rows <- function(which_one = 1:2) {          # the card's column tables: column -> level; 1 the main table, 2 the supply file (patch 0196)
  L <- strsplit(.de_rd("docs", "hf_dataset_card.md"), "\n", fixed = TRUE)[[1]]; i <- which(L == "| Column | One value per | Meaning |"); expect_length(i, 2L)
  x <- unlist(lapply(i[which_one], function(j) { M <- L[(j + 2L):length(L)]; M[seq_len(which(!startsWith(M, "|"))[1L] - 1L)] })); x <- strsplit(x, " | ", fixed = TRUE)
  k <- lapply(x, function(v) regmatches(v[1], gregexpr("[a-z0-9_]+(?=`)", v[1], perl = TRUE))[[1]]); stats::setNames(rep(vapply(x, `[`, "", 2L), lengths(k)), unlist(k))
}

test_that("the formulas are the slopes of the paper's demand and supply equations", {
  set.seed(4); for (s in c(1.4, 2.9, 5)) {
    b <- runif(5, 0.2, 3); p <- runif(5, 0.5, 2); E <- 70
    x <- function(p) E * b * p^(-s) * sum(b * p^(1 - s))^((s - 1) / (1 - s))          # Eq. (2), with P^(sigma - 1)
    share <- p * x(p) / sum(p * x(p)); expect_equal(sum(p * x(p)), E)
    slope <- vapply(1:5, function(v) { h <- 1e-5; up <- dn <- p; up[v] <- p[v] * exp(h); dn[v] <- p[v] * exp(-h); -(log(x(up)[v]) - log(x(dn)[v])) / (2 * h) }, 0)
    expect_equal(slope, s - (s - 1) * share, tolerance = 1e-6)
    expect_equal(-(log(x(p * exp(1e-5))) - log(x(p * exp(-1e-5)))) / 2e-5, rep(1, 5), tolerance = 1e-6)          # every exporter 1% dearer: the importer buys 1% less of each
  }
  for (g in c(0.05, 0.8, 11)) { ship <- function(p) (p / exp(0.3))^(1 / g); expect_equal(ship(2)^g * exp(0.3), 2); expect_equal((log(ship(2 * exp(1e-5))) - log(ship(2 * exp(-1e-5)))) / 2e-5, 1 / g, tolerance = 1e-6) }          # Eq. (3): p = exp(eta) x^gamma
  u <- .de_u(); expect_equal(1 / u$optimal_tariff(rep(0.8, 3), 3, c(5, 1, 9)), 1 / 0.8); ot <- u$optimal_tariff(c(0.4, 0.8, 2), 3, c(5, 1, 9)); expect_true(ot > 0.4 && ot < 2)          # opt_tariff averages the exporters' gammas: the inverse supply elasticity they add up to
})

test_that("shares and elasticities on a table done by hand", {
  e <- .de_u(); f <- .de_flows(); s <- e$import_shares(f); t <- .de_table()
  expect_equal(s[good == 101L & importer == 4L][order(exporter)]$import_share, c(100, 50, 50) / 200); expect_true(all(s[, sum(import_share), by = .(importer, good)]$V1 == 1)); expect_identical(vapply(s[, .(importer, exporter, good)], class, ""), c(importer = "integer", exporter = "integer", good = "integer"))
  x <- e$attach_elasticities(t, s)          # exporter 3 has no row in the table and counts in the total; keys are text here, numbers there
  expect_equal(x$import_share, c(0.5, 0.25, 1, 0.75, 0.25)); expect_equal(x$demand_elasticity, c(2, 2.5, 1, 2, 4)); expect_equal(x$supply_elasticity, c(2, 4, 0.5, 1, 1.25)); expect_identical(x$substitution_elasticity, t$sigma)
  expect_identical(names(x), c("importer", "exporter", "good", "substitution_elasticity", "demand_elasticity", "supply_elasticity", "import_share", "total_trade", "sigma", "gamma")); expect_identical(names(t), names(.de_table())); expect_identical(x[, names(t), with = FALSE], t)
  y <- data.table::copy(x)[good == "0101", sigma := 7]; y <- e$attach_elasticities(y); expect_equal(y$import_share, x$import_share); expect_equal(y$demand_elasticity, c(4, 5.5, 1, 2, 4)); expect_equal(y$substitution_elasticity, c(7, 7, 7, 5, 5)); expect_equal(y$supply_elasticity, x$supply_elasticity); expect_identical(names(y), names(x))          # a new sigma, the same shares
  z <- e$attach_elasticities(rbind(t, data.table::data.table(exporter = "9", importer = "4", good = "0101", total_trade = 1, sigma = 3, gamma = NA)), s); expect_true(is.na(z$import_share[6]) && is.na(z$demand_elasticity[6]) && is.na(z$supply_elasticity[6]) && !anyNA(z$import_share[1:5]))
  expect_error(e$attach_elasticities(t), "missing columns: import_share"); expect_error(e$import_shares(f[, !"cusval"]), "missing columns: cusval")
})

test_that("the script for an existing table: every check, and nothing written when one fails", {
  e <- .de_u("scripts/add_elasticities.R"); s <- e$import_shares(.de_flows()); t <- e$finalize_saved_output(.de_table()[, sigma_gamma := 3.5])
  r <- e$add_elasticities(t, s, 2000:2001, c(2000L, 2001L)); expect_true(all(r$checks)); expect_length(r$checks, 8L); expect_equal(r$covered, 168 / 218); expect_equal(r$markets, 3L)
  expect_identical(setdiff(names(r$table), names(t)), c("substitution_elasticity", "demand_elasticity", "supply_elasticity", "import_share", "sigma_used_for_gamma")); expect_identical(setdiff(names(t), names(r$table)), "sigma_gamma"); expect_identical(r$table$sigma_used_for_gamma, t$sigma_gamma)          # v0.16.0's name goes
  no <- function(t, y = 2000:2001, s0 = s) names(which(!e$add_elasticities(t, s0, y, c(2000L, 2001L))$checks))
  expect_identical(no(data.table::copy(t)[1, sigma := 3.1]), "sigma is one number per product, above 1"); expect_identical(no(t, 2000L), "the trade data cover the table's years")
  expect_identical(no(data.table::copy(t)[1, total_trade := 1000]), "every pair is in them, with its total_trade or more"); expect_true("every pair is in them, with its total_trade or more" %in% no(data.table::copy(t)[1, exporter := "77"])); expect_true("every published row has a gamma above 0" %in% no(data.table::copy(t)[1, gamma := 0]))
  d <- tempfile("de"); dir.create(d); on.exit(unlink(d, recursive = TRUE)); a <- file.path(d, "t.rds"); b <- file.path(d, "out.rds"); rc <- file.path(d, "raw_cache.rds"); saveRDS(t, a); saveRDS(.de_flows(), rc)
  run <- function(...) { old <- setwd(.de_root()); on.exit(setwd(old)); out <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), c("--vanilla", "scripts/add_elasticities.R", "--raw-cache", shQuote(rc), "--in", shQuote(a), "--out", shQuote(b), ...), stdout = TRUE, stderr = TRUE)); list(out = paste(out, collapse = "\n"), status = if (is.null(attr(out, "status"))) 0L else attr(out, "status")) }
  w <- run("--years", "1999-2001"); expect_true(w$status != 0L); expect_match(w$out, "a check failed -- nothing written", fixed = TRUE); expect_false(file.exists(b))
  w <- run("--years", "2000-2001"); expect_identical(w$status, 0L, info = w$out); expect_match(w$out, "its exporters supply 77.1% of the imports of its 3 markets", fixed = TRUE); expect_equal(readRDS(b), r$table, ignore_attr = TRUE)
})

test_that("the runner attaches the columns, and a new sigma takes the elasticity along", {
  L <- readLines(file.path(.de_root(), "scripts", "run_estimation.R"), warn = FALSE, encoding = "UTF-8")
  at <- grep("attach_elasticities(country_results, import_shares(year_window(raw_cache, config_country$minyear, config_country$maxyear)))", L, fixed = TRUE); track <- grep("apply_sigma_track(country_results", L, fixed = TRUE); save <- grep("saveRDS(finalize_saved_output(country_results), country_file)", L, fixed = TRUE)
  expect_length(at, 1L); expect_true(at < min(track) && max(track) < max(save))          # before the step that sets the products' sigma, which recomputes it (test-sigma-publish-0181.R: the table before that step is a run without it)
  e <- .de_u("R/sigma_update.R"); t <- .de_table()[, `:=`(tier = 1L, convergence = 0L, avg_trade = total_trade, opt_tariff = NA_real_, opt_tariff_all = NA_real_, opt_tariff_total = NA_real_, sigma_source = "updated_import", sigma_update = sigma, trim_reason = NA_character_)]; e$recompute_opt_tariff(t)
  t <- e$attach_elasticities(t, e$import_shares(.de_flows())); prof <- data.table::data.table(importer = c(4L, 8L, 4L), good = c(101L, 101L, 8703L), sigma = c(4, 6, 3), status = "ok", sigma_shrunk = c(4, 6, 3))
  x <- e$apply_sigma_track(t, prof, target = "product", product_k = 1)$table; expect_false(isTRUE(all.equal(x$sigma, t$sigma))); expect_equal(x$import_share, t$import_share); expect_equal(x$demand_elasticity, x$sigma - (x$sigma - 1) * x$import_share); expect_identical(x$substitution_elasticity, x$sigma); expect_identical(x$supply_elasticity, t$supply_elasticity); expect_identical(x$sigma_used_for_gamma, t$sigma)
  y <- e$apply_sigma_track(t[, !c("substitution_elasticity", "demand_elasticity", "supply_elasticity", "import_share")], prof, target = "product", product_k = 1)$table; expect_false("demand_elasticity" %in% names(y))          # a table without the columns stays without
})

test_that("the summary counts the sigmas a table holds, and starts with the elasticities", {
  e <- .de_u("R/iteration_helpers.R", "R/output_paths.R", "R/summary.R"); t <- e$attach_elasticities(.de_table(), e$import_shares(.de_flows()))[, `:=`(tier = 1L, convergence = 0L, opt_tariff = 0.4)]; expect_identical(e$n_sigma_values(t), 2L)
  cfg <- list(filepath = "BACI_HS92_V202601", agg_level = "hs4", minyear = 1995, maxyear = NULL, min_exporters = 2, min_destinations = 2, min_periods = 3, uv_outlier_threshold = 2, tail_trim_pct = 0.005, sigma_V_default = 3, gamma_V_default = 0.7, sigma_start = 3, gamma_start = 0.7, use_regions = FALSE)
  txt <- function(x) { f <- tempfile(); on.exit(unlink(f)); utils::capture.output(e$write_summary_text(e$build_summary(x, cfg, scope = "country"), f)); paste(readLines(f, warn = FALSE), collapse = "\n") }
  a <- txt(t); expect_match(a, "Values of sigma:      2 (one per product, the same for every importer and exporter)", fixed = TRUE)
  for (x in c("    substitution_elasticity  Median=3.000  IQR=[3.000, 5.000]  one per product", "    demand_elasticity        Median=2.000  IQR=[2.000, 2.500]  one per importer x exporter x product", "    supply_elasticity        Median=1.250  IQR=[1.000, 2.000]  one per importer x exporter x product", "what an importer faces: 1 / gamma")) expect_match(a, x, fixed = TRUE)
  b <- txt(data.table::copy(t)[importer == "8", `:=`(sigma = 3.4, substitution_elasticity = 3.4)]); expect_match(b, "Values of sigma:      3 (one per importer x product)", fixed = TRUE); expect_match(b, "IQR=[3.000, 5.000]  one per importer x product", fixed = TRUE); expect_false(grepl("one number per product", b, fixed = TRUE))          # a table with a sigma per cell
  expect_false(grepl("_elasticity  ", txt(t[, !c("substitution_elasticity", "demand_elasticity", "supply_elasticity", "import_share")]), fixed = TRUE))
})

test_that("the census on a table done by hand", {
  e <- .de_u("R/country_table.R", "analysis/elasticities_census.R"); t <- e$attach_elasticities(.de_table(), e$import_shares(.de_flows()))[, `:=`(tier = c(1L, 1L, 3L, 1L, 1L), convergence = c(0L, 0L, -1L, 0L, 0L), trim_reason = NA_character_, opt_tariff = c(1, 1, 2, 3, 3), sigma_used_for_gamma = 3.5, obj_value = c(7, NA, 8, 9, 9), empty = NA_real_)]
  t <- rbind(t, data.table::copy(t)[1][, `:=`(exporter = "3", trim_reason = "gamma_hi", gamma = 99, supply_elasticity = 1 / 99, sigma_used_for_gamma = 9)]); t[exporter == "3", `:=`(good = "8703", import_share = 0, demand_elasticity = 5, substitution_elasticity = 5, sigma = 5, total_trade = 0, sigma_stage1 = 7)]; x <- e$elasticities_census(t, c(e$MAIN_COLUMNS, "empty"))
  expect_equal(c(x$n_rows, x$n_supply), c(6, 5)); expect_equal(x$rows$demand_p90, stats::quantile(c(t$demand_elasticity[1:5], 5), 0.9, names = FALSE)); expect_identical(unlist(x$levels[c("sigma_used_for_gamma", "trim_reason", "sigma_stage1")]), c(sigma_used_for_gamma = "table", trim_reason = "none", sigma_stage1 = "table"))          # (patch 0196) a flagged row counts on the demand side, not on the supply side
  y <- e$elasticities_census(data.table::copy(t)[exporter == "3", total_trade := 1e6], c(e$MAIN_COLUMNS, "empty"))$trade; expect_equal(c(y$substitution_p50, y$supply_p50), c(5, 2))          # nor by its trade
  L <- e$ec_md(x, list(label = "v0", stage2b = "t.rds", stage2b_sha256 = strrep("a", 64), git_rev = "x", timestamp = "t")); expect_true(any(grepl("leave out the 1 rows whose `gamma` the trim flagged", L, fixed = TRUE))); t <- t[-6][, sigma_stage1 := NULL]; x <- e$elasticities_census(t, c(e$MAIN_COLUMNS, "empty"))
  expect_equal(c(x$n_rows, x$products, x$markets, x$products_several_sigma, x$rebuilt_max_diff), c(5, 2, 3, 0, 0)); expect_equal(x$rows$demand_p50, 2); expect_equal(x$rows$share_p50, 0.5); expect_equal(x$rows$gap_p50, 1 / 3); expect_equal(x$rows$substitution_p50, 3)
  expect_equal(c(x$rows$supply_p50, x$rows$supply_mean, x$rows$supply_of_mean_gamma, x$rows$supply_estimated_p50), c(1.25, mean(c(2, 4, 0.5, 1, 1.25)), 1 / mean(c(0.5, 0.25, 2, 1, 0.8)), median(c(2, 4, 1, 1.25))))
  expect_equal(x$trade$demand_p50, 2); expect_equal(x$trade$substitution_p50, 3); expect_equal(x$trade$supply_p50, 2); expect_equal(c(x$rows$gamma_p10, x$rows$gamma_p75, x$trade$gamma_p50), c(0.35, 1, 0.5)); expect_equal(unlist(x$rows[c("demand_p25", "demand_p75", "share_p10", "share_p90")], use.names = FALSE), unname(c(stats::quantile(t$demand_elasticity, c(.25, .75)), stats::quantile(t$import_share, c(.1, .9)))));   # patch 0210
  expect_equal(c(x$large$rows, x$large$share_trade), c(3, 106 / 158)); expect_equal(x$market$covered_p50, 1)
  l <- log(c(2, 2.5, 1, 2, 4)); g <- c(1, 1, 1, 2, 2); expect_equal(x$within, sum((l - ave(l, g))^2) / sum((l - mean(l))^2))
  expect_equal(unlist(x$levels[c("sigma", "substitution_elasticity", "demand_elasticity", "supply_elasticity", "import_share", "opt_tariff", "sigma_used_for_gamma", "obj_value", "empty", "trim_reason", "gamma")]), c(sigma = "product", substitution_elasticity = "product", demand_elasticity = "row", supply_elasticity = "row", import_share = "row", opt_tariff = "market", sigma_used_for_gamma = "table", obj_value = "market", empty = "none", trim_reason = "none", gamma = "row"))
  L <- e$ec_md(x, list(label = "v0", stage2b = "t.rds", stage2b_sha256 = strrep("a", 64), git_rev = "x", timestamp = "t")); expect_true(any(grepl("importer x product: `tier`, `convergence`, `opt_tariff`, `obj_value`;", L, fixed = TRUE))); expect_true(any(startsWith(L, "| `supply_elasticity`, what an importer faces | 0.70 | 1.00 | 1.25 | 2.00 | 3.20 | 2.00 |")))
  expect_error(e$elasticities_census(t[, !"import_share"], e$MAIN_COLUMNS), "missing columns: import_share")
})

test_that("the names keep the measures apart, in the main table and in the product table", {
  k <- names(.de_card_rows(1)); expect_setequal(k[endsWith(k, "_elasticity")], c("substitution_elasticity", "demand_elasticity")); expect_false(any(grepl("gamma|supply|tariff", k)))          # patch 0196
  k <- names(.de_card_rows()); expect_setequal(k[endsWith(k, "_elasticity")], c("substitution_elasticity", "demand_elasticity", "supply_elasticity"))
  expect_setequal(k[grepl("sigma", k) & grepl("gamma", k)], c("sigma_used_for_gamma", "dgamma_dsigma")); expect_false(any(c("sigma_gamma", "gamma_sigma") %in% k))
  e <- .de_u("analysis/product_summary.R"); t <- .de_table()[, `:=`(tier = 1L, convergence = 0L, avg_trade = total_trade, opt_tariff = 0.4, opt_tariff_total = 0.5, sigma_source = "updated_product", trim_reason = NA_character_)]
  x <- e$product_summary(t, data.table::data.table(good = c("0101", "8703"), n = 3L, weight = 0.4, sigma = c(3, 5)))
  expect_identical(names(x)[1:7], c("good", "substitution_elasticity", "supply_elasticity_median", "opt_tariff_median", "opt_tariff_total_median", "sigma_median", "gamma_median")); expect_identical(x$substitution_elasticity, c(3, 5)); expect_equal(x$gamma_median, c(0.5, 0.9)); expect_equal(x$supply_elasticity_median, 1 / x$gamma_median)
  y <- e$product_summary(t[, sigma_source := "updated_import_shrunk"]); expect_false("substitution_elasticity" %in% names(y))          # a sigma per cell: the product has none of its own
})

test_that("README and card say which number varies by what, in the same words, and describe every column", {
  readme <- .de_rd("README.md"); card <- .de_rd("docs", "hf_dataset_card.md")
  tab <- function(x) { L <- strsplit(x, "\n", fixed = TRUE)[[1]]; i <- which(L == "| Measure | Column | One value per | What it says |"); expect_length(i, 1L); L[i + 2:4] }
  expect_identical(tab(readme), tab(card))          # the card's numbers are typed, the README's come from results/*.json
  lev <- vapply(strsplit(tab(readme), " | ", fixed = TRUE), function(v) paste(v[2], v[3]), ""); expect_identical(lev, c("`substitution_elasticity` **product**", "`demand_elasticity` **importer \u00d7 exporter \u00d7 product**", "`import_share` **importer \u00d7 exporter \u00d7 product**"))          # patch 0196: the supply side has left the main table
  rule <- function(x) { i <- regexpr("**Who faces what.**", x, fixed = TRUE)[1]; expect_gt(i, 0L); substr(x, i, i + regexpr("\nFor one importer and one exporter", substring(x, i), fixed = TRUE)[1]) }; expect_identical(rule(readme), rule(card)); for (k in c("**How the columns are named.**", "`gamma`, in the supply file, is the *inverse* supply elasticity: by how many percent\n  this exporter's price rises", "That is an assumption, not an estimate", "the importer faces\nit, the exporter does not.", "*Supply* is what can give an importer market power.", "production, and exports redirected to third markets (trade deflection), are not.")) expect_match(rule(card), k, fixed = TRUE)
  at <- function(x, s) regexpr(s, x, fixed = TRUE)[1]
  expect_true(at(readme, "## What each number is, and what it varies by") < at(readme, "## Overview")); expect_true(all(diff(c(at(card, "# Trade Elasticities --"), at(card, "## What each number is, and what it varies by"), at(card, "## The columns of the main table"), at(card, "## The columns of the supply file"), at(card, "## The files"), at(card, "## Using the data in a paper"), at(card, "## Releases"))) > 0))
  expect_false(grepl("[Hh]eterogeneous import-demand", paste(readme, card)))
  expect_match(card, "**Two other tables have a `sigma` column, and it is not the main table's.**", fixed = TRUE)
  # patch 0210: every column's description is in the codebook; the card has them all in a line, the README the main table's (test-country-table-0196.R)
  in_book <- unique(c(codebook_columns("The main table"), codebook_columns("The supply file"))); in_card <- names(.de_card_rows()); expect_setequal(in_card, in_book); expect_length(in_card, 33L); expect_false(anyDuplicated(in_card) > 0L)
  skip_if_not_installed("jsonlite"); b <- new.env(); for (x in parse(file.path(.de_root(), "scripts", "build_readme.R"), keep.source = FALSE)) if (is.call(x) && identical(x[[1]], as.name("<-")) && is.call(x[[3]]) && identical(x[[3]][[1]], as.name("function"))) eval(x, b)
  k <- jsonlite::fromJSON(file.path(.de_root(), "results", "known_truth_release.json"), simplifyVector = FALSE); v <- vapply(c("products_sigma_r", "products_gamma_r", "products_tariff_r", "within_good_gamma_r", "within_good_tariff_r", "within_r"), function(m) b$.r2(b$ktr_mean(k, m)), "")
  f <- jsonlite::fromJSON(file.path(.de_root(), "results", "known_truth_flat_supply.json"), simplifyVector = FALSE); h <- vapply(c("products_sigma_r", "products_gamma_r", "products_tariff_r"), function(m) b$.r2(b$.kf_mean(f, m)), "")          # patch 0196
  for (s in c(sprintf("a product's \u03c3 correlates with the true one at %s, but only at %s where prices and sales hardly go together", v[1], b$.skl_range(jsonlite::fromJSON(file.path(.de_root(), "results", "known_truth_sigma_level.json"), simplifyVector = FALSE), "r")), sprintf("median \u03b3 and median `opt_tariff` correlate with the truth at %s and %s, and at %s and %s where supply is nearly flat", v[2], v[3], h[2], h[3]), sprintf("Between the importers of a product \u03b3 and `opt_tariff` correlate with the truth at %s and %s, and between the exporters of a market \u03b3 at %s", v[4], v[5], v[6])))
    expect_true(grepl(s, gsub("\\s+", " ", card), fixed = TRUE), info = s)
})

test_that("the README's sentences come from the record, and the documented levels are the table's", {
  skip_if_not_installed("jsonlite"); b <- new.env(); for (x in parse(file.path(.de_root(), "scripts", "build_readme.R"), keep.source = FALSE)) if (is.call(x) && identical(x[[1]], as.name("<-")) && is.call(x[[3]]) && identical(x[[3]][[1]], as.name("function"))) eval(x, b)
  expect_match(b$demand_row_text(NULL), "so a difference between two exporters is a difference in market share. It has no standard error", fixed = TRUE); expect_match(b$elasticities_record(NULL), "with nothing estimated for the pair.$"); expect_match(b$supply_row_text(NULL), "whatever it ships to other importers. It holds what `gamma` holds", fixed = TRUE); expect_match(b$supply_row_text(NULL), "whether this or `gamma` is averaged. `gamma_se` is", fixed = TRUE)
  z <- list(key = "elasticities_census_v0999", fresh = TRUE, vintage = "v0.99.9", data = list(rows = list(gap_p50 = 0.0042, supply_p10 = 0.61, supply_p50 = 1.29, supply_p90 = 2.4, supply_mean = 1.62, supply_of_mean_gamma = 1.087), trade = list(demand_p50 = 2.61, substitution_p50 = 3.42), within = 0.0812, large = list(share_rows = 0.021, share_trade = 0.17, demand_p50 = 1.8)))
  expect_match(b$demand_row_text(z), "At the median row it is 0.42% below \u03c3; weighted by trade its median is 2.61 against 3.42 for \u03c3, because most trade comes from large suppliers (`docs/results/elasticities_census_v0999.md`).", fixed = TRUE)
  expect_match(b$supply_row_text(z), "whatever it ships to other importers. Its median over the rows is 1.29, from 0.61 at the 10th percentile to 2.40 at the 90th. It holds", fixed = TRUE); expect_match(b$supply_row_text(z), "(the mean of this column over the rows is 1.62, 1 / the mean of `gamma` 1.09). `gamma_se` is", fixed = TRUE)
  expect_match(b$elasticities_record(z), "91.9% lies between products, where \u03c3 differs, and 8.1% within them, where only the shares do; in 2.1% of rows, with 17.0% of trade, one exporter supplies half of the market or more, and the median elasticity it faces is 1.80", fixed = TRUE)
  f <- sort(list.files(file.path(.de_root(), "results"), "^elasticities_census_v[0-9]+\\.json$", full.names = TRUE)); skip_if(!length(f), "no record yet: scripts/refresh_table_censuses.R writes it")
  d <- jsonlite::fromJSON(f[length(f)], simplifyVector = FALSE); expect_lt(d$rebuilt_max_diff, 1e-9); expect_equal(d$products_several_sigma, 0L)
  doc <- .de_card_rows()[names(d$levels)]; expect_false(anyNA(names(doc))); rank <- stats::setNames(0:4, c("no value", "the whole table", "product", "importer \u00d7 product", "importer \u00d7 exporter \u00d7 product")); real <- c(none = 0, table = 1, product = 2, market = 3, row = 4)[unlist(d$levels)]
  finer <- names(d$levels)[real > rank[doc] & doc != "no value"]; expect_identical(finer, character(0)); expect_identical(unlist(d$levels[c("substitution_elasticity", "sigma", "demand_elasticity", "supply_elasticity", "gamma", "opt_tariff", "sigma_used_for_gamma")], use.names = FALSE), c("product", "product", "row", "row", "row", "market", "table"))
  readme <- .de_rd("README.md"); key <- sub("\\.json$", "", basename(f[length(f)])); man <- utils::read.csv(file.path(.de_root(), "data", "manifest.csv"), stringsAsFactors = FALSE); sha <- tolower(man$sha256[grepl("stage2b/.*_fixed_sigma\\.rds$", man$local_path)])
  k <- list(key = key, data = d, vintage = b$release_of_suffix(sub("^elasticities_census_", "", key)), fresh = identical(tolower(d$meta$stage2b_sha256), sha)); for (x in c(b$demand_row_text(k), b$supply_row_text(k))) expect_true(grepl(x, .de_rd("docs", "codebook.md"), fixed = TRUE)); expect_true(grepl(b$elasticities_record(k), .de_rd("docs", "known_limitations_record.md"), fixed = TRUE))
})

test_that("the card's v0.16.1 entry, and the release's records once the manifest pins it", {
  card <- strsplit(.de_rd("docs", "hf_dataset_card.md"), "\n", fixed = TRUE)[[1]]; hi <- grep("^> \\*\\*v[0-9]+\\.[0-9]+\\.[0-9]+ \\(", card); i <- hi[startsWith(card[hi], "> **v0.16.1 (")]; expect_length(i, 1L)
  e <- paste(sub("^> ?", "", card[i:(min(hi[hi > i]) - 1L)]), collapse = " "); expect_true(i > which(card == "## Releases"))
  for (s in c("No re-estimation; no existing number changes.", "`substitution_elasticity` (\u03c3, one per product)", "`sigma_gamma` is now `sigma_used_for_gamma`")) expect_true(grepl(s, e, fixed = TRUE), info = s)
  # patch 0210: in full on the page of releases
  old <- strsplit(.de_rd("docs", "releases.md"), "\n", fixed = TRUE)[[1]]; h <- grep("^> \\*\\*v[0-9]+\\.[0-9]+\\.[0-9]+ \\(", old); j <- h[startsWith(old[h], "> **v0.16.1 (2026-12-27), in full.**")]; expect_length(j, 1L); full <- paste(sub("^> ?", "", old[j:(min(h[h > j]) - 1L)]), collapse = " ")
  for (s in c("No re-estimation; no existing number changes.", "`substitution_elasticity` is \u03c3, one per product.", "`sigma - (sigma - 1) * import_share`", "nothing is estimated for it", "`1 / gamma`", "`sigma_gamma`, a name one day old", "is now `sigma_used_for_gamma`", "`scripts/add_elasticities.R` (patch 0188;")) expect_true(grepl(s, full, fixed = TRUE), info = s)
  expect_length(grep("^> Data revision: `(<fill>|[0-9a-f]{40})`", card[i:(min(hi[hi > i]) - 1L)]), 1L)          # on one line: scripts/hf_tag_release.py fills it in there
  expect_match(e, "Data revision: `(<fill>|[0-9a-f]{40})`. \\*\\*v0\\.16\\.0 remains available pinned at revision `0486ccd87c49c9bc27b2448e1e14ab265396430d`\\.\\*\\*")
  man <- utils::read.csv(file.path(.de_root(), "data", "manifest.csv"), stringsAsFactors = FALSE); skip_if(!identical(unique(sub("^.*/resolve/([^/]+)/.*$", "\\1", man$hf_url)), "v0.16.1"), "the manifest pins another release")
  skip_if_not_installed("jsonlite"); js <- function(f) jsonlite::fromJSON(file.path(.de_root(), "results", f), simplifyVector = FALSE); sha <- function(p) tolower(man$sha256[grepl(p, man$local_path)])
  expect_false(identical(sha("stage2b/.*_fixed_sigma\\.rds$"), "a0b87bdd502d5e8f57c33b52c0cb64aea674fa91f6147288b08e25f76ac69517"))          # v0.16.0's table
  r <- new.env(); for (x in parse(file.path(.de_root(), "scripts", "refresh_table_censuses.R"), keep.source = FALSE)) if (is.call(x) && identical(x[[1]], as.name("<-"))) eval(x, r)
  for (k in c("stage2_shrinkage_census", "stage2b_convergence_census", "sigma_fallback_hierarchy_census", "pole_na_se_census", "tail_trim_census")) {          # the same estimates: the same censuses, on the new file
    a <- js(paste0(k, "_v0160.json")); z <- js(paste0(k, "_v0161.json")); expect_identical(tolower(z$meta$stage2b_sha256), sha("stage2b/.*_fixed_sigma\\.rds$"), info = k); expect_length(r$json_diff(r$strip_volatile(a), r$strip_volatile(z)), 0L)
  }
  expect_identical(tolower(js("elasticities_census_v0161.json")$meta$stage2b_sha256), sha("stage2b/.*_fixed_sigma\\.rds$"))
})
