#!/usr/bin/env Rscript
# ===========================================================================
# analysis/refresh_tail_census.R  (patch 0172)
#
# What drives the rows the last gamma_V refreshes still move?
#
# A directly estimated Tier-1 row (i, j, g) -- and the cell's reference
# exporter, through its own export moment -- takes Eq. (11)'s gamma_V from the
# lookup built from the table before the refresh: the gamma of the same
# exporter j and good g at j's largest destination other than i, V
# (build_export_moments() in R/estimate_cell_homogeneous.R), where the row
# (V, j, g) is in the lookup -- directly estimated, converged, inside the
# gamma trim (refresh_gv_lookup() in R/iteration_helpers.R) -- and the
# Stage-2a regional median for (V, g) where it is not. So an input changes
# between two refreshes in one of two ways:
#   smoothly  the row (V, j, g) stayed in the lookup and its gamma moved;
#   a switch  the row (V, j, g) entered or left the lookup -- its cell's
#             convergence changed, or it crossed the 0.5%-per-tail gamma trim
#             -- and the input jumped between that gamma and the median.
# Damping (patch 0170) averages the first kind, not the second. The sticky
# lookup (patch 0172) removes the second: a row that leaves keeps its value.
#
# Per run folder: rebuild the lookups the last two refreshes ran with (the
# damping and the sticky lookup replayed from the log's damp / sticky columns)
# and check them against the log (rows, mean ln gamma); recompute the last
# refresh's step with refresh_step() and check it against the log; sort the
# rows the last refresh moved by more than 1% by what changed among their
# cell's inputs between the two refreshes (their own input switched; another
# input in the cell switched; their own input moved smoothly by more than 1%;
# another input did; the largest input move in the cell 0.1-1%; under 0.1%);
# and report the switches (how many, why, how many switch back in the final
# table, how many the next refresh would see), the switches three other
# lookup rules would give between the same two tables (trim ignored; trim and
# convergence ignored; the gamma-trim cut frozen at the earlier table's), the
# fixed-point distance (the last refresh's lookup against the lookup its own
# table gives: zero at a fixed point, damped, sticky or neither), the movers'
# share in mutual reference pairs, the smooth channel's gain and the movers'
# relative SE, and, where the folder holds them, the optimizer-fallback
# records of the last two refreshes (passes matched to the tables by their
# trim records).
#
# Reference destinations are ranked by total_trade in the final table -- the
# customs values the estimator ranks -- over the importers the table holds (a
# destination whose cell is not estimated is not seen; the check line reports
# how many export rows' V row the table has).
#
# Reading per run (fixed before any number; a description, nothing is decided
# by it):
#   SWITCHES   at least half of the last refresh's movers sit in cells where
#              an input switched in or out of the lookup;
#   SMOOTH     otherwise, if at least half sit in cells where an input moved
#              smoothly by more than 1%;
#   AMPLIFIED  otherwise, if at least half sit in cells whose inputs all moved
#              by at most 1%;
#   MIXED      otherwise.
#
# Usage (repo root; about a minute per full-data run, ~5 GB of memory; seconds
# for a 2% run):
#   Rscript analysis/refresh_tail_census.R [--trim-pct 0.005]
#       [--md docs/results/refresh_tail_census.md] [--json results/refresh_tail_census.json]
#       [--summary FILE] RUN_DIR [RUN_DIR ...]
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

# (constants are functions so that a test can load the functions alone)
.tc_thr <- function() log(1.01)
.tc_small <- function() log(1.001)
.tc_key <- function() c("importer", "exporter", "good")
.tc_class_labels <- function() c("own input switched in/out of the lookup", "another input in the cell switched",
                                 "own input moved > 1%", "another input in the cell moved > 1%",
                                 "largest input move in the cell 0.1-1%", "largest input move in the cell < 0.1%")
.tc_rules <- function() c(current = "the current rule", no_trim = "trim ignored", no_trim_conv = "trim and convergence ignored",
                          frozen = "gamma-trim cut frozen at the earlier table's")

#' Integer codes for importer / exporter / good, shared by the tables of one run (D: an environment of levels).
tail_enc <- function(D, k, v) {
  v <- as.character(v); lv <- get0(k, envir = D, inherits = FALSE, ifnotfound = character(0))
  new <- setdiff(unique(v), lv)
  if (length(new)) { lv <- c(lv, new); assign(k, lv, envir = D) }
  match(v, lv)
}

#' A Stage-2b table: only `cols`, keys as the run's integer codes, trim_reason present.
tail_read <- function(p, D, cols) {
  x <- readRDS(p); setDT(x)
  drop <- setdiff(names(x), cols); if (length(drop)) x[, (drop) := NULL]
  for (k in .tc_key()) set(x, j = k, value = tail_enc(D, k, x[[k]]))
  if (!"trim_reason" %in% names(x)) x[, trim_reason := NA_character_]
  invisible(gc(FALSE))
  x
}

#' Lookup membership from the columns under a rule ("current" is refresh_gv_lookup()'s filter; `cut` is
#' the frozen rule's gamma range).
tail_mem <- function(tier, conv, gamma, trim, rule, cut = NULL) {
  est <- is_estimated_row(tier, conv) & is.finite(gamma) & gamma > 0
  cv <- conv %in% 0L
  switch(rule,
         current = est & cv & is.na(trim),
         no_trim = est & cv,
         no_trim_conv = est,
         frozen = est & cv & (is.na(trim) | trim %in% c("gamma_lo", "gamma_hi")) & gamma >= cut[1L] & gamma <= cut[2L],
         stop("unknown rule ", rule))
}
tail_member <- function(x, rule, cut = NULL) tail_mem(x$tier, x$convergence, x$gamma, x$trim_reason, rule, cut)

#' The rule's lookup from a table (refresh_gv_lookup()'s rows, on the coded keys).
tail_lookup <- function(x) x[tail_member(x, "current"), .(importer, exporter, good, gamma)]

#' The gamma-trim cut the pass took (estimate_all_fixed_sigma(): quantiles over the directly estimated
#' rows, `pct` per tail), whether it reproduces the table's gamma_lo / gamma_hi flags, the published range.
tail_cut <- function(x, pct = 0.005) {
  ok <- !is.na(x$sigma) & !is.na(x$gamma) & !(x$trim_reason %in% "na_sigma_or_gamma")
  src <- ok & (is.na(x$tier) | is_estimated_row(x$tier, x$convergence))
  if (sum(src) < 100L) src <- ok
  q <- unname(stats::quantile(x$gamma[src], c(pct, 1 - pct), na.rm = TRUE))
  chk <- ok & !(x$trim_reason %in% c("sigma_lo", "sigma_hi"))
  bad <- sum(chk & ((x$gamma > q[2L]) != (x$trim_reason %in% "gamma_hi"))) + sum(chk & ((x$gamma < q[1L]) != (x$trim_reason %in% "gamma_lo")))
  pub <- tail_member(x, "current")
  list(cut = q, reproduces = bad == 0L, mismatched = as.integer(bad), observed = if (any(pub)) range(x$gamma[pub]) else c(NA_real_, NA_real_))
}

#' Why a lookup row is out of the lookup in a table (the first failing condition), from its columns there.
tail_reason <- function(tier, conv, gamma, trim) {
  absent <- is.na(tier) & is.na(gamma) & is.na(conv)
  fcase(absent, "row absent",
        !is_estimated_row(tier, conv), "not directly estimated",
        !(conv %in% 0L), "not converged",
        trim %in% c("gamma_lo", "gamma_hi"), "gamma trim",
        !is.na(trim), "other trim",
        !(is.finite(gamma) & gamma > 0), "gamma not positive",
        default = "unexplained")
}

tail_keys <- function(x, flag) { k <- unique(x[, .tc_key(), with = FALSE]); set(k, j = flag, value = TRUE); k }

#' Keys in exactly one of two key tables, with in_a / in_b.
tail_symdiff <- function(a, b) {
  m <- merge(tail_keys(a, "in_a"), tail_keys(b, "in_b"), by = .tc_key(), all = TRUE)
  m[is.na(in_a), in_a := FALSE]; m[is.na(in_b), in_b := FALSE]
  m[in_a != in_b]
}

.tq <- function(v, p) if (length(v)) unname(stats::quantile(v, p, na.rm = TRUE)) else NA_real_

#' The optimizer-fallback records of the last two refreshes (optional): each refresh's records are rotated to
#' _pass<k> (rotate_pass_records()); the highest k is the last refresh and k - 1 the one before -- checked:
#' each pass's trim record must hold exactly the trimmed rows of its table.
tail_fallbacks <- function(dir, base, D, trB, trC, S) {
  f <- list.files(dir, pattern = "_stage2_(fallbacks|trimmed)_pass[0-9]+\\.csv$")
  f <- f[startsWith(f, paste0(base, "_stage2_"))]
  if (!length(f)) return(list(available = FALSE, note = "no pass records in the folder"))
  P <- max(as.integer(sub(".*_pass([0-9]+)\\.csv$", "\\1", f)))
  rd <- function(kind, k, cols) {
    p <- file.path(dir, sprintf("%s_stage2_%s_pass%d.csv", base, kind, k))
    if (!file.exists(p)) return(NULL)
    have <- names(fread(p, nrows = 0L)); cols <- intersect(cols, have)
    x <- fread(p, select = cols, colClasses = list(character = intersect(cols, c(.tc_key(), "chosen"))))
    for (kk in intersect(.tc_key(), cols)) set(x, j = kk, value = tail_enc(D, kk, x[[kk]]))
    x
  }
  same <- function(rec, tr) { tr <- unique(tr); if (is.null(rec)) return(nrow(tr) == 0L); rec <- unique(rec[, .tc_key(), with = FALSE])
    nrow(rec) == nrow(tr) && nrow(fsetdiff(rec, tr)) == 0L }
  have_Q <- file.exists(file.path(dir, sprintf("%s_stage2_%s_pass%d.csv", base, c("trimmed", "fallbacks"), P - 1L)))
  if (!any(have_Q)) return(list(available = FALSE, note = sprintf("pass record %d is in the folder, %d is not", P, P - 1L)))
  map_ok <- same(rd("trimmed", P, .tc_key()), trC) && same(rd("trimmed", P - 1L, .tc_key()), trB)
  cells <- function(x) if (is.null(x)) data.table(importer = integer(0), good = integer(0), chosen = character(0)) else unique(x, by = c("importer", "good"))
  fP <- cells(rd("fallbacks", P, c("importer", "good", "chosen"))); fQ <- cells(rd("fallbacks", P - 1L, c("importer", "good", "chosen")))
  m <- merge(fQ, fP, by = c("importer", "good"), all = TRUE, suffixes = c(".q", ".p"))
  one <- m[is.na(chosen.q) != is.na(chosen.p)]; diff_ch <- m[!is.na(chosen.q) & !is.na(chosen.p) & chosen.q != chosen.p]
  sx <- S[rbind(one[, .(importer, good)], diff_ch[, .(importer, good)]), on = c("importer", "good"), nomatch = 0L]
  n_mov <- sum(S$mover)
  list(available = TRUE, pass_last = P, mapping_ok = map_ok, cells_prev = nrow(fQ), cells_last = nrow(fP),
       cells_in_one = nrow(one), cells_chose_differently = nrow(diff_ch), rows = nrow(sx), movers = sum(sx$mover),
       share_of_movers = if (n_mov) sum(sx$mover) / n_mov else NA_real_, rate = if (nrow(sx)) mean(sx$mover) else NA_real_,
       rate_all = if (nrow(S)) n_mov / nrow(S) else NA_real_)
}

#' One run folder.
tail_run <- function(dir, label = basename(dir), verbose = TRUE, pct = 0.005) {
  t0 <- Sys.time(); thr <- .tc_thr(); small <- .tc_small(); key <- .tc_key()
  say <- function(...) if (verbose) cat(sprintf(...), "\n", sep = "")
  lp <- list.files(dir, pattern = "_gamma_v_refresh\\.csv$", full.names = TRUE)
  if (length(lp) != 1L) stop(sprintf("expected one *_gamma_v_refresh.csv in %s, found %d", dir, length(lp)), call. = FALSE)
  base <- sub("_gamma_v_refresh\\.csv$", "", basename(lp))
  lg <- fread(lp); setorderv(lg, "refresh"); K <- nrow(lg)
  if (K < 2L || !identical(as.integer(lg$refresh), seq_len(K))) stop("the refresh log does not hold refreshes 1..K with K >= 2", call. = FALSE)
  damp <- if ("damp" %in% names(lg)) as.numeric(lg$damp) else rep(1, K); damp[is.na(damp)] <- 1
  stk <- if ("sticky" %in% names(lg)) as.logical(lg$sticky) else rep(FALSE, K); stk[is.na(stk)] <- FALSE
  mod <- which(damp < 1 | stk)
  s <- if (length(mod)) max(1L, mod[1L] - 1L) else K - 1L
  s <- min(s, K - 1L)
  pre <- function(r) file.path(dir, sprintf("%s_fixed_sigma_prerefresh%d.rds", base, r))
  fin <- file.path(dir, paste0(base, "_fixed_sigma_level.rds")); if (!file.exists(fin)) fin <- file.path(dir, paste0(base, "_fixed_sigma.rds"))   # patch 0181: the passes' own table
  need <- c(pre(seq.int(s, K)), fin); miss <- need[!file.exists(need)]
  if (length(miss)) stop("missing: ", paste(basename(miss), collapse = ", "), call. = FALSE)
  D <- new.env()
  base_cols <- c(key, "tier", "convergence", "gamma", "trim_reason", "sigma", "opt_tariff")

  # ---- 1. the final table; reference destinations (V1 / V2 of each exporter and good, by total_trade)
  C <- tail_read(fin, D, c(base_cols, "total_trade", "avg_trade", "gamma_se")); say("  [%s] read the final table", label)
  wcol <- if ("total_trade" %in% names(C)) "total_trade" else "avg_trade"
  tt <- unique(C[is.finite(get(wcol)) & get(wcol) > 0, .(importer, exporter, good, w = get(wcol))], by = key)
  setorderv(tt, c("exporter", "good", "w"), c(1L, 1L, -1L))
  tt[, rk := rowid(exporter, good)]
  top <- merge(tt[rk == 1L, .(exporter, good, V1 = importer)], tt[rk == 2L, .(exporter, good, V2 = importer)], by = c("exporter", "good"), all.x = TRUE)
  rm(tt)
  E <- unique(C[tier %in% c(0L, 1L), .(importer, exporter, good, tier)], by = key)     # rows with an export moment (Tier 1; the reference, tier 0)
  E[top, on = c("exporter", "good"), `:=`(V1 = i.V1, V2 = i.V2)]
  E[, Vimp := fifelse(importer == V1, V2, V1)]
  E[, vin := FALSE]; E[C, on = .(Vimp = importer, exporter = exporter, good = good), vin := TRUE]
  v_cover <- mean(E$vin)

  # ---- 2. the lookups refreshes K-1 and K ran with (damping and stickiness replayed), the tables before them
  Z <- NULL; ZA <- NULL; ZB <- NULL; A <- NULL; B <- NULL; fp <- list()
  for (r in seq.int(s, K)) {
    x <- tail_read(pre(r), D, base_cols); L <- tail_lookup(x)
    Z <- if (r == s) L else refresh_sticky_lookup(Z, refresh_damp_lookup(Z, L, damp[r]), stk[r])
    if (r >= K - 1L) {
      lm <- if ("lookup_ln_mean" %in% names(lg)) as.numeric(lg$lookup_ln_mean[r]) else NA_real_
      zm <- mean(log(Z$gamma))
      fp[[length(fp) + 1L]] <- list(refresh = r, rows = nrow(Z), log_rows = as.integer(lg$usable_rows[r]), rows_match = identical(nrow(Z), as.integer(lg$usable_rows[r])),
                                    ln_mean = zm, log_ln_mean = lm, ln_mean_match = if (is.finite(lm)) abs(zm - lm) <= 1e-10 * max(1, abs(lm)) else NA)
      if (r == K - 1L) { ZA <- Z; A <- x } else { ZB <- Z; B <- x }
    }
    rm(x, L); invisible(gc(FALSE))
    say("  [%s] read the table before refresh %d", label, r)
  }

  # ---- 3. the last refresh's step: refresh_step(), checked against the log; the step rows
  st <- refresh_step(B, C); invisible(gc(FALSE))
  step_ok <- isTRUE(st$rows == as.integer(lg$rows[K])) && isTRUE(abs(st$share_rows_gt_1pct - as.numeric(lg$share_rows_gt_1pct[K])) <= 1e-9)
  pick <- function(x) x[tail_member(x, "current"), c(key, "gamma"), with = FALSE]
  S <- merge(pick(B), pick(C), by = key, suffixes = c(".b", ".c"))
  S[, d := log(gamma.c) - log(gamma.b)]
  S[, mover := abs(d) > thr]
  if (nrow(S) != st$rows) stop("internal: the step rows differ from refresh_step()'s", call. = FALSE)
  n_mov <- sum(S$mover)
  trB <- B[!is.na(trim_reason), key, with = FALSE]; trC <- C[!is.na(trim_reason), key, with = FALSE]   # for the pass-record check

  # ---- 4. what changed among the inputs between refreshes K-1 and K
  E[ZA, on = .(Vimp = importer, exporter = exporter, good = good), gA := i.gamma]
  E[ZB, on = .(Vimp = importer, exporter = exporter, good = good), gB := i.gamma]
  E[, flip := xor(is.na(gA), is.na(gB))]
  E[, din := fifelse(!is.na(gA) & !is.na(gB), log(gB) - log(gA), 0)]
  cellE <- E[, .(cell_flip = any(flip), cell_maxd = max(abs(din))), by = .(importer, good)]
  S[E, on = key, `:=`(own_flip = i.flip, own_d = i.din, has_exp = TRUE)]
  S[is.na(has_exp), `:=`(own_flip = FALSE, own_d = 0, has_exp = FALSE)]
  S[cellE, on = c("importer", "good"), `:=`(cell_flip = i.cell_flip, cell_maxd = i.cell_maxd)]
  S[is.na(cell_flip), `:=`(cell_flip = FALSE, cell_maxd = 0)]
  S[, cls := fcase(own_flip, 1L, cell_flip, 2L, abs(own_d) > thr, 3L, cell_maxd > thr, 4L, cell_maxd > small, 5L, default = 6L)]
  cls <- S[, .(rows = .N, movers = sum(mover)), keyby = cls][data.table(cls = 1:6), on = "cls"]
  cls[is.na(rows), `:=`(rows = 0L, movers = 0L)]
  cls[, `:=`(label = .tc_class_labels()[cls], share_of_movers = if (n_mov) movers / n_mov else NA_real_, mover_rate = fifelse(rows > 0L, movers / rows, NA_real_))]
  inputs <- list(export_rows = nrow(E), rows_both = sum(!is.na(E$gA) & !is.na(E$gB)),
                 share_moved = { v <- E[!is.na(gA) & !is.na(gB), abs(din)]; if (length(v)) mean(v > thr) else NA_real_ },
                 rows_switched = sum(E$flip))
  rm(cellE); E[, c("gA", "gB", "din") := NULL]; invisible(gc(FALSE))

  # ---- 5. the switches the two lookups have, why; and what other rules would give between the two tables
  cutA <- tail_cut(A, pct); cutB <- tail_cut(B, pct); cutC <- tail_cut(C, pct)
  frozen <- if (isTRUE(cutA$reproduces)) cutA$cut else cutA$observed
  nearB <- { m <- tail_member(B, "no_trim"); g <- B$gamma[m]; c(low = sum(abs(log(g) - log(cutB$cut[1L])) <= thr), high = sum(abs(log(g) - log(cutB$cut[2L])) <= thr)) }
  ab_cols <- c("tier", "convergence", "gamma", "trim_reason")
  AB <- merge(A[, c(key, ab_cols), with = FALSE], B[, c(key, ab_cols), with = FALSE], by = key, all = TRUE, suffixes = c(".a", ".b"))
  rm(A); invisible(gc(FALSE))
  mem_ab <- function(side, rule) tail_mem(AB[[paste0("tier.", side)]], AB[[paste0("convergence.", side)]], AB[[paste0("gamma.", side)]], AB[[paste0("trim_reason.", side)]], rule, frozen)
  expo <- function(fk) {
    if (!nrow(fk)) return(list(switches = 0L, rows = 0L, movers = 0L))
    e <- E[fk[, key, with = FALSE], on = .(Vimp = importer, exporter = exporter, good = good), nomatch = 0L]
    cells <- unique(e[, .(importer, good)])
    sx <- S[cells, on = c("importer", "good"), nomatch = 0L]
    list(switches = nrow(fk), rows = nrow(sx), movers = sum(sx$mover))
  }
  cf <- list()
  for (rl in names(.tc_rules())) {
    sw <- mem_ab("a", rl) != mem_ab("b", rl)
    cf[[rl]] <- c(list(rule = rl, label = .tc_rules()[[rl]]), expo(AB[sw, key, with = FALSE]))
  }
  FL <- tail_symdiff(ZA, ZB)                                             # the lookups' own switches (sticky: entries only)
  FL[AB, on = key, `:=`(tier.a = i.tier.a, convergence.a = i.convergence.a, gamma.a = i.gamma.a, trim_reason.a = i.trim_reason.a,
                         tier.b = i.tier.b, convergence.b = i.convergence.b, gamma.b = i.gamma.b, trim_reason.b = i.trim_reason.b)]
  rs <- rbind(FL[in_a == TRUE, .(dir = "left", reason = tail_reason(tier.b, convergence.b, gamma.b, trim_reason.b))],
              FL[in_b == TRUE, .(dir = "entered", reason = tail_reason(tier.a, convergence.a, gamma.a, trim_reason.a))])
  reasons <- if (nrow(rs)) rs[, .N, by = .(dir, reason)][order(-N)] else data.table(dir = character(0), reason = character(0), N = integer(0))
  ex_actual <- expo(FL)
  FL <- FL[, c(key, "in_a", "in_b"), with = FALSE]
  rm(AB, rs); invisible(gc(FALSE))
  consistency <- identical(as.integer(ex_actual$movers), as.integer(sum(cls$movers[1:2])))

  # ---- 6. after the last refresh: switch-backs, the next refresh's switches, the fixed-point distance
  LC <- tail_lookup(C)
  TG <- if (isTRUE(stk[K])) refresh_sticky_lookup(ZB, LC, TRUE) else LC     # what the next refresh would run with (undamped)
  TG <- TG[, c(key, "gamma"), with = FALSE]
  if (nrow(FL)) { FL[tail_keys(TG, "inT"), on = key, inT := i.inT]; FL[is.na(inT), inT := FALSE]; back <- mean(FL$inT == FL$in_a) } else back <- NA_real_
  ZL <- merge(ZB[, c(key, "gamma"), with = FALSE][, inZ := TRUE], TG[, inT := TRUE], by = key, all = TRUE, suffixes = c(".z", ".t"))
  both <- !is.na(ZL$inZ) & !is.na(ZL$inT)
  dres <- abs(log(ZL$gamma.t[both]) - log(ZL$gamma.z[both]))
  n_next <- sum(!both)
  fixed <- list(rows_both = sum(both), share_moved = if (length(dres)) mean(dres > thr) else NA_real_, p50 = .tq(dres, 0.5), p90 = .tq(dres, 0.9),
                switches = n_next, switch_share = n_next / max(1L, nrow(ZL)))
  rm(ZL, dres, LC, TG, ZA, ZB, Z, B); invisible(gc(FALSE))

  # ---- 7. who the movers are
  S[top, on = c("exporter", "good"), `:=`(V1 = i.V1, V2 = i.V2)]
  S[, mutual := has_exp & ((!is.na(V1) & importer == V1) | (!is.na(V2) & importer == V2))]
  G <- S[has_exp & !cell_flip & abs(own_d) > small]
  ratio <- if (nrow(G)) G$d / G$own_d else numeric(0)
  if ("gamma_se" %in% names(C)) S[C, on = key, `:=`(tier = i.tier, gse = i.gamma_se)] else S[C, on = key, `:=`(tier = i.tier, gse = NA_real_)]
  rse <- function(m) { v <- S[tier == 1L & mover == m & is.finite(gse) & gse > 0, gse / gamma.c]; if (length(v)) median(v) else NA_real_ }
  movers_by_tier <- S[mover == TRUE, .N, keyby = tier]
  fb <- tryCatch(tail_fallbacks(dir, base, D, trB, trC, S), error = function(e) list(available = FALSE, note = paste("not read:", conditionMessage(e))))

  out <- list(
    meta = list(label = label, run = without_home(normalizePath(dir, winslash = "/", mustWork = FALSE)), base = base, refreshes = K,
                damped = any(damp < 1), damp = damp, sticky = any(stk), sticky_at = stk, replay_from = s, trim_pct = pct,
                until = if ("until" %in% names(lg)) as.numeric(lg$until[K]) else NA_real_,
                rule_met = if ("rule_met" %in% names(lg)) isTRUE(as.logical(lg$rule_met[K])) else NA,
                carried_last = if ("carried_rows" %in% names(lg)) as.integer(lg$carried_rows[K]) else NA_integer_, seconds = NA_real_),
    checks = list(lookups = fp, step_reproduces = step_ok, v_in_table = v_cover, switches_consistent = consistency,
                  cut_reproduces = c(A = cutA$reproduces, B = cutB$reproduces, C = cutC$reproduces)),
    step = list(refresh = K, rows = nrow(S), movers = n_mov, share = if (nrow(S)) n_mov / nrow(S) else NA_real_,
                log_share = as.numeric(lg$share_rows_gt_1pct[K]), log_share_cells = as.numeric(lg$share_cells_tariff_gt_1pct[K]),
                movers_by_tier = setNames(as.list(movers_by_tier$N), as.character(movers_by_tier$tier))),
    inputs = inputs,
    classes = cls,
    switches = c(list(n = nrow(FL), entered = sum(FL$in_b), left = sum(FL$in_a), reasons = reasons, back_after_last = back, next_refresh = n_next),
                 ex_actual[c("rows", "movers")]),
    rules = cf,
    cuts = list(A = cutA, B = cutB, C = cutC, frozen = frozen, near_B = nearB),
    fixed_point = fixed,
    fallbacks = fb,
    movers = list(mutual_share_movers = { v <- S[has_exp & mover == TRUE, mutual]; if (length(v)) mean(v) else NA_real_ },
                  mutual_share_rows = { v <- S[has_exp == TRUE, mutual]; if (length(v)) mean(v) else NA_real_ },
                  gain_n = length(ratio), gain_median_abs = if (length(ratio)) median(abs(ratio)) else NA_real_,
                  gain_share_gt1 = if (length(ratio)) mean(abs(ratio) > 1) else NA_real_, gain_share_negative = if (length(ratio)) mean(ratio < 0) else NA_real_,
                  rse_tier1_movers = rse(TRUE), rse_tier1_others = rse(FALSE)))
  out$reading <- tail_reading(cls, n_mov)
  out$meta$seconds <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
  rm(S, E, C, top, G); invisible(gc(FALSE))
  out
}

#' The reading from the class table (rule in the header).
tail_reading <- function(cls, n_mov) {
  sh <- function(i) sum(cls$movers[cls$cls %in% i]) / max(1L, n_mov)
  if (!n_mov) "NO MOVERS" else if (sh(1:2) >= 0.5) "SWITCHES" else if (sh(3:4) >= 0.5) "SMOOTH" else if (sh(5:6) >= 0.5) "AMPLIFIED" else "MIXED"
}

# ---------------------------------------------------------------------------
#  Output
# ---------------------------------------------------------------------------
.tfmt <- function(x, f) { if (is.null(x) || !length(x)) return("--"); vapply(as.numeric(x), function(v) if (is.na(v)) "--" else f(v), "") }
.tn <- function(x) .tfmt(x, function(v) format(round(v), big.mark = ",", scientific = FALSE, trim = TRUE))
.tp <- function(x, d = 1) .tfmt(x, function(v) sprintf(paste0("%.", d, "f%%"), 100 * v))
.tg <- function(x, d = 3) .tfmt(x, function(v) sprintf(paste0("%.", d, "g"), v))
.tt <- function(x) if (is.null(x) || !length(x) || is.na(x[1L])) "n/a" else if (isTRUE(x[1L])) "TRUE" else "FALSE"

tail_mode <- function(m) {
  parts <- c(if (isTRUE(m$damped)) sprintf("damped from refresh %d (weight %s)", which(m$damp < 1)[1L], format(min(m$damp))),
             if (isTRUE(m$sticky)) sprintf("sticky from refresh %d", which(m$sticky_at)[1L]))
  if (length(parts)) paste(parts, collapse = ", ") else "undamped"
}

tail_fb_line <- function(fb, K) {
  if (is.null(fb) || !isTRUE(fb$available)) return(sprintf("  optimizer fallback: %s", if (is.null(fb$note)) "--" else fb$note))
  sprintf("  optimizer fallback (pass records %d and %d; matched to the tables by their trim records: %s): %s cells fell back in refresh %d, %s in refresh %d; %s in only one of them, %s chose differently; those cells hold %s step rows and %s movers (%s of movers; rate %s, all rows %s)",
          fb$pass_last - 1L, fb$pass_last, .tt(fb$mapping_ok), .tn(fb$cells_prev), K - 1L, .tn(fb$cells_last), K, .tn(fb$cells_in_one), .tn(fb$cells_chose_differently),
          .tn(fb$rows), .tn(fb$movers), .tp(fb$share_of_movers), .tp(fb$rate, 2), .tp(fb$rate_all, 2))
}

tail_summary <- function(o) {
  m <- o$meta; K <- m$refreshes; ck <- o$checks
  fpl <- vapply(ck$lookups, function(f) sprintf("refresh %d %s rows %s, ln-mean %s", f$refresh, .tn(f$rows), .tt(f$rows_match), .tt(f$ln_mean_match)), "")
  rs <- o$switches$reasons
  rtxt <- if (nrow(rs)) paste(sprintf("%s %s (%s)", rs$dir, .tn(rs$N), rs$reason), collapse = "; ") else "none"
  cl <- o$classes
  ctab <- sprintf("    %-42s %12s %9s %7s %7s", cl$label, .tn(cl$rows), .tn(cl$movers), .tp(cl$share_of_movers), .tp(cl$mover_rate))
  rtab <- vapply(o$rules, function(r) sprintf("%s %s switches reaching %s rows (%s movers)", r$label, .tn(r$switches), .tn(r$rows), .tn(r$movers)), "")
  cA <- o$cuts$A; cB <- o$cuts$B; cC <- o$cuts$C
  mv <- o$movers; fx <- o$fixed_point; st <- o$step
  c(sprintf("== %s: %d refreshes, %s; lookups rebuilt from refresh %d ==", m$label, K, tail_mode(m), m$replay_from),
    sprintf("  checks: lookups = the run's (%s); refresh %d's logged step reproduces: %s; V row in the table for %s of export rows; cut reproduces (before %d / before %d / final): %s/%s/%s",
            paste(fpl, collapse = "; "), K, .tt(ck$step_reproduces), .tp(ck$v_in_table), K - 1L, K, .tt(ck$cut_reproduces[["A"]]), .tt(ck$cut_reproduces[["B"]]), .tt(ck$cut_reproduces[["C"]])),
    sprintf("  refresh %d: %s rows, %s moved > 1%% (%s; log %s; cells in the log %s); movers by tier: %s%s", K, .tn(st$rows), .tn(st$movers), .tp(st$share, 2), .tp(st$log_share, 2), .tp(st$log_share_cells, 2),
            if (length(st$movers_by_tier)) paste(sprintf("%s %s", names(st$movers_by_tier), .tn(unlist(st$movers_by_tier))), collapse = ", ") else "--",
            if (isTRUE(m$sticky)) sprintf("; the lookup kept %s rows from the one before", .tn(m$carried_last)) else ""),
    sprintf("  inputs between refreshes %d and %d: %s export rows; %s in the lookup both times, %s of them moved > 1%%; %s rows' input switched",
            K - 1L, K, .tn(o$inputs$export_rows), .tn(o$inputs$rows_both), .tp(o$inputs$share_moved), .tn(o$inputs$rows_switched)),
    sprintf("  switches: %s lookup rows (%s entered, %s left): %s; %s switch back in the final table; the next refresh would see %s",
            .tn(o$switches$n), .tn(o$switches$entered), .tn(o$switches$left), rtxt, .tp(o$switches$back_after_last), .tn(o$switches$next_refresh)),
    sprintf("  movers by what changed among their cell's inputs (switches reach %s rows, %s movers; consistent: %s):", .tn(o$switches$rows), .tn(o$switches$movers), .tt(ck$switches_consistent)),
    sprintf("    %-42s %12s %9s %7s %7s", "", "rows", "movers", "share", "rate"),
    ctab,
    sprintf("  the same two tables under lookup rules: %s", paste(rtab, collapse = " | ")),
    sprintf("  gamma-trim cut (%s/tail): low %s / %s / %s, high %s / %s / %s; rows within 1%% of the cut before refresh %d: low %s, high %s",
            .tp(m$trim_pct, 1), .tg(cA$cut[1], 4), .tg(cB$cut[1], 4), .tg(cC$cut[1], 4), .tg(cA$cut[2], 4), .tg(cB$cut[2], 4), .tg(cC$cut[2], 4), K,
            .tn(o$cuts$near_B[["low"]]), .tn(o$cuts$near_B[["high"]])),
    sprintf("  fixed-point distance (refresh %d's lookup vs the one its table gives): %s of %s rows moved > 1%% (p50 %s, p90 %s), %s switched (%s)",
            K, .tp(fx$share_moved, 2), .tn(fx$rows_both), .tg(fx$p50), .tg(fx$p90), .tn(fx$switches), .tp(fx$switch_share, 2)),
    sprintf("  movers: %s in mutual reference pairs (rows: %s); smooth channel (%s rows): median |row move / input move| %s, %s above 1, %s against the input; Tier-1 relative SE: movers %s, others %s",
            .tp(mv$mutual_share_movers), .tp(mv$mutual_share_rows), .tn(mv$gain_n), .tg(mv$gain_median_abs), .tp(mv$gain_share_gt1), .tp(mv$gain_share_negative),
            .tg(mv$rse_tier1_movers), .tg(mv$rse_tier1_others)),
    tail_fb_line(o$fallbacks, K),
    sprintf("  reading: %s  (%.0f s)", o$reading, m$seconds))
}

tail_md <- function(res, rev = NA_character_, ts = "") {
  sh <- function(o, i) { n <- o$step$movers; if (!n) NA_real_ else sum(o$classes$movers[o$classes$cls %in% i]) / n }
  out <- c("# What drives the rows the last gamma_V refreshes still move? (patch 0172)", "",
           sprintf("Repo rev %s, %s. Script header: `analysis/refresh_tail_census.R`. Each row's Eq. (11) export moment takes gamma_V from the lookup built from the table before the refresh -- the gamma of the same exporter and good at its largest other destination, where that row is directly estimated, converged and inside the 0.5%% gamma trim, the Stage-2a regional median where it is not -- so an input changes either smoothly or by a switch (the row entering or leaving the lookup).", rev, ts), "",
           "Reading per run (fixed before the numbers; a description, nothing is decided by it): SWITCHES if at least half of the last refresh's movers sit in cells where an input switched in or out of the lookup; SMOOTH otherwise if at least half sit in cells where an input moved smoothly by more than 1%; AMPLIFIED otherwise if at least half sit in cells whose inputs all moved by at most 1%; MIXED otherwise.", "",
           "## Summary", "",
           "| run | refreshes | last refresh: rows moved > 1% | movers in switch-hit cells | smooth | quiet | lookup switches (next refresh) | fixed-point distance: rows > 1% / switched | reading |",
           "|---|---|---|---|---|---|---|---|---|")
  for (o in res) {
    if (!is.null(o$error)) { out <- c(out, sprintf("| %s | not read: %s | | | | | | | |", o$label, o$error)); next }
    out <- c(out, sprintf("| %s | %d (%s) | %s of %s | %s | %s | %s | %s (%s) | %s / %s | %s |", o$meta$label, o$meta$refreshes, tail_mode(o$meta),
                          .tp(o$step$share, 2), .tn(o$step$rows), .tp(sh(o, 1:2)), .tp(sh(o, 3:4)), .tp(sh(o, 5:6)),
                          .tn(o$switches$n), .tn(o$switches$next_refresh), .tp(o$fixed_point$share_moved, 2), .tn(o$fixed_point$switches), o$reading))
  }
  out <- c(out, "", "Movers in switch-hit cells: own input switched, or another input in the cell did. Smooth: no switch in the cell and an input moved by more than 1%. Quiet: every input in the cell moved by at most 1%. Fixed-point distance: the lookup the last refresh ran with against the one its own table gives -- for an undamped, unsticky run the last step itself; for a damped run what an undamped next refresh would still change.")
  for (o in res) {
    if (!is.null(o$error)) next
    out <- c(out, "", sprintf("## %s", o$meta$label), "", "```", tail_summary(o), "```")
  }
  out
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  md <- get_arg("--md", "docs/results/refresh_tail_census.md"); js <- get_arg("--json", "results/refresh_tail_census.json")
  sfile <- get_arg("--summary"); pct <- as.numeric(get_arg("--trim-pct", "0.005"))   # the runs' tail_trim_pct (R/build_config.R)
  flags <- which(args %in% c("--md", "--json", "--summary", "--trim-pct")); drop <- c(flags, flags + 1L)
  runs <- if (length(drop)) args[-drop] else args
  if (!length(runs)) stop("give one or more run folders (each holding a *_gamma_v_refresh.csv)")
  for (f in c("R/utils_general.R", "R/iteration_helpers.R")) {
    if (!file.exists(f)) stop("run from the repo root (", f, " not found)", call. = FALSE)
    sys.source(f, envir = globalenv())
  }
  lab <- function(d) { p <- strsplit(normalizePath(d, winslash = "/", mustWork = FALSE), "/", fixed = TRUE)[[1]]; paste(tail(p, 2L), collapse = "/") }
  res <- list(); txt <- character(0)
  if (!is.null(sfile) && file.exists(sfile)) file.remove(sfile)
  for (d in runs) {
    l <- lab(d); cat(sprintf("--- %s ---\n", l))
    o <- tryCatch(tail_run(d, l, pct = pct), error = function(e) list(label = l, error = conditionMessage(e)))
    s <- if (!is.null(o$error)) sprintf("== %s: NOT READ -- %s ==", l, o$error) else tail_summary(o)
    cat(s, sep = "\n"); txt <- c(txt, s, "")
    if (!is.null(sfile)) writeLines(txt, sfile)          # after every run: a later failure keeps the runs before it
    res[[length(res) + 1L]] <- o
    invisible(gc(FALSE))
  }
  rev <- tryCatch(system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  ts <- format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z")
  dir.create(dirname(js), recursive = TRUE, showWarnings = FALSE); dir.create(dirname(md), recursive = TRUE, showWarnings = FALSE)
  writeLines(enc2utf8(tail_md(res, rev, ts)), md, useBytes = TRUE)
  write_json(list(rev = rev, timestamp = ts, runs = res), js, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  cat(sprintf("\nwritten: %s and %s\n", md, js))
  if (all(vapply(res, function(o) !is.null(o$error), TRUE))) quit(status = 1L)
}
