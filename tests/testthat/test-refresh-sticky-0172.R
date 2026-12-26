# ============================================================================
# test-refresh-sticky-0172.R  (patch 0172: the sticky gamma_V lookup; the tail
# and sticky censuses)
#
# On the v0.14.0 run about 17,000 rows of the exporter gamma_V lookup switched
# in or out between the last two refreshes (cells whose convergence flipped,
# rows across the gamma trim), and a switch moves every row that borrows from
# that row. Patch 0172 adds the sticky lookup (off by default): from refresh S
# on (default 3), a row of the previous refresh's lookup that the newest
# lookup lacks keeps its value. Locks:
#   1. the CLI: a switch, off by default; S an integer >= 2, default 3; the
#      runner builds the lookup as refresh_lookup_at() does;
#   2. the helpers (R/iteration_helpers.R): the sticky lookup (rows kept with
#      their values, new rows first, attributes), the step per refresh, the
#      composition with damping, the replay of a damped and/or sticky history
#      against a forward recursion on tables with switches, the log row's
#      sticky / carried_rows, refresh_continuation_open()'s refusals and the
#      replay's tables;
#   3. on the synthetic world, end to end: a sticky run's log records the
#      lookups the recursion gives; a sticky run continued from a plain
#      two-refresh run, and one continued from a sticky run stopped during
#      refresh 4, reproduce the uninterrupted sticky run exactly; a lookup
#      rule that does not match is refused;
#   4. analysis/refresh_tail_census.R on real run folders (its rebuilt lookups
#      and step equal the runs') and on a run with injected switches (the
#      classes against a brute-force count, the switches and their reasons,
#      the other rules); analysis/refresh_sticky_census.R's measures, verdict
#      and record;
#   5. analysis/00_setup.R and the sensitivity census record a sticky run;
#      scripts/build_readme.R stops on one (not worded until adopted);
#   6. the queue's pre-registered rule (d) and the methodology note.
# ============================================================================

.r172_root <- function() dirname(locate_source_dir())
.r172_rd <- function(...) paste(readLines(file.path(.r172_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
.r172_run <- function(args, wd) {
  force(args)
  owd <- setwd(wd); on.exit(setwd(owd), add = TRUE)
  out <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), args, stdout = TRUE, stderr = TRUE))
  list(status = if (is.null(attr(out, "status"))) 0L else attr(out, "status"), out = paste(out, collapse = "\n"))
}
.r172_helpers <- function(env = new.env(parent = globalenv())) {
  for (f in c("R/utils_general.R", "R/iteration_helpers.R")) sys.source(file.path(.r172_root(), f), envir = env)
  env
}
.r172_fns <- function(script, env = .r172_helpers()) {   # the script's function definitions, beside the helpers
  ex <- parse(file.path(.r172_root(), script), keep.source = FALSE)
  for (x in ex)
    if (is.call(x) && identical(x[[1L]], as.name("<-")) && is.name(x[[2L]]) && is.call(x[[3L]]) && identical(x[[3L]][[1L]], as.name("function")))
      eval(x, envir = env)
  env
}

test_that("CLI: the sticky lookup is a switch (on by default since patch 0173); its first refresh >= 2, default 3", {
  src_dir <- locate_source_dir(); source(file.path(src_dir, "parse_cli.R"), local = TRUE)
  td <- tempfile("te_r172c_"); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  base <- c("--data", td, "--out-dir", file.path(td, "out"))
  o <- parse_cli(args = base)
  expect_true(o$stage2_sticky_lookup); expect_identical(o$stage2_sticky_from, 3L)             # patch 0173: on by default
  expect_false(parse_cli(args = c(base, "--stage2-gamma-v-refresh-no-sticky"))$stage2_sticky_lookup)
  o2 <- parse_cli(args = c(base, "--stage2-gamma-v-refresh-sticky", "--stage2-gamma-v-refresh-sticky-from", "4"))
  expect_true(o2$stage2_sticky_lookup); expect_identical(o2$stage2_sticky_from, 4L)
  expect_equal(parse_cli(args = c(base, "--stage2-gamma-v-refresh-damp", "0.5"))$stage2_damp_weight, 0.5)   # the refresh options still parse apart
  expect_error(parse_cli(args = c(base, "--stage2-gamma-v-refresh-sticky-from", "1")), "sticky-from must be an integer >= 2")
  run <- .r172_rd("scripts", "run_estimation.R")
  expect_match(run, "gv_tab_r <- refresh_damp_lookup(gv_prev, refresh_gv_lookup(prev_r), a_r)\n          gv_tab_r <- refresh_sticky_lookup(gv_prev, gv_tab_r, refresh_sticky_at(r, gvr_sticky, gvr_sfrom))", fixed = TRUE)
  expect_match(run, "sticky = isTRUE(opts$stage2_sticky_lookup %||% TRUE), sticky_from = as.integer(opts$stage2_sticky_from %||% 3L))", fixed = TRUE)   # patch 0173: on by default
})

test_that("helpers: the sticky lookup, its composition with damping, the replay, the log row, the continuation's refusals", {
  suppressPackageStartupMessages(library(data.table))
  e <- .r172_helpers()
  new <- data.table(importer = c("1", "1", "2"), exporter = c("11", "12", "11"), good = "0101", gamma = c(0.5, 0.8, 0.6))
  prev <- data.table(importer = c("2", "1", "9"), exporter = c("11", "11", "99"), good = "0101", gamma = c(0.15, 2.0, 1.0))
  new0 <- copy(new); prev0 <- copy(prev)
  z <- e$refresh_sticky_lookup(prev, new, TRUE)
  expect_identical(as.data.frame(z[, .(importer, exporter, good, gamma)]),
                   as.data.frame(data.table(importer = c("1", "1", "2", "9"), exporter = c("11", "12", "11", "99"), good = "0101", gamma = c(0.5, 0.8, 0.6, 1.0))))
  expect_true(attr(z, "sticky")); expect_identical(attr(z, "carried"), 1L)                 # the row (9, 99) kept, with its value
  expect_identical(new, new0); expect_identical(prev, prev0)                                # inputs untouched
  expect_identical(e$refresh_sticky_lookup(prev, new, FALSE), new)                          # off: the newest lookup itself
  z0 <- e$refresh_sticky_lookup(NULL, new, TRUE)
  expect_identical(as.data.frame(z0[, .(importer, exporter, good, gamma)]), as.data.frame(new)); expect_identical(attr(z0, "carried"), 0L); expect_true(attr(z0, "sticky"))
  expect_true(e$refresh_lookup_sticky(z)); expect_false(e$refresh_lookup_sticky(new)); expect_identical(e$refresh_lookup_carried(new), 0L)
  expect_identical(vapply(1:5, function(r) e$refresh_sticky_at(r, TRUE, 3L), TRUE), c(FALSE, FALSE, TRUE, TRUE, TRUE))
  expect_false(any(vapply(1:5, function(r) e$refresh_sticky_at(r, FALSE, 2L), TRUE)))
  expect_identical(e$refresh_replay_first(8L, 1, 3L, FALSE, 3L), NA_integer_)
  expect_identical(e$refresh_replay_first(8L, 0.5, 4L, TRUE, 3L), 3L); expect_identical(e$refresh_replay_first(2L, 0.5, 3L, TRUE, 3L), NA_integer_)
  # tables before refreshes 1..4 with switches: a non-converged cell, a trimmed row, a row that returns
  tb <- function(g, conv = 0L, trim = NA_character_) data.table(importer = c("1", "1", "2", "2", "3"), exporter = c("11", "12", "11", "12", "11"), good = "0101",
                                                               gamma = g, tier = 1L, convergence = conv, trim_reason = trim, opt_tariff = 0.5)
  tabs <- list(tb(c(0.5, 0.7, 0.6, 0.8, 0.9)),
               tb(c(0.52, 0.72, 0.61, 0.79, 0.91)),
               tb(c(0.53, 0.71, 0.62, 0.78, 0.92), conv = c(0L, 0L, 1L, 1L, 0L)),                       # cell 2 fails: two rows leave
               tb(c(0.54, 0.70, 0.63, 0.77, 9.9), trim = c(NA, NA, NA, NA, "gamma_hi")))                # cell 2 back; row (3, 11) trimmed
  tab_before <- function(r) tabs[[r]]
  fwd <- function(K, damp, dfrom, sticky, sfrom) {                                           # the forward recursion, as the loop runs it
    lk <- NULL
    for (r in 1:K) {
      a <- e$refresh_damp_at(r, damp, dfrom)
      lk2 <- e$refresh_damp_lookup(lk, e$refresh_gv_lookup(tabs[[r]]), a)
      lk <- e$refresh_sticky_lookup(lk, lk2, e$refresh_sticky_at(r, sticky, sfrom))
    }
    lk
  }
  for (cfg in list(c(1, 3, 0, 3), c(1, 3, 1, 3), c(0.5, 3, 0, 3), c(0.5, 3, 1, 3), c(0.5, 4, 1, 2))) {
    rp <- e$refresh_replay_lookup(4L, tab_before, damp = cfg[1], damp_from = as.integer(cfg[2]), sticky = cfg[3] == 1, sticky_from = as.integer(cfg[4]))
    fw <- fwd(4L, cfg[1], as.integer(cfg[2]), cfg[3] == 1, as.integer(cfg[4]))
    cols <- c("importer", "exporter", "good", "gamma")
    expect_equal(as.data.frame(rp)[cols], as.data.frame(fw)[cols], info = paste(cfg, collapse = " "))
    expect_identical(e$refresh_lookup_carried(rp), e$refresh_lookup_carried(fw), info = paste(cfg, collapse = " "))
  }
  st <- e$refresh_replay_lookup(4L, tab_before, sticky = TRUE, sticky_from = 3L)
  expect_identical(nrow(st), 5L); expect_identical(attr(st, "carried"), 1L)                    # (3, 11) kept at its refresh-3 value
  expect_equal(st[importer == "3", gamma], 0.92)
  st3 <- e$refresh_replay_lookup(3L, tab_before, sticky = TRUE, sticky_from = 3L)
  expect_identical(attr(st3, "carried"), 2L); expect_equal(sort(st3[importer == "2", gamma]), c(0.61, 0.79))   # cell 2 kept at refresh 2's values
  expect_identical(nrow(e$refresh_replay_lookup(3L, tab_before)), 3L)                           # the plain rule drops cell 2
  lc <- e$refresh_lookup_at(4L, st3, tabs[[4]], sticky = TRUE, sticky_from = 3L)               # one step = the loop's two lines
  cols <- c("importer", "exporter", "good", "gamma")
  expect_equal(as.data.frame(lc)[cols], as.data.frame(st)[cols]); expect_identical(attr(lc, "carried"), attr(st, "carried"))
  # the log row: sticky / carried_rows from the lookup
  a <- tabs[[2]]
  zr <- e$refresh_log_row(4L, a, a, until = 0.01, cap = 8L, lookup = st, damp = 1)
  expect_true(zr$sticky); expect_identical(zr$carried_rows, 1L); expect_identical(zr$usable_rows, 5L); expect_equal(zr$lookup_ln_mean, mean(log(st$gamma)))
  zp <- e$refresh_log_row(2L, a, a, until = 0.01, cap = 8L, lookup = e$refresh_gv_lookup(a))
  expect_false(zp$sticky); expect_identical(zp$carried_rows, 0L)
  # refresh_continuation_open(): the lookup rule must match, and a sticky history needs its tables
  td <- tempfile("te_r172h_"); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  C <- "baci_hs92_v202601_elast_country_hs4"; R <- "baci_hs92_v202601_elast_regional_hs4"
  for (f in c(paste0(C, c("_fixed_sigma_prerefresh1.rds", "_fixed_sigma_prerefresh2.rds", "_fixed_sigma.rds", "_feenstra_sigma.rds")),
              paste0(R, c("_fixed_sigma.rds", "_fixed_sigma_sigmaupd1.rds"))))
    saveRDS(1, file.path(td, f))
  fwrite(data.table(importer = "1", good = "0101"), file.path(td, paste0(C, "_sigma_update_pass1.csv")))
  lg <- data.table(refresh = 1:2, usable_rows = 9L, tier1_rows = 8L, rows = 100L, share_rows_gt_1pct = c(0.179, 0.058), cells = 40L,
                   share_cells_tariff_gt_1pct = c(0.403, 0.137))                         # a log before patch 0170: plain
  fwrite(lg, file.path(td, paste0(C, "_gamma_v_refresh.csv")))
  co <- e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01, sticky = TRUE, sticky_from = 3L)
  expect_identical(co$K, 2L); expect_true(co$sticky); expect_identical(co$sticky_from, 3L)
  expect_error(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01, sticky = TRUE, sticky_from = 2L),
               "refresh 2 of the earlier run ran without the sticky lookup and this run's flags give it on")
  lg3 <- rbind(lg, data.table(refresh = 3L, usable_rows = 9L, tier1_rows = 8L, rows = 100L, share_rows_gt_1pct = 0.02, cells = 40L,
                              share_cells_tariff_gt_1pct = 0.05), fill = TRUE)[, sticky := c(FALSE, FALSE, TRUE)]
  fwrite(lg3, file.path(td, paste0(C, "_gamma_v_refresh.csv")))
  expect_error(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01),
               "refresh 3 of the earlier run ran with the sticky lookup and this run's flags give it off")
  expect_error(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01, sticky = TRUE, sticky_from = 3L), "lacks .*prerefresh3.rds")   # the replay's tables
  saveRDS(1, file.path(td, paste0(C, "_fixed_sigma_prerefresh3.rds")))
  expect_identical(e$refresh_continuation_open(td, C, R, cap = 8L, tol = 0.01, sticky = TRUE, sticky_from = 3L)$K, 3L)
  # refresh_continuation_refreshes() on an earlier sticky run that kept rows: stopped during refresh 4, with the
  # tables above (cell 2 out of the lookup before refresh 3, so refresh 3 kept two rows); its replay reproduces
  # the logged step, and a log written as if nothing had been kept is refused
  tw <- tempfile("te_r172k_"); dir.create(tw); on.exit(unlink(tw, recursive = TRUE), add = TRUE)
  tabs_s <- lapply(tabs, function(x) copy(x)[, sigma := 3])
  for (r in 1:4) saveRDS(tabs_s[[r]], file.path(tw, paste0(C, sprintf("_fixed_sigma_prerefresh%d.rds", r))))
  for (f in c(paste0(C, "_feenstra_sigma.rds"), paste0(R, c("_fixed_sigma.rds", "_fixed_sigma_sigmaupd1.rds")))) saveRDS(1, file.path(tw, f))
  fwrite(data.table(importer = "1", good = "0101"), file.path(tw, paste0(C, "_sigma_update_pass1.csv")))
  Zk <- list(); for (r in 1:3) Zk[[r]] <- e$refresh_lookup_at(r, if (r == 1L) NULL else Zk[[r - 1L]], tabs_s[[r]], sticky = TRUE, sticky_from = 3L)
  expect_identical(attr(Zk[[3]], "carried"), 2L)
  logrows <- function(Z) rbindlist(lapply(1:3, function(r) e$refresh_log_row(r, tabs_s[[r]], tabs_s[[r + 1L]], until = 0.01, cap = 8L, lookup = Z[[r]], damp = 1)))
  fwrite(logrows(Zk), file.path(tw, paste0(C, "_gamma_v_refresh.csv")))
  cfg <- list(sigma_lookup = data.table(importer = c("1", "2", "3"), good = "0101", sigma = 3), sigma_fallback = 2.5)
  co <- e$refresh_continuation_open(tw, C, R, cap = 8L, tol = 0.01, sticky = TRUE, sticky_from = 3L)
  rc <- NULL; out <- capture.output(rc <- e$refresh_continuation_refreshes(co, tabs_s[[1]], cfg, until = 0.01, cap = 8L))
  expect_match(paste(out, collapse = "\n"), "the logged step reproduces", fixed = TRUE)
  expect_equal(as.data.frame(rc$lookup)[cols], as.data.frame(Zk[[3]])[cols]); expect_identical(attr(rc$lookup, "carried"), 2L)
  expect_true(rc$log[[3]]$sticky); expect_identical(rc$log[[3]]$carried_rows, 2L)
  Zp <- Zk; Zp[[3]] <- e$refresh_gv_lookup(tabs_s[[3]]); data.table::setattr(Zp[[3]], "sticky", TRUE); data.table::setattr(Zp[[3]], "carried", 2L)   # the rows not kept
  fwrite(logrows(Zp), file.path(tw, paste0(C, "_gamma_v_refresh.csv")))
  co2 <- e$refresh_continuation_open(tw, C, R, cap = 8L, tol = 0.01, sticky = TRUE, sticky_from = 3L)
  expect_error(capture.output(e$refresh_continuation_refreshes(co2, tabs_s[[1]], cfg, until = 0.01, cap = 8L)),
               "refresh 3's logged step is not the step between the earlier run's tables \\(usable_rows, lookup_ln_mean\\)")
})

test_that("synthetic world: the sticky recursion on record; continued sticky runs reproduce the uninterrupted one; the censuses", {
  skip_if(nzchar(Sys.getenv("TE_SKIP_E2E")), "TE_SKIP_E2E is set")
  for (p in c("data.table", "optparse", "Rcpp", "jsonlite")) skip_if_not_installed(p)
  suppressPackageStartupMessages(library(data.table))
  root <- .r172_root()
  td <- normalizePath(tempfile("te_r172e_"), winslash = "/", mustWork = FALSE); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  sb <- new.env(); sys.source(file.path(root, "validation", "synthetic_baci.R"), envir = sb)
  baci <- file.path(td, "BACI_HS92_V202601")
  sb$make_synthetic_baci_dir(baci, n_goods = 3L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 124L, 410L, 528L, 724L), years = 1995:2014, seed = 20261015L)
  runner <- shQuote(file.path(root, "scripts", "run_estimation.R"))
  C <- "baci_hs92_v202601_elast_country_hs4"; R <- "baci_hs92_v202601_elast_regional_hs4"
  nm <- c("Au", "As", "B2", "Cs", "K3", "Ks", "M1")
  dirs <- file.path(td, nm); names(dirs) <- nm
  for (d in dirs) dir.create(d)
  go <- function(d, ...) .r172_run(c(runner, "--data", shQuote(baci), "--out-dir", shQuote(dirs[[d]]), "--ncores", "1", "--defaults-of", "v0.15.0", ...), wd = td)
  ok <- function(r) expect_equal(r$status, 0L, info = substr(r$out, max(1L, nchar(r$out) - 3000L), nchar(r$out)))
  inputs <- function(from, to) file.copy(file.path(dirs[[from]], c(paste0(C, c("_feenstra_sigma.rds", "_raw_cache.rds")), paste0(R, "_fixed_sigma.rds"))), dirs[[to]])
  four <- c("--stage2-gamma-v-refresh", "4", "--stage2-gamma-v-refresh-until", "0")
  sticky <- "--stage2-gamma-v-refresh-sticky"
  rAu <- go("Au", four, "--stage2-gamma-v-refresh-no-sticky"); ok(rAu)   # the rule through v0.14.0, four refreshes (patch 0173: not the default)
  rAs <- go("As", four, sticky); ok(rAs)                            # sticky from refresh 3: the reference
  expect_match(rAs$out, "gamma_V refreshes: exactly 4 (no stop rule); sticky lookup from refresh 3 (a row that leaves the lookup keeps its last value)", fixed = TRUE)
  expect_match(rAs$out, "--- gamma_V refresh 3 (of at most 4): exporter-specific gamma_jV from the table before it, sticky: ", fixed = TRUE)
  expect_false(grepl("--- gamma_V refresh 2 (of at most 4): exporter-specific gamma_jV from the table before it, sticky", rAs$out, fixed = TRUE))
  # the log records the recursion: recomputed from the sticky run's own tables
  e <- .r172_helpers()
  tab <- function(d, r) as.data.table(readRDS(file.path(dirs[[d]], paste0(C, sprintf("_fixed_sigma_prerefresh%d.rds", r)))))
  Z <- list(); for (r in 1:4) Z[[r]] <- e$refresh_lookup_at(r, if (r == 1L) NULL else Z[[r - 1L]], tab("As", r), sticky = TRUE, sticky_from = 3L)
  lgs <- fread(file.path(dirs[["As"]], paste0(C, "_gamma_v_refresh.csv")))
  expect_identical(as.logical(lgs$sticky), c(FALSE, FALSE, TRUE, TRUE))
  expect_identical(lgs$carried_rows, vapply(Z, e$refresh_lookup_carried, 1L))
  expect_equal(lgs$lookup_ln_mean, vapply(Z, function(z) mean(log(z$gamma)), 1), tolerance = 1e-12)
  expect_identical(lgs$usable_rows, vapply(Z, nrow, 1L))
  txt <- function(d, f) readLines(file.path(dirs[[d]], paste0(C, f)))
  lgu <- fread(file.path(dirs[["Au"]], paste0(C, "_gamma_v_refresh.csv")))
  expect_false(any(as.logical(lgu$sticky))); expect_identical(lgu$carried_rows, rep(0L, 4))
  expect_equal(lgu[1:2, !c("sticky")], lgs[1:2, !c("sticky")])                          # refreshes 1-2 shared
  # Cs: a plain two-refresh run continued with the sticky lookup = the sticky run
  rB2 <- go("B2", "--stage2-gamma-v-refresh", "2", "--stage2-gamma-v-refresh-until", "0"); ok(rB2)
  inputs("B2", "Cs")
  resume <- function(d) c("--stage2b-resume-from", shQuote(file.path(dirs[[d]], paste0(C, "_fixed_sigma_pass3.rds"))))
  rCs <- go("Cs", four, sticky, resume("B2"), "--stage2b-refresh-from", shQuote(dirs[["B2"]])); ok(rCs)
  expect_match(rCs$out, "the logged step reproduces", fixed = TRUE)
  # Ks: a sticky run stopped during refresh 4 (As's records up to then) continued = the sticky run (the sticky lookup replayed)
  file.copy(file.path(dirs[["As"]], c(paste0(C, c(sprintf("_fixed_sigma_prerefresh%d.rds", 1:4), "_sigma_update_pass1.csv", "_sigma_update_passes.csv", "_feenstra_sigma.rds")),
                                      paste0(R, c("_fixed_sigma.rds", "_fixed_sigma_sigmaupd1.rds")))), dirs[["K3"]])
  writeLines(txt("As", "_gamma_v_refresh.csv")[1:4], file.path(dirs[["K3"]], paste0(C, "_gamma_v_refresh.csv")))
  inputs("As", "Ks")
  rKs <- go("Ks", four, sticky, resume("As"), "--stage2b-refresh-from", shQuote(dirs[["K3"]])); ok(rKs)
  expect_match(rKs$out, "prerefresh3.rds -> baci_hs92_v202601_elast_country_hs4_fixed_sigma_prerefresh4.rds): sigma checked on", fixed = TRUE)
  rd <- function(d) { x <- as.data.table(readRDS(file.path(dirs[[d]], paste0(C, "_fixed_sigma.rds")))); setorderv(x, c("good", "importer", "exporter")); as.data.frame(x) }
  for (d in c("Cs", "Ks")) {
    expect_identical(rd(d), rd("As"), info = d)
    for (f in c("_gamma_v_refresh.csv", "_sigma_update_passes.csv", "_fixed_sigma.csv")) expect_identical(txt(d, f), txt("As", f), info = paste(d, f))
  }
  # a lookup rule that does not match: refused before any estimation
  inputs("As", "M1")
  rM1 <- go("M1", four, "--stage2-gamma-v-refresh-no-sticky", resume("As"), "--stage2b-refresh-from", shQuote(dirs[["K3"]]))
  expect_false(identical(rM1$status, 0L)); expect_match(rM1$out, "refresh 3 of the earlier run ran with the sticky lookup and this run's flags give it off", fixed = TRUE)
  expect_false(grepl("refresh-from check, sigma profile:", rM1$out, fixed = TRUE))

  # the tail census on the runs: its rebuilt lookups and step are the runs'
  rt <- .r172_run(c(shQuote(file.path(root, "analysis", "refresh_tail_census.R")), "--md", shQuote(file.path(td, "t.md")), "--json", shQuote(file.path(td, "t.json")),
                    shQuote(dirs[["Au"]]), shQuote(dirs[["As"]])), wd = root)
  expect_identical(rt$status, 0L, info = rt$out)
  tmd <- paste(readLines(file.path(td, "t.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_match(tmd, "lookups = the run's \\(refresh 3 [0-9,]+ rows TRUE, ln-mean TRUE; refresh 4 [0-9,]+ rows TRUE, ln-mean TRUE\\); refresh 4's logged step reproduces: TRUE")
  expect_match(tmd, "== [^:]*/As: 4 refreshes, sticky from refresh 3; lookups rebuilt from refresh 2 ==")
  expect_match(tmd, "== [^:]*/Au: 4 refreshes, undamped; lookups rebuilt from refresh 3 ==")
  expect_match(tmd, "| run | refreshes | last refresh: rows moved > 1% |", fixed = TRUE)
  tjs <- jsonlite::fromJSON(file.path(td, "t.json"), simplifyVector = FALSE)
  expect_true(tjs$runs[[2]]$meta$sticky); expect_identical(tjs$runs[[2]]$switches$left, 0L)   # a sticky lookup never loses a row

  # the tail census on a run with injected switches: the classes against a brute-force count
  P <- file.path(td, "P"); dir.create(P); file.copy(list.files(dirs[["Au"]], full.names = TRUE), P)
  pA <- file.path(P, paste0(C, "_fixed_sigma_prerefresh3.rds")); pB <- file.path(P, paste0(C, "_fixed_sigma_prerefresh4.rds")); pC <- file.path(P, paste0(C, "_fixed_sigma.rds"))
  A0 <- as.data.table(readRDS(pA)); B1 <- as.data.table(readRDS(pB)); C1 <- as.data.table(readRDS(pC))
  for (x in list(A0, B1, C1)) for (k in c("importer", "exporter", "good")) set(x, j = k, value = as.character(x[[k]]))
  inl <- function(x) e$is_estimated_row(x$tier, x$convergence) & x$convergence %in% 0L & is.finite(x$gamma) & x$gamma > 0 & is.na(x$trim_reason)
  tt <- unique(C1[, .(importer, exporter, good, w = total_trade)]); setorderv(tt, c("exporter", "good", "w"), c(1L, 1L, -1L)); tt[, rk := rowid(exporter, good)]
  top <- merge(tt[rk == 1L, .(exporter, good, V1 = importer)], tt[rk == 2L, .(exporter, good, V2 = importer)], by = c("exporter", "good"), all.x = TRUE)
  E1 <- C1[tier %in% c(0L, 1L), .(importer, exporter, good)]; E1[top, on = c("exporter", "good"), `:=`(V1 = i.V1, V2 = i.V2)]; E1[, V := fifelse(importer == V1, V2, V1)]
  users <- E1[, .N, by = .(V, exporter, good)]
  cand <- merge(users, B1[inl(B1) & inl(A0[B1, on = c("importer", "exporter", "good")]), .(V = importer, exporter, good, g = gamma)], by = c("V", "exporter", "good"))
  setorder(cand, -N)
  Rs <- cand[1]                                                                             # the most-borrowed lookup row: trimmed in B
  cellR3 <- unique(B1[inl(B1) & good == Rs$good & importer != Rs$V, .(importer, good)])[1]   # another cell of its good: not converged in B
  cutA <- unname(quantile(A0[e$is_estimated_row(tier, convergence) & !is.na(gamma), gamma], c(0.005, 0.995)))
  R2 <- cand[good != Rs$good & g * 1.02 < cutA[2] & g > cutA[1]][1]                       # a row of another good: +2% in B, inside the cut
  skip_if(is.na(Rs$V) || is.na(cellR3$importer) || is.na(R2$V), "the synthetic world has no suitable rows")
  B1[importer == Rs$V & exporter == Rs$exporter & good == Rs$good, trim_reason := "gamma_hi"]
  B1[importer == cellR3$importer & good == cellR3$good, convergence := 1L]
  B1[importer == R2$V & exporter == R2$exporter & good == R2$good, gamma := gamma * 1.02]
  saveRDS(B1, pB)
  C1[E1[exporter == Rs$exporter & good == Rs$good & V == Rs$V], on = c("importer", "exporter", "good"), gamma := gamma * 1.05]
  C1[E1[exporter == R2$exporter & good == R2$good & V == R2$V], on = c("importer", "exporter", "good"), gamma := gamma * 1.02]
  saveRDS(C1, pC)
  cen <- .r172_fns("analysis/refresh_tail_census.R")
  o <- cen$tail_run(P, "P", verbose = FALSE)
  # brute force
  LA <- A0[inl(A0)]; LB <- B1[inl(B1)]
  kf <- function(i, j, g) paste(i, j, g, sep = "|")
  gA <- setNames(LA$gamma, kf(LA$importer, LA$exporter, LA$good)); gB <- setNames(LB$gamma, kf(LB$importer, LB$exporter, LB$good))
  Sb <- merge(B1[inl(B1), .(importer, exporter, good, gb = gamma)], C1[inl(C1), .(importer, exporter, good, gc = gamma)], by = c("importer", "exporter", "good"))
  Sb[, mover := abs(log(gc) - log(gb)) > log(1.01)]
  inp <- function(i, j, g) {
    v <- E1[importer == i & exporter == j & good == g, V]; if (!length(v) || is.na(v)) return(c(sw = 0, d = 0))
    k <- kf(v, j, g); a <- k %in% names(gA); b <- k %in% names(gB)
    if (a != b) return(c(sw = 1, d = 0)); if (a && b) return(c(sw = 0, d = abs(log(gB[[k]]) - log(gA[[k]])))); c(sw = 0, d = 0)
  }
  cls_bf <- vapply(seq_len(nrow(Sb)), function(n) {
    i <- Sb$importer[n]; j <- Sb$exporter[n]; g <- Sb$good[n]
    own <- if (nrow(E1[importer == i & exporter == j & good == g])) inp(i, j, g) else c(sw = 0, d = 0)
    ce <- E1[importer == i & good == g]
    cin <- if (nrow(ce)) t(mapply(inp, ce$importer, ce$exporter, ce$good)) else matrix(c(0, 0), 1, dimnames = list(NULL, c("sw", "d")))
    if (own[["sw"]] == 1) 1L else if (any(cin[, "sw"] == 1)) 2L else if (own[["d"]] > log(1.01)) 3L else if (max(cin[, "d"]) > log(1.01)) 4L else if (max(cin[, "d"]) > log(1.001)) 5L else 6L
  }, 1L)
  bf <- data.table(cls = cls_bf, mover = Sb$mover)[, .(rows = .N, movers = sum(mover)), keyby = cls][data.table(cls = 1:6), on = "cls"]
  bf[is.na(rows), `:=`(rows = 0L, movers = 0L)]
  expect_identical(as.integer(o$classes$rows), as.integer(bf$rows))
  expect_identical(as.integer(o$classes$movers), as.integer(bf$movers))
  expect_true(sum(bf$rows[1:2]) > 0L && bf$rows[3] > 0L)                                 # the injection reaches the switch and smooth classes
  n_conv <- sum(inl(A0[importer == cellR3$importer & good == cellR3$good]))
  rs <- o$switches$reasons
  expect_identical(o$switches$n, 1L + n_conv)
  expect_identical(rs[reason == "gamma trim", N], 1L); expect_identical(rs[reason == "not converged", N], as.integer(n_conv))
  expect_equal(o$switches$back_after_last, 1)                                                # the unperturbed final table has them all back
  expect_identical(o$rules$no_trim$switches, as.integer(n_conv)); expect_identical(o$rules$no_trim_conv$switches, 0L)
  expect_identical(o$rules$frozen$switches, as.integer(n_conv))
  expect_true(o$checks$switches_consistent)
  expect_false(o$checks$step_reproduces)                                                     # the checks flag tables that are not the run's
  expect_false(isTRUE(o$checks$lookups[[2]]$rows_match && isTRUE(o$checks$lookups[[2]]$ln_mean_match)))

  # the sticky census on these folders: four copies of the pair; no stop rule here, so not MET
  Cu <- file.path(td, "Cur"); Sk <- file.path(td, "Stk")
  for (n in c("odd", "even", "early", "late")) for (x in list(c(Cu, "Au"), c(Sk, "As"))) {
    to <- file.path(x[1], n); dir.create(to, recursive = TRUE)
    file.copy(list.files(dirs[[x[2]]], pattern = "(_fixed_sigma(_prerefresh[0-9]+)?\\.rds|_gamma_v_refresh\\.csv)$", full.names = TRUE), to)
  }
  rc <- .r172_run(c(shQuote(file.path(root, "analysis", "refresh_sticky_census.R")), "--current", shQuote(Cu), "--sticky", shQuote(Sk),
                    "--md", shQuote(file.path(td, "s.md")), "--json", shQuote(file.path(td, "s.json"))), wd = root)
  expect_identical(rc$status, 0L, info = rc$out)
  smd <- paste(readLines(file.path(td, "s.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_match(smd, "**Reading: NOT ADOPTED -- does not settle.** MET in 0 of 4 runs", fixed = TRUE)
  expect_match(smd, "Sticky from refresh 3; no stop rule, cap 4.", fixed = TRUE)
  sjs <- jsonlite::fromJSON(file.path(td, "s.json"), simplifyVector = FALSE)
  expect_identical(sjs$verdict$reading, "NOT ADOPTED -- does not settle"); expect_identical(sjs$pairs[[1]]$shared, 2L)
  expect_true(is.numeric(sjs$pairs[[1]]$products$gamma_max))
})

test_that("refresh_sticky_census.R: the product comparison and the verdict", {
  suppressPackageStartupMessages(library(data.table))
  cen <- .r172_fns("analysis/refresh_sticky_census.R")
  pa <- data.table(good = c("0101", "0102"), gamma_median = c(1.0, 2.0), opt_tariff_median = c(0.5, 0.6))
  pb <- copy(pa)[good == "0102", gamma_median := 2.0 * exp(0.019)]
  expect_true(cen$sc_products(pa, pb)$ok); expect_equal(cen$sc_products(pa, pb)$gamma_max, 0.019, tolerance = 1e-12)
  pc <- copy(pa)[good == "0101", opt_tariff_median := 0.5 * exp(0.021)]
  expect_false(cen$sc_products(pa, pc)$ok); expect_identical(cen$sc_products(pa, pc)$worst, "0101")
  expect_false(cen$sc_products(pa, pa[good == "0101"])$ok)                                 # a product in only one table fails
  pr <- function(met, same = TRUE) list(complete = TRUE, sticky = list(met = met), products = list(ok = same))
  expect_identical(cen$sc_verdict(list(pr(TRUE), pr(TRUE), pr(TRUE), pr(FALSE)))$reading, "ADOPT")
  expect_identical(cen$sc_verdict(list(pr(TRUE), pr(TRUE), pr(FALSE), pr(FALSE)))$reading, "NOT ADOPTED -- does not settle")
  expect_identical(cen$sc_verdict(list(pr(TRUE), pr(TRUE), pr(TRUE), pr(TRUE, same = FALSE)))$reading, "NOT ADOPTED -- moves the product table")
  expect_identical(cen$sc_verdict(list(pr(TRUE), pr(TRUE), pr(TRUE), list(complete = FALSE)))$reading, "INCOMPLETE")
  tc <- .r172_fns("analysis/refresh_tail_census.R")
  cl <- data.table(cls = 1:6, movers = c(10L, 41L, 20L, 9L, 10L, 10L))
  expect_identical(tc$tail_reading(cl, 100L), "SWITCHES")
  expect_identical(tc$tail_reading(cl[, movers := c(5L, 5L, 30L, 20L, 20L, 20L)], 100L), "SMOOTH")
  expect_identical(tc$tail_reading(cl[, movers := c(5L, 5L, 10L, 10L, 40L, 30L)], 100L), "AMPLIFIED")
  expect_identical(tc$tail_reading(cl[, movers := c(20L, 20L, 20L, 20L, 10L, 10L)], 100L), "MIXED")
  expect_identical(tc$tail_reading(cl, 0L), "NO MOVERS")
})

test_that("00_setup.R and the sensitivity census record a sticky run; the README words one (patch 0174)", {
  suppressPackageStartupMessages(library(data.table))
  td <- normalizePath(tempfile("te_r172s_"), winslash = "/", mustWork = FALSE); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  C <- "baci_hs92_v202601_elast_country_hs4"
  sh <- c(0.179, 0.058, 0.019, 0.0062, 0.0021); sc <- c(0.403, 0.137, 0.046, 0.015, 0.0051)
  rf <- data.table(refresh = 1:5, usable_rows = 9L, tier1_rows = 8L, tier1_abs_dlng_p90 = 0.1, rows = 4991241L, abs_dlng_p50 = 1e-4, abs_dlng_p90 = 4e-3,
                   abs_dlng_p99 = 0.08, abs_dlng_max = 4.6, share_rows_gt_1pct = sh, cells = 211104L, share_cells_tariff_gt_1pct = sc, tariff_abs_dln_p50 = 1e-3,
                   until = 0.01, cap = 8L, rule_met = c(FALSE, FALSE, FALSE, FALSE, TRUE), damp = 1, lookup_ln_mean = -0.2,
                   sticky = c(FALSE, FALSE, TRUE, TRUE, TRUE), carried_rows = c(0L, 0L, 8102L, 9050L, 9311L))
  fwrite(rf, file.path(td, paste0(C, "_gamma_v_refresh.csv")))
  src <- readLines(file.path(.r172_root(), "analysis", "00_setup.R"), warn = FALSE, encoding = "UTF-8")
  i0 <- grep("^\\.su_src <- ", src); i1 <- grep("^rm\\(\\.gr_log, \\.gr, \\.gr_num", src)
  env <- new.env(parent = globalenv()); env$DERIVED_S2B <- td; env$stage2b_summary <- list()
  env$stage2b_dt <- data.table(sigma_source = "updated_import_shrunk", gamma_v_resid = c(1e-4, 2e-3, NA))
  eval(parse(text = src[i0:i1]), envir = env)
  sk <- env$stage2b_summary$gamma_v_refresh$sticky
  expect_equal(sk$from, 3); expect_identical(sk$n_sticky, 3L); expect_equal(sk$carried_last, 9311)
  expect_null(env$stage2b_summary$gamma_v_refresh$damping)
  fwrite(rf[, sticky := FALSE], file.path(td, paste0(C, "_gamma_v_refresh.csv")))           # never sticky: nothing recorded
  env$stage2b_summary <- list(); eval(parse(text = src[i0:i1]), envir = env)
  expect_null(env$stage2b_summary$gamma_v_refresh$sticky)
  # the census
  cen <- .r172_fns("analysis/sigma_update_sensitivity_census.R")
  rf[, sticky := c(FALSE, FALSE, TRUE, TRUE, TRUE)]
  expect_equal(cen$refresh_reading(rf)$sticky$from, 3L); expect_null(cen$refresh_reading(copy(rf)[, sticky := FALSE])$sticky)
  fwrite(rf, file.path(td, paste0(C, "_gamma_v_refresh.csv")))
  r <- .r172_run(c(shQuote(file.path(.r172_root(), "analysis", "sigma_update_sensitivity_census.R")), "--run", shQuote(td),
                   "--md", shQuote(file.path(td, "s.md")), "--json", shQuote(file.path(td, "s.json"))), wd = td)
  expect_identical(r$status, 0L, info = r$out)
  md <- paste(readLines(file.path(td, "s.md"), warn = FALSE), collapse = "\n")
  expect_match(md, "Refreshes 3 to 5 ran with the sticky lookup (`--stage2-gamma-v-refresh-sticky`; patch 0172)", fixed = TRUE)
  expect_match(md, "the last refresh kept 9,311 such rows", fixed = TRUE)
  # (patch 0174) the README words a sticky table -- through patch 0173 it stopped the build; the wording is
  # locked in test-readme-sticky-0174.R
  e <- .r172_fns("scripts/build_readme.R")
  sk <- e$gvr_sticky(list(gamma_v_refresh = list(sticky = list(from = 3, n_sticky = 3L, carried_last = 9311))))
  expect_identical(sk$from, 3L); expect_identical(sk$n, 3L); expect_equal(sk$kept, 9311)
  expect_null(e$gvr_sticky(list(gamma_v_refresh = list(present = TRUE)))); expect_null(e$gvr_sticky(NULL))
  expect_false(grepl("gvr_sticky_guard(r[[", .r172_rd("scripts", "build_readme.R"), fixed = TRUE))
})

test_that("the queue's rule (d) and the methodology note", {
  q <- .r172_rd("docs", "next_session_queue.md")
  expect_match(q, "(d) *The sticky gamma_V lookup -- decided 2026-12-21, patch 0172; rule fixed here before the numbers.*", fixed = TRUE)
  expect_match(q, "**ADOPT** if MET in at least three of the four runs and SAME PRODUCTS in all four", fixed = TRUE)
  expect_match(q, "**NOT ADOPTED -- does not settle** if MET in fewer than three", fixed = TRUE)
  expect_match(q, "**NOT ADOPTED -- moves the product table** if MET in three or more but SAME PRODUCTS fails in a run", fixed = TRUE)
  expect_match(q, "*Open (since v0.14.0): the refreshes' unsettled tail.*", fixed = TRUE)
  m <- .r172_rd("docs", "methodology", "stage2_country.md")
  expect_match(m, "#### What keeps the tail moving, and the sticky lookup (patch 0172)", fixed = TRUE)
  expect_match(m, "`--stage2-gamma-v-refresh-sticky`, from refresh `--stage2-gamma-v-refresh-sticky-from`, default 3; the default since patch 0173", fixed = TRUE)
  sc <- .r172_rd("analysis", "refresh_sticky_census.R")
  expect_match(sc, "ADOPT if MET in at least 3 of the 4 runs and SAME PRODUCTS in all 4;", fixed = TRUE)
  expect_match(sc, "median gamma and median opt_tariff within 2% (|d ln| <= 0.02)", fixed = TRUE)
})
