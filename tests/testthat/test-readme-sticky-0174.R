# ============================================================================
# test-readme-sticky-0174.R  (patch 0174: the README and the record word the
# sticky gamma_V lookup, and the settling wording follows the census reading)
#
# The sticky lookup (patches 0172-0173) is the default since patch 0173 and
# first ships in v0.15.0. Through patch 0173 a table refreshed with it stopped
# the README build (gvr_sticky_guard); since 0174 the overview, the `sigma`
# row, the `gamma_v_resid` row and the record's section 12 say it. The rows
# still moving at the cap were worded for v0.14.0's census reading only
# (UNSETTLED: "do not settle"); since 0174 the clause and the section follow
# the reading of the release run's settling census -- UNSETTLED (v0.14.0's
# words, unchanged), DRIFT, TWO-VALUE CYCLE or SETTLED. Locks:
#   1. gvr_sticky() reads stage2b_summary.json's gamma_v_refresh$sticky;
#   2. the sticky insertions, and nothing new without a sticky lookup;
#   3. the settling clause and section under each reading;
#   4. the wiring: the record template passes the sticky census, the guard
#      is gone.
# ============================================================================

.r174_root <- function() dirname(locate_source_dir())
.r174_rd <- function(...) paste(readLines(file.path(.r174_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
.r174_fns <- function(script) {
  ex <- parse(file.path(.r174_root(), script), keep.source = FALSE)
  env <- new.env(parent = globalenv())
  for (x in ex)
    if (is.call(x) && identical(x[[1L]], as.name("<-")) && is.name(x[[2L]]) && is.call(x[[3L]]) && identical(x[[3L]][[1L]], as.name("function")))
      eval(x, envir = env)
  env
}
.r174_steps <- function(sh, sc) lapply(seq_along(sh), function(i) list(refresh = i, share_rows_gt_1pct = sh[i], share_cells_tariff_gt_1pct = sc[i]))
.r174_s2b <- function(met = FALSE, sticky = TRUE, n = 8L) {
  sh <- c(0.179, 0.058, 0.026, 0.019, 0.013, 0.011, 0.009, 0.008)[seq_len(n)]
  sc <- c(0.403, 0.137, 0.060, 0.044, 0.028, 0.022, 0.017, 0.015)[seq_len(n)]
  g <- list(present = TRUE, n_refresh = n, steps = .r174_steps(sh, sc),
            resid = list(n_filled = 4995296, denominator = 6841382, p50 = 4.9e-06, p90 = 0.00037, p99 = 0.0079, share_lt_1e2 = 0.992),
            rule = list(until = 0.01, cap = 8, met = met))
  if (sticky) g$sticky <- list(from = 3, n_sticky = n - 2L, carried_last = 11165)
  list(sigma_update = list(scope = "2a2b"), gamma_v_refresh = g)
}
.r174_settle <- function(reading, back = 0.12, reversed = 0.15) {
  d <- list(last = list(refresh = 8, movers = 39500, tier1_share = 0.89, goods = 1050, goods_total = 1240, back_share = back, reversed_share = reversed))
  if (!is.null(reading)) d$reading <- reading
  list(key = "refresh_settling_census_v0150", data = d)
}

test_that("gvr_sticky() reads the summary's sticky block; NULL without one", {
  e <- .r174_fns("scripts/build_readme.R")
  sk <- e$gvr_sticky(.r174_s2b())
  expect_identical(sk$from, 3L); expect_identical(sk$n, 6L); expect_equal(sk$kept, 11165)
  expect_null(e$gvr_sticky(.r174_s2b(sticky = FALSE))); expect_null(e$gvr_sticky(NULL)); expect_null(e$gvr_sticky(list(gamma_v_refresh = list(sticky = list()))))
  expect_null(e$gvr_sticky(list(gamma_v_refresh = list(sticky = list(n_sticky = 6)))))             # no first refresh: not usable
  expect_true(is.na(e$gvr_sticky(list(gamma_v_refresh = list(sticky = list(from = 3, n_sticky = 6))))$kept))
  expect_identical(e$gvr_sticky_clause(.r174_s2b(sticky = FALSE)), "")
})

test_that("the overview, the sigma row and the gamma_v_resid row say the sticky lookup; nothing new without it", {
  e <- .r174_fns("scripts/build_readme.R")
  s8 <- .r174_s2b(); u8 <- .r174_s2b(sticky = FALSE)
  ov <- e$overview_update_tail(s8)
  expect_match(ov, paste0("runs at it nine times, the last eight with the exporter γ_V lookup rebuilt from the table before each ",
                          "(since v0.15.0 sticky from the third refresh on: a row that drops out of the lookup keeps its last value) — ",
                          "the refreshes stop at the first that moves fewer than 1% of directly estimated rows and of cells' `opt_tariff` by more than 1%, or after eight; ",
                          "in this release the eighth still did not meet that rule"), fixed = TRUE)
  expect_identical(sub(" (since v0.15.0 sticky from the third refresh on: a row that drops out of the lookup keeps its last value)", "", ov, fixed = TRUE), e$overview_update_tail(u8))
  sr <- e$sigma_row_pass_tail(s8)
  expect_match(sr, "or eight at most, with the sticky lookup from the third since v0.15.0; in this release the eighth still did not meet that rule; see `gamma_v_resid`", fixed = TRUE)
  expect_identical(sub(", with the sticky lookup from the third since v0.15.0", "", sr, fixed = TRUE), e$sigma_row_pass_tail(u8))
  m5 <- .r174_s2b(met = TRUE, n = 5L)
  expect_match(e$sigma_row_pass_tail(m5), "by more than 1%, with the sticky lookup from the third since v0.15.0, five in this release; see `gamma_v_resid`", fixed = TRUE)
  g8 <- e$gvr_row_tail(s8, list(key = "sigma_update_sensitivity_census_v0150"))
  cl <- paste0("; since v0.15.0 the lookup is sticky from the third refresh on: a row that drops out of it between refreshes — its estimate stops converging or crosses the γ trim cut — ",
               "keeps its last value instead of falling back to the Stage-2a regional median (patches 0172–0173, adopted on the 2% runs by `docs/results/refresh_sticky_census.md`); ",
               "the last refresh kept 11,165 such rows")
  expect_match(g8, paste0("(the rule fixed in patch 0169, at most eight refreshes)", cl, "; here the eighth, the cap, still did not meet it"), fixed = TRUE)
  expect_match(g8, "the eighth 0.8% and 1.5% (`docs/results/sigma_update_sensitivity_census_v0150.md`) — so the published γ is not at its γ_V fixed point", fixed = TRUE)
  expect_identical(sub(cl, "", g8, fixed = TRUE), e$gvr_row_tail(u8, list(key = "sigma_update_sensitivity_census_v0150")))
  expect_false(grepl("sticky", e$gvr_row_tail(u8, list(key = "x")), fixed = TRUE))
})

test_that("the settling clause follows the census reading; v0.14.0's words for UNSETTLED and for a census without a reading", {
  e <- .r174_fns("scripts/build_readme.R")
  s8 <- .r174_s2b()
  who <- "of the 39,500 rows the eighth refresh moved by more than 1% (89% of them Tier 1, in 1,050 of 1,240 goods)"
  un <- paste0(" The rows still moving at the end do not settle: ", who, ", 33% were back within 1% of their value two refreshes earlier, and 86% of the rows that moved by more than 1% in both of the last two refreshes reversed direction (`docs/results/refresh_settling_census_v0150.md`). ",
               "For them the published γ is where the eighth refresh left it, not a fixed point; `gamma_v_resid` above 0.01 marks them.")
  expect_identical(e$gvr_settle_clause(s8, .r174_settle("UNSETTLED", 0.33, 0.86)), un)
  expect_identical(e$gvr_settle_clause(s8, .r174_settle(NULL, 0.33, 0.86)), un)                       # v0.14.0's census kind
  expect_identical(e$gvr_settle_clause(s8, .r174_settle("SOMETHING ELSE", 0.33, 0.86)), un)
  expect_identical(e$gvr_settle_clause(s8, .r174_settle("DRIFT")),
                   paste0(" The rows still moving at the end are still converging: ", who, ", 12% were back within 1% of their value two refreshes earlier, and only 15% of the rows that moved by more than 1% in both of the last two refreshes reversed direction (`docs/results/refresh_settling_census_v0150.md`) — ",
                          "they drift toward their fixed point, so more refreshes would move them further. For them the published γ is where the eighth refresh left it, not a fixed point; `gamma_v_resid` above 0.01 marks them."))
  cy <- e$gvr_settle_clause(s8, .r174_settle("TWO-VALUE CYCLE", 0.85, 0.92))
  expect_match(cy, paste0(" The rows still moving at the end alternate between two values: ", who, ", 85% were back within 1%"), fixed = TRUE)
  expect_match(cy, "For them the published γ is the value the eighth refresh landed on, one of the two; `gamma_v_resid` above 0.01 marks them.", fixed = TRUE)
  se <- e$gvr_settle_clause(s8, .r174_settle("SETTLED"))
  expect_match(se, paste0(" The rows still moving at the end are few: ", who, ", 12% were back within 1% of their value two refreshes earlier (`docs/results/refresh_settling_census_v0150.md`); "), fixed = TRUE)
  expect_false(grepl("reversed direction", se, fixed = TRUE))
  # nothing when the rule was met or there is no census
  expect_identical(e$gvr_settle_clause(.r174_s2b(met = TRUE, n = 5L), .r174_settle("DRIFT")), "")
  expect_identical(e$gvr_settle_clause(s8, NULL), "")
})

test_that("the record's section 12: the title and the reading follow the census; the sticky sentence with the 2% rehearsal", {
  e <- .r174_fns("scripts/build_readme.R")
  s8 <- .r174_s2b(); u8 <- .r174_s2b(sticky = FALSE)
  sticky <- list(verdict = list(runs = 4, complete = 4, met = 3, same_products = 4, reading = "ADOPT"))
  damp <- list(verdict = list(runs = 4, complete = 4, met = 3, same_point = 0, reading = "NOT ADOPTED"))
  titles <- c(UNSETTLED = "leave a tail that does not settle", DRIFT = "stop before their tail has converged",
              `TWO-VALUE CYCLE` = "leave a tail that alternates between two values", SETTLED = "stop at the cap with a small tail")
  for (rd in names(titles))
    expect_match(e$gvr_settle_section(s8, .r174_settle(rd), damp, sticky), sprintf("\n- **§12. The γ_V refreshes %s (since v0.14.0).**", titles[[rd]]), fixed = TRUE, info = rd)
  d12 <- e$gvr_settle_section(s8, .r174_settle("DRIFT"), damp, sticky)
  st <- paste0(" Since v0.15.0 the refreshes from the third on run with the sticky lookup (patches 0172–0173): a row that drops out of the exporter γ_V lookup between refreshes keeps its last value instead of falling back to the Stage-2a regional median; ",
               "on the 2% runs it met the rule in three of four and left the product table the same in all four (`docs/results/refresh_sticky_census.md`); ",
               "on the full data it did not meet the rule within the cap, and the last refresh kept 11,165 such rows.")
  expect_match(d12, paste0("in this release the eighth still moved 0.8% of rows and 1.5% of cells (the two before it: 1.1% and 2.2%, 0.9% and 1.7%).", st, " Of the 39,500 rows the eighth refresh moved by more than 1%, 89% are Tier 1"), fixed = TRUE)
  expect_match(d12, "12% were back within 1% of their value two refreshes earlier and only 15% of those that moved in both of the last two refreshes reversed direction (`docs/results/refresh_settling_census_v0150.md`): they drift toward their fixed point rather than jump back and forth, so more refreshes would move them further.", fixed = TRUE)
  expect_match(d12, "Damping the refreshes (patch 0170) met the rule on three of four 2% runs", fixed = TRUE)
  expect_match(d12, "Their published γ is where the last refresh left it; read `gamma_v_resid` above 0.01 as unsettled.", fixed = TRUE)
  # without the sticky census: no rehearsal clause; with fewer same-product runs: the count; without the sticky lookup: no sentence
  expect_match(e$gvr_settle_section(s8, .r174_settle("DRIFT"), damp), "regional median; on the full data it did not meet the rule within the cap, and the last refresh kept 11,165 such rows.", fixed = TRUE)
  st3 <- list(verdict = list(runs = 4, met = 3, same_products = 3))
  expect_match(e$gvr_settle_section(s8, .r174_settle("DRIFT"), damp, st3), "met the rule in three of four and left the product table the same in three (", fixed = TRUE)
  expect_false(grepl("Since v0.15.0", e$gvr_settle_section(u8, .r174_settle("UNSETTLED"), damp, sticky), fixed = TRUE))
  # v0.14.0's section is unchanged on a summary without the sticky lookup
  expect_identical(e$gvr_settle_section(u8, .r174_settle("UNSETTLED", 0.33, 0.86), damp, sticky), e$gvr_settle_section(u8, .r174_settle(NULL, 0.33, 0.86), damp))
  expect_identical(e$gvr_settle_section(.r174_s2b(met = TRUE, n = 5L), .r174_settle("DRIFT"), damp, sticky), "")
})

test_that("the wiring: the record template passes the sticky census; the guard is gone", {
  expect_match(.r174_rd("docs", "known_limitations_record.template.md"), "{{gvr_settle_section(r$stage2b, SETTLE, DAMP, STICKY)}}", fixed = TRUE)
  br <- .r174_rd("scripts", "build_readme.R")
  expect_match(br, 'render_env$STICKY <- r[["refresh_sticky_census"]]', fixed = TRUE)
  expect_false(grepl("gvr_sticky_guard(r[[", br, fixed = TRUE))
  expect_false(grepl("stop(\"build_readme: the refreshes ran with the sticky lookup", br, fixed = TRUE))
})
