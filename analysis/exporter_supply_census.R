#!/usr/bin/env Rscript
# ============================================================================
# analysis/exporter_supply_census.R  (patch 0194)
#
# Does an exporter have one supply curve for a product, in what it sells of it
# to all markets together, and how steep is it? And what would the supply side
# of the table be then? The rule that reads this script is in
# docs/measurement_log.md, (h), step 2.
#
# The measure. If exporter V has one curve, its price in market I rises when its
# OTHER markets buy more. So take V's change in unit value in ONE market over 1,
# 3 or 5 years against the change in its sales of the product to all markets,
# with the growth of its other markets as the instrument: what V's sales outside
# I would have grown by if they had kept pace with what each of those markets
# buys of the product from everybody. That is h / (1 + h), h the inverse
# elasticity of V's curve. With a curve of its own for every pair, as in
# Soderbery (2018), it is 0, whatever the pairs' gammas are.
#
# Compared are the sellers of a product in the same market and year (importer x
# product x year effects), so whatever moves all prices there drops out: the
# market's own demand, a rise in the price of the product everywhere, a change in
# how the country records its trade. An exporter's costs that move all its
# products drop out as well (exporter x year effects). What is left is whether,
# among the sellers of one product in one market, those whose other markets grew
# faster than one would expect from their other products became dearer.
#
# This is not (b) of analysis/price_response_census.R, V's average price against
# its total sales. (b) also rises if every pair has a steep curve of its own, so it
# cannot tell the two apart; this can.
#
# What a market buys of the product is counted in all: from sellers that are new,
# from those that left, and from V. As long as that does not hang on the prices of
# the product, nothing in V's costs moves it. If it does -- buyers who cannot do
# without the product spend more on it when it gets dearer -- V's costs move the
# growth of its markets as well as its price, and the slope is wrong, by a lot at
# known truth. So it is read three times, each time less open to this and less
# precise:
#   all      by the growth of all of V's other markets;
#   below10  of those of which V has less than 10%, if they make up 80% of its sales;
#   imports  by the growth of everything else that its other markets import, which
#            no price of this product moves.
# The rule starts with the first and gives it up for the second, and that for the
# third, where the next one's interval leaves it out.
#
# V's markets are those it serves at both ends of the change, four at least. (A flow
# that BACI has without a quantity is missing from the data for that year; it would
# move V's sales and, a little, what the market buys, and no price.) Prices are read
# where the flow is at least 100 thousand dollars at the start of the change. BACI
# rounds quantities to a kilogram, and a flow of a few kilograms has a unit value
# that moves with its own sales; at known truth such flows took a fifth off the
# slope of a steep curve. Left out besides: unit-value changes of 4 or more in logs,
# and markets with fewer than 4 exporters.
#
# Read as well, over 3 years: both halves of the years; years without a new
# edition of the HS; sellers of the same continent only, in case neighbors share
# both markets and costs; flows of 1 million dollars or more; exporters by their
# share of the world's exports of the product, the largest by `imports` too; groups
# of products, by `all` and `below10`. And whether a market counts by its share of
# V's sales, which is what gives an importer its market power: the slope by the
# growth of V's largest other market alone, and by that of all the rest.
#
# Intervals: two standard errors, the wider counts: clustered by exporter and by
# HS chapter (for groups of products, by exporter and product); by year, with a lag
# window as long as the change.
#
# The table. If the rule finds one curve, this script works out what each
# importer faces from each exporter (`supply_elasticity`) and its optimal tariff
# (R/exporter_supply.R), with the published sigmas and the trade of all years, and
# sets them beside the published ones. It is a candidate: nothing is released.
# --table writes it to a file.
#
# How it does where the truth is known: validation/known_truth_exporter_supply.R.
#
# Usage (repo root; local, no EC2, $0):
#   Rscript analysis/exporter_supply_census.R --raw FILE [--published data/derived/stage2b]
#       [--release v0161] [--chunk 3000000] [--table data/derived/exporter_supply/FILE.rds]
#       [--json results/exporter_supply_census_<release>.json]
#       [--md docs/results/exporter_supply_census_<release>.md]
# FILE: a raw cache of all products and years (*_raw_cache.rds).
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

ESC_LAGS <- c(1L, 3L, 5L)                                                    # changes over so many years
ESC_MAIN <- 3L                                                               # the horizon that sets the level, and at which the samples are read
ESC_FLOW <- 100                                                              # thousand dollars at the start: smaller flows' prices are not read
ESC_LARGE <- 1000
ESC_MARKETS <- 4L                                                            # markets an exporter must serve at both ends of the change, the one whose price is read among them
ESC_COVER <- 0.8                                                             # and which make up so much of its sales
ESC_BELOW <- 0.1                                                             # `below10`: only markets of which the exporter has less than this
ESC_SIZES <- c(0.01, 0.1)                                                    # exporters by their share of the world's exports of the product
ESC_GROUPS <- list(food = 1:24, minerals = 25:27, chemicals = 28:40, light = 41:67, metals = 68:83, machinery = 84:97)
ESC_SPECS <- c("all", "continent", "below10", "imports", "large_flows", "small", "middle", "large", "large_imports")   # those after the first at ESC_MAIN only
ESC_CONTINENTS <- list(Europe = c("NWU", "SEU", "DEU", "FRA", "GBR", "ITA", "RUS"), Asia = c("ASA", "CHN", "JPN", "IND"), Americas = c("SAM", "CAR", "BRA", "MEX", "USA", "CAN"), Africa = "AFR", Oceania = c("OCE", "AUS"))   # out of the regions of R/region_map.R, where large countries stand alone
ESC_FIRST <- 5                                                               # a product's own slope is read if its first stage's t exceeds this
ESC_EXPORTERS <- 10                                                          # and it rests on so many exporters
ESC_FLAT <- 0.05                                                             # the rule: below this at the upper end, prices do not answer to the other markets

#' Countries' continents from assign_regions()'s labels ("other" where it has none).
esc_continents <- function(region) { k <- rep("other", length(region)); for (n in names(ESC_CONTINENTS)) k[region %in% ESC_CONTINENTS[[n]]] <- n; k }

#' Changes over `lag` years of a block of products: every flow's price, its exporter's sales of the product to all markets, and the growth of
#' its exporter's other markets.
#' @param e rows of prc_code()'s d for whole products. @param N countries. @param y0,T first year and number of years. @param sum .prc_sum() of
#'   analysis/price_response_census.R. @param total what each importer buys of all products in a year: a vector, importer + N (year's number - 1).
#' @param split also the instrument's two parts.
#' @return imp, exp, g, t, y (the year's number), r0 (sales at the start), p, r, z, low (z from markets of which the exporter has less than
#'   ESC_BELOW; NA if they are too few), imports (z with the growth of everything else that a market buys), size (the exporter's share of the
#'   world's exports), and with `split` zl, zr: what the growth of its largest other market adds to z, and what the rest do. The rows that count only.
esc_changes <- function(e, lag, N, y0, T, sum, total, split = FALSE, flow = ESC_FLOW) {
  n <- nrow(e); at <- integer(n); if (n > 1L) for (h in seq_len(min(lag, n - 1L))) { i <- (h + 1L):n; hit <- which(e$pid[i] == e$pid[i - h] & e$year[i] - e$year[i - h] == lag); at[i[hit]] <- i[hit] - h }
  i <- which(at > 0L); if (!length(i)) return(NULL); b <- at[i]; g0 <- min(e$g) - 1L; NG <- max(e$g) - g0; per <- N * NG; y <- e$year - y0; a <- e$g - g0 - 1L; m <- e$imp + N * a + per * y; v <- e$exp + N * a + per * y
  M <- sum(m, per * T, list(r = e$r))$r; X <- sum(v, per * T, list(r = e$r))$r; W <- sum(a + 1L + NG * y, NG * T, list(r = e$r))$r; one <- function(k) rep(1, length(k)); r0 <- e$r[b]; J <- m[b]; V <- v[b]; end <- per * lag       # J, V: the market and the exporter, as codes with the product and the first year
  G <- M[J + end] / M[J]; S <- sum(V, per * T, list(a = r0, b = r0 * G, k = one(b))); f <- r0 < ESC_BELOW * M[J]; B <- sum(V[f], per * T, list(a = r0[f], b = r0[f] * G[f], k = one(b[f]))); K <- sum(J, per * T, list(k = one(b)))$k
  I <- e$imp[b] + N * y[b]; H <- (total[I + N * lag] - M[J + end]) / (total[I] - M[J]); k <- is.finite(H) & H > 0; H[!k] <- 0; Q <- sum(V[k], per * T, list(a = r0[k], b = r0[k] * H[k]))        # the same with all that a market buys except this product
  p <- log(e$r[i] / e$q[i]) - log(r0 / e$q[b]); u <- which(r0 >= flow & abs(p) < 4 & K[J] >= 4 & S$k[V] >= ESC_MARKETS); if (!length(u)) return(NULL); r <- r0[u]; G1 <- G[u]; f <- f[u]; Ju <- J[u]; Vu <- V[u]
  A <- S$a[Vu] - r; Z <- S$b[Vu] - r * G1; A2 <- B$a[Vu] - r * f; Z2 <- B$b[Vu] - r * G1 * f; low <- B$k[Vu] - f >= ESC_MARKETS - 1L & B$a[Vu] >= ESC_COVER * S$a[Vu] & A2 > 0 & Z2 > 0; A3 <- Q$a[Vu] - r * k[u]; Z3 <- Q$b[Vu] - r * H[u]; wide <- A3 >= ESC_COVER * A & Z3 > 0
  x <- data.table(imp = e$imp[i[u]], exp = e$exp[i[u]], g = e$g[i[u]], t = e$year[i[u]], r0 = r, p = p[u], r = log(X[Vu + end] / X[Vu]), z = log(Z / A), low = NA_real_, imports = NA_real_, size = X[Vu] / W[a[b[u]] + 1L + NG * y[b[u]]]); x[, y := t - y0 + 1L]; set(x, which(low), "low", log(Z2[low] / A2[low])); set(x, which(wide), "imports", log(Z3[wide] / A3[wide]))
  if (split) {                                                               # where the market itself is the exporter's largest, the largest other one is its second
    o <- order(V, -r0); q <- V[o]; first <- which(!duplicated(q)); l1 <- l2 <- integer(per * T); l1[q[first]] <- o[first]; l2[q[first]] <- o[pmin(first + 1L, length(o))]; l <- l1[Vu]; own <- J[l] == Ju; l[own] <- l2[Vu[own]]; l <- log(pmax(1 + r0[l] * (G[l] - 1) / A, 1e-12)); x[, `:=`(zl = l, zr = z - l)]
  }
  x[is.finite(z)]
}

#' A slope from two instruments' sums, each with the other held constant: how prices answer to sales that come with the growth of the largest other
#' market, and to those that come with the rest's. @param A,B sums by clusters (c1, c2) and by year (t).
#' @return the two slopes and their difference, each with an interval as prc_slope()'s.
esc_split <- function(A, B, lag, pr) {
  t <- A[, lapply(.SD, sum), .SDcols = c("ll", "lr", "rr")]; net <- function(x, k) { j <- if (k == "l") "r" else "l"; w <- t$lr / t[[paste0(j, j)]]; f <- function(v) x[[paste0(k, v)]] - w * x[[paste0(j, v)]]; data.table(a = f("p"), b = f("x"), i = f("i")) }
  f <- function(k) { a <- cbind(A[, .(c1, c2)], net(A, k)); b <- cbind(B[, .(t)], net(B, k)); list(a = a, b = b, s = cbind(pr$prc_slope(a[, lapply(.SD, sum), by = .(c1, c2)], b[, lapply(.SD, sum), by = t], lag), true = sum(a$i) / sum(a$b))) }
  l <- f("l"); r <- f("r")                                                   # what each cluster adds to the error of the two slopes gives that of their difference
  d <- function(p, q, by) { x <- cbind(p[, by, with = FALSE], e = (p$a - l$s$response * p$b) / sum(p$b) - (q$a - r$s$response * q$b) / sum(q$b)); x[, .(a = sum(e)), by = by] }
  D <- l$s$response - r$s$response; ca <- d(l$a, r$a, c("c1", "c2")); cb <- d(l$b, r$b, "t"); n <- nrow(ca); m <- nrow(cb); s <- pr$prc_slope(ca[, .(c1, c2, a = a + D / n, b = 1 / n)], cb[, .(t, a = a + D / m, b = 1 / m)], lag)
  rbind(cbind(part = "largest", l$s), cbind(part = "rest", r$s), cbind(part = "difference", s, true = l$s$true - r$s$true))
}

#' The measurement.
#' @param code prc_code(). @param continent of each of code$countries. @param chunk rows held at once. @param truth where it is known: the slope of every
#'   exporter's curve, h / (1 + h), countries x goods; each reading then has `true`, what it would be if prices moved along those curves alone.
#' @return slopes: one row per reading (sample, years, lag) with response, lo, hi, se, se_years, first, n (and true); split: esc_split() over ESC_MAIN years; groups:
#'   the slopes of ESC_GROUPS, of all years and of both halves; products: what the products' own slopes say; by_product.
esc_measure <- function(code, continent, pr, lags = ESC_LAGS, main = ESC_MAIN, chunk = 3e6, truth = NULL, say = function(...) NULL) {
  d <- code$d; N <- length(code$countries); G <- length(code$goods); chap <- as.integer(substr(code$goods, 1L, 2L)); y0 <- min(d$year); T <- max(d$year) - y0 + 1L; R <- as.integer(factor(continent)); NR <- max(R)
  rows <- tabulate(d$g, G); last <- cumsum(as.numeric(rows)); block <- as.integer(factor(floor((last - rows / 2) / chunk))); ends <- vapply(split(last, block), max, 0); starts <- c(1, ends[-length(ends)] + 1)
  S <- CJ(lag = lags, what = ESC_SPECS, sorted = FALSE)[what == "all" | lag == main]; top <- S[, which(what == "all" & lag == main)]; low <- S[, which(what == "below10")]; half <- function(t, lag) fifelse(t < pr$PRC_SPLIT, 1L, fifelse(t - lag >= pr$PRC_SPLIT, 2L, 0L)); quiet <- function(t, lag) !vapply(t, function(y) any((y - lag + 1L):y %in% c(pr$PRC_HS, pr$PRC_HS + 1L)), NA)
  by <- function(w) switch(w, below10 = "low", imports = , large_imports = "imports", "z")          # the instrument a sample is read by
  pick <- function(x, w) { !is.na(x[[by(w)]]) & switch(w, large_flows = x$r0 >= ESC_LARGE, small = x$size < ESC_SIZES[1L], middle = x$size >= ESC_SIZES[1L] & x$size < ESC_SIZES[2L], large = , large_imports = x$size >= ESC_SIZES[2L], TRUE) }
  if (is.null(truth)) truth <- matrix(0, N, G); vars <- function(j) c("z", "p", "r", "i", if (j == top) c("zl", "zr")); columns <- function(x, i, j) { c <- as.list(x[i, c(by(S$what[j]), "p", "r", "i", if (j == top) c("zl", "zr")), with = FALSE]); names(c)[1L] <- "z"; c }
  total <- numeric(N * T); for (k in seq_along(ends)) { i <- starts[k]:ends[k]; total <- total + pr$.prc_sum(d$imp[i] + N * (d$year[i] - y0), N * T, list(r = d$r[i]))$r }
  each <- function(k, f) {
    e <- d[starts[k]:ends[k]]; g0 <- min(e$g) - 1L; NG <- max(e$g) - g0
    for (L in lags) { x <- esc_changes(e, L, N, y0, T, pr$.prc_sum, total, split = L == main); if (!is.null(x) && nrow(x)) f(x[, i := truth[cbind(exp, g)] * r], L, g0, NG) }
    if (k %% 5L == 0L || k == length(ends)) say(sprintf("block %d of %d", k, length(ends)))
  }
  group <- function(x, j, g0, NG) if (S$what[j] == "continent") list(v = x$imp + N * (x$g - g0 - 1L) + N * NG * (R[x$exp] - 1L) + N * NG * NR * (x$y - 1L), per = N * NG * NR) else list(v = x$imp + N * (x$g - g0 - 1L) + N * NG * (x$y - 1L), per = N * NG)
  state <- lapply(seq_len(nrow(S)), function(j) pr$prc_start(N, T, vars(j))); say("first pass: the equations for the exporter x year effects")
  for (k in seq_along(ends)) each(k, function(x, L, g0, NG) for (j in S[, which(lag == L)]) { w <- group(x, j, g0, NG); q <- pr$prc_groups(pick(x, S$what[j]), w$v, w$per * T); state[[j]] <<- pr$prc_add(state[[j]], columns(x, q$i, j), x$exp[q$i], x$y[q$i], q$v, q$m, w$per) })
  effects <- lapply(state, pr$prc_solve); rm(state); A <- B <- P <- list(); say("second pass: the sums the slopes are made of")
  for (k in seq_along(ends)) each(k, function(x, L, g0, NG) for (j in S[, which(lag == L)]) {
    w <- group(x, j, g0, NG); q <- pr$prc_groups(pick(x, S$what[j]), w$v, w$per * T); if (!length(q$i)) next; o <- x[q$i]; u <- pr$prc_net(columns(x, q$i, j), effects[[j]], o$exp, o$y, q$v, q$m); m <- list(zp = u$z * u$p, zr = u$z * u$r, zi = u$z * u$i, zz = u$z^2, n = rep(1, nrow(o)))
    if (j == top) m <- c(m, list(ll = u$zl^2, lr = u$zl * u$zr, rr = u$zr^2, lp = u$zl * u$p, rp = u$zr * u$p, lx = u$zl * u$r, rx = u$zr * u$r, li = u$zl * u$i, ri = u$zr * u$i)); h <- half(o$t, L); f <- quiet(y0 + seq_len(T) - 1L, L)[o$y]; c2 <- chap[o$g]; add <- function(id, m) as.data.table(c(list(id = id), m))[, lapply(.SD, sum), by = id]
    s <- add(o$exp + N * (c2 + 100L * (h + 3L * f)), m); A[[length(A) + 1L]] <<- s[, `:=`(c1 = (id - 1L) %% N + 1L, c2 = ((id - 1L) %/% N) %% 100L, half = ((id - 1L) %/% (100L * N)) %% 3L, quiet = id > 300L * N, id = NULL, spec = j)]
    s <- add(o$y + T * (c2 + 100L * f), m); B[[length(B) + 1L]] <<- s[, `:=`(t = (id - 1L) %% T + y0, c2 = ((id - 1L) %/% T) %% 100L, quiet = id > 100L * T, id = NULL, spec = j)]
    if (j %in% c(top, low)) { s <- add(o$exp + N * ((o$g - g0 - 1L) + NG * h), m[c("zp", "zr", "zi", "zz", "n")]); P[[length(P) + 1L]] <<- s[, `:=`(imp = (id - 1L) %% N + 1L, g = ((id - 1L) %/% N) %% NG + g0 + 1L, half = (id - 1L) %/% (N * NG), id = NULL, spec = j)] }          # `imp` is what prc_by_product() calls its clusters: exporters here
  })
  A <- rbindlist(A, fill = TRUE); B <- rbindlist(B, fill = TRUE); P <- rbindlist(P)
  read <- function(a, b, L) { if (!nrow(a) || uniqueN(b$t) < 3L || uniqueN(a$c1) < 2L || uniqueN(a$c2) < 2L || abs(sum(a$zr)) < 1e-6 * sum(a$zz)) return(NULL);      # the last: the effects have left nothing of the sales
    cbind(pr$prc_slope(a[, .(a = sum(zp), b = sum(zr)), by = .(c1, c2)], b[, .(a = sum(zp), b = sum(zr)), by = t], L), first = sum(a$zr) / sum(a$zz), n = sum(a$n), true = sum(a$zi) / sum(a$zr)) }
  one <- function(lab, r) if (!is.null(r)) cbind(lab, r); years <- function(lab, a, b, L, quiet = FALSE) { h <- half(b$t, L); f <- function(y, i, k) one(cbind(lab, years = y), read(a[i], b[k], L)); rbindlist(c(list(f("all", rep(TRUE, nrow(a)), rep(TRUE, nrow(b))), f("early", a$half == 1L, h == 1L), f("late", a$half == 2L, h == 2L)), if (quiet) list(f("no_new_hs", a$quiet, b$quiet)))) }
  slopes <- rbindlist(lapply(seq_len(nrow(S)), function(j) { w <- S$what[j]; L <- S$lag[j]; r <- years(data.table(sample = w), A[spec == j], B[spec == j], L, w == "all"); if (!nrow(r)) return(NULL); r[, lag := L]; if (w %in% c("continent", "imports", "large_flows", "large_imports")) r[years == "all"] else r })); setcolorder(slopes, c("sample", "years", "lag"))
  class_of <- rep(NA_character_, 100L); for (k in names(ESC_GROUPS)) class_of[ESC_GROUPS[[k]]] <- k
  groups <- rbindlist(lapply(c(top, low), function(j) { q <- P[spec == j, .(c1 = imp, c2 = g, half, zp, zr, zi, zz, n)]; b <- B[spec == j]; rbindlist(lapply(names(ESC_GROUPS), function(k) { i <- class_of[chap[q$c2]] %in% k; o <- class_of[b$c2] %in% k; if (!any(i)) return(NULL); years(data.table(sample = S$what[j], group = k), q[i], b[o], main) })) }))      # clustered by exporter and product: a group has too few chapters
  a <- A[spec == top]; b <- B[spec == top]; P <- P[spec == top]
  own <- function(s) pr$prc_by_product(s)[importers >= ESC_EXPORTERS & first > ESC_FIRST & is.finite(se) & se > 0]; q <- own(P); products <- data.table(products = nrow(q), of = G)
  if (nrow(q) >= 4L) { h <- merge(own(P[half == 1L])[, .(g, early = response)], own(P[half == 2L])[, .(g, late = response)], by = "g"); sp <- pr$prc_spread(q$response, q$se); r <- if (nrow(h) > 3L) pr$prc_rank(h$early, h$late) else list(r = NA_real_, lo = NA_real_, hi = NA_real_); products <- cbind(products, data.table(median = stats::median(q$response), median_se = stats::median(q$se), mean = sp$mean, mean_se = sp$se, sd = sp$sd, real = sp$real, halves = r$r, halves_lo = r$lo, halves_hi = r$hi, halves_products = nrow(h))) }
  list(slopes = slopes, split = esc_split(a, b, main, pr), groups = groups, products = products, by_product = q[, .(good = code$goods[g], response, se, first, exporters = importers)], countries = N, goods = G, years = range(d$year), rows = nrow(d))
}

#' Do classes have slopes of their own? They do if they differ by more than their errors allow (chi-square) and if a class's slope in one half of the
#' years is a better guess at its slope in the other half than the slope of all classes together is.
#' @param x class, years (all, early, late), response, se (the wider of two), n. @param common the same without `class`, for all together.
#' @return p, own and one: the root mean squared misses of the two guesses, classes weighted by their rows; differ.
esc_differ <- function(x, common) {
  a <- x[years == "all"]; if (nrow(a) < 2L) return(list(p = NA_real_, own = NA_real_, one = NA_real_, differ = FALSE)); at <- function(y) x[years == y][match(a$class, class), response]; e <- at("early"); l <- at("late"); E <- common[years == "early", response]; L <- common[years == "late", response]; w <- 1 / a$se^2; k <- a$n / sum(a$n); m <- sum(w * a$response) / sum(w)
  p <- stats::pchisq(sum(w * (a$response - m)^2), nrow(a) - 1L, lower.tail = FALSE); own <- sqrt(sum(k * (e - l)^2)); one <- sqrt(sum(k * ((l - E)^2 + (e - L)^2) / 2)); list(p = p, own = own, one = one, differ = isTRUE(p < 0.05 && own < one))
}

#' The rule of docs/measurement_log.md, (h), step 2. @param slopes,split,groups of esc_measure().
#' @return curve: ONE CURVE, NO SHARED CURVE or UNCLEAR; failed: the readings whose interval does not lie above 0; from: the reading that gives the level,
#'   all, below10 or imports; groups, sizes: esc_differ(), and whether a second reading bears the difference out (borne_out); by: what the slope goes
#'   by, one, group or size; level: class, slope, lo, hi.
esc_reading <- function(slopes, split, groups, main = ESC_MAIN) {
  at <- function(s, y = "all", L = main) slopes[sample == s & years == y & lag == L]; out <- function(x, y) nrow(x) == 1L && nrow(y) == 1L && (x$response < y$lo || x$response > y$hi)          # is a slope outside another reading's interval?
  m <- at("all"); from <- "all"; for (k in c("below10", "imports")) if (out(at(from), at(k))) from <- k; b <- at(from); need <- list(one_year = at("all", L = 1L), main = m, continent = at("continent"), below10 = at("below10"), imports = at("imports"), largest_market = split[part == "largest"]); fail <- names(need)[!vapply(need, function(x) nrow(x) == 1L && x$lo > 0, NA)]
  if (!all(slopes[sample == "all" & lag == main & years %in% c("early", "late"), response] > 0)) fail <- c(fail, "halves")
  wide <- function(x, k) x[, .(class = get(k), years, response, se = pmax(se, se_years), n)]; same <- function(s) slopes[sample == s & lag == main]; g <- esc_differ(wide(groups[sample == "all"], "group"), same("all")); g$borne_out <- esc_differ(wide(groups[sample == "below10"], "group"), same("below10"))$differ; z <- esc_differ(wide(slopes[sample %in% c("small", "middle", "large")], "sample"), same("all")); z$borne_out <- nrow(at("large_imports")) == 1L && nrow(at("large")) == 1L && !out(at("large"), at("large_imports"))
  group <- g$differ && g$borne_out; size <- z$differ && z$borne_out; by <- if (from != "all") "one" else if (group && (!size || g$p <= z$p)) "group" else if (size) "size" else "one"
  level <- switch(by, one = b[, .(class = "all", slope = response, lo, hi)], group = groups[sample == "all" & years == "all", .(class = group, slope = response, lo, hi)], size = slopes[sample %in% c("small", "middle", "large") & years == "all", .(class = sample, slope = response, lo, hi)])
  list(curve = if (b$hi < ESC_FLAT) "NO SHARED CURVE" else if (!length(fail)) "ONE CURVE" else "UNCLEAR", failed = fail, from = from, groups = g, sizes = z, by = by, level = level)
}

#' The inverse elasticity of a curve from its slope, the response of the price to 1% more sales: h = b / (1 - b), and 0 for a slope below 0.
esc_h <- function(b) { b <- pmin(pmax(b, 0), 0.99); b / (1 - b) }

#' What the supply side of the table would be.
#' @param flows importer, exporter, good, value over all years. @param sigma good, sigma. @param level esc_reading()'s; `by` what it goes by. @param xs the sourced R/exporter_supply.R.
#' @return exs_table() at the slope, with opt_tariff_lo, opt_tariff_hi, inverse_lo, inverse_hi at the ends of its interval.
esc_table <- function(flows, sigma, level, by, xs) {
  f <- as.data.table(flows)[value > 0]; if (by == "size") f[, share := sum(value), by = .(exporter, good)][, share := share / sum(value), by = good]
  k <- switch(by, one = rep(1L, nrow(f)), group = { c <- rep(NA_character_, 100L); for (n in names(ESC_GROUPS)) c[ESC_GROUPS[[n]]] <- n; match(c[as.integer(f$good) %/% 100L], level$class) }, size = match(c("small", "middle", "large")[findInterval(f$share, ESC_SIZES) + 1L], level$class)); if (anyNA(k)) stop("esc_table: a product or exporter in no class")
  at <- function(b) xs$exs_table(f[, .(importer, exporter, good, value, h = esc_h(b)[k])], sigma); t <- at(level$slope); for (e in c("lo", "hi")) { u <- at(level[[e]]); set(t, j = paste0(c("opt_tariff_", "inverse_"), e), value = u[t, on = c("importer", "exporter", "good"), .(opt_tariff, inverse)]) }; t[]
}

#' The candidate beside the published table. @param t esc_table(). @param pub importer, exporter, good, gamma, opt_tariff: published. @param big how many importers to name.
#' @return all: one row per table with what the median and the traded pair or market face; importers; agree: rank correlations; usa: its ten highest tariffs.
esc_compare <- function(t, pub, big = 15L) {
  wm <- function(x, w) { k <- is.finite(x) & w > 0; x <- x[k]; w <- w[k]; o <- order(x); x[o][which(cumsum(w[o]) >= sum(w) / 2)[1L]] }; x <- merge(t, pub[, .(importer, exporter, good, published_gamma = gamma, published_tariff = opt_tariff)], by = c("importer", "exporter", "good"))[is.finite(published_tariff) & published_gamma > 0]; m <- stats::median
  cells <- x[, .(value = sum(value), new = opt_tariff[1L], lo = opt_tariff_lo[1L], hi = opt_tariff_hi[1L], published = published_tariff[1L]), by = .(importer, good)]
  row <- function(lab, tar, inv) data.table(table = lab, tariff = m(cells[[tar]]), tariff_traded = wm(cells[[tar]], cells$value), above5 = mean(cells[[tar]] > 0.05), above5_traded = sum(cells$value[cells[[tar]] > 0.05]) / sum(cells$value), supply = 1 / m(x[[inv]]), supply_traded = 1 / wm(x[[inv]], x$value))
  all <- rbind(row("published", "published", "published_gamma"), row("candidate", "new", "inverse"), row("candidate_lo", "lo", "inverse_lo"), row("candidate_hi", "hi", "inverse_hi")); imp <- cells[, .(value = sum(value), products = .N, published = m(published), new = m(new), lo = m(lo), hi = m(hi), published_traded = wm(published, value), new_traded = wm(new, value), above5_traded = sum(value[new > 0.05]) / sum(value)), by = importer][order(-value)][seq_len(min(big, .N))]
  r <- function(a, b) if (length(a) > 2L) stats::cor(a, b, method = "spearman") else NA_real_; w <- cells[, .(r = r(new, published), n = .N), by = good][n > 9L & is.finite(r)]; g <- cells[, .(new = m(new), published = m(published)), by = good]
  s <- t[, .(share = sum(value)), by = .(importer, good)][, share := share / sum(share), by = good]; u <- merge(cells[importer == 842L], s, by = c("importer", "good"))[order(-new)][seq_len(min(10L, .N)), .(good, share, new, lo, hi, published, value)]
  list(cells = nrow(cells), pairs = nrow(x), all = all, importers = imp, agree = list(cells = r(cells$new, cells$published), products = r(g$new, g$published), importers = if (nrow(w)) mean(w$r) else NA_real_), usa = u)
}

ESC_LABEL <- c(all = "flows of $100 thousand or more", continent = "against sellers of the same continent only", below10 = "by the growth of markets of which the exporter has less than 10%", imports = "by the growth of all else that the other markets import", large_flows = "flows of $1 million or more", small = "exporters with less than 1% of the world's exports of the product", middle = "exporters with 1% to 10%", large = "exporters with 10% or more", large_imports = "these, by the growth of all else that the other markets import")
ESC_YEARS <- c(all = "", early = ", changes within the first half", late = ", changes within the second half", no_new_hs = ", changes without a new HS edition")
ESC_PART <- c(largest = "by the growth of the largest other market", rest = "by the growth of all the rest", difference = "the difference")
ESC_GROUP <- c(food = "agriculture and food (HS 01-24)", minerals = "minerals and fuels (25-27)", chemicals = "chemicals and plastics (28-40)", light = "leather, wood, paper, textiles, footwear (41-67)", metals = "stone, glass, metals (68-83)", machinery = "machinery, vehicles, instruments, other (84-97)")
ESC_FAILED <- c(one_year = "over 1 year", main = "over 3 years", continent = "against sellers of the same continent", below10 = "by markets of which the exporter has less than 10%", imports = "by all else that the markets import", largest_market = "by the growth of the largest other market", halves = "a half of the years has a slope of 0 or less")

ESC_NAMES <- c("842" = "United States", "156" = "China", "276" = "Germany", "392" = "Japan", "251" = "France", "826" = "United Kingdom", "528" = "Netherlands", "380" = "Italy", "124" = "Canada", "410" = "South Korea", "344" = "Hong Kong", "484" = "Mexico", "56" = "Belgium", "58" = "Belgium-Luxembourg", "724" = "Spain", "699" = "India", "702" = "Singapore", "757" = "Switzerland", "616" = "Poland", "490" = "Taiwan and other Asia", "643" = "Russia", "792" = "Turkey", "704" = "Vietnam", "764" = "Thailand", "76" = "Brazil", "36" = "Australia", "784" = "United Arab Emirates", "458" = "Malaysia", "40" = "Austria", "752" = "Sweden", "203" = "Czechia")   # BACI's codes of the largest importers

esc_md <- function(z, meta) {
  f <- function(x, d = 3) ifelse(is.finite(x), formatC(x, digits = d, format = "f"), "--"); n <- function(x) format(round(x), big.mark = ",", trim = TRUE); pc <- function(x, d = 1) paste0(f(100 * x, d), "%"); ci <- function(x, d = 3) sprintf("%s [%s, %s]", f(x$response, d), f(x$lo, d), f(x$hi, d)); yr <- function(L) paste(L, ifelse(L > 1L, "years", "year")); r <- z$reading; e <- function(x) ifelse(x > 0 & is.finite(x), formatC(x, digits = 3, format = "fg", big.mark = ","), "no limit")
  own <- function(d) if (is.na(d$p)) "too few can be read" else sprintf("%s (chi-square p %s; a class's slope in one half of the years misses the other half's by %s, the slope of all classes by %s)", if (!d$differ) "one slope does as well" else if (d$borne_out) "they differ" else "they differ, but the other reading does not bear it out", format.pval(d$p, digits = 2, eps = 0.001), f(d$own), f(d$one)); lv <- r$level; names <- c(all = "all", ESC_GROUP, ESC_LABEL[c("small", "middle", "large")])
  slope <- function(x, lab) c("| | change over | price response to 1% more sales by value, % [95% interval] | sales on the instrument | changes |", "|---|---|---|---|---|", sprintf("| %s | %s | %s | %s | %s |", lab, yr(x$lag), ci(x), f(x$first, 2), n(x$n)))
  out <- c(sprintf("# One supply curve per exporter, measured on BACI (%s)", meta$release), "", sprintf("Generated by `analysis/exporter_supply_census.R` (rev %s, %s, %s minutes). What is measured and why: the script's header. Raw cache: %s rows, %s-%s, %d countries, %s products.", meta$git_rev, meta$timestamp, meta$minutes, n(z$rows), z$years[1L], z$years[2L], z$countries, n(z$goods)), "",
    "**Reading by the rule (`docs/measurement_log.md`, (h), step 2).**", "", sprintf("- One curve per exporter and product: %s.%s", r$curve, if (length(r$failed)) paste0(" Not above 0: ", paste(ESC_FAILED[r$failed], collapse = "; "), ".") else ""),
    sprintf("- Groups of products: %s.", own(r$groups)), sprintf("- Exporters by size: %s.", own(r$sizes)), sprintf("- The curve's inverse elasticity, h: %s.", paste(sprintf("%s%s (%s to %s)", if (r$by == "one") "one number, " else paste0(names[lv$class], " "), f(esc_h(lv$slope)), f(esc_h(lv$lo)), f(esc_h(lv$hi))), collapse = "; ")), sprintf("- That level is read %s.", c(all = "by the growth of all other markets; the two readings less open to an exporter's own price hold it in their intervals", below10 = "by the growth of markets of which the exporter has less than 10%: the slope over all markets lies outside that reading's interval, so it shows what an exporter's own price does to its markets' spending", imports = "by the growth of all else that the markets import: the readings by the product's own markets lie outside its interval")[[r$from]]), "",
    "## The slope", "", "An exporter's price in one market against its sales to all, by the growth of its other markets; importer x product x year and exporter x year effects.", "", slope(z$slopes, paste0(ESC_LABEL[z$slopes$sample], ESC_YEARS[z$slopes$years])), "",
    sprintf("Does a market count by its share of what the exporter sells? Over %s, the slope by the growth of the exporter's largest other market, the rest's held constant, and the other way round:", yr(ESC_MAIN)), "", "| | price response to 1% more sales by value, % [95% interval] |", "|---|---|", sprintf("| %s | %s |", ESC_PART[z$split$part], ci(z$split)), "",
    sprintf("## Groups of products, over %s", yr(ESC_MAIN)), "", "| | all years | first half | second half | by markets of which the exporter has less than 10% | changes |", "|---|---|---|---|---|---|", vapply(unique(z$groups$group), function(k) { g <- z$groups[group == k]; at <- function(y, s = "all") if (nrow(x <- g[years == y & sample == s])) ci(x) else "--"; sprintf("| %s | %s | %s | %s | %s | %s |", ESC_GROUP[[k]], at("all"), at("early"), at("late"), at("all", "below10"), n(sum(g[years == "all" & sample == "all", n]))) }, ""), "",
    if (nrow(z$products) && !is.null(z$products$median)) sprintf("Single products: %s of %s could be read; median slope %s with a median standard error of %s, true ones spread by %s (s.d.), order in the other half of the years %s [%s, %s] over %s products.", n(z$products$products), n(z$products$of), f(z$products$median), f(z$products$median_se), f(z$products$sd), f(z$products$halves, 2), f(z$products$halves_lo, 2), f(z$products$halves_hi, 2), n(z$products$halves_products)))
  if (is.null(z$table)) return(out); t <- z$table; a <- t$all; lab <- c(published = "published (a curve per pair)", candidate = "one curve per exporter", candidate_lo = "the same at the lower end of h", candidate_hi = "the same at the upper end of h")
  c(out, "", "## What the table would be", "", sprintf("%sEvery number below follows from h, the published sigmas and the trade of %s-%s; nothing is released. %s importers' products and %s pairs, those with a published value. `traded` weighs them by trade.", if (r$curve == "ONE CURVE") "" else "**The rule does not find one curve, so this is no candidate and serves for comparison only.** ", z$years[1L], z$years[2L], n(t$cells), n(t$pairs)), "",
    "| | median `opt_tariff` | the same, traded | importers' products above 5% | their share of trade | median `supply_elasticity` | the same, traded |", "|---|---|---|---|---|---|---|", sprintf("| %s | %s | %s | %s | %s | %s | %s |", lab[a$table], pc(a$tariff), pc(a$tariff_traded), pc(a$above5, 0), pc(a$above5_traded, 0), e(a$supply), e(a$supply_traded)), "",
    sprintf("Rank correlation with the published `opt_tariff`: %s over all importers' products, %s between products, %s between the importers of a product.", f(t$agree$cells, 2), f(t$agree$products, 2), f(t$agree$importers, 2)), "",
    "The largest importers (`opt_tariff`, median over their products):", "", "| importer | published | one curve per exporter [at the ends of h] | the same, traded | share of its imports above 5% |", "|---|---|---|---|---|", t$importers[, sprintf("| %s | %s | %s [%s, %s] | %s | %s |", fifelse(is.na(ESC_NAMES[as.character(importer)]), as.character(importer), ESC_NAMES[as.character(importer)]), pc(published), pc(new), pc(lo), pc(hi), pc(new_traded), pc(above5_traded, 0))], "",
    if (nrow(t$usa)) c("Where the United States would have the most market power:", "", "| product | its share of all imports of the product | `opt_tariff` [at the ends of h] | published |", "|---|---|---|---|", t$usa[, sprintf("| %04d | %s | %s [%s, %s] | %s |", good, pc(share, 0), pc(new), pc(lo), pc(hi), pc(published))]))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/"); t0 <- Sys.time(); say <- function(...) cat(sprintf("[%4.1f min] ", as.numeric(difftime(Sys.time(), t0, units = "mins"))), ..., "\n", sep = "")
  cache <- get_arg("--raw"); pub <- get_arg("--published", file.path(root, "data/derived/stage2b")); rel <- get_arg("--release", "v0161"); if (is.null(cache) || !file.exists(cache)) stop("usage: Rscript analysis/exporter_supply_census.R --raw FILE [--published DIR] [--release v0161] [--chunk ROWS] [--table FILE] [--json FILE] [--md FILE]")
  json <- get_arg("--json", file.path(root, sprintf("results/exporter_supply_census_%s.json", rel))); md <- get_arg("--md", file.path(root, sprintf("docs/results/exporter_supply_census_%s.md", rel))); src <- function(f) { e <- new.env(); sys.source(file.path(root, f), envir = e); e }; pr <- src("analysis/price_response_census.R"); xs <- src("R/exporter_supply.R"); regions <- src("R/region_map.R")$assign_regions
  k <- file.path(root, "results/known_truth_exporter_supply.json"); if (!file.exists(k) || !isTRUE(jsonlite::fromJSON(k)$reading$holds)) stop("step 1 of the rule does not hold (results/known_truth_exporter_supply.json): this step is not run")
  man <- fread(file.path(root, "data/manifest.csv")); f <- file.path(pub, paste0(pr$PRC_PREFIX, "_fixed_sigma.rds")); if (!file.exists(f)) stop("no published table in ", pub, ": get it with Rscript scripts/download_outputs.R --force"); pin <- man[basename(local_path) == basename(f)]; con <- file(f, "rb"); sha <- tolower(as.vector(unclass(as.character(openssl::sha256(con))))); close(con)
  is_pub <- nrow(pin) == 1L && identical(sha, tolower(pin$sha256)); if (!is_pub && is.null(get_arg("--published"))) stop(f, " is not the table data/manifest.csv names: get it with Rscript scripts/download_outputs.R --force")
  int <- function(x) as.integer(as.character(x)); tab <- src("R/country_table.R")$read_country_table(f); if ("trim_reason" %in% names(tab)) tab <- tab[is.na(trim_reason)]; tab <- tab[, .(importer = int(importer), exporter = int(exporter), good = int(good), sigma, gamma, opt_tariff)]; sigma <- unique(tab[, .(good, sigma)]); if (anyDuplicated(sigma$good)) stop("the published table has more than one sigma for a product"); tab[, sigma := NULL]; invisible(gc()); say("published table: ", format(nrow(tab), big.mark = ","), " rows")
  code <- pr$prc_code(readRDS(cache)); invisible(gc()); say("raw cache read and sorted: ", format(nrow(code$d), big.mark = ","), " rows, ", length(code$goods), " products, ", paste(range(code$d$year), collapse = "-")); if (is_pub && !identical(range(code$d$year), c(1995L, 2024L))) stop("the raw cache holds ", paste(range(code$d$year), collapse = "-"), ", not the published table's 1995-2024"); if (is_pub && !all(sigma$good %in% int(code$goods))) stop("the raw cache lacks products of the published table: give one of all products")
  z <- esc_measure(code, esc_continents(regions(code$countries)), pr, chunk = as.numeric(get_arg("--chunk", "3000000")), say = say); z$reading <- esc_reading(z$slopes, z$split, z$groups); for (k in c("slopes", "split", "groups")) z[[k]][, true := NULL]
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "analysis/exporter_supply_census.R", release = sub("^v(\\d)(\\d+)(\\d)$", "v\\1.\\2.\\3", rel), stage2b_sha256 = sha, published = if (is_pub) sub("^.*/resolve/([^/]+)/.*$", "\\1", pin$hf_url) else pub, raw = basename(dirname(cache)), git_rev = rev); for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  keep <- function(z) { meta <- c(meta, list(timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), minutes = round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1))); write_json(c(list(meta = meta), z), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- esc_md(z, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); L }
  L <- keep(z)                                                               # the measurement is safe before the table is begun
  if (z$reading$curve != "NO SHARED CURVE") {
    say("the table"); t <- tryCatch({
      flows <- code$d[, .(importer = imp[1L], exporter = exp[1L], good = g[1L], value = sum(r)), by = pid][, pid := NULL]; flows[, `:=`(importer = code$countries[importer], exporter = code$countries[exporter], good = int(code$goods)[good])]; code <- NULL; invisible(gc()); esc_table(flows, sigma, z$reading$level, z$reading$by, xs)
    }, error = function(e) { say("the table could not be made: ", conditionMessage(e)); NULL }); if (!is.null(t)) { z$table <- esc_compare(t, tab); L <- keep(z); if (!is.null(o <- get_arg("--table"))) { dir.create(dirname(o), recursive = TRUE, showWarnings = FALSE); saveRDS(t, o); say("written: ", o) } }
  }
  say("done"); writeLines(c("", L[-(1:4)], "", paste("->", md)))
}
