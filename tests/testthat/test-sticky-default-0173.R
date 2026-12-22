# ============================================================================
# test-sticky-default-0173.R  (patch 0173: the sticky gamma_V lookup becomes
# the default)
#
# The 2% rehearsal of patch 0172 read ADOPT under the rule fixed in
# docs/next_session_queue.md (d), so the sticky lookup is the default: a run
# with no flag uses it from refresh 3, --stage2-gamma-v-refresh-no-sticky
# restores the rule of every release through v0.14.0, and the runner's header
# says which. Locks the CLI, the header, the reading in the queue and the
# note, and -- once they are in the repo -- the two rehearsal records.
# ============================================================================

.r173_root <- function() dirname(locate_source_dir())
.r173_rd <- function(...) paste(readLines(file.path(.r173_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")

test_that("CLI: the sticky lookup is on by default; --stage2-gamma-v-refresh-no-sticky turns it off and wins in either order", {
  src_dir <- locate_source_dir(); source(file.path(src_dir, "parse_cli.R"), local = TRUE)
  td <- tempfile("te_r173c_"); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  base <- c("--data", td, "--out-dir", file.path(td, "out"))
  expect_true(parse_cli(args = base)$stage2_sticky_lookup)
  expect_true(parse_cli(args = c(base, "--stage2-gamma-v-refresh-sticky"))$stage2_sticky_lookup)       # explicit: changes nothing
  expect_false(parse_cli(args = c(base, "--stage2-gamma-v-refresh-no-sticky"))$stage2_sticky_lookup)
  expect_false(parse_cli(args = c(base, "--stage2-gamma-v-refresh-no-sticky", "--stage2-gamma-v-refresh-sticky"))$stage2_sticky_lookup)
  expect_false(parse_cli(args = c(base, "--stage2-gamma-v-refresh-sticky", "--stage2-gamma-v-refresh-no-sticky"))$stage2_sticky_lookup)   # patch 0173b: either order, any optparse
  expect_false(parse_cli(args = base)$stage2_sticky_off)
  expect_identical(parse_cli(args = base)$stage2_sticky_from, 3L)
  run <- .r173_rd("scripts", "run_estimation.R")
  expect_match(run, "else if (.gvr_cap > 0L) \"; lookup not sticky (--stage2-gamma-v-refresh-no-sticky: the rule through v0.14.0)\"", fixed = TRUE)
  expect_match(run, "gvr_sticky <- isTRUE(opts$stage2_sticky_lookup %||% TRUE)", fixed = TRUE)
  expect_match(run, "sticky = isTRUE(opts$stage2_sticky_lookup %||% TRUE)", fixed = TRUE)
  cli <- .r173_rd("R", "parse_cli.R")
  expect_match(cli, "make_option(c(\"--stage2-gamma-v-refresh-sticky\"), action = \"store_true\", default = TRUE", fixed = TRUE)
  expect_match(cli, "make_option(c(\"--stage2-gamma-v-refresh-no-sticky\"), action = \"store_true\", default = FALSE, dest = \"stage2_sticky_off\"", fixed = TRUE)
  expect_match(cli, "if (isTRUE(opts$stage2_sticky_off)) opts$stage2_sticky_lookup <- FALSE", fixed = TRUE)   # patch 0173b
})

test_that("the reading of (d) in the queue and the note", {
  q <- .r173_rd("docs", "next_session_queue.md")
  expect_match(q, "*Reading of (d) (2026-12-22, patch 0173): **ADOPT**.*", fixed = TRUE)
  expect_match(q, "met the stop rule in three of the four runs -- odd at its sixth refresh, early at its fourth, late at its fifth", fixed = TRUE)
  expect_match(q, "no product's median gamma moved by more than 0.6% and no median opt_tariff by more than 1.0%", fixed = TRUE)
  expect_match(q, "the sticky lookup is the default since patch 0173 (`--stage2-gamma-v-refresh-no-sticky` restores the rule through v0.14.0)", fixed = TRUE)
  expect_match(q, "read ADOPT under (d)'s rule and is the default since patch 0173", fixed = TRUE)
  m <- .r173_rd("docs", "methodology", "stage2_country.md")
  expect_match(m, "It read ADOPT (patch 0173): the sticky continuations met the stop rule in three of the four runs", fixed = TRUE)
})

test_that("the rehearsal records, once committed, say ADOPT", {
  rec <- file.path(.r173_root(), "docs", "results", "refresh_sticky_census.md")
  skip_if_not(file.exists(rec), "the rehearsal records are not in this tree yet (they are copied from ..\\te_p0172 before the 0173 commit)")
  md <- .r173_rd("docs", "results", "refresh_sticky_census.md")
  expect_match(md, "**Reading: ADOPT.** MET in 3 of 4 runs, SAME PRODUCTS in 4 of 4", fixed = TRUE)
  js <- jsonlite::fromJSON(file.path(.r173_root(), "results", "refresh_sticky_census.json"), simplifyVector = FALSE)
  expect_identical(js$verdict$reading, "ADOPT"); expect_identical(js$verdict$met, 3L); expect_identical(js$verdict$same_products, 4L)
  tail <- .r173_rd("docs", "results", "refresh_tail_census_sticky.md")
  for (n in c("odd", "even", "early", "late")) expect_match(tail, sprintf("| te_p0172/%s | ", n), fixed = TRUE)
  expect_identical(lengths(regmatches(tail, gregexpr("\\| te_p0172/[a-z]+ \\| [0-9] \\(sticky from refresh 3\\) \\|", tail))), 4L)
  expect_true(file.exists(file.path(.r173_root(), "results", "refresh_tail_census_sticky.json")))
})
