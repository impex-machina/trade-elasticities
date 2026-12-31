#!/usr/bin/env Rscript
# ============================================================================
# analysis/check_elasticities.R  (patch 0206)
#
# Do prices and sales bear out a table of trade elasticities? For any table: what
# this pipeline returns on other data, what another method returns, or published
# estimates. The trade data have to be those of the table or cover its products
# and countries.
#
# Two questions, both answered without an estimator:
#
#   supply  How much does an exporter's price rise when its market buys 1% more (by value)
#           from it, and how much should it by the table? Needs `gamma`, the
#           inverse supply elasticity (or `supply_elasticity`, 1 / gamma). What is
#           measured, and what can go wrong: analysis/price_response_census.R.
#   sigma   How much less does an exporter sell of a product when all its other
#           products get dearer, and how much less should it by the table? Needs
#           `sigma` (or `substitution_elasticity`). What is measured, and what can
#           go wrong: analysis/sigma_exporter_prices_census.R.
#
# On simulated trade with known elasticities both come out right within narrow
# bounds: docs/results/known_truth_price_response.md, known_truth_sigma_level.md.
#
# The table: an .rds, .csv or .parquet file with `good` (HS4 or HS6 codes) and
# `gamma`, `sigma` or both. gamma may be by importer, exporter and product, or by
# any part of these; a pair without one gets the median of its product. sigma is
# read by product: of several values the median counts. Columns with other names:
#   --columns good=hs4,gamma=omega,sigma=sig
# Countries that the table calls by names or groups in regions: --countries FILE,
# a CSV with the columns `code` (the trade data's country code) and `name` (the
# table's), or --countries table1 for the 20 regions of Soderbery (2018), Table 1.
#
# The trade data: --raw FILE, a run's *_raw_cache.rds; or --data DIR, yearly files
# in BACI's layout, which are added up to HS4 first (on all of BACI about 10
# minutes and 10 GB of memory; --keep-raw FILE keeps the result for another time).
#
# Usage (repo root):
#   Rscript analysis/check_elasticities.R --elasticities FILE (--raw FILE | --data DIR [--keep-raw FILE])
#       --out DIR [--label TEXT] [--columns ...] [--countries FILE|table1] [--only supply|sigma]
#       [--min-other-flows 200] [--chunk 3000000]
# On all of BACI at HS4: supply 40 minutes, sigma 17. Writes DIR/check.md, what it
# says, and DIR/check.json, all numbers.
#
# --min-other-flows: sigma is read from exporters that sell at least so many flows
# of other HS chapters in a year. On a small panel no exporter does; a lower number
# lets it be read there, with more noise.
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

CE_NAMES <- c("importer", "exporter", "good", "gamma", "sigma", "supply_elasticity", "substitution_elasticity")
CE_BIAS <- 0.08                                                               # so much too high the price response has come out where the truth is known
ce_good <- function(x, width) { x <- trimws(as.character(x)); n <- nchar(x); ifelse(n < width, paste0(strrep("0", pmax(width - n, 0L)), x), x) }

#' A table of elasticities. @param columns c(good = "its name in the file", ...). @param width the digits of the trade data's codes.
#' @return data.table with good and whichever it has of importer, exporter, gamma, sigma.
ce_table <- function(path, columns = NULL, width = 4L) {
  x <- switch(tolower(tools::file_ext(path)), rds = readRDS(path), csv = data.table::fread(path), parquet = if (requireNamespace("nanoparquet", quietly = TRUE)) nanoparquet::read_parquet(path) else stop("reading Parquet needs the package nanoparquet", call. = FALSE), stop("an .rds, .csv or .parquet file is needed: ", basename(path), call. = FALSE))
  x <- as.data.table(as.data.frame(x)); if (length(columns)) { bad <- setdiff(names(columns), CE_NAMES); if (length(bad)) stop("--columns: no such column here: ", paste(bad, collapse = ", "), call. = FALSE); miss <- setdiff(columns, names(x)); if (length(miss)) stop("--columns: the table has no column ", paste(miss, collapse = ", "), call. = FALSE)
    twice <- setdiff(intersect(names(columns), names(x)), columns); if (length(twice)) x[, (twice) := NULL]; setnames(x, unname(columns), names(columns)) }
  if (!"gamma" %in% names(x) && "supply_elasticity" %in% names(x)) x[, gamma := 1 / supply_elasticity]; if (!"sigma" %in% names(x) && "substitution_elasticity" %in% names(x)) x[, sigma := substitution_elasticity]
  if (!"good" %in% names(x) || !any(c("gamma", "sigma") %in% names(x))) stop("the table needs `good` and `gamma` or `sigma` (it has: ", paste(utils::head(names(x), 12L), collapse = ", "), "); --columns gives other names", call. = FALSE)
  x <- x[, intersect(CE_NAMES[1:5], names(x)), with = FALSE]; x[, good := ce_good(good, width)]
  if (any(nchar(x$good) != width)) stop(sprintf("the table's products do not have the %d digits of the trade data's: %s", width, paste(utils::head(unique(x$good[nchar(x$good) != width]), 3L), collapse = ", ")), call. = FALSE)
  for (k in intersect(c("importer", "exporter"), names(x))) set(x, j = k, value = trimws(as.character(x[[k]]))); x[]
}

#' The table's name of each of the trade data's countries. @param countries their codes. @param how NULL (the codes themselves), "table1" or a file.
ce_countries <- function(countries, how = NULL, regions = NULL) {
  if (is.null(how)) return(as.character(countries)); if (identical(how, "table1")) return(regions(countries))
  m <- data.table::fread(how); if (!all(c("code", "name") %in% names(m))) stop("--countries: the file needs the columns `code` and `name`", call. = FALSE); trimws(as.character(m$name))[match(countries, as.integer(m$code))]
}

#' gamma for every pair of the trade data that the table has one for. @param code prc_code(). @param who ce_countries().
ce_gamma <- function(code, x, who) {
  x <- x[is.finite(gamma) & gamma > 0]; by <- intersect(c("importer", "exporter", "good"), names(x)); x <- x[, .(gamma = stats::median(gamma)), by = by]
  p <- unique(code$d[, .(imp, exp, g)]); q <- data.table(importer = who[p$imp], exporter = who[p$exp], good = code$goods[p$g]); q[, gamma := x[q, on = by, x.gamma]]
  list(gamma = data.table(importer = code$countries[p$imp], exporter = code$countries[p$exp], good = q$good, gamma = q$gamma)[is.finite(gamma)], pairs = nrow(p), found = sum(is.finite(q$gamma)))
}

#' The trade data of these products only. @param keep one TRUE or FALSE per product.
ce_keep <- function(code, keep) { if (all(keep)) return(code); d <- code$d[keep[code$d$g]]; set(d, j = "g", value = cumsum(keep)[d$g]); list(d = d, countries = code$countries, goods = code$goods[keep]) }

#' What the supply side says over `main` years. @param m a reading of prc_measure(): response, lo, hi, implied.
ce_supply_says <- function(m) if (!nrow(m) || !is.finite(m$hi)) "NOT READ" else if (m$hi < m$implied) "TOO STEEP" else if (m$lo > m$implied + CE_BIAS) "TOO FLAT" else "IN LINE"

ce_supply <- function(code, x, who, pr, chunk, say) {
  g <- ce_gamma(code, x, who); if (!g$found) stop("no pair of the trade data has a gamma in the table: do the country and product codes agree?", call. = FALSE)
  z <- tryCatch(pr$prc_measure(code, g$gamma, chunk = chunk, say = say), error = function(e) conditionMessage(e)); if (is.character(z)) return(list(says = "NOT READ", why = z, pairs = g$pairs, found = g$found))
  c(list(says = ce_supply_says(z$pairs[sample == "all" & years == "all" & lag == pr$PRC_MAIN]), found = g$found), z[c("pairs", "together", "factor", "products", "years")], list(in_data = g$pairs))
}

ce_sigma <- function(code, x, pr, sx, chunk, left, say) {
  s <- x[is.finite(sigma), .(sigma = stats::median(sigma), several = uniqueN(sigma) > 1L), by = good]; has <- code$goods %in% s$good; if (!any(has)) stop("no product of the trade data has a sigma in the table", call. = FALSE)
  z <- tryCatch(sx$sxp_measure(ce_keep(code, has), s[good %in% code$goods, .(good, sigma)], pr = pr, chunk = chunk, left = left, say = say), error = function(e) conditionMessage(e)); head <- list(products = sum(has), of = length(has), several = sum(s$several))
  if (is.character(z)) return(c(list(says = "NOT READ", why = z), head)); r <- sx$sxp_reading(z$levels, z$thirds); c(list(says = r$level, order = r$order), head, z[c("levels", "thirds", "groups")], list(own = z$products))
}

ce_md <- function(o) {
  f <- function(v, d = 2L) ifelse(is.finite(v), formatC(v, digits = d, format = "f"), "--"); n <- function(v) format(v, big.mark = ",", trim = TRUE); yr <- function(L) paste(L, ifelse(L > 1L, "years", "year")); m <- o$meta; L <- c(sprintf("# Do prices and sales bear out these elasticities? %s", m$label), "", sprintf("Table `%s`, trade data `%s` (%s rows, %d-%d, %s products, %s countries). Made by `analysis/check_elasticities.R` (rev %s, %s); its header says what is measured.", m$elasticities, m$trade, n(m$rows), m$years[1L], m$years[2L], n(m$goods), n(m$countries), m$git_rev, m$timestamp), "")
  if (!is.null(s <- o$supply)) { L <- c(L, "## Supply", "")
    if (identical(s$says, "NOT READ") && !is.null(s$why)) L <- c(L, paste0("Not read: ", s$why, "."), "") else {
      a <- s$pairs[sample == "all" & years == "all"]; k <- a[lag == 3L]; w <- c("TOO STEEP" = "The table's supply curves are **steeper than prices show**", "TOO FLAT" = "The table's supply curves are **flatter than prices show**", "IN LINE" = "The table's supply curves are **in line with prices**", "NOT READ" = "Too little to read")[[s$says]]
      L <- c(L, sprintf("The table has a gamma for %s of the %s pairs that trade; the others count with their product's median.", n(s$found), n(s$in_data)), "", "| change over | price response to 1% more sales by value, % [95% interval] | the table implies | changes |", "|---|---|---|---|",
             a[, sprintf("| %s | %s [%s, %s] | %s | %s |", yr(lag), f(response, 3L), f(lo, 3L), f(hi, 3L), f(implied, 3L), n(n))], "",
             sprintf("%s over three years.%s", w, if (s$says == "TOO STEEP") sprintf(" To agree with them every gamma would have to be multiplied by %s, or by %s at most.", f(s$factor$response, 3L), f(s$factor$hi, 3L)) else ""), "") } }
  if (!is.null(s <- o$sigma)) { L <- c(L, "## Sigma", "", sprintf("The table has a sigma for %s of the %s products.%s", n(s$products), n(s$of), if (s$several) sprintf(" %s of them have several; their median counts.", n(s$several)) else ""), "")
    if (identical(s$says, "NOT READ")) L <- c(L, paste0("Not read: ", s$why, "."), "") else {
      a <- s$levels[by == "around" & sample == "all" & years == "all" & slope == s$levels$slope[1L]]; b <- merge(a[(!net)], a[(net), .(lag, s2 = sigma, l2 = lo, h2 = hi)], by = "lag", all.x = TRUE); g <- s$thirds[by == "same" & sample == "gap" & years == "all" & !net]
      w <- c("TOO HIGH" = "higher than exporters' prices show", "TOO LOW" = "lower than exporters' prices show", "IN LINE" = "in line with exporters' prices", UNCLEAR = "not settled by exporters' prices"); w2 <- c("BORNE OUT" = "is borne out", "NOT BORNE OUT" = "is not borne out", UNCLEAR = "is not settled")
      L <- c(L, "| change over | sigma of the average product [95% interval] | exporters' own trends taken out | the table |", "|---|---|---|---|", b[, sprintf("| %s | %s [%s, %s] | %s [%s, %s] | %s |", yr(lag), f(sigma), f(lo), f(hi), f(s2), f(l2), f(h2), f(published))], "",
             sprintf("The table's level is %s over three years, and %s over ten.", w[[s$says$years_3]], w[[s$says$years_10]]), if (nrow(g)) sprintf("The order of the products %s: the third with the highest sigma lies %s [%s, %s] above the third with the lowest, against %s in the table.", w2[[s$order]], f(g$sigma[1L]), f(g$lo[1L]), f(g$hi[1L]), f(g$published[1L])), "") } }
  L
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  known <- c("--elasticities", "--raw", "--data", "--keep-raw", "--out", "--label", "--columns", "--countries", "--only", "--min-other-flows", "--chunk"); if (length(bad <- setdiff(grep("^--", args, value = TRUE), known))) stop("unknown: ", paste(bad, collapse = " "), call. = FALSE)
  el <- get_arg("--elasticities"); raw <- get_arg("--raw"); dir <- get_arg("--data"); out <- get_arg("--out"); only <- get_arg("--only", "both")
  if (is.null(el) || is.null(out) || is.null(raw) == is.null(dir)) stop("usage: Rscript analysis/check_elasticities.R --elasticities FILE (--raw FILE | --data DIR) --out DIR", call. = FALSE); if (!only %in% c("both", "supply", "sigma")) stop("--only: supply or sigma", call. = FALSE)
  for (p in c(el, raw, dir)) if (!file.exists(p)) stop("not found: ", p, call. = FALSE)
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1L])), ".."), winslash = "/"); env <- function(...) { e <- new.env(parent = globalenv()); for (f in c(...)) sys.source(file.path(root, f), envir = e); e }
  t0 <- Sys.time(); say <- function(...) { cat(sprintf("[%5.1f min] %s\n", as.numeric(difftime(Sys.time(), t0, units = "mins")), paste0(...))); utils::flush.console() }
  pr <- env("analysis/price_response_census.R"); sx <- env("analysis/sigma_exporter_prices_census.R"); rg <- env("R/region_map.R")
  if (is.null(raw)) { p <- env("R/hs_codes.R", "R/utils_general.R", "R/load_baci.R", "R/prepare_data.R"); say("the trade data, added up to HS4"); x <- p$prepare_raw_data(list(value = "v", quan = "q", good = "k", importer = "j", exporter = "i", time = "t", minyear = -Inf, maxyear = NA, agg_level = "hs4", filepath = dir)); if (!is.null(k <- get_arg("--keep-raw"))) { saveRDS(x, k); say("kept: ", k) } } else x <- readRDS(raw)
  code <- pr$prc_code(x); rm(x); width <- nchar(code$goods[1L]); col <- get_arg("--columns"); if (!is.null(col)) { col <- strsplit(strsplit(col, ",", fixed = TRUE)[[1L]], "=", fixed = TRUE); if (any(lengths(col) != 2L)) stop("--columns: NAME=ITS_NAME_IN_THE_FILE,...", call. = FALSE); col <- stats::setNames(trimws(vapply(col, `[`, "", 2L)), trimws(vapply(col, `[`, "", 1L))) }
  tab <- ce_table(el, col, width); chunk <- as.numeric(get_arg("--chunk", 3e6)); do <- function(k) only %in% c("both", k) && c(supply = "gamma", sigma = "sigma")[[k]] %in% names(tab); if (!do("supply") && !do("sigma")) stop("the table has no ", c(supply = "gamma", sigma = "sigma", both = "gamma or sigma")[[only]], call. = FALSE)
  meta <- list(elasticities = basename(el), trade = basename(if (is.null(raw)) dir else raw), label = get_arg("--label", basename(el)), rows = nrow(code$d), years = range(code$d$year), goods = length(code$goods), countries = length(code$countries), git_rev = tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1L], error = function(e) NA_character_), timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  o <- list(meta = meta); if (do("supply")) { say("supply"); o$supply <- ce_supply(code, tab, ce_countries(code$countries, get_arg("--countries"), rg$assign_regions), pr, chunk, say) }; if (do("sigma")) { say("sigma"); o$sigma <- ce_sigma(code, tab, pr, sx, chunk, as.integer(get_arg("--min-other-flows", sx$SXP_LEFT)), say) }
  dir.create(out, recursive = TRUE, showWarnings = FALSE); write_json(o, file.path(out, "check.json"), auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ce_md(o); con <- file(file.path(out, "check.md"), "wb"); writeLines(enc2utf8(L), con, sep = "\n", useBytes = TRUE); close(con); cat("", L[-(1:4)], sep = "\n"); say("done: ", file.path(out, "check.md"))
}
