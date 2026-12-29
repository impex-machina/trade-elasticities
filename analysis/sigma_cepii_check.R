#!/usr/bin/env Rscript
# ===========================================================================
# analysis/sigma_cepii_check.R  (patch 0181)
#
# Is it substitution that differs between products? A product's sigma comes
# back in other years and with other importers (analysis/sigma_product_census.R),
# which shows that products differ, not in what. CEPII's product-level trade
# elasticities (Fontagne, Guimbard and Orefice 2022, Journal of International
# Economics 137) are identified from tariffs, not from the moments used here.
#
# RULE (docs/next_session_queue.md, (e), step 13; fixed 2026-12-24, before
# either side was looked at). On the products of the full-data run whose HS4 code
# is in both: the Spearman correlation between the products' sigma and CEPII's
# elasticity in absolute value. SUBSTITUTION if it is positive and its 95%
# interval, products resampled, lies above zero: the release text may then read a
# product's sigma as its ease of substitution relative to other products.
# Otherwise REPRODUCES ONLY: the text says that products' sigmas reproduce, and
# no more. Described: the same for the published table's product medians, and for
# the products with CEPII's own estimate throughout.
#
# The file: the HS 4-digit data set of the authors' project page
# (https://sites.google.com/view/product-level-trade-elasticity; its "Dataset HS
# 4-digit classification" is final_tariff_HS4.dta, a Stata file) or CEPII's ProTEE
# (HS6; the mean over an HS4 code's lines).
# Both are in HS 2007 and this data set is in HS 1992; codes are matched as they
# are, and a heading whose content changed in between adds noise, not direction.
# CEPII replaces an elasticity that is positive or not significant by the mean of
# its HS4 code and flags it (columns zero, positive). The HS4 file has HS4,
# epsilon_HS4 and the flags zero, positive and missing (read 2026-12-26); a line
# with any flag set does not count as CEPII's own estimate.
#
# Usage (repo root; seconds):
#   Rscript analysis/sigma_cepii_check.R --cepii FILE.csv --table FILE.rds [--published data/derived/stage2b]
#       [--code-col NAME --elasticity-col NAME] [--json results/sigma_cepii_check.json] [--md docs/results/sigma_cepii_check.md]
# --table: a table with one sigma per product (scripts/apply_sigma_track.R).
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

#' CEPII's file as one row per HS4 code: the elasticity in absolute value and the share of its lines that are CEPII's own estimates.
scc_read <- function(path, code_col = NULL, elasticity_col = NULL) {
  d <- if (grepl("[.]dta$", path, ignore.case = TRUE)) as.data.table(haven::read_dta(path)) else fread(path, showProgress = FALSE); low <- tolower(gsub("[^A-Za-z0-9]", "", names(d)))
  first <- function(x) paste(utils::head(format(x), 3L), collapse = " ")
  pick <- function(given, pattern, what) {
    i <- if (!is.null(given)) match(given, names(d)) else which(grepl(pattern, low) & !grepl("(se|sd|std|err|pval|tstat|low|upp|lb|ub)$", low))   # patch 0182: not a standard error beside it
    if (length(i) != 1L || is.na(i)) stop("cannot tell the ", what, " among the columns; pass ", if (what == "code") "--code-col" else "--elasticity-col", " NAME.\n", paste0("  ", names(d), ": ", vapply(d, first, ""), collapse = "\n"), call. = FALSE); i }
  ic <- pick(code_col, "^(hs|hs[46]|hs[46]?digits?|hs[0-9]*(code|2007|rev.*)?|code|product|productcode)$", "code"); ie <- pick(elasticity_col, "^(sigma|epsilon|eps|elast.*|tradeelast.*|coef.*|beta|btariff|tariff)(hs[46])?$", "elasticity")
  code <- suppressWarnings(as.integer(as.character(d[[ic]]))); el <- abs(suppressWarnings(as.numeric(d[[ie]]))); fl <- rep(FALSE, nrow(d)); for (k in which(low %in% c("zero", "positive", "missing"))) fl <- fl | (d[[k]] %in% c(1, "1", TRUE))
  ok <- is.finite(code) & is.finite(el) & el > 0; if (!any(ok)) stop("no elasticity read from ", path); six <- max(code[ok]) > 9999L
  list(digits = if (six) 6L else 4L, hs4 = data.table(good = if (six) code[ok] %/% 100L else code[ok], e = el[ok], own = !fl[ok])[, .(elasticity = mean(e), lines = .N, own = mean(own)), by = good])
}

#' A table's product medians of sigma over published cells.
scc_products <- function(tab) { x <- as.data.table(tab); if ("trim_reason" %in% names(x)) x <- x[is.na(trim_reason)]; unique(x[, .(importer, good = as.integer(as.character(good)), sigma)])[, .(cells = .N, sigma = stats::median(sigma)), by = good] }

#' Spearman between the products' sigma and the elasticity, with a bootstrap over products.
scc_compare <- function(p, cepii, draws = 4000L, seed = 20261225L) {
  m <- merge(p, cepii, by = "good"); n <- nrow(m); if (n < 10L) return(list(products = n, spearman = NA_real_, lo = NA_real_, hi = NA_real_)); r <- function(i) suppressWarnings(stats::cor(m$sigma[i], m$elasticity[i], method = "spearman")); set.seed(seed)
  b <- stats::quantile(replicate(draws, r(sample.int(n, replace = TRUE))), c(0.025, 0.975), names = FALSE, na.rm = TRUE); list(products = n, spearman = r(seq_len(n)), lo = b[1], hi = b[2])
}

scc_reading <- function(z) if (!is.finite(z$spearman)) "NOT READ" else if (z$spearman > 0 && z$lo > 0) "SUBSTITUTION" else "REPRODUCES ONLY"

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  pc <- get_arg("--cepii"); pt <- get_arg("--table"); pp <- get_arg("--published", file.path(root, "data/derived/stage2b")); json <- get_arg("--json", file.path(root, "results/sigma_cepii_check.json")); md <- get_arg("--md", file.path(root, "docs/results/sigma_cepii_check.md"))
  if (is.null(pc) || is.null(pt)) stop("usage: Rscript analysis/sigma_cepii_check.R --cepii FILE.csv --table FILE.rds [--published DIR] [--json F] [--md F]")
  pick <- function(p) { if (dir.exists(p)) { f <- list.files(p, pattern = "_country_hs4_fixed_sigma\\.rds$", full.names = TRUE); if (length(f) != 1L) stop("expected one Stage-2b table in ", p, ", found ", length(f)); p <- f }; if (!file.exists(p)) stop("no table at ", p); sys.source(file.path(root, "R/country_table.R"), envir = environment()); read_country_table(p) }
  ce <- scc_read(pc, get_arg("--code-col"), get_arg("--elasticity-col")); new <- scc_products(pick(pt)); main <- scc_compare(new, ce$hs4); r <- scc_reading(main); own <- scc_compare(new, ce$hs4[own == 1]); pub <- if (file.exists(pp)) scc_compare(scc_products(pick(pp))[good %in% new$good], ce$hs4) else NULL
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); meta <- list(script = "analysis/sigma_cepii_check.R", cepii = basename(pc), digits = ce$digits, table = basename(pt), git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE); write_json(list(meta = meta, reading = r, products = main, own_estimates = own, published = pub), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  f <- function(z) if (is.null(z) || !is.finite(z$spearman)) "--" else sprintf("%.2f [%.2f, %.2f]", z$spearman, z$lo, z$hi)
  writeLines(enc2utf8(c("# Products' sigma against CEPII's tariff-based elasticities (patch 0181)", "", sprintf("Products' sigma from `%s`; CEPII's elasticities from `%s` (HS%d%s); rev %s, %s. The rule: the header of `analysis/sigma_cepii_check.R`.", meta$table, meta$cepii, ce$digits, if (ce$digits == 6L) ", the mean over an HS4 code's lines" else "", rev, meta$timestamp), "",
    sprintf("**%s.** Over %s products the Spearman correlation is %s.", r, format(main$products, big.mark = ","), f(main)), "", "| products' sigma | products | Spearman with CEPII, 95% interval |", "|---|---|---|", sprintf("| new | %d | %s |", main$products, f(main)),
    if (own$products != main$products) sprintf("| new, products with CEPII's own estimate throughout | %d | %s |", own$products, f(own)), if (!is.null(pub)) sprintf("| published table, product medians | %d | %s |", pub$products, f(pub)))), md, useBytes = TRUE)
  cat(sprintf("products' sigma and CEPII's elasticities: %s | Spearman %s over %d products%s -> %s\n", r, f(main), main$products, if (is.null(pub)) "" else paste0("; published medians ", f(pub)), md))
}
