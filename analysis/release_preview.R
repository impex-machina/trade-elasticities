#!/usr/bin/env Rscript
# ===========================================================================
# analysis/release_preview.R  (patch 0179)
#
# The two ways to release a repaired sigma (docs/next_session_queue.md, (e),
# step 12), product by product, on the products of a sample run:
#   published  the current table;
#   a          the new moments in all of Stage 2: every gamma estimated again,
#              then one sigma per product;
#   b          sigma alone: the published gammas beside the same sigmas.
# a and b are tables scripts/apply_sigma_track.R writes (or a run's folder).
# Per product, over published rows: the median sigma of its cells, the median
# gamma of its directly estimated rows and the median opt_tariff of its cells.
# Then, for a and b against the published table: how the products rank
# (Spearman), the median product's ratio, and the share of rows whose gamma is
# imputed (Tier 3), by rows and by trade. Described; there is no rule here.
#
# Usage (repo root; seconds):
#   Rscript analysis/release_preview.R --a FILE.rds --b FILE.rds [--published data/derived/stage2b]
#       [--md docs/results/release_preview_2pct.md]
# ===========================================================================

suppressPackageStartupMessages(library(data.table))

# the HS 1992 headings of the 2% sample (--product-seed 20260926), shortened; another product shows its code alone
RPV_NAMES <- c(`0803` = "bananas", `2201` = "mineral water", `2202` = "soft drinks", `2812` = "halides of non-metals", `2817` = "zinc oxide", `2901` = "acyclic hydrocarbons", `2905` = "acyclic alcohols", `2917` = "polycarboxylic acids",
               `3201` = "vegetable tanning extracts", `3307` = "shaving and toilet preparations", `3404` = "artificial waxes", `4302` = "dressed furskins", `4504` = "agglomerated cork", `5209` = "heavy cotton fabrics", `5303` = "jute and bast fibres",
               `5404` = "synthetic monofilament", `5702` = "woven carpets", `5705` = "other carpets", `7321` = "stoves and cookers", `7325` = "cast iron articles", `8432` = "soil machinery", `8433` = "harvesting machinery", `9018` = "medical instruments",
               `9109` = "clock movements", `9111` = "watch cases")

#' Product medians of a table's published rows, keyed by the HS code as a number, and its imputed shares over the products in `goods`.
rpv_products <- function(tab, goods = NULL) {
  x <- as.data.table(tab); if ("trim_reason" %in% names(x)) x <- x[is.na(trim_reason)]; x <- x[, .(importer = as.integer(importer), good = as.integer(good), sigma, gamma, tier, convergence, opt_tariff, avg_trade)]
  if (!is.null(goods)) x <- x[good %in% goods]; cells <- x[, .(sigma = sigma[1L], ot = opt_tariff[1L]), by = .(good, importer)]
  g <- x[tier < 3 & convergence >= 0 & is.finite(gamma) & gamma > 0, .(gamma = stats::median(gamma)), by = good]
  p <- merge(cells[, .(cells = .N, sigma = stats::median(sigma), opt_tariff = stats::median(ot, na.rm = TRUE)), by = good], g, by = "good", all.x = TRUE)[order(good)]
  list(products = p, imputed_rows = mean(x$tier >= 3), imputed_trade = sum(x$avg_trade[x$tier >= 3], na.rm = TRUE) / sum(x$avg_trade, na.rm = TRUE))
}

#' One way against the published table, over products.
rpv_against <- function(pub, new) {
  m <- merge(pub$products, new$products, by = "good", suffixes = c("_p", "_n")); r <- function(k) { a <- m[[paste0(k, "_p")]]; b <- m[[paste0(k, "_n")]]; ok <- is.finite(a) & is.finite(b); c(rank = suppressWarnings(stats::cor(a[ok], b[ok], method = "spearman")), ratio = stats::median(b[ok] / a[ok])) }
  list(gamma = r("gamma"), opt_tariff = r("opt_tariff"), sigma = c(p = stats::median(m$sigma_p), n = stats::median(m$sigma_n), lo = min(m$sigma_n), hi = max(m$sigma_n)))
}

rpv_md <- function(P, A, B, meta) {
  f <- function(x, d = 2) ifelse(is.finite(x), formatC(x, digits = d, format = "f"), "--"); pc <- function(x) sprintf("%.1f%%", 100 * x); m <- Reduce(function(x, y) merge(x, y, by = "good", all = TRUE), list(P$products, setNames(A$products[, .(good, sigma, gamma, opt_tariff)], c("good", "sa", "ga", "ta")), setNames(B$products[, .(good, sigma, gamma, opt_tariff)], c("good", "sb", "gb", "tb"))))[order(-sa)]
  code <- sprintf("%04d", m$good); nm <- RPV_NAMES[code]; a <- rpv_against(P, A); b <- rpv_against(P, B)
  line <- function(z, w, lab) sprintf("| %s | %s (%s to %s) | %s | %s | %s | %s | %s | %s |", lab, f(z$sigma[["n"]]), f(z$sigma[["lo"]]), f(z$sigma[["hi"]]), f(z$gamma[["ratio"]]), f(z$gamma[["rank"]]), f(z$opt_tariff[["ratio"]]), f(z$opt_tariff[["rank"]]), pc(w$imputed_rows), pc(w$imputed_trade))
  c("# The two ways to release, product by product (patch 0179)", "", sprintf("Published `%s`; (a) the new moments in all of Stage 2, `%s`; (b) the published gammas beside the new sigma, `%s`. %d products; rev %s, %s. Definitions: the header of `analysis/release_preview.R`.", meta$published, meta$a, meta$b, nrow(m), meta$git_rev, meta$timestamp), "",
    "| | sigma, median product (range) | gamma, new / published | rank with published | opt_tariff, new / published | rank with published | imputed rows | of trade |", "|---|---|---|---|---|---|---|---|",
    sprintf("| published | %s (%s to %s) | | | | | %s | %s |", f(a$sigma[["p"]]), f(min(P$products$sigma)), f(max(P$products$sigma)), pc(P$imputed_rows), pc(P$imputed_trade)), line(a, A, "(a)"), line(b, B, "(b)"), "",
    "| HS4 | | cells | sigma: published | (a) | (b) | gamma: published, (b) | (a) | opt_tariff: published | (a) | (b) |", "|---|---|---|---|---|---|---|---|---|---|---|",
    sprintf("| %s | %s | %d | %s | %s | %s | %s | %s | %s | %s | %s |", code, ifelse(is.na(nm), "", nm), m$cells, f(m$sigma), f(m$sa), f(m$sb), f(m$gamma), f(m$ga), f(m$opt_tariff), f(m$ta), f(m$tb)), "",
    "Products are sorted by their sigma in (a). Medians over published rows: sigma and opt_tariff over cells, gamma over directly estimated rows.")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  pa <- get_arg("--a"); pb <- get_arg("--b"); pp <- get_arg("--published", file.path(root, "data/derived/stage2b")); md <- get_arg("--md", file.path(root, "docs/results/release_preview_2pct.md"))
  if (is.null(pa) || is.null(pb)) stop("usage: Rscript analysis/release_preview.R --a FILE.rds --b FILE.rds [--published DIR] [--md F]")
  pick <- function(p) { if (dir.exists(p)) { f <- list.files(p, pattern = "_country_hs4_fixed_sigma\\.rds$", full.names = TRUE); if (length(f) != 1L) stop("expected one Stage-2b table in ", p, ", found ", length(f)); p <- f }; if (!file.exists(p)) stop("no table at ", p); readRDS(p) }
  a <- pick(pa); goods <- unique(as.integer(a$good)); A <- rpv_products(a); B <- rpv_products(pick(pb), goods); P <- rpv_products(pick(pp), goods)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); meta <- list(published = basename(pp), a = pa, b = pb, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  L <- rpv_md(P, A, B, meta); dir.create(dirname(md), recursive = TRUE, showWarnings = FALSE); writeLines(enc2utf8(L), md, useBytes = TRUE); cat(L[-(1:2)], sep = "\n"); cat(sprintf("\nWritten: %s\n", md))
}
