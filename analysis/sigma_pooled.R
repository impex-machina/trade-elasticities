# ============================================================================
# analysis/sigma_pooled.R  (patch 0201)
#
# Sigma solved once per product or HS6 line, from moments added up over all its
# markets ("pooled"), and how an order of products or lines is read without knowing
# the truth. Functions only: analysis/sigma_line_census.R reads the HS6 lines of BACI
# with them, validation/known_truth_sigma_pooled.R says how far either can be trusted.
#
# Why. The pipeline solves sigma market by market and takes the median over a
# product's markets. A market has few exporters and a pair few years, so the
# moments of one market are mostly noise, and sigma comes from dividing one by
# another. Where the true sigma is low the divisor is near 0, the solution runs to
# the cap, and the market is left out of the median: a fifth of all markets, on
# BACI as on panels that move as BACI does. On those panels the true order of
# products and lines does not survive it. Here the moments are added up first and
# sigma is solved once.
#
# The estimate. Over all pairs and years of a product, net of the market's mean: A,
# the lasting variance of sales, B, that of prices, and C, how the two go together
# (products of an annual change and the three-year change around it, which share no
# one-off error; sxp_moves() of analysis/sigma_exporter_prices_census.R).
#   Supply is taken as flat, since prices rise by 0.028% when sales rise by 1%
#   (patch 0194). Then prices move with costs, and sales with -(sigma - 1) times the
#   price and with demand. On BACI A and B are far from 0 and C is not: what gets
#   dearer is as a rule also more wanted, so demand and costs go together, at a
#   correlation k. If k is the same for all products,
#       sigma - 1 = -C / B + kappa * sqrt((A - C^2 / B) / B),   kappa = k / sqrt(1 - k^2).
#   kappa is one number, set so that the median product or line has a given sigma. So
#   the moments say how products differ, not how high sigma is.
# The estimator of the pipeline takes k to be 0 and solves for the slope of supply.
#
# How an order is read. From what happens to all of an exporter's products at once
# (analysis/sigma_exporter_prices_census.R, changes over 3 years, `same`): the products
# are cut into thirds by the order, and `gap` is the sigma that the highest third shows
# less that of the lowest. The better the order, the larger the gap. Prices and sales
# that move by chance would enter the pooled sigma and the measure alike; so its thirds
# come from one half of the years and are read in the other. Each gap is read as it
# stands (`plain`) and with the exporters' own averages over the years taken out
# (`net`). Intervals as there, the wider of two.
#
# spc_products() sets the pooled order of products beside the published one, on the
# same rows. It is not run on BACI: the measure is too coarse to tell the two apart at
# the size it could be checked at (docs/next_session_queue.md, (l), step 2).
# ============================================================================

suppressPackageStartupMessages(library(data.table))

SPC_LEVEL <- 1.94                                                            # the median's sigma: that of all products over three years (docs/results/sigma_exporter_prices_census_v0170.md)
SPC_LAG <- 3L                                                                # the outside measure's changes, in years
SPC_SPLIT <- 2010L                                                           # first year of the second half
SPC_MIN <- 100L                                                              # pair-years that a product's or a line's moments must have in each half
SPC_FLOOR <- 0.05                                                            # sigma - 1 is not read lower than this
SPC_SUMS <- c("zp", "zr", "vp", "vr", "zz", "zv", "vv", "n")

#' sigma - 1 from the pooled moments; NA where the lasting variance of price is not above 0.
spc_solve <- function(A, B, C, kappa) { o <- rep(NA_real_, length(B)); k <- is.finite(B) & B > 0; o[k] <- -C[k] / B[k] + kappa * sqrt(pmax(A[k] - C[k]^2 / B[k], 0) / B[k]); o }

#' The kappa at which the median product has sigma `level`. 0 if it lies above that without any.
spc_kappa <- function(m, level = SPC_LEVEL) { f <- function(k) stats::median(spc_solve(m$A, m$B, m$C, k), na.rm = TRUE) - (level - 1); if (f(0) >= 0) 0 else { up <- 1; while (f(up) < 0) up <- 2 * up; stats::uniroot(f, c(0, up), tol = 1e-10)$root } }

#' The first and last row of blocks of whole products with about `chunk` rows each. @param g the products of sorted rows.
.spc_blocks <- function(g, chunk) { r <- rle(g)$lengths; last <- cumsum(as.numeric(r)); b <- as.integer(factor(floor((last - r / 2) / chunk))); to <- vapply(split(last, b), max, 0); Map(seq.int, c(1, to[-length(to)] + 1), to) }

#' Rows whose market (importer, product, year) has enough sellers. @return i the rows, v the market of each (1, 2, ...), m each market's size.
.spc_markets <- function(imp, g, y, N, least) { g0 <- min(g) - 1L; v <- imp + N * (g - g0 - 1L) + N * (max(g) - g0) * (y - 1L); v <- match(v, unique(v)); m <- tabulate(v); i <- which(m[v] >= least); w <- match(v[i], unique(v[i])); list(i = i, v = w, m = tabulate(w)) }

#' First pass over the parts. @param parts n, and get(k): rows imp, exp, g, year, r, q, pid of whole products, sorted by them (prc_code()'s d). @param chap each
#' product's chapter. @param put,N,years where the changes of a part go; how many countries; the range of the years.
#' @return moments: g, part ("all", "early", "late"), A, B, C, n; sums: exporter x year x chapter, of the changes in price (p) and sales (r), and their number (n).
spc_first <- function(parts, chap, put, N, years, sx, pr, chunk = 3e6, say = function(...) NULL) {
  y0 <- years[1L]; T <- years[2L] - y0 + 1L; H <- 99L; S <- lapply(c(p = 1, r = 1, n = 1), function(k) numeric(N * T * H)); M <- list()
  add <- function(e, part) { m <- sx$sxp_moves(e, N, pr); if (!is.null(m) && nrow(m)) M[[length(M) + 1L]] <<- m[, .(vp = sum(vp), vr = sum(vr), c = sum(c), n = sum(n)), by = g][, part := part][] }
  for (k in seq_len(parts$n)) {
    d <- parts$get(k); X <- list()
    for (b in .spc_blocks(d$g, chunk)) {
      e <- d[b]; add(e, "all"); add(e[year < SPC_SPLIT], "early"); add(e[year >= SPC_SPLIT], "late"); x <- sx$sxp_changes(e, SPC_LAG); if (!nrow(x)) next
      q <- .spc_markets(x$imp, x$g, x$t - y0 + 1L, N, sx$SXP_SELLERS); if (!length(q$i)) next; x <- x[q$i, .(imp, exp, g, t, p, r)]; u <- pr$.prc_less(list(p = x$p, r = x$r), q$v, q$m)
      a <- pr$.prc_sum(x$exp + N * (x$t - y0) + N * T * (chap[x$g] - 1L), N * T * H, c(u, list(n = rep(1, nrow(x))))); for (n in names(a)) S[[n]] <- S[[n]] + a[[n]]; X[[length(X) + 1L]] <- x
    }
    put(k, rbindlist(X)); rm(d, X); invisible(gc()); say(sprintf("part %d of %d: moments and changes", k, parts$n))
  }
  m <- rbindlist(M)[, .(A = sum(vr) / sum(n), B = sum(vp) / sum(n), C = sum(c) / sum(n), n = sum(n)), by = .(g, part)]; list(moments = m, sums = S)
}

#' Each exporter's average price and sales change over its flows of other chapters, as sxp_measure() has it for `same`; also less the exporter's own
#' average over the years. @return z, v, zn, vn: exporter x year x chapter.
spc_costs <- function(sums, N, T, left) {
  cube <- function(a) array(a, c(N, T, 99L)); n <- cube(sums$n); k <- as.vector(rowSums(n, dims = 2L)) - n; other <- function(a) { a <- cube(a); z <- (as.vector(rowSums(a, dims = 2L)) - a) / k; z[k < left] <- NA_real_; z }; z <- other(sums$p); v <- other(sums$r)
  n[is.na(z)] <- 0; w <- rowSums(aperm(n, c(1L, 3L, 2L)), dims = 2L); less <- function(a) { b <- a; b[is.na(b)] <- 0; m <- rowSums(aperm(b * n, c(1L, 3L, 2L)), dims = 2L) / w; for (t in seq_len(T)) a[, t, ] <- a[, t, ] - m; a }; list(z = z, v = v, zn = less(z), vn = less(v))
}

#' Second pass: the sums that every reading is made of, by product. @param take the changes of a part, as put() got them. @param cluster each country's cluster.
#' @return A by product (g), exporter (c), half and net; B by product, year (t) and net: SPC_SUMS each.
spc_second <- function(n_parts, take, chap, Z, cluster, N, y0, sx, pr, chunk = 3e6, say = function(...) NULL) {
  A <- B <- list(); for (k in seq_len(n_parts)) { X <- take(k); if (!nrow(X)) next; for (b in .spc_blocks(X$g, chunk)) {
    x <- X[b][, half := fifelse(t < SPC_SPLIT, 1L, fifelse(t - SPC_LAG >= SPC_SPLIT, 2L, 0L))][half > 0L]; if (!nrow(x)) next; i <- cbind(x$exp, x$t - y0 + 1L, chap[x$g]); z <- Z$z[i]; ok <- is.finite(z) & is.finite(Z$zn[i]); if (!any(ok)) next; x <- x[ok]; i <- i[ok, , drop = FALSE]
    q <- .spc_markets(x$imp, x$g, x$t - y0 + 1L, N, sx$SXP_SELLERS); if (!length(q$i)) next; x <- x[q$i]; i <- i[q$i, , drop = FALSE]; u <- pr$.prc_less(list(z = Z$z[i], v = Z$v[i], zn = Z$zn[i], vn = Z$vn[i], p = x$p, r = x$r), q$v, q$m)
    for (net in c(FALSE, TRUE)) { z <- if (net) u$zn else u$z; v <- if (net) u$vn else u$v; s <- data.table(g = x$g, c = cluster[x$exp], half = x$half, t = x$t, zp = z * u$p, zr = z * u$r, vp = v * u$p, vr = v * u$r, zz = z^2, zv = z * v, vv = v^2, n = 1)
      A[[length(A) + 1L]] <- s[, lapply(.SD, sum), by = .(g, c, half), .SDcols = SPC_SUMS][, net := net]; B[[length(B) + 1L]] <- s[, lapply(.SD, sum), by = .(g, t), .SDcols = SPC_SUMS][, net := net] }
  }; say(sprintf("part %d of %d: read", k, n_parts)) }
  if (!length(A)) stop("no exporter has enough flows of other chapters to say what happens to all of its products", call. = FALSE); list(A = rbindlist(A), B = rbindlist(B))
}

#' A sigma, a gap between two or a difference between two gaps, with its interval: sum of sign times the sigma of each set of sums. As sxp_read(), of which it is
#' the general form. @param sets a list of A (sums by c) and B (by t). @return est, lo, hi, se, se_years; all NA if one of the sets is empty.
spc_contrast <- function(sets, sign, w, w_se, sx, lag = SPC_LAG, level = 0.95) {
  if (any(vapply(sets, function(s) nrow(s$A) == 0L, NA))) return(data.table(est = NA_real_, lo = NA_real_, hi = NA_real_, se = NA_real_, se_years = NA_real_))
  ids <- unique(unlist(lapply(sets, function(s) s$A$c))); yrs <- sort(unique(unlist(lapply(sets, function(s) s$B$t)))); full <- function(m, id) { o <- matrix(0, length(id), ncol(m), dimnames = list(id, colnames(m))); o[rownames(m), ] <- m; o }; plus <- function(f) Reduce(`+`, Map(f, sets, sign))
  fit <- function(m, w) sx$.sxp_fit(m, w); all <- lapply(sets, function(s) colSums(sx$.sxp_rows(s$A, "c"))); at <- function(w) sum(sign * vapply(all, function(S) unname(fit(t(S), w)), 0)); s <- at(w)
  j <- plus(function(x, k) { a <- full(sx$.sxp_rows(x$A, "c"), as.character(ids)); k * fit(sweep(-a, 2L, colSums(a), "+"), w) }); e <- plus(function(x, k) k * sx$.sxp_years(full(sx$.sxp_rows(x$B, "t"), as.character(yrs)), w)); names(e) <- yrs
  C <- length(ids); se <- sqrt((C - 1) / C * sum((j - s)^2)); sy <- sx$.sxp_window(e, lag); bend <- (at(w + 1e-4) - at(w - 1e-4)) / 2e-4; half <- sqrt(max(stats::qt((1 + level) / 2, C - 1) * se, stats::qt((1 + level) / 2, length(yrs) - 1) * sy)^2 + (stats::qnorm((1 + level) / 2) * bend * w_se)^2)
  data.table(est = s, lo = s - half, hi = s + half, se = se, se_years = sy)
}

#' An order: the third each product belongs to when a half of the years is read. @param x early, late: thirds (1 to 3, 0 or NA: left out) for either half. @param own the sigma it goes by.
#' @param read which halves of the years. @return the sums of its lowest and highest third, with `own` times the price in zs and vs.
spc_sets <- function(R, x, own, net, read = 1:2) {
  nt <- net; pick <- function(d) { d <- d[net == nt]; k <- if ("half" %in% names(d)) d$half else fifelse(d$t < SPC_SPLIT, 1L, 2L); d[, third := fifelse(k == 1L, x$early[g], x$late[g])]; d <- d[k %in% read & third %in% c(1L, 3L)]; d[, `:=`(zs = zp * own[g], vs = vp * own[g])]; d }
  a <- pick(R$A); b <- pick(R$B); v <- c(SPC_SUMS, "zs", "vs"); lapply(c(low = 1L, high = 3L), function(q) list(A = a[third == q, lapply(.SD, sum), by = c, .SDcols = v], B = b[third == q, lapply(.SD, sum), by = t, .SDcols = v]))
}

#' The gaps of several orders, and of the first less the second. @param orders named list of x and own (see spc_sets()).
#' @return order, net, half ("both", "early", "late"), low, high (sigma of the thirds), est, lo, hi, own (the gap in the order's own sigma, same weights).
spc_gaps <- function(R, orders, w, w_se, sx) {
  own <- function(s) sum(s$A$zs) / sum(s$A$zp); one <- function(s) if (nrow(s$A)) unname(sx$.sxp_fit(t(colSums(sx$.sxp_rows(s$A, "c"))), w)) else NA_real_
  rbindlist(lapply(c(FALSE, TRUE), function(nt) rbindlist(lapply(list(both = 1:2, early = 1L, late = 2L), function(h) {
    s <- lapply(orders, function(o) spc_sets(R, o$x, o$own, nt, h)); g <- rbindlist(lapply(names(s), function(k) cbind(data.table(order = k, low = one(s[[k]]$low), high = one(s[[k]]$high)), spc_contrast(rev(s[[k]]), c(1, -1), w, w_se, sx), own = own(s[[k]]$high) - own(s[[k]]$low))))
    if (length(orders) > 1L) g <- rbind(g, cbind(data.table(order = "difference"), spc_contrast(c(rev(s[[1L]]), rev(s[[2L]])), c(1, -1, -1, 1), w, w_se, sx)), fill = TRUE); g[, net := nt]
  }), idcol = "half")))
}

#' The rule for products: BETTER if the pooled order's gap is the larger one, with the interval of the difference above 0 both as it stands and net; WORSE if both lie below 0.
#' @param gaps spc_gaps() of the pooled order and the published one.
spc_reading <- function(gaps) { d <- gaps[order == "difference" & half == "both"]; if (nrow(d) < 2L || !all(is.finite(c(d$lo, d$hi)))) "NO DIFFERENCE" else if (all(d$lo > 0)) "BETTER" else if (all(d$hi < 0)) "WORSE" else "NO DIFFERENCE" }

#' Everything that is read from a raw cache. @param code prc_code(). @param published each product's published sigma, in the order of code$goods. @param slope,slope_se the supply slope and its standard error.
#' @return table (good, sigma, early, late: the pooled sigma, all years and by half; published; A, B, C, n), kappa, gaps, reading.
spc_products <- function(code, published, sx, pr, level = SPC_LEVEL, slope = sx$SXP_SLOPE[[1L]], slope_se = sx$SXP_SLOPE_SE, left = sx$SXP_LEFT, chunk = 3e6, say = function(...) NULL) {
  N <- length(code$countries); G <- length(code$goods); chap <- as.integer(substr(code$goods, 1L, 2L)); years <- range(code$d$year); tmp <- NULL; one <- spc_first(list(n = 1L, get = function(k) code$d), chap, function(k, x) tmp <<- x, N, years, sx, pr, chunk, say)
  m <- spc_wide(one$moments, G); kappa <- spc_kappa(m[n_early >= SPC_MIN & n_late >= SPC_MIN], level); m <- spc_sigmas(m, kappa); ok <- !is.na(m$early) & !is.na(m$late) & is.finite(published); th <- function(s) { o <- integer(G); o[ok] <- sx$sxp_thirds(s[ok]); o }
  cl <- code$countries; cl[cl %in% sx$SXP_EURO] <- 0L; R <- spc_second(1L, function(k) tmp, chap, spc_costs(one$sums, N, years[2L] - years[1L] + 1L, left), cl, N, years[1L], sx, pr, chunk, say); same <- th(published)
  g <- spc_gaps(R, list(pooled = list(x = list(early = th(m$late), late = th(m$early)), own = m$sigma), published = list(x = list(early = same, late = same), own = published)), slope, slope_se, sx)
  list(table = m[, .(good = code$goods, sigma, early, late, published = published, A, B, C, n)], read = sum(ok), kappa = kappa, k = kappa / sqrt(1 + kappa^2), level = level, gaps = g, reading = spc_reading(g))
}

#' Moments side by side: one row per product (1..G). @return A, B, C, n and the same for either half (A_early, ...).
spc_wide <- function(m, G) { o <- data.table(g = seq_len(G)); for (k in c("all", "early", "late")) { x <- m[part == k][match(o$g, g)]; for (v in c("A", "B", "C", "n")) set(o, j = if (k == "all") v else paste(v, k, sep = "_"), value = if (v == "n") fifelse(is.na(x$n), 0, as.numeric(x$n)) else x[[v]]) }; o[] }

#' The sigmas: all years, and by half where a product has SPC_MIN pair-years there (NA otherwise). sigma - 1 no lower than SPC_FLOOR. A product whose lasting variance
#' of price is not above 0 over all years has none by half either (patch 0202): the changes that lie across the split are in no half, so both halves can be above 0 without it.
spc_sigmas <- function(m, kappa) { s <- function(A, B, C, n) { x <- 1 + pmax(spc_solve(A, B, C, kappa), SPC_FLOOR); x[n < SPC_MIN] <- NA_real_; x }; m[, `:=`(sigma = s(A, B, C, n), early = s(A_early, B_early, C_early, n_early), late = s(A_late, B_late, C_late, n_late))]; m[is.na(sigma), `:=`(early = NA_real_, late = NA_real_)][] }

.spc_rank <- function(a, b, B = 2000L, seed = 20261230L) { k <- is.finite(a) & is.finite(b); a <- a[k]; b <- b[k]; n <- length(a); if (n < 10L) return(list(r = NA_real_, lo = NA_real_, hi = NA_real_, products = n)); f <- function(i) stats::cor(rank(a[i]), rank(b[i])); set.seed(seed); q <- stats::quantile(replicate(B, f(sample.int(n, replace = TRUE))), c(0.025, 0.975), names = FALSE); list(r = f(seq_len(n)), lo = q[1L], hi = q[2L], products = n) }

.spc_ci <- function(x, d = 2L) { f <- function(v) ifelse(is.finite(v), formatC(v, digits = d, format = "f"), "--"); sprintf("%s [%s, %s]", f(x[[1L]]), f(x$lo), f(x$hi)) }
