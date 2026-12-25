#!/usr/bin/env Rscript
# ===========================================================================
# analysis/sigma_product_census.R  (patch 0178)
#
# analysis/sigma_update_window_census.R asks whether a cell's own updated sigma
# says more about the same cell in the other period than one number for all
# cells does. Under --stage2-moment-window 3 it does not (docs/results/
# sigma_update_window_census_0177.md). Between a value per cell and one value
# for all there is a value per product. Does a product's sigma reproduce?
#
# Read from the sigma profiles of two window runs (<prefix>_sigma_update_pass1.csv:
# ln(sigma - 1) of every cell the update solved, before any shrinkage):
#   1. Products. The product median over a window's cells (at least --min-cells
#      in each window), less that window's median over all cells; Spearman
#      correlation between the windows, products resampled. And the same with
#      different importers in the two windows (200 random halves), which leaves
#      out what a cell carries from one period to the next.
#   2. Prediction. A product's median in one window is predicted by (a) one
#      number, the median of the other products' cells in that window, and (b)
#      that number plus b times the product's deviation in the other window,
#      with b fitted on the other products. Both directions; mean absolute error
#      over products; products resampled. Then the same for single cells (median
#      absolute error), with (c), (b) plus the cell's own deviation from its
#      product in the other window, its weight fitted in the same way.
#   3. Importers, described: the median over an importer's cells of the
#      deviations from their products.
#   4. (patch 0179) K, for --stage2-sigma-target product. A product's own sigma
#      enters with weight n / (n + K), n its solved cells; K is the number of
#      cells at which it and the level count alike. The part of the medians'
#      variance that does not carry over is put down to 1 / n, the part that
#      does is their covariance: K for a window = (V_early + V_late - 2 C) /
#      (mean 1/n_early + mean 1/n_late) / C, and half of that for the full
#      period, which holds twice the years.
#
# RULE (fixed 2026-12-24, before it was run on any BACI window): sigma goes by
# product if the product medians reproduce (Spearman at least 0.50, the bar of
# analysis/product_window_census.R) and (b) predicts them better than (a), the
# goods interval of the gain above zero. A value per cell on top of that needs
# (c) to beat (b) over cells in the same way. Otherwise every cell gets one
# number. Read on runs under --stage2-moment-window 3 only: with products of
# annual changes one-off quantity error makes products' sigmas differ where they
# do not (validation/known_truth_sigma_by_product.R).
#
# Usage (repo root; local, seconds, no EC2; both runs exist after patch 0177's step):
#   Rscript analysis/sigma_product_census.R --early DIR --late DIR [--min-cells 10]
#       [--json results/sigma_product_census.json] [--md docs/results/sigma_product_census.md]
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

#' The solved cells of a run's profile: importer, good, y = ln(sigma - 1).
spc_cells <- function(dir) {
  f <- list.files(dir, pattern = "_country_hs4_sigma_update_pass1\\.csv$", full.names = TRUE); if (length(f) != 1L) stop("expected one *_sigma_update_pass1.csv under ", dir, ", found ", length(f))
  p <- fread(f, colClasses = list(character = c("importer", "good"))); p[status == "ok" & is.finite(sigma) & sigma > 1, .(importer, good, y = log(sigma - 1))]
}

#' Product medians of both windows, each less its window's median over all cells.
spc_products <- function(e, l, min_cells = 10L) {
  g <- function(d) d[, .(m = median(y), n = .N), by = good][n >= min_cells]
  m <- merge(g(e), g(l), by = "good", suffixes = c("_e", "_l")); m[, `:=`(m_e = m_e - median(e$y), m_l = m_l - median(l$y))][]
}

#' Spearman between windows with a percentile interval over products, and the slope of the late median on the early one and back (their mean).
spc_reproduce <- function(m, B = 2000L, seed = 20261015L) {
  if (nrow(m) < 5L) return(list(products = nrow(m), spearman = NA_real_, lo = NA_real_, hi = NA_real_, pearson = NA_real_, b = NA_real_))
  sp <- function(d) suppressWarnings(cor(d$m_e, d$m_l, method = "spearman")); set.seed(seed); bs <- vapply(seq_len(B), function(i) sp(m[sample.int(nrow(m), replace = TRUE)]), numeric(1)); q <- quantile(bs, c(0.025, 0.975), names = FALSE, na.rm = TRUE)
  cv <- cov(m$m_e, m$m_l); list(products = nrow(m), spearman = sp(m), lo = q[1], hi = q[2], pearson = cor(m$m_e, m$m_l), b = mean(c(cv / var(m$m_e), cv / var(m$m_l))), sd_e = sd(m$m_e), sd_l = sd(m$m_l))
}

#' The same correlation with one half of the importers in the early window and the other in the late one, mean over random halves.
spc_across_importers <- function(e, l, min_cells = 10L, halves = 200L, seed = 20261015L) {
  imp <- sort(unique(c(e$importer, l$importer))); set.seed(seed); k <- max(3L, min_cells %/% 2L)
  r <- vapply(seq_len(halves), function(i) { a <- sample(imp, length(imp) %/% 2L); m <- spc_products(e[importer %in% a], l[!importer %in% a], k); if (nrow(m) < 5L) NA_real_ else suppressWarnings(cor(m$m_e, m$m_l, method = "spearman")) }, numeric(1))
  mean(r, na.rm = TRUE)
}

#' (patch 0179) K of the weight n / (n + K), for one window and for the full period; NA where the medians do not carry over.
spc_k <- function(m) {
  cv <- if (nrow(m) < 5L) NA_real_ else cov(m$m_e, m$m_l); if (!isTRUE(cv > 0)) return(list(window = NA_real_, full = NA_real_))
  k <- max(0, (var(m$m_e) + var(m$m_l) - 2 * cv) / (mean(1 / m$n_e) + mean(1 / m$n_l)) / cv); list(window = k, full = k / 2)
}

#' Absolute errors of the three predictors, every product left out of its own fit.
spc_predict <- function(e, l, min_cells = 10L) {
  m <- spc_products(e, l, min_cells); if (nrow(m) < 5L) return(data.table()); cc <- merge(e, l, by = c("importer", "good"), suffixes = c("_e", "_l"))
  one <- function(src, tgt, x, xc, yc) rbindlist(lapply(m$good, function(g) {
    o <- m[good != g]; a <- median(tgt[good != g]$y); lev <- median(src[good != g]$y); from <- src[, .(ms = median(y)), by = good]; to <- tgt[, .(mt = median(y)), by = good]
    z <- merge(o[, .(good)], merge(from, to, by = "good"), by = "good"); b <- cov(z$ms, z$mt) / var(z$ms)
    p <- a + b * (from[good == g]$ms - lev); d <- cc[good != g & good %in% m$good]; d <- merge(merge(d, from, by = "good"), to, by = "good"); w <- cov(d[[xc]] - d$ms, d[[yc]] - d$mt) / var(d[[xc]] - d$ms)
    t <- tgt[good == g]; own <- merge(t, src[good == g, .(importer, ys = y)], by = "importer", all.x = TRUE); dev <- own$ys - from[good == g]$ms; dev[!is.finite(dev)] <- 0
    data.table(good = g, direction = x, med_level = abs(to[good == g]$mt - a), med_product = abs(to[good == g]$mt - p), level = abs(own$y - a), product = abs(own$y - p), cell = abs(own$y - (p + w * dev)), both = is.finite(own$ys), b = b, w = w)
  }))
  rbind(one(e, l, "early->late", "y_e", "y_l"), one(l, e, "late->early", "y_l", "y_e"))
}

#' Importers: medians of the deviations from the product median, between windows (described).
spc_importers <- function(e, l, min_cells = 10L) {
  g <- function(d) { d <- copy(d)[, dev := y - median(y), by = good]; d[, .(m = median(dev), n = .N), by = importer][n >= min_cells] }
  m <- merge(g(e), g(l), by = "importer"); list(importers = nrow(m), spearman = if (nrow(m) >= 5L) suppressWarnings(cor(m$m.x, m$m.y, method = "spearman")) else NA_real_)
}

#' Gain of b over a in mean absolute error, one row per product and direction, products resampled.
spc_boot_mean <- function(a, b, good, B = 2000L, seed = 20261015L) {
  d <- data.table(good, x = a - b)[, .(x = mean(x)), by = good]$x; set.seed(seed); bs <- vapply(seq_len(B), function(i) mean(d[sample.int(length(d), replace = TRUE)]), numeric(1)); q <- quantile(bs, c(0.025, 0.975), names = FALSE); list(gain = mean(d), lo = q[1], hi = q[2])
}

spc_census <- function(e, l, min_cells = 10L, boot, B = 2000L) {
  m <- spc_products(e, l, min_cells); r <- spc_reproduce(m, B); d <- spc_predict(e, l, min_cells)
  if (!nrow(d)) return(list(reproduce = r, reading = "NOT READ"))
  pp <- unique(d[, .(good, direction, med_level, med_product)]); gp <- spc_boot_mean(pp$med_level, pp$med_product, pp$good, B)
  ga <- boot(d$level, d$product, d$good, B = B, seed = 20261015L); dc <- d[both == TRUE]; gc <- boot(dc$product, dc$cell, dc$good, B = B, seed = 20261015L)
  by_product <- isTRUE(r$spearman >= 0.5) && isTRUE(gp$gain > 0) && isTRUE(gp$lo > 0); by_cell <- by_product && isTRUE(gc$gain > 0) && isTRUE(gc$lo > 0)
  list(reproduce = r, k = spc_k(m), across_importers = spc_across_importers(e, l, min_cells), importers = spc_importers(e, l, min_cells), cells = list(early = nrow(e), late = nrow(l)), level = list(early = 1 + exp(median(e$y)), late = 1 + exp(median(l$y))),
       errors = list(products_level = mean(pp$med_level), products_product = mean(pp$med_product), level = median(d$level), product = median(d$product), level_common = median(dc$level), product_common = median(dc$product), cell_common = median(dc$cell)), b = mean(d[, .(b = b[1]), by = .(good, direction)]$b), w = mean(d[, .(w = w[1]), by = .(good, direction)]$w),
       gain_product = gp, gain_product_over_cells = ga, gain_cell = gc, products = m[], reading = if (by_cell) "BY PRODUCT AND CELL" else if (by_product) "BY PRODUCT" else "ONE NUMBER")
}

spc_md <- function(x, meta) {
  f <- function(v, d = 3) ifelse(is.na(v), "--", formatC(v, digits = d, format = "f")); r <- x$reproduce; ci <- function(g) sprintf("%s [%s, %s]", f(g$gain, 4), f(g$lo, 4), f(g$hi, 4)); q <- quantile(1 + exp(log(mean(unlist(x$level)) - 1) + (x$products$m_e + x$products$m_l) / 2), c(0.1, 0.5, 0.9), names = FALSE)
  c("# Does sigma differ by product? (patch 0178)", "",
    sprintf("Profiles of `%s` and `%s`; %s and %s cells with a solved sigma, medians %s and %s; rev %s, %s. Definitions and the rule: the header of `analysis/sigma_product_census.R`.", meta$early, meta$late, format(x$cells[["early"]], big.mark = ","), format(x$cells[["late"]], big.mark = ","), f(x$level[["early"]]), f(x$level[["late"]]), meta$git_rev, meta$timestamp), "",
    sprintf("**Reading: %s.** Product medians of ln(sigma - 1) correlate between the two periods at %s [%s, %s] (Spearman, %d products with at least %d cells in each period); with different importers in the two periods at %s.", x$reading, f(r$spearman, 2), f(r$lo, 2), f(r$hi, 2), r$products, meta$min_cells, f(x$across_importers, 2)), "",
    "| predictor of ln(sigma - 1) in the other period | mean absolute error, product medians | median absolute error, single cells | of them, solved in both periods |", "|---|---|---|---|",
    sprintf("| one number | %s | %s | %s |", f(x$errors$products_level), f(x$errors$level), f(x$errors$level_common)), sprintf("| the product's (weight %s) | %s | %s | %s |", f(x$b, 2), f(x$errors$products_product), f(x$errors$product), f(x$errors$product_common)),
    sprintf("| the product's and the cell's own (weight of its own %s) | -- | -- | %s |", f(x$w, 2), f(x$errors$cell_common)), "",
    sprintf("Gain of the product over one number, products resampled: %s for product medians, %s for single cells. Of the cell over its product: %s.", ci(x$gain_product), ci(x$gain_product_over_cells), ci(x$gain_cell)), "",
    sprintf("The products' sigma, mean of the two periods, at the 10th, 50th and 90th percentile: %s, %s and %s (unshrunk). Importers, deviations from the product median: Spearman %s over %d importers (described).", f(q[1], 2), f(q[2], 2), f(q[3], 2), f(x$importers$spearman, 2), x$importers$importers), "",
    if (is.finite(x$k$full)) c(sprintf("K, for `--stage2-sigma-target product` (patch 0179): %s for one of these windows, **%s for the full period**. A product with n solved cells then takes n / (n + K) of its own sigma and the rest from the level: %s with 50 cells, %s with 150.", f(x$k$window, 1), f(x$k$full, 1), f(50 / (50 + x$k$full), 2), f(150 / (150 + x$k$full), 2)), ""),
    "What moves a product's estimate alike in both periods reproduces as well. In worlds whose products do not differ in sigma the update finds next to no difference under these moments, and a large one with products of annual changes (`docs/results/known_truth_sigma_by_product.md`).")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  de <- get_arg("--early"); dl <- get_arg("--late"); if (is.null(de) || is.null(dl)) stop("usage: Rscript analysis/sigma_product_census.R --early DIR --late DIR [--min-cells 10] [--json F] [--md F]")
  k <- as.integer(get_arg("--min-cells", "10")); json <- get_arg("--json", file.path(root, "results/sigma_product_census.json")); md <- get_arg("--md", file.path(root, "docs/results/sigma_product_census.md"))
  u <- new.env(); sys.source(file.path(root, "R/utils_general.R"), envir = u); x <- spc_census(spc_cells(de), spc_cells(dl), k, u$paired_gain_cluster_boot)
  if (identical(x$reading, "NOT READ")) stop("fewer than five products with at least ", k, " solved cells in both windows")
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "analysis/sigma_product_census.R", early = de, late = dl, min_cells = k, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(c(list(meta = meta), x), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); writeLines(enc2utf8(spc_md(x, meta)), md, useBytes = TRUE)
  cat(sprintf("sigma by product: %s | product medians between periods %.2f [%.2f, %.2f] over %d products, across importers %.2f | product medians' error: one number %.3f, the product's %.3f, gain %.3f [%.3f, %.3f] | single cells: gain %.4f [%.4f, %.4f], the cell's own on top %.4f [%.4f, %.4f] | K for the full period %.1f -> %s\n", x$reading, x$reproduce$spearman, x$reproduce$lo, x$reproduce$hi, x$reproduce$products, x$across_importers,
              x$errors$products_level, x$errors$products_product, x$gain_product$gain, x$gain_product$lo, x$gain_product$hi, x$gain_product_over_cells$gain, x$gain_product_over_cells$lo, x$gain_product_over_cells$hi, x$gain_cell$gain, x$gain_cell$lo, x$gain_cell$hi, x$k$full, md))
}
