#!/usr/bin/env Rscript
# ===========================================================================
# scripts/demand_by_year.R  (patch 0201)
#
# The demand elasticity that an exporter faces in a market, for every year: a dataset
# beside the main table, not in its place.
#
# In the main table demand_elasticity is sigma - (sigma - 1) * import_share, with the
# exporter's share of the importer's imports over 1995-2024 taken together. Shares move
# a great deal in thirty years, and a question about 2018 or 2024 needs that year's. The
# formula is the same: this script puts each year's share into it.
#
# What moves from year to year is the share alone. sigma is one number per product, the
# same in every year, so the files say what an exporter faced in a year if buyers were as
# ready to switch as in the thirty years together. Whether they were is not in them. What
# the README says about sigma's level holds for them as well.
#
# One Parquet file per year, <prefix>_demand_by_year_<year>.parquet, sorted by good,
# importer and exporter:
#   year, good (text, HS4 with its leading zero), importer, exporter
#   import_share             the exporter's share of the importer's imports of the product
#                            in the year, by value, over the flows with a recorded quantity
#                            (the ones the estimation starts from, as in the main table)
#   substitution_elasticity  sigma, by product, as in the main table
#   demand_elasticity        sigma - (sigma - 1) * import_share
# Every flow of the year has a row, also those of pairs without one in the main table,
# which has only pairs that the estimation could use. The three numbers are stored in
# single precision (seven digits), which halves the files.
#
# Checks; it stops at the first that fails:
#   1. sigma is that of the published product table (data/manifest.csv), and every product
#      of the raw cache has one;
#   2. the years taken together give the main table's import_share, pair by pair;
#   3. in every market and year the shares add up to 1, and the elasticities lie between 1
#      and sigma;
#   4. every file, read back, holds what was meant to go into it.
#
# It also writes a record of what a year's share changes: how far the elasticity of a year
# lies from the main table's, by trade, and the largest flows of the last year as examples.
#
# Usage (repo root; local, $0; about 10 minutes for all years, 6 GB of memory):
#   Rscript scripts/demand_by_year.R --raw FILE --out DIR [--years 1995:2024]
#       [--products data/derived/product/baci_hs92_v202601_elast_hs4_product_summary.csv]
#       [--table data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds]
#       [--json results/demand_by_year.json] [--md docs/results/demand_by_year.md]
# FILE: a raw cache of all products and years (*_country_hs4_raw_cache.rds). DIR: not
# data/derived, whose files are those of the manifest.
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

DBY_STEPS <- c(0.1, 0.25, 0.5)                                               # how far a year's elasticity may lie from the main table's before a flow counts as moved
DBY_FLOATS <- c("import_share", "substitution_elasticity", "demand_elasticity")
DBY_SHOW <- c(2000L, 2012L, 2018L)                                           # beside the last year, in the examples
DBY_COUNTRIES <- c("842" = "United States", "156" = "China", "276" = "Germany", "392" = "Japan", "251" = "France", "826" = "United Kingdom", "528" = "Netherlands", "380" = "Italy", "124" = "Canada", "410" = "South Korea", "344" = "Hong Kong", "484" = "Mexico", "56" = "Belgium", "724" = "Spain", "699" = "India", "702" = "Singapore", "757" = "Switzerland", "616" = "Poland", "490" = "Taiwan and other Asia", "643" = "Russia", "792" = "Turkey", "704" = "Vietnam", "764" = "Thailand", "76" = "Brazil", "36" = "Australia", "784" = "United Arab Emirates", "458" = "Malaysia", "372" = "Ireland", "682" = "Saudi Arabia", "368" = "Iraq", "579" = "Norway", "360" = "Indonesia")   # BACI's codes
DBY_GOODS <- c("2601" = "iron ore", "2701" = "coal", "2709" = "crude oil", "2710" = "refined oil", "2711" = "natural gas", "3002" = "vaccines, blood", "3004" = "medicines", "7102" = "diamonds", "7108" = "gold", "8411" = "turbines", "8471" = "computers", "8473" = "computer parts", "8507" = "batteries", "8517" = "telephones", "8525" = "transmitters, mobile phones", "8528" = "televisions", "8542" = "microchips", "8703" = "cars", "8704" = "trucks", "8708" = "vehicle parts", "8802" = "aircraft", "2933" = "drug ingredients", "2603" = "copper ore", "1201" = "soybeans", "9018" = "medical instruments")   # the HS 1992 headings of the largest flows, in short

.dby_code <- function(x) formatC(as.integer(as.character(x)), width = 4L, flag = "0")
.dby_name <- function(x, names) { n <- unname(names[as.character(x)]); ifelse(is.na(n), as.character(x), n) }

#' --years: 1995:2024, or 2012,2018,2024.
dby_years <- function(s) {
  if (!grepl("^[0-9]{4}([:,][0-9]{4})*$", s)) stop("--years takes years such as 1995:2024 or 2012,2018,2024", call. = FALSE)
  sort(unique(unlist(lapply(strsplit(s, ",")[[1L]], function(p) { q <- as.integer(strsplit(p, ":")[[1L]]); seq(q[1L], q[length(q)]) }))))
}

#' Shares and elasticities of one year (or of all years together). @param flows good, importer, exporter, cusval. @param sigma good, sigma.
#' @return good, importer, exporter, value, import_share, substitution_elasticity, demand_elasticity; one row per pair, sorted.
dby_table <- function(flows, sigma) {
  x <- flows[, .(value = sum(cusval)), keyby = .(good, importer, exporter)]; x[, import_share := value / sum(value), by = .(good, importer)]
  x[, substitution_elasticity := sigma$sigma[match(good, sigma$good)]]; x[, demand_elasticity := substitution_elasticity - (substitution_elasticity - 1) * import_share]; setkey(x, NULL); x[]
}

#' Check 3. @return NULL or what is wrong.
dby_wrong <- function(x) {
  if (anyNA(x)) return("missing values"); s <- x[, .(s = sum(import_share)), by = .(good, importer)]$s; if (max(abs(s - 1)) > 1e-9) return("shares that do not add up to 1")
  if (any(x$demand_elasticity < 1 - 1e-9 | x$demand_elasticity > x$substitution_elasticity + 1e-9)) return("elasticities outside 1 and sigma"); NULL
}

#' Check 2: the largest gap between the years' shares taken together and the main table's. @param all dby_table() of all years. @param main importer, exporter, good, import_share.
dby_gap <- function(all, main) {
  m <- main[, .(good = .dby_code(good), importer = as.integer(as.character(importer)), exporter = as.integer(as.character(exporter)), s = import_share)]; m[all, a := i.import_share, on = .(good, importer, exporter)]
  if (anyNA(m$a)) stop(sum(is.na(m$a)), " pairs of the main table have no flow in the raw cache", call. = FALSE); max(abs(m$a - m$s))
}

#' Writes a year and reads it back (check 4). @return its size in MB.
dby_write <- function(x, file) {
  y <- as.data.frame(x); tmp <- paste0(file, ".part"); type <- stats::setNames(rep(list("FLOAT"), length(DBY_FLOATS)), DBY_FLOATS)
  nanoparquet::write_parquet(y, tmp, compression = "zstd", schema = do.call(nanoparquet::parquet_schema, type)); z <- as.data.frame(nanoparquet::read_parquet(tmp))
  same <- identical(names(y), names(z)) && nrow(y) == nrow(z) && all(vapply(names(y), function(k) if (k %in% DBY_FLOATS) max(abs(z[[k]] / y[[k]] - 1)) < 1e-6 else identical(as.vector(y[[k]]), as.vector(z[[k]])), NA)); if (!same) { unlink(tmp); stop(basename(file), " read back is not what was written", call. = FALSE) }
  if (file.exists(file)) unlink(file); if (!file.rename(tmp, file)) stop("could not write ", file, call. = FALSE); file.size(file) / 1e6
}

#' How far a year lies from all years together. @return one row: rows, pairs without a row in the main table, median and 90th percentile of |difference|, and by value the median and the shares beyond DBY_STEPS.
dby_moved <- function(x, all, main_keys) {
  z <- all[x, .(value = i.value, d = abs(i.demand_elasticity - x.demand_elasticity)), on = .(good, importer, exporter)]; o <- order(z$d); w <- cumsum(z$value[o]) / sum(z$value); q <- quantile(z$d, c(0.5, 0.9), names = FALSE)
  data.table(rows = nrow(x), not_in_main = nrow(x) - nrow(main_keys[x[, .(good, importer, exporter)], on = .(good, importer, exporter), nomatch = NULL]), p50 = q[1L], p90 = q[2L], by_trade_p50 = z$d[o][which(w >= 0.5)[1L]], beyond = list(vapply(DBY_STEPS, function(k) sum(z$value[z$d > k]) / sum(z$value), 0)))
}

dby_md <- function(z, meta) {
  f <- function(v, d = 2) formatC(v, digits = d, format = "f"); n <- function(v) format(v, big.mark = ",", trim = TRUE); y <- z$years; e <- z$examples; at <- meta$example_years; last <- y[.N]
  c("# Demand elasticities by year (patch 0201)", "", sprintf("Generated by `scripts/demand_by_year.R` (rev %s, %s). What the files hold: its header.", meta$git_rev, meta$timestamp), "",
    sprintf("%d files, %s rows, %s MB. The years taken together give back the main table's import shares (largest gap %s).", nrow(y), n(sum(y$rows)), n(round(sum(y$mb))), format(signif(z$gap, 1))), "",
    sprintf("**What a year's own share changes.** In %d the elasticity of %s%% of trade lies more than %s from the main table's, of %s%% more than %s and of %s%% more than %s. Small suppliers hardly differ: their share is near 0 in any year, and their elasticity near sigma.", last$year, f(100 * last$b1, 0), DBY_STEPS[1L], f(100 * last$b2, 0), DBY_STEPS[2L], f(100 * last$b3, 0), DBY_STEPS[3L]), "",
    sprintf("| year | rows | of them not in the main table | difference from the main table's elasticity: median row | 90th percentile | median by trade | share of trade beyond %s | beyond %s | beyond %s | MB |", DBY_STEPS[1L], DBY_STEPS[2L], DBY_STEPS[3L]), "|---|---|---|---|---|---|---|---|---|---|",
    y[, sprintf("| %d | %s | %s | %s | %s | %s | %s%% | %s%% | %s%% | %s |", year, n(rows), n(not_in_main), f(p50, 3), f(p90, 3), f(by_trade_p50, 3), f(100 * b1, 0), f(100 * b2, 0), f(100 * b3, 0), f(mb, 1))], "",
    sprintf("## The largest flows of %d", last$year), "", paste0("| importer | exporter | product | sigma | main table | ", paste(at, collapse = " | "), " |"), paste0("|---|---|---|---|---|", strrep("---|", length(at))),
    e[, sprintf("| %s | %s | %s | %s | %s (%s%%) | %s |", .dby_name(importer, DBY_COUNTRIES), .dby_name(exporter, DBY_COUNTRIES), ifelse(good %in% names(DBY_GOODS), paste(good, DBY_GOODS[good]), good), f(sigma), f(main), f(100 * main_share, 0), do.call(paste, c(lapply(at, function(k) ifelse(is.na(get(paste0("e", k))), "--", sprintf("%s (%s%%)", f(get(paste0("e", k))), f(100 * get(paste0("s", k)), 0)))), sep = " | ")))], "", "The elasticity the exporter faces and, in parentheses, its share of the importer's imports of the product; --: no trade recorded in the year.")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1L])), ".."), winslash = "/"); raw <- get_arg("--raw"); out <- get_arg("--out"); if (is.null(raw) || is.null(out)) stop("usage: Rscript scripts/demand_by_year.R --raw FILE --out DIR [--years 1995:2024] [--products CSV] [--table RDS] [--json F] [--md F]", call. = FALSE)
  p <- "baci_hs92_v202601_elast"; f_prod <- get_arg("--products", file.path(root, "data/derived/product", paste0(p, "_hs4_product_summary.csv"))); f_main <- get_arg("--table", file.path(root, "data/derived/stage2b", paste0(p, "_country_hs4_fixed_sigma.rds"))); for (f in c(raw, f_prod, f_main)) if (!file.exists(f)) stop("no file ", f, call. = FALSE)
  if (startsWith(paste0(normalizePath(out, winslash = "/", mustWork = FALSE), "/"), paste0(root, "/data/derived/"))) stop("--out must lie outside data/derived, which holds the files of data/manifest.csv and no others", call. = FALSE)
  t0 <- Sys.time(); say <- function(...) cat(sprintf("[%4.1f min] ", as.numeric(difftime(Sys.time(), t0, units = "mins"))), ..., "\n", sep = ""); dir.create(out, recursive = TRUE, showWarnings = FALSE)
  man <- fread(file.path(root, "data/manifest.csv")); pin <- man[basename(local_path) == basename(f_prod)]; con <- file(f_prod, "rb"); sha <- tolower(as.vector(unclass(as.character(openssl::sha256(con))))); close(con); published <- nrow(pin) == 1L && identical(sha, tolower(pin$sha256))
  if (!published && is.null(get_arg("--products"))) stop(f_prod, " is not the table data/manifest.csv names: get it with Rscript scripts/download_outputs.R", call. = FALSE)
  sigma <- fread(f_prod, colClasses = list(character = "good"))[, .(good = .dby_code(good), sigma = substitution_elasticity)]
  d <- readRDS(raw); setDT(d); d[, setdiff(names(d), c("year", "good", "importer", "exporter", "cusval")) := NULL]; invisible(gc()); u <- unique(d$good); d[, good := .dby_code(u)[match(good, u)]]; if (length(x <- setdiff(unique(d$good), sigma$good))) stop("no published sigma for ", length(x), " products of the raw cache", call. = FALSE)
  years <- dby_years(get_arg("--years", paste(range(d$year), collapse = ":"))); if (!all(years %in% d$year)) stop("the raw cache holds ", paste(range(d$year), collapse = "-"), call. = FALSE); say(format(nrow(d), big.mark = ","), " flows, ", paste(range(d$year), collapse = "-"), ", ", uniqueN(d$good), " products")
  all <- dby_table(d, sigma); main <- as.data.table(readRDS(f_main))[, .(importer, exporter, good, import_share)]; gap <- dby_gap(all, main); if (gap > 1e-9) stop("the years taken together do not give the main table's import_share (largest gap ", format(gap), "): another raw cache, or another release", call. = FALSE); say("all years together give the main table's import shares: largest gap ", format(gap, digits = 2))
  main_keys <- main[, .(good = .dby_code(good), importer = as.integer(as.character(importer)), exporter = as.integer(as.character(exporter)))]; rm(main); show <- unique(c(years[years %in% DBY_SHOW], max(years))); res <- list(); ex <- NULL; keep <- list()
  for (y in sort(years, decreasing = TRUE)) {                                # the last year first: it names the examples
    x <- dby_table(d[year == y], sigma); if (!is.null(w <- dby_wrong(x))) stop(y, ": ", w, call. = FALSE)
    if (is.null(ex)) ex <- x[order(-value)][seq_len(min(12L, .N)), .(importer, exporter, good, sigma = substitution_elasticity)]; if (y %in% show) keep[[as.character(y)]] <- x[ex[, .(good, importer, exporter)], .(e = demand_elasticity, s = import_share), on = .(good, importer, exporter)]
    m <- dby_moved(x, all, main_keys); mb <- dby_write(x[, .(year = as.integer(y), good, importer, exporter, import_share, substitution_elasticity, demand_elasticity)], file.path(out, sprintf("%s_country_hs4_demand_by_year_%d.parquet", p, y))); b <- m$beyond[[1L]]; res[[length(res) + 1L]] <- data.table(year = as.integer(y), m[, !"beyond"], b1 = b[1L], b2 = b[2L], b3 = b[3L], mb = mb); say(y, ": ", format(nrow(x), big.mark = ","), " rows, ", round(mb, 1), " MB")
  }
  a <- all[ex[, .(good, importer, exporter)], .(main = demand_elasticity, main_share = import_share), on = .(good, importer, exporter)]; for (k in as.character(show)) set(ex, j = paste0(c("e", "s"), k), value = list(keep[[k]]$e, keep[[k]]$s)); z <- list(gap = gap, years = rbindlist(res)[order(year)], examples = cbind(ex, a))
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1L], error = function(e) NA_character_); meta <- list(script = "scripts/demand_by_year.R", products_sha256 = sha, published = published, steps = DBY_STEPS, example_years = show, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), minutes = round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1))
  json <- get_arg("--json", file.path(root, "results/demand_by_year.json")); md <- get_arg("--md", file.path(root, "docs/results/demand_by_year.md")); for (q in c(json, md)) dir.create(dirname(q), recursive = TRUE, showWarnings = FALSE)
  write_json(c(list(meta = meta), z), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- dby_md(z, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); say("done"); writeLines(c("", L[5:7], "", L[match(sprintf("## The largest flows of %d", max(years)), L):length(L)], "", paste("->", md)))
}
