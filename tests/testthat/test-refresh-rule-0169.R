# ============================================================================
# test-refresh-rule-0169.R  (patch 0169: the gamma_V refreshes to a stated
# tolerance, and continuing an earlier run's refreshes)
#
# v0.13.0 ran exactly two refreshes after the sigma update; the second still
# moved 5.8% of directly estimated rows by more than 1%. Locks:
#   1. the CLI: a cap of 8 refreshes and the stop rule at 0.01 by default;
#      --stage2b-refresh-from validated (needs --stage2b-resume-from, a folder
#      that is not --out-dir, a cap of at least one, one update pass);
#   2. the helpers (R/iteration_helpers.R): the rule, the log row, the table
#      comparison, the sigma check, the loop's form of a finished table, and
#      refresh_continuation_open()'s refusals;
#   3. on the synthetic world, end to end: a run continued from a finished
#      run, and one continued from a run stopped during a refresh, reproduce
#      the uninterrupted run exactly (tables, refresh log, pass log); under
#      the defaults the run stops at the first refresh that meets the rule;
#      continuing a run that already met it, or with another Stage-2a table,
#      stops before anything is estimated;
#   4. analysis/00_setup.R and analysis/sigma_update_sensitivity_census.R read
#      the rule from the log; scripts/build_readme.R words it (met, not met
#      within the cap, met at the first) and keeps the v0.13.0 wording for a
#      log without it;
#   5. the README's product paragraph quotes the window runs once and says only
#      the odd/even halves share the full-panel inputs; the hash-check pointer
#      appears only when the window census checked the runs' inputs;
#   6. the card's v0.13.0 median of gamma_v_resid (8.5e-5), the queue's
#      pre-registered rule, the methodology note, and setup.sh's refusal to
#      place a 2a2b re-run as the Stage-1-sigma Stage 2a.
# ============================================================================

.r169_root <- function() dirname(locate_source_dir())
.r169_rd <- function(...) paste(readLines(file.path(.r169_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
.r169_run <- function(args, wd) {
  force(args)   # the paths are built before the working directory changes
  owd <- setwd(wd); on.exit(setwd(owd), add = TRUE)
  out <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), args, stdout = TRUE, stderr = TRUE))
  list(status = if (is.null(attr(out, "status"))) 0L else attr(out, "status"), out = paste(out, collapse = "\n"))
}
# every top-level function of a script, defined in one environment (nothing else of the script runs)
.r169_fns <- function(script) {
  ex <- parse(file.path(.r169_root(), script), keep.source = FALSE)
  env <- new.env(parent = globalenv())
  for (x in ex)
    if (is.call(x) && identical(x[[1L]], as.name("<-")) && is.name(x[[2L]]) && is.call(x[[3L]]) && identical(x[[3L]][[1L]], as.name("function")))
      eval(x, envir = env)
  env
}
.r169_helpers <- function() {
  e <- new.env(); for (f in c("R/utils_general.R", "R/iteration_helpers.R")) sys.source(file.path(.r169_root(), f), envir = e)
  e
}

test_that("CLI: a cap of 8 under the stop rule at 0.01; --stage2b-refresh-from validated", {
  src_dir <- locate_source_dir(); source(file.path(src_dir, "parse_cli.R"), local = TRUE)
  td <- tempfile("te_r169c_"); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  out <- file.path(td, "out"); prev <- file.path(td, "prev"); dir.create(prev)
  base <- c("--data", td, "--out-dir", out)
  o <- parse_cli(args = base)
  expect_identical(o$stage2_gamma_v_refresh, 8L); expect_equal(o$stage2_refresh_until, 0.01); expect_null(o$stage2b_refresh_from)
  expect_equal(parse_cli(args = c(base, "--stage2-gamma-v-refresh-until", "0"))$stage2_refresh_until, 0)
  expect_error(parse_cli(args = c(base, "--stage2-gamma-v-refresh-until", "1")), "must be in \\[0, 1\\)")
  expect_error(parse_cli(args = c(base, "--stage2-gamma-v-refresh-until", "-0.1")), "must be in \\[0, 1\\)")
  f <- file.path(td, "p3.rds"); saveRDS(data.frame(x = 1), f)
  expect_error(parse_cli(args = c(base, "--stage2b-refresh-from", prev)), "needs --stage2b-resume-from")
  expect_error(parse_cli(args = c(base, "--stage2b-resume-from", f, "--stage2b-refresh-from", file.path(td, "nope"))), "not a directory")
  expect_error(parse_cli(args = c(base, "--stage2b-resume-from", f, "--stage2b-refresh-from", out)), "not this run's --out-dir")
  expect_error(parse_cli(args = c(base, "--stage2b-resume-from", f, "--stage2b-refresh-from", prev, "--stage2-gamma-v-refresh", "0")), "at least one refresh")
  expect_error(parse_cli(args = c(base, "--stage2b-resume-from", f, "--stage2b-refresh-from", prev, "--stage2-sigma-update-passes", "2")), "one sigma-update pass")
  expect_identical(parse_cli(args = c(base, "--stage2b-resume-from", f, "--stage2b-refresh-from", prev))$stage2b_refresh_from, prev)
  run <- .r169_rd("scripts", "run_estimation.R")
  expect_match(run, "gvr_tol <- as.numeric(opts$stage2_refresh_until %||% 0.01)", fixed = TRUE)
  expect_match(run, "if (isTRUE(z$rule_met)) {", fixed = TRUE)
  expect_match(run, "fwrite(rbindlist(refresh_log, fill = TRUE), refresh_csv)   # patch 0169: after every refresh", fixed = TRUE)
})

test_that("helpers: the rule, the log row, the comparisons, and the continuation's refusals", {
  suppressPackageStartupMessages(library(data.table))
  e <- .r169_helpers()
  expect_true(e$refresh_rule_met(0.004, 0.009, 0.01)); expect_false(e$refresh_rule_met(0.004, 0.012, 0.01))
  expect_false(e$refresh_rule_met(0.012, 0.004, 0.01)); expect_false(e$refresh_rule_met(0, 0, 0)); expect_false(e$refresh_rule_met(NA, 0, 0.01))
  # two small tables: one row moves by 5%, one cell's opt_tariff by 3%
  a <- data.table(importer = c("1", "1", "2", "2"), exporter = c("11", "12", "11", "12"), good = "0101", gamma = c(0.5, 0.7, 0.6, 0.8),
                  tier = c(0L, 1L, 0L, 1L), convergence = 0L, trim_reason = NA_character_, opt_tariff = c(0.9, 0.9, 0.8, 0.8), sigma = c(2.5, 2.5, 3, 3))
  b <- copy(a)[importer == "2" & exporter == "12", gamma := 0.8 * 1.05][importer == "2", opt_tariff := 0.8 * 1.03]
  z <- e$refresh_log_row(3L, a, b, usable_rows = 4L, until = 0.01, cap = 8L)
  expect_identical(names(z), c("refresh", "usable_rows", "tier1_rows", "tier1_abs_dlng_p90", "rows", "abs_dlng_p50", "abs_dlng_p90", "abs_dlng_p99",
                               "abs_dlng_max", "share_rows_gt_1pct", "cells", "share_cells_tariff_gt_1pct", "tariff_abs_dln_p50", "until", "cap", "rule_met",
                               "damp", "lookup_ln_mean",    # patch 0170: the weight and the lookup's fingerprint
                               "sticky", "carried_rows"))   # patch 0172: the sticky lookup and the rows it kept
  expect_equal(z$damp, 1); expect_true(is.na(z$lookup_ln_mean))                              # no lookup given: undamped, no fingerprint
  expect_false(z$sticky); expect_identical(z$carried_rows, 0L)                               # no lookup given: not sticky
  expect_equal(z$share_rows_gt_1pct, 0.25); expect_equal(z$share_cells_tariff_gt_1pct, 0.5); expect_false(z$rule_met); expect_identical(z$cap, 8L)
  expect_identical(nrow(e$refresh_gv_lookup(a)), 4L)
  cmp <- e$compare_tables(a, b, c("importer", "exporter", "good"))
  expect_false(cmp$ok); expect_identical(cmp$mismatch[["gamma"]], 1L); expect_identical(cmp$mismatch[["opt_tariff"]], 2L)
  expect_true(e$compare_tables(a, a[4:1], c("importer", "exporter", "good"))$ok)            # row order does not matter
  expect_false(e$compare_tables(a, a[1:3], c("importer", "exporter", "good"))$ok)
  expect_error(e$compare_tables(rbind(a, a[1]), a, c("importer", "exporter", "good")), "does not identify rows")
  cfg <- list(sigma_lookup = data.table(importer = "1", good = "0101", sigma = 2.5), sigma_fallback = 3)
  expect_identical(e$sigma_matches_config(a, cfg)$bad, 0L)                                   # cell 2 takes the fallback
  expect_identical(e$sigma_matches_config(copy(a)[1L, sigma := 2.6], cfg)$bad, 1L)
  fin <- copy(a)[, `:=`(gamma_v_resid = 0.1, sigma_source = "updated_import_shrunk", sigma_update = 2.4)]
  tl <- e$refresh_table_as_loop(fin, c(names(a), "gamma_v_resid"))
  expect_identical(names(tl), c(names(a), "gamma_v_resid")); expect_true(all(is.na(tl$gamma_v_resid)))
  # refresh_continuation_open(): what it refuses
  td <- tempfile("te_r169h_"); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  C <- "baci_hs92_v202601_elast_country_hs4"; R <- "baci_hs92_v202601_elast_regional_hs4"
  expect_error(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01), "has no .*_gamma_v_refresh.csv")
  lg <- data.table(refresh = 1:2, usable_rows = 9L, tier1_rows = 8L, rows = 100L, share_rows_gt_1pct = c(0.179, 0.058), cells = 40L,
                   share_cells_tariff_gt_1pct = c(0.403, 0.137))
  fwrite(lg, file.path(td, paste0(C, "_gamma_v_refresh.csv")))
  expect_error(e$refresh_continuation_open(td, C, R, cap = 2L, tol = 0.01), "made 2 refreshes and this run allows 2")
  expect_error(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.2), "refresh 2 of the earlier run already meets")   # 5.8% and 13.7% are under 20%
  expect_error(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01), "lacks .*prerefresh1.rds")
  for (f in c(paste0(C, c("_fixed_sigma_prerefresh1.rds", "_fixed_sigma_prerefresh2.rds", "_fixed_sigma.rds", "_feenstra_sigma.rds")),
              paste0(R, c("_fixed_sigma.rds", "_fixed_sigma_sigmaupd1.rds"))))
    saveRDS(1, file.path(td, f))
  expect_error(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01), "lacks .*_sigma_update_pass1.csv")
  fwrite(data.table(importer = "1", good = "0101"), file.path(td, paste0(C, "_sigma_update_pass1.csv")))
  co <- e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01)
  expect_identical(co$K, 2L); expect_false(file.exists(co$files[["after_k"]]))              # a finished run: the final table is read
  fwrite(lg[2:1], file.path(td, paste0(C, "_gamma_v_refresh.csv")))                       # any row order in the file
  expect_identical(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01)$log$refresh, 1:2)
  fwrite(lg[2], file.path(td, paste0(C, "_gamma_v_refresh.csv")))
  expect_error(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01), "does not hold refreshes 1..K")
})

test_that("synthetic world: continued runs reproduce the uninterrupted run; the defaults stop at the rule; the refusals", {
  skip_if(nzchar(Sys.getenv("TE_SKIP_E2E")), "TE_SKIP_E2E is set")
  for (p in c("data.table", "optparse", "Rcpp")) skip_if_not_installed(p)
  suppressPackageStartupMessages(library(data.table))
  root <- .r169_root()
  td <- normalizePath(tempfile("te_r169e_"), winslash = "/", mustWork = FALSE); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  sb <- new.env(); sys.source(file.path(root, "validation", "synthetic_baci.R"), envir = sb)
  baci <- file.path(td, "BACI_HS92_V202601")
  sb$make_synthetic_baci_dir(baci, n_goods = 3L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 124L, 410L, 528L, 724L), years = 1995:2014, seed = 20261015L)
  runner <- shQuote(file.path(root, "scripts", "run_estimation.R"))
  C <- "baci_hs92_v202601_elast_country_hs4"; R <- "baci_hs92_v202601_elast_regional_hs4"
  dirs <- file.path(td, c("A", "B", "C", "C2", "K2", "D", "E", "F")); names(dirs) <- c("A", "B", "C", "C2", "K2", "D", "E", "F")
  for (d in dirs) dir.create(d)
  go <- function(d, ...) .r169_run(c(runner, "--data", shQuote(baci), "--out-dir", shQuote(dirs[[d]]), "--ncores", "1", ...), wd = td)
  ok <- function(r) expect_equal(r$status, 0L, info = substr(r$out, max(1L, nchar(r$out) - 3000L), nchar(r$out)))
  inputs <- function(from, to) file.copy(file.path(dirs[[from]], c(paste0(C, c("_feenstra_sigma.rds", "_raw_cache.rds")), paste0(R, "_fixed_sigma.rds"))), dirs[[to]])
  rA <- go("A", "--stage2-gamma-v-refresh", "3", "--stage2-gamma-v-refresh-until", "0"); ok(rA)   # the reference: exactly three
  rB <- go("B", "--stage2-gamma-v-refresh", "1", "--stage2-gamma-v-refresh-until", "0"); ok(rB)   # a finished run with one
  expect_match(rA$out, "gamma_V refreshes: exactly 3 (no stop rule)", fixed = TRUE)
  # C: continue B (finished, one refresh) to three
  inputs("B", "C")
  rC <- go("C", "--stage2-gamma-v-refresh", "3", "--stage2-gamma-v-refresh-until", "0",
           "--stage2b-resume-from", shQuote(file.path(dirs[["B"]], paste0(C, "_fixed_sigma_pass3.rds"))), "--stage2b-refresh-from", shQuote(dirs[["B"]])); ok(rC)
  for (s in c("refresh-from check, sigma profile:", "refresh-from check, Stage-2a re-run:", "refresh-from check, sigma-update pass log: same",
              "the logged step reproduces", "gamma_V refreshes 1-1 taken from", "--- gamma_V refresh 2 (of at most 3)"))
    expect_true(grepl(s, rC$out, fixed = TRUE), info = s)
  expect_false(grepl("DIFFERENT", rC$out, fixed = TRUE))
  expect_false(grepl("--- gamma_V refresh 1 (of at most", rC$out, fixed = TRUE))              # the update pass and refresh 1 are not re-run
  # C2: continue a run stopped during refresh 3 (A's records up to then: prerefresh3 is the table after refresh 2)
  file.copy(file.path(dirs[["A"]], c(paste0(C, c("_fixed_sigma_prerefresh1.rds", "_fixed_sigma_prerefresh2.rds", "_fixed_sigma_prerefresh3.rds",
                                                 "_sigma_update_pass1.csv", "_sigma_update_passes.csv", "_feenstra_sigma.rds")),
                                     paste0(R, c("_fixed_sigma.rds", "_fixed_sigma_sigmaupd1.rds")))), dirs[["K2"]])
  writeLines(readLines(file.path(dirs[["A"]], paste0(C, "_gamma_v_refresh.csv")))[1:3], file.path(dirs[["K2"]], paste0(C, "_gamma_v_refresh.csv")))
  inputs("A", "C2")
  rC2 <- go("C2", "--stage2-gamma-v-refresh", "3", "--stage2-gamma-v-refresh-until", "0",
            "--stage2b-resume-from", shQuote(file.path(dirs[["A"]], paste0(C, "_fixed_sigma_pass3.rds"))), "--stage2b-refresh-from", shQuote(dirs[["K2"]])); ok(rC2)
  expect_match(rC2$out, "prerefresh2.rds -> baci_hs92_v202601_elast_country_hs4_fixed_sigma_prerefresh3.rds): sigma checked on", fixed = TRUE)
  # both reproduce A exactly
  rd <- function(d) { x <- as.data.table(readRDS(file.path(dirs[[d]], paste0(C, "_fixed_sigma.rds")))); setorderv(x, c("good", "importer", "exporter")); as.data.frame(x) }
  txt <- function(d, f) readLines(file.path(dirs[[d]], paste0(C, f)))
  for (d in c("C", "C2")) {
    expect_identical(rd(d), rd("A"), info = d)
    for (f in c("_gamma_v_refresh.csv", "_sigma_update_passes.csv", "_fixed_sigma.csv")) expect_identical(txt(d, f), txt("A", f), info = paste(d, f))
  }
  # a continued run's folder holds every table of its log, so it can be continued in turn
  e <- .r169_helpers()
  for (d in c("C", "C2")) {
    expect_true(all(file.exists(file.path(dirs[[d]], paste0(C, sprintf("_fixed_sigma_prerefresh%d.rds", 1:3))))), info = d)
    expect_identical(e$refresh_continuation_open(dirs[[d]], C, R, cap = 4L, tol = 0, sticky = TRUE)$K, 3L)   # patch 0173: the runs above ran under the sticky default
  }
  # D: the defaults stop at the first refresh that meets the rule (on this world the first): B's table
  rD <- go("D"); ok(rD)
  expect_match(rD$out, "refresh 1 meets the stop rule (fewer than 1% of rows and of cells moved by more than 1%): no further refresh", fixed = TRUE)
  expect_match(rD$out, "(final table = refresh 1; the stop rule met)", fixed = TRUE)
  expect_identical(rd("D"), rd("B"))
  lgD <- fread(file.path(dirs[["D"]], paste0(C, "_gamma_v_refresh.csv")))
  expect_identical(nrow(lgD), 1L); expect_equal(lgD$until, 0.01); expect_identical(lgD$cap, 8L); expect_true(lgD$rule_met)
  # E: continuing B under the rule -- its refresh 1 already meets it: nothing to continue, stopped before any estimation
  inputs("B", "E")
  rE <- go("E", "--stage2b-resume-from", shQuote(file.path(dirs[["B"]], paste0(C, "_fixed_sigma_pass3.rds"))), "--stage2b-refresh-from", shQuote(dirs[["B"]]))
  expect_false(identical(rE$status, 0L)); expect_match(rE$out, "refresh 1 of the earlier run already meets this run's stop rule", fixed = TRUE)
  expect_false(grepl("refresh-from check, sigma profile:", rE$out, fixed = TRUE))
  # F: another Stage-2a table than the earlier run's: refused before any estimation
  inputs("B", "F")
  s2a <- readRDS(file.path(dirs[["F"]], paste0(R, "_fixed_sigma.rds"))); s2a$gamma[1] <- s2a$gamma[1] * 1.01; saveRDS(s2a, file.path(dirs[["F"]], paste0(R, "_fixed_sigma.rds")))
  rF <- go("F", "--stage2-gamma-v-refresh", "3", "--stage2-gamma-v-refresh-until", "0",
           "--stage2b-resume-from", shQuote(file.path(dirs[["B"]], paste0(C, "_fixed_sigma_pass3.rds"))), "--stage2b-refresh-from", shQuote(dirs[["B"]]))
  expect_false(identical(rF$status, 0L)); expect_match(rF$out, "this run's Stage-2a table", fixed = TRUE)
  expect_false(grepl("refresh-from check, sigma profile:", rF$out, fixed = TRUE))
})

test_that("00_setup.R and the sensitivity census read the rule from the log", {
  suppressPackageStartupMessages(library(data.table))
  td <- normalizePath(tempfile("te_r169s_"), winslash = "/", mustWork = FALSE); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  C <- "baci_hs92_v202601_elast_country_hs4"
  sh <- c(0.179, 0.058, 0.019, 0.0062, 0.0021); sc <- c(0.403, 0.137, 0.046, 0.015, 0.0051)
  rf <- data.table(refresh = 1:5, usable_rows = 9L, tier1_rows = 8L, tier1_abs_dlng_p90 = 0.1, rows = 4991241L, abs_dlng_p50 = 1e-4, abs_dlng_p90 = 4e-3,
                   abs_dlng_p99 = 0.08, abs_dlng_max = 4.6, share_rows_gt_1pct = sh, cells = 211104L, share_cells_tariff_gt_1pct = sc, tariff_abs_dln_p50 = 1e-3,
                   until = 0.01, cap = 8L, rule_met = c(FALSE, FALSE, FALSE, FALSE, TRUE))
  fwrite(rf[c(3, 1, 5, 2, 4)], file.path(td, paste0(C, "_gamma_v_refresh.csv")))           # 00_setup orders by refresh
  src <- readLines(file.path(.r169_root(), "analysis", "00_setup.R"), warn = FALSE, encoding = "UTF-8")
  i0 <- grep("^\\.su_src <- ", src); i1 <- grep("^rm\\(\\.gr_log, \\.gr, \\.gr_num", src)
  env <- new.env(parent = globalenv()); env$DERIVED_S2B <- td; env$stage2b_summary <- list()
  env$stage2b_dt <- data.table(sigma_source = "updated_import_shrunk", gamma_v_resid = c(1e-4, 2e-3, NA))
  eval(parse(text = src[i0:i1]), envir = env)
  g <- env$stage2b_summary$gamma_v_refresh
  expect_identical(g$n_refresh, 5L); expect_equal(g$steps[[5]]$share_cells_tariff_gt_1pct, 0.0051); expect_equal(g$steps[[1]]$refresh, 1)
  expect_equal(g$rule$until, 0.01); expect_equal(g$rule$cap, 8); expect_true(g$rule$met)
  fwrite(rf[, !c("until", "cap", "rule_met")], file.path(td, paste0(C, "_gamma_v_refresh.csv")))   # a v0.13.0 log: no rule
  env$stage2b_summary <- list(); eval(parse(text = src[i0:i1]), envir = env)
  expect_null(env$stage2b_summary$gamma_v_refresh$rule)
  # the census
  cen <- .r169_fns("analysis/sigma_update_sensitivity_census.R")
  rr <- cen$refresh_reading(rf)
  expect_identical(rr$stop$reading, "MET"); expect_identical(rr$stop$refresh, 5L); expect_null(rr$second)
  expect_identical(rr$reading, "ADOPT"); expect_identical(rr$n_refresh, 5L)
  nm <- copy(rf)[, rule_met := FALSE][, cap := 5L]
  expect_identical(cen$refresh_reading(nm)$stop$reading, "NOT MET")
  expect_identical(cen$refresh_reading(copy(rf)[, until := 0])$stop$reading, "NO RULE")
  expect_identical(cen$refresh_reading(rf[1:2, !c("until", "cap", "rule_met")])$second$reading, "TWO SHIP")   # a v0.13.0 log keeps the 0167 reading
  fwrite(rf, file.path(td, paste0(C, "_gamma_v_refresh.csv")))
  r <- .r169_run(c(shQuote(file.path(.r169_root(), "analysis", "sigma_update_sensitivity_census.R")), "--run", shQuote(td),
                   "--md", shQuote(file.path(td, "s.md")), "--json", shQuote(file.path(td, "s.json"))), wd = td)
  expect_identical(r$status, 0L, info = r$out)
  md <- paste(readLines(file.path(td, "s.md"), warn = FALSE), collapse = "\n")
  expect_match(md, "**Reading (the stop rule of patch 0169): MET at refresh 5.** The refreshes stop at the first that moves fewer than 1% of rows and of cells' opt_tariff by more than 1%, at most 8", fixed = TRUE)
  expect_match(md, "| 5 | 4,991,241 | 1.00e-04 | 4.00e-03 | 8.00e-02 | 0.2% | 211,104 | 0.5% |", fixed = TRUE)
  expect_identical(jsonlite::fromJSON(file.path(td, "s.json"), simplifyVector = FALSE)$gamma_v_refresh$stop$reading, "MET")
})

test_that("README phrases: the rule met, not met within the cap, met at the first; v0.13.0's wording without it", {
  e <- .r169_fns("scripts/build_readme.R")
  st <- function(sh, sc) lapply(seq_along(sh), function(i) list(refresh = i, share_rows_gt_1pct = sh[i], share_cells_tariff_gt_1pct = sc[i]))
  res <- list(n_filled = 4992802, denominator = 6841382, p50 = 2.1e-06, p90 = 0.00011, p99 = 0.0023, share_lt_1e2 = 0.995)
  sh <- c(0.179, 0.058, 0.019, 0.0062, 0.0021); sc <- c(0.403, 0.137, 0.046, 0.015, 0.0051)
  s5 <- list(sigma_update = list(scope = "2a2b"), gamma_v_refresh = list(present = TRUE, n_refresh = 5, steps = st(sh, sc), resid = res,
                                                                          rule = list(until = 0.01, cap = 8, met = TRUE)))
  cen <- list(key = "sigma_update_sensitivity_census_v0140")
  g5 <- e$gvr_row_tail(s5, cen)
  expect_match(g5, "Since v0.13.0 it is the step of the last γ_V refresh at the updated σ", fixed = TRUE)
  expect_match(g5, "Since v0.14.0 the refreshes run until one moves fewer than 1% of directly estimated rows and the `opt_tariff` of fewer than 1% of cells by more than 1% (the rule fixed in patch 0169, at most eight refreshes); here they stopped at the fifth", fixed = TRUE)
  expect_match(g5, "the first moved 17.9% of directly estimated rows by more than 1% and the `opt_tariff` of 40.3% of cells, the second 5.8% and 13.7%, the third 1.9% and 4.6%, the fourth 0.6% and 1.5%, the fifth 0.2% and 0.5%", fixed = TRUE)
  expect_match(g5, "(`docs/results/sigma_update_sensitivity_census_v0140.md`) — so by the rule's measure the published γ is close to its γ_V fixed point, though not at it", fixed = TRUE)
  expect_match(g5, "filled on 4,992,802 rows, median 2.1e-06, p90 0.00011, p99 0.0023, below 0.01 on 99.5%", fixed = TRUE)
  s8 <- s5; s8$gamma_v_refresh$steps <- st(rep(0.02, 8), rep(0.03, 8)); s8$gamma_v_refresh$n_refresh <- 8; s8$gamma_v_refresh$rule$met <- FALSE
  g8 <- e$gvr_row_tail(s8, cen)
  expect_match(g8, "here the eighth, the cap, still did not meet it", fixed = TRUE)
  expect_match(g8, "so the published γ is not at its γ_V fixed point", fixed = TRUE)
  s1 <- s5; s1$gamma_v_refresh$steps <- st(0.004, 0.006); s1$gamma_v_refresh$n_refresh <- 1
  expect_match(e$gvr_row_tail(s1, cen), "here the first already met it — it moved 0.4% of directly estimated rows by more than 1% and the `opt_tariff` of 0.6% of cells", fixed = TRUE)
  expect_match(e$overview_update_tail(s5), "runs at it six times, the last five with the exporter γ_V lookup rebuilt from the table before each, until one moves fewer than 1% of directly estimated rows and of cells' `opt_tariff` by more than 1%", fixed = TRUE)
  expect_match(e$sigma_row_pass_tail(s5), "followed by γ_V refreshes — since v0.14.0 until one moves fewer than 1% of rows and of cells' `opt_tariff` by more than 1%, five in this release; see `gamma_v_resid`", fixed = TRUE)
  # v0.13.0: no rule in the summary -- the 0168 wording, the census path from the census given (else v0.13.0's)
  s2 <- list(sigma_update = list(scope = "2a2b"), gamma_v_refresh = list(present = TRUE, n_refresh = 2, steps = st(sh[1:2], sc[1:2]), resid = res))
  g2 <- e$gvr_row_tail(s2)
  expect_match(g2, "Since v0.13.0 it is the step of the last of two γ_V refreshes", fixed = TRUE)
  expect_match(g2, "(`docs/results/sigma_update_sensitivity_census_v0130.md`) — but the published γ is not at its fixed point", fixed = TRUE)
  expect_false(grepl("v0.14.0", g2, fixed = TRUE))
  expect_identical(e$gvr_row_tail(s2, list(key = "sigma_update_sensitivity_census_v0130")), g2)
  expect_match(e$sigma_row_pass_tail(s2), "followed by two γ_V refreshes; see `gamma_v_resid`", fixed = TRUE)
  expect_identical(e$num_word(8L), "eight"); expect_identical(e$num_word(11L), "11")
  # the threshold census: the newest with a trim grid; its release named from its key
  res_j <- list(sigma_update_sensitivity_census_v0130 = list(trim_grid = list(curve = list())), sigma_update_sensitivity_census_v0140 = list(trim_grid = list()))
  expect_identical(e$pick_latest_with("sigma_update_sensitivity_census", "trim_grid", res = res_j)$key, "sigma_update_sensitivity_census_v0130")
  expect_null(e$pick_latest_with("nothing_here", "trim_grid", res = res_j))
  full <- list(key = "sigma_update_sensitivity_census_v0130", data = list(trim_grid = list(curve = list(list(threshold = "1.5", median_sigma = 3.25), list(threshold = "2", median_sigma = 2.7351),
                                                                                                    list(threshold = "3", median_sigma = 2.4791), list(threshold = "off", median_sigma = 2.2891)))))
  expect_match(e$uv_threshold_phrase(full, NULL), "on the full panel (the v0.13.0 run's diagnostic)", fixed = TRUE)
  tpl <- .r169_rd("README.template.md")
  expect_true(grepl("{{gvr_row_tail(r$stage2b, SUSC_FULL)}}", tpl, fixed = TRUE)); expect_true(grepl("{{uv_threshold_phrase(SUSC_TRIM, SUSC)}}", tpl, fixed = TRUE))
  expect_match(.r169_rd("scripts", "build_readme.R"), 'render_env$SUSC_TRIM <- pick_latest_with("sigma_update_sensitivity_census", "trim_grid")', fixed = TRUE)
})

test_that("README product paragraph: the window runs quoted once; the hash-check pointer only when the census checked the inputs", {
  e <- .r169_fns("scripts/build_readme.R")
  rep <- function(g, o) list(gamma_median = list(products = 25, spearman = g, gap_median = 0.23, gap_p90 = 0.67),
                             opt_tariff_median = list(products = 25, spearman = o, gap_median = 0.17, gap_p90 = 0.48))
  ps <- list(meta = list(products = 1240), odd_even = c(list(paths = c("..\\te_p0169\\odd\\t.rds", "..\\te_p0169\\even\\t.rds")), rep(0.99, 0.97)),
             early_late = c(list(paths = c("..\\te_p0169\\early\\baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds", "..\\te_p0169\\late\\baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds")), rep(0.61, 0.72)),
             distribution = list(sigma_median = list(p10 = 2.6, p90 = 2.75), share_cells_own_sigma = list(p50 = 0.87)))
  pw <- list(meta = list(w0 = "..\\te_p0169\\early", w1 = "..\\te_p0169\\late"), reading = "reproduces", reproducibility = rep(0.61, 0.72),
             shared_inputs = list(list(a = "odd", b = "even", stage1 = "shared", stage2a = "shared")))
  txt <- e$product_table_section(ps, 2.678, pw = pw, update_present = TRUE)
  expect_match(txt, "Spearman 0.99 for γ and 0.97 for `opt_tariff` between odd and even years -- but the two halves share the full-panel Stage 1 and draw their Stage-2a priors from the full panel's regional data", fixed = TRUE)
  expect_false(grepl("(0.61 and 0.72 between", txt, fixed = TRUE))                          # quoted once, in the window sentence
  expect_match(txt, "on the same 25 products -- product medians correlate at 0.61 for γ and 0.72 for `opt_tariff`", fixed = TRUE)
  expect_match(txt, "(`docs/results/product_summary_census.md`; a hash check of the runs' inputs in `docs/results/product_window_census.md`)", fixed = TRUE)
  expect_false(grepl("carried", txt, fixed = TRUE))
  # the census's early/late rows from other runs than the windows: quoted beside the halves, as before
  ps2 <- ps; ps2$early_late$paths <- c("..\\other\\early\\t.rds", "..\\other\\late\\t.rds")
  txt2 <- e$product_table_section(ps2, 2.678, pw = pw, update_present = TRUE)
  expect_match(txt2, "(0.61 and 0.72 between 1995–2009 and 2010–2024) -- but those halves share the full-panel Stage 1 (the odd/even halves also its Stage-2a priors)", fixed = TRUE)
  # carried rows (v0.13.0): said once for the halves and once for the windows; no pointer to a check that was not run
  ps3 <- ps; ps3$meta$reproducibility_carried_from <- list(release = "v0.12.0", git_rev = "2eae5c4", timestamp = "2026-11-08 01:47:56 EST")
  pw3 <- pw; pw3$shared_inputs <- list()
  txt3 <- e$product_table_section(ps3, 2.678, pw = pw3, update_present = TRUE)
  expect_match(txt3, "between odd and even years; measured on the 2% runs of the v0.12.0 configuration and carried, not re-measured, to this table -- but the two halves share", fixed = TRUE)
  expect_match(txt3, "on the same 25 products, in the same v0.12.0 runs -- product medians correlate", fixed = TRUE)
  expect_match(txt3, "independent data (`docs/results/product_summary_census.md`).", fixed = TRUE)
})

test_that("card, queue, methodology note and the box setup record patch 0169", {
  card <- readLines(file.path(.r169_root(), "docs", "hf_dataset_card.md"), warn = FALSE, encoding = "UTF-8")
  hi <- grep("^> \\*\\*v[0-9]+\\.[0-9]+\\.[0-9]+ \\(", card)
  v13 <- hi[grepl("^> \\*\\*v0\\.13\\.0 ", card[hi])]; expect_length(v13, 1L)
  entry <- paste(sub("^> ?", "", card[v13:(min(hi[hi > v13]) - 1L)]), collapse = " ")
  expect_true(grepl("(median 8.5e-5, p99 0.088, below 0.01 on 94.2% of the 4,992,802 rows it fills)", entry, fixed = TRUE))   # 8.548e-05; the card said 8.6e-5
  expect_false(grepl("8.6e-5", entry, fixed = TRUE))
  q <- .r169_rd("docs", "next_session_queue.md")
  expect_match(q, "**Queued after v0.13.0 -- decided 2026-11-19, patch 0169; rules fixed here before the numbers:**", fixed = TRUE)
  for (s in c("stop after the first refresh that moves fewer than 1% of the directly estimated, converged, published rows by more than 1% in gamma AND the opt_tariff of fewer than 1% of cells by more than 1%",
              "at most eight refreshes in all", "if the eighth does not meet it, the eighth's table ships", "`--stage2b-refresh-from`",
              "tests/testthat/test-refresh-rule-0169.R", "\"do not publish\" withdraws the product table from the release", "with `--pairs`"))
    expect_true(grepl(s, q, fixed = TRUE), info = s)
  expect_match(.r169_rd("docs", "methodology", "stage2_country.md"), "#### The γ_V refreshes to a stated tolerance (patch 0169; for v0.14.0)", fixed = TRUE)
  setup <- .r169_rd("scripts", "box", "setup.sh")
  expect_match(setup, 'if [ "$SCOPE" = "2a2b" ]; then', fixed = TRUE)
  expect_match(setup, "NOT placed -- the run re-estimates the Stage-1-sigma Stage 2a", fixed = TRUE)
  expect_match(.r169_rd("scripts", "box", "preflight.sh"), "gamma_V refreshes until the stop rule (at most 8, ~35 min each)", fixed = TRUE)
})
