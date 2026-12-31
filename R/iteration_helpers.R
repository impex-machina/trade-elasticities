#' R/iteration_helpers.R
#'
#' Iteration and starting-value helpers: seed two-step passes from prior
#' results and initialise country-level fits from regional estimates.
#' Extracted from feen94_het_baci.R (lines 1521-1608) at refactor step 3;
#' content identical to the original, only sectioned.
#'
#' Exported functions:
#'   update_defaults_from_results(cfg, results, pass)       — update starting values from a prior pass
#'   init_from_regional(cfg, regional_results, custom_map)  — seed country fits from regional results
#'
#' Depends on: none

# ===========================================================================
#  ITERATION AND STARTING VALUE HELPERS
# ===========================================================================

#' Update defaults from completed results for iterative refinement.
#'
#' NOTE: currently unused by run_estimation.R (three-stage pipeline uses
#' explicit Stage 1 -> Stage 2a -> Stage 2b handoff with its own default
#' updates). Retained for interactive use / iterative robustness checks.
update_defaults_from_results <- function(cfg, results, pass = 1L) {
  ms <- median(results$sigma, na.rm = TRUE)
  mg <- median(results$gamma, na.rm = TRUE)
  cfg$sigma_start <- ms; cfg$gamma_start <- mg
  cfg$sigma_V_default <- ms; cfg$gamma_V_default <- mg
  cat(sprintf("  Defaults updated from pass %d: sigma=%.3f, gamma=%.3f\n", pass, ms, mg))
  cfg
}


#' Stage-2b good-level priors and reference-destination gamma_V from the
#' Stage-2a table (patch 0077 fresh-eyes audit #4, delivered as patch 0079).
#'
#' Through v0.8.2 the runner took `median(log(gamma))` by good and
#' `median(gamma)` by (region, good) over EVERY Stage-2a row with a positive
#' gamma -- including the Tier-3 rows Stage 2a itself imputed at the Stage-1
#' good-level prior (convergence -1) and the all-Tier-3 early-return
#' reference rows -- so the country prior partly echoed the Stage-1 prior
#' back through Stage 2a. `rows = "estimated"` restricts both medians to
#' directly estimated Stage-2a rows (`is_estimated_row()`, the patch-0066
#' predicate the trim and opt_tariff already use); `rows = "all"` reproduces
#' the runner's rule through v0.8.2 bit for bit. Starting values
#' (init_from_regional) are not touched by this rule.
#'
#' @param regional_clean Stage-2a rows with !is.na(sigma), !is.na(gamma), gamma > 0.
#' @param rows "all" (<= v0.8.2) or "estimated".
#' @return list(country_priors = (good, ln_gamma_prior),
#'              gam_V_regional = (region, good, gamma), n_rows_used, n_rows_all).
stage2b_priors_from_regional <- function(regional_clean, rows = c("all", "estimated")) {
  rows <- match.arg(rows)
  src <- if (rows == "estimated") {
    if (!all(c("tier", "convergence") %in% names(regional_clean)))
      stop("stage2b_priors_from_regional(rows = 'estimated') needs tier and convergence columns")
    regional_clean[is_estimated_row(tier, convergence)]
  } else regional_clean
  list(
    country_priors = src[, .(ln_gamma_prior = median(log(gamma), na.rm = TRUE)), by = good],
    gam_V_regional = src[, .(gamma = median(gamma, na.rm = TRUE)), by = .(region = importer, good)],
    n_rows_used = nrow(src), n_rows_all = nrow(regional_clean), rows = rows)
}


#' Stage-2 sigma-edge rule (patch 0086).
#'
#' A Stage-1 cell whose published sigma is a box edge (sigma_capped: the Step-2
#' clamp, the sigma edge of the boundary box, or the corner of the omega-cap
#' edge) has no sigma estimate. Under rule "fallback" such cells leave the
#' clean set, so Stage 2 gives them the fallback sigma like any cell without
#' an estimate, sigma_robust is FALSE on them, they carry no sigma_V, and
#' their omega is out of the priors. "publish" (every release through v0.8.3)
#' keeps them with sigma = cap. "fallback" is the v0.9.0 default (patch 0087).
#' @return the (possibly filtered) table with attribute n_edge_dropped.
apply_sigma_edge_rule <- function(sigma_clean, rule = c("fallback", "publish")) {
  rule <- match.arg(rule)
  if (rule == "publish" || !"sigma_capped" %in% names(sigma_clean)) {
    data.table::setattr(sigma_clean, "n_edge_dropped", 0L); return(sigma_clean)
  }
  keep <- !(sigma_clean$sigma_capped %in% TRUE)
  out <- sigma_clean[keep]
  data.table::setattr(out, "n_edge_dropped", sum(!keep))
  out
}


#' The Stage-2 clean sigma set and each cell's sigma provenance (patch 0103).
#'
#' One code path for what run_estimation.R does to the Stage-1 table before
#' Stage 2: keep converged cells with sigma > 1, apply the sigma-edge rule,
#' apply the sigma-pole rule. Returns the clean set (exactly as the runner
#' used it since patch 0099) and the provenance of every Stage-1 cell:
#'   "estimated"            -- in the clean set: Stage 2 uses the cell's own sigma;
#'   "fallback_sigma_edge"  -- dropped by the edge rule (sigma on a box edge);
#'   "fallback_sigma_pole"  -- dropped by the pole rule (sigma - 1 < c * SE);
#' a cell absent from the lookup -- no converged Stage-1 sigma > 1, or not in
#' the Stage-1 table at all -- is "fallback_no_estimate" (attach_sigma_source()).
#'
#' @param sigma_estimates the Stage-1 table.
#' @param edge_rule,pole_rule,pole_c as --stage2-sigma-edge,
#'   --stage2-sigma-pole-rule, --stage2-sigma-pole-se.
#' @return list(clean, source, n_edge_dropped, n_pole_dropped).
stage2_sigma_clean <- function(sigma_estimates, edge_rule = "fallback", pole_rule = "fallback", pole_c = 1) {
  base <- sigma_estimates[!is.na(sigma) & sigma > 1 & convergence == 0]
  after_edge <- apply_sigma_edge_rule(base, edge_rule)
  n_edge <- attr(after_edge, "n_edge_dropped")
  clean <- apply_sigma_pole_rule(after_edge, pole_rule, pole_c)
  n_pole <- attr(clean, "n_pole_dropped")
  key <- function(x) paste(as.character(x$importer), as.character(x$good), sep = "\r")
  k_base <- key(base); k_edge <- key(after_edge); k_clean <- key(clean)
  src <- data.table::data.table(importer = as.character(base$importer), good = as.character(base$good),
                                sigma_source = data.table::fifelse(k_base %in% k_clean, "estimated",
                                               data.table::fifelse(k_base %in% k_edge, "fallback_sigma_pole", "fallback_sigma_edge")))
  list(clean = clean, source = src, n_edge_dropped = n_edge, n_pole_dropped = n_pole)
}


#' Attach the sigma_source column to a Stage-2b table (patch 0103).
#'
#' @param dt the table (modified by reference).
#' @param source the `source` element of stage2_sigma_clean().
#' @return invisibly, the row census by source over the published rows.
attach_sigma_source <- function(dt, source, col = "sigma_source") {
  k_dt <- paste(as.character(dt$importer), as.character(dt$good), sep = "\r")
  k_src <- paste(source$importer, source$good, sep = "\r")
  m <- match(k_dt, k_src)
  v <- source$sigma_source[m]
  v[is.na(v)] <- "fallback_no_estimate"
  # (patch 0152) col: the column to write -- "sigma_source" (default), or
  # "sigma_source_stage1" for the Stage-1 label kept beside an updated sigma.
  if (!identical(col, "sigma_source")) {
    data.table::set(dt, j = col, value = v)
    if (!col %in% names(dt)) { dt <- data.table::copy(dt); data.table::set(dt, j = col, value = v) }
    pub <- is_published_row(dt)
    return(list(table = dt, census = as.list(table(factor(v[pub], levels = .sigma_source_levels)))))
  }
  # (patch 0114) := adds the column by reference only when the table's
  # over-allocation is intact. A table that lost it (readRDS without setDT,
  # copies made along the gamma_V passes) gets the column on a shallow copy
  # bound to this function's `dt` -- data.table's "shallow copy" warning --
  # and the caller's object never sees it: the v0.11.0 run printed these
  # counts and saved a 22-column table. The labelled table is returned and
  # callers assign it back; if the column still did not stick, it is added
  # on an explicit copy.
  dt[, sigma_source := v]
  if (!"sigma_source" %in% names(dt)) { dt <- data.table::copy(dt); dt[, sigma_source := v] }
  pub <- is_published_row(dt)
  list(table = dt,
       census = as.list(table(factor(v[pub], levels = .sigma_source_levels))))
}
# (patch 0152) "updated_import": sigma re-solved from the Eq. (10) block under
# --stage2-sigma-update import; the Stage-1 label of such a cell is kept in
# sigma_source_stage1.
.sigma_source_levels <- c("estimated", "fallback_no_estimate", "fallback_sigma_edge", "fallback_sigma_pole", "updated_import",
                          "updated_import_shrunk", "updated_level",   # patch 0154: shrunk toward the level / set to the level
                          "updated_product")                          # patch 0179: the product's sigma (--stage2-sigma-target product)


#' The sigma-pole rule (patch 0099, experiment flag; default "none").
#'
#' Mirrors apply_sigma_edge_rule() at the other end of the sigma axis: a
#' Stage-1 cell whose sigma is within `c` standard errors of the pole,
#' sigma - 1 < c * sigma_se, leaves the clean set under rule "fallback" --
#' Stage 2 gives it the fallback sigma, it supplies no sigma_V and its omega
#' leaves the priors, exactly as the v0.9.0 cap-edge cells do. Motivation
#' (patch 0098): the gamma tails the trim removes are sigma-pole cells (88%
#' with sigma < 2, 65% within one SE of sigma = 1), where Eq. (10)'s
#' 1/(sigma - 1) coefficients send individual gammas to either end. A cell
#' with no finite SE cannot be assessed and is kept. "none" is the identity
#' (every release).
#'
#' @param sigma_clean the clean Stage-1 table after the edge rule.
#' @param rule "none" or "fallback".
#' @param c the threshold in SE units (default 1).
#' @return the filtered table with attribute n_pole_dropped.
apply_sigma_pole_rule <- function(sigma_clean, rule = c("none", "fallback"), c = 1) {
  rule <- match.arg(rule)
  if (rule == "none" || !"sigma_se" %in% names(sigma_clean)) {
    data.table::setattr(sigma_clean, "n_pole_dropped", 0L); return(sigma_clean)
  }
  if (!is.finite(c) || c <= 0) stop("apply_sigma_pole_rule(): c must be a positive number, got ", c)
  drop <- is.finite(sigma_clean$sigma_se) & (sigma_clean$sigma - 1) < c * sigma_clean$sigma_se
  out <- sigma_clean[!drop]
  data.table::setattr(out, "n_pole_dropped", sum(drop))
  out
}


#' Stage-2a rows handed to Stage 2b (patch 0110).
#'
#' run_estimation.R builds Stage 2b's good-level priors, the regional gamma_V
#' (stage2b_priors_from_regional()) and the starting values (init_from_regional())
#' from the Stage-2a table. Under --stage2-trim-action flag (the v0.10.0
#' default) that table also carries the rows its tail trim flagged, and
#' is_estimated_row() does not read trim_reason, so the trimmed tails entered
#' all three -- the flag action was meant to change what the table shows, not
#' what Stage 2b estimates. "published" hands over the trim_reason-NA rows only;
#' "all" (every release) the whole table. The two coincide under drop.
#' @param regional_results the Stage-2a table.
#' @param rule "all" or "published"; NULL == "all".
#' @return the rows Stage 2b's inputs are built from.
stage2a_handoff_rows <- function(regional_results, rule = "all") {
  if (is.null(rule)) rule <- "all"
  if (!rule %in% c("all", "published")) stop("stage2a_handoff_rows(): rule must be 'all' or 'published', got: ", rule)
  if (rule == "all") return(regional_results)
  regional_results[is_published_row(regional_results)]
}


#' Published-row mask (patch 0093): TRUE where the row is not a flagged
#' trimmed row (trim_reason NA, or no such column). Every consumer of a
#' Stage-2 table reads the published rows through this.
is_published_row <- function(dt) {
  if ("trim_reason" %in% names(dt)) is.na(dt$trim_reason) else rep(TRUE, nrow(dt))
}


#' Attach gamma_v_resid to a Stage-2b table (patch 0093).
#'
#' gamma_v_resid = |ln gamma_cur - ln gamma_prev| for every (importer,
#' exporter, good) row that is a directly estimated, converged, published
#' row with a finite positive gamma in BOTH passes -- the population the
#' exporter-specific gamma_V lookup is built from; NA on Tier-3 rows (their
#' gamma is the prior, identical across passes), on non-converged rows (a
#' fallback point), on flagged trimmed rows and on rows absent from the
#' previous pass. It is the per-row form of the pass-step census
#' (gamma_v_step()): the native gamma_V iteration is a fixed-point solve
#' with a contracting median and a tail that is not at a fixed point after
#' three passes (p99 of |d ln gamma| 0.40 at v0.9.0), and this column lets a
#' consumer see which rows are settled.
#'
#' @param cur the final pass table (modified by reference).
#' @param prev the previous pass table.
#' @return invisibly, a census list.
attach_gamma_v_resid <- function(cur, prev) {
  key <- c("importer", "exporter", "good")
  pick <- function(x) {
    ok <- is_estimated_row(x$tier, x$convergence) & x$convergence %in% 0L & is.finite(x$gamma) & x$gamma > 0 & is_published_row(x)
    y <- x[ok, c(key, "gamma"), with = FALSE]
    for (k in key) y[[k]] <- as.character(y[[k]])
    y
  }
  p <- pick(prev); data.table::setnames(p, "gamma", "gamma_prev")
  k_cur <- paste(as.character(cur$importer), as.character(cur$exporter), as.character(cur$good), sep = "\r")
  k_prev <- paste(p$importer, p$exporter, p$good, sep = "\r")
  m <- match(k_cur, k_prev)
  ok_cur <- is_estimated_row(cur$tier, cur$convergence) & cur$convergence %in% 0L & is.finite(cur$gamma) & cur$gamma > 0 & is_published_row(cur)
  res <- rep(NA_real_, nrow(cur))
  hit <- ok_cur & !is.na(m)
  res[hit] <- abs(log(cur$gamma[hit]) - log(p$gamma_prev[m[hit]]))
  cur[, gamma_v_resid := res]
  d <- res[is.finite(res)]
  q <- function(pr) if (length(d)) unname(stats::quantile(d, pr)) else NA_real_
  invisible(list(n_rows = nrow(cur), n_filled = length(d), p50 = q(.5), p90 = q(.9), p99 = q(.99),
                 max = if (length(d)) max(d) else NA_real_, share_lt_1e2 = if (length(d)) mean(d < 1e-2) else NA_real_))
}


#' Re-append trimmed rows to a drop-mode Stage-2b table as flagged rows (patch 0093).
#'
#' `trimmed` is the run's _stage2_trimmed.rds (bit-exact, written beside the
#' CSV since patch 0093) or _stage2_trimmed.csv (full rows + reason since
#' patch 0093, 15 significant digits; the 7-column record of earlier runs is
#' accepted, and its rows then carry NA in every unrecorded column). With
#' `trimmed = NULL` only the
#' trim_reason column (NA) is added -- the drop-mode schema. Rows already in
#' `dt` are refused (the record belongs to another run). Returns the table
#' (a new object: rbindlist) and the census as attributes.
add_trim_flags <- function(dt, trimmed = NULL) {
  dt <- data.table::copy(dt)
  if (!"gamma_v_resid" %in% names(dt)) dt[, gamma_v_resid := NA_real_]
  if (!"trim_reason" %in% names(dt)) dt[, trim_reason := NA_character_]
  if (is.null(trimmed) || nrow(trimmed) == 0L) {
    data.table::setattr(dt, "trim_flag_census", list(n_flagged_added = 0L, n_published = sum(is.na(dt$trim_reason))))
    return(dt)
  }
  tr <- data.table::copy(trimmed); data.table::setDT(tr)
  if (!"reason" %in% names(tr)) stop("add_trim_flags(): the trimmed record needs a 'reason' column")
  for (k in c("importer", "exporter", "good")) { data.table::set(tr, j = k, value = as.character(tr[[k]])); data.table::set(dt, j = k, value = as.character(dt[[k]])) }
  k_dt <- paste(dt$importer, dt$exporter, dt$good, sep = "\r"); k_tr <- paste(tr$importer, tr$exporter, tr$good, sep = "\r")
  if (any(k_tr %in% k_dt))
    stop(sprintf("add_trim_flags(): %d rows of the trimmed record are already in the table; the record belongs to another run", sum(k_tr %in% k_dt)))
  data.table::setnames(tr, "reason", "trim_reason")
  tr[, gamma_v_resid := NA_real_]
  extra <- setdiff(names(tr), names(dt))
  if (length(extra)) tr[, (extra) := NULL]
  # a CSV round trip loses storage classes (integer vs double, logical);
  # align each recorded column to the table's class. Code columns with
  # leading zeros must be READ as character (the script's fread does).
  for (c in intersect(names(tr), names(dt))) {
    if (!identical(class(tr[[c]]), class(dt[[c]]))) {
      cls <- class(dt[[c]])[1]
      data.table::set(tr, j = c, value = switch(cls, integer = as.integer(tr[[c]]), numeric = as.numeric(tr[[c]]),
                                                logical = as.logical(tr[[c]]), character = as.character(tr[[c]]), tr[[c]]))
    }
  }
  n_unrec <- length(setdiff(names(dt), names(tr)))
  out <- rbindlist(list(dt, tr), use.names = TRUE, fill = TRUE)
  data.table::setattr(out, "trim_flag_census",
                      list(n_flagged_added = nrow(tr), n_published = sum(is.na(out$trim_reason)),
                           n_unrecorded_columns = n_unrec, reasons = as.list(table(tr$trim_reason))))
  out
}


#' Stage 2a's default gamma_V and gamma start (patch 0092).
#'
#' @param sigma_clean the clean Stage-1 table (gamma = omega column).
#' @param priors_rows the rows the good-level priors are built from
#'   (feenstra_gamma_clean in run_estimation.R: gamma > 0, unfloored,
#'   uncapped, and -- under --stage1-capped-omega drop -- no sigma-edge cells).
#' @param rule "priors" (v0.10.0 default, patch 0101: median over priors_rows)
#'   or "clean" (every release through v0.9.1: median over sigma_clean).
#'   NULL/absent == "priors".
#' @return the default gamma_V (a scalar).
stage2a_gamma_v_default <- function(sigma_clean, priors_rows, rule = "priors") {
  if (is.null(rule)) rule <- "priors"
  if (!rule %in% c("clean", "priors")) stop("stage2a_gamma_v_default(): rule must be 'clean' or 'priors', got: ", rule)
  src <- if (rule == "priors") priors_rows else sigma_clean
  if (is.null(src) || !"gamma" %in% names(src) || !any(is.finite(src$gamma)))
    stop("stage2a_gamma_v_default(): no finite gamma in the '", rule, "' rows")
  stats::median(src$gamma, na.rm = TRUE)
}


#' Stage-2b sigma lookups from the clean Stage-1 set (patch 0090).
#'
#' The sigma lookup, the Stage-1 sigma_se and adjust-code lookups that the
#' sigma-propagation step reads, and the sigma_V lookup of Eq. (11) are all
#' built from ONE table: the clean set as it stands after the sigma-edge rule
#' (`apply_sigma_edge_rule()`). A cell absent from that set has no sigma
#' estimate in Stage 2b, and so no Stage-1 SE or adjust code either. Through
#' v0.9.0 run_estimation.R built the SE and adjust lookups from the full
#' Stage-1 table, so the 13,810 cells the edge rule dropped took the fallback
#' sigma while `assess_sigma_robust()` and `compute_dgamma_dsigma()` read the
#' SE of the discarded sigma = 50 point (finite on the omega-edge corner
#' cells, adjust 6/8): sigma_se, dgamma_dsigma, gamma_se_total and
#' sigma_robust were published for a sigma the table does not carry.
#'
#' @param sigma_clean the clean Stage-1 table (sigma > 1, converged, edge
#'   rule applied); needs importer, good, sigma; sigma_se and adjust are
#'   optional (a NULL lookup is returned where the column is absent).
#' @return list(sigma_lookup, sigma_se_lookup, sigma_adjust_lookup,
#'   sigma_V_lookup), each keyed on character (importer, good).
stage2b_sigma_lookups <- function(sigma_clean) {
  stopifnot(all(c("importer", "good", "sigma") %in% names(sigma_clean)))
  key <- sigma_clean[, .(importer = as.character(importer), good = as.character(good))]
  sl <- data.table::copy(key)[, sigma := sigma_clean$sigma]
  list(
    sigma_lookup        = sl,
    sigma_se_lookup     = if ("sigma_se" %in% names(sigma_clean))
      data.table::copy(key)[, sigma_se := sigma_clean$sigma_se] else NULL,
    sigma_adjust_lookup = if ("adjust" %in% names(sigma_clean))
      data.table::copy(key)[, adjust := as.integer(sigma_clean$adjust)] else NULL,
    sigma_V_lookup      = data.table::copy(sl))
}


#' Apply the sigma-edge SE rule to an EXISTING Stage-2b table (patch 0090).
#'
#' For every (importer, good) cell whose Stage-1 row has status "ok" and
#' `sigma_capped` TRUE -- the cells `--stage2-sigma-edge fallback` drops from
#' the clean set -- the table's rows must carry the fallback sigma, and the
#' columns the sigma-propagation step fills are reset to what the patched
#' pipeline publishes on a fallback cell: sigma_se, dgamma_dsigma and
#' gamma_se_total NA, sigma_robust FALSE on rows that carry a flag (Tier-3
#' rows and all-Tier-3 early-return rows keep NA). gamma, gamma_se and every
#' other column are untouched: the optimizer never read the SE. Idempotent.
#' This is how the v0.9.1 table is corrected from the shipped v0.9.0 table
#' without re-estimation (scripts/apply_sigma_edge_se_rule.R).
#'
#' @param dt Stage-2b table (modified by reference).
#' @param stage1 Stage-1 table with importer, good, status, sigma_capped.
#' @return invisibly, the census list.
apply_sigma_edge_se_rule <- function(dt, stage1) {
  need <- c("importer", "good", "sigma", "sigma_se", "dgamma_dsigma", "gamma_se_total", "sigma_robust")
  miss <- setdiff(need, names(dt))
  if (length(miss)) stop("apply_sigma_edge_se_rule(): table is missing columns: ", paste(miss, collapse = ", "))
  if (!all(c("importer", "good", "status", "sigma_capped") %in% names(stage1)))
    stop("apply_sigma_edge_se_rule(): Stage-1 table needs importer, good, status, sigma_capped")
  edge <- stage1[status == "ok" & sigma_capped %in% TRUE,
                 .(importer = as.character(importer), good = as.character(good))]
  edge_key <- paste(edge$importer, edge$good, sep = "\r")
  is_edge <- paste(as.character(dt$importer), as.character(dt$good), sep = "\r") %in% edge_key
  n_cells_edge_in_table <- data.table::uniqueN(paste(dt$importer[is_edge], dt$good[is_edge]))
  sig_edge <- unique(dt$sigma[is_edge])
  if (length(sig_edge) > 1L)
    stop(sprintf("apply_sigma_edge_se_rule(): the edge cells carry %d distinct sigma values (expected one, the fallback); the table was not produced under --stage2-sigma-edge fallback", length(sig_edge)))
  before <- list(sigma_se = sum(is.finite(dt$sigma_se[is_edge])),
                 dgamma_dsigma = sum(is.finite(dt$dgamma_dsigma[is_edge])),
                 gamma_se_total = sum(is.finite(dt$gamma_se_total[is_edge])),
                 sigma_robust_true = sum(dt$sigma_robust[is_edge] %in% TRUE))
  if (any(is_edge)) {
    dt[is_edge, `:=`(sigma_se = NA_real_, dgamma_dsigma = NA_real_, gamma_se_total = NA_real_)]
    dt[is_edge & !is.na(sigma_robust), sigma_robust := FALSE]
  }
  invisible(list(n_edge_cells_stage1 = nrow(edge), n_edge_cells_in_table = n_cells_edge_in_table,
                 n_edge_rows = sum(is_edge), sigma_edge_value = if (length(sig_edge)) sig_edge else NA_real_,
                 before = before,
                 n_values_reset = before$sigma_se + before$dgamma_dsigma + before$gamma_se_total + before$sigma_robust_true,
                 share_robust_true_before = if (any(is_edge)) before$sigma_robust_true / sum(is_edge) else NA_real_))
}


#' Step between two Stage-2b passes of the exporter-specific gamma_V
#' iteration (patch 0086): |d ln gamma| on Tier-1 rows directly estimated and
#' converged in both passes, the rows the iteration touches.
#' @return named numeric: n, p50, p90, p99, max, share_lt_1e2.
#' (patch 0165) How far a gamma_V refresh pass moves the table: |d ln gamma| over the
#' rows directly estimated, converged and published in both tables (every tier but
#' 3, not only Tier 1 as gamma_v_step() reads), the share of them that moved by more
#' than 1%, and the share of cells whose opt_tariff moved by more than 1%.
refresh_step <- function(prev, cur) {
  key <- c("importer", "exporter", "good")
  pick <- function(x) {
    y <- x[is_estimated_row(tier, convergence) & convergence == 0L & is.finite(gamma) & gamma > 0 & is_published_row(x), c(key, "gamma"), with = FALSE]
    for (k in key) y[[k]] <- as.character(y[[k]])
    y
  }
  m <- merge(pick(prev), pick(cur), by = key, suffixes = c(".a", ".b"))
  d <- abs(log(m$gamma.b) - log(m$gamma.a))
  cell <- function(x) { y <- unique(x[is_published_row(x) & is.finite(opt_tariff) & opt_tariff > 0, .(importer = as.character(importer), good = as.character(good), opt_tariff)],
                                    by = c("importer", "good")); y }
  tm <- merge(cell(prev), cell(cur), by = c("importer", "good"), suffixes = c(".a", ".b"))
  dt <- abs(log(tm$opt_tariff.b) - log(tm$opt_tariff.a))
  q <- function(v, p) if (length(v)) unname(stats::quantile(v, p)) else NA_real_
  list(rows = nrow(m), p50 = q(d, .5), p90 = q(d, .9), p99 = q(d, .99), max = if (length(d)) max(d) else NA_real_,
       share_rows_gt_1pct = if (length(d)) mean(d > log(1.01)) else NA_real_,
       cells = nrow(tm), share_cells_tariff_gt_1pct = if (length(dt)) mean(dt > log(1.01)) else NA_real_, tariff_p50 = q(dt, .5))
}

#' (patch 0167) The gamma_V-final table of an earlier run, checked before --stage2b-resume-from uses it.
#'
#' A resumed run skips the gamma_V passes, so the table must be the one this run's passes would have
#' written: the columns the update reads, cells that are all in this run's panel, and on every row of a
#' cell with a Stage-1 sigma that sigma (a table from another Stage 1, another sigma rule or another panel
#' fails here, not silently later). It does not prove the Stage-2 flags matched: the run sheet pairs the
#' table with the run it came from.
#' @param tab the table (readRDS of _fixed_sigma_pass<K>.rds); @param panel this run's prepared country
#'   panel; @param cfg this run's config_2b (its sigma_lookup).
#' @return list(table, cells, cover = share of the panel's cells the table covers, sigma_checked).
check_resume_table <- function(tab, panel, cfg) {
  tab <- data.table::as.data.table(tab)
  need <- c("importer", "exporter", "good", "gamma", "sigma", "tier", "convergence")
  miss <- setdiff(need, names(tab))
  if (length(miss)) stop("--stage2b-resume-from: the table lacks column(s) ", paste(miss, collapse = ", "), call. = FALSE)
  key <- function(i, g) paste(as.character(i), as.character(g), sep = "\r")
  kt <- unique(key(tab$importer, tab$good)); kp <- unique(key(panel$importer, panel$good))
  extra <- sum(!kt %in% kp)
  if (extra > 0L) stop(sprintf("--stage2b-resume-from: %d of the table's %d cells are not in this run's panel: the table comes from another panel (window, product sample, data)",
                               extra, length(kt)), call. = FALSE)
  n_chk <- 0L
  sl <- cfg$sigma_lookup
  if (!is.null(sl) && nrow(sl)) {
    m <- match(key(tab$importer, tab$good), key(sl$importer, sl$good))
    has <- !is.na(m) & is.finite(tab$sigma)
    n_chk <- sum(has)
    bad <- sum(abs(tab$sigma[has] - sl$sigma[m[has]]) > 1e-8 * pmax(1, abs(sl$sigma[m[has]])))
    if (bad > 0L) stop(sprintf("--stage2b-resume-from: %d of %d rows carry a sigma this run's Stage 1 does not give their cell: the table comes from another Stage 1 or sigma rule",
                               bad, n_chk), call. = FALSE)
  }
  list(table = tab, cells = length(kt), cover = mean(kp %in% kt), sigma_checked = n_chk)
}

gamma_v_step <- function(prev, cur) {
  key <- c("importer", "exporter", "good")
  pick <- function(x) {
    y <- x[tier == 1L & convergence == 0L & is.finite(gamma) & gamma > 0 & is_published_row(x), c(key, "gamma"), with = FALSE]   # patch 0093: published rows
    for (k in key) y[[k]] <- as.character(y[[k]])
    y
  }
  m <- merge(pick(prev), pick(cur), by = key, suffixes = c(".a", ".b"))
  d <- abs(log(m$gamma.b) - log(m$gamma.a))
  q <- function(p) if (length(d)) unname(quantile(d, p)) else NA_real_
  c(n = nrow(m), p50 = q(.5), p90 = q(.9), p99 = q(.99), max = if (length(d)) max(d) else NA_real_,
    share_lt_1e2 = if (length(d)) mean(d < 1e-2) else NA_real_)
}


# ===========================================================================
#  (patch 0169) THE gamma_V REFRESHES: A STOP RULE, AND CONTINUING A RUN
# ===========================================================================
# v0.13.0 ran exactly two refreshes after the sigma update and the second
# still moved 5.8% of directly estimated rows by more than 1%. Since patch
# 0169 the refreshes run until one meets a stop rule fixed before the run
# (docs/measurement_log.md), at most --stage2-gamma-v-refresh of them, and
# --stage2b-refresh-from continues an earlier run's refreshes instead of
# re-running them: the earlier run's update-pass table and refreshes 1..K are
# taken from its folder once this run's rebuilt state is shown to be that
# run's, and the refreshes go on from K + 1. The helpers below are the rule,
# the one definition of a refresh's log row and lookup, and the checks.

#' The exporter gamma_V lookup a refresh builds from the table before it (the rule of the gamma_V
#' passes, patch 0093: directly estimated, converged, published rows with a positive gamma).
refresh_gv_lookup <- function(tab) {
  tab[is_estimated_row(tier, convergence) & convergence == 0L & is.finite(gamma) & gamma > 0 & is_published_row(tab),
      .(importer = as.character(importer), exporter = as.character(exporter), good = as.character(good), gamma)]
}

#' The stop rule: fewer than `tol` of the rows AND fewer than `tol` of the cells moved by more than 1%
#' (refresh_step()'s shares). `tol` 0 means no rule. NA shares do not meet it.
refresh_rule_met <- function(share_rows, share_cells, tol) {
  isTRUE(is.finite(tol) && tol > 0) && isTRUE(share_rows < tol) && isTRUE(share_cells < tol)
}

#' One row of _gamma_v_refresh.csv: refresh `r` from `prev` to `cur` (patch 0165's columns, and since
#' patch 0169 the rule it ran under -- until, cap -- and whether this step meets it).
#' (patch 0170) `lookup` is the exporter gamma_V lookup the refresh ran with: its rows give usable_rows
#' and the mean of its ln gamma (lookup_ln_mean, a fingerprint a continuation checks a rebuilt lookup
#' against); `damp` is the weight it was built with (1 = the table before the refresh, undamped).
#' (patch 0172) `sticky` and `carried_rows`: whether the lookup was the sticky one and how many of its rows
#' it kept from the previous refresh's lookup (read from the lookup, refresh_sticky_lookup()).
refresh_log_row <- function(r, prev, cur, usable_rows = NULL, until = 0, cap = NA_integer_, lookup = NULL, damp = 1) {
  st1 <- gamma_v_step(prev, cur); st <- refresh_step(prev, cur)
  if (!is.null(lookup)) usable_rows <- nrow(lookup)
  data.table::data.table(refresh = r, usable_rows = usable_rows, tier1_rows = st1[["n"]], tier1_abs_dlng_p90 = st1[["p90"]],
                         rows = st$rows, abs_dlng_p50 = st$p50, abs_dlng_p90 = st$p90, abs_dlng_p99 = st$p99, abs_dlng_max = st$max,
                         share_rows_gt_1pct = st$share_rows_gt_1pct, cells = st$cells, share_cells_tariff_gt_1pct = st$share_cells_tariff_gt_1pct,
                         tariff_abs_dln_p50 = st$tariff_p50, until = until, cap = as.integer(cap),
                         rule_met = refresh_rule_met(st$share_rows_gt_1pct, st$share_cells_tariff_gt_1pct, until),
                         damp = as.numeric(damp), lookup_ln_mean = if (is.null(lookup) || !nrow(lookup)) NA_real_ else mean(log(lookup$gamma)),
                         sticky = refresh_lookup_sticky(lookup), carried_rows = refresh_lookup_carried(lookup))
}

#' (patch 0170) Damping the refreshes. The patch-0169 runs on the 2% sample showed the late refreshes
#' oscillating: most rows that kept moving reversed direction each refresh (refresh_diag_0169.R), and the
#' oscillation died out slowly. From refresh `--stage2-gamma-v-refresh-damp-from` on, the lookup a refresh
#' runs with is (1 - A) * the previous refresh's lookup + A * the lookup from the table before it, in logs,
#' row by row (A = --stage2-gamma-v-refresh-damp; 1 = undamped). A fixed point of the undamped iteration is
#' a fixed point of this one; only the path to it changes. The lookup keeps the rows of the newest table's
#' lookup (the undamped rule's rows); a row with no previous value takes the new one.
refresh_damp_lookup <- function(prev_lookup, new_lookup, alpha) {
  if (is.null(prev_lookup) || !isTRUE(alpha < 1)) return(new_lookup)
  kf <- function(x) paste(x$importer, x$exporter, x$good, sep = "\r")
  i <- match(kf(new_lookup), kf(prev_lookup))
  g <- new_lookup$gamma; g0 <- prev_lookup$gamma[i]
  has <- !is.na(i) & is.finite(g0) & g0 > 0
  g[has] <- exp((1 - alpha) * log(g0[has]) + alpha * log(g[has]))
  out <- data.table::copy(new_lookup)
  data.table::set(out, j = "gamma", value = g)
  out
}

#' (patch 0170) The damping weight refresh `r` runs with: A from refresh `from` on, 1 before it.
refresh_damp_at <- function(r, damp, from) if (isTRUE(damp < 1) && r >= from) damp else 1

#' (patch 0172) The sticky lookup. A row (V, j, g) is in the lookup only while it is directly estimated,
#' converged and inside the gamma trim, and an export row whose reference row is out of it takes the
#' Stage-2a regional median instead. On the v0.14.0 run about 17,000 lookup rows switched in or out at the
#' eighth refresh -- 92% because their cell converged in one refresh and not the next, the rest across the
#' 0.5% gamma trim -- and about half switched back at once; a switch moves every row that borrows from that
#' row, and damping does not smooth it (docs/results/refresh_tail_census.md). From refresh
#' --stage2-gamma-v-refresh-sticky-from on, a row of the previous refresh's lookup that the newest lookup
#' lacks stays in it with the value it had (a value it took while converged and inside the trim); a row new
#' to the lookup enters as before. The result carries attributes `sticky` (TRUE) and `carried` (the rows
#' kept), which the refresh log records. Off (`on` FALSE): the newest lookup, untouched.
refresh_sticky_lookup <- function(prev_lookup, new_lookup, on) {
  if (!isTRUE(on)) return(new_lookup)
  keep <- if (is.null(prev_lookup) || !nrow(prev_lookup)) logical(0) else {
    kf <- function(x) paste(x$importer, x$exporter, x$good, sep = "\r")
    !(kf(prev_lookup) %in% kf(new_lookup))
  }
  out <- if (any(keep)) data.table::rbindlist(list(new_lookup, prev_lookup[keep, names(new_lookup), with = FALSE]), use.names = TRUE)
         else data.table::copy(new_lookup)
  data.table::setattr(out, "sticky", TRUE)
  data.table::setattr(out, "carried", as.integer(sum(keep)))
  out
}

#' (patch 0172) Whether refresh `r` runs with the sticky lookup: from refresh `from` on.
refresh_sticky_at <- function(r, sticky, from) isTRUE(sticky) && r >= from

#' (patch 0172) A lookup's record for the refresh log: sticky or not, and the rows it kept.
refresh_lookup_sticky <- function(lookup) !is.null(lookup) && isTRUE(attr(lookup, "sticky"))
refresh_lookup_carried <- function(lookup) if (is.null(lookup) || is.null(attr(lookup, "carried"))) 0L else as.integer(attr(lookup, "carried"))

#' (patch 0172) The lookup refresh `r` runs with: the rule's lookup from the table before it, damped
#' (patch 0170) and then made sticky against the previous refresh's lookup -- what the refresh loop in
#' scripts/run_estimation.R builds, written once for a continuation's replay and the analysis scripts.
refresh_lookup_at <- function(r, prev_lookup, tab_before, damp = 1, damp_from = 3L, sticky = FALSE, sticky_from = 3L) {
  new <- refresh_damp_lookup(prev_lookup, refresh_gv_lookup(tab_before), refresh_damp_at(r, damp, damp_from))
  refresh_sticky_lookup(prev_lookup, new, refresh_sticky_at(r, sticky, sticky_from))
}

#' (patch 0172) The first refresh <= K that runs damped or sticky (NA if none): before it every refresh
#' ran with the rule's own lookup, so a replay starts from the table before the refresh preceding it.
refresh_replay_first <- function(K, damp = 1, damp_from = 3L, sticky = FALSE, sticky_from = 3L) {
  f <- c(if (isTRUE(damp < 1)) as.integer(damp_from), if (isTRUE(sticky)) as.integer(sticky_from))
  f <- f[f <= K]
  if (length(f)) min(f) else NA_integer_
}

#' (patch 0172) The lookup refresh K ran with, replayed from the tables before refreshes S - 1 .. K
#' (S = refresh_replay_first()); `tab_before(r)` returns the table before refresh r.
refresh_replay_lookup <- function(K, tab_before, damp = 1, damp_from = 3L, sticky = FALSE, sticky_from = 3L) {
  first <- refresh_replay_first(K, damp, damp_from, sticky, sticky_from)
  if (is.na(first)) return(refresh_gv_lookup(tab_before(K)))
  s <- max(1L, first - 1L)
  lk <- refresh_gv_lookup(tab_before(s))
  if (s < K) for (r in seq.int(s + 1L, K)) lk <- refresh_lookup_at(r, lk, tab_before(r), damp, damp_from, sticky, sticky_from)
  lk
}

#' Two tables compared row by row on a key: rows only in one, and per column the rows that differ
#' (numbers by more than `tol` relative to max(1, |b|); anything else exactly; NA equals NA).
compare_tables <- function(a, b, key, cols = NULL, tol = 1e-10) {
  a <- data.table::as.data.table(a); b <- data.table::as.data.table(b)
  if (is.null(cols)) cols <- setdiff(intersect(names(a), names(b)), key)
  kf <- function(x) do.call(paste, c(lapply(key, function(k) as.character(x[[k]])), sep = "\r"))
  ka <- kf(a); kb <- kf(b)
  if (anyDuplicated(ka) || anyDuplicated(kb)) stop("compare_tables(): the key does not identify rows", call. = FALSE)
  m <- match(ka, kb); hit <- !is.na(m)
  bad <- stats::setNames(integer(length(cols)), cols); mx <- stats::setNames(rep(NA_real_, length(cols)), cols)
  for (cl in cols) {
    x <- a[[cl]][hit]; y <- b[[cl]][m[hit]]
    if (is.numeric(x) && is.numeric(y)) {
      same <- (is.na(x) & is.na(y)) | (!is.na(x) & !is.na(y) & x == y)
      d <- abs(x - y) / pmax(1, abs(y)); d[same] <- 0; d[!same & (is.na(d) | is.nan(d))] <- Inf
      bad[[cl]] <- sum(d > tol); mx[[cl]] <- if (length(d)) max(d) else 0
    } else {
      eq <- (is.na(x) & is.na(y)) | (!is.na(x) & !is.na(y) & as.character(x) == as.character(y))
      bad[[cl]] <- sum(!eq)
    }
  }
  list(rows_a = nrow(a), rows_b = nrow(b), only_a = sum(!hit), only_b = sum(!kb %in% ka), mismatch = bad, max_rel = mx,
       ok = sum(!hit) == 0L && sum(!kb %in% ka) == 0L && all(bad == 0L))
}

#' The sigma of every row of a Stage-2b table against a config's lookups: the cell's first lookup row,
#' or the fallback where the lookup has none (or one <= 1) -- the estimator's rule
#' (R/estimate_cell_fixed_sigma.R). Rows with no finite sigma are not checked.
sigma_matches_config <- function(tab, cfg, tol = 1e-10) {
  sl <- cfg$sigma_lookup
  kt <- paste(as.character(tab$importer), as.character(tab$good), sep = "\r")
  want <- rep(NA_real_, nrow(tab))
  if (!is.null(sl) && nrow(sl)) want <- sl$sigma[match(kt, paste(as.character(sl$importer), as.character(sl$good), sep = "\r"))]
  fb <- is.na(want) | want <= 1
  want[fb] <- if (is.null(cfg$sigma_fallback)) NA_real_ else cfg$sigma_fallback
  fin <- is.finite(tab$sigma)
  d <- abs(tab$sigma[fin] - want[fin]) / pmax(1, abs(want[fin]))
  list(rows = nrow(tab), checked = sum(fin), bad = sum(!(d <= tol)), max_rel = if (length(d)) max(d, na.rm = TRUE) else 0)
}

#' A table after a refresh as the refresh loop holds it. A run stopped during refresh K + 1 saved it
#' as _fixed_sigma_prerefresh<K+1>.rds; a finished run's _fixed_sigma.rds carries the columns the
#' runner adds after the loop (sigma_source_stage1, sigma_update, sigma_stage1, sigma_source) and a
#' filled gamma_v_resid: keep the columns of `template` (the update-pass table, which the loop's tables
#' share), in its order, with gamma_v_resid NA as in every table the estimator returns.
refresh_table_as_loop <- function(tab, template_names) {
  tab <- data.table::as.data.table(tab)
  miss <- setdiff(template_names, names(tab))
  if (length(miss)) stop("--stage2b-refresh-from: the earlier run's final table lacks column(s) ", paste(miss, collapse = ", "), call. = FALSE)
  out <- data.table::copy(tab[, template_names, with = FALSE])
  if ("gamma_v_resid" %in% names(out)) data.table::set(out, j = "gamma_v_resid", value = NA_real_)
  out
}

#' Open an earlier run's refreshes for --stage2b-refresh-from (before anything is estimated).
#'
#' @param dir the earlier run's --out-dir; @param cbase, rbase the basenames of this run's country and
#'   regional output prefixes (the same flags give the same names); @param cap, tol this run's
#'   --stage2-gamma-v-refresh and --stage2-gamma-v-refresh-until; @param scope its sigma-update scope.
#' @return list(dir, K, log, files): K refreshes to take over, the log (in refresh order), the paths.
refresh_continuation_open <- function(dir, cbase, rbase, cap, tol, scope = "2a2b", damp = 1, damp_from = 3L, sticky = FALSE, sticky_from = 3L) {
  f <- function(base, suffix) file.path(dir, paste0(base, suffix))
  log_p <- f(cbase, "_gamma_v_refresh.csv")
  if (!file.exists(log_p))
    stop(sprintf("--stage2b-refresh-from: %s has no %s -- the run made no gamma_V refresh, or none finished", dir, basename(log_p)), call. = FALSE)
  lg <- data.table::fread(log_p)
  need <- c("refresh", "usable_rows", "tier1_rows", "rows", "share_rows_gt_1pct", "cells", "share_cells_tariff_gt_1pct")
  miss <- setdiff(need, names(lg))
  if (length(miss)) stop(sprintf("--stage2b-refresh-from: %s lacks column(s) %s", basename(log_p), paste(miss, collapse = ", ")), call. = FALSE)
  data.table::setorderv(lg, "refresh"); K <- nrow(lg)
  if (!K || !identical(as.integer(lg$refresh), seq_len(K)))
    stop(sprintf("--stage2b-refresh-from: %s does not hold refreshes 1..K", basename(log_p)), call. = FALSE)
  if (K >= cap)
    stop(sprintf("--stage2b-refresh-from: the earlier run made %d refreshes and this run allows %d (--stage2-gamma-v-refresh): nothing to continue", K, cap), call. = FALSE)
  met <- vapply(seq_len(K), function(i) refresh_rule_met(lg$share_rows_gt_1pct[i], lg$share_cells_tariff_gt_1pct[i], tol), TRUE)
  if (any(met))
    stop(sprintf("--stage2b-refresh-from: refresh %d of the earlier run already meets this run's stop rule (fewer than %s of rows and of cells moved by more than 1%%), so a run under the rule stops there and its table is that refresh's: there is nothing to continue",
                 which(met)[1L], sprintf("%g%%", 100 * tol)), call. = FALSE)
  # (patch 0170) the earlier refreshes must have been damped as this run's flags say (a log without the
  # column is a run before patch 0170: undamped), so the lookup they ran with can be rebuilt
  want <- vapply(seq_len(K), function(r) refresh_damp_at(r, damp, damp_from), 1)
  had <- if ("damp" %in% names(lg)) as.numeric(lg$damp) else rep(1, K)
  bad <- which(is.na(had) | abs(had - want) > 1e-12)
  if (length(bad))
    stop(sprintf("--stage2b-refresh-from: refresh %d of the earlier run ran with damping weight %s and this run's flags give %s (--stage2-gamma-v-refresh-damp, --stage2-gamma-v-refresh-damp-from): continue only a run damped the same way",
                 bad[1L], format(had[bad[1L]]), format(want[bad[1L]])), call. = FALSE)
  # (patch 0172) and with the sticky lookup where this run's flags give it (a log without the column: never sticky)
  want_s <- vapply(seq_len(K), function(r) refresh_sticky_at(r, sticky, sticky_from), TRUE)
  had_s <- if ("sticky" %in% names(lg)) as.logical(lg$sticky) else rep(FALSE, K)
  bad_s <- which(is.na(had_s) | had_s != want_s)
  if (length(bad_s))
    stop(sprintf("--stage2b-refresh-from: refresh %d of the earlier run ran %s the sticky lookup and this run's flags give it %s (--stage2-gamma-v-refresh-sticky, --stage2-gamma-v-refresh-sticky-from): continue only a run whose lookup rule matches",
                 bad_s[1L], if (isTRUE(had_s[bad_s[1L]])) "with" else "without", if (want_s[bad_s[1L]]) "on" else "off"), call. = FALSE)
  files <- c(update = f(cbase, "_fixed_sigma_prerefresh1.rds"), prev_k = f(cbase, sprintf("_fixed_sigma_prerefresh%d.rds", K)),
             after_k = f(cbase, sprintf("_fixed_sigma_prerefresh%d.rds", K + 1L)), final = { lv <- f(cbase, "_fixed_sigma_level.rds"); if (file.exists(lv)) lv else f(cbase, "_fixed_sigma.rds") },   # patch 0181: the passes' own table, where the published one took the products' sigma
             profile = f(cbase, "_sigma_update_pass1.csv"), passes = f(cbase, "_sigma_update_passes.csv"),
             stage1 = f(cbase, "_feenstra_sigma.rds"), stage2a = f(rbase, "_fixed_sigma.rds"), stage2a_rerun = f(rbase, "_fixed_sigma_sigmaupd1.rds"))
  # a damped or sticky history is replayed from the tables before refreshes S - 1 .. K (refresh_replay_first())
  first <- refresh_replay_first(K, damp, damp_from, sticky, sticky_from)
  replay <- if (!is.na(first)) f(cbase, sprintf("_fixed_sigma_prerefresh%d.rds", seq.int(max(1L, first - 1L), K))) else character(0)
  req <- c("update", "prev_k", "profile", "stage1", "stage2a", if (file.exists(files[["after_k"]])) "after_k" else "final",
           if (identical(scope, "2a2b")) "stage2a_rerun")
  miss <- c(basename(files[req][!file.exists(files[req])]), basename(replay[!file.exists(replay)]))
  if (length(miss))
    stop(sprintf("--stage2b-refresh-from: %s lacks %s", dir, paste(unique(miss), collapse = ", ")), call. = FALSE)
  list(dir = dir, K = K, log = lg, files = files, damp = damp, damp_from = as.integer(damp_from),
       sticky = isTRUE(sticky), sticky_from = as.integer(sticky_from), cbase = cbase)
}

#' This run's Stage-1 and Stage-2a tables must be the files the earlier run used: the update pass's
#' starting values come from the Stage-2a table, which no later check would catch.
refresh_continuation_inputs <- function(cont, sigma_file, regional_file) {
  h <- function(p) unname(tools::md5sum(p))
  for (x in list(c("Stage-1", sigma_file, cont$files[["stage1"]]), c("Stage-2a", regional_file, cont$files[["stage2a"]])))
    if (!identical(h(x[2]), h(x[3])))
      stop(sprintf("--stage2b-refresh-from: this run's %s table (%s) is not the earlier run's (%s); copy the earlier run's table into --out-dir so this run loads it",
                   x[1], x[2], x[3]), call. = FALSE)
  invisible(TRUE)
}

#' The update pass under --stage2b-refresh-from: the state this run rebuilt -- the sigma profile and,
#' under 2a2b, the Stage-2a re-run -- checked against the earlier run's records, then the earlier run's
#' update-pass table, its sigma checked against this run's lookups. Stops on any difference.
#' @return the update-pass table (data.table).
refresh_continuation_update <- function(cont, cfg, prof, s2a_rerun = NULL, tol = 1e-10) {
  say <- function(lbl, cmp) cat(sprintf("  refresh-from check, %s: %s rows here, %s there, %d / %d unmatched, largest relative difference %.2g -- %s\n", lbl,
                                        format(cmp$rows_a, big.mark = ","), format(cmp$rows_b, big.mark = ","), cmp$only_a, cmp$only_b,
                                        max(c(0, cmp$max_rel), na.rm = TRUE), if (cmp$ok) "same" else "DIFFERENT"))
  old_prof <- data.table::fread(cont$files[["profile"]], colClasses = list(character = c("importer", "good")))
  cp <- compare_tables(prof, old_prof, c("importer", "good"), tol = 1e-12)   # every column the record has; the CSV carries 15 significant digits
  say("sigma profile", cp)
  if (!cp$ok) stop(sprintf("--stage2b-refresh-from: the sigma profile differs from the earlier run's (%s): the resume table, Stage 1 or the flags are not that run's",
                           paste(names(cp$mismatch)[cp$mismatch > 0L], collapse = ", ")), call. = FALSE)
  if (!is.null(s2a_rerun)) {
    old <- readRDS(cont$files[["stage2a_rerun"]])
    cr <- compare_tables(finalize_saved_output(s2a_rerun), old, c("importer", "exporter", "good"), tol = tol)
    say("Stage-2a re-run", cr)
    if (!cr$ok) stop(sprintf("--stage2b-refresh-from: the Stage-2a re-run differs from the earlier run's %s (%s)", basename(cont$files[["stage2a_rerun"]]),
                             paste(names(cr$mismatch)[cr$mismatch > 0L], collapse = ", ")), call. = FALSE)
  }
  up <- data.table::as.data.table(readRDS(cont$files[["update"]]))
  sm <- sigma_matches_config(up, cfg, tol = tol)
  cat(sprintf("  refresh-from check, update-pass table %s: %s rows, sigma checked on %s against this run's lookups, %d differ (largest %.2g)\n",
              basename(cont$files[["update"]]), format(sm$rows, big.mark = ","), format(sm$checked, big.mark = ","), sm$bad, sm$max_rel))
  if (sm$bad > 0L) stop("--stage2b-refresh-from: the earlier run's update-pass table carries a sigma this run's update does not give its cell", call. = FALSE)
  up
}

#' The earlier run's sigma-update pass log against the row this run computed (numbers at the CSV's
#' 15 significant digits, the rest exactly); a log the earlier run did not write is not checked.
refresh_continuation_passes <- function(cont, su_row) {
  p <- cont$files[["passes"]]
  if (!file.exists(p)) { cat("  refresh-from check, sigma-update pass log: not in the earlier run's folder (not checked)\n"); return(invisible(NULL)) }
  old <- data.table::fread(p)[update_pass == 1L]
  new <- data.table::as.data.table(su_row)
  cmp <- compare_tables(new, old, "update_pass", intersect(setdiff(names(new), "update_pass"), names(old)), tol = 1e-12)
  cat(sprintf("  refresh-from check, sigma-update pass log: %s\n", if (cmp$ok) "same" else "DIFFERENT"))
  if (!cmp$ok) stop(sprintf("--stage2b-refresh-from: the update pass's log row differs from the earlier run's (%s): the resume table is not the one that run started from",
                            paste(names(cmp$mismatch)[cmp$mismatch > 0L], collapse = ", ")), call. = FALSE)
  invisible(cmp)
}

#' The earlier run's tables before refreshes 1..K, copied into this run's folder beside the ones this run
#' writes from K + 1 on, so the folder holds every table of its refresh log and can itself be continued
#' (a run stopped during refresh K + 1 needs the table before refresh K).
refresh_continuation_carry <- function(cont, out_base_country) {
  K <- cont$K
  from <- file.path(cont$dir, paste0(basename(out_base_country), sprintf("_fixed_sigma_prerefresh%d.rds", seq_len(K))))
  to <- paste0(out_base_country, sprintf("_fixed_sigma_prerefresh%d.rds", seq_len(K)))
  ok <- file.copy(from, to, overwrite = TRUE, copy.date = TRUE)
  if (!all(ok)) stop("--stage2b-refresh-from: could not copy ", paste(basename(from[!ok]), collapse = ", "), " into this run's folder", call. = FALSE)
  invisible(to)
}

#' The earlier run's refreshes 1..K: the table after refresh K, its sigma checked against this run's
#' lookups, and refresh K's logged step recomputed from the tables before and after it; the log's rows
#' carry this run's rule (until, cap, rule_met) from here on.
#' @return list(cur = the table after refresh K, as the loop holds it; log = list of K log rows).
refresh_continuation_refreshes <- function(cont, update_tab, cfg, until, cap, tol = 1e-10) {
  K <- cont$K
  prev_k <- if (K == 1L) update_tab else data.table::as.data.table(readRDS(cont$files[["prev_k"]]))
  stopped <- file.exists(cont$files[["after_k"]])
  cur <- if (stopped) data.table::as.data.table(readRDS(cont$files[["after_k"]])) else refresh_table_as_loop(readRDS(cont$files[["final"]]), names(update_tab))
  sm <- sigma_matches_config(cur, cfg, tol = tol)
  if (sm$bad > 0L) stop("--stage2b-refresh-from: the earlier run's table after refresh ", K, " carries a sigma this run's update does not give its cell", call. = FALSE)
  # (patch 0170) the lookup refresh K ran with: the lookup from the table before it, or -- under damping
  # from refresh S <= K -- the damped recursion replayed from the tables before refreshes S - 1 .. K
  # (patch 0172) the same for the sticky lookup, through the one replay (refresh_replay_lookup())
  damp <- if (is.null(cont$damp)) 1 else cont$damp; dfrom <- if (is.null(cont$damp_from)) 3L else cont$damp_from
  sticky <- isTRUE(cont$sticky); sfrom <- if (is.null(cont$sticky_from)) 3L else cont$sticky_from
  tab_before <- function(r) if (r == 1L) update_tab else if (r == K) prev_k else
    data.table::as.data.table(readRDS(file.path(cont$dir, paste0(cont$cbase, sprintf("_fixed_sigma_prerefresh%d.rds", r)))))
  lk <- refresh_replay_lookup(K, tab_before, damp, dfrom, sticky, sfrom)
  row_k <- refresh_log_row(K, prev_k, cur, until = until, cap = cap, lookup = lk, damp = refresh_damp_at(K, damp, dfrom))
  cols <- intersect(setdiff(names(cont$log), c("refresh", "until", "cap", "rule_met")), names(row_k))   # the step, not the rule it ran under
  if ("lookup_ln_mean" %in% cols && is.na(cont$log$lookup_ln_mean[K])) cols <- setdiff(cols, "lookup_ln_mean")   # a row carried from a log before patch 0170
  cmp <- compare_tables(row_k, cont$log[K], "refresh", cols, tol = 1e-12)
  cat(sprintf("  refresh-from check, refresh %d (%s -> %s): sigma checked on %s rows; the logged step %s\n", K, basename(cont$files[["prev_k"]]),
              basename(if (stopped) cont$files[["after_k"]] else cont$files[["final"]]), format(sm$checked, big.mark = ","),
              if (cmp$ok) "reproduces" else "DOES NOT reproduce"))
  if (!cmp$ok) stop(sprintf("--stage2b-refresh-from: refresh %d's logged step is not the step between the earlier run's tables (%s)", K,
                            paste(names(cmp$mismatch)[cmp$mismatch > 0L], collapse = ", ")), call. = FALSE)
  lg <- data.table::copy(cont$log)
  u <- as.numeric(until); cp <- as.integer(cap)   # set(), not j: a log of patch 0169 has columns of these names
  data.table::set(lg, j = "until", value = rep(u, K)); data.table::set(lg, j = "cap", value = rep(cp, K))
  data.table::set(lg, j = "rule_met", value = vapply(seq_len(K), function(i) refresh_rule_met(lg$share_rows_gt_1pct[i], lg$share_cells_tariff_gt_1pct[i], u), TRUE))
  if (!"damp" %in% names(lg)) data.table::set(lg, j = "damp", value = rep(1, K))   # patch 0170: before it, undamped
  if (!"lookup_ln_mean" %in% names(lg)) data.table::set(lg, j = "lookup_ln_mean", value = rep(NA_real_, K))   # not recorded then
  if (!"sticky" %in% names(lg)) data.table::set(lg, j = "sticky", value = rep(FALSE, K))                 # patch 0172: before it, never sticky
  if (!"carried_rows" %in% names(lg)) data.table::set(lg, j = "carried_rows", value = rep(0L, K))
  list(cur = cur, log = lapply(seq_len(K), function(i) lg[i]), lookup = lk)
}


#' Initialize country-level starting values from regional estimates.
#'
#' Creates a lookup table mapping (region, product) -> (sigma, gamma)
#' from regional estimation results. When set on config, the estimator
#' uses per-cell starting values instead of global defaults, which
#' speeds convergence and reduces failures.
#'
#' @param cfg Config list (for country-level estimation).
#' @param regional_results data.table from a regional estimation run.
#' @param custom_map Optional region map. NULL uses build_region_map().
#' @return Config list with regional_starts and regional_starts_rmap set.
init_from_regional <- function(cfg, regional_results, custom_map = NULL) {

  # Build per-(region, product) medians from regional results
  starts <- regional_results[!is.na(sigma) & sigma > 1 & gamma > 0,
                              .(sigma = median(sigma),
                                gamma = median(gamma)),
                              by = .(region = importer, good)]

  cfg$regional_starts <- starts
  cfg$regional_starts_rmap <- if (!is.null(custom_map)) custom_map else build_region_map()

  cat(sprintf("  Regional starting values loaded: %d (region x product) cells\n",
              nrow(starts)))
  cat(sprintf("  Coverage: sigma range [%.2f, %.2f], gamma range [%.2f, %.2f]\n",
              min(starts$sigma), max(starts$sigma),
              min(starts$gamma), max(starts$gamma)))
  cfg
}


# ===========================================================================
#  LAMBDA CALIBRATION DIAGNOSTIC
#
#  Computes the four criteria from the README for choosing shrinkage
#  lambda empirically:
#    1. Within-pair gamma MAD — should approach Soderbery's 0.125
#    2. Cross-cell variance decomposition R-squared — should approach 0.72
#    3. Share of gamma estimates on the plateau — should be near 0
#    4. Distinctness of Tier 1 vs Tier 3 distributions (KS-style gap)
#
#  Designed to be called on the output of estimate_all_fixed_sigma()
#  for a single lambda value. Typical use:
#
#    for (lam in c(0.01, 0.05, 0.1, 0.2, 0.5)) {
#      cfg_test$shrinkage_lambda <- lam
#      res <- estimate_all_fixed_sigma(cfg_test, prepared_dt = dt_test)
#      diag <- lambda_calibration_diagnostic(res, lambda = lam)
#      print(diag)
#    }
#
#  Targets listed in the return value are the Soderbery benchmarks.
#  Interpretation:
#    - Very low lambda (0.01): weak regularization, high plateau share
#    - Very high lambda (0.5): within-pair MAD collapses (overshrinkage)
#    - Sweet spot: plateau share ~0, within-pair MAD near 0.125,
#      Tier 1 / Tier 3 distributions clearly distinct
# ===========================================================================

#' Compute lambda calibration diagnostic for a single fixed-sigma run.
#'
#' @param results Output of estimate_all_fixed_sigma().
#' @param lambda Scalar lambda value used for the run (for labeling).
#' @param plateau_gamma_cutoff gamma value above which estimates are
#'   considered on the plateau. Default 20 (gamma/(1+gamma) > 0.95).
#' @return data.table with one row of diagnostics. Columns:
#'   lambda, n_estimates, n_pairs, within_pair_mad,
#'   r_squared, plateau_share, tier1_gamma_median, tier3_gamma_median,
#'   tier_distinctness

#' (patch 0211) --pooled-from: what Stage 2 takes over all products, read from the files of a run on all of them. A run on
#' some products alone would take its medians and its tails over those, and its estimates would differ for that reason.
#' @param dir a stage2b folder such as data/derived/stage2b, or NULL.
#' @return NULL, or list(log = one row per sigma-update pass: prior_median_before, prior_median_after, level_sigma;
#'   tails, tails_2a = the lowest and the highest gamma that the last pass of Stage 2b and of Stage 2a kept, NULL where there is no table).
read_pooled <- function(dir) {
  if (is.null(dir)) return(NULL)
  f <- list.files(dir, "_sigma_update_passes[.]csv$", full.names = TRUE); if (length(f) != 1L) stop("--pooled-from: ", dir, " has no *_sigma_update_passes.csv", call. = FALSE)
  x <- data.table::fread(f); need <- c("prior_median_before", "prior_median_after", "level_sigma"); if (length(miss <- setdiff(need, names(x)))) stop("--pooled-from: ", f, " has no column ", paste(miss, collapse = ", "), call. = FALSE)
  x <- x[, need, with = FALSE]; if (!nrow(x) || !all(vapply(x, function(v) all(is.finite(v)), TRUE)) || any(x$level_sigma <= 1)) stop("--pooled-from: ", f, " lacks one of the numbers", call. = FALSE)
  kept <- function(p) { if (!length(p)) return(NULL); d <- as.data.frame(readRDS(p[1L])); if (!all(c("gamma", "trim_reason") %in% names(d))) return(NULL); range(d$gamma[is.na(d$trim_reason) & is.finite(d$gamma)]) }
  at <- function(d, p) list.files(d, p, full.names = TRUE)                                                 # the supply side has a file of its own since v0.17.0
  list(log = x, tails = kept(c(at(dir, "_supply_for_comparison[.]rds$"), at(dir, "_fixed_sigma[.]rds$"))), tails_2a = kept(at(file.path(dir, "..", "stage2a"), "_fixed_sigma[.]rds$")))
}
