#!/usr/bin/env Rscript
# ============================================================================
# analysis/direct_supply_trial.R  (patch 0190)
#
# The direct estimate of gamma (R/direct_supply.R) beside the released one, on
# BACI. The rule that reads this script is in docs/next_session_queue.md, (f),
# step 2; it was written before the script had seen BACI.
#
# What is compared. The direct estimate is made at a run's own sigma by product
# from the same years of the raw cache, and put into that run's table: same rows,
# same trade weights, same sigma, another gamma, opt_tariff computed again.
#
# (a) Does it come back? Two runs of the released configuration on the 2%
# sample, 1995-2009 and 2010-2024, each from its own Stage 1 (step 14's
# periods). The rank correlation between the periods of the products' median
# gamma and median opt_tariff (analysis/product_summary.R's functions), and the
# correlation of importers' mean ln gamma within a product and of exporters'
# within a cell.
#
# (b) Is it right? What comes back can be an error that comes back. So the tables
# are also read against something neither estimate uses: what an exporter's price
# does when a whole market buys more. Take the exporters of product g in market
# I. If the others' sales there grow faster than in V's other markets, V faces
# more demand in I, for reasons that are not V's cost (V's costs that year are
# taken out: exporter x product x year effects). The rise in V's price over the
# rise in V's sales there is gamma / (1 + gamma), an instrumental-variable slope.
# Both estimates remove this variation: each works on differences from the
# market's other exporters. (The release's export-side moments keep a part of it,
# which can only help the release here.) It needs no sigma. One-off error in V's
# unit value does not bias it, since the instrument is the others' trade value.
# What it takes for granted is that a market's growth does not raise the prices
# it pays in another way, say by a turn to better varieties; that would raise the
# slope everywhere, and matters here only where it goes with a table's order.
#   importers and exporters: one slope per market would be far too noisy. What is
#     read is how the slope changes with a table's ln gamma: `gain` is its rise
#     per standard deviation of the importers' mean ln gamma within a product (or
#     of the exporters' ln gamma within a cell). A table that orders them at
#     random has none, and at a given spread of the truth the gain is
#     proportional to the correlation of the table's order with the true one;
#   products: a product has observations enough for a slope of its own; read is
#     its rank correlation with the table's median gamma.
# Products whose exporters' sales follow the market's demand too loosely for a
# slope (a first-stage t of 5 or less) are left out of both.
# This is done on the published table, for a random fifth of its products, and
# between the two periods of (a), one period's table against the other's prices.
# A table read against prices of its own years can meet its own errors there: on
# four synthetic panels (seeds 20261021-20261023) that raised the direct
# estimate's gain by a quarter, though not its products' correlation. So for the
# published table's products the direct estimate is made twice, from 1995-2009
# and from 2010-2024, and each is read against the other half's prices. The
# published table rests on all years and is read against both halves: what an
# error of its own gains there counts in its favor. How the check does where the
# truth is known: validation/known_truth_direct_supply.R.
#
# Intervals come from drawing the products again.
#
# Usage (repo root; local, no EC2; about a quarter of an hour, most of it for the
# published table's products):
#   Rscript analysis/direct_supply_trial.R --early DIR --late DIR --raw FILE
#       [--published data/derived/stage2b] [--share 0.2] [--seed 20261228]
#       [--json results/direct_supply_trial.json] [--md docs/results/direct_supply_trial.md]
# DIR: the two runs' folders. FILE: a raw cache of all products and years (*_raw_cache.rds).
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

DST_PREFIX <- "baci_hs92_v202601_elast_country_hs4"
DST_YEARS <- list(early = c(1995L, 2009L), late = c(2010L, 2024L))
DST_FIRST <- 5                                                              # the first stage's t a product must exceed

#' Yearly changes with the growth of what the market buys from everyone else.
#' @param raw importer, exporter, good, year, cusval, quantity.
#' @param max_share pairs with a larger share of their market are left out: the others' sales would answer to them.
#' @return dp, dr: the pair's change in ln unit value and ln trade value; z: in ln of the other exporters' sales (those there in both years).
dst_market_demand <- function(raw, uv_trim = 2, max_share = 0.2, min_exporters = 4L) {
  d <- as.data.table(raw)[cusval > 0 & quantity > 0, .(importer = as.integer(importer), exporter = as.integer(exporter), good = as.character(good), year = as.integer(year), r = cusval, p = log(cusval / quantity))]
  b <- d[, .(importer, exporter, good, year = year + 1L, r0 = r, p0 = p)]; x <- merge(d, b, by = c("importer", "exporter", "good", "year"))
  x[, `:=`(t1 = sum(r), t0 = sum(r0), k = .N), by = .(importer, good, year)]
  x <- x[k >= min_exporters & (r / t1 + r0 / t0) / 2 < max_share, .(importer, exporter, good, year, dp = p - p0, dr = log(r / r0), z = log((t1 - r) / (t0 - r0)))][abs(dp) < uv_trim]
  x[, `:=`(vgt = .GRP, m = .N), by = .(exporter, good, year)]; x <- x[m >= 2L]; x[, `:=`(vgt = .GRP), by = .(exporter, good, year)]; x[, m := NULL][]
}

#' A table's ln gamma split into its markets' part and its pairs' part, each in standard deviations.
#' @param tab a Stage-2b table (importer, exporter, good, gamma). @param rows which rows count.
dst_parts <- function(tab, rows = TRUE) {
  t <- as.data.table(tab)[rows & is.finite(gamma) & gamma > 0, .(importer = as.integer(importer), exporter = as.integer(exporter), good = as.character(good), l = log(gamma))]
  t[, m := mean(l), by = .(importer, good)]; cells <- unique(t[, .(importer, good, m)]); cells[, c := m - mean(m), by = good]; cells[, c := c / sqrt(mean(c^2))]
  t[cells, on = c("importer", "good"), markets := i.c]; t[, pairs := l - m]; t[, pairs := pairs / sqrt(mean(pairs^2))]; t[, .(importer, exporter, good, markets, pairs)]
}

# less the mean of the groups `id`, coded 1..n
.dst_less <- function(v, id) v - data.table(id = id, v = v)[, .(m = mean(v)), keyby = id]$m[id]

#' Sums by product from which slope and gain follow. @param x dst_market_demand() with a table's parts. @param part "markets" or "pairs".
dst_sums <- function(x, part) {
  a <- x[[part]]; z1 <- .dst_less(x$z, x$vgt); z2 <- .dst_less(a * x$z, x$vgt)
  data.table(good = x$good, m11 = z1 * x$dr, m12 = z1 * a * x$dr, m21 = z2 * x$dr, m22 = z2 * a * x$dr, v1 = z1 * x$dp, v2 = z2 * x$dp, zz = z1^2, rr = x$dr^2, n = 1)[, lapply(.SD, sum), by = good]
}
DST_SUMS <- c("m11", "m12", "m21", "m22", "v1", "v2", "zz", "rr", "n")

# the first stage's t of a product: sales on the instrument
.dst_first <- function(m11, zz, rr, n) m11 / sqrt(zz * rr / n)

#' The gain: the price response's rise per standard deviation of the part, each product with a slope of its own. @param w weights of the products (draws).
dst_gain <- function(s, w = 1) sum(w * (s$v2 - s$m21 * s$v1 / s$m11)) / sum(w * (s$m22 - s$m21 * s$m12 / s$m11))

#' Read two or more tables of a period against the market's demand in another.
#' @param x dst_market_demand() of the other period. @param tabs named list of tables with the same rows. @return sums by table, part and product.
dst_check <- function(x, tabs, rows = TRUE) {
  rbindlist(lapply(names(tabs), function(nm) {
    y <- merge(x, dst_parts(tabs[[nm]], rows), by = c("importer", "exporter", "good")); y[, vgt := .GRP, by = .(exporter, good, year)]
    y <- y[y[, .N, by = vgt][N >= 2L, .(vgt)], on = "vgt"]; y[, vgt := .GRP, by = vgt]
    rbindlist(lapply(c("markets", "pairs"), function(k) dst_sums(y, k)[, `:=`(table = nm, part = k)]))
  }))
}

#' Gains with intervals, and the difference between two tables, products drawn again (the same draws for all).
#' @param s dst_check() rows, of one or both directions. @param a,b the tables compared: b less a. @return with the number of products read.
dst_gains <- function(s, a = "release", b = "direct", B = 2000L, seed = 20261228L) {
  s <- s[, lapply(.SD, sum), by = .(table, part, good), .SDcols = DST_SUMS]; s[, ok := all(.dst_first(m11, zz, rr, n) > DST_FIRST), by = good]; s <- s[ok %in% TRUE]; g <- sort(unique(s$good)); if (!length(g)) stop("dst_gains(): no product with a first stage"); set.seed(seed)
  W <- replicate(B, tabulate(sample.int(length(g), replace = TRUE), length(g))); q <- function(v) as.list(stats::setNames(stats::quantile(v, c(0.025, 0.975), names = FALSE), c("lo", "hi")))
  rbindlist(lapply(unique(s$part), function(k) {
    one <- function(nm) { z <- s[table == nm & part == k][match(g, good)]; list(at = dst_gain(z), bs = apply(W, 2, function(w) dst_gain(z, w))) }
    r <- lapply(stats::setNames(unique(s$table), unique(s$table)), one); out <- rbindlist(lapply(names(r), function(nm) data.table(part = k, what = nm, gain = r[[nm]]$at, lo = q(r[[nm]]$bs)$lo, hi = q(r[[nm]]$bs)$hi)))
    if (all(c(a, b) %in% names(r))) { d <- r[[b]]$bs - r[[a]]$bs; out <- rbind(out, data.table(part = k, what = "difference", gain = r[[b]]$at - r[[a]]$at, lo = q(d)$lo, hi = q(d)$hi)) }
    out[, products := length(g)]
  }))
}

#' Each product's own price response, gamma / (1 + gamma): the plain slope, where there is a first stage.
dst_by_product <- function(x) { z <- .dst_less(x$z, x$vgt); data.table(good = x$good, a = z * x$dp, b = z * x$dr, zz = z^2, rr = x$dr^2)[, .(response = sum(a) / sum(b), n = .N, first = .dst_first(sum(b), sum(zz), sum(rr), .N)), by = good][first > DST_FIRST] }

#' One run of the pipeline, or the published table's folder: its table, the rows that count (published and estimated), sigma by product, its years.
#' @param years the first and last year it must have. @param goods only these products.
dst_run <- function(dir, years = NULL, goods = NULL, prefix = DST_PREFIX) {
  f <- file.path(dir, paste0(prefix, c("_fixed_sigma.rds", "_summary.rds"))); if (!all(file.exists(f))) stop("no finished run in ", dir, ": it has no ", paste(basename(f)[!file.exists(f)], collapse = " and no "))
  p <- readRDS(f[2])$provenance; has <- vapply(list(p$minyear, p$maxyear), function(y) if (length(y) == 1L && !is.na(y)) as.integer(y) else NA_integer_, 0L)
  if (!is.null(years) && !identical(has, as.integer(years))) stop(dir, " is a run of ", paste(has, collapse = "-"), ", not of ", paste(years, collapse = "-"))
  t <- as.data.table(readRDS(f[1])); t[, good := as.character(good)]; if (is.function(goods)) goods <- goods(sort(unique(t$good))); if (!is.null(goods)) t <- t[good %in% goods]
  t[, `:=`(importer = as.integer(importer), exporter = as.integer(exporter))]; sg <- unique(t[, .(good, sigma)]); if (anyDuplicated(sg$good)) stop(dir, ": more than one sigma in a product; the direct estimate takes one (runs since v0.16.0 have it)")
  list(dir = dir, table = t, rows = is_estimated_row(t$tier, t$convergence) & (if ("trim_reason" %in% names(t)) is.na(t$trim_reason) else TRUE), sigma = stats::setNames(sg$sigma, sg$good), years = has)
}

#' The direct estimate beside a run's own. @param raw rows of the raw cache; the run's products and years are taken from them. @param years or these years.
#' @return tabs (release, direct: the same rows), rows, fit, x (dst_market_demand() of these products and years), own (share of the rows with an estimate of their own).
dst_beside <- function(run, raw, years = run$years) {
  yr <- as.integer(range(raw$year)); yr <- c(max(years[1], yr[1], na.rm = TRUE), min(years[2], yr[2], na.rm = TRUE)); r <- raw[good %in% names(run$sigma) & year >= yr[1] & year <= yr[2]]
  if (!all(names(run$sigma) %in% raw$good) || !identical(as.integer(range(r$year)), yr) || (!is.na(years[1]) && yr[1] != years[1]) || (!is.na(years[2]) && yr[2] != years[2])) stop("the raw cache does not hold the products and years of the run in ", run$dir)
  fit <- direct_supply(r, run$sigma); x <- direct_supply_fill(run$table, fit, optimal_tariff, run$rows); own <- run$table[run$rows][fit$pairs[n >= 6L], on = .(importer, exporter, good), nomatch = NULL, .N] / sum(run$rows)
  list(tabs = list(release = run$table, direct = x), rows = run$rows, fit = fit, x = dst_market_demand(r), own = own)
}

#' A table and the direct estimate read against prices, the direct one never against those of its own years: made from each half of the
#' years and read against the other half's. @param more further tables of the same rows, read as the release's is.
#' @return sums (dst_check()), products: for each half's prices the products' medians by table and their own response, and the two fits.
dst_apart <- function(run, raw, more = list()) {
  H <- lapply(DST_YEARS, function(y) dst_beside(run, raw, y)); two <- list(c("early", "late"), c("late", "early"))
  one <- function(k) { tabs <- c(H[[k[1]]]$tabs, more); own <- dst_by_product(H[[k[2]]]$x); m <- lapply(tabs, function(t) as.data.table(t)[run$rows, .(m = stats::median(gamma)), by = good]); g <- sort(Reduce(intersect, c(list(own$good), lapply(m, `[[`, "good"))))
    list(sums = dst_check(H[[k[2]]]$x, tabs, run$rows), products = cbind(data.table(good = g, response = own$response[match(g, own$good)]), as.data.table(lapply(m, function(t) t$m[match(g, t$good)])))) }
  r <- lapply(two, one); list(sums = rbindlist(lapply(r, `[[`, "sums")), products = lapply(r, `[[`, "products"), fits = lapply(H, `[[`, "fit"))
}

#' Rank correlations of tables' columns with others' (or with one and the same), and the difference of direct and release, products drawn
#' again. @param x,y tables with the same columns, release and direct among them, one row per product; or lists of such pairs of tables:
#' then the mean of their correlations, a product drawn for all of them together (rows matched by `good`).
dst_rank <- function(x, y, B = 2000L, seed = 20261228L) {
  if (is.data.frame(x)) { x <- list(x); y <- list(y) }; k <- setdiff(names(x[[1L]]), "good"); id <- lapply(x, function(t) if ("good" %in% names(t)) t$good else as.character(seq_len(nrow(t)))); g <- sort(unique(unlist(id))); at <- lapply(id, function(i) match(i, g))
  r <- function(w) rowMeans(vapply(seq_along(x), function(j) { i <- rep(seq_along(at[[j]]), w[at[[j]]]); vapply(k, function(c) stats::cor(x[[j]][[c]][i], y[[j]][[c]][i], method = "spearman"), 0) }, numeric(length(k))))
  all <- r(rep(1L, length(g))); set.seed(seed); bs <- suppressWarnings(replicate(B, r(tabulate(sample.int(length(g), replace = TRUE), length(g))))); bs <- rbind(bs, difference = bs["direct", ] - bs["release", ])
  data.table(what = rownames(bs), r = c(unname(all), unname(all["direct"] - all["release"])), lo = apply(bs, 1, stats::quantile, 0.025, na.rm = TRUE), hi = apply(bs, 1, stats::quantile, 0.975, na.rm = TRUE))
}

#' The correlation between two periods of a part of ln gamma, for both tables and their difference, products drawn again.
#' @param a,b dst_parts() of each period: lists with release and direct. @param part "markets" (importers) or "pairs" (exporters).
dst_back <- function(a, b, part, B = 2000L, seed = 20261228L) {
  key <- c("importer", if (part == "pairs") "exporter", "good"); one <- function(t) unique(t[, c(key, part), with = FALSE])
  S <- lapply(c(release = "release", direct = "direct"), function(k) { m <- merge(one(a[[k]]), one(b[[k]]), by = key); setnames(m, paste0(part, c(".x", ".y")), c("u", "v")); m[, .(n = .N, u = sum(u), v = sum(v), uu = sum(u^2), vv = sum(v^2), uv = sum(u * v)), keyby = good] })
  g <- S$release$good; r <- function(s, w) { t <- colSums(w * as.matrix(s[, -1L])); q <- t / t[["n"]]; (q[["uv"]] - q[["u"]] * q[["v"]]) / sqrt((q[["uu"]] - q[["u"]]^2) * (q[["vv"]] - q[["v"]]^2)) }
  set.seed(seed); W <- replicate(B, tabulate(sample.int(length(g), replace = TRUE), length(g))); at <- vapply(S, r, 0, w = rep(1, length(g))); bs <- t(vapply(S, function(s) apply(W, 2, function(w) r(s, w)), numeric(B)))
  bs <- rbind(bs, difference = bs["direct", ] - bs["release", ]); data.table(what = rownames(bs), r = c(unname(at), unname(at["direct"] - at["release"])), lo = apply(bs, 1, stats::quantile, 0.025), hi = apply(bs, 1, stats::quantile, 0.975))
}

#' Products' median gamma against their own price response, from dst_apart(). @param tables which.
dst_products_seen <- function(products, tables = c("release", "direct"), ...) dst_rank(lapply(products, function(p) p[, c("good", tables), with = FALSE]), lapply(products, function(p) as.data.table(stats::setNames(rep(list(p$response), length(tables)), tables))), ...)

#' A column of product_summary() for both tables, in the order of `g`.
dst_products <- function(tabs, g, col) { v <- lapply(tabs, function(t) { p <- product_summary(t); p[[col]][match(g, p$good)] }); data.table(good = g, release = v$release, direct = v$direct) }

#' The rule of docs/next_session_queue.md, (f), step 2.
#' @param back the direct estimate's two rank correlations between the periods. @param importers,products the outside check on the published
#'   table: rows release, direct, difference with lo and hi. @param between the check's difference for importers between the periods.
#' @param use what the check may be used for: what step 1's K4 holds for.
dst_reading <- function(back, importers, products, between, use = c("importers", "products")) {
  t <- list(importers = importers, products = products)[use]; at <- function(w, col) vapply(t, function(x) x[[col]][x$what == w], 0); yes <- all(back >= 0.5); gone <- all(back < 0.3); any_use <- length(use) > 0L
  sees <- any_use && all(at("direct", "lo") > 0); better <- use[at("difference", "lo") > 0]; worse <- use[at("difference", "hi") < 0]; against <- "importers" %in% use && between$hi < 0
  list(comes_back = if (yes) "reproduces" else if (gone) "does not reproduce" else "partial", check_sees_direct = sees, better = better, worse = worse, periods_disagree = against, check_used_for = use,
       result = if (yes && sees && length(better) && !length(worse) && !against) "ADVANCES" else if (gone || (any_use && !sees) || (length(worse) && !length(better))) "DOES NOT ADVANCE" else "NO CLEAR DIFFERENCE")
}

dst_md <- function(z, meta) {
  f <- function(x, d = 2) formatC(x, digits = d, format = "f"); w3 <- c("release", "direct", "difference"); ci <- function(q, v, d) sprintf("%s [%s, %s]", f(q[[v]], d), f(q$lo, d), f(q$hi, d)); line <- function(lab, q, v = "r", d = 2) sprintf("| %s | %s |", lab, paste(vapply(w3, function(w) ci(q[what == w], v, d), ""), collapse = " | "))
  r <- z$reading; words <- c(importers = "a product's importers", products = "products"); hd <- c("| | the release's | the direct estimate | difference |", "|---|---|---|---|"); bt <- function(k) z$between[measure == k]; yr <- vapply(DST_YEARS, paste, "", collapse = "-")
  c("# The direct estimate of gamma on BACI (patch 0190)", "", sprintf("Generated by `analysis/direct_supply_trial.R` (rev %s, %s). What is compared and why: the script's header. Runs of the released configuration on the 2%% sample: `%s` (%s) and `%s` (%s), %d products. Published table: %s, %d of its %d products (seed %d), %s cells.", meta$git_rev, meta$timestamp, meta$early, yr[["early"]], meta$late, yr[["late"]], z$products, meta$published, z$published$products, z$published$of, meta$seed, format(z$published$cells, big.mark = ",")), "",
    sprintf("**Reading by the rule (`docs/next_session_queue.md`, (f), step 2): %s.**", r$result), "",
    sprintf("- B1, the products' order comes back in the other period: %s.", r$comes_back), sprintf("- B2, the outside check sees the direct estimate's order%s: %s.", if (length(r$check_used_for) == 2L) " of importers and of products" else if (length(r$check_used_for)) paste(" of", words[[r$check_used_for]]) else "", if (!length(r$check_used_for)) "not read (K4 of step 1 does not hold)" else if (r$check_sees_direct) "yes" else "no"),
    sprintf("- B3, and sees it better than the published one: %s%s.", if (length(r$better)) paste("yes for", paste(words[r$better], collapse = " and ")) else if (length(r$check_used_for) == 2L) "for neither importers nor products" else "no", if (length(r$worse)) paste0("; worse for ", paste(words[r$worse], collapse = " and ")) else ""),
    if (r$periods_disagree) "- Between the two periods of the 2% sample the check says the opposite for importers.",
    if (length(r$check_used_for) < 2L) sprintf("- Step 1 (K4) lets the check be read for %s only; the other rows of it are described.", if (length(r$check_used_for)) words[[r$check_used_for]] else "nothing"), "",
    "## The outside check on the published table", "", "The direct estimate from one half of the years, read against the prices of the other; the published one, from all years, against the same prices. 95% intervals, products drawn again.", "", hd,
    line(sprintf("importers within a product (%d products): rise of the price response to market-wide demand, gamma / (1 + gamma), per standard deviation of ln gamma", z$published$gains$products[1L]), z$published$gains[part == "markets"], "gain", 3), line("exporters within a cell: the same", z$published$gains[part == "pairs"], "gain", 3), line(sprintf("products (%d and %d in the two halves): rank correlation of the median gamma with the product's own price response", z$published$products_read[1L], z$published$products_read[2L]), z$published$by_product), "",
    "## The 2% sample in two periods", "", hd, line("products' median gamma, rank correlation between the periods", bt("gamma")), line("products' median `opt_tariff`, the same", bt("tariff")), line("importers' mean ln gamma within a product, correlation between the periods", bt("importers")), line("exporters' ln gamma within a cell, the same", bt("exporters")),
    line("outside check, importers: one period's table against the other's prices", z$gains[part == "markets"], "gain", 3), line("outside check, exporters: the same", z$gains[part == "pairs"], "gain", 3), "",
    "## Levels (no part of the rule)", "", "The price response is the median product's. The other columns are medians over products.", "", "| products, years | price response to market-wide demand | gamma / (1 + gamma), the release's | the direct estimate's | `opt_tariff`, the release's | the direct estimate's | rows with an estimate of their own | s.d. of ln gamma: products, importers, exporters | level factor |", "|---|---|---|---|---|---|---|---|---|",
    z$levels[, sprintf("| %s | %s | %s | %s | %s | %s | %s%% | %s, %s, %s | %s |", what, f(response), f(g_release), f(g_direct), f(t_release), f(t_direct), f(100 * own, 0), f(sd_products), f(sd_markets), f(sd_pairs), f(level_factor))], "",
    sprintf("On the published table's products the two gammas rank products at %s, their `opt_tariff` at %s (Spearman), and importers within a product at %s (correlation of mean ln gamma).", f(z$published$agree$gamma), f(z$published$agree$tariff), f(z$published$agree$importers)))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/"); t0 <- Sys.time()
  say <- function(...) cat(sprintf("[%4.1f min] ", as.numeric(difftime(Sys.time(), t0, units = "mins"))), ..., "\n", sep = "")
  dirs <- list(early = get_arg("--early"), late = get_arg("--late")); cache <- get_arg("--raw"); pub <- get_arg("--published", file.path(root, "data/derived/stage2b")); share <- as.numeric(get_arg("--share", "0.2")); seed <- as.integer(get_arg("--seed", "20261228"))
  if (is.null(dirs$early) || is.null(dirs$late) || is.null(cache)) stop("usage: Rscript analysis/direct_supply_trial.R --early DIR --late DIR --raw FILE [--published DIR] [--share 0.2] [--seed 20261228] [--json FILE] [--md FILE]")
  json <- get_arg("--json", file.path(root, "results/direct_supply_trial.json")); md <- get_arg("--md", file.path(root, "docs/results/direct_supply_trial.md")); for (p in c("R/utils_general.R", "R/direct_supply.R", "analysis/product_summary.R")) sys.source(file.path(root, p), envir = globalenv())

  k <- jsonlite::fromJSON(file.path(root, "results/known_truth_direct_supply.json"))$reading; if (!isTRUE(k$holds)) stop("step 1 of the rule does not hold (results/known_truth_direct_supply.json): this step is not run"); use <- names(Filter(isTRUE, as.list(k$check_works)))
  runs <- lapply(c(early = "early", late = "late"), function(p) dst_run(dirs[[p]], DST_YEARS[[p]])); if (!setequal(names(runs$early$sigma), names(runs$late$sigma))) stop("the two runs hold different products")
  man <- fread(file.path(root, "data/manifest.csv")); f <- file.path(pub, paste0(DST_PREFIX, "_fixed_sigma.rds")); pin <- man[basename(local_path) == basename(f)]; con <- if (file.exists(f)) file(f, "rb"); sha <- if (!is.null(con)) tolower(as.vector(unclass(as.character(openssl::sha256(con))))); if (!is.null(con)) close(con)
  is_pub <- nrow(pin) == 1L && identical(sha, tolower(pin$sha256)); if (!is_pub && is.null(get_arg("--published"))) stop(f, " is not the table data/manifest.csv names: get it with Rscript scripts/download_outputs.R --force")
  of <- 0L; big <- dst_run(pub, goods = function(g) { of <<- length(g); sample_products(g, share, seed) }); say("published table: ", length(big$sigma), " of ", of, " products, ", format(nrow(big$table), big.mark = ","), " rows")
  raw <- as.data.table(readRDS(cache)); raw <- raw[good %in% c(names(big$sigma), names(runs$early$sigma)), .(importer = as.integer(importer), exporter = as.integer(exporter), good = as.character(good), year, cusval, quantity)]; invisible(gc()); say("raw cache read: ", format(nrow(raw), big.mark = ","), " rows of these products")

  # (a) the 2% sample in two periods
  col <- function(q, k, goods) dst_products(q$tabs, goods, k); full <- function(qs, goods) goods[Reduce(`&`, lapply(qs, function(q) rowSums(!is.finite(as.matrix(cbind(col(q, "gamma_median", goods)[, -1L], col(q, "opt_tariff_median", goods)[, -1L])))) == 0))]          # products with every median
  P <- lapply(runs, dst_beside, raw = raw); g <- full(P, sort(names(runs$early$sigma))); say("the direct estimate in the two periods")
  parts <- lapply(P, function(q) lapply(q$tabs, dst_parts, rows = q$rows)); between <- rbind(dst_rank(col(P$early, "gamma_median", g), col(P$late, "gamma_median", g))[, measure := "gamma"], dst_rank(col(P$early, "opt_tariff_median", g), col(P$late, "opt_tariff_median", g))[, measure := "tariff"], dst_back(parts$early, parts$late, "markets")[, measure := "importers"], dst_back(parts$early, parts$late, "pairs")[, measure := "exporters"])
  gains <- dst_gains(rbind(dst_check(P$late$x, P$early$tabs, P$early$rows), dst_check(P$early$x, P$late$tabs, P$late$rows))); say("the outside check between the periods")

  # (b) the outside check on the published table, the direct estimate always from the other half of the years
  A <- dst_apart(big, raw); gq <- dst_gains(A$sums); bp <- dst_products_seen(A$products); say("the outside check on the published table's products")
  Q <- dst_beside(big, raw); own <- dst_by_product(Q$x); h <- full(list(Q), sort(intersect(own$good, names(big$sigma)))); a <- col(Q, "gamma_median", h); b <- col(Q, "opt_tariff_median", h); v <- own$response[match(h, own$good)]; say("the direct estimate on them from all years")
  pq <- lapply(Q$tabs, dst_parts, rows = Q$rows); im <- merge(unique(pq$release[, .(importer, good, a = markets)]), unique(pq$direct[, .(importer, good, b = markets)]), by = c("importer", "good"))

  half <- function(x) stats::median(x / (1 + x)); level <- function(q, lab, goods) { a <- col(q, "gamma_median", goods); b <- col(q, "opt_tariff_median", goods); s <- q$fit$spreads; o <- dst_by_product(q$x)[good %in% goods]
    data.table(what = lab, response = stats::median(o$response), g_release = half(a$release), g_direct = half(a$direct), t_release = stats::median(b$release), t_direct = stats::median(b$direct), own = q$own, sd_products = s[["products"]], sd_markets = s[["markets"]], sd_pairs = s[["pairs"]], level_factor = q$fit$level_factor) }
  yr <- vapply(DST_YEARS, paste, "", collapse = "-"); levels <- rbind(level(Q, "published table's, all years", h), level(P$early, paste("2% sample,", yr[["early"]]), g), level(P$late, paste("2% sample,", yr[["late"]]), g))
  z <- list(products = length(g), reading = dst_reading(between[measure %in% c("gamma", "tariff") & what == "direct"]$r, gq[part == "markets"], bp, gains[part == "markets" & what == "difference"], use), between = between, gains = gains,
            published = list(products = length(h), of = of, cells = nrow(im), rows = sum(Q$rows), gains = gq, by_product = bp, products_read = vapply(A$products, nrow, 0L), agree = list(gamma = stats::cor(a$release, a$direct, method = "spearman"), tariff = stats::cor(b$release, b$direct, method = "spearman"), importers = stats::cor(im$a, im$b)), medians = data.table(good = h, response = v, gamma_release = a$release, gamma_direct = a$direct, opt_tariff_release = b$release, opt_tariff_direct = b$direct, sigma = big$sigma[h])), levels = levels)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "analysis/direct_supply_trial.R", early = dirs$early, late = dirs$late, published = if (is_pub) paste0(sub("^.*/resolve/([^/]+)/.*$", "\\1", pin$hf_url), "'s") else paste0("`", pub, "`"), share = share, seed = seed, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), minutes = round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(c(list(meta = meta), z), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- dst_md(z, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); say("done"); cat("\n", paste(L[-(1:4)], collapse = "\n"), "\n\n-> ", md, "\n", sep = "")
}
