#!/usr/bin/env Rscript
# ===========================================================================
# analysis/refresh_settling_census.R  (patch 0171)
#
# Do the rows the last gamma_V refreshes still move settle? A release run
# whose refreshes reach the cap without meeting the stop rule (patch 0169)
# ships the last refresh's table; this census says what the rows still moving
# are doing. It reads a run folder's tables before refreshes FIRST-1 .. K
# (_fixed_sigma_prerefresh<r>.rds) and the final table, and on the directly
# estimated, converged, published rows present in all of them -- the rows the
# refresh log counts (R/iteration_helpers.R refresh_step()) -- reports per
# refresh:
#   moved1   the share of rows whose gamma moved by more than 1%
#   moved2   the share that moved by more than 1% over this refresh and the
#            one before (a two-value cycle shows moved2 far below moved1)
#   persist  of this refresh's movers, the share that also moved in the last
#   flip     of the rows that moved in both, the share whose move changed sign
# and the same for cells' opt_tariff; then, for the last refresh, its movers:
# how far they moved, how many are back within 1% of their value two
# refreshes earlier, how many moved in every refresh read, and where they sit
# (tiers, goods).
#
# Reading (a description, not a decision -- nothing is decided by it):
#   SETTLED          the last refresh moved at most 1% of the rows read and at
#                    most 1% of the cells by more than 1%;
#   TWO-VALUE CYCLE  otherwise, if at least 80% of the rows that moved in both
#                    of the last two refreshes reversed direction and at least
#                    80% of the last refresh's movers are back within 1% of
#                    their value two refreshes earlier;
#   DRIFT            otherwise, if at most 20% of them reversed direction;
#   UNSETTLED        otherwise: the rows still moving reverse direction but do
#                    not return to where they were -- they do not settle.
#
# Usage (repo root; a few minutes and a few GB of memory on the full data):
#   Rscript analysis/refresh_settling_census.R --run DIR [--first 6]
#       [--md docs/results/refresh_settling_census_v0140.md]
#       [--json results/refresh_settling_census_v0140.json]
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

.rs_key <- function() c("importer", "exporter", "good")
.rs_thr <- function() log(1.01)

#' The refresh log's rows: directly estimated (tier < 3, not an imputation), converged, published, gamma > 0.
settle_rows <- function(x) {
  pub <- if ("trim_reason" %in% names(x)) is.na(x$trim_reason) else rep(TRUE, nrow(x))
  est <- !is.na(x$tier) & x$tier < 3L & !(x$convergence %in% -1L)
  x[est & x$convergence %in% 0L & is.finite(x$gamma) & x$gamma > 0 & pub, c(.rs_key(), "tier", "gamma"), with = FALSE]
}
settle_cells <- function(x) {
  pub <- if ("trim_reason" %in% names(x)) is.na(x$trim_reason) else rep(TRUE, nrow(x))
  unique(x[pub & is.finite(x$opt_tariff) & x$opt_tariff > 0, .(importer, good, t = log(opt_tariff))], by = c("importer", "good"))
}

#' Read the tables into one wide table of ln gamma (rows in every table) and one of ln opt_tariff.
settle_read <- function(paths, verbose = TRUE) {
  W <- NULL; Tc <- NULL; n <- length(paths); n_pub <- NA_integer_
  for (j in seq_len(n)) {
    x <- as.data.table(readRDS(paths[j]))
    r <- settle_rows(x)
    set(r, j = paste0("l", j), value = log(r$gamma)); r[, gamma := NULL]
    if (j < n) r[, tier := NULL] else n_pub <- nrow(r)           # the published (last) table's tier
    cc <- settle_cells(x); setnames(cc, "t", paste0("t", j))
    W <- if (is.null(W)) r else merge(W, r, by = .rs_key())
    Tc <- if (is.null(Tc)) cc else merge(Tc, cc, by = c("importer", "good"))
    rm(x, r, cc); invisible(gc(FALSE))
    if (verbose) cat(sprintf("  read %s\n", basename(paths[j])))
  }
  list(W = W, Tc = Tc, n = n, n_pub = n_pub)
}

#' moved1 / moved2 / persist / flip for the step from column b to b + 1 of X (b - 1 the one before, if any).
settle_step <- function(X, b) {
  thr <- .rs_thr()
  d1 <- X[, b + 1L] - X[, b]; m1 <- abs(d1) > thr
  out <- list(moved1 = mean(m1), moved2 = NA_real_, persist = NA_real_, flip = NA_real_)
  if (b >= 2L) {
    d0 <- X[, b] - X[, b - 1L]; m0 <- abs(d0) > thr
    out$moved2 <- mean(abs(X[, b + 1L] - X[, b - 1L]) > thr)
    if (any(m1)) out$persist <- mean(m0[m1])
    both <- m1 & m0
    if (any(both)) out$flip <- mean(sign(d1[both]) != sign(d0[both]))
  }
  out
}

settle_reading <- function(last_share_rows, last_share_cells, reversed, back) {
  if (isTRUE(last_share_rows <= 0.01) && isTRUE(last_share_cells <= 0.01)) return("SETTLED")
  if (isTRUE(reversed >= 0.8) && isTRUE(back >= 0.8)) return("TWO-VALUE CYCLE")
  if (isTRUE(reversed <= 0.2)) return("DRIFT")
  "UNSETTLED"
}

#' The census of a run folder: `first` is the first refresh reported with its reversals (the tables
#' before refreshes first - 1 .. K and the final table are read).
settle_census <- function(dir, first = 6L, base = "baci_hs92_v202601_elast_country_hs4", verbose = TRUE) {
  lp <- file.path(dir, paste0(base, "_gamma_v_refresh.csv"))
  if (!file.exists(lp)) stop("refresh_settling_census: no refresh log in ", dir, call. = FALSE)
  lg <- fread(lp); setorderv(lg, "refresh"); K <- nrow(lg)
  if (is.na(first) || first < 2L || first > K) stop(sprintf("refresh_settling_census: --first must be between 2 and %d", K), call. = FALSE)
  r_lo <- first - 1L
  paths <- c(file.path(dir, sprintf("%s_fixed_sigma_prerefresh%d.rds", base, r_lo:K)), file.path(dir, paste0(base, if (file.exists(file.path(dir, paste0(base, "_fixed_sigma_level.rds")))) "_fixed_sigma_level.rds" else "_fixed_sigma.rds")))   # patch 0181
  miss <- paths[!file.exists(paths)]
  if (length(miss)) stop("refresh_settling_census: missing in ", dir, ": ", paste(basename(miss), collapse = ", "), call. = FALSE)
  rd <- settle_read(paths, verbose = verbose); W <- rd$W; Tc <- rd$Tc; n <- rd$n
  M <- as.matrix(W[, paste0("l", seq_len(n)), with = FALSE]); Tm <- as.matrix(Tc[, paste0("t", seq_len(n)), with = FALSE])
  per <- lapply(r_lo:K, function(r) {
    b <- r - r_lo + 1L
    list(refresh = r, log_rows = as.numeric(lg$share_rows_gt_1pct[r]), log_cells = as.numeric(lg$share_cells_tariff_gt_1pct[r]),
         rows = settle_step(M, b), cells = settle_step(Tm, b))
  })
  thr <- .rs_thr()
  dK <- M[, n] - M[, n - 1L]; mK <- abs(dK) > thr
  back <- if (n >= 3L) abs(M[, n] - M[, n - 2L]) <= thr else rep(NA, nrow(M))
  every <- rowSums(abs(M[, -1L, drop = FALSE] - M[, -n, drop = FALSE]) > thr) == (n - 1L)
  tg <- W[, .N, by = good]
  g <- W[mK, .N, by = good][order(-N, good)]
  if (nrow(g)) g[tg, on = "good", rows := i.N] else g[, rows := integer(0)]
  tiers <- W[mK, .N, by = tier][order(tier)]
  reversed <- per[[length(per)]]$rows$flip
  last <- list(refresh = K, movers = sum(mK), share_of_read = mean(mK),
               median_abs_dlng = if (any(mK)) median(abs(dK[mK])) else NA_real_,
               p90_abs_dlng = if (any(mK)) unname(quantile(abs(dK[mK]), 0.9)) else NA_real_,
               back_share = if (any(mK) && n >= 3L) mean(back[mK]) else NA_real_,
               two_over_one = if (any(mK) && n >= 3L) median(abs(M[mK, n] - M[mK, n - 2L])) / median(abs(dK[mK])) else NA_real_,
               moved_every = sum(every & mK), reversed_share = reversed,
               tier_counts = setNames(as.list(tiers$N), as.character(tiers$tier)),
               tier1_share = if (any(mK)) sum(tiers$N[tiers$tier == 1L]) / sum(mK) else NA_real_,
               goods = nrow(g), goods_total = nrow(tg), top10_share = if (any(mK)) sum(head(g$N, 10L)) / sum(mK) else NA_real_,
               top_goods = lapply(seq_len(min(10L, nrow(g))), function(i) list(good = g$good[i], movers = g$N[i], rows = g$rows[i])))
  tK <- Tm[, n] - Tm[, n - 1L]; cK <- abs(tK) > thr
  gc_ <- Tc[cK, .N, by = good]
  cells_last <- list(movers = sum(cK), share = mean(cK), median_abs_dln = if (any(cK)) median(abs(tK[cK])) else NA_real_,
                     back_share = if (any(cK) && n >= 3L) mean(abs(Tm[cK, n] - Tm[cK, n - 2L]) <= thr) else NA_real_,
                     goods = nrow(gc_), goods_total = uniqueN(Tc$good))
  list(meta = list(run = dir, first = first, refreshes = K, tables = basename(paths), rows_read = nrow(W), rows_published_last = rd$n_pub, cells_read = nrow(Tc)),
       per_refresh = per, last = last, cells_last = cells_last,
       reading = settle_reading(last$share_of_read, cells_last$share, reversed, last$back_share))
}

settle_md <- function(cs, rev = NA_character_, timestamp = "") {
  pc <- function(x) if (is.null(x) || !length(x) || is.na(x)) "--" else sprintf("%.1f%%", 100 * x)
  L <- cs$last; C <- cs$cells_last; m <- cs$meta
  out <- c("# Do the last gamma_V refreshes settle? (patch 0171)", "",
           sprintf("Run `%s`: %d refreshes on record; read: refreshes %d-%d (the tables before refreshes %d-%d and the final table); %s rows directly estimated, converged and published in every table read (of %s in the published one), %s cells; rev %s, %s. Script header: `analysis/refresh_settling_census.R`.",
                   m$run, m$refreshes, m$first - 1L, m$refreshes, m$first - 1L, m$refreshes, format(m$rows_read, big.mark = ","),
                   format(m$rows_published_last, big.mark = ","), format(m$cells_read, big.mark = ","), rev, timestamp), "",
           "## Per refresh", "",
           "| refresh | log: rows moved > 1% | log: cells | rows: moved1 | moved2 | persist | flip | cells: moved1 | moved2 | persist | flip |",
           "|---|---|---|---|---|---|---|---|---|---|---|")
  for (p in cs$per_refresh)
    out <- c(out, sprintf("| %d | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |", p$refresh, pc(p$log_rows), pc(p$log_cells),
                          pc(p$rows$moved1), pc(p$rows$moved2), pc(p$rows$persist), pc(p$rows$flip),
                          pc(p$cells$moved1), pc(p$cells$moved2), pc(p$cells$persist), pc(p$cells$flip)))
  out <- c(out, "", "moved1: the share moved by more than 1% in the refresh; moved2: over it and the refresh before (a two-value cycle shows moved2 far below moved1); persist: of the refresh's movers, the share that also moved in the refresh before; flip: of the rows that moved in both, the share whose move changed sign (a cycle shows flip near 100%, a drift near 0%). The log columns are the run's `_gamma_v_refresh.csv`, on its own row set.",
           "", sprintf("## The last refresh (%d)", L$refresh), "",
           sprintf("%s rows moved by more than 1%% (%s of the rows read): median |d ln gamma| %.3f, p90 %.3f. Of them, %s were back within 1%% of their value two refreshes earlier (median move over the last two refreshes %.2f of the move in the last one); %s moved by more than 1%% in every refresh read; %s of the rows that moved in both of the last two refreshes reversed direction.",
                   format(L$movers, big.mark = ","), pc(L$share_of_read), L$median_abs_dlng, L$p90_abs_dlng, pc(L$back_share), L$two_over_one,
                   format(L$moved_every, big.mark = ","), pc(L$reversed_share)), "",
           sprintf("By tier: %s (Tier 1: %s). They sit in %s of %s goods; the top 10 goods hold %s of them: %s.",
                   paste(sprintf("tier %s %s", names(L$tier_counts), vapply(L$tier_counts, function(v) format(v, big.mark = ","), "")), collapse = ", "),
                   pc(L$tier1_share), format(L$goods, big.mark = ","), format(L$goods_total, big.mark = ","), pc(L$top10_share),
                   paste(vapply(L$top_goods, function(t) sprintf("%s %s/%s", t$good, format(t$movers, big.mark = ","), format(t$rows, big.mark = ",")), ""), collapse = ", ")), "",
           sprintf("Cells: %s cells' opt_tariff moved by more than 1%% (%s), median |d ln opt_tariff| %.3f; %s back within 1%% of two refreshes earlier; in %s of %s goods.",
                   format(C$movers, big.mark = ","), pc(C$share), C$median_abs_dln, pc(C$back_share), format(C$goods, big.mark = ","), format(C$goods_total, big.mark = ",")), "",
           sprintf("**Reading: %s.** (SETTLED: the last refresh moved at most 1%% of rows and of cells; TWO-VALUE CYCLE: at least 80%% reversed and at least 80%% back within 1%% of two refreshes earlier; DRIFT: at most 20%% reversed; UNSETTLED: otherwise -- the rows still moving reverse direction but do not return to where they were.)", cs$reading))
  out
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  run <- get_arg("--run")
  if (is.null(run) || !dir.exists(run)) stop("--run <a release run's output folder> is required")
  first <- as.integer(get_arg("--first", "6"))
  md <- get_arg("--md", "docs/results/refresh_settling_census_v0140.md"); js <- get_arg("--json", "results/refresh_settling_census_v0140.json")
  cs <- settle_census(run, first = first)
  rev <- tryCatch(system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  ts <- format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z")
  cs$meta$git_rev <- rev; cs$meta$timestamp <- ts
  dir.create(dirname(js), recursive = TRUE, showWarnings = FALSE); dir.create(dirname(md), recursive = TRUE, showWarnings = FALSE)
  write_json(cs, js, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  writeLines(enc2utf8(settle_md(cs, rev, ts)), md, useBytes = TRUE)
  cat(sprintf("Reading: %s -- last refresh %d moved %s rows (%.2f%% of %s read), %.0f%% back within 1%% of two refreshes earlier, %.0f%% reversed\n  %s\n  %s\n",
              cs$reading, cs$last$refresh, format(cs$last$movers, big.mark = ","), 100 * cs$last$share_of_read, format(cs$meta$rows_read, big.mark = ","),
              100 * cs$last$back_share, 100 * cs$last$reversed_share, md, js))
}
