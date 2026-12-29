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
# (patch 0181) Trade is the pairs' total trade over their years (total_trade).
# Through patch 0180 the last column weighed them by avg_trade, the mean over the
# years a pair trades, which counts pairs that trade now and then too much: it put
# way a's imputed rows at 5.3% of trade on the 2% sample. With more than 40
# products the page shows the --top largest by trade, and all go into a CSV.
#
# Usage (repo root; seconds):
#   Rscript analysis/release_preview.R --a FILE.rds --b FILE.rds [--published data/derived/stage2b]
#       [--md docs/results/release_preview_2pct.md] [--top 25] [--csv FILE.csv]
# ===========================================================================

suppressPackageStartupMessages(library(data.table))

# HS 1992 headings, shortened: the 2% sample's (--product-seed 20260926) and the large ones; another product shows its code alone
RPV_NAMES <- c(`0803` = "bananas", `2201` = "mineral water", `2202` = "soft drinks", `2812` = "halides of non-metals", `2817` = "zinc oxide", `2901` = "acyclic hydrocarbons", `2905` = "acyclic alcohols", `2917` = "polycarboxylic acids",
               `3201` = "vegetable tanning extracts", `3307` = "shaving and toilet preparations", `3404` = "artificial waxes", `4302` = "dressed furskins", `4504` = "agglomerated cork", `5209` = "heavy cotton fabrics", `5303` = "jute and bast fibres",
               `5404` = "synthetic monofilament", `5702` = "woven carpets", `5705` = "other carpets", `7321` = "stoves and cookers", `7325` = "cast iron articles", `8432` = "soil machinery", `8433` = "harvesting machinery", `9018` = "medical instruments",
               `9109` = "clock movements", `9111` = "watch cases",
               `0201` = "beef, fresh", `0202` = "beef, frozen", `0203` = "pork", `0207` = "poultry meat", `0303` = "fish, frozen", `0304` = "fish fillets", `0306` = "crustaceans", `0406` = "cheese", `0901` = "coffee", `1001` = "wheat", `1005` = "maize", `1006` = "rice",
               `1201` = "soya beans", `1511` = "palm oil", `1701` = "sugar", `2204` = "wine", `2208` = "spirits", `2304` = "soya-bean meal", `2402` = "cigarettes", `2601` = "iron ore", `2603` = "copper ore", `2701` = "coal", `2709` = "crude oil", `2710` = "refined petroleum",
               `2711` = "petroleum gases", `2716` = "electricity", `2902` = "cyclic hydrocarbons", `2933` = "nitrogen heterocycles", `2941` = "antibiotics", `3002` = "vaccines and blood products", `3004` = "medicaments", `3304` = "cosmetics", `3808` = "pesticides", `3901` = "polyethylene",
               `3902` = "polypropylene", `3907` = "polyesters and polyacetals", `3920` = "plastic sheets", `3923` = "plastic packaging", `3926` = "other plastic articles", `4011` = "tyres", `4202` = "bags and cases", `4407` = "sawn wood", `4703` = "chemical wood pulp", `4810` = "coated paper",
               `5201` = "cotton", `6109` = "T-shirts", `6110` = "pullovers", `6203` = "men's suits and trousers", `6204` = "women's suits and dresses", `6402` = "rubber or plastic footwear", `6403` = "leather footwear", `7102` = "diamonds", `7108` = "gold", `7113` = "jewellery",
               `7208` = "hot-rolled steel", `7210` = "coated steel", `7308` = "steel structures", `7403` = "refined copper", `7601` = "unwrought aluminium", `8407` = "petrol engines", `8408` = "diesel engines", `8409` = "engine parts", `8411` = "jet engines and gas turbines", `8413` = "pumps",
               `8414` = "compressors and fans", `8415` = "air conditioners", `8418` = "refrigerators", `8421` = "centrifuges and filters", `8429` = "excavators and bulldozers", `8431` = "parts of lifting machinery", `8443` = "printing machinery", `8471` = "computers",
               `8473` = "office-machine parts", `8479` = "other machines", `8481` = "taps and valves", `8483` = "gears and shafts", `8501` = "electric motors", `8504` = "transformers and converters", `8507` = "batteries", `8517` = "telephone equipment",
               `8525` = "transmitters and cameras", `8528` = "television sets", `8529` = "TV and radio parts", `8534` = "printed circuits", `8536` = "switches and connectors", `8541` = "semiconductor devices", `8542` = "integrated circuits", `8544` = "insulated cable",
               `8703` = "cars", `8704` = "trucks", `8708` = "vehicle parts", `8802` = "aircraft", `8803` = "aircraft parts", `8901` = "ships", `9013` = "liquid crystal devices and lasers", `9021` = "orthopaedic appliances", `9027` = "analysis instruments",
               `9032` = "control instruments", `9401` = "seats", `9403` = "furniture", `9503` = "toys")

#' Product medians of a table's published rows, keyed by the HS code as a number, and its imputed shares over the products in `goods`.
rpv_products <- function(tab, goods = NULL) {
  x <- as.data.table(tab); if ("trim_reason" %in% names(x)) x <- x[is.na(trim_reason)]; wc <- if ("total_trade" %in% names(x)) "total_trade" else "avg_trade"; x <- x[, .(importer = as.integer(importer), good = as.integer(good), sigma, gamma, tier, convergence, opt_tariff, trade = get(wc))]
  if (!is.null(goods)) x <- x[good %in% goods]; cells <- x[, .(sigma = sigma[1L], ot = opt_tariff[1L]), by = .(good, importer)]
  g <- x[tier < 3 & convergence >= 0 & is.finite(gamma) & gamma > 0, .(gamma = stats::median(gamma)), by = good]
  p <- Reduce(function(a, b) merge(a, b, by = "good", all.x = TRUE), list(cells[, .(cells = .N, sigma = stats::median(sigma), opt_tariff = stats::median(ot, na.rm = TRUE)), by = good], g, x[, .(trade = sum(trade, na.rm = TRUE)), by = good]))[order(good)]
  list(products = p, imputed_rows = mean(x$tier >= 3), imputed_trade = sum(x$trade[x$tier >= 3], na.rm = TRUE) / sum(x$trade, na.rm = TRUE), total = "total_trade" %in% names(tab))
}

#' The spread of the products' sigma: the range of a few, the 10th and 90th percentiles of many.
rpv_range <- function(v) stats::setNames(if (length(v) > 40L) stats::quantile(v, c(0.1, 0.9), names = FALSE) else range(v), c("lo", "hi"))

#' One way against the published table, over products.
rpv_against <- function(pub, new) {
  m <- merge(pub$products, new$products, by = "good", suffixes = c("_p", "_n")); r <- function(k) { a <- m[[paste0(k, "_p")]]; b <- m[[paste0(k, "_n")]]; ok <- is.finite(a) & is.finite(b); c(rank = suppressWarnings(stats::cor(a[ok], b[ok], method = "spearman")), ratio = stats::median(b[ok] / a[ok])) }
  list(gamma = r("gamma"), opt_tariff = r("opt_tariff"), sigma = c(p = stats::median(m$sigma_p), n = stats::median(m$sigma_n), rpv_range(m$sigma_n)))
}

rpv_md <- function(P, A, B, meta, top = 25L) {
  f <- function(x, d = 2) ifelse(is.finite(x), formatC(x, digits = d, format = "f"), "--"); pc <- function(x) sprintf("%.1f%%", 100 * x); m <- Reduce(function(x, y) merge(x, y, by = "good", all = TRUE), list(P$products, setNames(A$products[, .(good, sigma, gamma, opt_tariff)], c("good", "sa", "ga", "ta")), setNames(B$products[, .(good, sigma, gamma, opt_tariff)], c("good", "sb", "gb", "tb"))))[order(-sa)]
  n <- nrow(m); many <- n > 40L; if (many) m <- m[order(-trade)][seq_len(min(top, n))]; rg <- rpv_range(P$products$sigma); wt <- if (all(P$total, A$total, B$total)) "of total trade" else "of trade, by the pairs' yearly means"
  code <- sprintf("%04d", m$good); nm <- RPV_NAMES[code]; a <- rpv_against(P, A); b <- rpv_against(P, B)
  line <- function(z, w, lab) sprintf("| %s | %s (%s to %s) | %s | %s | %s | %s | %s | %s |", lab, f(z$sigma[["n"]]), f(z$sigma[["lo"]]), f(z$sigma[["hi"]]), f(z$gamma[["ratio"]]), f(z$gamma[["rank"]]), f(z$opt_tariff[["ratio"]]), f(z$opt_tariff[["rank"]]), pc(w$imputed_rows), pc(w$imputed_trade))
  c("# The two ways to release, product by product (patch 0179)", "", sprintf("Published `%s`; (a) the new moments in all of Stage 2, `%s`; (b) the published gammas beside the new sigma, `%s`. %s products; rev %s, %s. Definitions: the header of `analysis/release_preview.R`.", meta$published, meta$a, meta$b, format(n, big.mark = ","), meta$git_rev, meta$timestamp), "",
    sprintf("| | sigma, median product (%s) | gamma, new / published | rank with published | opt_tariff, new / published | rank with published | imputed rows | %s |", if (many) "10th to 90th percentile" else "range", wt), "|---|---|---|---|---|---|---|---|",
    sprintf("| published | %s (%s to %s) | | | | | %s | %s |", f(a$sigma[["p"]]), f(rg[["lo"]]), f(rg[["hi"]]), pc(P$imputed_rows), pc(P$imputed_trade)), line(a, A, "(a)"), line(b, B, "(b)"), "",
    "| HS4 | | cells | sigma: published | (a) | (b) | gamma: published, (b) | (a) | opt_tariff: published | (a) | (b) |", "|---|---|---|---|---|---|---|---|---|---|---|",
    sprintf("| %s | %s | %d | %s | %s | %s | %s | %s | %s | %s | %s |", code, ifelse(is.na(nm), "", nm), m$cells, f(m$sigma), f(m$sa), f(m$sb), f(m$gamma), f(m$ga), f(m$opt_tariff), f(m$ta), f(m$tb)), "",
    paste0(if (many) sprintf("The %d products with the most trade in the published table, largest first%s. ", nrow(m), if (is.null(meta$csv)) "" else sprintf("; all of them are in `%s`", meta$csv)) else "Products are sorted by their sigma in (a). ", "Medians over published rows: sigma and opt_tariff over cells, gamma over directly estimated rows."))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  pa <- get_arg("--a"); pb <- get_arg("--b"); pp <- get_arg("--published", file.path(root, "data/derived/stage2b")); md <- get_arg("--md", file.path(root, "docs/results/release_preview_2pct.md"))
  if (is.null(pa) || is.null(pb)) stop("usage: Rscript analysis/release_preview.R --a FILE.rds --b FILE.rds [--published DIR] [--md F] [--top 25] [--csv F]"); top <- as.integer(get_arg("--top", "25"))
  pick <- function(p) { if (dir.exists(p)) { f <- list.files(p, pattern = "_country_hs4_fixed_sigma\\.rds$", full.names = TRUE); if (length(f) != 1L) stop("expected one Stage-2b table in ", p, ", found ", length(f)); p <- f }; if (!file.exists(p)) stop("no table at ", p); sys.source(file.path(root, "R/country_table.R"), envir = environment()); read_country_table(p) }
  a <- pick(pa); goods <- unique(as.integer(a$good)); A <- rpv_products(a); B <- rpv_products(pick(pb), goods); P <- rpv_products(pick(pp), goods)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); meta <- list(published = basename(pp), a = pa, b = pb, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  dir.create(dirname(md), recursive = TRUE, showWarnings = FALSE); csv <- get_arg("--csv"); if (is.null(csv) && nrow(P$products) > 40L) csv <- sub("[.]md$", ".csv", md)
  if (!is.null(csv)) { meta$csv <- basename(csv); all <- Reduce(function(x, y) merge(x, y, by = "good", all = TRUE), list(P$products, A$products[, .(good, sigma_a = sigma, gamma_a = gamma, opt_tariff_a = opt_tariff)], B$products[, .(good, sigma_b = sigma, gamma_b = gamma, opt_tariff_b = opt_tariff)])); all[, good := sprintf("%04d", good)]; fwrite(all, csv) }
  L <- rpv_md(P, A, B, meta, top); writeLines(enc2utf8(L), md, useBytes = TRUE); cat(L[-(1:2)], sep = "\n"); cat(sprintf("\nWritten: %s%s\n", md, if (is.null(csv)) "" else paste0(", ", csv)))
}
