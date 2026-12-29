#!/usr/bin/env Rscript
# ============================================================================
# analysis/product_summary.R  (patch 0127; published form patch 0128)
#
# A product-level (HS4) companion to the Stage-2b table. At known truth the
# pipeline recovers differences between products (reading R4a: the products'
# median gamma at r = 0.88 / 0.91, their opt_tariff at 0.89), weakly those
# between importers within a product, and not those between exporters within
# a cell (R1, R4b) -- so the product level is where the published estimates
# carry information. One row per HS4 good:
#   n_cells, n_rows, n_rows_estimated   published (importer, good) cells, rows,
#                                       directly estimated rows
#   trade                               sum of avg_trade over published rows
#   substitution_elasticity             (since v0.16.1, patch 0188) the product's sigma, under the name of
#                                       the main table's column; for a table with one sigma per product
#   supply_elasticity_median            (since v0.16.1) 1 / gamma_median. A product has no one demand
#                                       elasticity: that depends on the exporter's share of the market
#   gamma_median                        median gamma over directly estimated rows
#   opt_tariff_median                   median over cells of the cell's opt_tariff
#   opt_tariff_total_median             (since v0.11.3) the same for opt_tariff_total
#   sigma_median                        median over cells of the published sigma; since v0.16.0 every
#                                       cell of a product carries the same one
#   sigma_cells, sigma_weight           (since v0.16.0, patch 0182) the importers with a solved sigma
#                                       behind it, n, and the weight of their median against the
#                                       common level, n / (n + K)
#   share_cells_own_sigma               (v0.11.1 to v0.15.0) cells whose sigma is their own value rather
#                                       than the one level / fallback (sigma_is_cell_specific(), patch 0163)
# (patch 0196) Since v0.17.0 it is published in two files, as the country table is (R/country_table.R):
# the product table itself, without the supply side, and _product_supply_for_comparison.csv with
# supply_elasticity_median, opt_tariff_median, opt_tariff_total_median, gamma_median and n_rows_estimated.
# In the first n_cells, n_rows and trade count every row of the main country table, also those whose gamma
# the trim flagged; product_summary(), which compares runs, still counts the published ones only.
# (patch 0128) No interval columns. Patch 0127 bootstrapped the product median
# over importers; on the shipped table those intervals were about +-0.5% wide
# (median ln(hi / lo) 0.011) because every importer's gamma for a product sits
# near the same product prior, and resampling importers never touches the
# prior -- the main source of a product's uncertainty. The census instead
# reports how far a product's median moves between the halves (the level gap).
# (patch 0130) Those halves are NOT independent for the product prior: the
# odd/even (--t-parity) runs of the 2% subsample re-estimated Stage 2b only, with
# the full-panel Stage 1 and Stage-2a tables, and the period runs re-estimated
# Stage 2a and 2b on the full-panel Stage 1 (hash check, patch 0130), so the
# correlations and the gap measure how little a product's median depends on the
# Stage-2 data given that Stage 1. The independent test is
# analysis/product_window_census.R (each period's own Stage 1, 2a and 2b).
# sigma differs little across products: one global value (the fallback, 2.47)
# predicts a cell's other-period sigma better than the cell's own estimate
# (docs/results/sigma_eb_period_census_v0110.md).
# (patch 0163) share_cells_own_sigma tested `sigma_source == "estimated"`. Since
# v0.12.0 that label is left on the few cells that keep a Stage-1 sigma (cells
# with no fitted exporter), while a cell's own sigma is the shrunk Stage-2
# update ("updated_import_shrunk"): the v0.12.0 product table therefore carries
# a share of 0 for nearly every product (median 0, p90 0.014) although 97% of
# rows have a cell-specific sigma. The column now counts the cells whose label
# says the sigma is the cell's own -- the update or a Stage-1 estimate -- and
# not the level ("updated_level") or the fallback ("fallback_*"); on a table
# through v0.11.4 the two definitions coincide. The published v0.12.0 file
# keeps the old values until the table is rebuilt and re-released.
#
# Before the table is published, its reproducibility is measured on the 2%
# product subsample runs of the shipped configuration (patch 0119): the
# odd-year and even-year halves (within a period) and, as information, the
# 1995-2009 and 2010-2024 windows (across periods): the Spearman correlation
# across products, and the level gap |ln(median_a / median_b)| (median, p90).
#
# Reading (fixed in patch 0127, before the numbers): "publish" if, between the
# odd and even halves, the Spearman correlation across products of the
# product median gamma AND of the product median opt_tariff are both >= 0.5;
# "do not publish" if both are < 0.3; otherwise "partial" (decided with the
# numbers in hand). The subsample has ~25 products, so each correlation
# carries a bootstrap interval over products.
#
# (patch 0164) --carry-reproducibility rebuilds the table and the distribution
# block and carries the odd/even and early/late blocks (and so the reading)
# from the existing --json census unchanged. For release v0.12.1: the table's
# share_cells_own_sigma changed definition (patch 0163), while the
# reproducibility rows compare product medians of gamma and opt_tariff, which
# that change does not touch, and their input tables (the 2% parity halves and
# windows of the v0.12.0 train) are no longer on disk. It refuses --odd /
# --even / --early / --late, and a census file without an odd/even block.
# (patch 0168) Two fixes for a carry across a re-estimation (release v0.13.0).
# The provenance is the measurement's, kept through a chain of carries: through
# 0167 a second carry recorded the date and rev of the census it read, so
# v0.12.1's rebuild (2026-11-10, rev 19a0fe5) would have stood in for the
# measurement it carried (2026-11-08, rev 2eae5c4). And --carried-release vX.Y.Z
# names the release whose configuration the carried rows were measured on: the
# note then says the table comes from a later estimation and that the rows were
# not re-measured on it, instead of 0164's "which this rebuild does not change".
#
# Usage (repo root; local; ~1 min on the full table):
#   Rscript analysis/product_summary.R [--stage2b S2B.rds] [--sigma-by-product S2B's _sigma_by_product.csv] [--odd O.rds --even E.rds]
#       [--early A.rds --late B.rds] [--carry-reproducibility [--carried-release vX.Y.Z]]
#       [--table data/derived/product/baci_hs92_v202601_elast_hs4_product_summary.csv]
#       [--json results/product_summary_census.json] [--md docs/results/product_summary_census.md]
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

#' The product table from a Stage-2b table.
#' @param by_product (patch 0182) the run's <prefix>_sigma_by_product.csv, for a table with one sigma per product.
product_summary <- function(s2b, by_product = NULL) {
  x <- data.table::as.data.table(s2b)
  if ("trim_reason" %in% names(x)) x <- x[is.na(trim_reason)]
  x[, `:=`(importer = as.character(importer), good = as.character(good))]
  x[, est := is_estimated_row(tier, convergence)]
  has_src <- "sigma_source" %in% names(x)
  has_tot <- "opt_tariff_total" %in% names(x)                              # patch 0139
  cells <- x[, .(opt_tariff = opt_tariff[1L], opt_tariff_total = if (has_tot) opt_tariff_total[1L] else NA_real_, sigma = sigma[1L],
                 own_sigma = if (has_src) sigma_is_cell_specific(sigma_source[1L]) else NA), by = .(good, importer)]   # patch 0163
  out <- x[, .(n_cells = data.table::uniqueN(importer), n_rows = .N, n_rows_estimated = sum(est),
               trade = sum(avg_trade, na.rm = TRUE)), by = good]
  gs <- x[est == TRUE & is.finite(gamma) & gamma > 0, .(gamma_median = stats::median(gamma)), by = good]
  os <- cells[is.finite(opt_tariff), .(opt_tariff_median = stats::median(opt_tariff)), by = good]
  ts <- if (has_tot) cells[is.finite(opt_tariff_total), .(opt_tariff_total_median = stats::median(opt_tariff_total)), by = good]
  ss <- cells[, .(sigma_median = stats::median(sigma), share_cells_own_sigma = mean(own_sigma)), by = good]
  if (has_src && any(x$sigma_source %in% "updated_product")) {                  # patch 0182: no cell has a sigma of its own
    ss[, share_cells_own_sigma := NULL]
    if (!is.null(by_product)) {
      b <- data.table::as.data.table(by_product)[, .(good = sprintf("%04d", as.integer(good)), sigma_cells = as.integer(n), sigma_weight = weight, s = sigma)]
      ss <- merge(ss, b, by = "good", all.x = TRUE); ss[is.na(s), `:=`(sigma_cells = 0L, sigma_weight = 0)]
      if (any(abs(ss$s - ss$sigma_median) > 1e-6 * ss$sigma_median, na.rm = TRUE)) stop("product_summary(): the products' sigma file is not this table's")
      ss[, s := NULL]
    }
  }
  out <- Reduce(function(a, b) merge(a, b, by = "good", all.x = TRUE), Filter(Negate(is.null), list(out, gs, os, ts, ss)))
  # (patch 0188) the elasticities under plain names, first: gamma is an inverse, and sigma_median is a median of nothing
  # where every importer of a product has the same sigma
  if (has_src && any(x$sigma_source %in% "updated_product")) out[, substitution_elasticity := sigma_median]
  out[, supply_elasticity_median := 1 / gamma_median]
  data.table::setcolorder(out, intersect(c("good", "substitution_elasticity", "supply_elasticity_median", "opt_tariff_median", "opt_tariff_total_median", "sigma_median", "gamma_median"), names(out)))
  data.table::setorder(out, good)
  out[]
}

#' (patch 0196) The two published product tables, list(main, supply), from product_summary() and the whole country table.
PRODUCT_SUPPLY_COLUMNS <- c("supply_elasticity_median", "opt_tariff_median", "opt_tariff_total_median", "gamma_median", "n_rows_estimated")
product_tables <- function(s2b, by_product = NULL, p = product_summary(s2b, by_product)) {
  if (!data.table::is.data.table(s2b)) s2b <- data.table::as.data.table(s2b); a <- s2b[, .(n_cells = data.table::uniqueN(importer), n_rows = .N, trade = sum(avg_trade, na.rm = TRUE)), by = .(good = as.character(good))]
  if (!setequal(a$good, p$good)) stop("product_tables(): every row of a product is flagged: ", paste(setdiff(a$good, p$good), collapse = ", "))
  sup <- intersect(PRODUCT_SUPPLY_COLUMNS, names(p)); main <- p[, setdiff(names(p), sup), with = FALSE]; i <- match(main$good, a$good)
  for (k in c("n_cells", "n_rows", "trade")) data.table::set(main, j = k, value = a[[k]][i])
  list(main = main[], supply = p[, c("good", sup), with = FALSE])
}
product_supply_path <- function(path) sub("(_summary)?[.]csv$", "_supply_for_comparison.csv", path)

#' Spearman correlation across products of two product tables' columns, with a
#' bootstrap interval over products.
product_reproducibility <- function(a, b, cols = c("gamma_median", "opt_tariff_median"), B = 1000L, seed = 20261017L) {
  set.seed(seed)
  m <- merge(a[, c("good", cols), with = FALSE], b[, c("good", cols), with = FALSE], by = "good", suffixes = c("_a", "_b"))
  res <- lapply(cols, function(k) {
    u <- m[[paste0(k, "_a")]]; v <- m[[paste0(k, "_b")]]; ok <- is.finite(u) & is.finite(v); u <- u[ok]; v <- v[ok]
    if (length(u) < 4L) return(list(products = length(u), spearman = NA_real_, lo = NA_real_, hi = NA_real_,
                                    gap_median = NA_real_, gap_p90 = NA_real_))
    r <- suppressWarnings(stats::cor(u, v, method = "spearman"))
    bs <- vapply(seq_len(B), function(i) { s <- sample.int(length(u), replace = TRUE); suppressWarnings(stats::cor(u[s], v[s], method = "spearman")) }, 0)
    ci <- stats::quantile(bs, c(0.025, 0.975), names = FALSE, na.rm = TRUE)
    pos <- u > 0 & v > 0                                    # (patch 0128) the level gap between the halves
    gap <- abs(log(u[pos] / v[pos]))
    list(products = length(u), spearman = r, lo = ci[1], hi = ci[2],
         gap_median = if (any(pos)) stats::median(gap) else NA_real_,
         gap_p90 = if (any(pos)) as.numeric(stats::quantile(gap, 0.9, names = FALSE)) else NA_real_)
  })
  stats::setNames(res, cols)
}

#' (patch 0168) The provenance a carried census records: the measurement's own date and rev, kept
#' through a chain of carries (a census that itself carried names the measurement in
#' meta$reproducibility_carried_from), and the release whose configuration it was measured on
#' (--carried-release; else whatever an earlier carry recorded).
carried_provenance <- function(meta, release = NA_character_) {
  prev <- meta$reproducibility_carried_from
  out <- if (is.list(prev) && length(prev)) prev else list(timestamp = meta$timestamp, git_rev = meta$git_rev)
  if (!is.na(release)) out$release <- release
  out
}

#' (patch 0168) The census note on carried rows: across a re-estimation (a release named) or not.
carry_note <- function(from) {
  ts <- if (is.null(from$timestamp)) "an unrecorded date" else from$timestamp
  rv <- if (is.null(from$git_rev)) "unrecorded" else from$git_rev
  if (!is.null(from$release) && nzchar(from$release))
    return(sprintf("The reproducibility rows are carried from the census of %s (rev %s), measured on the 2%% subsample runs of the %s configuration (patches 0164, 0168). The table above comes from a later estimation, and the rows were not re-measured on its configuration: read them as %s's, not as this table's.",
                   ts, rv, from$release, from$release))
  sprintf("The reproducibility rows are carried unchanged from the census of %s (rev %s) (patch 0164): they compare product medians of gamma and opt_tariff, which this rebuild does not change, and their input tables are no longer on disk.", ts, rv)
}

#' The pre-registered reading, from the odd/even reproducibility.
product_reading <- function(rep_oe) {
  if (is.null(rep_oe)) return("not measured")
  r <- c(rep_oe$gamma_median$spearman, rep_oe$opt_tariff_median$spearman)
  if (any(!is.finite(r))) return("not measured")
  if (all(r >= 0.5)) "publish" else if (all(r < 0.3)) "do not publish" else "partial"
}


if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  source("R/utils_general.R"); source("R/country_table.R")
  s2p <- get_arg("--stage2b", "data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds")
  if (!file.exists(s2p)) stop("no Stage-2b table at ", s2p, " (scripts/download_outputs.R)")
  tab_p <- get_arg("--table", "data/derived/product/baci_hs92_v202601_elast_hs4_product_summary.csv")
  json <- get_arg("--json", "results/product_summary_census.json"); md <- get_arg("--md", "docs/results/product_summary_census.md")
  t0 <- Sys.time()
  carry <- "--carry-reproducibility" %in% args                                        # patch 0164
  carried <- NULL; carried_from <- NULL
  carried_release <- get_arg("--carried-release", NA_character_)                     # patch 0168
  if (!is.na(carried_release) && !carry) stop("--carried-release goes with --carry-reproducibility")
  if (!is.na(carried_release) && !grepl("^v[0-9]+\\.[0-9]+\\.[0-9]+$", carried_release)) stop("--carried-release takes a release tag (vX.Y.Z), got: ", carried_release)
  if (carry) {
    if (any(c("--odd", "--even", "--early", "--late") %in% args))
      stop("--carry-reproducibility carries the census's reproducibility blocks; it does not take --odd/--even/--early/--late")
    if (!file.exists(json)) stop("--carry-reproducibility: no census to carry from at ", json)
    carried <- jsonlite::fromJSON(json, simplifyVector = FALSE)
    if (is.null(carried$odd_even) || !length(carried$odd_even)) stop("--carry-reproducibility: ", json, " has no odd/even block to carry")
    carried_from <- carried_provenance(carried$meta, carried_release)                 # patch 0168
  }
  s2 <- read_country_table(s2p); bp <- NULL                                                      # patch 0182
  if (any(s2$sigma_source %in% "updated_product")) {
    bpf <- get_arg("--sigma-by-product", sub("_fixed_sigma[.]rds$", "_sigma_by_product.csv", s2p))
    if (!file.exists(bpf)) stop("this table has one sigma per product: put the run's _sigma_by_product.csv beside it, or pass --sigma-by-product")
    bp <- data.table::fread(bpf, colClasses = list(character = "good"))
  }
  tab <- product_summary(s2, bp); two <- product_tables(s2, bp, tab); rm(s2)           # patch 0196: `tab` for the census below, `two` to publish
  dir.create(dirname(tab_p), recursive = TRUE, showWarnings = FALSE); sup_p <- product_supply_path(tab_p)
  data.table::fwrite(two$main, tab_p); data.table::fwrite(two$supply, sup_p)
  pair <- function(fa, fb) {
    pa <- get_arg(fa, NA_character_); pb <- get_arg(fb, NA_character_)
    if (is.na(pa) || is.na(pb)) return(NULL)
    if (!file.exists(pa) || !file.exists(pb)) stop("missing ", if (!file.exists(pa)) pa else pb)
    list(paths = c(pa, pb), rep = product_reproducibility(product_summary(readRDS(pa)), product_summary(readRDS(pb))))
  }
  oe <- pair("--odd", "--even"); pe <- pair("--early", "--late")
  if (carry) {                                                                         # patch 0164
    from_json <- function(b) if (is.null(b) || !length(b)) NULL else list(paths = unlist(b$paths), rep = b[setdiff(names(b), "paths")])
    oe <- from_json(carried$odd_even); pe <- from_json(carried$early_late)
  }
  reading <- product_reading(if (is.null(oe)) NULL else oe$rep)
  rev <- tryCatch(system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(stage2b = s2p, table = tab_p, supply = sup_p, products = nrow(tab), git_rev = rev,
               timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), minutes = round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1))
  if (carry) meta$reproducibility_carried_from <- carried_from                                                              # patch 0164; 0168: the measurement's
  q <- function(v) as.list(stats::setNames(stats::quantile(v, c(0.1, 0.25, 0.5, 0.75, 0.9), na.rm = TRUE, names = FALSE), c("p10", "p25", "p50", "p75", "p90")))
  dist <- list(gamma_median = q(tab$gamma_median), opt_tariff_median = q(tab$opt_tariff_median), sigma_median = q(tab$sigma_median))
  for (k in intersect(c("share_cells_own_sigma", "sigma_cells", "sigma_weight"), names(tab))) dist[[k]] <- q(tab[[k]])   # patch 0182: which of them the table has
  if (!is.null(bp)) meta$sigma_by_product <- basename(bpf)
  jsonlite::write_json(list(meta = meta, reading = reading, distribution = dist,
                            odd_even = if (is.null(oe)) NULL else c(list(paths = oe$paths), oe$rep),
                            early_late = if (is.null(pe)) NULL else c(list(paths = pe$paths), pe$rep)),
                       json, auto_unbox = TRUE, pretty = TRUE, digits = NA)
  f2 <- function(x) formatC(x, digits = 2, format = "f"); f3 <- function(x) formatC(x, digits = 3, format = "f")
  pc <- function(x) sprintf("%.1f%%", 100 * (exp(x) - 1))
  rl <- function(lab, r) if (is.null(r)) character(0) else
    sprintf("| %s | %d | %s [%s, %s] | %s / %s | %s [%s, %s] | %s / %s |", lab, r$gamma_median$products,
            f2(r$gamma_median$spearman), f2(r$gamma_median$lo), f2(r$gamma_median$hi), pc(r$gamma_median$gap_median), pc(r$gamma_median$gap_p90),
            f2(r$opt_tariff_median$spearman), f2(r$opt_tariff_median$lo), f2(r$opt_tariff_median$hi),
            pc(r$opt_tariff_median$gap_median), pc(r$opt_tariff_median$gap_p90))
  qd <- function(d) sprintf("%s / %s / %s / %s / %s", f3(d$p10), f3(d$p25), f3(d$p50), f3(d$p75), f3(d$p90))
  writeLines(enc2utf8(c("# Product-level companion table (patches 0127-0128)", "",
    sprintf("Built from `%s` (%d products); written to `%s`, its supply side (for comparison only: Known limitations) to `%s`; rev %s, %s.",
            s2p, nrow(tab), tab_p, basename(sup_p), rev, meta$timestamp), "",
    if (carry) c(carry_note(carried_from), "") else character(0),
    "## Distribution across products (p10 / p25 / p50 / p75 / p90)", "",
    sprintf("- product median gamma: %s", qd(dist$gamma_median)),
    sprintf("- product median opt_tariff: %s", qd(dist$opt_tariff_median)),
    sprintf("- product median sigma: %s", qd(dist$sigma_median)),
    if (!is.null(dist$share_cells_own_sigma)) sprintf("- share of a product's cells with their own sigma (the update or a Stage-1 estimate, not the level / fallback): %s", qd(dist$share_cells_own_sigma)),
    if (!is.null(dist$sigma_weight)) c(sprintf("- importers with a solved sigma behind a product's sigma: %s", gsub(".000", "", qd(dist$sigma_cells), fixed = TRUE)),
                                       sprintf("- weight of the product's own value against the common level: %s", qd(dist$sigma_weight))), "",
    "## Reproducibility across products", "",
    "Spearman correlation across products (95% bootstrap interval over products), and the level gap: how far a product's median moves between the two halves, |median_a / median_b - 1| at the median and the 90th percentile across products.", "",
    "| split | products | median gamma: Spearman | gap p50 / p90 | median opt_tariff: Spearman | gap p50 / p90 |", "|---|---|---|---|---|---|",
    rl("odd vs even years (within a period)", if (is.null(oe)) NULL else oe$rep),
    rl("1995-2009 vs 2010-2024 (across periods)", if (is.null(pe)) NULL else pe$rep), "",
    sprintf("**Reading (fixed in patch 0127): %s.** Publish if both odd/even correlations are at least 0.50; do not publish if both are below 0.30; otherwise partial.", reading))),
    md, useBytes = TRUE)
  cat(sprintf("product summary: %d products in %.1f min -> %s and %s; reading: %s (%s, %s)\n", nrow(tab), meta$minutes, tab_p, basename(sup_p), reading, json, md))
}
