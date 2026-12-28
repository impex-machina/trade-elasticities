# ============================================================================
# R/direct_supply.R  (patch 0190)
#
# gamma from one regression instead of the pipeline's joint search: how much a
# pair's unit value moves with the demand it meets. A trial that did not advance
# (2026-12-28; docs/next_session_queue.md, (f), step 2): better where the truth
# is known, but on BACI its order of products does not go with how prices answer
# to demand. Nothing in the pipeline calls it.
#
# The equation. With Soderbery's demand and supply curves, exporter V's annual
# changes in market (I, g) satisfy
#     D = dln R + (sigma - 1) dln p = what the market has in common + a taste shock
#     dln p = beta D + a cost shock / (1 + sigma gamma),   beta = gamma / (1 + sigma gamma)
# D is the quantity demanded at an unchanged price, and it is observed once
# sigma is given. Less the market-year's mean, D~, only V's own taste shock is
# left in it. The estimator's assumption is that taste and cost shocks are
# unrelated, so for every pair
#     E[ D~ (dln p - beta D) ] = 0,
# one moment with gamma as the only unknown. No reference exporter, no export
# side, no starting value, no refreshes.
#
# Error in the data. A one-off error in a quantity enters dln p and D~ alike.
# As in Stages 2a and 2b (--stage2-moment-window 3), the products are of an
# annual change with the three-year change around it, which have no year's level
# in common.
#
# Averaging. A pair's own moment is noisy. Its ln gamma is taken to lie around
# its market's, the market's around its product's and the product's around an
# overall level, each with a spread estimated from the data (empirical Bayes; a
# grid over ln gamma in place of formulas, because beta is not linear in it, and
# Student's t with 4 degrees of freedom for the moment's error). A pair with
# fewer than `min_n` products of changes takes its market's value.
#
# The level. The averaging weighs steep-supply pairs more, because their prices
# are predicted better, so its level is too high (known truth: by half and
# more). The level is set apart: one factor on every gamma, such that the median
# product has the gamma of a plain regression pooled over its pairs.
#
# sigma comes from outside, one number per product (the pipeline's
# *_sigma_by_product.csv), and gamma's level hangs on it: both D and the step
# from beta to gamma contain it. On a synthetic panel (seed 20261021) sigma - 1
# 30% lower gives gammas a quarter as high, 40% higher four times as high; the
# order of products (rank correlation 0.98 and 0.90) and of a product's importers
# (0.89 and 0.83) changes far less. The outside check of
# analysis/direct_supply_trial.R gives a level that needs no sigma.
# ============================================================================

suppressPackageStartupMessages(library(data.table))

DSE_GRID <- seq(log(0.02), log(30), length.out = 72L)                          # ln gamma

.dse_sum <- function(x, id) if (is.matrix(x)) rowsum(x, id, reorder = TRUE) else as.vector(rowsum(x, id, reorder = TRUE))   # ids are 1..n, all present
.dse_max <- function(m) m[cbind(seq_len(nrow(m)), max.col(m, "first"))]

#' Annual changes of a pair's trade value and unit value, with the three-year change around each.
#' @param raw the pipeline's raw cache, or its rows for some products or years: importer, exporter, good, year, cusval, quantity.
#' @param uv_trim annual unit-value changes this large or larger are left out (the pipeline's trim).
#' @param min_exporters market-years with fewer exporters are left out.
#' @return one row per pair and year: dp, dr (annual), dp3, dr3 (three-year), and the codes pair, cell, prod, my (market-year), 1..n each; NULL if nothing is left.
dse_panel <- function(raw, uv_trim = 2, min_exporters = 3L) {
  d <- as.data.table(raw)[cusval > 0 & quantity > 0, .(importer = as.integer(importer), exporter = as.integer(exporter), good = as.character(good), year = as.integer(year), lr = log(cusval), lp = log(cusval / quantity))]
  setorder(d, importer, exporter, good, year); same <- function(k) d$importer == shift(d$importer, k) & d$exporter == shift(d$exporter, k) & d$good == shift(d$good, k)
  d[, ok := same(1L) & year - shift(year) == 1L]; d[, `:=`(dp = lp - shift(lp), dr = lr - shift(lr))]
  d <- d[ok %in% TRUE & abs(dp) < uv_trim, .(importer, exporter, good, year, dp, dr)]
  near <- function(k) d$importer == shift(d$importer, k) & d$exporter == shift(d$exporter, k) & d$good == shift(d$good, k) & abs(d$year - shift(d$year, k)) == 1L
  d[, `:=`(ok = near(1L) & near(-1L), dp3 = shift(dp) + dp + shift(dp, -1L), dr3 = shift(dr) + dr + shift(dr, -1L))]
  d <- d[ok %in% TRUE][, ok := NULL]; d <- d[, if (.N >= min_exporters) .SD, by = .(importer, good, year)]
  if (!nrow(d)) return(NULL)
  setorder(d, good, importer, exporter, year)
  d[, pair := .GRP, by = .(good, importer, exporter)]; d[, cell := .GRP, by = .(good, importer)]; d[, prod := .GRP, by = good]; d[, my := .GRP, by = .(good, importer, year)]
  setcolorder(d, c("importer", "exporter", "good", "year")); d[]
}

#' Each pair's moment and the size of its error.
#' @param d dse_panel(). @param sigma named by product, one sigma each.
#' @return one row per pair: n (products of changes), num and den (the moment is num - beta den), own and smooth (its error's variance
#'   from the pair's own series, and as its two variances imply; .dse_error() joins them), and beta_pooled, the product's plain regression.
dse_moments <- function(d, sigma, min_n = 6L) {
  s <- unname(sigma[d$good]); if (anyNA(s) || any(s <= 1)) stop("dse_moments(): every product needs a sigma above 1")
  P <- d$pair; n <- as.vector(tabulate(P)); avg <- function(x) .dse_sum(x, P) / n
  D <- d$dr + (s - 1) * d$dp; D3 <- d$dr3 + (s - 1) * d$dp3
  w <- rep(1, nrow(d)); less_mean <- function(x) x - (.dse_sum(w * x, d$my) / .dse_sum(w, d$my))[d$my]
  g <- d$prod[!duplicated(P)]                                                                  # d is sorted by pair
  for (i in 1:3) { v <- avg(less_mean(D)^2); w <- (1 / (v + 0.25 * as.vector(tapply(v, g, stats::median))[g]))[P] }     # exporters with calmer demand say more about the mean
  Dt <- less_mean(D); Dt3 <- less_mean(D3); qn <- (Dt * d$dp3 + Dt3 * d$dp) / 2; qd <- (Dt * D3 + Dt3 * D) / 2
  t <- d[!duplicated(pair), .(importer, exporter, good, pair, cell, prod)]; t[, `:=`(sigma = s[match(pair, P)], n = n, num = avg(qn), den = avg(qd), vd = avg(Dt^2))]
  use <- t$n >= min_n; b <- t[use, .(b = sum(num / vd) / sum(den / vd)), by = prod]; t[, beta_pooled := b$b[match(prod, b$prod)]]
  t[, beta_pooled := pmin(pmax(beta_pooled, 0.02), 0.95 / sigma)]; b0 <- t$beta_pooled[P]; b0[is.na(b0)] <- 0.02
  e <- d$dp - b0 * D; e <- e - avg(e)[P]; u <- qn - b0 * qd; u <- u - avg(u)[P]; c0 <- avg(u^2); ac <- 0
  for (h in 1:2) {                                                          # products one and two years apart share changes
    i <- seq_len(nrow(d) - h) + h; j <- i - h; apart <- d$year[i] - d$year[j]; k <- P[i] == P[j] & apart <= 2L
    ac <- ac + 2 * as.vector(tapply(((1 - apart / 3) * u[i] * u[j])[k], factor(P[i][k], levels = seq_along(n)), sum, default = 0)) / n
  }
  t[, `:=`(own = pmax(c0 + ac, 0.3 * c0) / pmax(n - 3, 1), smooth = vd * avg(e^2) / n, vd = NULL)][]
}

#' The error's variance: the longer a pair's series, the more its own counts. @param t dse_moments() of all products together.
.dse_error <- function(t) { k <- t[n >= 8L, exp(mean(log(own / smooth)))]; w <- t$n / (t$n + 15); exp(w * log(pmax(t$own, 1e-15)) + (1 - w) * log(pmax(k * t$smooth, 1e-15))) }

#' The three levels at given spreads: the likelihood, or with post = TRUE the estimates.
#' @param L ln likelihood of each pair's moment over DSE_GRID. @param cell,prod the pair's market and the market's product, coded 1..n.
#' @param th ln spreads of pairs within a market, markets within a product, products; the overall ln gamma.
.dse_levels <- function(L, cell, prod, th, post = FALSE) {
  X <- DSE_GRID; kern <- function(s) { z <- exp(-0.5 * outer(X, X, function(a, b) (b - a) / s)^2); z / rowSums(z) }
  sp <- exp(pmin(pmax(th[1:3], log(0.09)), log(3))); Kp <- kern(sp[1]); Kc <- kern(sp[2]); lift <- function(M, K) { a <- .dse_max(M); log(pmax(exp(M - a) %*% t(K), 1e-300)) + a }
  Lm <- lift(L, Kp); S <- .dse_sum(Lm, cell); Fm <- lift(S, Kc); G <- .dse_sum(Fm, prod); pr <- -0.5 * ((X - th[4]) / sp[3])^2; pr <- pr - log(sum(exp(pr))); Tm <- sweep(G, 2, pr, "+"); a <- .dse_max(Tm)
  if (!post) return(sum(a + log(rowSums(exp(Tm - a)))))
  dn <- function(M) exp(M - .dse_max(M)); mean_of <- function(M) { p <- dn(M); as.vector(p %*% X / rowSums(p)) }
  down <- function(M, K) log(pmax(dn(M) %*% K, 1e-300))                                  # what the level above says, without this one's own part
  mc <- down(Tm[prod, , drop = FALSE] - Fm, Kc) + S; mv <- down(mc[cell, , drop = FALSE] - Lm, Kp) + L
  list(pair = mean_of(mv), cell = mean_of(mc), prod = mean_of(Tm), spreads = sp)
}

#' gamma for every pair of the raw cache's products that have a sigma.
#' @param raw,uv_trim,min_exporters see dse_panel(). @param sigma named by product. @param min_n,df see the header.
#' @param spread_pairs with more pairs than this the three spreads come from about this many: every k-th market of every product.
#' @param chunk products handled at once; it changes the memory needed, not the result.
#' @return list: pairs (importer, exporter, good, n, gamma), cells, products (gamma; gamma_pooled, the plain regression's),
#'   spreads (s.d. of ln gamma: pairs within a market, markets within a product, products), level_factor (what set the level).
direct_supply <- function(raw, sigma, uv_trim = 2, min_exporters = 3L, min_n = 6L, df = 4, spread_pairs = 40000L, chunk = 25L) {
  raw <- as.data.table(raw); goods <- sort(intersect(unique(as.character(raw$good)), names(sigma))); each <- split(goods, (seq_along(goods) - 1L) %/% chunk)
  t <- rbindlist(lapply(each, function(g) { d <- dse_panel(raw[good %in% g], uv_trim, min_exporters); if (is.null(d)) NULL else dse_moments(d, sigma, min_n)[, c("pair", "cell", "prod") := NULL] }))
  if (!nrow(t) || !any(t$n >= min_n)) stop("direct_supply(): no pair with ", min_n, " products of changes"); t[, v := .dse_error(t)]
  u <- t[n >= min_n]; g <- exp(DSE_GRID); have <- unique(u$good)
  part <- function(x) {                                                     # some markets' pairs, their codes and likelihoods
    x <- copy(x); x[, cell := .GRP, by = .(good, importer)]; x[, prod := .GRP, by = good]
    list(x = x, prod = x[!duplicated(cell), prod], L = -(df + 1) / 2 * log1p((x$num - outer(rep(1, nrow(x)), g) / (1 + outer(x$sigma, g)) * x$den)^2 / x$v / df))
  }
  k <- ceiling(nrow(u) / spread_pairs); u[, `:=`(p = .GRP, m = rleid(importer)), by = good]; q <- part(if (k > 1) u[(m + p) %% k == 0L] else u)          # u is sorted by product and importer
  th <- log(c(0.35, 0.5, 0.7, 0.7)); best <- Inf; evaluations <- 0L
  for (again in 1:6) {                                                      # Nelder-Mead can stall: from where it stopped, with new steps of 0.4 in logs, until that gains nothing
    o <- stats::optim(rep(0, 4), function(z) -.dse_levels(q$L, q$x$cell, q$prod, th + 4 * z), method = "Nelder-Mead", control = list(maxit = 300, reltol = 0.002 / max(1, abs(min(best, 1e6)))))
    evaluations <- evaluations + o$counts[[1L]]; gain <- best - o$value; if (gain > 0) { best <- o$value; th <- th + 4 * o$par; th[1:3] <- pmin(pmax(th[1:3], log(0.09)), log(3)) }
    if (gain < 0.02) break
  }
  est <- lapply(split(have, (seq_along(have) - 1L) %/% chunk), function(k) {
    q <- part(u[good %in% k]); r <- .dse_levels(q$L, q$x$cell, q$prod, th, post = TRUE); x <- q$x
    list(spreads = r$spreads, pairs = x[, .(importer, exporter, good, lg = r$pair)], cells = x[!duplicated(cell), .(importer, good, lg = r$cell[cell])], products = x[!duplicated(prod), .(good, lg = r$prod[prod], gamma_pooled = beta_pooled / (1 - sigma * beta_pooled))])
  })
  all <- function(k) rbindlist(lapply(est, `[[`, k)); own <- all("pairs"); cells <- all("cells"); products <- all("products")
  shift_by <- stats::median(log(products$gamma_pooled)) - stats::median(own[, .(m = stats::median(lg)), by = good]$m)
  for (x in list(own, cells, products)) x[, gamma := exp(lg + shift_by)][, lg := NULL]
  pairs <- t[, .(importer, exporter, good, n)]; pairs[own, on = c("importer", "exporter", "good"), own := i.gamma]; pairs[cells, on = c("importer", "good"), market := i.gamma]; pairs[products, on = "good", product := i.gamma]; pairs[, gamma := fcoalesce(own, market, product)]
  setorder(pairs, importer, exporter, good); setcolorder(products, c("good", "gamma", "gamma_pooled"))
  list(pairs = pairs[, .(importer, exporter, good, n, gamma)], cells = cells[], products = products[], spreads = stats::setNames(est[[1L]]$spreads, c("pairs", "markets", "products")), level_factor = exp(shift_by), log_likelihood = -best, evaluations = evaluations)
}

# what a Stage-2b table says about its own gamma, and nothing about another one
DSE_OLD_GAMMA <- c("gamma_se", "gamma_se_total", "gamma_se_status", "gamma_exposure", "gamma_shrink_wt", "gamma_v_resid", "dgamma_dsigma", "obj_value", "opt_tariff_all", "opt_tariff_total")

#' The same rows with this gamma in place of the pipeline's: a pair's own estimate, else its market's, else its product's; opt_tariff
#' and the supply elasticity again from it. The columns about the old gamma are emptied.
#' @param tab a Stage-2b table (importer, exporter, good, sigma, avg_trade, gamma, opt_tariff, ...). @param fit direct_supply().
#' @param rows which rows enter a market's opt_tariff (the table's own rule: rows it estimated); default all with a gamma.
direct_supply_fill <- function(tab, fit, opt_tariff_fun, rows = NULL) {
  x <- as.data.table(tab); x[, `:=`(.i = as.integer(importer), .e = as.integer(exporter), .g = as.character(good))]; x[, .o := .I]
  x[fit$pairs, on = c(.i = "importer", .e = "exporter", .g = "good"), .own := i.gamma]; x[fit$cells, on = c(.i = "importer", .g = "good"), .market := i.gamma]; x[fit$products, on = c(.g = "good"), .product := i.gamma]
  x[, gamma := fcoalesce(.own, .market, .product)]; x[, .use := if (is.null(rows)) !is.na(gamma) else rows & !is.na(gamma)]
  x[, opt_tariff := if (any(.use)) opt_tariff_fun(gamma[.use], sigma[.use][1L], avg_trade[.use]) else NA_real_, by = .(.i, .g)]
  if ("supply_elasticity" %in% names(x)) x[, supply_elasticity := ifelse(gamma > 0, 1 / gamma, NA_real_)]
  for (k in intersect(DSE_OLD_GAMMA, names(x))) set(x, j = k, value = x[[k]][NA_integer_])
  setorder(x, .o); x[, c(".i", ".e", ".g", ".o", ".own", ".market", ".product", ".use") := NULL][]
}
