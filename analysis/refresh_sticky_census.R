#!/usr/bin/env Rscript
# ===========================================================================
# analysis/refresh_sticky_census.R  (patch 0172)
#
# Does the sticky gamma_V lookup let the refreshes settle, without moving the
# product table?
#
# Pairs each run of the current rule -- the 2% runs of patch 0169
# (..\te_p0169\<name>, refreshes under the stop rule, cap 8) -- with its
# continuation from its own refresh 2 under the sticky lookup from refresh 3
# (..\te_p0172\<name>: --stage2b-refresh-from a folder with that run's
# records through refresh 2, --stage2-gamma-v-refresh-sticky). Refreshes 1-2
# of the two runs are the same computation, so the pair isolates the lookup
# rule.
#
# Rule, fixed in docs/next_session_queue.md (d) before the numbers:
#   MET (per run): the sticky refreshes met the stop rule within the cap (the
#     last row of the sticky run's _gamma_v_refresh.csv has rule_met).
#   SAME PRODUCTS (per run): the product table (analysis/product_summary.R's
#     product_summary(), the published one) from the sticky run's final table
#     against the one from the current run's final table: every product's
#     median gamma and median opt_tariff within 2% (|d ln| <= 0.02), with the
#     same products in both.
#   ADOPT if MET in at least 3 of the 4 runs and SAME PRODUCTS in all 4;
#   NOT ADOPTED -- does not settle, if MET in fewer than 3;
#   NOT ADOPTED -- moves the product table, if MET in at least 3 but SAME
#     PRODUCTS fails in a run; INCOMPLETE if a run is missing.
# Also reported, outside the rule: each refresh's step in both runs and the
# rows the sticky lookup kept; the share of directly estimated rows and of
# cells' opt_tariff that differ by more than 1% between the two final tables;
# and, for scale, how far the current run's own last refresh moved the
# product medians.
#
# Usage (repo root; a minute or two):
#   Rscript analysis/refresh_sticky_census.R --current ..\te_p0169 --sticky ..\te_p0172
#       [--runs odd,even,early,late] [--base baci_hs92_v202601_elast_country_hs4]
#       [--md docs/results/refresh_sticky_census.md] [--json results/refresh_sticky_census.json]
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

.sc_key <- function() c("importer", "exporter", "good")
.sc_l1 <- function() log(1.01)
.sc_tol <- function() 0.02                                    # SAME PRODUCTS: |d ln median| <= 0.02

sc_read_log <- function(dir, base) {
  f <- file.path(dir, paste0(base, "_gamma_v_refresh.csv"))
  if (!file.exists(f)) return(NULL)
  lg <- fread(f); setorderv(lg, "refresh"); lg
}
sc_table <- function(dir, base, name = "_fixed_sigma.rds") {
  f <- file.path(dir, paste0(base, name))
  if (!file.exists(f)) stop("refresh_sticky_census: missing ", basename(f), " in ", dir, call. = FALSE)
  as.data.table(readRDS(f))
}

#' Two product tables (product_summary()) compared on median gamma and median opt_tariff.
sc_products <- function(pa, pb) {
  m <- merge(pa[, .(good = as.character(good), ga = gamma_median, ta = opt_tariff_median)],
             pb[, .(good = as.character(good), gb = gamma_median, tb = opt_tariff_median)], by = "good", all = TRUE)
  dg <- abs(log(m$gb) - log(m$ga)); dt <- abs(log(m$tb) - log(m$ta))
  only <- sum(is.na(m$ga) | is.na(m$gb))
  mx <- function(v) if (length(v) && any(is.finite(v))) max(v[is.finite(v)]) else NA_real_
  ok <- only == 0L && all(is.finite(dg)) && all(is.finite(dt)) && mx(dg) <= .sc_tol() && mx(dt) <= .sc_tol()
  list(products = nrow(m), products_in_one = only, gamma_max = mx(dg), gamma_median = if (length(dg)) stats::median(dg, na.rm = TRUE) else NA_real_,
       tariff_max = mx(dt), tariff_median = if (length(dt)) stats::median(dt, na.rm = TRUE) else NA_real_, ok = isTRUE(ok),
       worst = if (nrow(m) && any(is.finite(pmax(dg, dt)))) m$good[which.max(pmax(dg, dt))] else NA_character_)
}

#' Rows and cells that differ by more than 1% between two Stage-2b tables (the refreshes' population).
sc_rows_cells <- function(a, b) {
  pick <- function(x) {
    pub <- if ("trim_reason" %in% names(x)) is.na(x$trim_reason) else rep(TRUE, nrow(x))
    y <- x[is_estimated_row(x$tier, x$convergence) & x$convergence %in% 0L & is.finite(x$gamma) & x$gamma > 0 & pub, c(.sc_key(), "gamma"), with = FALSE]
    for (k in .sc_key()) set(y, j = k, value = as.character(y[[k]])); y
  }
  cell <- function(x) {
    pub <- if ("trim_reason" %in% names(x)) is.na(x$trim_reason) else rep(TRUE, nrow(x))
    unique(x[pub & is.finite(x$opt_tariff) & x$opt_tariff > 0, .(importer = as.character(importer), good = as.character(good), opt_tariff)], by = c("importer", "good"))
  }
  m <- merge(pick(a), pick(b), by = .sc_key(), suffixes = c(".a", ".b"))
  mc <- merge(cell(a), cell(b), by = c("importer", "good"), suffixes = c(".a", ".b"))
  list(rows = nrow(m), share_rows_gt_1pct = if (nrow(m)) mean(abs(log(m$gamma.b) - log(m$gamma.a)) > .sc_l1()) else NA_real_,
       cells = nrow(mc), share_cells_gt_1pct = if (nrow(mc)) mean(abs(log(mc$opt_tariff.b) - log(mc$opt_tariff.a)) > .sc_l1()) else NA_real_)
}

#' One pair: the current-rule run in `cdir`, its sticky continuation in `sdir`.
sc_pair <- function(name, cdir, sdir, base) {
  cl <- sc_read_log(cdir, base); sl <- sc_read_log(sdir, base)
  if (is.null(cl)) stop("refresh_sticky_census: no refresh log in ", cdir, call. = FALSE)
  if (is.null(sl) || !file.exists(file.path(sdir, paste0(base, "_fixed_sigma.rds")))) return(list(name = name, complete = FALSE))
  ss <- if ("sticky" %in% names(sl)) as.logical(sl$sticky) else rep(FALSE, nrow(sl))
  si <- which(ss %in% TRUE)
  if (!length(si)) stop("refresh_sticky_census: the run in ", sdir, " made no sticky refresh (its log's sticky column): not a sticky continuation", call. = FALSE)
  k0 <- si[1L] - 1L
  if (k0 < 1L || nrow(cl) < k0) stop("refresh_sticky_census: the sticky run in ", sdir, " does not continue the run in ", cdir, call. = FALSE)
  for (cc in c("share_rows_gt_1pct", "share_cells_tariff_gt_1pct", "rows", "cells"))
    if (any(abs(as.numeric(cl[[cc]][seq_len(k0)]) - as.numeric(sl[[cc]][seq_len(k0)])) > 1e-12))
      stop(sprintf("refresh_sticky_census: refreshes 1-%d of %s and %s differ (%s): the sticky run is not a continuation of the current one", k0, cdir, sdir, cc), call. = FALSE)
  nc <- nrow(cl); ns <- nrow(sl)
  cf <- sc_table(cdir, base); sf <- sc_table(sdir, base)
  cK <- sc_table(cdir, base, sprintf("_fixed_sigma_prerefresh%d.rds", nc))
  pc <- product_summary(cf); ps <- product_summary(sf); pK <- product_summary(cK)
  prod <- sc_products(pc, ps); own <- sc_products(pK, pc)
  rc <- sc_rows_cells(cf, sf)
  steps <- merge(data.table(refresh = cl$refresh, c_rows = cl$share_rows_gt_1pct, c_cells = cl$share_cells_tariff_gt_1pct),
                 data.table(refresh = sl$refresh, sticky = ss, s_rows = sl$share_rows_gt_1pct, s_cells = sl$share_cells_tariff_gt_1pct,
                            carried = if ("carried_rows" %in% names(sl)) as.integer(sl$carried_rows) else NA_integer_), by = "refresh", all = TRUE)
  list(name = name, complete = TRUE, shared = k0, sticky_from = as.integer(sl$refresh[si[1L]]),
       current = list(refreshes = nc, met = isTRUE(as.logical(cl$rule_met[nc])), last_rows = as.numeric(cl$share_rows_gt_1pct[nc]), last_cells = as.numeric(cl$share_cells_tariff_gt_1pct[nc])),
       sticky = list(refreshes = ns, met = isTRUE(as.logical(sl$rule_met[ns])), last_rows = as.numeric(sl$share_rows_gt_1pct[ns]), last_cells = as.numeric(sl$share_cells_tariff_gt_1pct[ns]),
                     until = suppressWarnings(as.numeric(sl$until[ns])), cap = suppressWarnings(as.integer(sl$cap[ns])),
                     carried_last = if ("carried_rows" %in% names(sl)) as.integer(sl$carried_rows[ns]) else NA_integer_),
       products = prod, own_last_step = own, rows_cells = rc, steps = steps)
}

#' The rule over the runs.
sc_verdict <- function(pairs) {
  done <- Filter(function(p) isTRUE(p$complete), pairs)
  n_met <- sum(vapply(done, function(p) isTRUE(p$sticky$met), TRUE))
  n_same <- sum(vapply(done, function(p) isTRUE(p$products$ok), TRUE))
  reading <- if (length(done) < length(pairs) || length(pairs) != 4L) "INCOMPLETE"
             else if (n_met < 3L) "NOT ADOPTED -- does not settle"
             else if (n_same < 4L) "NOT ADOPTED -- moves the product table"
             else "ADOPT"
  list(runs = length(pairs), complete = length(done), met = n_met, same_products = n_same, reading = reading)
}

sc_md <- function(pairs, verdict, meta) {
  pc <- function(x) if (is.null(x) || !length(x)) "--" else ifelse(is.na(x), "--", sprintf("%.1f%%", 100 * x))
  f3 <- function(x) if (is.null(x) || !length(x)) "--" else ifelse(is.na(x), "--", sprintf("%.3f", x))
  L <- c("# The sticky gamma_V lookup: the 2% rehearsal (patch 0172)", "",
         sprintf("Current-rule runs `%s`, sticky continuations `%s`; rev %s, %s. Rule: `docs/next_session_queue.md` (d) and the header of `analysis/refresh_sticky_census.R`, fixed before the numbers.",
                 meta$current, meta$sticky, meta$git_rev, meta$timestamp), "",
         "Each sticky run continues its current-rule run from refresh 2 (the two share refreshes 1-2) with the sticky lookup from refresh 3: a row of the previous refresh's lookup that the table before the refresh no longer gives -- its cell did not converge, or it crossed the gamma trim -- keeps its value instead of falling back to the Stage-2a regional median.", "",
         "## Summary", "",
         "| run | current: refreshes | met | sticky: refreshes | met | rows kept at the last | product medians, max abs d ln: gamma / opt_tariff | same products |",
         "|---|---|---|---|---|---|---|---|")
  for (p in pairs) {
    if (!isTRUE(p$complete)) { L <- c(L, sprintf("| %s | -- | -- | not run | -- | -- | -- | -- |", p$name)); next }
    L <- c(L, sprintf("| %s | %d | %s | %d | %s | %s | %s / %s | %s |", p$name, p$current$refreshes, if (p$current$met) "yes" else "no",
                      p$sticky$refreshes, if (p$sticky$met) "yes" else "no", format(p$sticky$carried_last, big.mark = ","),
                      f3(p$products$gamma_max), f3(p$products$tariff_max), if (p$products$ok) "yes" else "no"))
  }
  L <- c(L, "", sprintf("**Reading: %s.** MET in %d of %d runs, SAME PRODUCTS in %d of %d (ADOPT needs MET in at least 3 of the 4 and SAME PRODUCTS, every product's median gamma and median opt_tariff within 2%%, in all 4).",
                        verdict$reading, verdict$met, verdict$runs, verdict$same_products, verdict$runs))
  for (p in pairs) {
    if (!isTRUE(p$complete)) next
    st <- p$steps; pr <- p$products; ow <- p$own_last_step; rc <- p$rows_cells
    L <- c(L, "", sprintf("## %s", p$name), "",
           sprintf("Sticky from refresh %d; %s, cap %s.", p$sticky_from,
                   if (isTRUE(is.finite(p$sticky$until) && p$sticky$until > 0)) sprintf("stop rule %g%% of rows and of cells", 100 * p$sticky$until) else "no stop rule",
                   if (is.na(p$sticky$cap)) "--" else format(p$sticky$cap)), "",
           "| refresh | current: rows moved > 1% | cells | sticky: on | rows moved > 1% | cells | rows kept |",
           "|---|---|---|---|---|---|---|",
           sprintf("| %d | %s | %s | %s | %s | %s | %s |", st$refresh, pc(st$c_rows), pc(st$c_cells), ifelse(is.na(st$sticky), "--", ifelse(st$sticky, "yes", "no")),
                   pc(st$s_rows), pc(st$s_cells), ifelse(is.na(st$carried), "--", format(st$carried, big.mark = ","))),
           "", sprintf("Product table (%d products, %d in only one table): median gamma moved by at most %s (median %s), median opt_tariff by at most %s (median %s); the largest move is in %s. For scale, the current run's own last refresh moved them by at most %s and %s. Between the two final tables %s of %s directly estimated rows and %s of %s cells' opt_tariff differ by more than 1%%.",
                       pr$products, pr$products_in_one, f3(pr$gamma_max), f3(pr$gamma_median), f3(pr$tariff_max), f3(pr$tariff_median), pr$worst,
                       f3(ow$gamma_max), f3(ow$tariff_max), pc(rc$share_rows_gt_1pct), format(rc$rows, big.mark = ","), pc(rc$share_cells_gt_1pct), format(rc$cells, big.mark = ",")))
  }
  L
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  cur <- get_arg("--current"); stk <- get_arg("--sticky")
  if (is.null(cur) || !dir.exists(cur) || is.null(stk) || !dir.exists(stk)) stop("--current <root of the current-rule runs> and --sticky <root of the sticky runs> are required")
  runs <- strsplit(get_arg("--runs", "odd,even,early,late"), ",", fixed = TRUE)[[1]]
  base <- get_arg("--base", "baci_hs92_v202601_elast_country_hs4")
  md <- get_arg("--md", "docs/results/refresh_sticky_census.md"); js <- get_arg("--json", "results/refresh_sticky_census.json")
  for (f in c("R/utils_general.R", "R/iteration_helpers.R", "analysis/product_summary.R")) {
    if (!file.exists(f)) stop("run from the repo root (", f, " not found)", call. = FALSE)
    sys.source(f, envir = globalenv())
  }
  pairs <- lapply(runs, function(n) { cat(sprintf("  %s ...\n", n)); sc_pair(n, file.path(cur, n), file.path(stk, n), base) })
  verdict <- sc_verdict(pairs)
  rev <- tryCatch(system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(current = cur, sticky = stk, runs = runs, base = base, tolerance = .sc_tol(), git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  dir.create(dirname(js), recursive = TRUE, showWarnings = FALSE); dir.create(dirname(md), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, verdict = verdict, pairs = pairs), js, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  writeLines(enc2utf8(sc_md(pairs, verdict, meta)), md, useBytes = TRUE)
  cat(sprintf("Reading: %s (MET %d of %d, SAME PRODUCTS %d of %d)\n  %s\n  %s\n", verdict$reading, verdict$met, verdict$runs, verdict$same_products, verdict$runs, md, js))
}
