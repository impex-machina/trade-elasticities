# ============================================================================
# test-direct-supply-0191.R
#
# (patch 0191) On BACI the direct estimate of gamma did not advance, and the
# price response it was read against is about a tenth of what the published
# gammas imply. What the documents say of both is what
# results/direct_supply_trial.json holds:
#   1. the rule, applied again to the record's numbers, gives the verdict the
#      record and the queue name;
#   2. the reading in docs/next_session_queue.md, its open question on gamma's
#      level and docs/methodology/stage2_country.md quote the record;
#   3. the trial is closed: nothing in the pipeline uses the estimate, and no
#      document calls it under way.
# ============================================================================

.dc_root <- function() normalizePath(dirname(locate_source_dir()), winslash = "/")
.dc_text <- function(...) gsub("\\s+", " ", paste(readLines(file.path(.dc_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = " "))
.dc_json <- function() { skip_if_not_installed("jsonlite"); jsonlite::fromJSON(file.path(.dc_root(), "results", "direct_supply_trial.json")) }
.dc_has <- function(text, ...) for (x in c(...)) expect_true(grepl(x, text, fixed = TRUE), info = x)

test_that("the rule applied to the record's numbers gives the verdict the documents name", {
  skip_if_not_installed("data.table"); z <- .dc_json(); e <- new.env(); suppressPackageStartupMessages(library(data.table)); sys.source(file.path(.dc_root(), "analysis", "direct_supply_trial.R"), envir = e)
  g <- function(x) x[x$part == "markets", ]; b <- z$between; back <- b$r[b$what == "direct" & b$measure %in% c("gamma", "tariff")]; r <- e$dst_reading(back, g(z$published$gains), z$published$by_product, g(z$gains)[g(z$gains)$what == "difference", ], z$reading$check_used_for)
  expect_length(back, 2L); expect_identical(r$result, z$reading$result); expect_identical(r$comes_back, z$reading$comes_back); expect_identical(r$check_sees_direct, z$reading$check_sees_direct)
  q <- .dc_text("docs", "next_session_queue.md"); .dc_has(q, paste0("`docs/results/direct_supply_trial.md`): ", r$result, ".**")); .dc_has(.dc_text("docs", "results", "direct_supply_trial.md"), paste0("step 2): ", r$result, ".**"))
})

test_that("the queue and the methodology quote the record", {
  z <- .dc_json(); q <- .dc_text("docs", "next_session_queue.md"); m <- .dc_text("docs", "methodology", "stage2_country.md"); two <- function(x) sprintf("%.2f", x)
  b <- function(what, measure) two(z$between$r[z$between$what == what & z$between$measure == measure]); ci <- function(x, d = 2L) sprintf("%.*f [%.*f, %.*f]", d, x[[if (d == 2L) "r" else "gain"]], d, x$lo, d, x$hi); p <- z$published$by_product; g <- z$published$gains; at <- function(part, what) ci(g[g$part == part & g$what == what, ], 3L)
  .dc_has(q, sprintf("comes back at %s for gamma and %s for `opt_tariff` (the release's: %s and %s)", b("direct", "gamma"), b("direct", "tariff"), b("release", "gamma"), b("release", "tariff")),
          sprintf("goes with their own price response at %s", ci(p[p$what == "direct", ])), sprintf("no better for products, %s, and the two agree with each other at %s", ci(p[p$what == "release", ]), two(z$published$agree$gamma)),
          sprintf("(a gain of %s and %s,", at("markets", "release"), at("pairs", "release")), sprintf("hardly the direct one (%s and %s)", at("markets", "direct"), at("pairs", "direct")))
  minus <- function(x) gsub("-", "\u2212", x, fixed = TRUE)
  .dc_has(m, sprintf("at %s against %s for \u03b3 and %s against %s for `opt_tariff`", b("direct", "gamma"), b("release", "gamma"), b("direct", "tariff"), b("release", "tariff")), minus(ci(p[p$what == "direct", ])), minus(ci(p[p$what == "release", ])))
  # the levels: the median product's response, and what either gamma would make it
  l <- z$levels[1, ]; k <- z$published$medians; expect_equal(stats::median(k$response), l$response, tolerance = 1e-6); expect_equal(nrow(k), z$published$products)
  .dc_has(q, sprintf("(%s at the median product, against %s and %s)", two(l$response), two(l$g_release), two(l$g_direct)))                    # what became of the level: test-supply-level-0193.R
  .dc_has(m, sprintf("At the published \u03b3 that is %s%% at the median product.", two(l$g_release)))
  # what prices did, on all of BACI (patch 0204: the table had this trial's median and numbers of public extracts)
  w <- jsonlite::fromJSON(file.path(.dc_root(), "results", "price_response_census_v0161.json"))$pairs; row <- function(sample, lag, label) { x <- w[w$sample == sample & w$years == "all" & w$lag == lag, ]; f <- function(v) minus(sprintf("%.3f", v)); sprintf("| %s| %d year%s | %s [%s, %s] |", label, lag, if (lag == 1L) "" else "s", f(x$response), f(x$lo), f(x$hi)) }
  .dc_has(m, row("all", 1L, "all pairs "), row("all", 3L, ""), row("all", 5L, ""), row("largest", 3L, "the 30 largest importers "), row("middle", 3L, "the next 70 "), row("small", 3L, "the others "), row("by_weight", 3L, "products traded by weight (HS 01\u201340, 72\u201383) "))
})

test_that("the trial is closed: the pipeline does not use the direct estimate, and no document calls it under way", {
  f <- list.files(file.path(.dc_root(), c("R", "scripts")), "[.]R$", full.names = TRUE); use <- vapply(f, function(x) any(grepl("direct_supply", readLines(x, warn = FALSE, encoding = "UTF-8"), fixed = TRUE)), NA); expect_gt(length(f), 10L); expect_identical(basename(f[use]), "direct_supply.R")
  q <- .dc_text("docs", "next_session_queue.md"); m <- .dc_text("docs", "methodology", "stage2_country.md"); expect_false(grepl("is being tried", q, fixed = TRUE)); expect_false(grepl("The fourth is under way", q, fixed = TRUE)); expect_false(grepl("What BACI says is step 2 of (f)", m, fixed = TRUE)); expect_false(grepl("Whether it goes further is decided by", m, fixed = TRUE))
  # sections the documents send the reader to
  x <- readLines(file.path(.dc_root(), "docs", "methodology", "stage2_country.md"), warn = FALSE, encoding = "UTF-8"); for (h in c("\u03b3 from one regression: a trial, not adopted", "The level of \u03b3, seen from outside")) { expect_true(any(startsWith(x, paste("##", h))), info = h); .dc_has(q, paste0("\"", h, "\"")) }
})
