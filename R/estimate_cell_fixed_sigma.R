#' R/estimate_cell_fixed_sigma.R
#'
#' Fixed-sigma cell estimation: regional/country gamma at a sigma held
#' fixed from Stage 1, with the penalized Gauss-Newton SE.
#' Extracted from feen94_het_baci.R (lines 2621-3133) at refactor step 3;
#' content identical to the original, only sectioned into its own file.
#'
#' Exported functions:
#'   compute_exporter_dest_counts(dt_g)                                  — destination counts per exporter
#'   classify_exporter_tiers(dt_nonref, exporter_dests, cfg)             — tier classification
#'   compute_penalized_gn_se(d_hat, sigma_val, ...)                      — penalized Gauss-Newton SE
#'   estimate_importer_product_fixed_sigma(imp_dt, focal_importer, ...)  — per importer-product fixed-sigma fit
#'   estimate_product_fixed_sigma(g, dt_g, cfg)                          — per-product fixed-sigma fit
#'
#' Depends on: liml_estimator.R, estimate_cell_homogeneous.R

# ===========================================================================
#  EXPORTER TIER CLASSIFICATION
#
#  Tier 1: Dense — full import + export side estimation.
#  Tier 2: Moderate — import-side only, with shrinkage.
#  Tier 3: Sparse — gamma assigned the good-level prior (built from Stage 2a's estimates).
# ===========================================================================

#' Compute destination counts per exporter for an entire product.
#'
#' Called ONCE per product in estimate_product_fixed_sigma, then
#' passed to each cell. Eliminates redundant scans of all_dt.
#'
#' @param dt_g Full product data.table (all importers).
#' @return data.table with (exporter, n_dests_total).
compute_exporter_dest_counts <- function(dt_g) {
  dt_g[, .(n_dests_total = uniqueN(importer)), by = exporter]
}


#' Classify exporters into estimation tiers.
#'
#' @param dt_nonref Non-reference exporter data for the focal importer.
#' @param exporter_dests Pre-computed data.table with (exporter, n_dests_total).
#' @param cfg Config list.
#' @return data.table with (exporter, tier).
classify_exporter_tiers <- function(dt_nonref, exporter_dests, cfg) {

  # (patch 0125) an absent key takes the value build_config() ships (3 / 2 / 3).
  # Through patch 0124 the fallbacks were 8 / 3 / 5, so a hand-built config that
  # omitted the keys silently ran a stricter tier rule than production -- the
  # absent-key trap of patches 0103 and 0104. `[[ ]]`, not `$`: no prefix match.
  tier1_min_periods <- if (!is.null(cfg[["tier1_min_periods"]])) cfg[["tier1_min_periods"]] else 3L
  tier1_min_dests   <- if (!is.null(cfg[["tier1_min_dests"]]))   cfg[["tier1_min_dests"]]   else 2L
  tier2_min_periods <- if (!is.null(cfg[["tier2_min_periods"]])) cfg[["tier2_min_periods"]] else 3L

  # Periods in focal market per exporter (cheap — just this importer's data)
  imp_stats <- dt_nonref[, .(n_periods = uniqueN(t)),
                          by = exporter]

  # Merge with pre-computed destination counts
  # Subtract 1 for the focal importer (they ship there, so n_dests excludes it)
  stats <- merge(imp_stats, exporter_dests, by = "exporter", all.x = TRUE)
  stats[is.na(n_dests_total), n_dests_total := 0L]
  stats[, n_dests := pmax(n_dests_total - 1L, 0L)]

  stats[, tier := 3L]
  stats[n_periods >= tier2_min_periods, tier := 2L]
  stats[n_periods >= tier1_min_periods & n_dests >= tier1_min_dests, tier := 1L]

  stats[, .(exporter, tier)]
}


# =========================================================================
# Penalized Gauss-Newton SE computation for a fitted cell.
#
# Returns a list of K-vectors:
#   $se     -- SE per parameter, NA if not computable
#   $status -- per-parameter status: "ok", "boundary", "plateau",
#              "singular", "negative_diag"
#   $exposure -- per-parameter count of residual rows contributing to
#                identification (import side + export side)
#
# Formula:  V = (SSR/df) * (J'WJ + lambda * 2*diag(1/theta^2))^{-1}
#
# This is the *correct* SE formula for this estimator. We verified via
# Monte Carlo (see source/monte_carlo_se*.R) that:
#   - The classical sandwich understates by ~30% (residual-Jacobian
#     correlation at the NLS optimum breaks the sandwich approximation)
#   - optim()$hessian is the FULL Hessian including residual*second-deriv
#     terms; using it directly gives 50%-too-large SE on this nonlinear
#     model. We use the Gauss-Newton J'WJ from our analytic Jacobian.
#   - Under shrinkage, the prior's Hessian must be added or the unpenalized
#     GN formula overstates SE by ~30%.
#
# The combined penalized GN formula calibrates within ~7% of empirical
# variability across all tested regimes (worst-regime median calibration
# error +6.7%; see results/pillar3_summary.json).
# =========================================================================
compute_penalized_gn_se <- function(d_hat, sigma_val,
                                    imp_Y_vec, imp_X_mat,
                                    exp_Y, exp_X, exp_jmap,
                                    exp_sig_V, exp_gam_V,
                                    wt_imp_vec, wt_exp,
                                    shrinkage_lambda,
                                    boundary_thresh = 0.01,
                                    plateau_thresh = 5.0,
                                    paper_exact_eq11 = FALSE,
                                    se_form = "sandwich",     # patch 0070: default sandwich
                                    ln_gamma_prior = NA_real_, prior_form = 0L,   # patch 0071
                                    import_constant = FALSE,                      # patch 0071
                                    prior_eps = 0.01) {                           # patch 0074
  # (patch 0069) se_form selects the variance formula; J'WJ is the
  # Gauss-Newton Hessian of the HALF objective (SSR/2 + (lambda/2) sum
  # (ln d - ln g)^2), whose ridge curvature at the prior is lambda / d^2:
  #   legacy    : V = s^2 (J'WJ + 2 lambda/d^2)^-1  (every release through
  #               v0.7.3, reproducer; the 2 double-counts the ridge in half-objective
  #               units -- it happens to approximate the sampling variance
  #               where J'WJ ~ 2 P, the Pillar-3 Monte Carlo regime, and not elsewhere)
  #   posterior : V = s^2 (J'WJ + lambda/d^2)^-1     (consistent curvature;
  #               the posterior-style variance under the ridge as a prior)
  #   sandwich  : V = s^2 A^-1 J'WJ A^-1, A = J'WJ + lambda/d^2  (the sampling
  #               variance of the penalized estimator; -> 0 as the prior
  #               dominates, -> s^2 (J'WJ)^-1 as the data dominate)
  # All three coincide at lambda = 0. gamma_shrink_wt is P/(J'WJ + P) with the
  # same P as the variance formula, so under legacy the data share is
  # 2(1-s)/(2-s) and under posterior/sandwich it is 1 - s.
  se_form <- match.arg(se_form, c("legacy", "posterior", "sandwich"))
  ridge_factor <- if (se_form == "legacy") 2 else 1

  K <- length(d_hat)
  na_result <- list(
    se        = rep(NA_real_, K),
    status    = rep("not_computed", K),
    exposure  = rep(NA_integer_, K),
    shrink_wt = rep(NA_real_, K)
  )
  
  # If Rcpp Jacobian not loaded, can't compute SE
  if (!exists(".het_jac_rcpp_loaded") || !.het_jac_rcpp_loaded) {
    return(na_result)
  }
  
  # Per-parameter boundary/plateau detection (applied per gamma)
  status <- rep("ok", K)
  status[d_hat < boundary_thresh] <- "boundary"
  status[d_hat > plateau_thresh]  <- "plateau"
  
  # Compute residuals and Jacobian
  jac <- tryCatch(
    het_residuals_and_jacobian_fixed_sigma_rcpp(
      d = d_hat, sigma = sigma_val,
      imp_Y = imp_Y_vec, imp_X = imp_X_mat,
      exp_Y = exp_Y, exp_X = exp_X,
      exp_jmap = exp_jmap,
      exp_sig_V = exp_sig_V, exp_gam_V = exp_gam_V,
      wt_imp = wt_imp_vec, wt_exp = wt_exp,
      paper_exact_eq11 = paper_exact_eq11
    ),
    error = function(e) NULL
  )
  if (is.null(jac) || !identical(jac$status, "ok")) return(na_result)
  
  # Per-parameter exposure: count of residual rows that involve each theta.
  # Import side: every import row j (J of them) contributes to gamma_k AND gamma_j+1.
  # Export side: each export row m contributes to one parameter (col_I = exp_jmap[m] - 2)
  J <- length(imp_Y_vec)
  exposure <- integer(K)
  exposure[1L] <- J  # gamma_k gets J import-side rows
  for (j in seq_len(J)) {
    exposure[j + 1L] <- exposure[j + 1L] + 1L  # gamma_j gets 1 import-side row
  }
  # Export-side: tabulate exp_jmap - 1 (1-based theta index)
  exp_col_1based <- exp_jmap - 1L
  exp_col_valid <- exp_col_1based[exp_col_1based >= 1L & exp_col_1based <= K]
  if (length(exp_col_valid) > 0L) {
    tab <- tabulate(exp_col_valid, nbins = K)
    exposure <- exposure + tab
  }
  
  # Build J'WJ from sparse triplets
  JtWJ <- matrix(0, K, K)
  rs <- jac$jac_row + 1L
  cs <- jac$jac_col + 1L
  vs <- jac$jac_val
  ws <- jac$weights
  ord <- order(rs)
  rs <- rs[ord]; cs <- cs[ord]; vs <- vs[ord]
  i <- 1L
  while (i <= length(rs)) {
    cr <- rs[i]; j2 <- i
    while (j2 <= length(rs) && rs[j2] == cr) j2 <- j2 + 1L
    rc <- cs[i:(j2 - 1L)]; rv <- vs[i:(j2 - 1L)]
    for (a in seq_along(rc)) for (b in seq_along(rc)) {
      JtWJ[rc[a], rc[b]] <- JtWJ[rc[a], rc[b]] + ws[cr] * rv[a] * rv[b]
    }
    i <- j2
  }
  
  # (patch 0071) concentrated import constant: demean the import block of the
  # residuals and of J'WJ, and spend one df on it.
  n_imp <- length(imp_Y_vec)
  imp_const_on <- isTRUE(import_constant) && n_imp >= 2L
  if (imp_const_on) {
    wi <- jac$weights[seq_len(n_imp)]; ri <- jac$residuals[seq_len(n_imp)]
    jac$residuals[seq_len(n_imp)] <- ri - sum(wi * ri) / sum(wi)
    mb <- .import_block_means(rs, cs, vs, ws, n_imp, K)
    JtWJ <- JtWJ - mb$sw * tcrossprod(mb$jbar)
  }
  # sigma_hat^2 = weighted SSR / df (using df without prior penalty correction)
  SSR <- sum(jac$weights * jac$residuals^2)
  n_obs <- length(jac$residuals)
  df_resid <- n_obs - K - as.integer(imp_const_on)
  if (df_resid < 1L) {
    return(list(se = rep(NA_real_, K),
                status = rep("insufficient_df", K),
                exposure = exposure,
                shrink_wt = rep(NA_real_, K)))
  }
  sigma2 <- SSR / df_resid
  
  # Prior Hessian: 2 * lambda * diag(1/theta^2) where theta is above boundary
  H_prior <- matrix(0, K, K)
  if (shrinkage_lambda > 0) {
    for (k in seq_len(K)) {
      H_prior[k, k] <- .ridge_curvature(d_hat, shrinkage_lambda, ln_gamma_prior, prior_form, ridge_factor, prior_eps)[k]   # patches 0071/0074
    }
  }
  
  # Effective-shrinkage diagnostic (v0.4.0): per-parameter share of the
  # curvature at the optimum contributed by the prior. 0 = pure data,
  # 1 = pure prior; NA where neither side contributes. Published as
  # gamma_shrink_wt so users can see, cell by cell, how much of gamma
  # is data vs prior -- the binding question for Tier-2 cells.
  d_JtWJ <- diag(JtWJ)
  d_Hp   <- diag(H_prior)
  curv_tot <- d_JtWJ + d_Hp
  shrink_wt <- ifelse(curv_tot > 0, d_Hp / curv_tot, NA_real_)

  V <- tryCatch({
    A_inv <- solve(JtWJ + H_prior)
    if (se_form == "sandwich") sigma2 * (A_inv %*% JtWJ %*% A_inv) else sigma2 * A_inv
  }, error = function(e) NULL)
  if (is.null(V)) {
    return(list(se = rep(NA_real_, K),
                status = rep("singular", K),
                exposure = exposure,
                shrink_wt = shrink_wt))
  }
  
  d_V <- diag(V)
  se <- rep(NA_real_, K)
  for (k in seq_len(K)) {
    if (status[k] != "ok") next  # boundary/plateau: leave SE = NA
    if (is.na(d_V[k]) || d_V[k] <= 0) {
      status[k] <- "negative_diag"
      next
    }
    se[k] <- sqrt(d_V[k])
  }
  
  list(se = se, status = status, exposure = exposure, shrink_wt = shrink_wt)
}


# ===========================================================================
#  FIXED-SIGMA GAMMA ESTIMATION WITH TIERED EXPORT MOMENTS
# ===========================================================================

#' Sensitivity of the fixed-sigma gamma estimate to sigma (implicit-function thm).
#' dgamma/dsigma = -(J'WJ + H)^{-1} J'W (dr/dsigma); dr/dsigma by central FD of the
#' Rcpp residual routine holding gamma fixed. Returns length-K vector (d_hat order),
#' or all-NA on failure. See R/estimate_cell_fixed_sigma.R SE methodology notes.
compute_dgamma_dsigma <- function(d_hat, sigma_val,
                                  imp_Y_vec, imp_X_mat, exp_Y, exp_X, exp_jmap,
                                  exp_sig_V, exp_gam_V, wt_imp_vec, wt_exp,
                                  shrinkage_lambda, delta = 1e-4,
                                  se_form = "sandwich",   # patch 0070: default sandwich
                                  ln_gamma_prior = NA_real_, prior_form = 0L,   # patch 0071
                                  import_constant = FALSE, prior_eps = 0.01,     # patches 0071/0074
                                  paper_exact_eq11 = FALSE) {
  K  <- length(d_hat); na <- rep(NA_real_, K)
  if (!is.finite(sigma_val) || sigma_val <= 1) return(na)
  delta <- min(delta, (sigma_val - 1) / 10)
  JJ <- function(sg) tryCatch(
    het_residuals_and_jacobian_fixed_sigma_rcpp(
      d = d_hat, sigma = sg, imp_Y = imp_Y_vec, imp_X = imp_X_mat,
      exp_Y = exp_Y, exp_X = exp_X, exp_jmap = exp_jmap,
      exp_sig_V = exp_sig_V, exp_gam_V = exp_gam_V,
      wt_imp = wt_imp_vec, wt_exp = wt_exp,
      paper_exact_eq11 = paper_exact_eq11),
    error = function(e) NULL)
  j0 <- JJ(sigma_val)
  if (is.null(j0) || !identical(j0$status, "ok")) return(na)
  r <- j0$jac_row + 1L; c <- j0$jac_col + 1L; v <- j0$jac_val; w <- j0$weights
  A <- matrix(0, K, K)
  for (idx in split(seq_along(r), r)) {
    cc <- c[idx]; vv <- v[idx]; ww <- w[r[idx][1L]]
    for (a in seq_along(cc)) for (b in seq_along(cc))
      A[cc[a], cc[b]] <- A[cc[a], cc[b]] + ww * vv[a] * vv[b]
  }
  n_imp <- length(imp_Y_vec); imp_const_on <- isTRUE(import_constant) && n_imp >= 2L
  if (imp_const_on) { mb <- .import_block_means(r, c, v, w, n_imp, K); A <- A - mb$sw * tcrossprod(mb$jbar) }   # patch 0071
  diag(A) <- diag(A) + .ridge_curvature(d_hat, shrinkage_lambda, ln_gamma_prior, prior_form,
                                        if (identical(se_form, "legacy")) 2 else 1, prior_eps)   # patches 0069/0071/0074
  jp <- JJ(sigma_val + delta); jm <- JJ(sigma_val - delta)
  if (is.null(jp) || is.null(jm) ||
      !identical(jp$status, "ok") || !identical(jm$status, "ok")) return(na)
  drds <- (jp$residuals - jm$residuals) / (2 * delta)
  g <- numeric(K)
  for (t in seq_along(r)) g[c[t]] <- g[c[t]] + w[r[t]] * v[t] * drds[r[t]]
  if (imp_const_on) { wi <- w[seq_len(n_imp)]; drbar <- sum(wi * drds[seq_len(n_imp)]) / sum(wi); g <- g - mb$sw * mb$jbar * drbar }   # patch 0071
  as.numeric(tryCatch(-solve(A, g), error = function(e) na))
}

#' Cell-level robustness screen for gamma under sigma uncertainty.
#' FALSE if sigma itself is clamped (adjust == 4), sigma_se non-finite, the
#' sigma band reaches the sigma=1 pole, or propagation more than
#' INFL_THRESH-folds any SE.
#' B9 NOTE (v0.3.0): previously failed adjust == 5 too. Under the new
#' adjust semantics code 5 means omega alone was capped while sigma is an
#' interior Step-2 estimate carrying a valid SE, so those cells are now
#' screened on the merits (pole distance + inflation) instead of
#' auto-failed.
assess_sigma_robust <- function(sigma_hat, sigma_se, adjust, se_cond, se_prop,
                                K_POLE = 2.5, INFL_THRESH = 2.0, eps = 1e-6) {
  if (isTRUE(adjust == 4L))                     return(FALSE)
  if (!is.finite(sigma_se))                     return(FALSE)
  if (sigma_hat - K_POLE * sigma_se <= 1 + eps) return(FALSE)
  ok <- is.finite(se_cond) & se_cond > 0 & is.finite(se_prop)
  if (any(ok)) {
    infl <- sqrt(se_cond[ok]^2 + se_prop[ok]^2) / se_cond[ok]
    if (any(infl > INFL_THRESH)) return(FALSE)
  }
  TRUE
}

# -----------------------------------------------------------------------------
# Analytic gradient of het_obj_fixed_sigma() (patch 0028, v0.6.0-rc)
#
#   obj(d) = sum_rows w_r r_r(d)^2 + lambda * sum_{i: d_i > floor} (ln d_i - ln g)^2
#   grad_c = 2 * sum_rows w_r r_r dr_r/dd_c + 2 lambda (ln d_c - ln g)/d_c [d_c > floor]
#   with floor = 1e-5 (legacy) or 0 (cfg$stage2_ridge_domain == "all", patch 0068)
#
# dr/dd comes from the same Rcpp Jacobian the SEs use
# (het_residuals_and_jacobian_fixed_sigma_rcpp: 0-based sparse triplets,
# jac_val = d residual / d gamma, weights indexed by row). Verified against
# numDeriv::grad to ~1e-8 relative in tests/testthat/test-stage2-gradient.R.
# Opt-in via cfg$stage2_gradient == "analytic" (CLI --stage2-gradient): with
# a gradient the L-BFGS-B iterates differ from the finite-difference path, so
# the default stays "numeric" to keep v0.5.x Stage 2b bit-identical.
# -----------------------------------------------------------------------------
het_grad_fixed_sigma <- function(d, sigma, imp_Y, imp_X, exp_Y, exp_X, exp_jmap,
                                 exp_sig_V, exp_gam_V, wt_imp, wt_exp,
                                 ln_gamma_prior, shrinkage_lambda,
                                 paper_exact_eq11 = FALSE,
                                 ridge_all_coords = TRUE,     # patch 0070: default all
                                 prior_form = 0L,             # patch 0071: 0 log, 1 level, 2 share; 0074: 3 shiftlog
                                 import_constant = FALSE,     # patch 0071: concentrated constant
                                 prior_eps = 0.01) {          # patch 0074
  K <- length(d)
  if (sigma <= 1 || any(d <= 0)) return(rep(0, K))   # objective is a flat 1e12 there
  jac <- tryCatch(
    het_residuals_and_jacobian_fixed_sigma_rcpp(
      d = d, sigma = sigma, imp_Y = imp_Y, imp_X = imp_X,
      exp_Y = exp_Y, exp_X = exp_X, exp_jmap = exp_jmap,
      exp_sig_V = exp_sig_V, exp_gam_V = exp_gam_V,
      wt_imp = wt_imp, wt_exp = wt_exp, paper_exact_eq11 = paper_exact_eq11),
    error = function(e) NULL)
  if (is.null(jac) || !identical(jac$status, "ok")) return(rep(0, K))
  rs <- jac$jac_row + 1L; cs <- jac$jac_col + 1L
  # (patch 0071) concentrated import constant: d/dd sum w (r - rbar)^2 =
  # 2 sum w (r - rbar) dr/dd (the drbar/dd term vanishes since sum w (r - rbar) = 0)
  n_imp <- length(imp_Y)
  if (isTRUE(import_constant) && n_imp >= 2L) {
    wi <- jac$weights[seq_len(n_imp)]; ri <- jac$residuals[seq_len(n_imp)]
    jac$residuals[seq_len(n_imp)] <- ri - sum(wi * ri) / sum(wi)
  }
  contrib <- 2 * jac$weights[rs] * jac$residuals[rs] * jac$jac_val
  g <- numeric(K)
  if (length(contrib)) {
    agg <- rowsum(contrib, cs)
    g[as.integer(rownames(agg))] <- agg[, 1]
  }
  if (shrinkage_lambda > 0 && !is.na(ln_gamma_prior)) {
    if (prior_form == 1L) {                                                     # patch 0071 level
      gp <- exp(ln_gamma_prior); g <- g + 2 * shrinkage_lambda * (d - gp) / gp^2
    } else if (prior_form == 2L) {                                              # patch 0071 share
      gp <- exp(ln_gamma_prior); g <- g + 2 * shrinkage_lambda * (d / (1 + d) - gp / (1 + gp)) / (1 + d)^2
    } else if (prior_form == 3L) {                                              # patch 0074 shiftlog
      gp <- exp(ln_gamma_prior); g <- g + 2 * shrinkage_lambda * (log(d + prior_eps) - log(gp + prior_eps)) / (d + prior_eps)
    } else {
      sel <- d > (if (ridge_all_coords) 0 else 1e-5)   # patch 0068: match the objective's domain
      g[sel] <- g[sel] + 2 * shrinkage_lambda * (log(d[sel]) - ln_gamma_prior) / d[sel]
    }
  }
  g
}

#' (patch 0180) L-BFGS-B over ln gamma with the exact gradient, for --stage2-gradient log. Same objective, start and bounds as
#' the search in gamma. In gamma the exporters of one cell differ in scale by orders of magnitude (the ridge's curvature goes with
#' 1 / gamma^2), and with finite differences the search stops short of the optimum at both ends, mostly with code 0, once the ridge
#' is weak. In ln gamma the ridge is a parabola and the scales are alike: a few dozen steps end at the optimum. A search that the
#' line search gives up on (code 52) is taken up again from its own point, up to three times.
#' @param start,lower gamma vectors; @param ... the arguments of het_obj_fixed_sigma() after d.
#' @return optim()'s list with par in gamma; NULL on an error, which the caller treats as a failed fit.
optim_ln_gamma <- function(start, lower, maxit, ...) {
  f <- function(x) het_obj_fixed_sigma(exp(x), ...)
  g <- function(x) { d <- exp(x); het_grad_fixed_sigma(d, ...) * d }
  lo <- log(lower); x <- pmax(log(start), lo); o <- NULL; n <- c(0L, 0L)
  for (k in 0:3) {
    o <- tryCatch(stats::optim(x, f, g, method = "L-BFGS-B", lower = lo, control = list(maxit = maxit, factr = 1e5)), error = function(e) NULL)
    if (is.null(o)) return(NULL)
    n <- n + o$counts; if (o$convergence == 0L) break
    x <- o$par
  }
  o$counts <- n; o$par <- pmax(exp(o$par), lower); o
}

# (patch 0071) ridge curvature per prior form, half-objective units times
# `factor` (2 under the legacy SE form, 1 otherwise): log lambda/d^2,
# level lambda/g^2, share lambda/(1+d)^4 (Gauss-Newton: s'(d)^2).
#' (patch 0132) The cell scaling of --stage2-ridge-scale cell: returns the
#' factor every row weight is multiplied by (1 / s2, s2 = 2 * ybar^2 / tbar,
#' the noise variance of a time-averaged squared shock) and the lambda that
#' replaces the shipped one (1 / tau2).
.ridge_cell_scale <- function(wt, imp_y, n_periods, tau2) {
  if (is.null(tau2) || length(tau2) != 1L || !is.finite(tau2) || tau2 <= 0)
    stop("--stage2-ridge-scale cell needs --stage2-ridge-tau2 > 0", call. = FALSE)
  ok <- is.finite(wt) & wt > 0 & is.finite(imp_y) & is.finite(n_periods) & n_periods > 0
  if (!any(ok)) return(list(factor = 1, lambda = 1 / tau2, s2 = NA_real_))
  ybar <- sum(wt[ok] * imp_y[ok]) / sum(wt[ok])
  tbar <- sum(wt[ok] * n_periods[ok]) / sum(wt[ok])
  s2 <- 2 * ybar^2 / tbar
  if (!is.finite(s2) || s2 <= 0) return(list(factor = 1, lambda = 1 / tau2, s2 = NA_real_))
  list(factor = 1 / s2, lambda = 1 / tau2, s2 = s2)
}

.ridge_curvature <- function(d_hat, shrinkage_lambda, ln_gamma_prior, prior_form, factor, prior_eps = 0.01) {
  K <- length(d_hat); out <- numeric(K)
  if (!(shrinkage_lambda > 0)) return(out)
  if (prior_form == 1L) { gp <- exp(ln_gamma_prior); out[] <- factor * shrinkage_lambda / gp^2 }
  else if (prior_form == 2L) out <- factor * shrinkage_lambda / (1 + d_hat)^4
  else if (prior_form == 3L) out <- factor * shrinkage_lambda / (d_hat + prior_eps)^2   # patch 0074 shiftlog
  else { ok <- d_hat > 1e-8; out[ok] <- factor * shrinkage_lambda / d_hat[ok]^2 }
  out
}
# (patch 0071) weighted column means of the Jacobian over the import rows,
# from the sparse triplets: J'WJ of the demeaned block = J'WJ - sw * Jbar Jbar'.
.import_block_means <- function(rs, cs, vs, ws, n_imp, K) {
  sel <- rs <= n_imp; sw <- sum(ws[seq_len(n_imp)])
  jbar <- numeric(K)
  if (any(sel)) { agg <- rowsum(ws[rs[sel]] * vs[sel], cs[sel]); jbar[as.integer(rownames(agg))] <- agg[, 1] / sw }
  list(sw = sw, jbar = jbar)
}


estimate_importer_product_fixed_sigma <- function(imp_dt, focal_importer,
                                                   all_dt, cfg,
                                                   exporter_dests = NULL,
                                                   exp_lookup = NULL,
                                                   return_moments = FALSE,
                                                   exp_table = NULL) {   # patch 0180: export_moment_table() of the product

  dt <- imp_dt[importer == focal_importer]
  n_exp <- uniqueN(dt$exporter)
  max_pd <- dt[, max(period_count)]

  if (n_exp < cfg$min_exporters || max_pd < cfg$min_periods)
    return(cell_failure("insufficient_data"))

  # --- Look up pre-estimated sigma ---
  g_code <- imp_dt$good[1]
  sigma_val <- NA_real_
  if (!is.null(cfg$sigma_lookup)) {
    match_row <- cfg$sigma_lookup[importer == focal_importer & good == g_code]
    if (nrow(match_row) > 0L) sigma_val <- match_row$sigma[1]
  }
  # (patch 0090) remember whether the cell's sigma is the fallback: a fallback
  # sigma has no Stage-1 SE or adjust code of its own, so the propagation
  # block below must not read whatever the lookups hold for the cell.
  sigma_is_fallback <- is.na(sigma_val) || sigma_val <= 1
  if (sigma_is_fallback) {
    sigma_val <- if (!is.null(cfg$sigma_fallback)) cfg$sigma_fallback else
      return(cell_failure("no_sigma_estimate"))
  }

  # --- Look up shrinkage prior ---
  ln_gamma_prior <- NA_real_
  shrinkage_lambda <- if (!is.null(cfg$shrinkage_lambda)) cfg$shrinkage_lambda else 0
  if (shrinkage_lambda > 0 && !is.null(cfg$shrinkage_priors)) {
    prior_row <- cfg$shrinkage_priors[good == g_code]
    if (nrow(prior_row) > 0L) ln_gamma_prior <- prior_row$ln_gamma_prior[1]
  }

  # G1 (v0.4.1): corrected Eq. (11) x5/x6 signs are the default. Set
  # cfg$paper_exact_eq11 <- TRUE to reproduce the printed-equation
  # (v0.4.0) behaviour for comparison runs.
  pe11 <- isTRUE(cfg$paper_exact_eq11)
  # patch 0028: analytic gradient for the L-BFGS-B step (opt-in; needs the
  # Rcpp Jacobian to be loaded in this process/worker).
  use_grad <- identical(cfg$stage2_gradient, "analytic") &&
    exists("het_residuals_and_jacobian_fixed_sigma_rcpp", mode = "function")
  grad_fn <- if (use_grad) het_grad_fixed_sigma else NULL
  # patch 0180: the search in ln gamma with the same exact gradient ("log").
  in_logs <- identical(cfg$stage2_gradient, "log")
  if (in_logs && !exists("het_residuals_and_jacobian_fixed_sigma_rcpp", mode = "function"))
    stop("--stage2-gradient log needs the compiled Jacobian (src/het_obj_fixed_sigma_jacobian_rcpp.cpp)", call. = FALSE)
  # patch 0068/0070: domain of the log-ridge penalty. "all" (v0.7.4 default,
  # and the rule for an absent key) penalizes every coordinate; "legacy"
  # (every release through v0.7.3) penalized only coordinates above 1e-5 and
  # left the band down to the 1e-6 optimizer bound penalty-free -- the hole
  # that parked 16.6% of directly estimated rows at the floor. CLI
  # --stage2-ridge-domain.
  ridge_all <- !identical(cfg$stage2_ridge_domain, "legacy")
  # patch 0069/0070: variance formula for gamma_se / gamma_shrink_wt /
  # dgamma_dsigma. "sandwich" (v0.7.4 default, and the rule for an absent
  # key), "posterior", "legacy" (every release through v0.7.3). CLI
  # --stage2-se. Points, routing and tiers are identical across forms.
  se_form <- if (is.null(cfg$stage2_se)) "sandwich" else cfg$stage2_se
  # patch 0071 (v0.8.0 experiment infrastructure; all default-off):
  prior_code <- switch(if (is.null(cfg[["stage2_prior"]])) "log" else cfg[["stage2_prior"]], log = 0L, level = 1L, share = 2L, shiftlog = 3L)
  prior_eps  <- if (is.null(cfg$stage2_prior_eps)) 0.01 else as.numeric(cfg$stage2_prior_eps)   # patch 0074
  stage2_maxit <- if (is.null(cfg$stage2_maxit)) 5000L else as.integer(cfg$stage2_maxit)   # patch 0075: absent == 5000 (v0.8.1)
  ref_moment_on <- !identical(cfg$stage2_ref_export_moment, "off")   # patch 0073: absent == on (v0.8.0)
  imp_const_cfg <- !identical(cfg$stage2_import_constant, "off")     # patch 0073: absent == on (v0.8.0)
  # patch 0077/0080: rule for the Nelder-Mead fallback. "best" (v0.8.3
  # default, and the rule for an absent key) keeps whichever of the two
  # results has the lower objective (ties -> L-BFGS-B); "legacy" (every
  # release through v0.8.2) lets the NM result REPLACE the L-BFGS-B result
  # whatever its objective value. Either way the cell
  # records both outcomes (attr "fallback"), collected by
  # estimate_product_fixed_sigma() -> estimate_all_fixed_sigma() into
  # <prefix>_stage2_fallbacks.csv, so a run can be censused for cells whose
  # published point is the NM one. CLI --stage2-fallback.
  fb_rule <- if (is.null(cfg$stage2_fallback)) "best" else cfg$stage2_fallback

  # Post-v0.4.1 audit, deferred BW-lag item: under bw_lag = "calendar" the
  # fn-14 lag is attached HERE, on the pre-filter cell panel, so the
  # cell-level row drops below (reference join, moment-NA filter) cannot
  # stale it into an x_{t-2+}. Rows whose calendar t-1 is absent from the
  # panel get NA -> bw_weight()'s weight-1 fallback. Under "legacy"
  # (reproduces published v0.4.x output bit-for-bit; the CLI default
  # before v0.5.0, still the absent-key behaviour) the positional shift
  # at the weights block below runs unchanged. See build_config.R for
  # the v0.5.0 default-flip record and the absent-key rule.
  bw_lag_calendar <- identical(cfg$bw_lag, "calendar")
  # (patch 0091) "raw": the lag is the cusval_lag column prepare_data()
  # attaches from the pre-differencing panel (x_{t-1} as data, including the
  # first differenced observation of every run); nothing is recomputed here.
  bw_lag_raw <- identical(cfg$bw_lag, "raw")
  if (bw_lag_raw && !"cusval_lag" %in% names(dt))
    stop("bw_lag = 'raw' needs the cusval_lag column prepare_data() attaches (patch 0091)")
  if (bw_lag_calendar) {
    dt[, cusval_lag := calendar_lag(dt, value = "cusval", t = "t",
                                    by = "exporter")]
  }

  # --- Reference-differencing and import-side moments ---
  ref_exporter <- choose_reference(dt, cfg[["stage2_reference_rule"]])   # patch 0105: absent == periods_value
  ref_vals <- dt[exporter == ref_exporter,
                 .(t, ref_ls_dif = ls_imp_dif, ref_lp_dif = lp_dif)]
  dt <- ref_vals[dt, on = "t"]
  dt <- dt[!is.na(ref_ls_dif) & !is.na(ref_lp_dif)]
  dt[, `:=`(Dk_lp = lp_dif - ref_lp_dif, Dk_ls = ls_imp_dif - ref_ls_dif)]
  dt[, `:=`(imp_y = Dk_lp^2, imp_x1 = Dk_ls^2, imp_x2 = Dk_ls * Dk_lp,
            imp_x3 = Dk_ls * lp_dif, imp_x4 = Dk_ls * ref_lp_dif,
            imp_x5 = Dk_lp * ref_lp_dif)]
  dt <- dt[!is.na(imp_y) & !is.na(imp_x1) & !is.na(imp_x2)]
  dt_nonref <- dt[exporter != ref_exporter]
  if (nrow(dt_nonref) == 0L) return(cell_failure("no_nonref_exporters"))
  # (patch 0175) --stage2-moment-window 3: the six columns above become annual x
  # three-year products, on the rows where the exporter and the reference both
  # have a three-year change. The reference exporter is the one every release
  # picks. An exporter left without such a row stays in the cell as Tier 3, as
  # an exporter with too few years does; it does not vanish from the table.
  no_window_exp <- NULL
  if (moment_window_on(cfg)) {
    if (!all(c("lp_win", "ls_imp_win") %in% names(dt_nonref)))
      stop("stage2_moment_window = 3 needs the lp_win / ls_imp_win columns prepare_data() attaches (patch 0175)")
    ref_win <- dt[exporter == ref_exporter, .(t, ref_ls_win = ls_imp_win, ref_lp_win = lp_win)]
    dt_nonref <- ref_win[dt_nonref, on = "t"]
    dt_nonref[, `:=`(Dk_lp_win = lp_win - ref_lp_win, Dk_ls_win = ls_imp_win - ref_ls_win)]
    dt_nonref[, `:=`(imp_y  = moment_product(Dk_lp, Dk_lp, Dk_lp_win, Dk_lp_win),
                     imp_x1 = moment_product(Dk_ls, Dk_ls, Dk_ls_win, Dk_ls_win),
                     imp_x2 = moment_product(Dk_ls, Dk_lp, Dk_ls_win, Dk_lp_win),
                     imp_x3 = moment_product(Dk_ls, lp_dif, Dk_ls_win, lp_win),
                     imp_x4 = moment_product(Dk_ls, ref_lp_dif, Dk_ls_win, ref_lp_win),
                     imp_x5 = moment_product(Dk_lp, ref_lp_dif, Dk_lp_win, ref_lp_win))]
    no_window_exp <- unique(dt_nonref$exporter)
    dt_nonref <- dt_nonref[!is.na(imp_y) & !is.na(imp_x1) & !is.na(imp_x2)]
    no_window_exp <- setdiff(no_window_exp, unique(dt_nonref$exporter))
  }

  # --- Tier classification (using pre-computed destination counts) ---
  if (is.null(exporter_dests)) {
    exporter_dests <- compute_exporter_dest_counts(all_dt)
  }
  tiers <- classify_exporter_tiers(dt_nonref, exporter_dests, cfg)
  if (length(no_window_exp)) tiers <- rbind(tiers, data.table(exporter = no_window_exp, tier = 3L))   # patch 0175

  tier1_exp <- tiers[tier == 1L, exporter]
  tier2_exp <- tiers[tier == 2L, exporter]
  tier3_exp <- tiers[tier == 3L, exporter]

  # Exporters to estimate: Tier 1 first, then Tier 2
  # (ordering matters for exp_jmap alignment)
  est_exporters <- c(tier1_exp, tier2_exp)
  if (length(est_exporters) == 0L) {
    # All exporters are Tier 3 — assign from prior only
    if (is.na(ln_gamma_prior)) return(cell_failure("all_tier3_no_prior"))
    gamma_prior <- exp(ln_gamma_prior)
    all_exp <- c(tiers$exporter, ref_exporter)
    # (patch 0066) Full Stage-2b schema on the early-return rows. Before,
    # this branch returned only the eight core columns, so rbindlist(fill)
    # left gamma_se_status / sigma_robust NA: the rows were counted as
    # "unflagged" rather than Tier-3-imputed in results/stage2b_summary.json
    # (63,762 rows on v0.7.3 -- the sigma_robust.tier3_na minus
    # se_status.tier3_prior gap), and the reference row (tier 0, prior gamma)
    # passed the `tier < 3` filter in the opt_tariff block as if estimated.
    # Every row here is assigned the prior outright: label it so. The
    # reference keeps tier 0 (its role) and convergence -1 (imputed);
    # is_estimated_row() in R/utils_general.R reads both.
    n_all <- length(all_exp)
    return(data.table(
      importer        = focal_importer, exporter = all_exp,
      sigma           = sigma_val, gamma = gamma_prior,
      gamma_se        = NA_real_, gamma_se_total = NA_real_,
      sigma_robust    = NA, sigma_se = NA_real_, dgamma_dsigma = NA_real_,
      gamma_se_status = "tier3_prior",
      gamma_exposure  = NA_integer_, gamma_shrink_wt = NA_real_,
      ref_exporter    = ref_exporter, convergence = -1L,
      obj_value       = NA_real_, tier = c(tiers$tier, 0L)
    ))
  }

  # --- BW weights ---
  # calendar mode: cusval_lag already attached on the pre-filter panel.
  setorder(dt_nonref, exporter, t)
  if (!bw_lag_calendar && !bw_lag_raw) {   # legacy: positional shift on the retained rows
    dt_nonref[, cusval_lag := shift(cusval, 1L), by = exporter]
  }
  dt_nonref[, bw_w := bw_weight(cusval, cusval_lag, period_count)]

  # --- Import-side moments for estimated exporters only ---
  imp_moments <- dt_nonref[exporter %in% est_exporters,
    lapply(.SD, weighted.mean, w = bw_w, na.rm = TRUE),
    by = exporter,
    .SDcols = c("imp_y","imp_x1","imp_x2","imp_x3","imp_x4","imp_x5")]

  # Force ordering: Tier 1 first, then Tier 2
  imp_moments[, tier_order := match(exporter, est_exporters)]
  setorder(imp_moments, tier_order)
  imp_moments[, tier_order := NULL]

  J <- nrow(imp_moments)
  if (J < 1L) return(cell_failure("no_valid_moments"))

  exporter_order <- imp_moments$exporter
  N_tier1 <- sum(exporter_order %in% tier1_exp)

  imp_Y_vec  <- imp_moments$imp_y
  imp_X_mat  <- as.matrix(imp_moments[, .(imp_x1,imp_x2,imp_x3,imp_x4,imp_x5)])
  wt_imp_vec <- compute_exporter_weights(dt_nonref, exporter_order, cfg)

  # --- Export-side moments for Tier 1 only ---
  # (patch 0165) return_moments = "import": the sigma profile reads the import
  # block only, so the export moments (the expensive part of a cell) are not
  # built; the cell is treated as having none, which nothing it returns uses.
  import_only <- identical(return_moments, "import")
  gv_counts_cell <- c(exporter = 0L, regional = 0L, default = 0L)         # patch 0085
  export_rows <- function(ex) if (!is.null(exp_table)) export_moments_of(exp_table, ex, focal_importer) else
    build_export_moments(ex, focal_importer, all_dt, cfg, exp_lookup = exp_lookup)                       # patch 0180
  if (N_tier1 > 0L && !import_only) {
    exp_mom <- export_rows(exporter_order[1:N_tier1])
    if (!is.null(exp_mom$gv_counts)) gv_counts_cell <- gv_counts_cell + exp_mom$gv_counts   # patch 0085 (the list is rebuilt below)
    # Align export-side weights with import-side weighting scheme.
    # exp_jmap[m] = j_idx + 2 where j_idx is the position within
    # exporter_order[1:N_tier1], so exp_jmap[m] - 2 is a valid index
    # into wt_imp_vec (Tier 1 exporters occupy positions 1:N_tier1).
    if (exp_mom$M > 0L) {
      exp_mom$wt_exp <- wt_imp_vec[exp_mom$jmap - 2L]
    }
  } else {
    exp_mom <- list(exp_Y = numeric(0), exp_X = matrix(nrow=0, ncol=9),
                    jmap = integer(0), sig_V = numeric(0),
                    gam_V = numeric(0), wt_exp = numeric(0), M = 0L)
  }
  # (patch 0071) --stage2-ref-export-moment on: the reference exporter's own
  # Eq. (11) hyperbola (Soderbery Fig. 1, Exports(s_ikg)) as one more export
  # row, mapped to gamma_k (jmap = 2 -> column 0). Its row weight is the
  # largest import-row weight (the reference is the largest exporter by
  # construction). Without it gamma_k is identified only through the X3/X4
  # cross-terms and the prior.
  if (ref_moment_on && !import_only) {
    ref_mom <- tryCatch(export_rows(ref_exporter), error = function(e) NULL)
    if (!is.null(ref_mom) && !is.null(ref_mom$gv_counts)) gv_counts_cell <- gv_counts_cell + ref_mom$gv_counts   # patch 0085
    if (!is.null(ref_mom) && isTRUE(ref_mom$M == 1L)) {
      exp_mom <- list(exp_Y = c(ref_mom$exp_Y, exp_mom$exp_Y),
                      exp_X = rbind(ref_mom$exp_X, exp_mom$exp_X),
                      jmap  = c(2L, exp_mom$jmap),
                      sig_V = c(ref_mom$sig_V, exp_mom$sig_V),
                      gam_V = c(ref_mom$gam_V, exp_mom$gam_V),
                      wt_exp = c(if (length(wt_imp_vec)) max(wt_imp_vec) else 1, exp_mom$wt_exp),
                      M = exp_mom$M + 1L)
    }
  }
  imp_const <- imp_const_cfg && exp_mom$M >= 2L   # identified only with >= 2 export rows

  # (patch 0132) --stage2-ridge-scale cell: the data term in units of its own
  # noise, so the log ridge's weight no longer scales with the fourth power of
  # the cell's price volatility. Every row weight is divided by the noise
  # variance of a time-averaged squared shock, 2 * ybar^2 / tbar (ybar the
  # weighted mean import moment imp_y, tbar the weighted mean number of
  # differenced periods behind a row), and lambda becomes the prior precision
  # 1 / tau^2 of ln gamma around the product prior. Default "none": unchanged.
  if (identical(cfg[["ridge_scale"]], "cell")) {
    rs <- .ridge_cell_scale(wt_imp_vec, imp_Y_vec, dt_nonref[exporter %in% exporter_order, .N, by = exporter][match(exporter_order, exporter)]$N,
                            cfg[["ridge_tau2"]])
    wt_imp_vec <- wt_imp_vec * rs$factor
    if (exp_mom$M > 0L) exp_mom$wt_exp <- exp_mom$wt_exp * rs$factor
    shrinkage_lambda <- rs$lambda
  }

  # --- Optimization: gamma only ---
  gam_init <- cfg$gamma_start
  if (!is.null(cfg$regional_starts)) {
    imp_region <- focal_importer
    if (!is.null(cfg$regional_starts_rmap))
      imp_region <- assign_regions(focal_importer, cfg$regional_starts_rmap)
    match_row <- cfg$regional_starts[region == imp_region & good == g_code]
    if (nrow(match_row) > 0L) gam_init <- match_row$gamma[1]
  }

  # (patch 0152) the sigma-update profile (R/sigma_update.R) needs the cell's
  # moments, weights and settings without the optimisation: return them here
  # and stop. Default FALSE: the path below is unchanged. (patch 0165) "import":
  # the same, without the export moments (exp_mom is then the empty list).
  if (isTRUE(return_moments) || import_only) {
    return(list(imp_Y = imp_Y_vec, imp_X = imp_X_mat, wt_imp = wt_imp_vec, exp_mom = exp_mom,
                sigma = sigma_val, sigma_is_fallback = sigma_is_fallback,
                ref_exporter = ref_exporter, exporter_order = exporter_order, J = J, n_tier1 = N_tier1,
                ln_gamma_prior = ln_gamma_prior, paper_exact_eq11 = pe11, ridge_all_coords = ridge_all,
                prior_form = prior_code, import_constant = imp_const, prior_eps = prior_eps,
                importer = as.character(focal_importer), good = as.character(g_code)))
  }
  d_start <- rep(gam_init, J + 1)  # gamma_k + J gamma_j
  lower_bounds <- rep(1e-6, J + 1)

  result_lb <- if (in_logs) optim_ln_gamma(   # patch 0180
    d_start, lower = lower_bounds, maxit = stage2_maxit,
    sigma = sigma_val, imp_Y = imp_Y_vec, imp_X = imp_X_mat,
    exp_Y = exp_mom$exp_Y, exp_X = exp_mom$exp_X, exp_jmap = exp_mom$jmap,
    exp_sig_V = exp_mom$sig_V, exp_gam_V = exp_mom$gam_V,
    wt_imp = wt_imp_vec, wt_exp = exp_mom$wt_exp,
    ln_gamma_prior = ln_gamma_prior, shrinkage_lambda = shrinkage_lambda,
    paper_exact_eq11 = pe11, ridge_all_coords = ridge_all,
    prior_form = prior_code, import_constant = imp_const, prior_eps = prior_eps
  ) else tryCatch(
    optim(par = d_start, fn = het_obj_fixed_sigma, gr = grad_fn,
          method = "L-BFGS-B",
          lower = lower_bounds, upper = rep(Inf, J + 1),
          sigma = sigma_val,
          imp_Y = imp_Y_vec, imp_X = imp_X_mat,
          exp_Y = exp_mom$exp_Y, exp_X = exp_mom$exp_X,
          exp_jmap = exp_mom$jmap,
          exp_sig_V = exp_mom$sig_V, exp_gam_V = exp_mom$gam_V,
          wt_imp = wt_imp_vec, wt_exp = exp_mom$wt_exp,
          ln_gamma_prior = ln_gamma_prior,
          shrinkage_lambda = shrinkage_lambda,
          paper_exact_eq11 = pe11,
          ridge_all_coords = ridge_all,
          prior_form = prior_code, import_constant = imp_const, prior_eps = prior_eps,   # patches 0071/0074
          control = list(maxit = stage2_maxit)),
    error = function(e) NULL)
  result <- result_lb
  fallback_rec <- NULL

  if (is.null(result_lb) || result_lb$convergence != 0) {
    result_nm <- tryCatch(
      optim(par = d_start, fn = het_obj_fixed_sigma, method = "Nelder-Mead",
            sigma = sigma_val,
            imp_Y = imp_Y_vec, imp_X = imp_X_mat,
            exp_Y = exp_mom$exp_Y, exp_X = exp_mom$exp_X,
            exp_jmap = exp_mom$jmap,
            exp_sig_V = exp_mom$sig_V, exp_gam_V = exp_mom$gam_V,
            wt_imp = wt_imp_vec, wt_exp = exp_mom$wt_exp,
            ln_gamma_prior = ln_gamma_prior,
            shrinkage_lambda = shrinkage_lambda,
            paper_exact_eq11 = pe11,
            ridge_all_coords = ridge_all,
            prior_form = prior_code, import_constant = imp_const, prior_eps = prior_eps,   # patches 0071/0074
            control = list(maxit = 2L * stage2_maxit)),
      error = function(e) NULL)
    # (patch 0077) Through v0.8.2 the NM result replaced the L-BFGS-B result
    # unconditionally. NM restarts from d_start (not from the L-BFGS-B point)
    # with 2 x maxit function evaluations in J + 1 dimensions, so on a cell
    # that reached the L-BFGS-B cap it typically returns a point with a HIGHER
    # objective than the one it discards, and a convergence code of its own
    # (0 when the simplex collapsed, 1 at its cap) that then labels the row.
    # "best" keeps the lower objective; "legacy" reproduces the old rule
    # exactly (including optimizer_failed when NM errored).
    chosen <- if (fb_rule == "best") {
      if (is.null(result_nm)) "lbfgsb"
      else if (is.null(result_lb)) "nelder_mead"
      else if (result_lb$value <= result_nm$value) "lbfgsb" else "nelder_mead"
    } else "nelder_mead"
    result <- if (chosen == "lbfgsb") result_lb else result_nm
    fallback_rec <- data.table(
      importer = focal_importer, good = g_code, J = J, M = exp_mom$M,
      lbfgsb_convergence = if (is.null(result_lb)) NA_integer_ else as.integer(result_lb$convergence),
      lbfgsb_value       = if (is.null(result_lb)) NA_real_ else result_lb$value,
      nm_convergence     = if (is.null(result_nm)) NA_integer_ else as.integer(result_nm$convergence),
      nm_value           = if (is.null(result_nm)) NA_real_ else result_nm$value,
      chosen = chosen, rule = fb_rule)
  }

  if (is.null(result)) return(cell_failure("optimizer_failed"))

  d_hat <- result$par
  gamma_k_hat <- max(d_hat[1], 0)
  gamma_j_hat <- pmax(d_hat[2:(J + 1)], 0)
  
  # --- Compute SE if convergence==0 ---
  if (result$convergence == 0L) {
    se_out <- compute_penalized_gn_se(
      d_hat = d_hat, sigma_val = sigma_val,
      imp_Y_vec = imp_Y_vec, imp_X_mat = imp_X_mat,
      exp_Y = exp_mom$exp_Y, exp_X = exp_mom$exp_X,
      exp_jmap = exp_mom$jmap,
      exp_sig_V = exp_mom$sig_V, exp_gam_V = exp_mom$gam_V,
      wt_imp_vec = wt_imp_vec, wt_exp = exp_mom$wt_exp,
      shrinkage_lambda = shrinkage_lambda,
      paper_exact_eq11 = pe11,
      se_form = se_form,
      ln_gamma_prior = ln_gamma_prior, prior_form = prior_code, import_constant = imp_const,   # patch 0071
      prior_eps = prior_eps                                                                    # patch 0074
    )
    gamma_k_se     <- se_out$se[1]
    gamma_j_se     <- se_out$se[2:(J + 1)]
    gamma_k_status <- se_out$status[1]
    gamma_j_status <- se_out$status[2:(J + 1)]
    gamma_k_expo   <- se_out$exposure[1]
    gamma_j_expo   <- se_out$exposure[2:(J + 1)]
    gamma_k_shrink <- se_out$shrink_wt[1]
    gamma_j_shrink <- se_out$shrink_wt[2:(J + 1)]
  } else {
    gamma_k_se     <- NA_real_
    gamma_j_se     <- rep(NA_real_, J)
    gamma_k_status <- "non_converged"
    gamma_j_status <- rep("non_converged", J)
    gamma_k_expo   <- NA_integer_
    gamma_j_expo   <- rep(NA_integer_, J)
    gamma_k_shrink <- NA_real_
    gamma_j_shrink <- rep(NA_real_, J)
  }
  
  # --- sigma-propagated SE + robustness flag ---
  # Stage-1 sigma SE + admissibility-adjust code, wired via cfg (run_estimation.R).
  sse_row <- if (!is.null(cfg$sigma_se_lookup))
    cfg$sigma_se_lookup[importer == focal_importer & good == g_code] else NULL
  sigma_se_cell <- if (!is.null(sse_row) && nrow(sse_row)) sse_row$sigma_se[1] else NA_real_
  adj_row <- if (!is.null(cfg$sigma_adjust_lookup))
    cfg$sigma_adjust_lookup[importer == focal_importer & good == g_code] else NULL
  adjust_cell <- if (!is.null(adj_row) && nrow(adj_row)) as.integer(adj_row$adjust[1]) else NA_integer_
  # (patch 0090) A fallback sigma carries no Stage-1 SE or adjust code: whatever
  # the lookups hold for the cell belongs to an estimate the row does not
  # publish (v0.9.0's sigma-edge cells, whose omega-edge corner members had a
  # finite projected sigma SE and adjust 6/8). With NA here the propagation
  # is skipped, sigma_robust is FALSE and sigma_se / dgamma_dsigma /
  # gamma_se_total publish NA, as on every other fallback cell.
  if (sigma_is_fallback) { sigma_se_cell <- NA_real_; adjust_cell <- NA_integer_ }

  se_cond_vec <- c(gamma_k_se, gamma_j_se)            # d_hat order: [k, j_1..j_J]
  if (result$convergence == 0L && is.finite(sigma_se_cell)) {
    dgds <- compute_dgamma_dsigma(
      d_hat = d_hat, sigma_val = sigma_val,
      imp_Y_vec = imp_Y_vec, imp_X_mat = imp_X_mat,
      exp_Y = exp_mom$exp_Y, exp_X = exp_mom$exp_X, exp_jmap = exp_mom$jmap,
      exp_sig_V = exp_mom$sig_V, exp_gam_V = exp_mom$gam_V,
      wt_imp_vec = wt_imp_vec, wt_exp = exp_mom$wt_exp,
      shrinkage_lambda = shrinkage_lambda,
      paper_exact_eq11 = pe11, se_form = se_form,
      ln_gamma_prior = ln_gamma_prior, prior_form = prior_code, import_constant = imp_const,
      prior_eps = prior_eps)   # patches 0071/0074
    se_prop_vec <- abs(dgds) * sigma_se_cell
  } else {
    dgds <- rep(NA_real_, length(d_hat)); se_prop_vec <- rep(NA_real_, length(d_hat))
  }
  sigma_robust_flag <- assess_sigma_robust(
    sigma_hat = sigma_val, sigma_se = sigma_se_cell, adjust = adjust_cell,
    se_cond = se_cond_vec, se_prop = se_prop_vec)
  se_total_vec <- if (sigma_robust_flag)
    sqrt(se_cond_vec^2 + se_prop_vec^2) else rep(NA_real_, length(se_cond_vec))
  gamma_k_se_total <- se_total_vec[1]
  gamma_j_se_total <- se_total_vec[2:(J + 1)]

  # --- Assign tiers to output ---
  est_tier <- ifelse(exporter_order %in% tier1_exp, 1L, 2L)
  
  # Build estimated portion
  est_dt <- data.table(
    importer        = focal_importer,
    exporter        = c(exporter_order, ref_exporter),
    sigma           = sigma_val,
    gamma           = c(gamma_j_hat, gamma_k_hat),
    gamma_se        = c(gamma_j_se, gamma_k_se),
    gamma_se_total  = c(gamma_j_se_total, gamma_k_se_total),
    sigma_robust    = sigma_robust_flag,
    sigma_se        = sigma_se_cell,
    dgamma_dsigma   = c(dgds[2:(J + 1)], dgds[1]),
    gamma_se_status = c(gamma_j_status, gamma_k_status),
    gamma_exposure  = c(gamma_j_expo, gamma_k_expo),
    gamma_shrink_wt = c(gamma_j_shrink, gamma_k_shrink),
    ref_exporter    = ref_exporter,
    convergence     = result$convergence,
    obj_value       = result$value,
    tier            = c(est_tier, 0L)  # 0 = reference exporter
  )

  # Append Tier 3 with assigned gamma
  if (length(tier3_exp) > 0L) {
    gamma_t3 <- if (!is.na(ln_gamma_prior)) exp(ln_gamma_prior) else median(gamma_j_hat)
    t3_dt <- data.table(
      importer        = focal_importer,
      exporter        = tier3_exp,
      sigma           = sigma_val,
      gamma           = gamma_t3,
      gamma_se        = NA_real_,
      gamma_se_total  = NA_real_,
      sigma_robust    = NA,
      sigma_se        = NA_real_,
      dgamma_dsigma   = NA_real_,
      gamma_se_status = "tier3_prior",
      gamma_exposure  = NA_integer_,
      gamma_shrink_wt = NA_real_,
      ref_exporter    = ref_exporter,
      convergence     = -1L,   # flag: not estimated
      obj_value       = NA_real_,
      tier            = 3L
    )
    est_dt <- rbindlist(list(est_dt, t3_dt))
  }

  # (patch 0077) both optimizer outcomes on a cell that fell back; NULL otherwise.
  # Read by estimate_product_fixed_sigma() BEFORE the avg_trade join drops it.
  if (!is.null(fallback_rec)) data.table::setattr(est_dt, "fallback", fallback_rec)
  # (patch 0085) how the export rows' gamma_V was resolved on this cell
  if (sum(gv_counts_cell) > 0L) {
    data.table::setattr(est_dt, "gamma_v_resolution",
      data.table(importer = focal_importer, good = g_code,
                 n_exporter = unname(gv_counts_cell["exporter"]),
                 n_regional = unname(gv_counts_cell["regional"]),
                 n_default  = unname(gv_counts_cell["default"])))
  }
  est_dt
}


#' Estimate gamma for all importers of one product with fixed sigma + tiers.
estimate_product_fixed_sigma <- function(g, dt_g, cfg) {
  t0 <- proc.time()["elapsed"]
  results_g <- list(); failures_g <- list(); fallbacks_g <- list()   # patch 0077
  n_cells <- 0L; n_ok <- 0L; n_skipped <- 0L

  imp_stats <- dt_g[, .(n_exp = uniqueN(exporter),
                         max_pd = max(period_count)), by = importer]
  viable <- imp_stats[n_exp >= cfg$min_exporters &
                      max_pd >= cfg$min_periods, importer]
  n_skipped <- uniqueN(dt_g$importer) - length(viable)

  # Pre-compute destination counts ONCE for this product
  exporter_dests <- compute_exporter_dest_counts(dt_g)

  # (patch 0085) the exporter-specific gamma_V table is subset to this product
  # and keyed on (importer, exporter) once, so each cell's lookups are binary
  # searches rather than scans of the whole previous-pass table.
  if (!is.null(cfg$gamma_V_exporter_lookup)) {
    gvt <- cfg$gamma_V_exporter_lookup[good == as.character(g)]
    data.table::setkeyv(gvt, c("importer", "exporter"))
    cfg$gamma_V_exporter_lookup <- gvt
  }
  # (patch 0180) the product's export moments, once for all of its cells. With
  # cfg$stage2_export_table FALSE every cell builds its own with
  # build_export_moments(), as through v0.15.0 (the same numbers to the last
  # bit, some 100 times slower): for validation scripts that replace that
  # function, and for the test that compares the two.
  exp_table <- if (identical(cfg[["stage2_export_table"]], FALSE)) NULL else export_moment_table(dt_g, cfg)
  exp_lookup <- if (is.null(exp_table)) compute_exporter_lookup(dt_g) else NULL   # per-exporter slices for build_export_moments()
  gvres_g <- list()

  for (imp in viable) {
    n_cells <- n_cells + 1L
    est <- tryCatch(
      estimate_importer_product_fixed_sigma(dt_g, imp, dt_g, cfg,
                                             exporter_dests = exporter_dests,
                                             exp_lookup = exp_lookup, exp_table = exp_table),
      error = function(e) cell_failure(paste0("error: ", conditionMessage(e))))
    if (inherits(est, "cell_failure")) {
      failures_g[[length(failures_g) + 1L]] <- list(importer=imp, good=g, reason=est$reason)
      next
    }
    if (!is.null(est)) {
      fb <- attr(est, "fallback")                                       # patch 0077
      if (!is.null(fb)) fallbacks_g[[length(fallbacks_g) + 1L]] <- fb
      gv <- attr(est, "gamma_v_resolution")                             # patch 0085
      if (!is.null(gv)) gvres_g[[length(gvres_g) + 1L]] <- gv
      est[, good := g]
      # (patch 0139) total_trade beside avg_trade: the pair's total customs value
      # over its years in the panel, the weight of opt_tariff_total
      trade_wt <- dt_g[importer == imp,
                       .(avg_trade = mean(cusval, na.rm = TRUE),
                         total_trade = sum(cusval, na.rm = TRUE)), by = exporter]
      est <- trade_wt[est, on = "exporter"]

      # -------------------------------------------------------------------
      #  OPTIMAL TARIFF COMPUTATION
      #
      #  Tier 3 exporters all share the same assigned gamma (the
      #  good-level prior). Including them in opt_tariff
      #  biases it toward the prior and masks the heterogeneous
      #  tariff that the identifying data supports.
      #
      #  Primary output (opt_tariff): computed from Tier 0/1/2 only —
      #  i.e., exporters whose gamma was directly estimated.
      #
      #  Secondary output (opt_tariff_all): computed using all exporters
      #  including Tier 3 imputations. Retained for downstream users who
      #  prefer full-coverage at the cost of bias toward the prior.
      # -------------------------------------------------------------------
      est_tiers <- if ("tier" %in% names(est)) est$tier else rep(0L, nrow(est))
      # (patch 0066) tier < 3 AND fitted: the all-Tier-3 early return's
      # reference row is imputed (convergence -1) and must not count.
      is_estimated <- is_estimated_row(est_tiers, est$convergence)

      if (any(is_estimated)) {
        ot <- optimal_tariff(est$gamma[is_estimated],
                              est$sigma[is_estimated][1],
                              est$avg_trade[is_estimated])
        ott <- optimal_tariff(est$gamma[is_estimated],                    # patch 0139
                              est$sigma[is_estimated][1],
                              est$total_trade[is_estimated])
      } else {
        ot <- NA_real_; ott <- NA_real_
      }
      ot_all <- optimal_tariff(est$gamma, est$sigma[1], est$avg_trade)

      est[, `:=`(opt_tariff = ot, opt_tariff_all = ot_all, opt_tariff_total = ott)]
      results_g[[length(results_g) + 1L]] <- est
      n_ok <- n_ok + 1L
    }
  }
  elapsed <- as.numeric(proc.time()["elapsed"] - t0)
  if (length(results_g) > 0L) {
    out <- rbindlist(results_g, fill = TRUE)
    attr(out, "timing") <- list(product=g, seconds=elapsed,
                                cells=n_cells, succeeded=n_ok, skipped=n_skipped)
    attr(out, "failures") <- failures_g
    attr(out, "fallbacks") <- fallbacks_g                                # patch 0077
    attr(out, "gamma_v_resolution") <- gvres_g                           # patch 0085
    out
  } else NULL
}


#' Run fixed-sigma gamma estimation across all products.
#' @param cfg Config list with sigma_lookup, shrinkage_lambda, shrinkage_priors.
#' @param ncores Number of cores.
#' @param prepared_dt Optional pre-prepared data from prepare_data().
