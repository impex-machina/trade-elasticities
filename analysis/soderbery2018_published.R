#!/usr/bin/env Rscript
# ============================================================================
# analysis/soderbery2018_published.R  (patch 0211)
#
# Do prices and sales bear out the elasticities that Soderbery (2018) published? What is
# said here of the method's supply curves and of the level of sigma is said of this
# pipeline's estimates on BACI. His own were made from other data (Comtrade) and other
# years (1991-2007), with his code, and he has put them on his page for anyone to use:
# one omega (the inverse supply elasticity, gamma here) per importer, exporter and HS4
# heading, and one sigma per importer and heading.
#
# Two parts:
#   1. The check of analysis/check_elasticities.R, which sets any table of elasticities
#      beside BACI's prices and sales. The rule is the one it has; it was written into
#      docs/measurement_log.md, open question 3, before the numbers. Supply over three
#      years: TOO STEEP if the 95% interval of the measured price response lies below
#      what the table implies, TOO FLAT if it lies more than 0.08 above, otherwise IN
#      LINE. Sigma: as in (j) of the log.
#   2. His estimates beside this dataset's: medians, and rank correlations by product, by
#      market (importer x product) and by pair. Numbers only, nothing hangs on them.
#
# The file has rows without an estimate and some with very large ones; medians and ranks
# are used throughout, and an implied price response lies between 0 and 1 by definition.
#
# Usage (repo root; the published files in data/derived; about an hour, 10 GB of memory):
#   Rscript analysis/soderbery2018_published.R --raw RAW --codes ../BACI_HS92_V202601/country_codes_V202601.csv
#       --out ../te_soderbery [--file Elasticities_Soderbery2018.csv] [--published data/derived] [--json F] [--md F]
# RAW is the raw cache of docs/replication.md, section 1. Without --file the script fetches
# the file (119 MB) into --out; it is his and is not in this repository. --codes is the
# list of countries that comes with BACI: his countries have ISO's three letters.
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

S18_PAGE <- "https://web.ics.purdue.edu/~asoderbe/elasticities/het-elasticities/"; S18_FILE <- "Elasticities_Soderbery2018.csv"
S18_SHA <- "1d4b48d0ea83caab"                                                 # the beginning of the file's SHA-256 as fetched in May 2026; another one is reported, not refused
S18_PAPER <- list(omega_market_median = 0.712, sigma_q25 = 2.41, sigma_q75 = 3.34)   # Soderbery (2018), pp. 51-52: whether this is the paper's file

#' BACI's codes of ISO's three letters. @param codes the list of countries that comes with BACI. @return data.table(iso, code), a code per row.
s18_codes <- function(codes) {
  x <- as.data.table(codes); iso <- grep("iso.?3", names(x), ignore.case = TRUE, value = TRUE); num <- intersect(c("country_code", "code"), names(x)); if (length(iso) != 1L || !length(num)) stop("the list of countries has no column of codes or of ISO's three letters: ", paste(names(x), collapse = ", "), call. = FALSE)
  x <- data.table(iso = trimws(as.character(x[[iso]])), code = as.character(as.integer(x[[num[1L]]]))); unique(x[nzchar(iso) & !is.na(iso) & iso != "N/A" & !is.na(code)])
}

#' His table with BACI's codes and this repository's names. @return list(table = importer, exporter, good, gamma, sigma; counts).
s18_table <- function(x, codes) {
  x <- as.data.table(x); miss <- setdiff(c("iiso", "eiso", "hs4", "omega", "sigma"), names(x)); if (length(miss)) stop("the file has no column ", paste(miss, collapse = ", "), call. = FALSE); rows <- nrow(x)
  x <- x[is.finite(omega) & omega > 0 & is.finite(sigma) & sigma > 1, .(iiso, eiso, good = sprintf("%04d", as.integer(hs4)), gamma = omega, sigma)]; n <- c(rows = rows, estimated = nrow(x))
  his <- list(products = uniqueN(x$good), importers = uniqueN(x$iiso), exporters = uniqueN(x$eiso)); lost <- sort(setdiff(unique(c(x$iiso, x$eiso)), codes$iso))
  x <- merge(x, codes[, .(iiso = iso, importer = code)], by = "iiso", allow.cartesian = TRUE); x <- merge(x, codes[, .(eiso = iso, exporter = code)], by = "eiso", allow.cartesian = TRUE)
  list(table = unique(x[, .(importer, exporter, good, gamma, sigma)], by = c("importer", "exporter", "good")), counts = c(as.list(n), his, list(placed = uniqueN(x[, .(iiso, eiso, good)]), countries_not_in_baci = lost)))
}

#' A rank correlation with its 95% interval (Fisher's, with the variance for ranks). @return data.table(what, n, rho, lo, hi).
s18_rank <- function(what, a, b) { ok <- is.finite(a) & is.finite(b); n <- sum(ok); r <- if (n > 3L) stats::cor(rank(a[ok]), rank(b[ok])) else NA_real_; h <- 1.96 * sqrt(1.06 / (n - 3)); data.table(what = what, n = n, rho = r, lo = tanh(atanh(r) - h), hi = tanh(atanh(r) + h)) }

#' Both sets side by side. @param his s18_table()$table. @param main,supply this dataset's two tables. @param first its Stage-1 table.
s18_beside <- function(his, main, supply, first) {
  key <- function(d) d[, `:=`(importer = as.character(as.integer(as.character(importer))), good = sprintf("%04d", as.integer(as.character(good))))][]
  m <- unique(as.data.table(main)[, .(good = sprintf("%04d", as.integer(as.character(good))), sigma = substitution_elasticity)]); g <- key(as.data.table(supply)[, .(importer, exporter = as.character(as.integer(as.character(exporter))), good, gamma, tier)]); g <- g[is.finite(gamma) & gamma > 0]
  f <- key(as.data.table(first)[convergence == 0L & is.finite(sigma) & sigma > 1, .(importer, good, sigma)]); mk <- unique(his[, .(importer, good, sigma)]); q <- function(x) as.list(stats::setNames(stats::quantile(x, c(0.25, 0.5, 0.75), names = FALSE), c("q25", "q50", "q75")))
  hp <- merge(his[, .(gamma = stats::median(gamma)), by = good], mk[, .(sigma = stats::median(sigma)), by = good], by = "good"); op <- merge(g[, .(gamma = stats::median(gamma)), by = good], m, by = "good"); p <- merge(hp, op, by = "good", suffixes = c("", "_here"))
  b <- merge(his, g[tier < 3L], by = c("importer", "exporter", "good"), suffixes = c("", "_here")); within <- function(v, w) v - stats::ave(v, w, FUN = stats::median); cell <- paste(b$importer, b$good); s <- merge(mk, f, by = c("importer", "good"), suffixes = c("", "_here"))
  list(levels = list(gamma_pairs = list(his = q(his$gamma), here = q(g$gamma)), gamma_market_medians = list(his = q(his[, stats::median(gamma), by = .(importer, good)]$V1), here = q(g[, stats::median(gamma), by = .(importer, good)]$V1)), sigma = list(his = q(mk$sigma), here = q(m$sigma), here_stage1 = q(f$sigma))),
       ranks = rbind(s18_rank("σ, by product", p$sigma, p$sigma_here), s18_rank("γ, by product", p$gamma, p$gamma_here), s18_rank("σ, by market: his and Stage 1's", s$sigma, s$sigma_here),
                     s18_rank("the same, each product's median taken out", within(log(s$sigma - 1), s$good), within(log(s$sigma_here - 1), s$good)), s18_rank("γ, by pair", b$gamma, b$gamma_here), s18_rank("the same, each market's median taken out", within(log(b$gamma), cell), within(log(b$gamma_here), cell))))
}

#' The price response in the years nearest to his, 1995-2009, over three years, in words. @param s the supply part of the check, or NULL.
s18_early <- function(s) {
  r <- Filter(function(x) identical(x$sample, "all") && identical(x$years, "early") && as.integer(x$lag) == 3L, if (is.list(s$pairs)) s$pairs else list()); if (!length(r)) return(character(0)); f <- function(v) formatC(as.numeric(v), digits = 3L, format = "f")
  c(sprintf("In the years nearest to his, 1995 to 2009, prices rise by %s%% [%s, %s] with 1%% more sales by value over three years; his curves imply %s%%.", f(r[[1L]]$response), f(r[[1L]]$lo), f(r[[1L]]$hi), f(r[[1L]]$implied)), "")
}

s18_md <- function(o, check) {
  check <- check[!grepl("^# ", check)]; while (length(check) && !nzchar(check[1L])) check <- check[-1L]; i <- match("## Sigma", check, length(check) + 1L); check <- append(check, s18_early(o$check$supply), i - 1L)
  f <- function(v, d = 2L) formatC(v, digits = d, format = "f"); n <- function(v) format(v, big.mark = ",", trim = TRUE); L <- o$beside$levels; tr <- function(lab, a) sprintf("| %s | %s | %s |", lab, paste0(f(a$his$q50), " [", f(a$his$q25), ", ", f(a$his$q75), "]"), paste0(f(a$here$q50), " [", f(a$here$q25), ", ", f(a$here$q75), "]")); k <- o$file
  c("# The elasticities that Soderbery (2018) published, beside BACI's prices and beside this dataset", "", "Written by `analysis/soderbery2018_published.R`; its header says what is measured, and by which rule it is read.", "",
    sprintf("**The file.** [`%s`](%s), %s rows, %s of them with an estimate: %s products, %s importers, %s exporters, from Comtrade, 1991–2007. SHA-256 `%s…`. Median of the markets' median ω %s, σ between %s and %s for half of the markets; the article has %s, %s and %s.", S18_FILE, S18_PAGE, n(k$rows), n(k$estimated), n(k$products), n(k$importers), n(k$exporters), substr(k$sha256, 1L, 16L), f(L$gamma_market_medians$his$q50, 3L), f(L$sigma$his$q25), f(L$sigma$his$q75), S18_PAPER$omega_market_median, S18_PAPER$sigma_q25, S18_PAPER$sigma_q75), "",
    "## 1. Beside BACI's prices and sales", "", sub("^#+ ", "### ", check), "## 2. Beside this dataset", "", "| Median [middle half] | Soderbery (2018) | here |", "|---|---:|---:|", tr("γ, pairs (his ω)", L$gamma_pairs), tr("γ, medians of markets", L$gamma_market_medians), tr("σ: his by market, here by product", L$sigma), "",
    "| Rank correlation [95% interval] | ρ | number |", "|---|---:|---:|", sprintf("| %s | %s [%s, %s] | %s |", o$beside$ranks$what, f(o$beside$ranks$rho), f(o$beside$ranks$lo), f(o$beside$ranks$hi), n(o$beside$ranks$n)), "",
    "A market is an importer and a product. Pairs are those that both have an estimate of their own for. The intervals take the rows for independent, which pairs of one market are not.", "", sprintf("Code: `%s`, %s.", o$meta$git_rev, o$meta$date))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  raw <- get_arg("--raw"); codes <- get_arg("--codes"); out <- get_arg("--out"); if (is.null(raw) || is.null(codes) || is.null(out)) stop("usage: Rscript analysis/soderbery2018_published.R --raw RAW --codes ../BACI_HS92_V202601/country_codes_V202601.csv --out ../te_soderbery [--file ", S18_FILE, "] [--published data/derived] [--json F] [--md F]", call. = FALSE)
  file <- get_arg("--file", file.path(out, S18_FILE)); json <- get_arg("--json", "results/soderbery2018_published.json"); md <- get_arg("--md", "docs/results/soderbery2018_published.md"); P <- "baci_hs92_v202601_elast_country_hs4"; pub <- file.path(get_arg("--published", "data/derived"), c("stage2b", "stage2b", "stage1"), paste0(P, c("_fixed_sigma.rds", "_supply_for_comparison.rds", "_feenstra_sigma.rds")))
  for (p in c(raw, codes, pub)) if (!file.exists(p)) stop("not found: ", p, call. = FALSE); dir.create(out, recursive = TRUE, showWarnings = FALSE); say <- function(...) { cat(format(Sys.time(), "%H:%M"), "  ", ..., "\n", sep = ""); utils::flush.console() }
  if (!file.exists(file)) { say("fetching ", S18_PAGE, S18_FILE, ", 119 MB"); options(timeout = 1800); part <- paste0(file, ".part"); s <- tryCatch(utils::download.file(paste0(S18_PAGE, S18_FILE), part, mode = "wb", quiet = TRUE), error = function(e) conditionMessage(e), warning = function(w) conditionMessage(w))
    if (!identical(as.integer(s), 0L)) stop("the file could not be fetched (", s, "). Get it with a browser from ", S18_PAGE, " and give its place with --file", call. = FALSE); if (!file.rename(part, file)) stop("could not name ", file, call. = FALSE) }
  con <- file(file, "rb"); sha <- paste(unclass(as.character(openssl::sha256(con))), collapse = ""); close(con); if (!startsWith(sha, S18_SHA)) say("NOTE: this is not the file of May 2026 (SHA-256 ", substr(sha, 1L, 16L), "…)")
  h <- s18_table(fread(file, showProgress = FALSE), s18_codes(fread(codes, encoding = "UTF-8"))); say(format(h$counts$estimated, big.mark = ","), " estimates, ", format(nrow(h$table), big.mark = ","), " with BACI's codes"); tab <- file.path(out, "soderbery2018.rds"); saveRDS(h$table, tab)
  say("beside BACI's prices and sales: about an hour"); chk <- file.path(out, "check"); s <- system2(file.path(R.home("bin"), "Rscript"), shQuote(c("analysis/check_elasticities.R", "--elasticities", tab, "--raw", raw, "--out", chk, "--label", "Soderbery (2018), as published"))); if (!identical(as.integer(s), 0L)) stop("the check stopped", call. = FALSE)
  say("beside this dataset"); b <- s18_beside(h$table, readRDS(pub[1L]), readRDS(pub[2L]), readRDS(pub[3L])); rev <- suppressWarnings(tryCatch(system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE), error = function(e) NA))
  o <- list(meta = list(date = format(Sys.Date()), timestamp = format(Sys.time(), tz = "UTC", usetz = TRUE), git_rev = rev[1L]), file = c(list(sha256 = sha), h$counts), check = fromJSON(file.path(chk, "check.json"), simplifyVector = FALSE)[c("supply", "sigma")], beside = b)
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE); write_json(o, json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- s18_md(o, readLines(file.path(chk, "check.md"), warn = FALSE, encoding = "UTF-8")); con <- file(md, "wb"); writeLines(enc2utf8(L), con, sep = "\n", useBytes = TRUE); close(con); cat("\n"); writeLines(L); cat("\nwritten: ", json, ", ", md, "\n", sep = "")
}
