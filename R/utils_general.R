#' R/utils_general.R
#'
#' General-purpose utility functions for the trade-elasticities pipeline.
#' These are small, topic-independent helpers used across the estimation
#' layer: reference-exporter selection, BW weighting, a cell-failure
#' indicator, and the optimal-tariff formula.
#'
#' (Renamed from helpers.R during the N+6 R/ conventions pass. The functions
#' were originally extracted from the monolithic feen94_het_baci.R during the
#' May 2026 step-3 refactor.)
#'
#' Exported functions:
#'   choose_reference(dt)                          — pick reference exporter for a market
#'   bw_weight(cusval_t, cusval_lag, T_count)      — BW weights (Soderbery 2018, p.50 fn14)
#'   calendar_lag(dt, value, t, by)                — previous-calendar-year value (fn14's x_{t-1})
#'   finalize_saved_output(x, sort_cols)           — strip volatile attrs + canonical sort for saveRDS
#'   cell_failure(reason)                          — lightweight cell-level failure indicator
#'   optimal_tariff(gamma, sigma, trade_values)    — trade-weighted optimal tariff
#'   import_shares(flows)                          — each exporter's share of a market's imports of a product (patch 0188)
#'   attach_elasticities(dt, shares)               — substitution, demand and supply elasticity under plain names (patch 0188)
#'   stage2_convergence_census(dt)                 — optimizer vs imputed convergence codes (patch 0116)
#'   year_window(dt, minyear, maxyear, col)        — rows inside a year window (patch 0119)
#'   assert_forked_results(res, labels, what)      — stop on lost / errored forked-worker results (patch 0150)
#'   sigma_is_cell_specific(sigma_source)          — does a sigma_source label mean the cell's own sigma? (patch 0163)
#'   paired_gain_cluster_boot(d_a, d_b, cluster)   — paired bootstrap of a median-error gain, resampling clusters (patch 0163)
#'   moment_window_on(cfg)                         — does Stage 2 build its moments from annual x three-year products? (patch 0175)
#'   moment_product(a, b, a_win, b_win)            — one moment column's product, annual or annual x three-year (patch 0175)
#'   without_home(x)                               — text with "~" in place of anyone's home folder (patch 0200)
#'
#' Depends on: none (base R + data.table semantics at call sites)

#' Choose reference exporter within an import market.
#' Selects the largest, most persistent exporter.
choose_reference <- function(dt, rule = "periods_value") {
  # (patch 0105) rule:
  #   "periods_value"  -- most periods, then the largest total value (every release);
  #   "periods_stable" -- most periods, then the least variance of the price
  #                       difference lp_dif (the reference's noise enters every
  #                       other exporter's differenced moments), ties by value;
  #   "value"          -- the largest total value, periods ignored.
  if (is.null(rule)) rule <- "periods_value"
  if (!rule %in% c("periods_value", "periods_stable", "value")) stop("choose_reference(): unknown rule ", rule)
  stats <- dt[, .(n_periods = uniqueN(t),
                   total_value = sum(cusval, na.rm = TRUE),
                   price_var = if ("lp_dif" %in% names(.SD) && sum(is.finite(lp_dif)) >= 2L) stats::var(lp_dif[is.finite(lp_dif)]) else Inf),
              by = exporter, .SDcols = intersect("lp_dif", names(dt))]
  if (rule == "value") return(stats$exporter[which.max(stats$total_value)])
  max_pd <- max(stats$n_periods)
  candidates <- stats[n_periods >= max_pd]
  if (rule == "periods_stable") {
    candidates <- candidates[order(price_var, -total_value)]
    return(candidates$exporter[1])
  }
  candidates$exporter[which.max(candidates$total_value)]
}


#' Compute BW weights (paper p. 50, fn 14).
#' Weight = T^(3/2) * (1/x_t + 1/x_{t-1})^(-1/2)
bw_weight <- function(cusval_t, cusval_lag, T_count) {
  w <- T_count^1.5 * (1 / cusval_t + 1 / cusval_lag)^(-0.5)
  w[is.na(w) | !is.finite(w)] <- 1
  w
}


#' (patch 0175) --stage2-moment-window: which product the second moments are made of.
#'
#' Eqs. (10) and (11) and Stage 1's Feenstra regression are built from averages
#' of products of two differenced series. A unit value is a value over a
#' quantity, so an error in one year's quantity, e_t in logs, is in that year's
#' unit value, and e_t - e_{t-1} in its annual change: the square of a price
#' change then holds 2 Var(e) that the model reads as price variation, which
#' pulls sigma - 1 down. The three-year change around the same year,
#' y_{t+1} - y_{t-2}, holds e_{t+1} - e_{t-2} and shares no term with it, so an
#' annual change times a three-year change has no error term in expectation if
#' the error lasts one year (error with persistence rho leaves a share rho).
#' The moment conditions do not change: supply and demand residuals are linear
#' in the differenced series and uncorrelated at every lead and lag, so those
#' of an annual and of a three-year change are uncorrelated too, with the same
#' coefficients.
#'
#' The product is symmetrised, (a B + A b) / 2 with capitals for the three-year
#' changes, because Stage 1's x2 and Eq. (11)'s columns merge the two orders of
#' a cross term (supply x demand and demand x supply) into one coefficient.
#' The three-year changes are attached by attach_three_year_changes()
#' (R/prepare_data.R); an exporter-year needs four consecutive years to have
#' one. Known truth and BACI: docs/methodology/stage2_country.md, "Noise in
#' unit values".
moment_window_on <- function(cfg) {
  w <- cfg[["stage2_moment_window"]]
  !is.null(w) && length(w) == 1L && !is.na(w) && as.integer(w) == 3L
}

#' @param a,b annual changes; @param a_win,b_win their three-year changes, or
#'   NULL (the default) for the annual x annual product of every release.
moment_product <- function(a, b, a_win = NULL, b_win = NULL) {
  if (is.null(a_win) || is.null(b_win)) return(a * b)
  0.5 * (a * b_win + a_win * b)
}


#' Previous-calendar-year value within a panel (fn 14's x_{t-1}).
#'
#' Returns, for each row, the `value` column at time t-1 located by an
#' explicit calendar match on the `t` column — NOT the previous retained
#' row. This is the lag Soderbery (2018, p. 50, fn 14) actually calls for:
#' x_{t-1} is data (the panel's previous-year customs value), not a
#' retained-row construct. A positional shift() silently substitutes a
#' stale x_{t-2+} whenever the row for t-1 has been filtered out of the
#' table being shifted; this helper is the calendar-correct replacement,
#' intended to be applied to the cell panel BEFORE moment filtering.
#'
#' Rows whose t-1 is not present in `dt` (within their `by` group) get NA;
#' bw_weight() maps NA to weight 1, so such rows fall to the same
#' near-zero-influence path as first rows — no new gap policy is needed.
#'
#' ASSUMES `t` is unique within each `by` group (base::match takes the
#' first hit on duplicates). The prepared panel satisfies this: it is
#' unique on (importer, exporter, good, t), so within one cell the groups
#' are (exporter, t)-unique and one bilateral series is t-unique.
#'
#' @param dt data.frame/data.table containing the `value`, `t`, and `by`
#'   columns. Not modified.
#' @param value Name of the value column. Default "cusval".
#' @param t Name of the integer time column. Default "t".
#' @param by Optional character vector of grouping columns (e.g.
#'   "exporter"). NULL treats dt as a single series.
#' @return Vector aligned to dt's rows: `value` at t-1 within the group,
#'   NA where t-1 is absent.
calendar_lag <- function(dt, value = "cusval", t = "t", by = NULL) {
  vv <- dt[[value]]
  tt <- dt[[t]]
  if (is.null(by)) {
    return(vv[match(tt - 1L, tt)])
  }
  grp <- if (length(by) == 1L) dt[[by]] else
    do.call(paste, c(unclass(dt)[by], sep = "\r"))
  out <- vv  # fully overwritten below: every row index falls in one group
  for (ix in split(seq_along(grp), grp)) {
    out[ix] <- vv[ix][match(tt[ix] - 1L, tt[ix])]
  }
  out
}


#' Finalize an estimator output table for saveRDS.
#'
#' Returns a COPY of x with the volatile attributes stripped (run_meta,
#' timing, failures — wall-clock metadata that made byte-identical data
#' hash differently across runs; see the lambda-sweep anchor
#' adjudication) and rows canonically sorted, so the saved file's sha256
#' certifies content rather than timestamps or parallel completion
#' order. The input object is NOT modified: summary generation reads
#' run_meta from the live object and is unaffected by save order.
#'
#' @param x data.table (or data.frame) estimator output.
#' @param sort_cols Candidate canonical key, applied as the intersection
#'   with names(x) in this order. The production outputs are row-unique
#'   on the surviving key; absent columns are skipped silently.
#' @return A finalized copy, ready for saveRDS.
finalize_saved_output <- function(x,
                                  sort_cols = c("good", "importer",
                                                "exporter")) {
  out <- data.table::copy(x)
  for (a in c("run_meta", "timing", "failures", "trim_flag_census")) {   # patch 0093: the add_trim_flags() census is volatile too
    data.table::setattr(out, a, NULL)
  }
  keys <- intersect(sort_cols, names(out))
  if (length(keys)) data.table::setorderv(out, keys)
  out
}


#' Lightweight failure indicator for cell-level diagnostics.
#' Returned instead of NULL so that estimate_product_fixed_sigma can log the reason.
cell_failure <- function(reason) {
  structure(list(reason = reason), class = "cell_failure")
}


#' Deterministic product subsample for local Stage-2 experiments (patch 0071).
#' Every quantity in prepare_data() is within good, so subsetting the raw cache
#' to the sampled goods BEFORE prepare_data() is exact for Stage 2. Returns the
#' sorted vector of goods to keep; frac = 1 returns all goods.
#' (patch 0166) The product sample of a run, drawn from the whole panel's products.
#'
#' The raw cache carries attr "goods_universe": the products of the whole BACI
#' panel before the year window (prepare_raw_data()). Drawing from it gives two
#' windows the same products; a sampled product with no trade in a window simply
#' has no rows there. Through patch 0165 the draw used the cache's own products,
#' and a window missing one code drew a different sample (the late window of
#' 2026-11-11: 25 of 1,239, sharing 4 products with the early window). A cache
#' written before patch 0166 has no such attribute: the draw then falls back to
#' the cache's products, as before, and says so.
#' @return list(keep, n_universe, n_absent = sampled products with no rows in the
#'   cache, from_universe = TRUE when the attribute was used).
sample_products_universe <- function(raw_cache, frac, seed) {
  universe <- attr(raw_cache, "goods_universe")
  from_universe <- !is.null(universe) && length(universe) > 0L
  if (!from_universe) universe <- raw_cache$good
  universe <- sort(unique(as.character(universe)))
  keep <- sample_products(universe, frac, seed)
  present <- unique(as.character(raw_cache$good))
  list(keep = keep, n_universe = length(universe), n_absent = sum(!keep %in% present), from_universe = from_universe)
}

sample_products <- function(goods, frac, seed) {
  goods <- sort(unique(as.character(goods)))
  if (!is.finite(frac) || frac <= 0 || frac > 1) stop("product sample fraction must be in (0, 1]")
  if (frac >= 1) return(goods)
  n <- max(1L, as.integer(round(length(goods) * frac)))
  set.seed(as.integer(seed))
  sort(sample(goods, n))
}

#' Directly-estimated row predicate for a Stage-2 output (patch 0066,
#' 2026-09-24 fresh-eyes audit). A row's gamma was produced by the
#' optimizer iff its tier is 0/1/2 AND the cell was fitted: the all-Tier-3
#' early return in estimate_importer_product_fixed_sigma() gives the
#' REFERENCE exporter tier 0 with the good-level prior and convergence -1,
#' and `tier < 3` alone let that imputed row pass as an estimate at the three
#' sites that filter on it (opt_tariff, the plateau-fallback recompute in
#' scripts/run_estimation.R, and the tail-trim source in
#' estimate_all_fixed_sigma()). Tier-3 rows of fitted cells carry
#' convergence -1 too, so the rule is simply: tier < 3 and not imputed.
is_estimated_row <- function(tier, convergence) {
  !is.na(tier) & tier < 3L & !(convergence %in% -1L)
}


#' Keep the rows of a panel inside a year window (patch 0119).
#'
#' `maxyear` NULL or NA keeps every year from `minyear` on. Used by
#' scripts/run_estimation.R on the table Stage 1 receives: the raw cache is
#' built over the full window, and through patch 0118 only prepare_data()
#' re-applied --minyear / --maxyear to it (patch 0072), so Stage 1 honoured
#' --minyear (through run_stage1_liml()'s min_year) but never --maxyear -- a
#' 1995-2009 run estimated sigma on data through the cache's last year.
#' Since patch 0189 also on the flows behind the import shares, in the runner
#' and in scripts/add_elasticities.R. Anything else that reads the raw cache
#' for a run should take the run's years from here.
#' Where no year is dropped the table itself comes back, not a copy of it: the
#' cache of the full period is large.
year_window <- function(dt, minyear, maxyear = NULL, col = "year") {
  if (!col %in% names(dt)) stop("year_window(): no column ", col)
  keep <- dt[[col]] >= minyear
  if (!is.null(maxyear) && length(maxyear) == 1L && !is.na(maxyear)) keep <- keep & dt[[col]] <= maxyear
  if (isTRUE(all(keep))) return(dt)
  if (inherits(dt, "data.table")) dt[keep] else dt[keep, , drop = FALSE]
}


#' Optimizer convergence census of a Stage-2 table (patch 0116).
#'
#' estimate_importer_product_fixed_sigma() writes optim()'s own code on every
#' row of a fitted cell -- 0 converged; 1 iteration cap; 10 Nelder-Mead
#' degeneracy; 51 / 52 L-BFGS-B warning / error -- and -1 only on IMPUTED
#' rows: Tier-3 rows, and the reference row (tier 0) of a cell whose
#' non-reference exporters are all Tier 3 (is_estimated_row()). Through patch
#' 0115 the release gates (analysis/gate_v0100.R, analysis/gate_release.R)
#' counted convergence -1 among tier < 3 rows as "optimizer non-convergence":
#' that is the share of those imputed reference rows -- the 0.42% quoted for
#' v0.10.0 and v0.11.0 -- not the optimizer's. This census keeps the two
#' apart. Published rows only (trim_reason NA, or every row without the
#' column). Within a fitted cell every directly estimated row carries the
#' cell's code, so the cell count is the number of fits that did not converge.
#'
#' @param dt a Stage-2 table with importer, good, tier, convergence (and,
#'   optionally, trim_reason and gamma_se_status).
#' @return list: n_rows, n_tier_lt3, n_estimated, n_nonconverged,
#'   share_nonconverged (of directly estimated rows), n_cells_estimated,
#'   n_cells_nonconverged, n_imputed_reference, share_imputed_reference
#'   (of tier < 3 rows: the metric the gates used through patch 0115), n_tier3,
#'   codes_estimated (row counts by code among directly estimated rows),
#'   n_status_non_converged (gamma_se_status "non_converged" among directly
#'   estimated rows; equals n_nonconverged by construction, NA without the
#'   column).
stage2_convergence_census <- function(dt) {
  need <- c("importer", "good", "tier", "convergence")
  miss <- setdiff(need, names(dt))
  if (length(miss)) stop("stage2_convergence_census(): missing columns: ", paste(miss, collapse = ", "))
  pub  <- if ("trim_reason" %in% names(dt)) is.na(dt[["trim_reason"]]) else rep(TRUE, nrow(dt))
  tier <- dt[["tier"]][pub]; conv <- dt[["convergence"]][pub]
  cell <- paste(as.character(dt[["importer"]][pub]), as.character(dt[["good"]][pub]), sep = "\r")
  est  <- is_estimated_row(tier, conv)
  nc   <- est & !(conv %in% 0L)
  lt3  <- !is.na(tier) & tier < 3L
  imp  <- lt3 & conv %in% -1L
  codes <- table(conv[est], useNA = "ifany")
  list(
    n_rows               = sum(pub),
    n_tier_lt3           = sum(lt3),
    n_estimated          = sum(est),
    n_nonconverged       = sum(nc),
    share_nonconverged   = if (any(est)) sum(nc) / sum(est) else NA_real_,
    n_cells_estimated    = length(unique(cell[est])),
    n_cells_nonconverged = length(unique(cell[nc])),
    n_imputed_reference  = sum(imp),
    share_imputed_reference = if (any(lt3)) sum(imp) / sum(lt3) else NA_real_,
    n_tier3              = sum(tier %in% 3L),
    codes_estimated      = as.list(stats::setNames(as.integer(codes), names(codes))),
    n_status_non_converged = if ("gamma_se_status" %in% names(dt))
      sum(dt[["gamma_se_status"]][pub][est] %in% "non_converged") else NA_integer_
  )
}


#' Recompute opt_tariff / opt_tariff_all for every (importer, good) cell over
#' the rows PRESENT in `dt` -- the published-row definition (patch 0081).
#'
#' Through v0.8.2 each cell's opt_tariff was computed inside the cell
#' estimator from all of the cell's rows, BEFORE estimate_all_fixed_sigma()'s
#' 0.5%-per-tail trim removed rows, and only cells touched by the Stage-2a
#' plateau replacement were ever recomputed afterwards. A cell statistic
#' therefore depended on rows the table does not publish: on the shipped
#' v0.8.2 Stage-2b table 27,797 cells (12.0%) carried a value that differs
#' from the published-row value (median relative difference 19.5%, p90 162%)
#' and 1,571 cells stated an optimal tariff above every gamma they publish,
#' which a trade-weighted mean of published gamma cannot do; Stage 2a: 1,766
#' cells (7.0%), 126 impossible. This function is now called once for every
#' cell after the trim (estimate_all_fixed_sigma) and again after the
#' Stage-2a plateau replacement (run_estimation.R), and
#' scripts/recompute_opt_tariff.R applies it to an existing table. It is
#' idempotent: on a table whose values already satisfy the definition it
#' changes nothing.
#'
#' @param dt data.table with importer, good, gamma, sigma, avg_trade, tier,
#'   convergence, opt_tariff, opt_tariff_all; modified by reference.
#' @return invisibly, list(n_cells, n_changed, n_above_gmax_before,
#'   n_above_gmax_after, median_before, median_after) at the cell level.
recompute_opt_tariff <- function(dt) {
  need <- c("importer", "good", "gamma", "sigma", "avg_trade", "tier", "convergence",
            "opt_tariff", "opt_tariff_all")
  miss <- setdiff(need, names(dt))
  if (length(miss)) stop("recompute_opt_tariff(): missing columns: ", paste(miss, collapse = ", "))
  # (patch 0102) published rows only: on a --stage2-trim-action flag table the
  # trimmed rows (trim_reason set) are neither inputs to nor targets of the
  # recompute -- they keep their pre-trim cell values, as the pipeline wrote
  # them. Without a trim_reason column every row is published (identity).
  pub <- if ("trim_reason" %in% names(dt)) is.na(dt$trim_reason) else rep(TRUE, nrow(dt))
  cell_view <- function(d) d[, .(ot = opt_tariff[1], ota = opt_tariff_all[1],
                                 gmax = suppressWarnings(max(gamma, na.rm = TRUE))), by = .(importer, good)]
  before <- cell_view(dt[pub])
  dt[pub, `:=`(
    opt_tariff = {
      est <- is_estimated_row(tier, convergence)
      if (any(est)) optimal_tariff(gamma[est], sigma[est][1], avg_trade[est]) else NA_real_
    },
    opt_tariff_all = optimal_tariff(gamma, sigma[1], avg_trade)
  ), by = .(importer, good)]
  # (patch 0139) opt_tariff_total, the same statistic weighted by total_trade
  if (all(c("total_trade", "opt_tariff_total") %in% names(dt)))
    dt[pub, opt_tariff_total := {
      est <- is_estimated_row(tier, convergence)
      if (any(est)) optimal_tariff(gamma[est], sigma[est][1], total_trade[est]) else NA_real_
    }, by = .(importer, good)]
  after <- cell_view(dt[pub])
  dif <- function(a, b) !((is.na(a) & is.na(b)) | (!is.na(a) & !is.na(b) & abs(a - b) <= 1e-9 * pmax(abs(a), 1)))
  invisible(list(
    n_cells = nrow(after),
    n_changed = sum(dif(before$ot, after$ot) | dif(before$ota, after$ota)),
    n_above_gmax_before = sum(before$ot > before$gmax + 1e-9, na.rm = TRUE),
    n_above_gmax_after  = sum(after$ot > after$gmax + 1e-9, na.rm = TRUE),
    median_before = median(before$ot, na.rm = TRUE),
    median_after  = median(after$ot, na.rm = TRUE)))
}


#' Each exporter's share of an importer's imports of a product (patch 0188).
#' @param flows the trade data the estimation starts from (prepare_raw_data(); of a raw cache, the run's years only:
#'   year_window()): importer, exporter, good and `cusval`, one row per year or one per pair.
#' @return data.table(importer, exporter, good (integers), value, import_share): the value summed over the years, and its
#'   share in the importer's total for the product. The shares of a market add up to 1.
import_shares <- function(flows) {
  f <- data.table::as.data.table(flows)
  miss <- setdiff(c("importer", "exporter", "good", "cusval"), names(f))
  if (length(miss)) stop("import_shares(): missing columns: ", paste(miss, collapse = ", "))
  f <- f[, .(value = sum(cusval, na.rm = TRUE)), by = .(importer, exporter, good)]
  for (k in c("importer", "exporter", "good")) data.table::set(f, j = k, value = as.integer(as.character(f[[k]])))
  f[, import_share := value / sum(value), by = .(importer, good)]
  f[]
}

#' The elasticities of a Stage-2b table under plain names (patch 0188).
#'
#' sigma and gamma are the model's parameters, and neither says by itself what a pair faces: sigma is one number per
#' product, and gamma is an inverse, the larger the less elastic the supply. A column that ends in `_elasticity` is read
#' the same way everywhere: by how many percent a quantity changes when a price changes by 1%, as a positive number.
#'
#'   substitution_elasticity  between the exporters of a product: sigma. One per product.
#'   demand_elasticity        what exporter V faces in importer I's market: sigma - (sigma - 1) * s, with s V's share of
#'                            I's imports of the product and I's spending on them given (Soderbery 2018, Eqs. (1)-(2)):
#'                            near sigma for a small supplier, near 1 for one that supplies nearly everything.
#'   supply_elasticity        what importer I faces from exporter V: 1 / gamma (Eq. (3)).
#'
#' Nothing is estimated here. Within a product demand_elasticity differs because the shares do, and for no other reason;
#' supply_elasticity holds what gamma holds (docs/methodology/stage2_country.md, "The elasticities by pair").
#'
#' @param dt a Stage-2b table with importer, exporter, good, sigma and gamma.
#' @param shares import_shares() of the data behind it; NULL keeps the table's own import_share, for a new sigma.
#' @return a copy that starts with the pair and product, these three, opt_tariff and import_share. NA: demand for a pair
#'   `shares` does not have, supply where gamma is missing.
attach_elasticities <- function(dt, shares = NULL) {
  need <- c("importer", "exporter", "good", "sigma", "gamma", if (is.null(shares)) "import_share"); miss <- setdiff(need, names(dt))
  if (length(miss)) stop("attach_elasticities(): missing columns: ", paste(miss, collapse = ", "))
  x <- data.table::copy(data.table::as.data.table(dt)); int <- function(v) as.integer(as.character(v))
  if (!is.null(shares)) {
    k <- data.table::data.table(importer = int(x$importer), exporter = int(x$exporter), good = int(x$good))
    data.table::set(x, j = "import_share", value = shares[k, on = c("importer", "exporter", "good"), mult = "first"]$import_share)
  }
  data.table::set(x, j = "substitution_elasticity", value = as.numeric(x$sigma))
  data.table::set(x, j = "demand_elasticity", value = x$sigma - (x$sigma - 1) * x$import_share)
  data.table::set(x, j = "supply_elasticity", value = ifelse(x$gamma > 0, 1 / x$gamma, NA_real_))
  data.table::setcolorder(x, intersect(c("importer", "exporter", "good", "substitution_elasticity", "demand_elasticity", "supply_elasticity", "opt_tariff", "import_share"), names(x)))
  x[]
}


#' Trade-weighted optimal tariff across exporters within a cell.
#' Returns NA if no exporter has a valid (positive) gamma and trade value.
optimal_tariff <- function(gamma, sigma, trade_values = NULL) {
  if (is.null(trade_values)) trade_values <- rep(1, length(gamma))
  ok <- gamma > 0 & !is.na(gamma) & trade_values > 0
  if (sum(ok) == 0L) return(NA_real_)
  g <- gamma[ok]; w <- trade_values[ok]
  num <- sum(w * g / (1 + g * sigma))
  den <- sum(w / (1 + g * sigma))
  if (den == 0) NA_real_ else num / den
}


# ---------------------------------------------------------------------------
# boundary_flags(): value-based cap flags for boundary-search optima.
#
# Patch 0031 set sigma_capped / omega_capped from the boundary EDGE label
# alone. hliml_boundary_search() runs a 1-D optimize() ALONG each edge, so
# the free parameter can itself land at (within optimize() tolerance of) its
# own cap -- a corner solution. In the v0.6.0-rc run, 1,934 of 30,056
# boundary cells sat at sigma >= 9.999 without sigma_capped (949 on the
# omega_floor edge, 985 on the omega_cap edge). Downstream consumers filter
# on the flags, so the flags must record the VALUE state; the ROUTE is
# recorded separately in hliml_boundary_edge.
#
# tol = 1e-3 matches the at-cap census definition (sigma >= cap - 1e-3);
# optimize() endpoints land within its convergence tolerance of the cap,
# never exactly on it, so exact equality would undercount corners.
# scripts/patch_stage1_boundary_flags.R sources THIS function to correct
# already-shipped artifacts, so pipeline and patch share one definition.
boundary_flags <- function(edge, sigma, omega, sigma_cap, omega_cap,
                           tol = 1e-3) {
  list(
    sigma_capped = isTRUE(identical(edge, "sigma_cap") ||
                            (!is.na(sigma) && sigma >= sigma_cap - tol)),
    omega_capped = isTRUE(identical(edge, "omega_cap") ||
                            (!is.na(omega) && omega >= omega_cap - tol))
  )
}


# ---------------------------------------------------------------------------
# (patch 0053) The one `%||%` for the whole pipeline. NULL-or-NA semantics --
# the estimator's per-cell lists carry NA for "not computed" as often as
# NULL for "absent", and every call site passes a scalar. Previously
# defined in five files with two different semantics (NULL-only in
# build_config.R / master.R / validate_liml.R / the test helper, NULL-or-NA
# in the Stage-1 wrapper); whichever was sourced last won. R >= 4.4 ships a
# NULL-only base version, which this masks deliberately.
# ---------------------------------------------------------------------------
`%||%` <- function(a, b) if (is.null(a) || (length(a) == 1L && is.na(a))) b else a


#' (patch 0133) Which differenced observations a --t-parity half keeps.
#' A difference at year t uses the levels of t - 1 and t. "odd" / "even" keep
#' t by parity, so every level year (but the ends) enters one odd and one even
#' difference, and a level's measurement error enters both halves' squared
#' moments. "block-a" / "block-b" group level years into blocks of `block`
#' consecutive years from y0 (the first level year), keep the differences
#' whose two levels sit in the same block, and give even-numbered blocks to
#' half a and odd-numbered blocks to half b: no level year is in both halves.
#' The differences that straddle two blocks (one in `block`) are dropped.
t_parity_keep <- function(t, mode, y0 = min(t) - 1L, block = 4L) {
  t <- as.integer(t)
  switch(mode,
         all = rep(TRUE, length(t)),
         odd = t %% 2L == 1L,
         even = t %% 2L == 0L,
         "block-a" = , "block-b" = {
           lo <- (t - 1L - y0) %/% block; hi <- (t - y0) %/% block
           lo == hi & (hi %% 2L) == if (mode == "block-a") 0L else 1L
         },
         stop("t_parity_keep(): unknown mode ", mode))
}

#' (patch 0150) Stop on forked-worker results that were lost or errored.
#'
#' parallel::mclapply() and mcmapply() return NULL for every task of a forked
#' child that died (an out-of-memory kill, a segfault) and a "try-error"
#' object for a task whose function errored -- in both cases with a warning
#' only, and the run goes on. Through v0.11.4 the Stage-2 driver then filed the
#' NULLs under "no estimates" (the same filter a product with no viable cell
#' takes) and Stage 1's rbindlist(fill = TRUE) skipped the NULL cells, so a
#' killed worker produced a shorter table and a run that reported success.
#' Both forked paths now call this on every batch.
#'
#' @param res the list mclapply() / mcmapply(SIMPLIFY = FALSE) returned.
#' @param labels one label per task (product codes, cell keys), for the message.
#' @param what short name of the task kind, for the message.
#' @return invisibly TRUE; stops otherwise.
assert_forked_results <- function(res, labels, what = "task") {
  if (length(res) != length(labels))
    stop(sprintf("%s: the forked workers returned %d results for %d tasks",
                 what, length(res), length(labels)), call. = FALSE)
  lost <- vapply(res, is.null, logical(1))
  err  <- vapply(res, inherits, logical(1), what = "try-error")
  if (!any(lost) && !any(err)) return(invisible(TRUE))
  show <- function(x) paste(utils::head(labels[x], 10L), collapse = ", ")
  first_msg <- if (any(err)) {
    cond <- attr(res[[which(err)[1L]]], "condition")
    if (!is.null(cond)) conditionMessage(cond) else as.character(res[[which(err)[1L]]])
  } else ""
  stop(sprintf(paste0("%s: %d of %d tasks came back NULL from a forked worker (the worker was killed, ",
                      "usually out of memory%s) and %d errored (%s%s). The run is incomplete, not ",
                      "resumable from this state: rerun with fewer cores or more memory."),
               what, sum(lost), length(res), if (any(lost)) paste0(": ", show(lost)) else "",
               sum(err), show(err), if (any(err)) paste0("; first message: ", first_msg) else ""),
       call. = FALSE)
}


#' Does a sigma_source label mean the row's sigma is the cell's own value? (patch 0163)
#'
#' Through v0.11.4 the one such label was "estimated" (the cell's Stage-1 sigma)
#' and every other label carried the single global fallback. Since v0.12.0
#' (--stage2-sigma-update import) a cell's own sigma is the Stage-2 update --
#' "updated_import" (unshrunk) or "updated_import_shrunk" -- "estimated" stays
#' on the few cells that could not be profiled and keep their Stage-1 sigma,
#' and "updated_level" and the "fallback_*" labels carry the level / fallback,
#' one value for every such cell. Three readers tested
#' `sigma_source == "estimated"` for "has its own sigma" and so read a v0.12.0
#' table as 99.9% fallback: the product table's share_cells_own_sigma (0 for
#' nearly every product in the v0.12.0 file), the pillar-1 console line and the
#' fallback-hierarchy census. They read this predicate (or, for the census,
#' the Stage-1 label column) instead.
#'
#' @param sigma_source character vector of sigma_source labels.
#' @return logical vector, FALSE for NA.
sigma_is_cell_specific <- function(sigma_source) {
  sigma_source %in% c("estimated", "updated_import", "updated_import_shrunk")
}


#' Paired bootstrap of a gain in median absolute error, resampling clusters (patch 0163).
#'
#' `d_a` and `d_b` are the absolute errors of two predictors on the same
#' observations; the gain is median(d_a) - median(d_b), positive when b is the
#' closer one. A draw resamples CLUSTERS with replacement and takes every
#' observation of a drawn cluster, as often as the cluster is drawn, so
#' observations that are not independent of one another stay together. With
#' one cluster per observation it is the ordinary paired bootstrap.
#'
#' Why: analysis/sigma_update_window_census.R read the shrinkage gain's
#' interval from a bootstrap over "cell-directions" -- each cell entered
#' twice, once per prediction direction (early -> late and late -> early, the
#' same two numbers read both ways), and the cells of one good were drawn
#' independently although the subsample holds 25 goods. The repo's other A/B
#' readings resample goods (analysis/stage2_reliability.R --boot-goods). The
#' census now reports this interval, clustered by good, beside the old one.
#'
#' @param d_a,d_b absolute errors, same length and order.
#' @param cluster cluster label of each observation (e.g. the good).
#' @param B draws; @param seed RNG seed; @param probs the interval's quantiles.
#' @return list(gain, lo, hi, share_le_0, clusters, draws); lo / hi / share NA
#'   with fewer than two clusters.
paired_gain_cluster_boot <- function(d_a, d_b, cluster, B = 2000L, seed = 1L, probs = c(0.025, 0.975)) {
  if (length(d_a) != length(d_b) || length(cluster) != length(d_a))
    stop("paired_gain_cluster_boot(): d_a, d_b and cluster must have the same length", call. = FALSE)
  ok <- is.finite(d_a) & is.finite(d_b) & !is.na(cluster)
  d_a <- d_a[ok]; d_b <- d_b[ok]; cluster <- as.character(cluster[ok])
  if (!length(d_a)) stop("paired_gain_cluster_boot(): no finite observations", call. = FALSE)
  gain <- stats::median(d_a) - stats::median(d_b)
  idx <- split(seq_along(cluster), cluster); G <- length(idx)
  if (G < 2L) return(list(gain = gain, lo = NA_real_, hi = NA_real_, share_le_0 = NA_real_, clusters = G, draws = 0L))
  set.seed(as.integer(seed))
  bs <- vapply(seq_len(as.integer(B)), function(i) {
    j <- unlist(idx[sample.int(G, G, replace = TRUE)], use.names = FALSE)
    stats::median(d_a[j]) - stats::median(d_b[j])
  }, numeric(1))
  q <- stats::quantile(bs, probs, names = FALSE)
  list(gain = gain, lo = q[1], hi = q[2], share_le_0 = mean(bs <= 0), clusters = G, draws = as.integer(B))
}

#' (patch 0200) What a home folder's path looks like: C:\Users\<name>, /Users/<name>, /home/<name>, /c/Users/<name>, with single,
#' doubled or forward slashes and in any case. A web address with /home/ or /users/ in it is none, nor is a placeholder like <you>.
HOME_FOLDER <- local({
  s <- "(?:\\\\\\\\|\\\\|/)"; name <- "[a-z0-9._-]+(?:(?: [a-z0-9._-]+){1,3}(?=[\\\\/]))?"      # a name with spaces counts where a separator follows
  paste0("(?i)(?:(?<![a-z0-9])[a-z]:", s, "users", s, "|(?<![a-z0-9._~/\\\\-])(?:file://)?(?:(?:/mnt)?/[a-z])?/users/|(?<![a-z0-9._~/\\\\-])(?:file://)?/home/)", name)
})

#' (patch 0200) Text with "~" in place of a home folder. What a run records about itself is public and need not say whose computer it ran on.
#' @param x character. @return character, everything else as it was.
without_home <- function(x) gsub(HOME_FOLDER, "~", x, perl = TRUE)
