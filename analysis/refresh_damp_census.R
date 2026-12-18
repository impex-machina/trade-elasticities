#!/usr/bin/env Rscript
# ===========================================================================
# analysis/refresh_damp_census.R  (patch 0170)
#
# Does damping the gamma_V refreshes reach the stop rule, and at the same point?
#
# Pairs each undamped run -- the 2% runs of patch 0169 (..\te_p0169\<name>),
# refreshes under the stop rule, undamped -- with the damped continuation of
# it from its own refresh 2 (..\te_p0170\<name>: --stage2b-refresh-from a
# folder with that run's records through refresh 2,
# --stage2-gamma-v-refresh-damp 0.5, damped from refresh 3). Refreshes 1 and
# 2 of the two runs are the same computation, so the pair isolates damping.
#
# Rules, fixed in docs/next_session_queue.md (c) before the numbers:
#   MET (per run): the damped refreshes met the stop rule within the cap
#     (the last row of the damped run's _gamma_v_refresh.csv has rule_met).
#   SAME POINT (per run): the damped run's final table lies no farther from
#     the midpoint of the undamped run's last two tables (per row the mean of
#     the two ln gamma, per cell the mean of the two ln opt_tariff) than the
#     undamped run's own last refresh moved: the share of directly estimated,
#     converged, published rows with |ln gamma_damped - ln gamma_mid| > ln 1.01
#     is at most the share of rows the undamped last refresh moved by more
#     than 1%, and likewise for cells' opt_tariff.
#   ADOPT if MET in at least 3 of the 4 runs and SAME POINT on rows and on
#     cells in all 4; NOT ADOPTED otherwise (and INCOMPLETE if a run is
#     missing).
# Also reported, outside the rule: each refresh's step in both runs, and the
# share of rows that reversed direction among those that moved by more than
# 1% in two consecutive refreshes (the oscillation that motivated damping;
# a damped refresh of an oscillating row moves it the same way each time),
# the damped table against the undamped last table, and the rows each table
# has that the others lack.
#
# Usage (repo root; a few minutes -- it reads every refresh table of 8 runs):
#   Rscript analysis/refresh_damp_census.R --undamped ..\te_p0169 --damped ..\te_p0170
#       [--runs odd,even,early,late] [--base baci_hs92_v202601_elast_country_hs4]
#       [--md docs/results/refresh_damp_census.md] [--json results/refresh_damp_census.json]
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

# (the key and the 1% threshold are functions so that a test can load the functions alone)
.dkey <- function() c("importer", "exporter", "good")
.l1 <- function() log(1.01)

#' The refreshes' population (R/iteration_helpers.R refresh_step()): directly estimated, converged,
#' published rows with a positive gamma; and the cells' opt_tariff on published rows.
damp_rows <- function(x) {
  x <- as.data.table(x)
  pub <- if ("trim_reason" %in% names(x)) is.na(x$trim_reason) else rep(TRUE, nrow(x))
  est <- !is.na(x$tier) & x$tier < 3L & !(x$convergence %in% -1L)
  y <- x[est & x$convergence %in% 0L & is.finite(x$gamma) & x$gamma > 0 & pub, c(.dkey(), "gamma"), with = FALSE]
  for (k in .dkey()) set(y, j = k, value = as.character(y[[k]]))
  y
}
damp_cells <- function(x) {
  x <- as.data.table(x)
  pub <- if ("trim_reason" %in% names(x)) is.na(x$trim_reason) else rep(TRUE, nrow(x))
  y <- x[pub & is.finite(x$opt_tariff) & x$opt_tariff > 0, .(importer = as.character(importer), good = as.character(good), opt_tariff)]
  unique(y, by = c("importer", "good"))
}

#' The damped table `d` against the log-midpoint of the undamped run's last two tables `a` (the table
#' before its last refresh) and `b` (its final table); also `d` against `b` alone.
same_point <- function(d, a, b) {
  rd <- damp_rows(d); ra <- damp_rows(a); rb <- damp_rows(b)
  m <- merge(merge(setnames(rd, "gamma", "g_d"), setnames(ra, "gamma", "g_a"), by = .dkey()), setnames(rb, "gamma", "g_b"), by = .dkey())
  dr <- abs(log(m$g_d) - (log(m$g_a) + log(m$g_b)) / 2); db <- abs(log(m$g_d) - log(m$g_b))
  cd <- damp_cells(d); ca <- damp_cells(a); cb <- damp_cells(b)
  ck <- c("importer", "good")
  mc <- merge(merge(setnames(cd, "opt_tariff", "t_d"), setnames(ca, "opt_tariff", "t_a"), by = ck), setnames(cb, "opt_tariff", "t_b"), by = ck)
  dc <- abs(log(mc$t_d) - (log(mc$t_a) + log(mc$t_b)) / 2); dcb <- abs(log(mc$t_d) - log(mc$t_b))
  kf <- function(z) do.call(paste, c(as.list(z[, .dkey(), with = FALSE]), sep = "\r"))
  kd <- kf(rd); kab <- intersect(kf(ra), kf(rb))
  q <- function(v, p) if (length(v)) unname(stats::quantile(v, p)) else NA_real_
  list(rows = nrow(m), share_rows_gt_1pct = if (nrow(m)) mean(dr > .l1()) else NA_real_, rows_abs_dln_p50 = q(dr, .5), rows_abs_dln_p99 = q(dr, .99),
       share_rows_vs_last_gt_1pct = if (nrow(m)) mean(db > .l1()) else NA_real_,
       cells = nrow(mc), share_cells_gt_1pct = if (nrow(mc)) mean(dc > .l1()) else NA_real_, cells_abs_dln_p50 = q(dc, .5),
       share_cells_vs_last_gt_1pct = if (nrow(mc)) mean(dcb > .l1()) else NA_real_,
       rows_damped_only = sum(!kd %in% kab), rows_undamped_only = sum(!kab %in% kd))
}

#' Reversals: among rows that moved by more than 1% in refresh r-1 and in refresh r (tables x_{r-2},
#' x_{r-1}, x_r), the share whose move in r has the opposite sign, and the median two-refresh move
#' |ln g_r - ln g_{r-2}| over the median one-refresh move |ln g_r - ln g_{r-1}| (0 for a pure two-cycle,
#' 2 for a steady drift; a decaying oscillation with factor lambda in (-1, 0) gives (1 + lambda) / -lambda).
#' `tabs` is the list x_0 .. x_n.
reversals <- function(tabs) {
  n <- length(tabs) - 1L
  if (n < 2L) return(data.table(refresh = integer(0), moved_both = integer(0), share_reversed = numeric(0), two_over_one = numeric(0)))
  rr <- lapply(tabs, damp_rows)
  rbindlist(lapply(2:n, function(r) {
    m <- merge(merge(setnames(copy(rr[[r - 1L]]), "gamma", "g0"), setnames(copy(rr[[r]]), "gamma", "g1"), by = .dkey()),
               setnames(copy(rr[[r + 1L]]), "gamma", "g2"), by = .dkey())
    d1 <- log(m$g1) - log(m$g0); d2 <- log(m$g2) - log(m$g1)
    both <- abs(d1) > .l1() & abs(d2) > .l1()
    data.table(refresh = r, moved_both = sum(both), share_reversed = if (any(both)) mean(sign(d1[both]) != sign(d2[both])) else NA_real_,
               two_over_one = if (any(both)) stats::median(abs(d1[both] + d2[both])) / stats::median(abs(d2[both])) else NA_real_)
  }))
}

#' One run's tables x_0 .. x_n: _fixed_sigma_prerefresh1..n.rds, then the final _fixed_sigma.rds.
run_tables <- function(dir, base, n) {
  f <- c(file.path(dir, sprintf("%s_fixed_sigma_prerefresh%d.rds", base, seq_len(n))), file.path(dir, paste0(base, "_fixed_sigma.rds")))
  miss <- f[!file.exists(f)]
  if (length(miss)) stop("refresh_damp_census: missing ", paste(basename(miss), collapse = ", "), " in ", dir, call. = FALSE)
  keep <- c(.dkey(), "gamma", "tier", "convergence", "trim_reason", "opt_tariff")   # only what the measures read: 18 tables per pair
  lapply(f, function(p) { x <- as.data.table(readRDS(p)); x[, intersect(keep, names(x)), with = FALSE] })
}

read_refresh_log <- function(dir, base) {
  f <- file.path(dir, paste0(base, "_gamma_v_refresh.csv"))
  if (!file.exists(f)) return(NULL)
  lg <- fread(f); setorderv(lg, "refresh"); lg
}

#' One pair: the undamped run in `udir`, its damped continuation in `ddir`.
damp_pair <- function(name, udir, ddir, base) {
  ul <- read_refresh_log(udir, base); dl <- read_refresh_log(ddir, base)
  if (is.null(ul)) stop("refresh_damp_census: no refresh log in ", udir, call. = FALSE)
  if (is.null(dl) || !file.exists(file.path(ddir, paste0(base, "_fixed_sigma.rds"))))
    return(list(name = name, complete = FALSE))
  dd <- if ("damp" %in% names(dl)) as.numeric(dl$damp) else rep(1, nrow(dl))
  di <- which(dd < 1)
  if (!length(di)) stop("refresh_damp_census: the run in ", ddir, " made no damped refresh (its log's damp column): not a damped continuation", call. = FALSE)
  k0 <- di[1L] - 1L                                                     # the refreshes the two runs share
  if (k0 < 1L || nrow(ul) < k0) stop("refresh_damp_census: the damped run in ", ddir, " does not continue the run in ", udir, call. = FALSE)
  for (cl in c("share_rows_gt_1pct", "share_cells_tariff_gt_1pct", "rows", "cells"))
    if (any(abs(as.numeric(ul[[cl]][seq_len(k0)]) - as.numeric(dl[[cl]][seq_len(k0)])) > 1e-12))
      stop(sprintf("refresh_damp_census: refreshes 1-%d of %s and %s differ (%s): the damped run is not a continuation of the undamped one", k0, udir, ddir, cl), call. = FALSE)
  nu <- nrow(ul); nd <- nrow(dl)
  ut <- run_tables(udir, base, nu); dt <- run_tables(ddir, base, nd)
  sp <- same_point(dt[[nd + 1L]], ut[[nu]], ut[[nu + 1L]])
  bar_rows <- as.numeric(ul$share_rows_gt_1pct[nu]); bar_cells <- as.numeric(ul$share_cells_tariff_gt_1pct[nu])
  met <- isTRUE(as.logical(dl$rule_met[nd]))
  same_rows <- isTRUE(sp$share_rows_gt_1pct <= bar_rows); same_cells <- isTRUE(sp$share_cells_gt_1pct <= bar_cells)
  ru <- reversals(ut); rd <- reversals(dt)
  steps <- merge(data.table(refresh = ul$refresh, u_rows = ul$share_rows_gt_1pct, u_cells = ul$share_cells_tariff_gt_1pct),
                 data.table(refresh = dl$refresh, damp = dd, d_rows = dl$share_rows_gt_1pct, d_cells = dl$share_cells_tariff_gt_1pct), by = "refresh", all = TRUE)
  steps <- merge(steps, setnames(copy(ru), c("moved_both", "share_reversed", "two_over_one"), c("u_moved_both", "u_reversed", "u_two_over_one")), by = "refresh", all.x = TRUE)
  steps <- merge(steps, setnames(copy(rd), c("moved_both", "share_reversed", "two_over_one"), c("d_moved_both", "d_reversed", "d_two_over_one")), by = "refresh", all.x = TRUE)
  list(name = name, complete = TRUE, shared = k0, damp_weight = dd[di[1L]], damp_from = as.integer(dl$refresh[di[1L]]),
       undamped = list(refreshes = nu, met = isTRUE(as.logical(ul$rule_met[nu])), last_rows = bar_rows, last_cells = bar_cells),
       damped = list(refreshes = nd, met = met, last_rows = as.numeric(dl$share_rows_gt_1pct[nd]), last_cells = as.numeric(dl$share_cells_tariff_gt_1pct[nd]),
                     until = suppressWarnings(as.numeric(dl$until[nd])), cap = suppressWarnings(as.integer(dl$cap[nd]))),
       same_point = c(sp, list(bar_rows = bar_rows, bar_cells = bar_cells, rows_ok = same_rows, cells_ok = same_cells)),
       steps = steps)
}

#' The rule over the runs.
damp_verdict <- function(pairs) {
  done <- Filter(function(p) isTRUE(p$complete), pairs)
  n_met <- sum(vapply(done, function(p) isTRUE(p$damped$met), TRUE))
  n_same <- sum(vapply(done, function(p) isTRUE(p$same_point$rows_ok) && isTRUE(p$same_point$cells_ok), TRUE))
  reading <- if (length(done) < length(pairs)) "INCOMPLETE" else if (n_met >= 3L && n_same == length(pairs) && length(pairs) == 4L) "ADOPT" else "NOT ADOPTED"
  list(runs = length(pairs), complete = length(done), met = n_met, same_point = n_same, reading = reading)
}

damp_census_md <- function(pairs, verdict, meta) {
  pc <- function(x) if (is.null(x) || !length(x)) "--" else ifelse(is.na(x), "--", sprintf("%.1f%%", 100 * x))
  f2 <- function(x) if (is.null(x) || !length(x)) "--" else ifelse(is.na(x), "--", sprintf("%.2f", x))
  L <- c("# Damping the gamma_V refreshes: the 2% rehearsal (patch 0170)", "",
         sprintf("Undamped runs `%s`, damped continuations `%s`; rev %s, %s. Rules: `docs/next_session_queue.md` (c) and the header of `analysis/refresh_damp_census.R`, fixed before the numbers.",
                 meta$undamped, meta$damped, meta$git_rev, meta$timestamp), "",
         "Each damped run continues its undamped run from refresh 2 (the two runs share refreshes 1-2) with the exporter gamma_V lookup damped from refresh 3: moved, in logs, a fraction of the way from the previous refresh's lookup toward the table before it. Damping leaves the fixed point unchanged; the question is whether it reaches the stop rule, and at the same point.", "",
         "## Summary", "",
         "| run | undamped refreshes | met | damped refreshes | met | rows off the undamped midpoint > 1% (bar) | cells (bar) | same point |",
         "|---|---|---|---|---|---|---|---|")
  for (p in pairs) {
    if (!isTRUE(p$complete)) { L <- c(L, sprintf("| %s | -- | -- | not run | -- | -- | -- | -- |", p$name)); next }
    sp <- p$same_point
    L <- c(L, sprintf("| %s | %d | %s | %d | %s | %s (%s) | %s (%s) | %s |", p$name, p$undamped$refreshes, if (p$undamped$met) "yes" else "no",
                      p$damped$refreshes, if (p$damped$met) "yes" else "no", pc(sp$share_rows_gt_1pct), pc(sp$bar_rows), pc(sp$share_cells_gt_1pct), pc(sp$bar_cells),
                      if (sp$rows_ok && sp$cells_ok) "yes" else if (sp$rows_ok) "rows only" else if (sp$cells_ok) "cells only" else "no"))
  }
  L <- c(L, "", sprintf("**Reading: %s.** MET in %d of %d runs, SAME POINT in %d of %d (ADOPT needs MET in at least 3 of the 4 and SAME POINT in all 4).",
                        verdict$reading, verdict$met, verdict$runs, verdict$same_point, verdict$runs))
  for (p in pairs) {
    if (!isTRUE(p$complete)) next
    sp <- p$same_point; st <- p$steps
    L <- c(L, "", sprintf("## %s", p$name), "",
           sprintf("Damping weight %g from refresh %d; %s, cap %s.", p$damp_weight, p$damp_from,
                   if (isTRUE(is.finite(p$damped$until) && p$damped$until > 0)) sprintf("stop rule %g%% of rows and of cells", 100 * p$damped$until) else "no stop rule",
                   if (is.na(p$damped$cap)) "--" else format(p$damped$cap)), "",
           "| refresh | undamped: rows moved > 1% | cells | reversed | 2-step / 1-step | damped: weight | rows moved > 1% | cells | reversed | 2-step / 1-step |",
           "|---|---|---|---|---|---|---|---|---|---|",
           sprintf("| %d | %s | %s | %s | %s | %s | %s | %s | %s | %s |", st$refresh, pc(st$u_rows), pc(st$u_cells),
                   ifelse(is.na(st$u_reversed), "--", sprintf("%s of %s", pc(st$u_reversed), format(st$u_moved_both, big.mark = ","))), f2(st$u_two_over_one),
                   ifelse(is.na(st$damp), "--", sprintf("%g", st$damp)), pc(st$d_rows), pc(st$d_cells),
                   ifelse(is.na(st$d_reversed), "--", sprintf("%s of %s", pc(st$d_reversed), format(st$d_moved_both, big.mark = ","))), f2(st$d_two_over_one)),
           "", "Reversed: among the rows that moved by more than 1% in this refresh and the one before, the share whose move changed sign. 2-step / 1-step: the median of their move over the two refreshes divided by the median of their move in this one (0 for a pure two-cycle, 2 for a steady drift).",
           "", sprintf("The damped final table against the undamped run's last two tables, on %s rows and %s cells in all three: off their midpoint by more than 1%%, %s of rows (median |d ln gamma| %.2e, p99 %.2e) and %s of cells (median |d ln opt_tariff| %.2e); off the undamped final table, %s and %s. Rows only in the damped table: %s; only in both undamped ones: %s.",
                       format(sp$rows, big.mark = ","), format(sp$cells, big.mark = ","), pc(sp$share_rows_gt_1pct), sp$rows_abs_dln_p50, sp$rows_abs_dln_p99,
                       pc(sp$share_cells_gt_1pct), sp$cells_abs_dln_p50, pc(sp$share_rows_vs_last_gt_1pct), pc(sp$share_cells_vs_last_gt_1pct),
                       format(sp$rows_damped_only, big.mark = ","), format(sp$rows_undamped_only, big.mark = ",")))
  }
  L
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  und <- get_arg("--undamped"); dmp <- get_arg("--damped")
  if (is.null(und) || !dir.exists(und) || is.null(dmp) || !dir.exists(dmp)) stop("--undamped <root of the undamped runs> and --damped <root of the damped runs> are required")
  runs <- strsplit(get_arg("--runs", "odd,even,early,late"), ",", fixed = TRUE)[[1]]
  base <- get_arg("--base", "baci_hs92_v202601_elast_country_hs4")
  md <- get_arg("--md", "docs/results/refresh_damp_census.md"); js <- get_arg("--json", "results/refresh_damp_census.json")
  pairs <- lapply(runs, function(n) { cat(sprintf("  %s ...\n", n)); damp_pair(n, file.path(und, n), file.path(dmp, n), base) })
  verdict <- damp_verdict(pairs)
  rev <- tryCatch(system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(undamped = und, damped = dmp, runs = runs, base = base, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  dir.create(dirname(js), recursive = TRUE, showWarnings = FALSE); dir.create(dirname(md), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, verdict = verdict, pairs = pairs), js, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  writeLines(enc2utf8(damp_census_md(pairs, verdict, meta)), md, useBytes = TRUE)
  cat(sprintf("Reading: %s (MET %d of %d, SAME POINT %d of %d)\n  %s\n  %s\n", verdict$reading, verdict$met, verdict$runs, verdict$same_point, verdict$runs, md, js))
}
