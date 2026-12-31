#!/usr/bin/env Rscript
# ===========================================================================
# validation/synthetic_baci.R  (patch 0121)
#
# A synthetic BACI HS92 directory -- one CSV per year in BACI's own layout
# (t, i, j, k, v, q), HS6 codes written the way BACI writes them (leading
# zero dropped), a few missing quantities, entry / exit and gaps -- generated
# from Soderbery (2018)'s model with KNOWN parameters:
#
#   demand  x_Ijt = b_Ijt * p_Ijt^(-sigma_Ig) * P_It^(sigma_Ig - 1) * E_I   (Eq. 2)
#   supply  p_Ijt = exp(eta_Ijt) * x_Ijt^(gamma_Ijg)                       (Eq. 3)
#
# solved for p given the CES price index P (iterated to a fixed point),
# with ln b and eta random walks whose innovation s.d. differ across pairs
# (the heteroskedasticity the estimator identifies from) and are drawn
# independently (the independence it assumes). Every HS4 flow is split over
# its HS6 lines with fixed-ish shares and line-specific unit values.
#
# Two uses:
#   * tests/testthat/test-runner-e2e-smoke.R runs scripts/run_estimation.R
#     on a small directory, then analysis/master.R and scripts/build_readme.R
#     on its outputs -- the runner, 00_setup.R and the README build have no
#     other test that executes them;
#   * known-truth checks: `truth.rds` beside the directory holds sigma_Ig
#     and gamma_Ijg, so the published estimates can be compared with the
#     parameters that generated the data.
#
# The DGP satisfies every assumption the estimator makes and by default has no
# unit-value measurement error; it is the most favourable case, not a
# calibration to BACI.
#
# Noise in unit values (patch 0175). uv_noise > 0 multiplies the quantity of
# every HS6 line in every year by exp(e), e ~ N(0, uv_noise^2) independent over
# lines and years; the value stays exact, so the unit value carries -e. The
# error is drawn from a separate RNG stream (seed + 15881): the noisy worlds of
# a seed share their parameters, shocks, trade pattern and values with the
# noise-free one, two noise levels are the same draws, scaled, and at
# uv_noise = 0 the world is the one every earlier patch generated, bit for bit.
# A random walk plus this error gives the annual changes of a unit value a
# first autocorrelation of -s^2 / (v + 2 s^2) (v the variance of the true
# change) and none beyond; analysis/moment_window_census.R measures BACI's.
# (patch 0176) BACI's error is not of one size: it is large in some years and
# small in the others, and larger for pairs whose prices move more.
# add_one_off_error() reads a finished noise-free world and writes a copy with
# error of that kind: one draw per pair and year, shared by the pair's HS6
# lines, of variance c0 v^power exp(u_g + u_p), v the variance of the pair's
# own annual price changes, u_g and u_p a product's and a pair's normal
# deviate; in a share of the pair-years its s.d. is `ratio` times the others'.
# The defaults reproduce, with gamma at the truth and shock scale 3, how
# BACI's own sigma moves with the unit-value trim and with annual x three-year
# products (docs/results/moment_window_census.md; docs/methodology/
# stage2_country.md, "Noise in unit values").
#
# Structure (patch 0123). By default every pair's gamma is an independent
# draw, ln gamma ~ N(ln 0.7, 0.7^2): no good or importer has systematically
# higher gammas, so there is nothing between goods for the pipeline to find.
# good_sd / importer_sd add a good effect and an importer effect,
#   ln gamma_Ijg = ln 0.7 + a_g + b_I + e_Ijg,  a ~ N(0, good_sd^2),
#   b ~ N(0, importer_sd^2), e ~ N(0, within_sd^2),
# drawn from a separate RNG stream (seed + 7919) so that sigma, the shocks
# and the trade pattern are the same as the unstructured world of the same
# seed; with both at 0 the world is the one patch 0121 generated, bit for bit.
#
# Three things BACI is likely to have and the model leaves out or holds fixed
# (patch 0190), each off by default and drawn from a stream of its own, so that
# a world without them is the earlier one, bit for bit:
#   * demand_sd: a market's spending on a product, E_I in Eq. (2), is a random
#     walk in logs with innovations of this s.d. (it was constant over time).
#     All exporters of a market see it, so it drops out of every difference
#     from the market's mean or from a reference exporter;
#   * common_cost c: a share c^2 of the variance of an exporter's supply shocks
#     is common to all of its destinations in the product;
#   * shock_cor r: the correlation of a pair's demand and supply shocks (r > 0:
#     what becomes costlier becomes more wanted, as with quality). The
#     estimator assumes 0.
# Quantities stop at 9e17 (patch 0190): fread() hands back a whole year's as text
# if one of them has 19 digits. In the panel of seed 20261025 one pair's random
# walk goes that far; no panel made before it does.
#
# The level and the kind of supply (patch 0192), again off by default:
#   * gamma_level: the median gamma, 0.7 through patch 0190. Every other draw
#     stays the same, so two levels of a seed differ in ln gamma by a constant;
#   * shared_supply: an exporter has one supply curve for a product, in what it
#     sells of it to all markets together, p = exp(eta) X^gamma with
#     X = sum over markets, in place of one per pair. gamma is then the
#     exporter's (drawn from a stream of its own; the truth gives it for each of
#     its pairs). More demand in one market raises the exporter's price in all of
#     them alike.
#
# What moves a market's spending on a product (patch 0194), again off by default
# and, where drawn, from a stream of its own:
#   * demand_common c: a share c^2 of the variance of demand_sd's innovations is
#     common to all products of an importer, as when its income grows;
#   * spend_price k: spending on a product rises by k% when its price index in the
#     market rises by 1%, in place of being given (0). Buyers who cannot do without
#     it have k > 0; then what one exporter charges moves what the market spends.
#
# How much prices and sales move, and what an exporter's products have in common
# (patch 0197), again off by default:
#   * cost_scale, demand_scale: multiply the s.d. of a pair's supply and of its
#     demand shocks (shock_scale multiplies both);
#   * sigma_scale: multiplies every sigma - 1;
#   * exporter_cost, exporter_demand: the s.d. of a yearly change in an exporter's
#     costs, and in the demand for what it sells, that all its products and markets
#     share, as when its currency falls or its industry grows. Each is a random
#     walk from a stream of its own; the truth gives both.
# add_one_off_error() has exporter_sd to go with them: a one-off error that all of
# an exporter's quantities of a year share, as when a country counts another way
# for a year.
#
# Larger orders at a lower price (patch 0207), off by default: with order_discount d
# a unit costs d% less when the importer buys 1% more from the exporter, on top of
# what the exporter's costs do, ln p = eta + gamma ln x - d ln x, or
# eta + gamma ln X - d ln x with one curve for all its markets. That is what a
# discount on large orders comes to where a part of the growth goes through larger
# orders; an average price shows only the sum. Nothing is drawn for it.
#
# CLI:
#   Rscript validation/synthetic_baci.R --out DIR [--seed N] [--shock-scale S]
#           [--goods G] [--countries C] [--years 1995:2024]
#           [--good-sd A] [--importer-sd B] [--within-sd E] [--uv-noise N]
#   DIR is created as DIR/BACI_HS92_V202601 (the runner parses the source
#   tag from the path) with DIR/truth.rds beside it.
# ===========================================================================

suppressPackageStartupMessages(library(data.table))

#' (patch 0176) A copy of a noise-free world with one-off error of BACI's kind in its quantities (see the header).
#' @param src,dst the BACI_* folder of the world and of the copy.
#' @param c0,power the error's variance is c0 v^power, v the variance of the pair's annual price changes (its product's
#'   median where fewer than four). @param good_sd,pair_sd s.d. of a product's and a pair's log factor on it.
#' @param share,ratio in this share of the pair-years the error's s.d. is `ratio` times the others'.
#' @param exporter_sd (patch 0197) s.d. of an error that all quantities of an exporter in a year share (0 = none, the default).
#' @return invisibly, the pairs: hs4, i, j, v, n, s (the error's s.d.).
add_one_off_error <- function(src, dst, seed, c0 = 0.45, power = 0.6, good_sd = 0.17, pair_sd = 0.25, share = 0.15, ratio = 8, exporter_sd = 0) {
  fs <- sort(list.files(src, full.names = TRUE)); if (!length(fs)) stop("no files in ", src)
  d <- rbindlist(lapply(fs, function(f) { x <- fread(f, colClasses = list(character = "k")); x[, f := basename(f)]; x }))
  d[, hs4 := substr(formatC(as.integer(k), width = 6, flag = "0"), 1, 4)]; set.seed(seed)
  y <- d[, .(lp = log(sum(v) / sum(q))), by = .(hs4, i, j, t)]; setorder(y, hs4, i, j, t); y[, `:=`(dv = lp - shift(lp), ok = t - shift(t) == 1L), by = .(hs4, i, j)]
  v <- y[ok %in% TRUE, .(v = stats::var(dv), n = .N), by = .(hs4, i, j)]; v[n < 4 | !is.finite(v), v := NA]; v[, v := fifelse(is.na(v), stats::median(v, na.rm = TRUE), v), by = hs4]
  g <- unique(v$hs4); v[, ug := stats::rnorm(length(g), 0, good_sd)[match(hs4, g)]]; v[, s := sqrt(c0 * v^power * exp(ug + stats::rnorm(.N, 0, pair_sd)))]
  y <- merge(y[, .(hs4, i, j, t)], v[, .(hs4, i, j, s)], by = c("hs4", "i", "j"), all.x = TRUE); y[is.na(s), s := 0]
  b <- 1 / sqrt(1 - share + share * ratio^2); y[, e := s * b * fifelse(stats::runif(.N) < share, ratio, 1) * stats::rnorm(.N)]
  if (exporter_sd > 0) { set.seed(seed + 73009L); u <- unique(y[, .(i, t)]); setorder(u, i, t); u[, u := stats::rnorm(.N, 0, exporter_sd)]; y[u, e := e + i.u, on = .(i, t)] }
  d <- merge(d, y[, .(hs4, i, j, t, e)], by = c("hs4", "i", "j", "t"), sort = FALSE); d[, q := pmin(pmax(round(q * exp(e), 3), 0.001), 9e17)]
  dir.create(dst, recursive = TRUE, showWarnings = FALSE)
  for (f0 in unique(d$f)) fwrite(d[f == f0, .(t, i, j, k, v, q)], file.path(dst, f0), na = "")
  invisible(v[, .(hs4, i, j, v, n, s)])
}

#' (patch 0207) A market's prices where they answer to what it buys, with a slope that may be negative: ln p = own + g ln x, with x = b p^-sigma
#' P^(sigma - 1 + k) E. Newton's method in ln P; averaging, as below, does not settle once g sigma nears -1.
#' @param own what ln p would be if it did not. @param g the slope of each exporter. @param lb,lE,sig,k as in .shared_markets(). @return ln p.
.discounted <- function(own, g, lb, lE, sig, k) {
  lP <- 0; for (it in 1:100) {
    lp <- (own + g * (lb + (sig - 1 + k) * lP + lE)) / (1 + sig * g); w <- lb + (1 - sig) * lp; top <- max(w); w <- exp(w - top); f <- (top + log(sum(w))) / (1 - sig) - lP; if (abs(f) < 1e-12) return(lp)
    lP <- lP + f / (1 - sum(w * g * (sig - 1 + k) / (1 + sig * g)) / sum(w))
  }
  stop("a market with order_discount did not clear")
}

#' (patch 0192) One good's markets when each exporter has one supply curve in its sales to all of them: every year's prices and quantities.
#' @param markets per importer: I, ex, sig, gam, lb, le (exporters x years), lE, active, k (spend_price), d (order_discount). @return data.tables t, i, j, hs4, p, x.
.shared_markets <- function(markets, g, years) {
  V <- sort(unique(unlist(lapply(markets, `[[`, "ex"))))
  lapply(seq_along(years), function(t) {
    m <- lapply(markets, function(k) { a <- which(k$active[, t]); list(I = k$I, at = match(k$ex[a], V), sig = k$sig, gam = k$gam[a], lb = k$lb[a, t], le = k$le[a, t], lE = k$lE[t], k = if (is.null(k$k)) 0 else k$k, d = if (is.null(k$d)) 0 else k$d) }); m <- m[vapply(m, function(k) length(k$at) > 0L, NA)]
    gam <- step <- rep(NA_real_, length(V)); for (k in m) { gam[k$at] <- k$gam; step[k$at] <- pmax(step[k$at], if (k$d == 0) 1 + k$sig * k$gam else 1 + k$sig * k$gam / (1 - k$d * k$sig), na.rm = TRUE) }; lX <- ifelse(is.na(gam), NA_real_, 0)      # ln of what an exporter sells in all
    for (it in 1:500) {
      z <- lapply(m, function(k) { lp <- k$le + k$gam * lX[k$at]
        if (k$d > 0) lp <- .discounted(lp, rep(-k$d, length(lp)), k$lb, k$lE, k$sig, k$k)      # patch 0207
        lP <- log(sum(exp(k$lb + (1 - k$sig) * lp))) / (1 - k$sig); list(lp = lp, lx = k$lb + (k$sig - 1 + k$k) * lP + k$lE - k$sig * lp) })
      new <- rowsum(exp(unlist(lapply(z, `[[`, "lx"))), unlist(lapply(m, `[[`, "at"))); at <- as.integer(rownames(new)); d <- log(new[, 1L]) - lX[at]; if (max(abs(d)) < 1e-11) break
      lX[at] <- lX[at] + d / step[at]                                        # a Newton step where an exporter's sales fall by sigma gamma per unit of ln X
    }
    if (max(abs(d)) > 1e-6) stop("the markets of good ", g, " did not clear in year ", years[t])
    rbindlist(lapply(seq_along(m), function(k) data.table(t = years[t], i = V[m[[k]]$at], j = m[[k]]$I, hs4 = g, p = exp(z[[k]]$lp), x = exp(z[[k]]$lx))))
  })
}

#' Write a synthetic BACI directory and return the true parameters.
#'
#' @param out_dir directory to hold the BACI_HS92_Y####_V202601.csv files.
#' @param n_goods number of HS4 goods (taken in order from a fixed list).
#' @param countries BACI country codes (real codes, so the region map works).
#' @param years calendar years.
#' @param seed RNG seed.
#' @param shock_scale multiplies every shock innovation s.d. (volatility).
#' @param p_trade probability that an exporter sells a good to an importer.
#' @param good_sd,importer_sd s.d. of the good and importer effects on ln gamma
#'   (patch 0123; 0 = none, the default).
#' @param within_sd s.d. of the pair's own deviation (0.7, the default, is the
#'   unstructured world's whole dispersion).
#' @param uv_noise s.d. of the one-off log error in each HS6 line's quantity
#'   (patch 0175; 0 = none, the default).
#' @param lines (patch 0176) the goods and their HS6 lines, a data.table (hs4,
#'   hs6, uv_rel), in place of the first n_goods of the built-in list.
#' @param sigma_good_sd (patch 0179) s.d. of a good's effect on ln(sigma - 1),
#'   shared by all of its importers (0 = none, the default: sigma differs by
#'   cell around one level).
#' @param sigma_good (patch 0201) a good's effect on ln(sigma - 1) given instead of
#'   drawn: a vector named by good, for goods that are to share one (NULL = none, the
#'   default). Not together with sigma_good_sd.
#' @param shock_good_sd (patch 0182) s.d. of a good's effects on the logs of the
#'   demand and of the supply shocks' s.d., drawn independently (0 = none, the
#'   default: every good's shocks are drawn from one distribution).
#' @param demand_sd (patch 0190) s.d. of the yearly innovation in the log of a
#'   market's spending on a good (0 = constant spending, the default).
#' @param common_cost,shock_cor (patch 0190) the loading of a pair's supply
#'   shocks on a shock its exporter has in every destination of the good, and
#'   the correlation of its demand and supply shocks (0 = none, the default).
#' @param shock_cor_good_sd (patch 0201) s.d. of a good's effect on that correlation, on
#'   Fisher's scale, atanh(shock_cor) (0 = none, the default: one for all goods).
#' @param demand_common,spend_price (patch 0194) the loading of demand_sd's
#'   innovations on one that all products of an importer share, and the elasticity
#'   of a market's spending on a good in its price index (0 = none, the default).
#' @param cost_scale,demand_scale,sigma_scale (patch 0197) multiply the s.d. of a
#'   pair's supply shocks, that of its demand shocks, and every sigma - 1.
#' @param exporter_cost,exporter_demand (patch 0197) s.d. of the yearly change in an
#'   exporter's costs, and in the demand for it, that all its products and markets
#'   share (0 = none, the default).
#' @param gamma_level (patch 0192) the median gamma (0.7, the default).
#' @param shared_supply (patch 0192) one supply curve per exporter and good, in
#'   its sales to all markets, in place of one per pair (see the header).
#' @param order_discount (patch 0207) by how many percent the price in a market falls when
#'   it buys 1% more from an exporter, besides what gamma does (0 = none, the default). It
#'   times sigma has to stay below 1, or a cheaper exporter would take the whole market.
#' @return invisibly, list(sigma = (importer, good, sigma_true),
#'   gamma = (importer, exporter, good, gamma_true)); with exporter_cost or
#'   exporter_demand also exporters = (exporter, year, cost, demand), their levels in logs.
make_synthetic_baci_dir <- function(out_dir,
                                    n_goods = 5L,
                                    countries = c(842L, 276L, 392L, 156L, 251L, 826L, 380L, 124L, 484L,
                                                  410L, 528L, 724L, 752L, 32L, 710L),
                                    years = 1995:2024, seed = 20261015L,
                                    shock_scale = 1, p_trade = 0.75,
                                    good_sd = 0, importer_sd = 0, within_sd = 0.7,
                                    uv_noise = 0, lines = NULL, sigma_good_sd = 0, sigma_good = NULL, shock_good_sd = 0,
                                    demand_sd = 0, common_cost = 0, shock_cor = 0, shock_cor_good_sd = 0,
                                    gamma_level = 0.7, shared_supply = FALSE, demand_common = 0, spend_price = 0,
                                    cost_scale = 1, demand_scale = 1, sigma_scale = 1, exporter_cost = 0, exporter_demand = 0, order_discount = 0) {
  if (!(length(uv_noise) == 1L && is.finite(uv_noise) && uv_noise >= 0)) stop("uv_noise must be one number >= 0")
  if (!(is.finite(demand_sd) && demand_sd >= 0 && abs(common_cost) < 1 && abs(shock_cor) < 1)) stop("demand_sd must be >= 0, common_cost and shock_cor between -1 and 1")
  if (!(abs(demand_common) < 1 && is.finite(spend_price) && spend_price < 1)) stop("demand_common must be between -1 and 1, spend_price below 1")
  if (!(length(gamma_level) == 1L && is.finite(gamma_level) && gamma_level > 0)) stop("gamma_level must be one number > 0")
  if (!all(is.finite(c(cost_scale, demand_scale, sigma_scale, exporter_cost, exporter_demand))) || min(cost_scale, demand_scale, sigma_scale) <= 0 || min(exporter_cost, exporter_demand) < 0) stop("cost_scale, demand_scale and sigma_scale must be > 0, exporter_cost and exporter_demand >= 0")
  if (!(length(order_discount) == 1L && is.finite(order_discount) && order_discount >= 0 && order_discount < 1)) stop("order_discount must be one number from 0 to below 1")
  set.seed(seed)
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
  # (patch 0123) seven more goods appended after the original five, so a world
  # of n_goods <= 5 is unchanged
  hs6_all <- data.table(hs4 = c("0101", "0101", "8703", "8703", "2709", "6109", "6109", "8471",
                                "3004", "7208", "9403", "9403", "8517", "0901", "3901", "6403"),
                        hs6 = c("010110", "010190", "870321", "870322", "270900", "610910", "610990", "847130",
                                "300490", "720890", "940360", "940350", "851710", "090111", "390110", "640399"),
                        uv_rel = c(1.0, 0.7, 1.0, 1.4, 1.0, 1.0, 0.8, 1.0, 1.0, 1.0, 1.0, 0.9, 1.0, 1.0, 1.0, 1.0))
  if (!is.null(lines)) { hs6_all <- as.data.table(lines)[, .(hs4, hs6, uv_rel)]; n_goods <- uniqueN(hs6_all$hs4) }   # patch 0176
  goods <- unique(hs6_all$hs4)[seq_len(min(n_goods, uniqueN(hs6_all$hs4)))]
  hs6 <- hs6_all[hs4 %in% goods]
  TT <- length(years)
  rows <- list(); truth_sig <- list(); truth_gam <- list()
  structured <- good_sd > 0 || importer_sd > 0
  g_eff <- stats::setNames(rep(0, length(goods)), goods)
  i_eff <- stats::setNames(rep(0, length(countries)), as.character(countries))
  if (structured) {                                    # separate stream: the main one is untouched
    main_state <- get(".Random.seed", envir = .GlobalEnv)
    set.seed(seed + 7919L)
    if (good_sd > 0) g_eff[] <- stats::rnorm(length(goods), 0, good_sd)
    if (importer_sd > 0) i_eff[] <- stats::rnorm(length(countries), 0, importer_sd)
    assign(".Random.seed", main_state, envir = .GlobalEnv)
  }
  s_eff <- stats::setNames(rep(0, length(goods)), goods)
  if (sigma_good_sd > 0) {                             # patch 0179; separate stream, as the structure's
    main_state <- get(".Random.seed", envir = .GlobalEnv)
    set.seed(seed + 23003L); s_eff[] <- stats::rnorm(length(goods), 0, sigma_good_sd)
    assign(".Random.seed", main_state, envir = .GlobalEnv)
  }
  if (!is.null(sigma_good)) {                          # patch 0201; nothing is drawn, so the rest of the world is the one without it
    if (sigma_good_sd > 0 || length(sigma_good) != length(goods) || !setequal(names(sigma_good), goods) || !all(is.finite(sigma_good))) stop("sigma_good must name every good once and is not to be combined with sigma_good_sd")
    s_eff[] <- sigma_good[goods]
  }
  b_eff <- e_eff <- stats::setNames(rep(0, length(goods)), goods)
  if (shock_good_sd > 0) {                             # patch 0182; separate stream: products differ in how volatile demand and supply are
    main_state <- get(".Random.seed", envir = .GlobalEnv)
    set.seed(seed + 31013L); b_eff[] <- stats::rnorm(length(goods), 0, shock_good_sd); e_eff[] <- stats::rnorm(length(goods), 0, shock_good_sd)
    assign(".Random.seed", main_state, envir = .GlobalEnv)
  }
  k_eff <- stats::setNames(rep(shock_cor, length(goods)), goods)
  if (shock_cor_good_sd > 0) {                         # patch 0201; separate stream: products differ in how closely demand goes with costs
    main_state <- get(".Random.seed", envir = .GlobalEnv)
    set.seed(seed + 37019L); k_eff[] <- tanh(atanh(shock_cor) + stats::rnorm(length(goods), 0, shock_cor_good_sd))
    assign(".Random.seed", main_state, envir = .GlobalEnv)
  }
  spend <- common <- NULL                              # patch 0190; separate streams: good x country x year
  own_stream <- function(offset, sd) {
    main_state <- get(".Random.seed", envir = .GlobalEnv); on.exit(assign(".Random.seed", main_state, envir = .GlobalEnv)); set.seed(seed + offset)
    array(stats::rnorm(length(goods) * length(countries) * TT, 0, sd), c(length(goods), length(countries), TT), list(goods, as.character(countries), NULL))
  }
  if (demand_sd > 0) { spend <- own_stream(40009L, demand_sd); if (demand_common != 0) spend <- sqrt(1 - demand_common^2) * spend + demand_common * array(rep(own_stream(59009L, demand_sd)[1L, , ], each = length(goods)), dim(spend), dimnames(spend)); spend[, , 1L] <- 0; for (t in 2:TT) spend[, , t] <- spend[, , t] + spend[, , t - 1L] }
  if (common_cost != 0) common <- own_stream(47017L, 1)
  walk <- function(offset, sd) { x <- own_stream(offset, sd)[1L, , ]; x[, 1L] <- 0; x }   # patch 0197: an exporter's own changes, country x year
  own_cost <- if (exporter_cost > 0) walk(67003L, exporter_cost); own_demand <- if (exporter_demand > 0) walk(71011L, exporter_demand)
  own_gamma <- if (shared_supply) own_stream(53003L, within_sd)[, , 1L, drop = FALSE]; markets <- list()   # patch 0192: an exporter's own deviation, one per good; the markets, solved together below
  for (g in goods) {
    for (I in countries) {
      sig <- 1.6 + rlnorm(1, log(1.2), 0.5)            # sigma_Ig > 1
      if (sigma_good_sd > 0 || !is.null(sigma_good)) sig <- 1 + (sig - 1) * exp(s_eff[[g]])
      if (sigma_scale != 1) sig <- 1 + (sig - 1) * sigma_scale                   # patch 0197
      EI  <- exp(rnorm(1, 8, 1))                        # expenditure on g in I
      ex  <- setdiff(countries, I)
      ex  <- ex[runif(length(ex)) < p_trade]
      if (length(ex) < 3) next
      J <- length(ex)
      gam <- if (structured) exp(log(gamma_level) + g_eff[[g]] + i_eff[[as.character(I)]] + rnorm(J, 0, within_sd))
             else rlnorm(J, log(gamma_level), within_sd)   # inverse supply elasticities
      if (shared_supply) gam <- exp(log(gamma_level) + g_eff[[g]] + own_gamma[g, as.character(ex), 1L])
      truth_sig[[length(truth_sig) + 1L]] <- data.table(importer = I, good = g, sigma_true = sig)
      truth_gam[[length(truth_gam) + 1L]] <- data.table(importer = I, exporter = ex, good = g, gamma_true = gam)
      if (order_discount > 0) { if (sig * order_discount >= 0.9) stop("order_discount ", order_discount, " is too large for a sigma of ", round(sig, 1), ": see sigma_scale"); if (!shared_supply) gam <- gam - order_discount }                                # patch 0207: from here on the slope of the average price
      sd_b <- demand_scale * shock_scale * runif(J, 0.05, 0.45) * exp(b_eff[[g]]); sd_e <- cost_scale * shock_scale * runif(J, 0.05, 0.45) * exp(e_eff[[g]])
      lb <- matrix(rnorm(J, 0, 1), J, TT); le <- matrix(rnorm(J, 0, 0.5), J, TT)
      for (t in 2:TT) {
        zb <- rnorm(J); ze <- rnorm(J)
        if (!is.null(common)) ze <- sqrt(1 - common_cost^2) * ze + common_cost * common[g, as.character(ex), t]   # patch 0190
        if (k_eff[[g]] != 0) zb <- sqrt(1 - k_eff[[g]]^2) * zb + k_eff[[g]] * ze
        lb[, t] <- lb[, t - 1] + sd_b * zb
        le[, t] <- le[, t - 1] + sd_e * ze
        if (!is.null(own_cost)) le[, t] <- le[, t] + own_cost[as.character(ex), t]               # patch 0197
        if (!is.null(own_demand)) lb[, t] <- lb[, t] + own_demand[as.character(ex), t]
      }
      lE <- if (is.null(spend)) rep(log(EI), TT) else log(EI) + spend[g, as.character(I), ]
      active <- matrix(TRUE, J, TT)                     # entry, exit and gaps
      pick <- function(x) x[sample.int(length(x), 1L)]  # sample() on a length-1 x would mean 1:x
      for (j in seq_len(J)) {
        s <- if (runif(1) < 0.3) pick(1:max(1L, min(12L, TT - 3L))) else 1L
        e <- if (runif(1) < 0.2) pick(min(TT, max(18L, s + 5L)):TT) else TT
        active[j, ] <- seq_len(TT) >= s & seq_len(TT) <= e
        if (runif(1) < 0.15) active[j, sample(seq_len(TT), 2)] <- FALSE
      }
      if (shared_supply) { markets[[length(markets) + 1L]] <- list(I = I, ex = ex, sig = sig, gam = gam, lb = lb, le = le, lE = lE, active = active, k = spend_price, d = order_discount); next }
      for (t in seq_len(TT)) {
        a <- which(active[, t]); if (!length(a)) next
        if (order_discount > 0) {                        # patch 0207
          lp <- .discounted(le[a, t], gam[a], lb[a, t], lE[t], sig, spend_price); lP <- log(sum(exp(lb[a, t] + (1 - sig) * lp))) / (1 - sig)
          lA <- lb[a, t] + (sig - 1 + spend_price) * lP + lE[t]
        } else {
          lP <- 0
          for (it in 1:60) {                             # fixed point in ln P
            lA <- lb[a, t] + (sig - 1 + spend_price) * lP + lE[t]
            lp <- (le[a, t] + gam[a] * lA) / (1 + sig * gam[a])
            lP_new <- (1 / (1 - sig)) * log(sum(exp(lb[a, t] + (1 - sig) * lp)))
            if (abs(lP_new - lP) < 1e-12) { lP <- lP_new; break }
            lP <- 0.5 * lP + 0.5 * lP_new
          }
          lA <- lb[a, t] + (sig - 1 + spend_price) * lP + lE[t]
          lp <- (le[a, t] + gam[a] * lA) / (1 + sig * gam[a])
        }
        lx <- lA - sig * lp
        rows[[length(rows) + 1L]] <- data.table(t = years[t], i = ex[a], j = I, hs4 = g,
                                                p = exp(lp), x = exp(lx))
      }
    }
    if (shared_supply) { rows <- c(rows, .shared_markets(markets, g, years)); markets <- list() }
  }
  d <- rbindlist(rows)
  d <- hs6[d, on = "hs4", allow.cartesian = TRUE]
  d[, n6 := .N, by = .(t, i, j, hs4)]
  d[, w := ifelse(n6 == 1L, 1, runif(.N, 0.35, 0.65))]
  d[, w := w / sum(w), by = .(t, i, j, hs4)]
  d[, q := pmin(round(x * w / uv_rel * 1e3, 3), 9e17)]
  if (uv_noise > 0) {                                  # patch 0175; separate stream, as the structure's
    main_state <- get(".Random.seed", envir = .GlobalEnv)
    set.seed(seed + 15881L)
    d[q > 0, q := pmax(round(q * exp(uv_noise * stats::rnorm(.N)), 3), 0.001)]
    assign(".Random.seed", main_state, envir = .GlobalEnv)
  }
  d[, v := round(p * x * w * 1e3, 3)]
  d <- d[v > 0]
  d[runif(.N) < 0.01, q := NA_real_]                     # a few flows without a quantity
  d[, k := sub("^0", "", hs6)]                            # BACI drops the leading zero
  for (yy in years) {
    data.table::fwrite(d[t == yy, .(t, i, j, k, v, q)],
                       file.path(out_dir, sprintf("BACI_HS92_Y%d_V202601.csv", yy)), na = "")
  }
  truth <- list(sigma = rbindlist(truth_sig), gamma = rbindlist(truth_gam),
                meta = list(seed = seed, shock_scale = shock_scale, n_goods = length(goods),
                            countries = countries, years = range(years), n_hs6_rows = nrow(d),
                            good_sd = good_sd, importer_sd = importer_sd, within_sd = within_sd, uv_noise = uv_noise,
                            good_effects = g_eff, importer_effects = i_eff, sigma_good_sd = sigma_good_sd, sigma_good_effects = s_eff, shock_good_sd = shock_good_sd, demand_shock_effects = b_eff, supply_shock_effects = e_eff,
                            demand_sd = demand_sd, common_cost = common_cost, shock_cor = shock_cor, gamma_level = gamma_level, shared_supply = shared_supply, demand_common = demand_common, spend_price = spend_price,
                            cost_scale = cost_scale, demand_scale = demand_scale, sigma_scale = sigma_scale, exporter_cost = exporter_cost, exporter_demand = exporter_demand, order_discount = order_discount))
  if (exporter_cost > 0 || exporter_demand > 0) { level <- function(x) if (is.null(x)) 0 else as.vector(apply(x, 1L, cumsum)); truth$exporters <- data.table(exporter = rep(as.integer(countries), each = TT), year = rep(as.integer(years), length(countries)), cost = level(own_cost), demand = level(own_demand)) }
  invisible(truth)
}


if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default) {
    i <- match(flag, args)
    if (is.na(i) || i == length(args)) default else args[i + 1L]
  }
  out <- get_arg("--out", NA_character_)
  if (is.na(out)) stop("usage: Rscript validation/synthetic_baci.R --out DIR [--seed N] [--shock-scale S] [--goods G] [--countries C] [--years A:B]")
  yrs <- eval(parse(text = get_arg("--years", "1995:2024")))
  all_ctys <- c(842L, 276L, 392L, 156L, 251L, 826L, 380L, 124L, 484L, 410L, 528L, 724L, 752L, 32L, 710L)
  n_cty <- as.integer(get_arg("--countries", length(all_ctys)))
  baci_dir <- file.path(out, "BACI_HS92_V202601")
  tr <- make_synthetic_baci_dir(baci_dir, n_goods = as.integer(get_arg("--goods", 5L)),
                                countries = all_ctys[seq_len(min(n_cty, length(all_ctys)))], years = yrs,
                                seed = as.integer(get_arg("--seed", 20261015L)),
                                shock_scale = as.numeric(get_arg("--shock-scale", 1)),
                                good_sd = as.numeric(get_arg("--good-sd", 0)),
                                importer_sd = as.numeric(get_arg("--importer-sd", 0)),
                                within_sd = as.numeric(get_arg("--within-sd", 0.7)),
                                uv_noise = as.numeric(get_arg("--uv-noise", 0)))
  saveRDS(tr, file.path(out, "truth.rds"))
  cat(sprintf("synthetic BACI: %s HS6 rows, %d goods, %d countries, years %d-%d, shock scale %g -> %s (truth: %s)\n",
              format(tr$meta$n_hs6_rows, big.mark = ","), tr$meta$n_goods, length(tr$meta$countries),
              tr$meta$years[1], tr$meta$years[2], tr$meta$shock_scale, baci_dir, file.path(out, "truth.rds")))
}
