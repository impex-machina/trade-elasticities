#!/usr/bin/env Rscript
# ============================================================================
# analysis/price_response_census.R  (patch 0192)
#
# The level of gamma, measured without the estimator's assumptions: how much
# does an exporter's price rise when its market buys more? The rule that reads
# this script is in docs/measurement_log.md, (g), step 2.
#
# The measure. Take the change over 1, 3 or 5 years in what exporter V sells of
# product g in market I (its value) and in its unit value. If the other
# exporters' sales in that market grow, V faces more demand there, for reasons
# that are not V's cost. The rise in V's price over the rise in V's sales that
# comes with it is an instrumental-variable slope, with the growth of the
# others' sales as the instrument. On Soderbery's supply curve it is
# gamma / (1 + gamma). It needs no sigma and does not assume that a pair's
# demand and cost shocks are unrelated, which every version of the estimator
# does. A one-off error in V's own quantity does not bias it.
#
# (a) A pair's own market. V's price in I is compared with V's prices in its
#     other markets in the same product and year (exporter x product x year
#     effects), and whatever is common to an importer's year is taken out
#     (importer x year effects), such as a currency or a change in how the
#     country records its trade. This is the slope of Soderbery's curve, which
#     belongs to one pair.
# (b) An exporter's markets together. A comparison between V's markets cannot
#     show a rise in all of them at once, as when more demand anywhere raises
#     V's costs. So V's price of a product, averaged over its markets with the
#     sales at the start as weights, is read against V's total sales of it, and
#     both are compared with those of the product's other exporters in the same
#     year (product x year and exporter x year effects). The instrument is what
#     V's sales would have grown by if they had kept pace with its markets.
#
# Which growth. When V becomes dearer the others sell more, which looks like
# demand that raises V's price: the others' sales answer to V, the more so the
# larger V's share. In (a) most of V's cost is taken out by the comparison with
# its other markets, and exporters with 20% of a market or more are left out;
# read as well: the growth of the whole market, V included, which does not have
# this fault as long as what a market spends on a product does not hang on one
# exporter's price, and pairs below 5% of their market. In (b) nothing takes V's
# cost out, so the whole market's growth is the instrument, for exporters below
# 10% of their markets; read as well: below 20%; the others' sales, for exporters
# below 5%; and a comparison with exporters of V's own region only, in case
# neighbors share both markets and costs. All these faults raise the slope.
#
# What the published table says it should be: `implied` is the slope that the
# same regression on the same rows would give if every price moved along the
# published supply curve, that is by gamma / (1 + gamma) times the change in
# sales (a pair without a published gamma: its product's median). `factor` turns
# the difference into one of gamma: the number by which all published gammas would
# have to be multiplied for `implied` to be what prices show.
#
# Rows left out besides: markets with fewer than 4 exporters; unit-value changes
# of 4 or more in logs, which no price makes; in (b) exporters with fewer than 3
# markets left, or whose markets left make up less than 80% of their sales of the
# product. (Patch 0190's trial left out changes of 2 or more. Cutting off large
# price changes pulls the slope down, at known truth by 10% to 20%.)
#
# Intervals. Two standard errors are worked out, and the wider interval counts:
# clustered by importer and by HS chapter (for (b) by exporter and by chapter),
# and by year with a lag window as long as the change (Driscoll and Kraay). On a
# public extract with two importers the slope moved from year to year by up to
# twice what a standard error clustered by product allowed for.
#
# Also read: both halves of the years (a change that spans both counts in
# neither); years without a new edition of the HS, whose reclassifications move
# trade between products without any price changing; importers by size; flows
# of more than 1 million dollars at the start (chosen by the start alone: a
# choice by both ends picks the pairs whose own shocks made up for the market's);
# products traded by weight, since BACI fills in some weights from standard unit
# values. And each product's own slope with its standard error: how much of their
# spread is real, and does the order come back in the other half?
#
# How it does where the truth is known (validation/known_truth_price_response.R):
# over 3 years (a) comes out up to 0.08 too high and (b) up to 0.06 too low.
#
# Usage (repo root; local, no EC2, $0):
#   Rscript analysis/price_response_census.R --raw FILE [--published data/derived/stage2b]
#       [--release v0161] [--chunk 3000000]
#       [--json results/price_response_census_<release>.json]
#       [--md docs/results/price_response_census_<release>.md]
# FILE: a raw cache of all products and years (*_raw_cache.rds). It is gone
# through twice, a few products at a time (--chunk: rows held at once).
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

PRC_PREFIX <- "baci_hs92_v202601_elast_country_hs4"
PRC_LAGS <- c(1L, 3L, 5L)                                                    # changes over so many years
PRC_MAIN <- 3L                                                               # the horizon at which the samples are read
PRC_SPLIT <- 2010L                                                           # first year of the second half
PRC_HS <- c(1996L, 2002L, 2007L, 2012L, 2017L, 2022L)                        # a new edition of the HS; countries take it up that year or the next
PRC_LARGE <- 1000                                                            # thousand dollars, at the start of the change
PRC_SIZES <- c(30L, 100L)                                                    # importers by size: the largest 30, the next 70, the others
PRC_BY_WEIGHT <- c(1:40, 72:83)                                              # HS chapters whose trade is recorded by weight
PRC_FIRST <- 5                                                               # the first stage's t a product must exceed
PRC_IMPORTERS <- 10                                                          # and the importers its own slope has to rest on (patch 0193: with one, its standard error is 0 but for rounding)
PRC_A <- c("all", "largest", "middle", "small", "large_flows", "small_shares")   # the samples of (a); those after the first at PRC_MAIN only
PRC_B <- c(all = 0.10, below20 = 0.20, below5 = 0.05)                        # the samples of (b): exporters below this share of their markets; those after the first at PRC_MAIN only
PRC_VARS <- c("z", "market", "p", "r", "i")                                  # growth of the others' sales, of the whole market; price; sales; the price the published gamma implies
PRC_FACTORS <- 2^-(1:7)                                                      # `implied` is also worked out for the published gammas times these

# sums of columns by a whole-number code 1..n, as vectors of length n
.prc_sum <- function(id, n, cols) { s <- data.table(id = id, as.data.table(cols))[, lapply(.SD, sum), by = id]; lapply(stats::setNames(names(cols), names(cols)), function(k) { o <- numeric(n); o[s$id] <- s[[k]]; o }) }
.prc_named <- function(f, names) lapply(stats::setNames(names, names), f)

#' The raw cache in whole numbers, sorted by product, pair and year. Changes `raw` itself (the full cache is several GB).
#' @param raw importer, exporter, good, year, cusval, quantity.
#' @return d (imp, exp, g, year, r, q, pid: the pair's number), countries, goods: what the codes stand for.
prc_code <- function(raw) {
  setDT(raw); need <- c("importer", "exporter", "good", "year", "cusval", "quantity"); if (!all(need %in% names(raw))) stop("the raw cache has no column ", paste(setdiff(need, names(raw)), collapse = ", "))
  if (length(x <- setdiff(names(raw), need))) raw[, (x) := NULL]
  if (anyNA(raw$cusval) || anyNA(raw$quantity) || min(raw$cusval) <= 0 || min(raw$quantity) <= 0) raw <- raw[cusval > 0 & quantity > 0]
  int <- function(x) as.integer(as.character(unique(x))); cty <- sort(unique(c(int(raw$importer), int(raw$exporter)))); goods <- sort(as.character(unique(raw$good)))
  code <- function(x, to, f) { u <- unique(x); match(f(as.character(u)), to)[match(x, u)] }
  set(raw, j = "importer", value = code(raw$importer, cty, as.integer)); set(raw, j = "exporter", value = code(raw$exporter, cty, as.integer)); set(raw, j = "good", value = code(raw$good, goods, identity)); set(raw, j = "year", value = as.integer(raw$year))
  setnames(raw, need, c("imp", "exp", "g", "year", "r", "q")); setcolorder(raw, c("imp", "exp", "g", "year", "r", "q")); setorderv(raw, c("g", "imp", "exp", "year")); set(raw, j = "pid", value = rleidv(raw, cols = c("g", "imp", "exp")))
  list(d = raw, countries = cty, goods = goods)
}

#' Changes over `lag` years of a block of products, with the growth of what each market buys from everyone else and in all.
#' @param d rows of prc_code()'s d. @return imp, exp, g, t, pid, r1, r0 (sales), p, r (changes in ln unit value and ln sales), z (in ln of the
#'   other exporters' sales, those there in both years), market (of all exporters'), share (of the market, the mean of both years), ok: it counts.
prc_changes <- function(d, lag, max_share = 0.2, min_exporters = 4L, uv_trim = 4) {
  n <- nrow(d); at <- integer(n); if (n > 1L) for (h in seq_len(min(lag, n - 1L))) { i <- (h + 1L):n; hit <- which(d$pid[i] == d$pid[i - h] & d$year[i] - d$year[i - h] == lag); at[i[hit]] <- i[hit] - h }
  i <- which(at > 0L); b <- at[i]; x <- data.table(imp = d$imp[i], exp = d$exp[i], g = d$g[i], t = d$year[i], pid = d$pid[i], r1 = d$r[i], r0 = d$r[b]); if (!length(i)) return(x)
  p <- log(x$r1 / d$q[i]) - log(x$r0 / d$q[b]); g0 <- min(x$g) - 1L; t0 <- min(x$t) - 1L; NI <- max(x$imp); NG <- max(x$g) - g0
  m <- x$imp + NI * ((x$g - g0 - 1L) + NG * (x$t - t0 - 1L)); s <- .prc_sum(m, NI * NG * (max(x$t) - t0), list(r1 = x$r1, r0 = x$r0, k = rep(1, length(i)))); T1 <- s$r1[m]; T0 <- s$r0[m]; sh <- (x$r1 / T1 + x$r0 / T0) / 2
  ok <- s$k[m] >= min_exporters & sh < max_share & abs(p) < uv_trim & T1 > x$r1 & T0 > x$r0; z <- rep(NA_real_, length(i)); z[ok] <- log((T1[ok] - x$r1[ok]) / (T0[ok] - x$r0[ok]))
  x[, `:=`(p = p, r = log(r1 / r0), z = z, market = log(T1 / T0), share = sh, ok = ok)][]
}

#' Rows of a sample whose group (a code 1..n) has at least two of them. @return i: the rows, v: their groups, m: each group's size.
prc_groups <- function(keep, v, n) { i <- which(keep); m <- tabulate(v[i], n); i <- i[m[v[i]] >= 2L]; v <- v[i]; list(i = i, v = v, m = tabulate(v, n)) }

# columns less their group's mean
.prc_less <- function(cols, v, m) { s <- .prc_sum(v, length(m), cols); .prc_named(function(k) cols[[k]] - (s[[k]] / m)[v], names(cols)) }

# The two kinds of effects are taken out exactly: every group's mean, and one number per `who` (importer or exporter) and year. A group lies
# within a year, so each year has its own equations, one per `who`. They are added up block by block (prc_add), solved, and used in a second pass.
prc_start <- function(N, T, vars = PRC_VARS) list(A = array(0, c(N, N, T)), b = array(0, c(N, T, length(vars)), list(NULL, NULL, vars)))
#' @param cols the columns. @param who,y whose effect, in which year (1..T). @param v,m the groups. @param per groups a year: v is 1..per in the first, and so on.
prc_add <- function(S, cols, who, y, v, m, per) {
  if (!length(v)) return(S); N <- dim(S$A)[1L]; T <- dim(S$A)[3L]; w <- 1 / sqrt(m[v]); row <- (v - 1L) %% per + 1L
  for (k in split(seq_along(y), y)) { u <- sort(unique(who[k])); at <- cumsum(tabulate(row[k], per) > 0L); B <- matrix(0, at[per], length(u)); B[cbind(at[row[k]], match(who[k], u))] <- w[k]; A <- -crossprod(B); diag(A) <- diag(A) + tabulate(match(who[k], u), length(u)); t <- y[k[1L]]; S$A[u, u, t] <- S$A[u, u, t] + A }
  s <- .prc_sum(who + N * (y - 1L), N * T, .prc_less(cols, v, m)); for (k in names(s)) S$b[, , k] <- S$b[, , k] + s[[k]]; S
}
prc_solve <- function(S) { a <- S$b; for (t in seq_len(dim(a)[2L])) { A <- S$A[, , t]; if (!any(A != 0)) { a[, t, ] <- 0; next }; e <- eigen(A, symmetric = TRUE); k <- e$values > 1e-9 * max(e$values); V <- e$vectors[, k, drop = FALSE]; a[, t, ] <- V %*% (crossprod(V, matrix(S$b[, t, ], nrow(A))) / e$values[k]) }; a }
prc_net <- function(cols, a, who, y, v, m) .prc_less(.prc_named(function(k) cols[[k]] - a[, , k][cbind(who, y)], names(cols)), v, m)

# products of each instrument with price, sales and the implied price; for the first one also without the `who` x year effects (u0)
.prc_products <- function(u, u0 = NULL) c(list(zp = u$z * u$p, zr = u$z * u$r, zi = u$z * u$i, zz = u$z^2, mp = u$market * u$p, mr = u$market * u$r, mi = u$market * u$i, mm = u$market^2), if (!is.null(u0)) list(ap = u0$z * u0$p, ar = u0$z * u0$r, ai = u0$z * u0$i, aa = u0$z^2), list(n = rep(1, length(u$z))))

#' A slope with its interval, the wider of two: clustered both ways; by year with a lag window.
#' @param cl sums a (instrument x price) and b (instrument x sales) by clusters c1 and c2. @param yr the same by year (t). @param lag the changes' length: the window.
prc_slope <- function(cl, yr, lag, level = 0.95) {
  D <- sum(cl$b); s <- sum(cl$a) / D; e <- cl$a - s * cl$b; q <- function(id) { x <- rowsum(e, id)[, 1L]; n <- length(x); c(if (n > 1L) sum(x^2) * n / (n - 1) else NA_real_, n) }
  v1 <- q(cl$c1); v2 <- q(cl$c2); V <- max(v1[1L] + v2[1L] - q(paste(cl$c1, cl$c2))[1L], v1[1L], v2[1L]); se <- sqrt(V) / abs(D)
  yr <- yr[order(t)]; u <- yr$a - s * yr$b; T <- length(u); W <- sum(u^2) + 2 * sum(vapply(seq_len(min(lag, T - 1L)), function(j) (1 - j / (lag + 1)) * sum(u[-seq_len(j)] * u[seq_len(T - j)]), 0)); sy <- sqrt(max(W, 0) * T / (T - 1)) / abs(D)
  half <- max(stats::qt((1 + level) / 2, min(v1[2L], v2[2L]) - 1) * se, stats::qt((1 + level) / 2, T - 1) * sy); data.table(response = s, lo = s - half, hi = s + half, se = se, se_years = sy)
}

#' One reading. @param A sums by c1, c2; B by t (more rows than one per cluster or year may be given). @param k which instrument: z, m (the whole
#' market), a (z without the `who` x year effects). @return prc_slope()'s, implied, first (sales on the instrument), n; NULL with too little to read.
prc_read <- function(A, B, lag, k = "z") {
  n <- paste0(k, c("p", "r", "i", k)); if (!nrow(A) || uniqueN(B$t) < 3L || uniqueN(A$c1) < 2L || uniqueN(A$c2) < 2L) return(NULL); f <- function(x, by) setnames(x[, lapply(.SD, sum), by = by, .SDcols = n], n, c("a", "b", "i", "s"))
  a <- f(A, c("c1", "c2")); cbind(prc_slope(a, f(B, "t"), lag), implied = sum(a$i) / sum(a$b), first = sum(a$b) / sum(a$s), n = sum(A$n))
}

#' Products' own slopes with standard errors clustered by importer. @param s sums zp, zr, zz, n by product (g) and importer (imp).
#' @return g, response, se, first (the first stage's t), n.
prc_by_product <- function(s) {
  s <- s[, .(zp = sum(zp), zr = sum(zr), zz = sum(zz), n = sum(n)), by = .(g, imp)]; s[, `:=`(b = sum(zp) / sum(zr), f = sum(zr) / sum(zz), k = .N), by = g]
  s[, .(response = b[1L], se = sqrt(sum((zp - b * zr)^2) * k[1L] / pmax(k[1L] - 1L, 1L)) / abs(sum(zr)), first = sum(zr) / sqrt(sum((zr - f * zz)^2)), n = sum(n), importers = k[1L]), by = g]
}

#' The mean and the true spread of slopes that each have an error (DerSimonian and Laird). @return mean, se, sd, real: the share of the spread
#' that is not error (I squared).
prc_spread <- function(b, se) { w <- 1 / se^2; m <- sum(w * b) / sum(w); k <- length(b); Q <- sum(w * (b - m)^2); t2 <- max(0, (Q - (k - 1)) / (sum(w) - sum(w^2) / sum(w))); W <- 1 / (se^2 + t2); list(mean = sum(W * b) / sum(W), se = 1 / sqrt(sum(W)), sd = sqrt(t2), real = max(0, 1 - (k - 1) / Q)) }

#' The factor on the published gammas at which `implied` equals a response, between the factors tried. @param k,implied the factors, 1 among them,
#' and what they give. @return NA above the largest, 0 for a response of 0 or less.
prc_factor <- function(k, implied, response) vapply(response, function(b) {
  if (b <= 0) return(0); i <- order(k); k <- k[i]; v <- implied[i]; if (b > v[length(v)]) return(NA_real_); if (b < v[1L]) return(k[1L] * b / v[1L])                                       # so close to 0 it goes in proportion
  exp(stats::approx(v, log(k), b)$y)
}, 0)

#' A rank correlation with its interval, the products drawn again.
prc_rank <- function(x, y, B = 2000L, seed = 20261228L) { set.seed(seed); n <- length(x); b <- replicate(B, { i <- sample.int(n, replace = TRUE); suppressWarnings(stats::cor(x[i], y[i], method = "spearman")) }); q <- stats::quantile(b, c(0.025, 0.975), names = FALSE, na.rm = TRUE); list(r = stats::cor(x, y, method = "spearman"), lo = q[1L], hi = q[2L]) }

#' (b): an exporter's price and total sales of a product, and what its markets' growth would have made of them. @param x prc_changes() with y (the
#' year's number) and i. @param v its exporter x product x year codes, @param n how many. @param total an exporter's sales by such code. @param per codes a year.
prc_together <- function(x, v, n, total, per, lag, limit, min_markets = 3, cover = 0.8) {
  u <- which(x$ok & x$share < limit); if (!length(u)) return(NULL); o <- x[u]; w <- v[u]; all <- .prc_sum(v, n, list(r0 = x$r0))$r0
  s <- .prc_sum(w, n, list(z = exp(o$z) * o$r0, market = exp(o$market) * o$r0, p = o$p * o$r0, i = o$i * o$r0, r0 = o$r0, k = rep(1, length(u)))); h <- which(s$k >= min_markets & s$r0 >= cover * all); if (!length(h)) return(NULL)
  cbind(o[match(h, w), .(exp, g, y)], data.table(z = log(s$z[h] / s$r0[h]), market = log(s$market[h] / s$r0[h]), p = s$p[h] / s$r0[h], r = log(total[h] / total[h - per * lag]), i = s$i[h] / s$r0[h]))
}

#' The measurement.
#' @param code prc_code(). @param gamma the published gammas: importer, exporter, good, gamma. @param region of each of code$countries (or NULL: no
#'   version of (b) within regions). @param chunk rows held at once.
#' @return pairs, together: one row per reading with response, lo, hi, se, se_years, implied, first, n; factors: k and what the published gammas
#'   times k imply over `main` years; factor: k at the response and at the ends of its interval; products and by_product: see prc_products().
prc_measure <- function(code, gamma, region = NULL, lags = PRC_LAGS, main = PRC_MAIN, chunk = 3e6, say = function(...) NULL) {
  d <- code$d; N <- length(code$countries); G <- length(code$goods); chap <- as.integer(substr(code$goods, 1L, 2L)); y0 <- min(d$year); T <- max(d$year) - y0 + 1L
  size <- frank(-.prc_sum(d$imp, N, list(r = d$r))$r, ties.method = "first"); kind <- c("largest", "middle", "small")[findInterval(size, PRC_SIZES + 1L) + 1L]
  pub <- as.data.table(gamma)[is.finite(gamma) & gamma > 0, .(g = match(as.character(good), code$goods), imp = match(as.integer(as.character(importer)), code$countries), exp = match(as.integer(as.character(exporter)), code$countries), s = gamma / (1 + gamma))]; pub <- unique(pub[!is.na(g) & !is.na(imp) & !is.na(exp)], by = c("g", "imp", "exp")); setkey(pub, g, imp, exp); if (!nrow(pub)) stop("the published table and the raw cache have no pair in common")
  mid <- rep(stats::median(pub$s), G); m <- pub[, .(s = stats::median(s)), by = g]; mid[m$g] <- m$s
  rows <- tabulate(d$g, G); last <- cumsum(as.numeric(rows)); block <- as.integer(factor(floor((last - rows / 2) / chunk))); ends <- vapply(split(last, block), max, 0); starts <- c(1, ends[-length(ends)] + 1)
  S <- CJ(lag = lags, what = PRC_A, sorted = FALSE)[what == "all" | lag == main]; pick <- function(x, what) switch(what, all = x$ok, large_flows = x$ok & x$r0 >= PRC_LARGE, small_shares = x$ok & x$share < PRC_B[["below5"]], x$ok & kind[x$imp] == what)
  half <- function(t, lag) fifelse(t < PRC_SPLIT, 1L, fifelse(t - lag >= PRC_SPLIT, 2L, 0L)); quiet <- function(t, lag) !vapply(t, function(y) any((y - lag + 1L):y %in% c(PRC_HS, PRC_HS + 1L)), NA)
  each <- function(k, f) {                                                   # f(changes, their exporter x product x year codes v, block) for every horizon
    e <- d[starts[k]:ends[k]]; g0 <- e$g[1L] - 1L; per <- N * (e$g[nrow(e)] - g0); u <- e[!duplicated(pid), .(pid, g, imp, exp)]; s <- pub[u, on = .(g, imp, exp), x.s]; s[is.na(s)] <- mid[u$g[is.na(s)]]
    for (L in lags) { x <- prc_changes(e, L); if (nrow(x)) f(x[, `:=`(i = s[pid - u$pid[1L] + 1L] * r, y = t - y0 + 1L)], x$exp + N * (x$g - g0 - 1L) + per * (x$y - 1L), list(L = L, e = e, g0 = g0, per = per, n = per * T)) }
    if (k %% 5L == 0L || k == length(ends)) say(sprintf("block %d of %d", k, length(ends)))
  }
  top <- S[, which(what == "all" & lag == main)]; fk <- paste0("k", seq_along(PRC_FACTORS)); columns <- function(x, i, j) { c <- as.list(x[i, PRC_VARS, with = FALSE]); if (j == top) for (n in seq_along(fk)) { q <- x$i[i] / x$r[i]; q[x$r[i] == 0] <- 0; c[[fk[n]]] <- PRC_FACTORS[n] * q / (1 - q + PRC_FACTORS[n] * q) * x$r[i] }; c }      # share s = gamma / (1 + gamma) becomes k s / (1 - s + k s)
  state <- lapply(seq_len(nrow(S)), function(j) prc_start(N, T, c(PRC_VARS, if (j == top) fk))); tog <- list(); say("first pass: the equations for the importer x year effects")
  for (k in seq_along(ends)) each(k, function(x, v, b) {
    for (j in S[, which(lag == b$L)]) { q <- prc_groups(pick(x, S$what[j]), v, b$n); state[[j]] <<- prc_add(state[[j]], columns(x, q$i, j), x$imp[q$i], x$y[q$i], q$v, q$m, b$per) }
    total <- .prc_sum(b$e$exp + N * (b$e$g - b$g0 - 1L) + b$per * (b$e$year - y0), b$n, list(r = b$e$r))$r
    for (w in names(PRC_B)[seq_len(if (b$L == main) length(PRC_B) else 1L)]) { o <- prc_together(x, v, b$n, total, b$per, b$L, PRC_B[[w]]); if (!is.null(o)) tog[[length(tog) + 1L]] <<- o[, `:=`(lag = b$L, what = w)] }
  })
  effects <- lapply(state, prc_solve); rm(state); A <- B <- P <- list(); K <- stats::setNames(numeric(length(fk)), fk); say("second pass: the sums the slopes are made of")
  for (k in seq_along(ends)) each(k, function(x, v, b) for (j in S[, which(lag == b$L)]) {
    q <- prc_groups(pick(x, S$what[j]), v, b$n); if (!length(q$i)) next; o <- x[q$i]; cols <- columns(x, q$i, j); u <- prc_net(cols, effects[[j]], o$imp, o$y, q$v, q$m); m <- .prc_products(u, .prc_less(cols[c("z", "p", "r", "i")], q$v, q$m)); if (j == top) for (n in fk) K[[n]] <<- K[[n]] + sum(u$z * u[[n]]); h <- half(o$t, b$L); w <- quiet(y0 + seq_len(T) - 1L, b$L)[o$y]; c2 <- chap[o$g]
    add <- function(id, m) as.data.table(c(list(id = id), m))[, lapply(.SD, sum), by = id]
    s <- add(o$imp + N * (c2 + 100L * (h + 3L * w)), m); A[[length(A) + 1L]] <<- s[, `:=`(c1 = (id - 1L) %% N + 1L, c2 = ((id - 1L) %/% N) %% 100L, half = ((id - 1L) %/% (100L * N)) %% 3L, quiet = id > 300L * N, id = NULL, spec = j)]
    s <- add(o$y + T * (c2 + 100L * w), m); B[[length(B) + 1L]] <<- s[, `:=`(t = (id - 1L) %% T + y0, c2 = ((id - 1L) %/% T) %% 100L, quiet = id > 100L * T, id = NULL, spec = j)]
    if (S$what[j] == "all") { NG <- b$per / N; s <- add(o$imp + N * ((o$g - b$g0 - 1L) + NG * h), m[c("zp", "zr", "zz", "n")]); P[[length(P) + 1L]] <<- s[, `:=`(imp = (id - 1L) %% N + 1L, g = ((id - 1L) %/% N) %% NG + b$g0 + 1L, half = (id - 1L) %/% (N * NG), id = NULL, lag = b$L)] }
  })
  A <- rbindlist(A); B <- rbindlist(B); P <- rbindlist(P); one <- function(sample, years, L, r) if (!is.null(r)) cbind(data.table(sample = sample, years = years, lag = L), r)
  pairs <- rbindlist(lapply(seq_len(nrow(S)), function(j) {
    a <- A[spec == j]; b <- B[spec == j]; L <- S$lag[j]; if (S$what[j] != "all") return(one(S$what[j], "all", L, prc_read(a, b, L))); h <- half(b$t, L); f <- a$c2 %in% PRC_BY_WEIGHT; e <- b$c2 %in% PRC_BY_WEIGHT
    rbindlist(c(list(one("all", "all", L, prc_read(a, b, L)), one("all", "early", L, prc_read(a[half == 1L], b[h == 1L], L)), one("all", "late", L, prc_read(a[half == 2L], b[h == 2L], L)), one("all", "no_new_hs", L, prc_read(a[(quiet)], b[(quiet)], L))),
                if (L == main) list(one("by_weight", "all", L, prc_read(a[f], b[e], L)), one("market", "all", L, prc_read(a, b, L, "m")), one("no_importer_year", "all", L, prc_read(a, b, L, "a")))))
  }))
  tog <- rbindlist(tog); say("the exporters' markets together"); together <- rbindlist(lapply(lags, function(L) { o <- tog[lag == L]; u <- function(w, inside = NULL) prc_apart(o[what == w], inside, N, G, T, y0, chap); m <- u("all"); h <- if (!is.null(m)) half(m$t, L)
    rbindlist(c(list(one("all", "all", L, if (!is.null(m)) prc_read(m, m, L, "m"))), if (L == main && !is.null(m)) { r <- if (!is.null(region)) u("all", region); b <- u("below20"); f <- u("below5")
      list(one("all", "early", L, prc_read(m[h == 1L], m[h == 1L], L, "m")), one("all", "late", L, prc_read(m[h == 2L], m[h == 2L], L, "m")), one("below20", "all", L, if (!is.null(b)) prc_read(b, b, L, "m")), one("others", "all", L, if (!is.null(f)) prc_read(f, f, L)), one("region", "all", L, if (!is.null(r)) prc_read(r, r, L, "m"))) })) }))
  if (!nrow(together)) together <- pairs[0L]                                 # too few exporters for (b)
  m <- pairs[sample == "all" & years == "all" & lag == main]; factors <- data.table(k = c(1, PRC_FACTORS), implied = c(m$implied, unname(K) / A[spec == top, sum(zr)])); factor <- as.list(stats::setNames(prc_factor(factors$k, factors$implied, c(m$response, m$lo, m$hi)), c("response", "lo", "hi")))
  c(list(pairs = pairs, together = together, factors = factors, factor = factor), prc_products(P, mid, code$goods, lags, main), list(importers = N, goods = G, years = range(d$year), rows = nrow(d), flows = max(d$pid)))
}

#' (b)'s rows less the effects of product x year (within a region, if one is given for each country) and of exporter x year, as products to be summed.
prc_apart <- function(o, inside, N, G, T, y0, chap) {
  R <- if (is.null(inside)) rep(1L, N) else as.integer(factor(inside)); per <- G * max(R); if (nrow(o) < 10L) return(NULL); q <- prc_groups(rep(TRUE, nrow(o)), o$g + G * (R[o$exp] - 1L) + per * (o$y - 1L), per * T); if (length(q$i) < 10L + uniqueN(q$v) + uniqueN(o[q$i, .(exp, y)])) return(NULL)      # nothing left once the effects are out
  o <- o[q$i]; cols <- as.list(o[, PRC_VARS, with = FALSE]); a <- prc_solve(prc_add(prc_start(N, T), cols, o$exp, o$y, q$v, q$m, per)); cbind(data.table(c1 = o$exp, c2 = chap[o$g], t = y0 + o$y - 1L), as.data.table(.prc_products(prc_net(cols, a, o$exp, o$y, q$v, q$m))))
}

#' What the products' own slopes say. @param P sums by lag, product, importer and half. @param mid what each product's published gamma implies.
#' @return products: by horizon, how many could be read, the median and the mean slope, the s.d. of the true ones and the share of the spread that is
#'   real, the rank correlation between the halves and with the published gamma; by_product: the slopes at `main`.
prc_products <- function(P, mid, goods, lags, main) {
  own <- function(s) prc_by_product(s)[importers >= PRC_IMPORTERS & first > PRC_FIRST & is.finite(se) & se > 0]; by_product <- NULL
  z <- lapply(lags, function(L) {
    s <- P[lag == L]; a <- own(s); if (nrow(a) < 4L) return(data.table(lag = L, products = nrow(a), of = length(goods))); h <- merge(own(s[half == 1L])[, .(g, early = response)], own(s[half == 2L])[, .(g, late = response)], by = "g"); sp <- prc_spread(a$response, a$se); r <- if (nrow(h) > 3L) prc_rank(h$early, h$late) else list(r = NA_real_, lo = NA_real_, hi = NA_real_); w <- prc_rank(a$response, mid[a$g])
    if (L == main) by_product <<- merge(a, h, by = "g", all.x = TRUE)[, .(good = goods[g], response, se, first, early, late, implied = mid[g])]
    data.table(lag = L, products = nrow(a), of = length(goods), median = stats::median(a$response), implied = stats::median(mid[a$g]), mean = sp$mean, mean_se = sp$se, sd = sp$sd, real = sp$real, halves = r$r, halves_lo = r$lo, halves_hi = r$hi, halves_products = nrow(h), with_published = w$r, with_published_lo = w$lo, with_published_hi = w$hi)
  }); z <- rbindlist(z, fill = TRUE); for (k in setdiff(c("median", "implied", "mean", "mean_se", "sd", "real", "halves", "halves_lo", "halves_hi", "halves_products", "with_published", "with_published_lo", "with_published_hi"), names(z))) set(z, j = k, value = NA_real_)
  list(products = z, by_product = by_product)
}

#' The rule of docs/measurement_log.md, (g). @param pairs,together,products of prc_measure().
#' @return pairs: TOO HIGH, IN LINE or UNCLEAR; above: the readings that do not lie below half of `implied`; together: FLAT AS WELL, SLOPES UP or UNCLEAR; products.
prc_reading <- function(pairs, together, products, main = PRC_MAIN) {
  a <- pairs[sample != "no_importer_year"]; m <- pairs[sample == "all" & years == "all" & lag == main]; above <- a[!(hi < implied / 2)]; b <- together[sample == "all" & years == "all"]; near <- b[lag <= main]; r <- together[sample == "region"]; p <- products[lag == main]
  list(pairs = if (!nrow(above)) "TOO HIGH" else if (m$hi >= 0.8 * m$implied) "IN LINE" else "UNCLEAR", above = if (nrow(above)) above[, paste0(sample, "/", years, "/", lag)] else character(),
       together = if (nrow(b) && all(b$hi < b$implied / 4)) "FLAT AS WELL" else if (nrow(near) && all(near$lo > 0 & near$response > near$implied / 4) && all(r$hi > r$implied / 4)) "SLOPES UP" else "UNCLEAR",
       products = if (!nrow(p) || is.na(p$halves)) "NOT READ" else if (p$halves >= 0.5) "COMES BACK" else if (p$halves < 0.3) "DOES NOT COME BACK" else "PARTLY")
}

PRC_LABEL_A <- c(all = "all pairs", largest = "the 30 largest importers", middle = "the next 70 importers", small = "the other importers", large_flows = "flows of more than $1 million at the start", small_shares = "pairs below 5% of their market", by_weight = "products traded by weight (HS 01-40, 72-83)", market = "all pairs, by the growth of the whole market", no_importer_year = "all pairs, without importer x year effects")
PRC_LABEL_B <- c(all = "exporters below 10% of their markets", below20 = "below 20%", others = "below 5%, by the growth of the others' sales", region = "against exporters of the same region only")
PRC_YEARS <- c(all = "", early = ", changes within the first half", late = ", changes within the second half", no_new_hs = ", changes without a new HS edition")

prc_md <- function(z, meta) {
  f <- function(x, d = 2) ifelse(is.finite(x), formatC(x, digits = d, format = "f"), "--"); n <- function(x) format(x, big.mark = ",", trim = TRUE); g <- function(b) b / (1 - b); r <- z$reading; yr <- function(L) paste(L, ifelse(L > 1L, "years", "year"))
  tab <- function(x, lab) c("| | change over | price response to 1% more sales by value, % [95% interval] | the published gamma implies | sales on the instrument | changes |", "|---|---|---|---|---|---|", x[, sprintf("| %s%s | %s | %s [%s, %s] | %s | %s | %s |", lab[sample], PRC_YEARS[years], yr(lag), f(response, 3), f(lo, 3), f(hi, 3), f(implied), f(first), n(n))])
  m <- z$pairs[sample == "all" & years == "all" & lag == PRC_MAIN]; fa <- function(k) if (is.na(k)) "more than 1" else formatC(k, digits = 2, format = "fg")
  c(sprintf("# How much prices rise with demand, and what the published gamma implies (%s)", meta$release), "", sprintf("Generated by `analysis/price_response_census.R` (rev %s, %s, %s minutes). What is measured and why: the script's header. Published table: %s. Raw cache: %s rows, %s-%s, %d countries, %s products.", meta$git_rev, meta$timestamp, meta$minutes, meta$published, n(z$rows), z$years[1L], z$years[2L], z$importers, n(z$goods)), "",
    "**Reading by the rule (`docs/measurement_log.md`, (g), step 2).**", "", sprintf("- A pair's own market, against the published level: %s.%s", r$pairs, if (r$pairs != "TOO HIGH") paste0(" Not below half of what the published gamma implies (sample/years/horizon): ", paste(r$above, collapse = "; "), ".") else ""), sprintf("- An exporter's markets together: %s.", r$together), sprintf("- The products' order in the other half of the years: %s.", r$products), "",
    sprintf("Over %s, prices rise by %s%% when an exporter sells 1%% more by value because its market buys more. As a gamma that is %s (interval %s to %s). The published gammas imply %s%% on the same rows; to give what prices show they would all have to be multiplied by %s (interval %s to %s).", yr(PRC_MAIN), f(m$response, 3), f(g(m$response), 3), f(g(m$lo), 3), f(g(m$hi), 3), f(m$implied), fa(z$factor$response), fa(z$factor$lo), fa(z$factor$hi)), "",
    "## (a) A pair's own market", "", "Exporter x product x year and importer x year effects.", "", tab(z$pairs, PRC_LABEL_A), "", "## (b) An exporter's markets together", "", "Its average price against its total sales of the product; product x year and exporter x year effects.", "", tab(z$together, PRC_LABEL_B), "",
    "## Products", "", sprintf("Each product's own slope, as in (a), with standard errors clustered by importer. Left out: products whose exporters' sales follow the market too loosely (a first-stage t of %g or less)%s.%s", PRC_FIRST, if (is.null(meta$min_importers)) "" else sprintf(" and those with fewer than %d importers", meta$min_importers),
                                if (!is.null(meta$min_importers) || all(is.finite(z$products$mean))) "" else " Where `--` stands, a product with a single importer, whose standard error is 0 but for rounding, was still in and spoiled the figure; since patch 0193 such products are left out."), "", "| change over | products | median slope | the published gamma implies | mean (s.e.) | s.d. of the true slopes | share of the spread that is real | order in the other half, rank correlation | with the published gamma |", "|---|---|---|---|---|---|---|---|---|",
    z$products[, sprintf("| %s | %s of %s | %s | %s | %s (%s) | %s | %s%% | %s [%s, %s] | %s [%s, %s] |", yr(lag), n(products), n(of), f(median, 3), f(implied), f(mean, 3), f(mean_se, 3), f(sd), f(ifelse(is.finite(mean), 100 * real, NA_real_), 0), f(halves), f(halves_lo), f(halves_hi), f(with_published), f(with_published_lo), f(with_published_hi))] |> gsub(pattern = "-- [--, --]", replacement = "too few products", fixed = TRUE) |> gsub(pattern = "-- (--) | -- | --%", replacement = "-- | -- | --", fixed = TRUE))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/"); t0 <- Sys.time(); say <- function(...) cat(sprintf("[%4.1f min] ", as.numeric(difftime(Sys.time(), t0, units = "mins"))), ..., "\n", sep = "")
  cache <- get_arg("--raw"); pub <- get_arg("--published", file.path(root, "data/derived/stage2b")); rel <- get_arg("--release", "v0161"); if (is.null(cache) || !file.exists(cache)) stop("usage: Rscript analysis/price_response_census.R --raw FILE [--published DIR] [--release v0161] [--chunk ROWS] [--json FILE] [--md FILE]")
  json <- get_arg("--json", file.path(root, sprintf("results/price_response_census_%s.json", rel))); md <- get_arg("--md", file.path(root, sprintf("docs/results/price_response_census_%s.md", rel))); for (p in c("R/region_map.R", "R/country_table.R")) sys.source(file.path(root, p), envir = globalenv())
  k <- file.path(root, "results/known_truth_price_response.json"); if (!file.exists(k) || !isTRUE(jsonlite::fromJSON(k)$reading$holds)) stop("step 1 of the rule does not hold (results/known_truth_price_response.json): this step is not run")
  man <- fread(file.path(root, "data/manifest.csv")); f <- file.path(pub, paste0(PRC_PREFIX, "_fixed_sigma.rds")); if (!file.exists(f)) stop("no published table in ", pub, ": get it with Rscript scripts/download_outputs.R --force"); pin <- man[basename(local_path) == basename(f)]; con <- file(f, "rb"); sha <- tolower(as.vector(unclass(as.character(openssl::sha256(con))))); close(con)
  is_pub <- nrow(pin) == 1L && identical(sha, tolower(pin$sha256)); if (!is_pub && is.null(get_arg("--published"))) stop(f, " is not the table data/manifest.csv names: get it with Rscript scripts/download_outputs.R --force")
  tab <- read_country_table(f); tab <- if ("trim_reason" %in% names(tab)) tab[is.na(trim_reason), .(importer, exporter, good, gamma)] else tab[, .(importer, exporter, good, gamma)]; invisible(gc()); say("published table: ", format(nrow(tab), big.mark = ","), " rows")
  code <- prc_code(readRDS(cache)); invisible(gc()); say("raw cache read and sorted: ", format(nrow(code$d), big.mark = ","), " rows, ", length(code$goods), " products, ", paste(range(code$d$year), collapse = "-"))
  if (is_pub && !identical(range(code$d$year), c(1995L, 2024L))) stop("the raw cache holds ", paste(range(code$d$year), collapse = "-"), ", not the published table's 1995-2024"); if (is_pub && !all(unique(as.character(tab$good)) %in% code$goods)) stop("the raw cache lacks products of the published table: give one of all products")
  z <- prc_measure(code, tab, region = assign_regions(code$countries), chunk = as.numeric(get_arg("--chunk", "3000000")), say = say); z$reading <- prc_reading(z$pairs, z$together, z$products)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "analysis/price_response_census.R", release = sub("^v(\\d)(\\d+)(\\d)$", "v\\1.\\2.\\3", rel), stage2b_sha256 = sha, published = if (is_pub) paste0(sub("^.*/resolve/([^/]+)/.*$", "\\1", pin$hf_url), "'s") else paste0("`", pub, "`"), raw = basename(dirname(cache)), min_importers = PRC_IMPORTERS, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), minutes = round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE); write_json(c(list(meta = meta), z), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- prc_md(z, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); say("done"); writeLines(c("", L[-(1:4)], "", paste("->", md)))
}
