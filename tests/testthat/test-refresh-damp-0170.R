# ============================================================================
# test-refresh-damp-0170.R  (patch 0170: damping the gamma_V refreshes)
#
# On the 2% runs of patch 0169 the refreshes oscillated from the third on and
# three of four runs reached the cap without meeting the stop rule. Patch 0170
# damps them: from refresh S on (default 3), the exporter gamma_V lookup is,
# row by row and in logs, (1 - A) * the previous refresh's lookup + A * the
# lookup from the table before the refresh (A = 1: undamped, the default).
# Locks:
#   1. the CLI: A in (0, 1], default 1; S an integer >= 2, default 3;
#   2. the helpers (R/iteration_helpers.R): the damped lookup (rows of the new
#      lookup, log-average where a previous value exists), the weight per
#      refresh, the log row's damp / lookup_ln_mean, and
#      refresh_continuation_open()'s refusal of an earlier run damped
#      differently and of a damped history it cannot replay;
#   3. on the synthetic world, end to end: a damped run's log records the
#      weights and the lookups the recursion gives (recomputed here from its
#      own tables); a damped run continued from an undamped two-refresh run,
#      and one continued from a damped run stopped during refresh 4 (which
#      replays the damped lookup), reproduce the uninterrupted damped run
#      exactly; mismatched damping and a wrong logged lookup are refused;
#   4. analysis/refresh_damp_census.R: the same-point measure, reversals, the
#      verdict, and the record from real run folders;
#   5. analysis/00_setup.R, the sensitivity census and scripts/build_readme.R
#      record and word the damping (nothing changes for an undamped log);
#   6. the queue's pre-registered rule (c) and the methodology note.
# ============================================================================

.r170_root <- function() dirname(locate_source_dir())
.r170_rd <- function(...) paste(readLines(file.path(.r170_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
.r170_run <- function(args, wd) {
  force(args)
  owd <- setwd(wd); on.exit(setwd(owd), add = TRUE)
  out <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), args, stdout = TRUE, stderr = TRUE))
  list(status = if (is.null(attr(out, "status"))) 0L else attr(out, "status"), out = paste(out, collapse = "\n"))
}
.r170_fns <- function(script) {
  ex <- parse(file.path(.r170_root(), script), keep.source = FALSE)
  env <- new.env(parent = globalenv())
  for (x in ex)
    if (is.call(x) && identical(x[[1L]], as.name("<-")) && is.name(x[[2L]]) && is.call(x[[3L]]) && identical(x[[3L]][[1L]], as.name("function")))
      eval(x, envir = env)
  env
}
.r170_helpers <- function() {
  e <- new.env(); for (f in c("R/utils_general.R", "R/iteration_helpers.R")) sys.source(file.path(.r170_root(), f), envir = e)
  e
}

test_that("CLI: damping weight in (0, 1], default 1; first damped refresh >= 2, default 3", {
  src_dir <- locate_source_dir(); source(file.path(src_dir, "parse_cli.R"), local = TRUE)
  td <- tempfile("te_r170c_"); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  base <- c("--data", td, "--out-dir", file.path(td, "out"))
  o <- parse_cli(args = base)
  expect_equal(o$stage2_damp_weight, 1); expect_identical(o$stage2_damp_from, 3L)
  o2 <- parse_cli(args = c(base, "--stage2-gamma-v-refresh-damp", "0.5", "--stage2-gamma-v-refresh-damp-from", "2"))
  expect_equal(o2$stage2_damp_weight, 0.5); expect_identical(o2$stage2_damp_from, 2L)
  expect_identical(parse_cli(args = c(base, "--stage2-gamma-v-refresh", "4"))$stage2_gamma_v_refresh, 4L)   # the refresh options still parse apart
  for (bad in c("0", "1.5", "-0.1")) expect_error(parse_cli(args = c(base, "--stage2-gamma-v-refresh-damp", bad)), "must be in \\(0, 1\\]", info = bad)
  expect_error(parse_cli(args = c(base, "--stage2-gamma-v-refresh-damp-from", "1")), "integer >= 2")
  run <- .r170_rd("scripts", "run_estimation.R")
  expect_match(run, "gv_tab_r <- refresh_damp_lookup(gv_prev, refresh_gv_lookup(prev_r), a_r)", fixed = TRUE)
  expect_match(run, "z <- refresh_log_row(r, prev_r, country_results, until = gvr_tol, cap = gvr_n, lookup = gv_tab_r, damp = a_r)", fixed = TRUE)
  expect_match(run, "refresh_log <- rc$log; k0 <- cont$K; country_results <- rc$cur; gv_prev <- rc$lookup; rm(rc)", fixed = TRUE)
})

test_that("helpers: the damped lookup, the weight per refresh, the log row, and the continuation's refusals", {
  suppressPackageStartupMessages(library(data.table))
  e <- .r170_helpers()
  new <- data.table(importer = c("1", "1", "2"), exporter = c("11", "12", "11"), good = "0101", gamma = c(0.5, 0.8, 0.6))
  prev <- data.table(importer = c("2", "1", "9"), exporter = c("11", "11", "99"), good = "0101", gamma = c(0.15, 2.0, 1.0))
  new0 <- copy(new); prev0 <- copy(prev)
  z <- e$refresh_damp_lookup(prev, new, 0.5)
  expect_identical(z[, .(importer, exporter, good)], new[, .(importer, exporter, good)])   # the new lookup's rows, in its order
  expect_equal(z$gamma, c(sqrt(0.5 * 2.0), 0.8, sqrt(0.6 * 0.15)))                       # log-average; a row new to the lookup keeps its value
  expect_equal(e$refresh_damp_lookup(prev, new, 0.25)$gamma[1], exp(0.75 * log(2.0) + 0.25 * log(0.5)))
  expect_identical(new, new0); expect_identical(prev, prev0)                             # inputs untouched
  expect_identical(e$refresh_damp_lookup(prev, new, 1), new); expect_identical(e$refresh_damp_lookup(NULL, new, 0.5), new)
  expect_equal(vapply(1:5, function(r) e$refresh_damp_at(r, 0.5, 3L), 1), c(1, 1, 0.5, 0.5, 0.5))
  expect_equal(vapply(1:3, function(r) e$refresh_damp_at(r, 1, 2L), 1), c(1, 1, 1))
  # the log row: usable_rows and the fingerprint from the lookup
  a <- data.table(importer = c("1", "1", "2", "2"), exporter = c("11", "12", "11", "12"), good = "0101", gamma = c(0.5, 0.7, 0.6, 0.8),
                  tier = c(0L, 1L, 0L, 1L), convergence = 0L, trim_reason = NA_character_, opt_tariff = c(0.9, 0.9, 0.8, 0.8))
  zr <- e$refresh_log_row(3L, a, a, until = 0.01, cap = 8L, lookup = z, damp = 0.5)
  expect_identical(zr$usable_rows, 3L); expect_equal(zr$damp, 0.5); expect_equal(zr$lookup_ln_mean, mean(log(z$gamma)))
  # refresh_continuation_open(): damping must match, and a damped history needs its tables
  td <- tempfile("te_r170h_"); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  C <- "baci_hs92_v202601_elast_country_hs4"; R <- "baci_hs92_v202601_elast_regional_hs4"
  for (f in c(paste0(C, c("_fixed_sigma_prerefresh1.rds", "_fixed_sigma_prerefresh2.rds", "_fixed_sigma.rds", "_feenstra_sigma.rds")),
              paste0(R, c("_fixed_sigma.rds", "_fixed_sigma_sigmaupd1.rds"))))
    saveRDS(1, file.path(td, f))
  fwrite(data.table(importer = "1", good = "0101"), file.path(td, paste0(C, "_sigma_update_pass1.csv")))
  lg <- data.table(refresh = 1:2, usable_rows = 9L, tier1_rows = 8L, rows = 100L, share_rows_gt_1pct = c(0.179, 0.058), cells = 40L,
                   share_cells_tariff_gt_1pct = c(0.403, 0.137))                         # a log before patch 0170: undamped
  fwrite(lg, file.path(td, paste0(C, "_gamma_v_refresh.csv")))
  co <- e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01, damp = 0.5, damp_from = 3L)
  expect_identical(co$K, 2L); expect_equal(co$damp, 0.5); expect_identical(co$damp_from, 3L)
  expect_error(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01, damp = 0.5, damp_from = 2L),
               "refresh 2 of the earlier run ran with damping weight 1 and this run's flags give 0.5")
  lg3 <- rbind(lg, data.table(refresh = 3L, usable_rows = 9L, tier1_rows = 8L, rows = 100L, share_rows_gt_1pct = 0.02, cells = 40L,
                              share_cells_tariff_gt_1pct = 0.05), fill = TRUE)[, damp := c(1, 1, 0.5)]
  fwrite(lg3, file.path(td, paste0(C, "_gamma_v_refresh.csv")))
  expect_error(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01, damp = 1, damp_from = 3L),
               "refresh 3 of the earlier run ran with damping weight 0.5 and this run's flags give 1")
  expect_error(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01, damp = 0.5, damp_from = 3L), "lacks .*prerefresh3.rds")   # the replay's tables
  saveRDS(1, file.path(td, paste0(C, "_fixed_sigma_prerefresh3.rds")))
  expect_identical(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01, damp = 0.5, damp_from = 3L)$K, 3L)
})

test_that("synthetic world: the damped recursion on record; continued damped runs reproduce the uninterrupted one; the refusals", {
  skip_if(nzchar(Sys.getenv("TE_SKIP_E2E")), "TE_SKIP_E2E is set")
  for (p in c("data.table", "optparse", "Rcpp")) skip_if_not_installed(p)
  suppressPackageStartupMessages(library(data.table))
  root <- .r170_root()
  td <- normalizePath(tempfile("te_r170e_"), winslash = "/", mustWork = FALSE); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  sb <- new.env(); sys.source(file.path(root, "validation", "synthetic_baci.R"), envir = sb)
  baci <- file.path(td, "BACI_HS92_V202601")
  sb$make_synthetic_baci_dir(baci, n_goods = 3L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 124L, 410L, 528L, 724L), years = 1995:2014, seed = 20261015L)
  runner <- shQuote(file.path(root, "scripts", "run_estimation.R"))
  C <- "baci_hs92_v202601_elast_country_hs4"; R <- "baci_hs92_v202601_elast_regional_hs4"
  nm <- c("Au", "Ad", "B2", "Cd", "K3", "Kd", "M1", "M2", "K3t", "M3")
  dirs <- file.path(td, nm); names(dirs) <- nm
  for (d in dirs) dir.create(d)
  go <- function(d, ...) .r170_run(c(runner, "--data", shQuote(baci), "--out-dir", shQuote(dirs[[d]]), "--ncores", "1", ...), wd = td)
  ok <- function(r) expect_equal(r$status, 0L, info = substr(r$out, max(1L, nchar(r$out) - 3000L), nchar(r$out)))
  inputs <- function(from, to) file.copy(file.path(dirs[[from]], c(paste0(C, c("_feenstra_sigma.rds", "_raw_cache.rds")), paste0(R, "_fixed_sigma.rds"))), dirs[[to]])
  four <- c("--stage2-gamma-v-refresh", "4", "--stage2-gamma-v-refresh-until", "0")
  damp <- c("--stage2-gamma-v-refresh-damp", "0.5")
  rAu <- go("Au", four); ok(rAu)                                   # undamped, four refreshes
  rAd <- go("Ad", four, damp); ok(rAd)                             # damped from refresh 3: the reference
  expect_match(rAd$out, "gamma_V refreshes: exactly 4 (no stop rule); damped from refresh 3 (weight 0.5)", fixed = TRUE)
  expect_match(rAd$out, "--- gamma_V refresh 3 (of at most 4): exporter-specific gamma_jV from the table before it, damped with the previous lookup (weight 0.5)", fixed = TRUE)
  expect_false(grepl("--- gamma_V refresh 2 (of at most 4): exporter-specific gamma_jV from the table before it, damped", rAd$out, fixed = TRUE))
  # the log records the recursion: recomputed from the damped run's own tables
  e <- .r170_helpers()
  tab <- function(d, r) as.data.table(readRDS(file.path(dirs[[d]], paste0(C, sprintf("_fixed_sigma_prerefresh%d.rds", r)))))
  L <- lapply(1:4, function(r) e$refresh_gv_lookup(tab("Ad", r)))                   # L(x_0) .. L(x_3)
  Z <- list(L[[1]], L[[2]]); Z[[3]] <- e$refresh_damp_lookup(Z[[2]], L[[3]], 0.5); Z[[4]] <- e$refresh_damp_lookup(Z[[3]], L[[4]], 0.5)
  lgd <- fread(file.path(dirs[["Ad"]], paste0(C, "_gamma_v_refresh.csv")))
  expect_equal(lgd$damp, c(1, 1, 0.5, 0.5))
  expect_equal(lgd$lookup_ln_mean, vapply(Z, function(z) mean(log(z$gamma)), 1), tolerance = 1e-12)
  expect_identical(lgd$usable_rows, vapply(Z, nrow, 1L))
  expect_true(any(abs(log(Z[[3]]$gamma) - log(L[[3]]$gamma)) > 0))               # damping changed the lookup
  # the undamped run shares refreshes 1-2 and then departs
  txt <- function(d, f) readLines(file.path(dirs[[d]], paste0(C, f)))
  expect_identical(txt("Au", "_gamma_v_refresh.csv")[1:3], txt("Ad", "_gamma_v_refresh.csv")[1:3])
  rd <- function(d) { x <- as.data.table(readRDS(file.path(dirs[[d]], paste0(C, "_fixed_sigma.rds")))); setorderv(x, c("good", "importer", "exporter")); as.data.frame(x) }
  expect_false(identical(rd("Au"), rd("Ad")))
  expect_equal(fread(file.path(dirs[["Au"]], paste0(C, "_gamma_v_refresh.csv")))$damp, rep(1, 4))
  # Cd: an undamped two-refresh run continued with damping = the damped run
  rB2 <- go("B2", "--stage2-gamma-v-refresh", "2", "--stage2-gamma-v-refresh-until", "0"); ok(rB2)
  inputs("B2", "Cd")
  resume <- function(d) c("--stage2b-resume-from", shQuote(file.path(dirs[[d]], paste0(C, "_fixed_sigma_pass3.rds"))))
  rCd <- go("Cd", four, damp, resume("B2"), "--stage2b-refresh-from", shQuote(dirs[["B2"]])); ok(rCd)
  expect_match(rCd$out, "the logged step reproduces", fixed = TRUE)
  expect_false(grepl("--- gamma_V refresh 2 (of at most", rCd$out, fixed = TRUE))
  # Kd: a damped run stopped during refresh 4 (Ad's records up to then) continued = the damped run (the damped lookup replayed)
  file.copy(file.path(dirs[["Ad"]], c(paste0(C, c(sprintf("_fixed_sigma_prerefresh%d.rds", 1:4), "_sigma_update_pass1.csv", "_sigma_update_passes.csv", "_feenstra_sigma.rds")),
                                      paste0(R, c("_fixed_sigma.rds", "_fixed_sigma_sigmaupd1.rds")))), dirs[["K3"]])
  writeLines(txt("Ad", "_gamma_v_refresh.csv")[1:4], file.path(dirs[["K3"]], paste0(C, "_gamma_v_refresh.csv")))
  inputs("Ad", "Kd")
  rKd <- go("Kd", four, damp, resume("Ad"), "--stage2b-refresh-from", shQuote(dirs[["K3"]])); ok(rKd)
  expect_match(rKd$out, "prerefresh3.rds -> baci_hs92_v202601_elast_country_hs4_fixed_sigma_prerefresh4.rds): sigma checked on", fixed = TRUE)
  expect_match(rKd$out, "--- gamma_V refresh 4 (of at most 4): exporter-specific gamma_jV from the table before it, damped with the previous lookup (weight 0.5)", fixed = TRUE)
  for (d in c("Cd", "Kd")) {
    expect_identical(rd(d), rd("Ad"), info = d)
    for (f in c("_gamma_v_refresh.csv", "_sigma_update_passes.csv", "_fixed_sigma.csv")) expect_identical(txt(d, f), txt("Ad", f), info = paste(d, f))
  }
  # refusals before any estimation: damping that does not match the earlier run's
  inputs("B2", "M1")
  rM1 <- go("M1", four, damp, "--stage2-gamma-v-refresh-damp-from", "2", resume("B2"), "--stage2b-refresh-from", shQuote(dirs[["B2"]]))
  expect_false(identical(rM1$status, 0L)); expect_match(rM1$out, "refresh 2 of the earlier run ran with damping weight 1 and this run's flags give 0.5", fixed = TRUE)
  expect_false(grepl("refresh-from check, sigma profile:", rM1$out, fixed = TRUE))
  inputs("Ad", "M2")
  rM2 <- go("M2", four, resume("Ad"), "--stage2b-refresh-from", shQuote(dirs[["K3"]]))
  expect_false(identical(rM2$status, 0L)); expect_match(rM2$out, "refresh 3 of the earlier run ran with damping weight 0.5 and this run's flags give 1", fixed = TRUE)
  # a logged lookup the replay does not give: refused at refresh 3's check
  file.copy(list.files(dirs[["K3"]], full.names = TRUE), dirs[["K3t"]])
  lt <- fread(file.path(dirs[["K3t"]], paste0(C, "_gamma_v_refresh.csv"))); lt[3L, lookup_ln_mean := lookup_ln_mean + 1e-6]
  fwrite(lt, file.path(dirs[["K3t"]], paste0(C, "_gamma_v_refresh.csv")))
  inputs("Ad", "M3")
  rM3 <- go("M3", four, damp, resume("Ad"), "--stage2b-refresh-from", shQuote(dirs[["K3t"]]))
  expect_false(identical(rM3$status, 0L)); expect_match(rM3$out, "refresh 3's logged step is not the step between the earlier run's tables (lookup_ln_mean)", fixed = TRUE)
  # the census on these folders: four copies of the pair (the rule needs four runs); no stop rule here, so not MET
  U <- file.path(td, "U"); D <- file.path(td, "D")
  for (n in c("odd", "even", "early", "late")) for (x in list(c(U, "Au"), c(D, "Ad"))) {
    to <- file.path(x[1], n); dir.create(to, recursive = TRUE)
    file.copy(list.files(dirs[[x[2]]], pattern = "(_fixed_sigma(_prerefresh[0-9]+)?\\.rds|_gamma_v_refresh\\.csv)$", full.names = TRUE), to)
  }
  rc <- .r170_run(c(shQuote(file.path(root, "analysis", "refresh_damp_census.R")), "--undamped", shQuote(U), "--damped", shQuote(D),
                    "--md", shQuote(file.path(td, "c.md")), "--json", shQuote(file.path(td, "c.json"))), wd = td)
  expect_identical(rc$status, 0L, info = rc$out)
  md <- paste(readLines(file.path(td, "c.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_match(md, "**Reading: NOT ADOPTED.** MET in 0 of 4 runs", fixed = TRUE)
  expect_match(md, "| odd | 4 | no | 4 | no |", fixed = TRUE)
  expect_match(md, "Damping weight 0.5 from refresh 3; no stop rule, cap 4.", fixed = TRUE)
  expect_match(md, "| 3 | 0.0% | 0.0% | -- | -- | 0.5 |", fixed = TRUE)
  js <- jsonlite::fromJSON(file.path(td, "c.json"), simplifyVector = FALSE)
  expect_identical(js$verdict$reading, "NOT ADOPTED"); expect_identical(js$pairs[[1]]$shared, 2L)
  expect_true(is.numeric(js$pairs[[1]]$same_point$share_rows_gt_1pct))
})

test_that("refresh_damp_census.R: the same-point measure, reversals, the verdict", {
  suppressPackageStartupMessages(library(data.table))
  cen <- .r170_fns("analysis/refresh_damp_census.R")
  mk <- function(g, t = c(0.5, 0.5)) data.table(importer = c("1", "2"), exporter = "11", good = "0101", gamma = g, tier = 0L, convergence = 0L,
                                                 trim_reason = NA_character_, opt_tariff = t)
  a <- mk(c(1.0, 2.0)); b <- mk(c(1.1, 2.0)); d <- mk(c(sqrt(1.1), 2.1), c(0.5, 0.5 * 1.03))
  sp <- cen$same_point(d, a, b)
  expect_identical(sp$rows, 2L); expect_equal(sp$share_rows_gt_1pct, 0.5)                 # row 1 at the midpoint, row 2 off by 5%
  expect_equal(sp$share_rows_vs_last_gt_1pct, 1)                                           # both are off the last table by > 1%
  expect_equal(sp$share_cells_gt_1pct, 0.5)
  x <- list(mk(c(1, 1)), mk(c(1.05, 1.05)), mk(c(1, 1.1025)), mk(c(1.05, 1.157625)))        # row 1 reverses each refresh, row 2 does not
  rv <- cen$reversals(x)
  expect_identical(rv$refresh, 2:3); expect_equal(rv$share_reversed, c(0.5, 0.5)); expect_identical(rv$moved_both, c(2L, 2L))
  expect_equal(rv$two_over_one, c(1, 1))                                                      # median(0, 2m) / median(m, m)
  pr <- function(met, same = TRUE) list(complete = TRUE, damped = list(met = met), same_point = list(rows_ok = same, cells_ok = TRUE))
  expect_identical(cen$damp_verdict(list(pr(TRUE), pr(TRUE), pr(TRUE), pr(FALSE)))$reading, "ADOPT")
  expect_identical(cen$damp_verdict(list(pr(TRUE), pr(TRUE), pr(FALSE), pr(FALSE)))$reading, "NOT ADOPTED")
  expect_identical(cen$damp_verdict(list(pr(TRUE), pr(TRUE), pr(TRUE), pr(TRUE, same = FALSE)))$reading, "NOT ADOPTED")
  expect_identical(cen$damp_verdict(list(pr(TRUE), pr(TRUE), pr(TRUE), list(complete = FALSE)))$reading, "INCOMPLETE")
})

test_that("00_setup.R, the sensitivity census and the README record and word the damping", {
  suppressPackageStartupMessages(library(data.table))
  td <- normalizePath(tempfile("te_r170s_"), winslash = "/", mustWork = FALSE); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  C <- "baci_hs92_v202601_elast_country_hs4"
  sh <- c(0.179, 0.058, 0.019, 0.0062, 0.0021); sc <- c(0.403, 0.137, 0.046, 0.015, 0.0051)
  rf <- data.table(refresh = 1:5, usable_rows = 9L, tier1_rows = 8L, tier1_abs_dlng_p90 = 0.1, rows = 4991241L, abs_dlng_p50 = 1e-4, abs_dlng_p90 = 4e-3,
                   abs_dlng_p99 = 0.08, abs_dlng_max = 4.6, share_rows_gt_1pct = sh, cells = 211104L, share_cells_tariff_gt_1pct = sc, tariff_abs_dln_p50 = 1e-3,
                   until = 0.01, cap = 8L, rule_met = c(FALSE, FALSE, FALSE, FALSE, TRUE), damp = c(1, 1, 0.5, 0.5, 0.5), lookup_ln_mean = -0.2)
  fwrite(rf, file.path(td, paste0(C, "_gamma_v_refresh.csv")))
  src <- readLines(file.path(.r170_root(), "analysis", "00_setup.R"), warn = FALSE, encoding = "UTF-8")
  i0 <- grep("^\\.su_src <- ", src); i1 <- grep("^rm\\(\\.gr_log, \\.gr, \\.gr_num", src)
  env <- new.env(parent = globalenv()); env$DERIVED_S2B <- td; env$stage2b_summary <- list()
  env$stage2b_dt <- data.table(sigma_source = "updated_import_shrunk", gamma_v_resid = c(1e-4, 2e-3, NA))
  eval(parse(text = src[i0:i1]), envir = env)
  dm <- env$stage2b_summary$gamma_v_refresh$damping
  expect_equal(dm$weight, 0.5); expect_equal(dm$from, 3); expect_identical(dm$n_damped, 3L)
  fwrite(rf[, damp := 1], file.path(td, paste0(C, "_gamma_v_refresh.csv")))                   # undamped: nothing recorded
  env$stage2b_summary <- list(); eval(parse(text = src[i0:i1]), envir = env)
  expect_null(env$stage2b_summary$gamma_v_refresh$damping)
  # the census
  cen <- .r170_fns("analysis/sigma_update_sensitivity_census.R")
  rf[, damp := c(1, 1, 0.5, 0.5, 0.5)]
  expect_equal(cen$refresh_reading(rf)$damping$weight, 0.5); expect_null(cen$refresh_reading(copy(rf)[, damp := 1])$damping)
  fwrite(rf, file.path(td, paste0(C, "_gamma_v_refresh.csv")))
  r <- .r170_run(c(shQuote(file.path(.r170_root(), "analysis", "sigma_update_sensitivity_census.R")), "--run", shQuote(td),
                   "--md", shQuote(file.path(td, "s.md")), "--json", shQuote(file.path(td, "s.json"))), wd = td)
  expect_identical(r$status, 0L, info = r$out)
  md <- paste(readLines(file.path(td, "s.md"), warn = FALSE), collapse = "\n")
  expect_match(md, "Refreshes 3 to 5 were damped (weight 0.5, `--stage2-gamma-v-refresh-damp`; patch 0170)", fixed = TRUE)
  # the README
  e <- .r170_fns("scripts/build_readme.R")
  st <- function(sh, sc) lapply(seq_along(sh), function(i) list(refresh = i, share_rows_gt_1pct = sh[i], share_cells_tariff_gt_1pct = sc[i]))
  res <- list(n_filled = 4992802, denominator = 6841382, p50 = 2.1e-06, p90 = 0.00011, p99 = 0.0023, share_lt_1e2 = 0.995)
  s5 <- list(sigma_update = list(scope = "2a2b"), gamma_v_refresh = list(present = TRUE, n_refresh = 5, steps = st(sh, sc), resid = res,
                                                                          rule = list(until = 0.01, cap = 8, met = TRUE)))
  cen_key <- list(key = "sigma_update_sensitivity_census_v0140")
  g0 <- e$gvr_row_tail(s5, cen_key)
  s5d <- s5; s5d$gamma_v_refresh$damping <- list(weight = 0.5, from = 3, n_damped = 3L)
  g5 <- e$gvr_row_tail(s5d, cen_key)
  expect_match(g5, "(the rule fixed in patch 0169, at most eight refreshes); from the third on they were damped: each ran with the exporter γ_V lookup moved, in logs, half of the way from the previous refresh's lookup toward the table before it, which leaves the fixed point unchanged and shortens the path to it", fixed = TRUE)
  expect_match(g5, "(patch 0170, adopted by `docs/results/refresh_damp_census.md`); here they stopped at the fifth", fixed = TRUE)
  expect_identical(sub("; from the third on they were damped: .*?refresh_damp_census.md`\\)", "", g5, perl = TRUE), g0)   # the clause is the only change
  expect_false(grepl("damped", g0, fixed = TRUE))
  expect_match(e$overview_update_tail(s5d), "by more than 1% (damped from the third refresh on)", fixed = TRUE)
  expect_false(grepl("damped", e$overview_update_tail(s5), fixed = TRUE))
  s5q <- s5d; s5q$gamma_v_refresh$damping$weight <- 0.25
  expect_match(e$gvr_row_tail(s5q, cen_key), "moved, in logs, a fraction 0.25 of the way", fixed = TRUE)
  expect_null(e$gvr_damping(list(gamma_v_refresh = list(damping = list(weight = 1, from = 3)))))
})

test_that("the queue's rule (c) and the methodology note", {
  q <- .r170_rd("docs", "next_session_queue.md")
  expect_match(q, "(c) *Damping the refreshes -- decided 2026-12-17, patch 0170; rule fixed here before the numbers.*", fixed = TRUE)
  expect_match(q, "The weight 0.5 is fixed here, not tuned on the runs.", fixed = TRUE)
  expect_match(q, "**ADOPT** if MET in at least three of the four runs and SAME POINT on rows and on cells in all four", fixed = TRUE)
  expect_match(q, "**NOT ADOPTED** otherwise: no damping; the author chooses between the undamped box session of (a)", fixed = TRUE)
  m <- .r170_rd("docs", "methodology", "stage2_country.md")
  expect_match(m, "#### Damping the refreshes (patch 0170)", fixed = TRUE)
  expect_match(m, "Z_r = (1 − A)·Z_{r−1} + A·L(x_{r−1})", fixed = TRUE)
  cen <- .r170_rd("analysis", "refresh_damp_census.R")
  expect_match(cen, "ADOPT if MET in at least 3 of the 4 runs and SAME POINT on rows and on", fixed = TRUE)
})
