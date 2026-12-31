# ============================================================================
# test-paper-0207.R  (patch 0207)
#
# What is said of flat supply is said of average prices, and other studies stand
# beside BACI:
#   1. R/price_studies.R: the ratios, their intervals and the two slopes that cancel;
#   2. a discount on larger orders in validation/synthetic_baci.R: prices and demand
#      follow the equations its header gives, and nothing is drawn for it;
#   3. validation/known_truth_order_size.R: the rule at its limits, where its numbers
#      come from, both measurements on prices that lie on curves, and the record;
#   4. Tables 7, 8, A8 and A9 of paper/ against the records and the studies;
#   5. README, card, record, methodology, queue and guide say what the records say,
#      and the builder has no words for another reading.
# ============================================================================

.p7_root <- function() normalizePath(dirname(locate_source_dir()), winslash = "/")
.p7_rd <- function(...) sub("\r$", "", readLines(file.path(.p7_root(), ...), warn = FALSE, encoding = "UTF-8"))
.p7_flat <- function(...) gsub("\\s+", " ", paste(.p7_rd(...), collapse = " "))
.p7_env <- function(...) { skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); e <- new.env(parent = globalenv()); for (f in c(...)) sys.source(file.path(.p7_root(), f), envir = e); e$.datatable.aware <- TRUE; e }
.p7_js <- function(name, ...) { skip_if_not_installed("jsonlite"); jsonlite::fromJSON(file.path(.p7_root(), "results", paste0(name, ".json")), ...) }
.p7_has <- function(text, ...) for (x in c(...)) expect_true(grepl(x, text, fixed = TRUE), info = x)
.p7_n <- function(x, d = 2L) gsub("-", "\u2212", formatC(as.numeric(x), digits = d, format = "f"), fixed = TRUE)
.p7_study <- function() { e <- new.env(); sys.source(file.path(.p7_root(), "R", "price_studies.R"), envir = e); e }
.p7_builder <- function() { b <- new.env(); for (x in parse(file.path(.p7_root(), "scripts", "build_readme.R"), keep.source = FALSE)) if (is.call(x) && identical(x[[1L]], as.name("<-")) && is.call(x[[3L]]) && identical(x[[3L]][[1L]], as.name("function"))) eval(x, b); b$PRICES <- .p7_study(); b }

# --- 1. the studies ----------------------------------------------------------------

test_that("the other studies' slopes follow from what they print", {
  e <- .p7_study(); z <- e$price_studies(); at <- function(k) z[z$id == k, ]; expect_identical(z$id, names(e$PRICE_STUDIES)); expect_identical(anyDuplicated(z$id), 0L)
  # by hand: a response of the price before duty over one of the quantity, and the spread of 2 million such ratios
  expect_equal(at("amiti")$slope, 0.012 / 1.310); expect_equal(at("ganapati")$slope, -0.093 / 3.283); expect_equal(at("ganapati_order")$slope, 0.398 / 3.283); set.seed(3); r <- stats::rnorm(1e6, -0.398, 0.0591) / stats::rnorm(1e6, -3.283, 0.118)
  expect_equal(c(at("ganapati_order")$lo, at("ganapati_order")$hi), stats::quantile(r, c(0.025, 0.975), names = FALSE), tolerance = 0.01)
  k <- at("khandelwal_2018"); expect_equal(c(k$slope, k$lo, k$hi), 0.11 + c(0, -1, 1) * stats::qnorm(0.975) * 0.06); expect_identical(c(is.na(at("alviarez")$slope), at("alviarez")$lo == 0.24, at("alviarez")$hi == 0.35), rep(TRUE, 3L)); expect_identical(sort(unique(z$how)), c("printed", "range", "ratio"))
  # Ganapati and Hottman: the size and the number of orders make up the quantity in every panel, and their two slopes the one of average prices
  g <- e$GANAPATI_HOTTMAN; expect_true(all(abs(g$size + g$number - g$quantity) < 0.0021)); d <- e$price_studies_discount(); expect_equal(d$part, 1.737 / 3.283); expect_equal(d$taken_off, d$discount * d$part); expect_lt(abs(at("ganapati_order")$slope - d$taken_off - at("ganapati")$slope), 0.002)
  expect_error(e$price_studies_discount(panel = "F")$taken_off + 1, NA); expect_length(e$price_studies_discount(panel = "F")$taken_off, 0L)
  # what the texts take for granted: none of the average prices can be told from flat, and the two slopes behind them can
  a <- z[z$id %in% c("amiti", "fajgelbaum", "khandelwal_2018", "khandelwal_2025", "ganapati"), ]; expect_identical(nrow(a), 5L); expect_true(all(a$lo < 0 & a$hi > 0)); expect_gt(at("ganapati_order")$lo, 0); expect_lt(at("ganapati_discount")$hi, 0)
  bib <- paste(.p7_rd("paper", "references.bib"), collapse = "\n"); for (k in unique(c(z$cite, e$PRICE_STUDIES_PRODUCTS$cite))) expect_true(grepl(paste0("{", k, ","), bib, fixed = TRUE), info = k); .p7_has(bib, e$PRICE_STUDIES_URL[["ganapati"]])
})

# --- 2. the generator --------------------------------------------------------------

test_that("a discount on larger orders does what the header says, for both kinds of supply curve", {
  sb <- .p7_env("validation/synthetic_baci.R"); L <- data.table::data.table(hs4 = c("2709", "8471"), hs6 = c("270900", "847130"), uv_rel = 1)
  w <- function(...) { d <- tempfile("te_p7_"); on.exit(unlink(d, recursive = TRUE)); t <- sb$make_synthetic_baci_dir(d, lines = L, seed = 5L, sigma_scale = 0.5, within_sd = 0.35, gamma_level = 0.16, cost_scale = 1e-9, demand_scale = 1e-9, demand_sd = 0.3, ...); x <- data.table::rbindlist(lapply(sort(list.files(d, full.names = TRUE)), data.table::fread, colClasses = list(character = "k"))); x[, g := substr(formatC(as.integer(k), width = 6, flag = "0"), 1L, 4L)]; list(t = t, x = x) }
  for (sh in c(FALSE, TRUE)) for (sp in c(0, 0.5)) {
    z <- w(order_discount = 0.15, shared_supply = sh, spend_price = sp); x <- z$x; x[, bad := anyNA(q), by = .(t, i, g)]; data.table::setorder(x, g, i, j, t); x[, `:=`(lp = log(v / q), lq = log(q))]; x[, lX := log(sum(q)), by = .(t, i, g)]          # without shocks prices move by the two slopes alone
    x[, `:=`(dp = lp - data.table::shift(lp), dq = lq - data.table::shift(lq), dX = lX - data.table::shift(lX), ok = t - data.table::shift(t) == 1L & !bad & !data.table::shift(bad)), by = .(g, i, j)]; x <- merge(x[ok %in% TRUE & v > 1000], z$t$gamma[, .(j = importer, i = exporter, g = good, gam = gamma_true)], by = c("i", "j", "g")); expect_gt(nrow(x), 1000L); expect_gt(sd(x$dp), 0.01)
    expect_lt(max(abs(x$dp - if (sh) x$gam * x$dX - 0.15 * x$dq else (x$gam - 0.15) * x$dq)), 1e-4)
    y <- merge(x[, .(g, j, t, dp, dq)], z$t$sigma[, .(j = importer, g = good, sig = sigma_true)], by = c("g", "j")); y[, `:=`(a = dq - dq[1L], b = dp - dp[1L]), by = .(g, j, t)]; expect_lt(max(abs(y$a + y$sig * y$b)), 1e-4)          # and demand stays what it is
  }
  a <- w(); b <- w(order_discount = 0); expect_identical(a$x, b$x); d <- w(order_discount = 0.15); expect_identical(d$t$gamma, a$t$gamma); expect_identical(d$t$sigma, a$t$sigma); expect_identical(d$t$meta$order_discount, 0.15)          # nothing is drawn for it
  expect_error(w(order_discount = 1), "order_discount must be one number from 0 to below 1", fixed = TRUE); expect_error(w(order_discount = -0.1), "order_discount must be", fixed = TRUE); expect_error(sb$make_synthetic_baci_dir(tempfile("te_p7_"), order_discount = 0.8), "is too large for a sigma of", fixed = TRUE)
})

# --- 3. the simulation -------------------------------------------------------------

test_that("the rule: at its limits, and with numbers that come from the earlier records", {
  e <- .p7_env("validation/known_truth_order_size.R"); b <- data.table::data.table(kind = "BACI", measure = c("own", "all"), lag = 3L, response = c(0.01, 0.03), lo = c(0, 0.02), hi = c(0.02, 0.04))
  r <- function(own, all) e$ktz_reading(data.table::rbindlist(list(data.table::data.table(kind = "x", measure = c("own", "all"), lag = 3L, response = 0, lo = c(own[1L], all[1L]), hi = c(own[2L], all[2L])), data.table::data.table(kind = "x", measure = "own", lag = 1L, response = 9, lo = 9, hi = 9))), b)
  z <- r(c(0, 0.01), c(0, 0.03)); expect_false(z$ruled_out); expect_equal(c(z$own_gap, z$all_gap), c(-0.01, -0.01)); expect_false(r(c(0.099, 0.2), c(0.03, 0.04))$ruled_out); expect_true(r(c(0.101, 0.2), c(0.03, 0.04))$own); expect_true(r(c(-0.2, -0.081), c(0.03, 0.04))$ruled_out); expect_false(r(c(-0.2, -0.079), c(0.03, 0.04))$ruled_out)
  z <- r(c(0, 0.01), c(0.091, 0.1)); expect_identical(c(z$own, z$all, z$ruled_out), c(FALSE, TRUE, TRUE)); expect_false(r(c(0, 0.01), c(-0.1, -0.029))$ruled_out)
  # the allowances: the largest error of (a) at known truth, over all horizons and kinds, and the bound that (h) had to keep
  p <- data.table::as.data.table(.p7_js("known_truth_price_response")$pairs)[sample == "all" & years == "all"]; expect_identical(round(max(abs(p$response - p$true)), 2L), e$KTZ_ERROR[["own"]]); expect_identical(.p7_js("known_truth_exporter_supply")$meta$rule$slope, e$KTZ_ERROR[["all"]])
  # the discount is the studies', and the rising costs offset it but for BACI's slope
  d <- .p7_study()$price_studies_discount(); expect_equal(round(d$taken_off, 2L), 0.15); expect_equal(e$KTZ_COST - round(d$taken_off, 2L), e$KTZ_FLAT); base <- data.table::as.data.table(.p7_js("price_response_census_v0161")$pairs)[sample == "all" & years == "all" & lag == 3L]; expect_identical(round(base$response, 2L), e$KTZ_FLAT)
  others <- setdiff(list.files(file.path(.p7_root(), c("validation", "analysis")), "[.]R$", full.names = TRUE), file.path(.p7_root(), "validation", "known_truth_order_size.R")); for (f in others) expect_false(any(grepl("2026130[123]", readLines(f, warn = FALSE))), info = basename(f))
})

test_that("both measurements find slopes that prices are made to have, and the truth beside them is right", {
  e <- .p7_env("validation/known_truth_order_size.R"); pr <- .p7_env("analysis/price_response_census.R"); es <- .p7_env("analysis/exporter_supply_census.R"); rm <- .p7_env("R/region_map.R"); set.seed(7); cty <- c(842L, 156L, 276L, 392L, 251L, 826L, 124L, 484L, 410L, 528L)
  x <- data.table::CJ(importer = cty, exporter = cty, good = c("0101", "2709", "6109"), year = 1995:2016)[importer != exporter][stats::runif(.N) < 0.9]; m <- data.table::CJ(importer = cty, good = c("0101", "2709", "6109"), year = 1995:2016)[, m := cumsum(stats::rnorm(.N, 0, 0.4)), by = .(importer, good)]; x <- merge(x, m, by = c("importer", "good", "year"))
  x[, b := stats::rnorm(1L, 0, 1.4), by = .(importer, exporter, good)]; x[, cusval := exp(8 + b + m + stats::rnorm(.N, 0, 0.3))]; g <- unique(x[, .(importer, exporter, good)]); h <- unique(g[, .(exporter, good)])[, h := exp(stats::rnorm(.N, log(0.16), 0.3))]; own <- data.table::copy(g)[, gamma := exp(stats::rnorm(.N, log(0.16), 0.3))]; D <- 0.15; s <- function(k) k / (1 + k)
  make <- function(slope) { y <- merge(x, slope, by = c("importer", "exporter", "good")); y[, .(importer, exporter, good, year, cusval, quantity = cusval / exp(sl * log(cusval)))] }          # a price that moves by sl with the value sold
  for (k in c("flat", "discount", "discount_own")) { d <- if (k == "flat") 0 else D; p <- list(raw = make(data.table::copy(own)[, sl := s(gamma - d)][, gamma := NULL]), truth = own); z <- e$ktz_read(p, k, D, pr, es, rm$assign_regions); a <- z[measure == "own"]; expect_equal(a$response, a$true, tolerance = 1e-6, info = k); expect_setequal(a$lag, c(1L, 3L, 5L)); expect_identical(z[measure == "all"]$true, rep(0, 3L)); expect_true(all(is.na(z[measure == "together"]$true))) }
  z <- e$ktz_read(list(raw = make(data.table::copy(g)[, sl := s(-D)]), truth = merge(g, h[, .(exporter, good, gamma = h)], by = c("exporter", "good"))), "discount_shared", D, pr, es, rm$assign_regions); expect_equal(z[measure == "own"]$true, rep(s(-D), 3L), tolerance = 1e-6); expect_equal(z[measure == "own"]$response, rep(s(-D), 3L), tolerance = 1e-6); expect_true(all(is.na(z[measure == "all"]$true)))
  expect_error(e$ktz_true(data.table::data.table(importer = 1L, exporter = 2L, good = "0101", gamma = 1.5), "flat", 0), "cannot be passed on")
})

test_that("the record is what the script makes of its own numbers, and BACI's are those of the two censuses", {
  e <- .p7_env("validation/known_truth_order_size.R"); k <- .p7_js("known_truth_order_size"); r <- data.table::as.data.table(k$readings); b <- data.table::as.data.table(k$baci); own <- e$ktz_baci(.p7_root()); for (v in c("measure", "lag")) expect_identical(b[[v]], own[[v]]); for (v in c("response", "lo", "hi", "se")) expect_equal(b[[v]], own[[v]], tolerance = 1e-6)
  z <- e$ktz_reading(r, b); expect_identical(z$kind, names(e$KTZ_KINDS)); expect_identical(z$ruled_out, k$reading$ruled_out); expect_identical(z$own, k$reading$own); expect_identical(z$all, k$reading$all); expect_equal(z$own_gap, k$reading$own_gap, tolerance = 1e-6); expect_identical(unlist(k$meta$seeds), 20261301:20261303)
  expect_identical(unlist(k$meta$allowance), e$KTZ_ERROR); expect_identical(k$meta$discount$used, 0.15); expect_equal(k$meta$kinds$discount_own$gamma_level, e$KTZ_COST); expect_equal(unlist(k$meta$common), unlist(e$KTZ_COMMON)); expect_identical(nrow(r), 36L)
  md <- e$ktz_md(list(readings = r, baci = b, reading = z), k$meta); expect_identical(.p7_rd("docs", "results", "known_truth_order_size.md"), unname(md)); expect_lt(max(r[measure == "own", response - true]), e$KTZ_ERROR[["own"]]); expect_gt(min(r[measure == "own", response - true]), 0)          # "(a) lies above the slope that each kind's curves imply"
})

# --- 4. the tables -----------------------------------------------------------------

test_that("Tables 7, 8, A8 and A9 have the records' and the studies' numbers", {
  e <- .p7_env("paper/exhibits.R", "R/tariff_study.R", "R/price_studies.R"); ex <- e$px_exhibits(e$px_reader(.p7_root()), function(y) data.table::as.data.table(e$tariff_study_at(y)), e$px_prices(e)); names(ex) <- vapply(ex, e$px_name, ""); n <- .p7_n; S <- .p7_study()$price_studies(); pr <- .p7_js("price_response_census_v0161"); a <- data.table::as.data.table(pr$pairs)[sample == "all" & years == "all" & lag == 3L]
  t8 <- ex$table8$body; expect_identical(dim(t8), c(13L, 3L)); expect_identical(t8[2L, 3L], sprintf("%s (%s to %s)", n(a$response / (1 - a$response)), n(a$lo / (1 - a$lo)), n(a$hi / (1 - a$hi)))); ids <- c("amiti", "fajgelbaum", "khandelwal_2018", "khandelwal_2025", "ganapati", "ganapati_order", "ganapati_discount", "alviarez"); expect_setequal(ids, S$id)
  rows <- t8[!is.na(t8[, 2L]) & t8[, 1L] %in% S$short, ]; expect_identical(rows[, 1L], S$short[match(ids, S$id)]); expect_identical(rows[8L, 3L], "0.24 to 0.35"); expect_identical(sub(" .*$", "", rows[1:7, 3L]), sub("^\u2212(0[.]00)$", "\\1", n(S$slope[match(ids[1:7], S$id)])))
  s2 <- .p7_js("stage2b_summary"); expect_identical(t8[13L, 3L], n(s2$gamma_median)); note <- paste(ex$table8$notes, collapse = " "); .p7_has(note, sprintf("its median \u03b3 is %s times the steepest number of any study here", n(s2$gamma_median / 0.35, 1L)), "rises by 0.121; larger orders take off 0.150, which is 0.284 times the 0.53 of a change", "That makes \u22120.029, against \u22120.028", "494 products where it rose by less than the duty, 832 where it rose by as much and 621 where it rose by more")
  b <- data.table::as.data.table(pr$by_product); up <- mean(b$response / b$se > 1.959964); down <- mean(b$response / b$se < -1.959964); .p7_has(note, sprintf("Of the %d products that BACI can say something about, prices rise with sales for %.0f%%, fall for %.0f%%", nrow(b), 100 * up, 100 * down))
  a8 <- ex$tableA8$body; expect_identical(sum(is.na(a8[, 2L])), 2L); expect_identical(nrow(a8), 2L + nrow(ex$figure2$data) + 7L); tg <- data.table::as.data.table(pr$together)[sample == "all" & years == "all" & lag == 3L]; expect_true(any(a8[, 2L] == sprintf("%s (%s to %s)", n(tg$response, 3L), n(tg$lo, 3L), n(tg$hi, 3L)), na.rm = TRUE)); .p7_has(ex$tableA8$notes[1L], "(a) finds the method's level too high, and (b) is unclear"); .p7_has(ex$tableA8$notes[2L], sprintf("%.1f%% rise by more than can be told from zero, %.1f%% fall, and %.1f%% cannot be told from flat", 100 * up, 100 * down, 100 * (1 - up - down)))
  a9 <- ex$tableA9$body; expect_identical(unname(a9[, 5L]), c("not ruled out", "ruled out", "ruled out", "not ruled out", "\u2013")); expect_identical(unname(a9[1:4, 3L]), n(data.table::as.data.table(.p7_js("known_truth_order_size")$readings)[measure == "own" & lag == 3L]$true)); o <- S[S$id == "ganapati_order", ]
  if ("table7" %in% names(ex)) .p7_has(ex$table7$notes[2L], sprintf("the formula gives %.0f%% (%.0f%% to %.0f%%)", 100 * o$slope, 100 * o$lo, 100 * o$hi))          # one gamma for every exporter is the tariff
  u <- .p7_env("R/utils_general.R"); expect_equal(u$optimal_tariff(rep(o$slope, 5L), 3.4, c(5, 1, 9, 2, 7)), o$slope)
  L <- .p7_rd("paper", "exhibits.md"); i <- grep("^[|] Study [|] What is compared", L); expect_identical(L[i + 1L], "|---|---|---:|")          # words to the left, numbers to the right
})

# --- 5. the texts ------------------------------------------------------------------

test_that("the README's builder: the sentences on orders, and no words for another reading", {
  b <- .p7_builder(); k <- .p7_js("known_truth_order_size", simplifyVector = FALSE); t <- b$order_size_text(); r <- b$order_size_record(k); expect_identical(b$order_size_record(NULL), ""); expect_match(t, "[.]$"); expect_match(r, "^ All of this is about average prices")
  .p7_has(r, "rises by 0.121% (0.085 to 0.158), larger orders take off 0.150%, and the average price moves by \u22120.028%"); at <- function(x, kind, m) { z <- Filter(function(v) v$kind == kind && v$measure == m && v$lag == 3L, x)[[1L]]; .p7_n(z$response, 3L) }; .p7_has(r, sprintf("at %s%% over three years for BACI's %s%%", at(k$readings, "discount", "own"), at(k$baci, "BACI", "own")), sprintf("at %s%% for BACI's %s%%", at(k$readings, "discount_shared", "all"), at(k$baci, "BACI", "all")))
  other <- k; other$reading[[4L]]$ruled_out <- TRUE; expect_error(b$order_size_record(other), "reads another way now"); b$PRICES$PRICE_STUDIES$ganapati$price <- -0.3; expect_error(b$order_size_text(), "do not cancel"); expect_error(b$.ps_row("nobody"), "has no nobody")
  b <- .p7_builder(); readme <- .p7_flat("README.md"); .p7_has(readme, b$order_size_text()); .p7_has(.p7_flat("docs", "hf_dataset_card.md"), b$order_size_text()); .p7_has(.p7_flat("docs", "known_limitations_record.md"), r)
  for (x in list(readme, .p7_flat("docs", "hf_dataset_card.md"))) { expect_false(grepl("elastic, as far as prices show", x, fixed = TRUE)); .p7_has(x, "So supply is close to perfectly elastic as far as average prices between two countries show") }
})

test_that("methodology, queue, estimator and guide have the record's numbers", {
  k <- .p7_js("known_truth_order_size"); r <- data.table::as.data.table(k$readings)[lag == 3L]; b <- data.table::as.data.table(k$baci)[lag == 3L]; ci <- function(z) sprintf("%s (%s to %s)", .p7_n(z$response, 3L), .p7_n(z$lo, 3L), .p7_n(z$hi, 3L)); m <- .p7_flat("docs", "methodology", "stage2_country.md"); q <- .p7_flat("docs", "measurement_log.md"); S <- .p7_study()$price_studies(); s2 <- .p7_js("stage2b_summary")
  for (x in unique(r$kind)) { z <- r[kind == x]; .p7_has(m, sprintf("| %s | %s | %s | %s |", ci(z[measure == "own"]), .p7_n(z[measure == "own"]$true, 3L), ci(z[measure == "all"]), if (k$reading$ruled_out[k$reading$kind == x]) "ruled out" else "not ruled out")) }; .p7_has(m, sprintf("| BACI | %s | | %s | |", ci(b[measure == "own"]), ci(b[measure == "all"])))
  o <- S[S$id == "ganapati_order", ]; .p7_has(m, "**Behind a flat average price** (patch 0207)", sprintf("moved by %s%% (%s to %s) with each 1%%", .p7_n(o$slope, 3L), .p7_n(o$lo, 3L), .p7_n(o$hi, 3L)), sprintf("an optimal tariff of %.0f%% (%.0f%% to %.0f%%)", 100 * o$slope, 100 * o$lo, 100 * o$hi), sprintf("reads a median of %s where they show 0.01", .p7_n(s2$gamma_median)))
  a <- function(m0, kinds) vapply(kinds, function(x) formatC(r[kind == x & measure == m0]$response, digits = 3, format = "f"), ""); w <- function(v) sprintf("%s, %s, %s and %s", v[1L], v[2L], v[3L], v[4L]); ord <- c("discount", "discount_shared", "flat", "discount_own"); .p7_has(q, "(o) *Is supply flat, or are larger orders cheaper while costs rise?", paste0("(a) reads ", w(a("own", ord)), ", for ", formatC(b[measure == "own"]$response, digits = 3, format = "f"), " on BACI"), paste0("(h) reads ", w(a("all", ord)), ", for ", formatC(b[measure == "all"]$response, digits = 3, format = "f")), "0.08 for (a)", "0.05 for (h)", "**Patch 0207 (2026-12-30), no estimate changes:** (o).")
  gap <- r[measure == "own", response - true]; expect_identical(c(sprintf("%.2f", min(gap)), sprintf("%.2f", max(gap))), c("0.03", "0.07")); .p7_has(q, "(a) lies 0.03 to 0.07 above the slope", sprintf("It reads %s at most", formatC(max(r[measure == "together"]$response), digits = 3, format = "f"))); g <- k$reading$own_gap[!k$reading$ruled_out]; expect_true(all(g > 0 & g < 0.01)); expect_false(grepl("@@", q, fixed = TRUE))
  g <- .p7_flat("paper", "README.md"); av <- S$slope[S$id %in% c("amiti", "fajgelbaum", "khandelwal_2018", "khandelwal_2025", "ganapati")]; .p7_has(g, sprintf("from %s%% to %s%% for 1%% more bought, in quantity", .p7_n(min(av)), .p7_n(max(av))), sprintf("Between %s and %s in all of them", .p7_n(min(av)), .p7_n(max(av))), sprintf("Both slopes, %s and %s.", .p7_n(o$slope), .p7_n(S$slope[S$id == "ganapati_discount"])), sprintf("The method's median is %s%%, more than twice the steepest number", .p7_n(s2$gamma_median))); expect_gt(s2$gamma_median, 2 * max(S$hi[S$id == "alviarez"], S$slope, na.rm = TRUE))
  tg <- data.table::as.data.table(.p7_js("price_response_census_v0161")$together)[sample == "all" & years == "all" & lag == 3L]; .p7_has(g, sprintf("an exporter's average price rises by %s%% with 1%% more sales, by value, to all markets (Table A8, (b))", .p7_n(tg$response, 3L)))
  gr <- data.table::as.data.table(.p7_js("exporter_supply_census_v0161")$groups)[sample == "all" & years == "all"]; expect_identical(gr$group[which.max(gr$response)], "food"); .p7_has(g, "food is the steepest group here (Table 6)"); .p7_has(.p7_flat("docs", "methodology", "estimator.md"), "cannot be seen: BACI has neither orders nor firms", "go with an average price higher by")
})
