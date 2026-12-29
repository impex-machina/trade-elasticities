#!/usr/bin/env Rscript
# ============================================================================
# analysis/sigma_exporter_prices_census.R  (patch 0197)
#
# The level of sigma, and the products' order by it, measured apart from the
# estimator: how much less does an exporter sell when all its prices rise? The
# rule that reads this script is in docs/next_session_queue.md, (j).
#
# Why. The estimator takes sigma from the prices and sales of one product at a
# time. On BACI the two hardly move together: what gets dearer often is also
# better, more wanted, or another mix of goods under the same code. The estimator
# assumes that this does not happen, and where it does, panels with a true sigma
# of 1.7 and of 3 come back nearly alike (validation/known_truth_sigma_level.R).
#
# The measure. Take the change over 1, 3, 5 or 10 years in what exporter V sells
# of product g in market I (its value, r) and in its unit value (p), both less
# their mean over the sellers of g in I that year. By the model r = (1 - sigma) p
# plus whatever else makes V's product more or less wanted. In place of p's own
# movement use the part that comes with a change in V's costs, seen in what
# happens to all its products at once: V's average price change over its flows of
# products from other HS chapters than g's. That is no change in the quality or
# the mix of g. sigma is 1 less the instrumental-variable slope of r on p.
#
# The supply slope. When all that V makes is more wanted, its prices rise a little
# and its sales a lot, and read as a cost change that would pull sigma down. How
# much prices rise with sales has been measured: 0.028% for 1% (patch 0194). So
# V's average sales change over the same flows, times 0.028, is taken out of its
# average price change, and what is left is read as V's costs. Read as well: with
# nothing taken out (a slope of 0) and with 0.135, the steepest that BACI has shown
# (patch 0192, an exporter's markets together). `even` is the slope at which the
# published sigma would be right.
#
# Two versions of V's price change:
#   same    over the years of the change itself;
#   around  over one year more at either end. What is recorded wrongly in one year
#           for all of V's goods changes p of that year, and not sales; it moves
#           `same`, and pulls sigma towards 1, but not `around`.
# Each is read twice:
#   plain   as it stands. Exporters that grow fast sell more whatever their prices
#           do, and if their prices drift as they grow, that ends up in sigma;
#   net     with each exporter's own average change over the years taken out.
#
# What it is set against: `published`, the published sigmas of the products,
# averaged with the weights that the products have in the measure. `factor` is the
# number by which every published sigma - 1 would have to be multiplied to agree.
#
# The products' order. The products are cut into thirds by their published sigma
# and each third gets a sigma of its own; the difference between the highest and the
# lowest has its own interval, since what moves both drops out of it. And each
# product's own sigma with its error: how much of their spread is real, does it come
# back in the other half of the years, does it go with the published one?
#
# Which flows. At least 100 thousand dollars at the start of the change: BACI rounds
# quantities to a kilogram, and small flows have erratic unit values. A market
# counts with 4 sellers or more. Left out: unit-value changes of 4 or more in logs,
# and exporters with fewer than 200 flows in other chapters.
#
# Read as well, over 3 years: both halves of the years; years without a new edition
# of the HS; flows of every size; flows of 1 million dollars or more (also over 10
# years); importers by size; groups of products.
#
# Intervals: two standard errors, the wider counts. One leaves out one exporter at a
# time (the euro area's members, whose currency is one, together); the other goes by
# year with a lag window as long as the change (Driscoll and Kraay). The error of the
# supply slope is added to either.
#
# Beside it: how a pair's own lasting price and sales changes go together, for all
# importers and for the United States and China, where it had been seen in a public
# extract. The estimator takes sigma from this. With gamma near 0, where prices put
# it, its import block would give 1 less the covariance over the variance of price.
#
# What it cannot tell. V's quality or its mix of goods may change in all chapters at
# once; that would pull sigma down, as unit values that are recorded another way for
# years would. So a low reading is weaker evidence than a high one.
#
# Usage (repo root; local, no EC2, $0):
#   Rscript analysis/sigma_exporter_prices_census.R --raw FILE
#       [--products data/derived/product/baci_hs92_v202601_elast_hs4_product_summary.csv]
#       [--release v0170] [--chunk 3000000]
#       [--json results/sigma_exporter_prices_census_<release>.json]
#       [--md docs/results/sigma_exporter_prices_census_<release>.md]
# FILE: a raw cache of all products and years (*_raw_cache.rds). It is gone through
# twice, a few products at a time (--chunk: rows held at once).
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

SXP_LAGS <- c(1L, 3L, 5L, 10L)                                               # changes over so many years
SXP_MAIN <- 3L                                                               # where the samples, the thirds' order and the products are read
SXP_LONG <- 10L
SXP_SLOPE <- c(measured = 0.028, none = 0, steepest = 0.135)                 # how much prices rise with 1% more sales; the first one counts
SXP_SLOPE_SE <- 0.0052                                                       # the first one's standard error (docs/results/exporter_supply_census_v0161.md)
SXP_FLOW <- 100                                                              # thousand dollars at the start of the change
SXP_LARGE <- 1000
SXP_SELLERS <- 4L                                                            # a market with fewer sellers is left out
SXP_LEFT <- 200L                                                             # flows of other chapters an exporter's averages have to rest on
SXP_FIRST <- 3.2                                                             # a product's own sigma is read if its first stage's t exceeds this (an F of 10)
SXP_EXPORTERS <- 10                                                          # and it rests on so many exporters
SXP_FOLD <- 300L                                                             # so many tables of sums are held before they are added up
SXP_GROUPS <- list(food = 1:24, minerals = 25:27, chemicals = 28:40, light = 41:67, metals = 68:83, machinery = 84:97)
SXP_EURO <- c(40L, 56L, 58L, 196L, 233L, 246L, 251L, 276L, 300L, 372L, 380L, 428L, 440L, 442L, 470L, 528L, 620L, 703L, 705L, 724L)
SXP_TWO <- c("United States" = 842L, China = 156L)
SXP_KEYS <- c("c", "t", "third", "group", "half", "quiet", "spec", "net")

#' Changes over `lag` years of a block of products. @param e rows of prc_code()'s d for whole products.
#' @return imp, exp, g, t, r0 (sales at the start), p, r (changes in ln unit value and ln sales): flows of `flow` or more at the start.
sxp_changes <- function(e, lag, flow = SXP_FLOW) {
  n <- nrow(e); at <- integer(n); if (n > 1L) for (h in seq_len(min(lag, n - 1L))) { i <- (h + 1L):n; hit <- which(e$pid[i] == e$pid[i - h] & e$year[i] - e$year[i - h] == lag); at[i[hit]] <- i[hit] - h }
  i <- which(at > 0L); b <- at[i]; k <- e$r[b] >= flow; i <- i[k]; b <- b[k]; p <- log(e$r[i] / e$q[i]) - log(e$r[b] / e$q[b]); k <- abs(p) < 4; i <- i[k]; b <- b[k]
  data.table(imp = e$imp[i], exp = e$exp[i], g = e$g[i], t = e$year[i], r0 = e$r[b], p = p[k], r = log(e$r[i] / e$r[b]))
}

#' How a pair's lasting price and sales changes go together: products of an annual change and the three-year change around it, which share no one-off error,
#' net of the market's mean (4 sellers or more, unit-value changes below 2 in logs, flows of any size: the estimator's own rows, more or less).
#' @param e rows of prc_code()'s d for whole products. @param N the number of countries. @return g and imp with the sums vp, vr, c and n.
sxp_moves <- function(e, N, pr) {
  n <- nrow(e); if (n < 4L) return(NULL); i <- 3:(n - 1L); i <- i[e$pid[i - 2L] == e$pid[i + 1L] & e$year[i + 1L] - e$year[i - 2L] == 3L]; if (!length(i)) return(NULL)      # sorted by pair and year: four rows in a row are four years in a row
  u <- log(e$r / e$q); v <- log(e$r); p <- u[i] - u[i - 1L]; k <- abs(p) < 2; i <- i[k]; if (!length(i)) return(NULL); cols <- list(p1 = p[k], r1 = v[i] - v[i - 1L], p3 = u[i + 1L] - u[i - 2L], r3 = v[i + 1L] - v[i - 2L]); g0 <- min(e$g) - 1L; y0 <- min(e$year); at <- e$imp[i] + N * (e$g[i] - g0 - 1L) + N * (max(e$g) - g0) * (e$year[i] - y0); w <- match(at, sort(unique(at))); m <- tabulate(w); k <- m[w] >= SXP_SELLERS; if (!any(k)) return(NULL)
  i <- i[k]; w <- match(w[k], sort(unique(w[k]))); x <- pr$.prc_less(lapply(cols, `[`, k), w, tabulate(w)); data.table(g = e$g[i], imp = e$imp[i], vp = x$p1 * x$p3, vr = x$r1 * x$r3, c = (x$p1 * x$r3 + x$r1 * x$p3) / 2, n = 1)[, lapply(.SD, sum), by = .(g, imp)]
}

#' The median product's variance of price and of sales, their covariance and correlation, and what sigma would be at a gamma of 0. @param m sxp_moves(), all blocks.
sxp_moved <- function(m, countries) {
  one <- function(x, who) { y <- x[, lapply(.SD, sum), by = g, .SDcols = c("vp", "vr", "c", "n")][, .(vp = vp / n, vr = vr / n, c = c / n)]; md <- stats::median; ok <- y$vp > 0 & y$vr > 0; data.table(importers = who, products = nrow(y), var_p = md(y$vp), cov = md(y$c), var_v = md(y$vr), cor = if (any(ok)) md(y$c[ok] / sqrt(y$vp[ok] * y$vr[ok])) else NA_real_, at_flat = if (any(y$vp > 0)) md(1 - y$c[y$vp > 0] / y$vp[y$vp > 0]) else NA_real_) }
  rbindlist(c(list(one(m, "all")), lapply(names(SXP_TWO), function(k) { x <- m[countries[imp] == SXP_TWO[[k]]]; if (nrow(x)) one(x, k) })))
}

#' The third of the products by published sigma that each belongs to: 1 the lowest, 3 the highest.
sxp_thirds <- function(s) as.integer(ceiling(3 * frank(s, ties.method = "first") / length(s)))

# The sums a reading is made of, one row per case: z is the exporter's average price change, v its average sales change; p, r the flow's own; s the
# product's published sigma times p. The instrument is z - w v. @return a (with the price), b (with sales), s, z (with itself).
.sxp_parts <- function(m, w) list(a = m[, "zp"] - w * m[, "vp"], b = m[, "zr"] - w * m[, "vr"], s = m[, "zs"] - w * m[, "vs"], z = m[, "zz"] - 2 * w * m[, "zv"] + w^2 * m[, "vv"])
.sxp_fit <- function(m, w) { x <- .sxp_parts(m, w); 1 - x$b / x$a }
.sxp_rows <- function(x, by) { v <- setdiff(names(x), SXP_KEYS); y <- x[, lapply(.SD, sum), by = by, .SDcols = v]; m <- as.matrix(y[, v, with = FALSE]); rownames(m) <- y[[by]]; m }
# what each year adds to the error of sigma: its rows' share in the estimate's first-order error
.sxp_years <- function(B, w) { x <- .sxp_parts(t(colSums(B)), w); u <- .sxp_parts(B, w); -(u$b - x$b / x$a * u$a) / x$a }
# from the errors by year their standard error with a lag window (years without rows add nothing)
.sxp_window <- function(e, lag) { t <- as.integer(names(e)); T <- length(e); y <- min(t):max(t); v <- numeric(length(y)); v[match(t, y)] <- e; n <- length(y); W <- sum(v^2); for (j in seq_len(min(lag, n - 1L))) W <- W + 2 * (1 - j / (lag + 1)) * sum(v[-seq_len(j)] * v[seq_len(n - j)]); sqrt(max(W, 0) * T / (T - 1)) }

#' A sigma with its interval, or the difference between two. @param A sums by exporter (c), @param B by year (t). @param w,w_se the supply slope and its
#' standard error, which widens the interval. @param less the same of the sums to set against them. @return sigma, lo, hi, se, se_years; without `less` also published, factor, even (the supply slope at which the
#' published sigma would be right), first (what an exporter's change passes on to a flow's price), strength (its t), n, exporters. NULL with too little to read.
sxp_read <- function(A, B, lag, w = SXP_SLOPE[[1L]], w_se = 0, less = NULL, level = 0.95) {
  if (!nrow(A) || !nrow(B)) return(NULL); a <- .sxp_rows(A, "c"); b <- .sxp_rows(B, "t"); if (nrow(a) < 3L || nrow(b) < 3L) return(NULL); S <- colSums(a); s <- .sxp_fit(t(S), w); bend <- function(S) (.sxp_fit(t(S), w + 1e-4) - .sxp_fit(t(S), w - 1e-4)) / 2e-4; v <- bend(S); drop <- function(m, id) { q <- matrix(0, length(id), ncol(m), dimnames = list(id, colnames(m))); q[rownames(m), ] <- m; q }
  if (is.null(less)) { ids <- rownames(a); rest <- sweep(-a, 2L, S, "+"); j <- .sxp_fit(rest, w); e <- .sxp_years(b, w); names(e) <- rownames(b) } else {
    a2 <- .sxp_rows(less$A, "c"); b2 <- .sxp_rows(less$B, "t"); if (nrow(a2) < 3L || nrow(b2) < 3L) return(NULL); S2 <- colSums(a2); ids <- union(rownames(a), rownames(a2)); s <- s - .sxp_fit(t(S2), w); v <- v - bend(S2); j <- .sxp_fit(sweep(-drop(a, ids), 2L, S, "+"), w) - .sxp_fit(sweep(-drop(a2, ids), 2L, S2, "+"), w)
    yr <- union(rownames(b), rownames(b2)); e <- .sxp_years(drop(b, yr), w) - .sxp_years(drop(b2, yr), w); names(e) <- yr }
  C <- length(ids); out <- function(j, s) sqrt((C - 1) / C * sum((j - s)^2)); se <- out(j, s); sy <- .sxp_window(e, lag); half <- sqrt(max(stats::qt((1 + level) / 2, C - 1) * se, stats::qt((1 + level) / 2, length(e) - 1) * sy)^2 + (stats::qnorm((1 + level) / 2) * v * w_se)^2); o <- data.table(sigma = unname(s), lo = unname(s) - half, hi = unname(s) + half, se = se, se_years = sy)
  if (is.null(less)) { x <- .sxp_parts(t(S), w); y <- .sxp_parts(rest, w); f <- unname(x$a / x$z); p <- unname(x$s / x$a); o[, `:=`(published = p, factor = (sigma - 1) / (p - 1), even = unname((S["zs"] - S["zp"] + S["zr"]) / (S["vs"] - S["vp"] + S["vr"])), first = f, strength = f / out(y$a / y$z, f), n = unname(S["n"]), exporters = C)] }; o
}

#' The measurement.
#' @param code prc_code() of analysis/price_response_census.R. @param sigma good, sigma: the published one. @param pr that script, sourced.
#' @param slope,slope_se the supply slopes, the one that counts first, and that one's standard error. @param chunk rows held at once. @param left SXP_LEFT.
#' @return levels: one row per reading (by, net, sample, years, lag, slope) with sxp_read()'s columns; thirds: the same by third, with the difference
#'   between the highest and the lowest (`gap`: the published one in `published`); groups; products, by_product: see sxp_products(); moves: sxp_moved().
sxp_measure <- function(code, sigma, pr, slope = SXP_SLOPE, slope_se = SXP_SLOPE_SE, lags = SXP_LAGS, main = SXP_MAIN, long = SXP_LONG, chunk = 3e6, left = SXP_LEFT, say = function(...) NULL) {
  d <- code$d; N <- length(code$countries); G <- length(code$goods); chap <- as.integer(substr(code$goods, 1L, 2L)); y0 <- min(d$year); T <- max(d$year) - y0 + 1L; H <- 99L; w0 <- slope[[1L]]
  s <- as.data.table(sigma)[, .(good = sprintf("%04d", as.integer(as.character(good))), sigma)]; own <- s$sigma[match(sprintf("%04d", as.integer(code$goods)), s$good)]; if (anyNA(own)) stop("no published sigma for ", sum(is.na(own)), " of the raw cache's products"); third <- sxp_thirds(own); group <- rep(length(SXP_GROUPS), 99L); for (k in seq_along(SXP_GROUPS)) group[SXP_GROUPS[[k]]] <- k
  size <- frank(-pr$.prc_sum(d$imp, N, list(r = d$r))$r, ties.method = "first"); kind <- c("largest", "middle", "small")[findInterval(size, pr$PRC_SIZES + 1L) + 1L]; cl <- code$countries; cl[cl %in% SXP_EURO] <- 0L
  rows <- tabulate(d$g, G); last <- cumsum(as.numeric(rows)); block <- as.integer(factor(floor((last - rows / 2) / chunk))); ends <- vapply(split(last, block), max, 0); starts <- c(1, ends[-length(ends)] + 1)
  S <- rbind(CJ(by = "same", lag = lags, what = c("all", "large", "every", "largest", "middle", "small"), sorted = FALSE)[what == "all" | lag == main | (what == "large" & lag == long)], data.table(by = "around", lag = lags, what = "all")); top <- S[, which(by == "same" & what == "all" & lag == main)]
  half <- function(t, lag) fifelse(t < pr$PRC_SPLIT, 1L, fifelse(t - lag >= pr$PRC_SPLIT, 2L, 0L)); quiet <- function(t, lag) !vapply(t, function(y) any((y - lag + 1L):y %in% c(pr$PRC_HS, pr$PRC_HS + 1L)), NA)
  groups <- function(i, v, n, least) { m <- tabulate(v[i], n); i <- i[m[v[i]] >= least]; v <- v[i]; list(i = i, v = v, m = tabulate(v, n)) }
  each <- function(k, f, lags, small = NULL) {                               # f(changes with y, the year's number, and v, their market's; block) for every horizon; flows of any size at the horizon `small`
    e <- d[starts[k]:ends[k]]; g0 <- min(e$g) - 1L; NG <- max(e$g) - g0; per <- N * NG; for (L in lags) { x <- sxp_changes(e, L, if (identical(L, small)) 0 else SXP_FLOW); if (nrow(x)) f(x[, y := t - y0 + 1L][, v := imp + N * (g - g0 - 1L) + per * (y - 1L)], list(L = L, g0 = g0, NG = NG, per = per, n = per * T)) }
    if (k %% 5L == 0L || k == length(ends)) say(sprintf("block %d of %d", k, length(ends)))
  }
  wide <- sort(unique(c(lags, lags + 2L))); say("first pass: every exporter's average changes, by chapter"); M <- lapply(stats::setNames(wide, wide), function(L) list(p = numeric(N * T * H), r = numeric(N * T * H), n = numeric(N * T * H)))
  moves <- list(); for (k in seq_along(ends)) { moves[[k]] <- sxp_moves(d[starts[k]:ends[k]], N, pr); each(k, function(x, b) { q <- groups(seq_len(nrow(x)), x$v, b$n, SXP_SELLERS); if (!length(q$i)) return(); u <- pr$.prc_less(list(p = x$p[q$i], r = x$r[q$i]), q$v, q$m); a <- pr$.prc_sum(x$exp[q$i] + N * (x$y[q$i] - 1L) + N * T * (chap[x$g[q$i]] - 1L), N * T * H, c(u, list(n = rep(1, length(q$i))))); L <- as.character(b$L); for (n in names(a)) M[[L]][[n]] <<- M[[L]][[n]] + a[[n]] }, wide) }; moves <- rbindlist(moves)
  cube <- function(a) array(a, c(N, T, H)); left_out <- function(L) { m <- M[[as.character(L)]]; n <- cube(m$n); k <- as.vector(rowSums(n, dims = 2L)) - n; lapply(m[c("p", "r")], function(a) { a <- cube(a); z <- (as.vector(rowSums(a, dims = 2L)) - a) / k; z[k < left] <- NA_real_; z }) }
  later <- function(z) { o <- array(NA_real_, dim(z)); if (T > 1L) o[, -T, ] <- z[, -1L, ]; o }                                    # a change that ends a year later
  Z <- lapply(stats::setNames(c("same", "around"), c("same", "around")), function(by) lapply(stats::setNames(lags, lags), function(L) {
    z <- if (by == "same") left_out(L) else lapply(left_out(L + 2L), later); n <- cube(M[[as.character(L)]]$n); n[is.na(z$p)] <- 0; k <- rowSums(aperm(n, c(1L, 3L, 2L)), dims = 2L)      # flows behind each year, by exporter and chapter
    own_mean <- function(a) { a[is.na(a)] <- 0; rowSums(aperm(a * n, c(1L, 3L, 2L)), dims = 2L) / k }; less <- function(a) { m <- own_mean(a); for (t in seq_len(T)) a[, t, ] <- a[, t, ] - m; a }; list(z = z$p, v = z$r, zn = less(z$p), vn = less(z$r))
  })); rm(M)
  pick <- function(x, j, b) {                                                # the rows of a reading, their markets, and its columns
    i <- cbind(x$exp, x$y, chap[x$g]); a <- Z[[S$by[j]]][[as.character(b$L)]]; z <- a$z[i]; what <- S$what[j]; keep <- is.finite(z) & is.finite(a$zn[i]) & x$r0 >= switch(what, every = 0, large = SXP_LARGE, SXP_FLOW); if (what %in% kind) keep <- keep & kind[x$imp] == what
    q <- groups(which(keep), x$v, b$n, SXP_SELLERS); i <- i[q$i, , drop = FALSE]; q$cols <- list(z = z[q$i], v = a$v[i], zn = a$zn[i], vn = a$vn[i], p = x$p[q$i], r = x$r[q$i]); q
  }
  say("second pass: the sums"); A <- B <- O <- list(); add <- function(id, m) as.data.table(c(list(id = id), m))[, lapply(.SD, sum), by = id]; fold <- function(l) { x <- rbindlist(l, use.names = TRUE); k <- intersect(SXP_KEYS, names(x)); list(x[, lapply(.SD, sum), by = k, .SDcols = setdiff(names(x), k)]) }
  for (k in seq_along(ends)) { each(k, function(x, b) for (j in S[, which(lag == b$L)]) {
    q <- pick(x, j, b); if (!length(q$i)) next; o <- x[q$i, .(exp, g, t, y)]; h <- half(o$t, b$L); f <- quiet(y0 + seq_len(T) - 1L, b$L)[o$y]; kk <- third[o$g] - 1L + 3L * (group[chap[o$g]] - 1L); g <- own[o$g]; u <- pr$.prc_less(q$cols, q$v, q$m)
    for (net in c(FALSE, TRUE)) {
      z <- if (net) u$zn else u$z; v <- if (net) u$vn else u$v; m <- list(zp = z * u$p, zr = z * u$r, zs = z * u$p * g, vp = v * u$p, vr = v * u$r, vs = v * u$p * g, zz = z^2, zv = z * v, vv = v^2, n = rep(1, nrow(o)))
      s <- add(o$exp + N * (kk + 18L * (h + 3L * f)), m); i <- s$id - 1L; A[[length(A) + 1L]] <<- s[, `:=`(c = cl[i %% N + 1L], third = (i %/% N) %% 3L + 1L, group = (i %/% (3L * N)) %% 6L + 1L, half = (i %/% (18L * N)) %% 3L, quiet = i >= 54L * N, spec = j, net = net, id = NULL)]
      s <- add(o$y + T * kk, m); i <- s$id - 1L; B[[length(B) + 1L]] <<- s[, `:=`(t = i %% T + y0, third = (i %/% T) %% 3L + 1L, group = i %/% (3L * T) + 1L, spec = j, net = net, id = NULL)]
      if (j == top) { z <- z - w0 * v; s <- add(o$exp + N * ((o$g - b$g0 - 1L) + b$NG * h), list(zp = z * u$p, zr = z * u$r, zz = z^2, n = m$n)); i <- s$id - 1L; O[[length(O) + 1L]] <<- s[, `:=`(imp = i %% N + 1L, g = (i %/% N) %% b$NG + b$g0 + 1L, half = i %/% (N * b$NG), net = net, id = NULL)] }
    }
  }, lags, main); if (length(A) > SXP_FOLD) { A <- fold(A); B <- fold(B) } }                         # the sums of many blocks take room
  if (!length(A)) stop("no exporter has ", left, " flows of other chapters in a year, and with fewer its averages are not read: give a raw cache of all products"); A <- rbindlist(A, use.names = TRUE); B <- rbindlist(B, use.names = TRUE); O <- rbindlist(O, use.names = TRUE); lab <- c("low", "middle", "high"); say("the readings")
  read <- function(j, nt) {
    a <- A[spec == j & net == nt]; b <- B[spec == j & net == nt]; L <- S$lag[j]; if (!nrow(a)) return(NULL); tag <- function(r, sample = S$what[j], years = "all", w = w0) if (!is.null(r)) cbind(data.table(by = S$by[j], net = nt, sample = sample, years = years, lag = L, slope = w), r); hb <- half(b$t, L); qb <- quiet(b$t, L)
    if (S$what[j] != "all") return(list(levels = tag(sxp_read(a, b, L, w0, slope_se)))); first <- S$by[j] == "same"
    lev <- rbindlist(c(lapply(seq_along(slope), function(k) tag(sxp_read(a, b, L, slope[[k]], if (k == 1L) slope_se else 0), w = slope[[k]])), list(tag(sxp_read(a[half == 1L], b[hb == 1L], L, w0, slope_se), years = "early"), tag(sxp_read(a[half == 2L], b[hb == 2L], L, w0, slope_se), years = "late"), if (L <= main) tag(sxp_read(a[(quiet)], b[qb], L, w0, slope_se), years = "no_new_hs"))))
    cut <- function(yrs, i, h) { t3 <- lapply(1:3, function(k) tag(sxp_read(a[i][third == k], b[h][third == k], L, w0, slope_se), lab[k], yrs)); g <- sxp_read(a[i][third == 3L], b[h][third == 3L], L, w0, slope_se, less = list(A = a[i][third == 1L], B = b[h][third == 1L])); if (!is.null(g) && !is.null(t3[[1L]]) && !is.null(t3[[3L]])) g <- cbind(g, published = t3[[3L]]$published - t3[[1L]]$published); rbindlist(c(t3, list(tag(g, "gap", yrs))), fill = TRUE) }
    th <- rbindlist(c(list(cut("all", rep(TRUE, nrow(a)), rep(TRUE, nrow(b)))), if (L == main) list(cut("early", a$half == 1L, hb == 1L), cut("late", a$half == 2L, hb == 2L))), fill = TRUE)
    gr <- if (L == main && first) rbindlist(lapply(seq_along(SXP_GROUPS), function(k) if (any(a$group == k)) tag(sxp_read(a[group == k], b[group == k], L, w0, slope_se), names(SXP_GROUPS)[k]))); list(levels = lev, thirds = th, groups = gr)
  }
  z <- unlist(lapply(seq_len(nrow(S)), function(j) list(read(j, FALSE), read(j, TRUE))), recursive = FALSE); bind <- function(k) rbindlist(lapply(z, `[[`, k), fill = TRUE)
  c(list(levels = bind("levels"), thirds = bind("thirds"), groups = bind("groups")), sxp_products(O, own, code$goods, pr), list(moves = if (nrow(moves)) sxp_moved(moves, code$countries) else moves, exporters = N, goods = G, years = range(d$year), rows = nrow(d)))
}

#' What the products' own sigmas say. @param O sums by product (g), exporter (imp), half and net. @param own the published sigmas.
#' @return products: for each version how many could be read, their median sigma and the published one's, the s.d. of the true ones and the share of the
#'   spread that is real, the rank correlation between the halves and with the published sigma; by_product.
sxp_products <- function(O, own, goods, pr) {
  one <- function(s) pr$prc_by_product(s[, .(g, imp, zp = zr, zr = zp, zz, n)])[importers >= SXP_EXPORTERS & first > SXP_FIRST & is.finite(se) & se > 0][, .(g, sigma = 1 - response, se, first, exporters = importers)]; by_product <- list()   # prc_by_product() gives price on sales: here the two change places
  z <- rbindlist(lapply(c(FALSE, TRUE), function(nt) {
    s <- O[net == nt]; a <- one(s); if (nrow(a) < 4L) return(data.table(net = nt, products = nrow(a), of = length(goods))); e <- one(s[half == 1L]); l <- one(s[half == 2L]); h <- merge(e[, .(g, early = sigma)], l[, .(g, late = sigma)], by = "g"); none <- list(r = NA_real_, lo = NA_real_, hi = NA_real_); r <- if (nrow(h) > 3L) pr$prc_rank(h$early, h$late) else none; w <- pr$prc_rank(a$sigma, own[a$g]); sp <- pr$prc_spread(a$sigma, a$se)
    by_product[[length(by_product) + 1L]] <<- a[, .(net = nt, good = goods[g], sigma, se, first, exporters, published = own[g])]
    data.table(net = nt, products = nrow(a), of = length(goods), median = stats::median(a$sigma), published = stats::median(own[a$g]), mean = sp$mean, mean_se = sp$se, sd = sp$sd, real = sp$real, halves = r$r, halves_lo = r$lo, halves_hi = r$hi, halves_products = nrow(h), with_published = w$r, with_published_lo = w$lo, with_published_hi = w$hi)
  }), fill = TRUE); list(products = z, by_product = rbindlist(by_product))
}

#' The rule of docs/next_session_queue.md, (j), for the level at one horizon. @param levels sxp_measure()'s. @param k the published sigma - 1 times this
#' (1; the check at known truth asks for others). @param w the supply slope. @return TOO HIGH, IN LINE, TOO LOW or UNCLEAR.
sxp_level <- function(levels, lag, k = 1, w = levels$slope[1L]) {
  L <- lag; m <- levels[by == "around" & sample == "all" & years == "all" & lag == L & slope == w][order(net)]; if (nrow(m) < 2L || !all(is.finite(m$hi))) return("UNCLEAR"); p <- 1 + k * (m$published - 1)
  if (all(m$hi < p)) "TOO HIGH" else if (all(m$lo > p)) "TOO LOW" else if (all(m$lo <= p & m$hi >= p) && m$lo[1L] > (1 + p[1L]) / 2) "IN LINE" else "UNCLEAR"
}

#' The same rule for the products' order. @param thirds sxp_measure()'s. @return BORNE OUT, NOT BORNE OUT or UNCLEAR.
sxp_order <- function(thirds, main = SXP_MAIN) {
  g <- thirds[by == "same" & sample == "gap" & lag == main]; a <- g[years == "all"]; h <- g[years != "all" & !net]; if (nrow(a) < 2L || !all(is.finite(a$hi))) return("UNCLEAR")
  if (all(a$lo > 0) && nrow(h) == 2L && all(h$sigma > 0)) "BORNE OUT" else if (all(a$lo <= 0 & a$hi < a$published / 2)) "NOT BORNE OUT" else "UNCLEAR"
}

#' All of the rule. @return level: a verdict per horizon (`main` and `long`); firm: for a TOO HIGH, does it hold at the steepest slope as well; order.
sxp_reading <- function(levels, thirds, slope = SXP_SLOPE, main = SXP_MAIN, long = SXP_LONG) {
  v <- lapply(stats::setNames(c(main, long), paste0("years_", c(main, long))), function(L) sxp_level(levels, L)); list(level = v, firm = lapply(stats::setNames(c(main, long), names(v)), function(L) if (sxp_level(levels, L) != "TOO HIGH") NA else sxp_level(levels, L, w = max(slope)) == "TOO HIGH"), order = sxp_order(thirds, main))
}

SXP_WHAT <- c(all = "all flows of $100 thousand or more", every = "flows of any size", large = "flows of $1 million or more", largest = "the 30 largest importers", middle = "the next 70 importers", small = "the other importers",
              food = "agriculture and food (HS 01-24)", minerals = "minerals and fuels (25-27)", chemicals = "chemicals and plastics (28-40)", light = "leather, wood, paper, textiles, footwear (41-67)", metals = "stone, glass, metals (68-83)", machinery = "machinery, vehicles, instruments, other (84-97)",
              low = "the third with the lowest published sigma", high = "the third with the highest", gap = "highest less lowest")
SXP_YEARS <- c(all = "", early = ", first half of the years", late = ", second half", no_new_hs = ", without years of a new HS edition")

sxp_md <- function(z, meta) {
  f <- function(x, d = 2) ifelse(is.finite(x), formatC(x, digits = d, format = "f"), "--"); n <- function(x) format(x, big.mark = ",", trim = TRUE); yr <- function(L) paste(L, ifelse(L > 1L, "years", "year")); ci <- function(x) sprintf("%s [%s, %s]", f(x$sigma), f(x$lo), f(x$hi)); r <- z$reading; w0 <- z$levels$slope[1L]
  row <- function(x, ...) { k <- list(...); for (i in names(k)) x <- x[x[[i]] == k[[i]]]; x }; one <- function(x, ...) { x <- row(x, ...); if (nrow(x)) x[1L] else NULL }; show <- function(x) if (is.null(x)) "--" else ci(x)
  lev <- function(by, L) { a <- one(z$levels, by = by, net = FALSE, sample = "all", years = "all", lag = L, slope = w0); if (is.null(a)) return(NULL); b <- one(z$levels, by = by, net = TRUE, sample = "all", years = "all", lag = L, slope = w0); o <- function(w) { x <- one(z$levels, by = by, net = FALSE, sample = "all", years = "all", lag = L, slope = w); if (is.null(x)) "--" else f(x$sigma) }
    sprintf("| %s | %s | %s | %s | %s | %s | %s | %s |", yr(L), ci(a), show(b), f(a$published), f(a$factor), o(meta$slope[["none"]]), o(meta$slope[["steepest"]]), f(a$even, 3)) }
  hd <- c("| change over | sigma [95% interval] | exporters' own averages taken out | published, on the same rows | factor on sigma - 1 | at a supply slope of 0 | of 0.135 | the slope at which the published sigma would be right |", "|---|---|---|---|---|---|---|---|"); lags <- sort(unique(z$levels$lag)); m <- function(L, nt = FALSE) one(z$levels, by = "around", net = nt, sample = "all", years = "all", lag = L, slope = w0)
  say <- function(L) sprintf("%s over %s%s", r$level[[paste0("years_", L)]], yr(L), if (isTRUE(r$firm[[paste0("years_", L)]])) ", also at the steepest supply slope measured" else if (identical(r$firm[[paste0("years_", L)]], FALSE)) ", though not at the steepest supply slope measured" else "")
  parts <- z$levels[slope == w0 & (sample != "all" | years != "all")]; parts <- parts[net == FALSE][order(-(by == "around"), lag, match(sample, names(SXP_WHAT)), match(years, names(SXP_YEARS)))]; p <- z$products
  c(sprintf("# Sigma from the price changes of all of an exporter's products at once (%s)", meta$release), "", sprintf("Generated by `analysis/sigma_exporter_prices_census.R` (rev %s, %s, %s minutes). What is measured and why: the script's header. Published sigmas: %s. Raw cache: %s rows, %s-%s, %d countries, %s products.", meta$git_rev, meta$timestamp, meta$minutes, meta$published, n(z$rows), z$years[1L], z$years[2L], z$exporters, n(z$goods)), "",
    "**Reading by the rule (`docs/next_session_queue.md`, (j)).**", "", sprintf("- The published level: %s; %s.", say(SXP_MAIN), say(SXP_LONG)), sprintf("- The products' order: %s.", r$order), "",
    sprintf("When all that an exporter makes gets dearer by 1%% for good, its sales of a product fall by %s%% within a year, %s%% over three, %s%% over five and %s%% over ten. That is sigma less 1; the published sigmas say %s%% on the same rows.", f(m(1L)$sigma - 1), f(m(3L)$sigma - 1), f(m(5L)$sigma - 1), f(m(10L)$sigma - 1), f(m(SXP_MAIN)$published - 1)), "",
    "## The level", "", sprintf("An exporter's price change over one year more at either end, less %s times its sales change. The rule reads the first two columns after 3 and 10 years.", format(w0)), "", hd, unlist(lapply(lags, function(L) lev("around", L))), "",
    "## The same, by price changes over the same years", "", "What an exporter's records get wrong in one year for all its goods pulls these towards 1, the most over one year. They have narrower intervals and serve for comparisons: between products, periods and samples.", "", hd, unlist(lapply(lags, function(L) lev("same", L))), "",
    "## Samples", "", "| | price changes over | change over | sigma [95% interval] | published | factor on sigma - 1 | changes |", "|---|---|---|---|---|---|---|", parts[, sprintf("| %s%s | %s | %s | %s [%s, %s] | %s | %s | %s |", SXP_WHAT[sample], SXP_YEARS[years], c(around = "a year more at either end", same = "the same years")[by], yr(lag), f(sigma), f(lo), f(hi), f(published), f(factor), n(n))], "",
    "## The products' order", "", "| | price changes over | change over | sigma [95% interval] | exporters' own averages taken out | published |", "|---|---|---|---|---|---|", unlist(lapply(c("same", "around"), function(b) lapply(lags, function(L) lapply(c("low", "middle", "high", "gap"), function(s) { a <- one(z$thirds, by = b, net = FALSE, sample = s, years = "all", lag = L); if (is.null(a)) NULL else sprintf("| %s | %s | %s | %s | %s | %s |", c(SXP_WHAT, middle_third = "the middle third")[if (s == "middle") "middle_third" else s], c(around = "a year more at either end", same = "the same years")[b], yr(L), ci(a), show(one(z$thirds, by = b, net = TRUE, sample = s, years = "all", lag = L)), f(a$published)) })))), "",
    unlist(lapply(c("early", "late"), function(h) { a <- one(z$thirds, by = "same", net = FALSE, sample = "gap", years = h, lag = SXP_MAIN); if (is.null(a)) NULL else sprintf("Highest less lowest over 3 years, %s: %s.", sub("^, ", "", SXP_YEARS[[h]]), ci(a)) })), "",
    "## Groups of products, over 3 years", "", "| | sigma [95% interval] | exporters' own averages taken out | published | factor on sigma - 1 |", "|---|---|---|---|---|", unlist(lapply(names(SXP_GROUPS), function(g) { a <- one(z$groups, net = FALSE, sample = g); if (is.null(a)) NULL else sprintf("| %s | %s | %s | %s | %s |", SXP_WHAT[g], ci(a), show(one(z$groups, net = TRUE, sample = g)), f(a$published), f(a$factor)) })), "",
    "## Single products, over 3 years", "", sprintf("Each product's own sigma, with a standard error clustered by exporter. Left out: products whose prices follow the exporter's too loosely (a first-stage t of %g or less) and those with fewer than %g exporters.", SXP_FIRST, SXP_EXPORTERS), "",
    "| | products | median | published | s.d. of the true ones | share of the spread that is real | order in the other half of the years, rank correlation | with the published sigma |", "|---|---|---|---|---|---|---|---|", if (all(c("median", "sd") %in% names(p))) p[is.finite(median), sprintf("| %s | %s of %s | %s | %s | %s | %s%% | %s [%s, %s] over %s | %s [%s, %s] |", ifelse(net, "exporters' own averages taken out", "as it stands"), n(products), n(of), f(median), f(published), f(sd), f(100 * real, 0), f(halves), f(halves_lo), f(halves_hi), n(halves_products), f(with_published), f(with_published_lo), f(with_published_hi))], "",
    "## How a pair's own prices and sales go together", "", "What the estimator takes sigma from. Products of an annual change and the three-year change around it, net of the market's mean; medians over products. The last column is what its import block would say of sigma at a gamma of 0: 1 less the covariance over the variance of price.", "", "| importers | products | lasting variance of price | its covariance with sales | variance of sales | correlation | sigma at a gamma of 0 |", "|---|---|---|---|---|---|---|", if (nrow(z$moves)) z$moves[, sprintf("| %s | %s | %s | %s | %s | %s | %s |", importers, n(products), f(var_p, 3), f(cov, 3), f(var_v, 3), f(cor), f(at_flat))])
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/"); t0 <- Sys.time(); say <- function(...) cat(sprintf("[%4.1f min] ", as.numeric(difftime(Sys.time(), t0, units = "mins"))), ..., "\n", sep = "")
  cache <- get_arg("--raw"); rel <- get_arg("--release", "v0170"); f <- get_arg("--products", file.path(root, "data/derived/product/baci_hs92_v202601_elast_hs4_product_summary.csv")); if (is.null(cache) || !file.exists(cache)) stop("usage: Rscript analysis/sigma_exporter_prices_census.R --raw FILE [--products CSV] [--release v0170] [--chunk ROWS] [--json FILE] [--md FILE]")
  json <- get_arg("--json", file.path(root, sprintf("results/sigma_exporter_prices_census_%s.json", rel))); md <- get_arg("--md", file.path(root, sprintf("docs/results/sigma_exporter_prices_census_%s.md", rel)))
  k <- file.path(root, "results/known_truth_sigma_level.json"); if (!file.exists(k) || !isTRUE(fromJSON(k)$reading$holds)) stop("step 1 of the rule does not hold (results/known_truth_sigma_level.json): this step is not run")
  if (!file.exists(f)) stop("no table of products at ", f, ": get it with Rscript scripts/download_outputs.R"); pr <- new.env(); sys.source(file.path(root, "analysis/price_response_census.R"), envir = pr); man <- fread(file.path(root, "data/manifest.csv")); pin <- man[basename(local_path) == basename(f)]; con <- file(f, "rb"); sha <- tolower(as.vector(unclass(as.character(openssl::sha256(con))))); close(con)
  is_pub <- nrow(pin) == 1L && identical(sha, tolower(pin$sha256)); if (!is_pub && is.null(get_arg("--products"))) stop(f, " is not the table data/manifest.csv names: get it with Rscript scripts/download_outputs.R")
  tab <- fread(f, colClasses = list(character = "good")); s <- tab[, .(good, sigma = sigma_median)]; code <- pr$prc_code(readRDS(cache)); invisible(gc()); say("raw cache read and sorted: ", format(nrow(code$d), big.mark = ","), " rows, ", length(code$goods), " products, ", paste(range(code$d$year), collapse = "-"))
  if (is_pub && !identical(range(code$d$year), c(1995L, 2024L))) stop("the raw cache holds ", paste(range(code$d$year), collapse = "-"), ", not the published table's 1995-2024"); if (is_pub && !all(s$good %in% code$goods)) stop("the raw cache lacks products of the published table: give one of all products")
  z <- sxp_measure(code, s, pr = pr, chunk = as.numeric(get_arg("--chunk", "3000000")), say = say); z$reading <- sxp_reading(z$levels, z$thirds)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "analysis/sigma_exporter_prices_census.R", release = sub("^v(\\d)(\\d+)(\\d)$", "v\\1.\\2.\\3", rel), products_sha256 = sha, published = if (is_pub) paste0(sub("^.*/resolve/([^/]+)/.*$", "\\1", pin$hf_url), "'s") else paste0("`", basename(f), "`"), slope = as.list(SXP_SLOPE), slope_se = SXP_SLOPE_SE, raw = basename(dirname(cache)), git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), minutes = round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE); write_json(c(list(meta = meta), z), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- sxp_md(z, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); say("done"); writeLines(c("", L[5:(match("## Samples", L) - 1L)], paste("The whole report:", md)))
}
