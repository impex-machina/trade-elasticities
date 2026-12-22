# ============================================================================
# test-refresh-settling-0171.R  (patch 0171: v0.14.0's refreshes reached the
# cap without meeting the stop rule, and the rows still moving do not settle)
#
# Locks:
#   1. analysis/refresh_settling_census.R on synthetic run folders: a
#      two-value cycle, a drift, rows that jump without returning, and a
#      settled run read as such; the record's fields and lines;
#   2. scripts/build_readme.R: when the rule was not met, the overview and the
#      sigma row say the cap was reached (not "until"), the gamma_v_resid row
#      gains the settling clause from the census, and the record gains its
#      section 12 (with the damping rehearsal's verdict when recorded); when
#      the rule was met, or there is no census, nothing changes;
#   3. the templates call the new phrases; the queue and the methodology note
#      record the box session, the rehearsal's reading and the open item.
# ============================================================================

.r171_root <- function() dirname(locate_source_dir())
.r171_rd <- function(...) paste(readLines(file.path(.r171_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
.r171_fns <- function(script) {
  ex <- parse(file.path(.r171_root(), script), keep.source = FALSE)
  env <- new.env(parent = globalenv())
  for (x in ex)
    if (is.call(x) && identical(x[[1L]], as.name("<-")) && is.name(x[[2L]]) && is.call(x[[3L]]) && identical(x[[3L]][[1L]], as.name("function")))
      eval(x, envir = env)
  env
}
.r171_run <- function(args) {
  out <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), args, stdout = TRUE, stderr = TRUE))
  list(status = if (is.null(attr(out, "status"))) 0L else attr(out, "status"), out = paste(out, collapse = "\n"))
}

# a run folder with the tables before refreshes 5-8 and the final table; `move(r)` gives each row's ln-gamma offset at x_r
.r171_world <- function(dir, kind, move) {
  suppressPackageStartupMessages(library(data.table))
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  C <- "baci_hs92_v202601_elast_country_hs4"
  set.seed(20261221)
  b <- CJ(importer = sprintf("%02d", 1:30), exporter = sprintf("%02d", 1:20), good = sprintf("%04d", 1:5))
  b[, `:=`(tier = rep_len(c(1L, 1L, 0L, 2L, 1L, 1L, 2L), .N), convergence = 0L, trim_reason = NA_character_, g0 = exp(stats::rnorm(.N, -0.2, 0.4)))]
  for (r in 4:8) {
    x <- copy(b)[, gamma := g0 * exp(move(r, kind))][, g0 := NULL]
    x[, opt_tariff := 1 / stats::median(gamma), by = .(importer, good)]
    saveRDS(x, file.path(dir, if (r < 8) sprintf("%s_fixed_sigma_prerefresh%d.rds", C, r + 1L) else paste0(C, "_fixed_sigma.rds")))
  }
  fwrite(data.table(refresh = 1:8, share_rows_gt_1pct = c(0.179, 0.058, 0.031, 0.022, 0.018, 0.016, 0.016, 0.015),
                    share_cells_tariff_gt_1pct = c(0.403, 0.137, 0.074, 0.055, 0.045, 0.041, 0.038, 0.038)),
         file.path(dir, paste0(C, "_gamma_v_refresh.csv")))
  invisible(nrow(b))
}

test_that("the settling census reads a cycle, a drift, rows that jump without returning, and a settled run", {
  skip_if_not_installed("jsonlite")
  td <- normalizePath(tempfile("te_r171c_"), winslash = "/", mustWork = FALSE); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  n_rows <- 3000L
  sel <- function(k) (seq_len(n_rows) %% 20L) == 0L                     # 5% of rows move, the rest stay put
  moves <- list(
    cycle = function(r, k) ifelse(sel(), 0.03 * (-1)^r, 0),
    drift = function(r, k) ifelse(sel(), 0.02 * r, 0),
    jumps = function(r, k) ifelse(sel(), c(0, 0.04, -0.03, 0.05, -0.05)[r - 3L] * ((seq_len(n_rows) %% 3L) + 1L), 0),
    still = function(r, k) rep(0, n_rows))
  want <- c(cycle = "TWO-VALUE CYCLE", drift = "DRIFT", jumps = "UNSETTLED", still = "SETTLED")
  for (k in names(moves)) {
    d <- file.path(td, k); .r171_world(d, k, moves[[k]])
    r <- .r171_run(c(shQuote(file.path(.r171_root(), "analysis", "refresh_settling_census.R")), "--run", shQuote(d),
                     "--md", shQuote(file.path(d, "s.md")), "--json", shQuote(file.path(d, "s.json"))))
    expect_identical(r$status, 0L, info = paste(k, r$out))
    j <- jsonlite::fromJSON(file.path(d, "s.json"), simplifyVector = FALSE)
    expect_identical(j$reading, want[[k]], info = k)
    md <- paste(readLines(file.path(d, "s.md"), warn = FALSE), collapse = "\n")
    expect_match(md, sprintf("**Reading: %s.**", want[[k]]), fixed = TRUE)
    expect_identical(j$meta$refreshes, 8L); expect_identical(j$meta$first, 6L); expect_length(j$per_refresh, 4L)
    expect_identical(j$meta$rows_read, n_rows)
  }
  jc <- jsonlite::fromJSON(file.path(td, "cycle", "s.json"), simplifyVector = FALSE)
  expect_identical(jc$last$movers, 150L); expect_equal(jc$last$back_share, 1); expect_equal(jc$last$reversed_share, 1)
  expect_equal(jc$per_refresh[[4]]$rows$moved2, 0); expect_equal(jc$per_refresh[[4]]$rows$moved1, 0.05)
  expect_identical(jc$last$goods, 1L); expect_identical(jc$last$goods_total, 5L)                   # every 20th row in key order is good 0005
  expect_identical(jc$last$top_goods[[1]]$good, "0005"); expect_identical(jc$last$top_goods[[1]]$movers, 150L); expect_identical(jc$last$top_goods[[1]]$rows, 600L)
  expect_equal(jc$last$tier1_share, sum(rep_len(c(1L, 1L, 0L, 2L, 1L, 1L, 2L), n_rows)[seq_len(n_rows) %% 20L == 0L] == 1L) / 150)
  expect_true(jc$last$tier1_share > 0 && jc$last$tier1_share < 1)
  jd <- jsonlite::fromJSON(file.path(td, "drift", "s.json"), simplifyVector = FALSE)
  expect_equal(jd$last$reversed_share, 0); expect_equal(jd$last$back_share, 0); expect_equal(jd$per_refresh[[4]]$rows$moved2, 0.05)
  expect_identical(jsonlite::fromJSON(file.path(td, "still", "s.json"), simplifyVector = FALSE)$last$movers, 0L)
  md <- paste(readLines(file.path(td, "jumps", "s.md"), warn = FALSE), collapse = "\n")
  expect_match(md, "| refresh | log: rows moved > 1% | log: cells | rows: moved1 | moved2 | persist | flip |", fixed = TRUE)
  expect_match(md, "## The last refresh (8)", fixed = TRUE)
  # refused: no log, or tables missing
  expect_false(identical(.r171_run(c(shQuote(file.path(.r171_root(), "analysis", "refresh_settling_census.R")), "--run", shQuote(td)))$status, 0L))
  unlink(file.path(td, "cycle", "baci_hs92_v202601_elast_country_hs4_fixed_sigma_prerefresh6.rds"))
  r <- .r171_run(c(shQuote(file.path(.r171_root(), "analysis", "refresh_settling_census.R")), "--run", shQuote(file.path(td, "cycle")),
                   "--md", shQuote(file.path(td, "x.md")), "--json", shQuote(file.path(td, "x.json"))))
  expect_false(identical(r$status, 0L)); expect_match(r$out, "missing in .*prerefresh6.rds")
})

test_that("README and record: the cap reached without the rule met, the settling clause, section 12; nothing new when the rule was met", {
  e <- .r171_fns("scripts/build_readme.R")
  st <- function(sh, sc) lapply(seq_along(sh), function(i) list(refresh = i, share_rows_gt_1pct = sh[i], share_cells_tariff_gt_1pct = sc[i]))
  res <- list(n_filled = 4994870, denominator = 6841382, p50 = 6.7e-06, p90 = 0.00049, p99 = 0.0186, share_lt_1e2 = 0.985)
  sh8 <- c(0.179, 0.058, 0.031, 0.022, 0.018, 0.016, 0.016, 0.015); sc8 <- c(0.403, 0.137, 0.074, 0.055, 0.045, 0.041, 0.038, 0.038)
  s8 <- list(sigma_update = list(scope = "2a2b"), gamma_v_refresh = list(present = TRUE, n_refresh = 8, steps = st(sh8, sc8), resid = res,
                                                                          rule = list(until = 0.01, cap = 8, met = FALSE)))
  settle <- list(key = "refresh_settling_census_v0140",
                 data = list(reading = "UNSETTLED", last = list(refresh = 8, movers = 70075, tier1_share = 0.9056, goods = 1138, goods_total = 1240,
                                                               back_share = 0.343, reversed_share = 0.866)))
  damp <- list(verdict = list(runs = 4, complete = 4, met = 3, same_point = 0, reading = "NOT ADOPTED"))
  # the overview and the sigma row: the cap, not "until"
  ov <- e$overview_update_tail(s8)
  expect_match(ov, "runs at it nine times, the last eight with the exporter γ_V lookup rebuilt from the table before each — the refreshes stop at the first that moves fewer than 1% of directly estimated rows and of cells' `opt_tariff` by more than 1%, or after eight; in this release the eighth still did not meet that rule", fixed = TRUE)
  expect_false(grepl(", until one moves", ov, fixed = TRUE))
  expect_match(e$sigma_row_pass_tail(s8), "followed by γ_V refreshes — since v0.14.0 until one moves fewer than 1% of rows and of cells' `opt_tariff` by more than 1%, or eight at most; in this release the eighth still did not meet that rule; see `gamma_v_resid`", fixed = TRUE)
  # the gamma_v_resid row: the 0169 sentence, then the settling clause
  g8 <- e$gvr_row_tail(s8, list(key = "sigma_update_sensitivity_census_v0140"))
  expect_match(g8, "here the eighth, the cap, still did not meet it — the first moved 17.9% of directly estimated rows by more than 1% and the `opt_tariff` of 40.3% of cells, the second 5.8% and 13.7%", fixed = TRUE)
  expect_match(g8, "the eighth 1.5% and 3.8% (`docs/results/sigma_update_sensitivity_census_v0140.md`) — so the published γ is not at its γ_V fixed point", fixed = TRUE)
  cl <- e$gvr_settle_clause(s8, settle)
  expect_identical(cl, paste0(" The rows still moving at the end do not settle: of the 70,075 rows the eighth refresh moved by more than 1% (91% of them Tier 1, in 1,138 of 1,240 goods), ",
                              "34% were back within 1% of their value two refreshes earlier, and 87% of the rows that moved by more than 1% in both of the last two refreshes reversed direction (`docs/results/refresh_settling_census_v0140.md`). ",
                              "For them the published γ is where the eighth refresh left it, not a fixed point; `gamma_v_resid` above 0.01 marks them."))
  # the record's section 12
  s12 <- e$gvr_settle_section(s8, settle, damp)
  expect_match(s12, "\n- **§12. The γ_V refreshes leave a tail that does not settle (since v0.14.0).**", fixed = TRUE)
  expect_match(s12, "in this release the eighth still moved 1.5% of rows and 3.8% of cells (the two before it: 1.6% and 4.1%, 1.6% and 3.8%)", fixed = TRUE)
  expect_match(s12, "Damping the refreshes (patch 0170) met the rule on three of four 2% runs but its endpoint could not be shown to be the undamped refreshes' (the same-point check passed on none of them)", fixed = TRUE)
  expect_match(s12, "read `gamma_v_resid` above 0.01 as unsettled.", fixed = TRUE)
  expect_false(grepl("Damping", e$gvr_settle_section(s8, settle), fixed = TRUE))       # no rehearsal record: no damping sentence
  # nothing new when the rule was met, when there is no rule, or no census
  s5 <- s8; s5$gamma_v_refresh$n_refresh <- 5; s5$gamma_v_refresh$steps <- st(sh8[1:5], sc8[1:5]); s5$gamma_v_refresh$rule$met <- TRUE
  for (s in list(s5, list(gamma_v_refresh = list(present = TRUE, n_refresh = 2, steps = st(sh8[1:2], sc8[1:2]), resid = res))))
    { expect_identical(e$gvr_settle_clause(s, settle), ""); expect_identical(e$gvr_settle_section(s, settle, damp), "") }
  expect_identical(e$gvr_settle_clause(s8, NULL), ""); expect_identical(e$gvr_settle_section(s8, NULL, damp), "")
  expect_match(e$overview_update_tail(s5), ", until one moves fewer than 1% of directly estimated rows and of cells' `opt_tariff` by more than 1%", fixed = TRUE)
  expect_match(e$sigma_row_pass_tail(s5), "by more than 1%, five in this release; see `gamma_v_resid`", fixed = TRUE)
})

test_that("the templates call the new phrases; the queue and the methodology note record v0.14.0's refreshes", {
  tpl <- .r171_rd("README.template.md")
  expect_true(grepl("{{gvr_row_tail(r$stage2b, SUSC_FULL)}}{{gvr_settle_clause(r$stage2b, SETTLE)}} |", tpl, fixed = TRUE))
  expect_true(grepl("and period.{{gvr_settle_section(r$stage2b, SETTLE, DAMP, STICKY)}}", .r171_rd("docs", "known_limitations_record.template.md"), fixed = TRUE))   # patch 0174: + the sticky census
  br <- .r171_rd("scripts", "build_readme.R")
  expect_match(br, 'render_env$SETTLE <- pick_latest("refresh_settling_census")', fixed = TRUE)
  expect_match(br, 'render_env$DAMP <- r[["refresh_damp_census"]]', fixed = TRUE)
  q <- .r171_rd("docs", "next_session_queue.md")
  expect_match(q, "**Reading of (a) -- the box session of 2026-12-21 (`rc/v0.14.0rc1/out_S/`; patch 0171):**", fixed = TRUE)
  expect_match(q, "the stop rule was NOT met within the cap, so the eighth's table ships, as fixed above", fixed = TRUE)
  expect_match(q, "**Reading of (c) -- the rehearsal of 2026-12-18 (`docs/results/refresh_damp_census.md`): NOT ADOPTED.**", fixed = TRUE)
  expect_match(q, "*Open (since v0.14.0): the refreshes' unsettled tail.*", fixed = TRUE)
  m <- .r171_rd("docs", "methodology", "stage2_country.md")
  expect_match(m, "#### The refreshes on the full data (v0.14.0; patch 0171)", fixed = TRUE)
  expect_match(m, "Of the 70,075 rows the eighth refresh moved by more than 1%, 91% are Tier 1, spread over 1,138 of the 1,240 goods", fixed = TRUE)
})
