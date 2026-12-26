# ============================================================================
# test-tail-trim-0183.R
#
# (patch 0183) The small items of the fresh-eyes audit of 2026-12-22.
#
# Locks:
#   1. analysis/tail_trim_census.R on a table small enough to do by hand: cells
#      reached, the largest supplier taken out, the tariff without the trim, a
#      cell left without an estimate, the distance from the prior;
#   2. the README's two sentences come from the record, and are absent without
#      one; the record in the repo rebuilds the published tariffs;
#   3. every configuration on the dataset card is a Parquet file, the one format
#      `datasets` reads for all of them;
#   4. no option's help says "Default: off" beside a default that is on, and
#      none names a file that nothing writes.
# ============================================================================

.tt_root <- function() dirname(locate_source_dir())
.tt_env <- function(f, names = NULL) { e <- new.env(parent = globalenv()); for (x in parse(file.path(.tt_root(), f), keep.source = FALSE)) if (is.call(x) && identical(x[[1]], as.name("<-")) && is.call(x[[3]]) && identical(x[[3]][[1]], as.name("function"))) eval(x, e); e }

test_that("the census on a table done by hand", {
  skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); e <- .tt_env("analysis/tail_trim_census.R"); u <- .tt_env("R/utils_general.R")
  s <- 3; ot <- function(g, a) sum(a * g / (1 + g * s)) / sum(a / (1 + g * s))
  t <- rbind(data.table(importer = 1, good = "0101", exporter = 1:3, gamma = c(0.5, 0.5, 60), avg_trade = c(10, 5, 100), trim_reason = c(NA, NA, "gamma_hi"), gamma_shrink_wt = c(0.95, 0.4, 0.97)),      # the largest supplier goes
             data.table(importer = 2, good = "0101", exporter = 1:3, gamma = c(0.8, 0.5, 0.001), avg_trade = c(10, 50, 1), trim_reason = c(NA, NA, "gamma_lo"), gamma_shrink_wt = c(0.2, 0.92, NA)),           # a small one goes
             data.table(importer = 3, good = "0101", exporter = 1, gamma = 70, avg_trade = 2, trim_reason = "gamma_hi", gamma_shrink_wt = 0.99),                                                            # none is left
             data.table(importer = 4, good = "0101", exporter = 1:2, gamma = c(1.5, 0.5), avg_trade = c(4, 4), trim_reason = NA_character_, gamma_shrink_wt = c(0.91, 0.3)))
  t[, `:=`(sigma = s, tier = 1L, convergence = 0L)]; t[, opt_tariff := if (all(!is.na(trim_reason))) 70 else ot(gamma[is.na(trim_reason)], avg_trade[is.na(trim_reason)]), by = importer]; t[!is.na(trim_reason), opt_tariff := 55]
  t <- rbind(t, data.table(importer = c(1, 4), good = "0101", exporter = 9, gamma = 0.5, avg_trade = 1000, trim_reason = NA_character_, gamma_shrink_wt = NA_real_, sigma = s, tier = 3L, convergence = -1L, opt_tariff = NA_real_))   # imputed: not a supplier here
  x <- e$tail_trim_census(t, u$is_estimated_row); z <- x$trim; r <- x$ridge
  expect_equal(unlist(z[c("rows_flagged", "rows_high", "rows_low", "cells", "cells_touched", "cells_largest_out", "cells_left_without")], use.names = FALSE), c(3, 2, 1, 4, 3, 2, 1)); expect_equal(z$share_touched, 0.75)
  w <- c(ot(c(0.5, 0.5, 60), c(10, 5, 100)), ot(c(0.8, 0.5, 0.001), c(10, 50, 1))); p <- c(0.5, ot(c(0.8, 0.5), c(10, 50))); m <- abs(log(w / p)); expect_equal(z$abs_dln_p50, median(m)); expect_equal(z$cells_moved, sum(m > 0.1))
  expect_equal(z$tariff_median_without, median(c(w, 70, ot(c(1.5, 0.5), c(4, 4))))); expect_equal(z$tariff_median_with, median(c(p, ot(c(1.5, 0.5), c(4, 4))))); expect_equal(z$rebuilt_max_diff, 0); expect_equal(z$tariff_max_flagged, 55); expect_equal(z$trade_share_low, 1 / 186)
  expect_equal(c(r$rows, r$rows_high, r$flagged, r$flagged_high), c(6, 3, 2, 2)); expect_equal(r$dist_p50, 0); expect_equal(r$share_beyond_2x, 1 / 3); expect_equal(r$flagged_high_dist_p50, median(log(c(60, 70) / 0.5))); expect_equal(c(r$goods_without_prior, r$goods_without_weight), c(0, 0))
  g2 <- data.table(importer = 1, good = "0102", exporter = 1:2, gamma = 0.5, avg_trade = 3, trim_reason = NA_character_, gamma_shrink_wt = NA_real_, sigma = s, tier = c(1L, 3L), convergence = c(0L, -1L), opt_tariff = c(0.5, NA))      # a prior, and no row with a weight
  g3 <- copy(g2)[1L][, `:=`(good = "0103", gamma_shrink_wt = 0.5)]                                                                                                                                                                              # a weight, and no prior
  v <- e$tail_trim_census(rbind(t, g2, g3), u$is_estimated_row)$ridge; expect_equal(c(v$goods_without_prior, v$goods_without_weight), c(1, 1)); expect_equal(v[c("rows", "rows_high", "dist_p50")], r[c("rows", "rows_high", "dist_p50")])
  L <- e$ttc_md(x, list(label = "v0", stage2b = "t.rds", stage2b_sha256 = strrep("a", 64), git_rev = "x", timestamp = "t")); expect_true(any(grepl("takes out the largest supplier in 2 (50.0%) and leaves 1 without an estimate", L, fixed = TRUE)))
  expect_error(e$tail_trim_census(t[, !"trim_reason"], u$is_estimated_row), "missing columns: trim_reason")
})

test_that("the README's two sentences come from the record", {
  skip_if_not_installed("jsonlite"); b <- .tt_env("scripts/build_readme.R"); expect_identical(b$trim_cells_text(NULL), ""); expect_identical(b$shrink_wt_text(NULL), "")
  z <- list(key = "tail_trim_census_v0999", data = list(trim = list(share_touched = 0.154, share_largest_out = 0.045, share_moved = 0.1136, tariff_median_with = 0.6058, tariff_median_without = 0.6031, tariff_max_flagged = 490.4, tariff_max_published = 11.78),
                                                        ridge = list(high = 0.9, dist_p50 = 0.0268, share_beyond_2x = 0.0242)))
  expect_match(b$trim_cells_text(z), "It reaches 15.4% of the cells with an estimate, takes out the largest supplier in 4.5% and moves `opt_tariff` by more than 10% in 11.4%; the median over all cells is 0.606 with it and 0.603 without (`docs/results/tail_trim_census_v0999.md`)", fixed = TRUE)
  expect_match(b$trim_cells_text(z), "up to 490, where the published ones end at 11.8.", fixed = TRUE); expect_match(b$shrink_wt_text(z), "with a weight of 0.9 or more, half lie within 2.7% of the prior and 2.4% are more than a factor of two away", fixed = TRUE)
  f <- sort(list.files(file.path(.tt_root(), "results"), "^tail_trim_census_v[0-9]+\\.json$", full.names = TRUE)); skip_if(!length(f), "no record yet: scripts/refresh_table_censuses.R writes it")
  d <- jsonlite::fromJSON(f[length(f)], simplifyVector = FALSE); expect_lt(d$trim$rebuilt_max_diff, 1e-6); expect_equal(d$ridge$goods_without_prior, 0); expect_gt(d$trim$cells, 1e5)
  readme <- paste(readLines(file.path(.tt_root(), "README.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n"); k <- list(key = sub("\\.json$", "", basename(f[length(f)])), data = d)
  expect_true(grepl(b$trim_cells_text(k), readme, fixed = TRUE)); expect_true(grepl(b$shrink_wt_text(k), readme, fixed = TRUE))
})

test_that("the card's configurations are all Parquet, and the CSV files are still listed", {
  card <- readLines(file.path(.tt_root(), "docs", "hf_dataset_card.md"), warn = FALSE, encoding = "UTF-8"); y <- card[2:(which(card == "---")[2] - 1L)]
  f <- grep("^    data_files:", y, value = TRUE); expect_length(f, sum(grepl("^  - config_name:", y))); expect_true(all(grepl('\\.parquet"$', f)))
  for (k in c("bootstrap_se_cells", "bootstrap_se_summary", "liml_validation_tier1a", "liml_validation_tier1b", "se_calibration_mc_summary", "se_calibration_mc_per_param")) expect_true(any(grepl(sprintf("| `validation/%s.csv` |", k), card, fixed = TRUE)), info = k)
})

test_that("help texts: no 'Default: off' beside a default that is on, no file that nothing writes", {
  calls <- list(); walk <- function(x) if (is.call(x) || is.expression(x)) { if (is.call(x) && paste(deparse(x[[1]]), collapse = "") %in% c("optparse::make_option", "make_option")) calls[[length(calls) + 1L]] <<- as.list(x)[-1]; for (i in seq_along(x)) if (!identical(x[[i]], quote(expr = ))) walk(x[[i]]) }
  walk(parse(file.path(.tt_root(), "R", "parse_cli.R"), keep.source = FALSE)); expect_gt(length(calls), 60L); off <- character(0)
  for (l in calls) { h <- tryCatch(eval(l$help), error = function(e) ""); d <- tryCatch(eval(l$default), error = function(e) NULL); if (grepl("Default: off", h, fixed = TRUE) && !is.null(d) && !is.na(d) && !identical(d, FALSE)) off <- c(off, eval(l[[1]])[1]); expect_false(grepl("_stage1sigma.rds", h, fixed = TRUE)) }
  expect_identical(off, character(0))
})
