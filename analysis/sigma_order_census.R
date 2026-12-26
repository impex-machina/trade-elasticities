#!/usr/bin/env Rscript
# ===========================================================================
# analysis/sigma_order_census.R  (patch 0182)
#
# v0.16.0's order of products by sigma goes with two outside orders of how
# easily products are substituted, and less closely than v0.15.0's did
# (docs/results/sigma_cepii_check.md). Did the new moments take out error that
# looked like substitution, or something about substitution?
#
# Outside orders:
#   cepii   CEPII's trade elasticity in absolute value (analysis/sigma_cepii_check.R);
#   rauch   the share of a product's HS6 lines that are traded on an exchange or
#           have a reference price (Rauch 1999, conservative classes, by way of
#           SITC Rev. 2; the tables hs0_sitc2 and sitc2_rauch of the R package
#           concordance, github.com/insongkim/concordance).
# error_share: the part of a product's annual unit-value variance that the new
# moments do not count (analysis/unit_value_error_by_product.R).
#
# RULE (fixed 2026-12-26, before any product's error share had been looked at).
# Rank correlations over products, products resampled (4,000 draws); "given the
# error share" is the partial rank correlation.
#   ERROR  if for both outside orders (i) the error share goes with it
#          negatively, interval below zero, and (ii) given the error share the
#          old sigma does not go with it more than the new one: the interval of
#          new less old reaches zero or lies above it;
#   LOST   if for both, given the error share, the old one goes with it more
#          than the new one, the interval of new less old below zero;
#   MIXED  otherwise.
# ERROR: v0.15.0's order was partly the order of the products' unit-value error,
# and v0.16.0's sigma stands. LOST: products' sigma should not be the main column.
#
# Usage (repo root; seconds):
#   Rscript analysis/sigma_order_census.R --cepii final_tariff_HS4.dta --concordance DIR [--preview docs/results/release_preview_v0160.csv]
#       [--error docs/results/unit_value_error_by_product.csv] [--json results/sigma_order_census.json] [--md docs/results/sigma_order_census.md]
# --concordance: a clone of that package. Neither file is in this repository.
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

soc_rank <- function(a, b) stats::cor(rank(a), rank(b))
#' Rauch's classes by HS4 code (HS 1992). @param con SITC Rev. 2 codes with the class CON (w exchange, r reference price, n differentiated); @param hs HS6 to SITC.
soc_rauch <- function(hs, con) {
  h <- merge(as.data.table(hs)[, .(good = HS0_4d, SITC2 = SITC2_4d)], as.data.table(con)[, .(SITC2, CON)], by = "SITC2")[!is.na(CON)]
  h[, .(homogeneous = mean(CON %in% c("w", "r")), exchange = mean(CON == "w")), by = good][, class := fifelse(exchange > 0.5, "exchange-traded", fifelse(homogeneous > 0.5, "reference price", fifelse(homogeneous == 0, "differentiated", "mixed")))][]
}
#' Rank correlation of a with b given g.
soc_partial <- function(a, b, g) { ra <- rank(a); rb <- rank(b); rg <- rank(g); r1 <- stats::cor(ra, rb); r2 <- stats::cor(ra, rg); r3 <- stats::cor(rb, rg); (r1 - r2 * r3) / sqrt((1 - r2^2) * (1 - r3^2)) }

#' One outside order against the old and the new sigma and the error share. @param d columns old, new, err, y.
soc_one <- function(d, draws = 4000L, seed = 20261226L) {
  d <- d[is.finite(old) & is.finite(new) & is.finite(err) & is.finite(y)]; n <- nrow(d); if (n < 50L) return(NULL)
  st <- function(z) c(old = soc_rank(z$old, z$y), new = soc_rank(z$new, z$y), diff = NA, err = soc_rank(z$err, z$y), old_given = soc_partial(z$old, z$y, z$err), new_given = soc_partial(z$new, z$y, z$err), diff_given = NA)
  fill <- function(v) { v["diff"] <- v["new"] - v["old"]; v["diff_given"] <- v["new_given"] - v["old_given"]; v }
  e <- fill(st(d)); set.seed(seed); b <- replicate(draws, fill(st(d[sample.int(n, replace = TRUE)]))); q <- apply(b, 1L, stats::quantile, c(0.025, 0.975), names = FALSE)
  c(list(products = n), stats::setNames(lapply(names(e), function(k) list(est = e[[k]], lo = q[1, k], hi = q[2, k])), names(e)))
}

#' At face value: do the products' differences bring ln sigma closer to ln |elasticity| than one number does? skill = 1 - var(ln|e| - ln sigma) / var(ln|e|).
soc_face <- function(d, draws = 4000L, seed = 20261226L) {
  d <- d[is.finite(new) & is.finite(old) & y > 0]; st <- function(z) c(skill_old = 1 - stats::var(log(z$y) - log(z$old)) / stats::var(log(z$y)), skill_new = 1 - stats::var(log(z$y) - log(z$new)) / stats::var(log(z$y)), slope_old = stats::cov(log(z$y), log(z$old)) / stats::var(log(z$old)), slope_new = stats::cov(log(z$y), log(z$new)) / stats::var(log(z$new)))
  e <- st(d); set.seed(seed); q <- apply(replicate(draws, st(d[sample.int(nrow(d), replace = TRUE)])), 1L, stats::quantile, c(0.025, 0.975), names = FALSE); stats::setNames(lapply(names(e), function(k) list(est = e[[k]], lo = q[1, k], hi = q[2, k])), names(e))
}

soc_reading <- function(z) {
  if (length(z) < 2L || any(vapply(z, is.null, logical(1)))) return("NOT READ")
  if (all(vapply(z, function(s) s$err$hi < 0 && s$diff_given$hi >= 0, logical(1)))) "ERROR" else if (all(vapply(z, function(s) s$diff_given$hi < 0, logical(1)))) "LOST" else "MIXED"
}

soc_md <- function(z, r, extra, meta) {
  f <- function(s) sprintf("%.2f [%.2f, %.2f]", s$est, s$lo, s$hi); fs <- function(s) sprintf("%+.2f [%+.2f, %+.2f]", s$est, s$lo, s$hi); nm <- c(cepii = "CEPII's elasticity, absolute value", rauch = "Rauch: share exchange-traded or reference-priced")
  c("# The order of products by sigma, old and new, against two outside orders (patch 0182)", "", sprintf("Products' sigma of v0.15.0 (`old`) and v0.16.0 (`new`) from `%s`; rev %s, %s. Definitions and the rule: the header of `analysis/sigma_order_census.R`.", meta$preview, meta$git_rev, meta$timestamp), "",
    sprintf("**%s.** %s", r, c(ERROR = "The products' unit-value error goes with both outside orders, and given it v0.15.0's sigma goes with them no more than v0.16.0's.", LOST = "Given the products' unit-value error v0.15.0's sigma still goes with both outside orders more than v0.16.0's.", MIXED = "The two outside orders do not give one answer.", `NOT READ` = "An outside order is missing.")[[r]]), "",
    "Rank correlations over products, 95% intervals with the products resampled:", "", "| outside order | products | old | new | new less old | error share | old, given the error share | new, given it | new less old, given it |", "|---|---|---|---|---|---|---|---|---|",
    vapply(names(z), function(k) { s <- z[[k]]; sprintf("| %s | %s | %s | %s | %s | %s | %s | %s | %s |", nm[[k]], format(s$products, big.mark = ","), f(s$old), f(s$new), fs(s$diff), fs(s$err), f(s$old_given), f(s$new_given), fs(s$diff_given)) }, ""), "",
    sprintf("Error share of the annual unit-value variance: %.2f, %.2f and %.2f at the 10th, 50th and 90th percentile of the products. Its rank correlation with v0.15.0's sigma is %+.2f and with v0.16.0's %+.2f; the two sigmas' own is %.2f. The products' ln(sigma - 1) has an s.d. of %.2f in v0.15.0 and of %.2f in v0.16.0.", extra$q[1], extra$q[2], extra$q[3], extra$err_old, extra$err_new, extra$old_new, extra$spread_old, extra$spread_new), "",
    "By Rauch's classes, median over products:", "", "| class | products | error share | sigma, v0.15.0 | sigma, v0.16.0 | CEPII |", "|---|---|---|---|---|---|", sprintf("| %s | %d | %.2f | %.2f | %.2f | %.1f |", extra$cls$cls, extra$cls$n, extra$cls$err, extra$cls$old, extra$cls$new, extra$cls$cepii), "",
    sprintf("The two outside orders go with each other at %.2f.", extra$cepii_rauch), "",
    sprintf("Described: do the products' differences, taken at face value, bring sigma closer to CEPII's elasticities than one number for all does (share of the variance of ln|e| explained; below zero: further away)? v0.16.0 %s, v0.15.0 %s. Slope of ln|e| on ln sigma, 1 if the differences have the right size: %s and %s.", fs(extra$face$skill_new), fs(extra$face$skill_old), f(extra$face$slope_new), f(extra$face$slope_old)))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  pc <- get_arg("--cepii"); ra <- get_arg("--concordance"); pv <- get_arg("--preview", file.path(root, "docs/results/release_preview_v0160.csv")); er <- get_arg("--error", file.path(root, "docs/results/unit_value_error_by_product.csv"))
  json <- get_arg("--json", file.path(root, "results/sigma_order_census.json")); md <- get_arg("--md", file.path(root, "docs/results/sigma_order_census.md")); if (is.null(pc) || is.null(ra)) stop("usage: Rscript analysis/sigma_order_census.R --cepii FILE --concordance DIR")
  ce <- new.env(); sys.source(file.path(root, "analysis/sigma_cepii_check.R"), envir = ce); cp <- ce$scc_read(pc)$hs4
  int <- function(x) as.integer(as.character(x)); x <- fread(pv)[, .(good = int(good), old = sigma, new = sigma_a)]; e <- fread(er)[, .(good = int(good), err = error_share)]; ld <- function(n) { v <- new.env(); load(file.path(ra, "data", paste0(n, ".RData")), envir = v); get(ls(v)[1], envir = v) }; h <- soc_rauch(ld("hs0_sitc2"), ld("sitc2_rauch"))[, .(good = int(good), hom = homogeneous, cls = class)]
  x <- merge(x, e, by = "good"); z <- list(cepii = soc_one(merge(x, cp[, .(good, y = elasticity)], by = "good")), rauch = soc_one(merge(x, h[, .(good, y = hom)], by = "good"))); r <- soc_reading(z)
  w <- merge(x, h, by = "good"); extra <- list(q = unname(stats::quantile(x$err, c(.1, .5, .9))), spread_old = stats::sd(log(x$old - 1)), spread_new = stats::sd(log(x$new - 1)), err_old = soc_rank(x$err, x$old), err_new = soc_rank(x$err, x$new), old_new = soc_rank(x$old, x$new), cls = merge(w, cp[, .(good, ce = elasticity)], by = "good", all.x = TRUE)[, .(n = .N, err = median(err), old = median(old), new = median(new), cepii = median(ce, na.rm = TRUE)), by = cls][order(-new)],
    cepii_rauch = merge(h, cp, by = "good")[, soc_rank(hom, elasticity)], face = soc_face(merge(x, cp[, .(good, y = elasticity)], by = "good")))
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); meta <- list(script = "analysis/sigma_order_census.R", preview = basename(pv), error = basename(er), cepii = basename(pc), git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, reading = r, orders = z, described = extra), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- soc_md(z, r, extra, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); cat(L[5:length(L)], sep = "\n"); cat("\n->", md, "\n")
}
