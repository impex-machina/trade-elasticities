#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_order_size.R  (patch 0207)
#
# On BACI an exporter's average price hardly moves when it sells more
# (analysis/price_response_census.R, analysis/exporter_supply_census.R). Is supply
# flat then, or do two slopes offset each other? Studies of single orders and
# suppliers find both slopes (R/price_studies.R): larger orders cost less a unit,
# and suppliers charge more when they sell more. BACI has neither orders nor
# suppliers. What would the two measurements on BACI show in such worlds, and
# which of them do they rule out? The rule for this script is in
# docs/next_session_queue.md, (o).
#
# Four kinds of panel (validation/synthetic_baci.R), each with 36 products, 45
# countries, about 25 exporters a market, 1995-2024 and one-off errors of BACI's
# kind in the quantities:
#   flat             costs that hardly rise (median gamma 0.01), no discount;
#   discount         the same, and a unit costs 0.15% less when a market buys 1%
#                    more from an exporter, because half of the growth goes through
#                    larger orders: the discount of 0.284% that Ganapati and
#                    Hottman (2026) find for an order 1% larger, times the 0.53 of a
#                    change in quantity that went through the size of orders when US
#                    tariffs rose;
#   discount_shared  the discount, and costs that rise by 0.16% with 1% more sales to
#                    all of the exporter's markets together: more demand in one
#                    market makes it dearer in all;
#   discount_own     the discount, and costs that rise by 0.16% with 1% more sales in
#                    the one market, as with a production line for each destination.
# 0.16 is the cost slope that offsets the discount and leaves BACI's 0.01. In all of
# them demand and cost shocks go together at 0.4, half of the variance of an exporter's
# cost shocks is common to its destinations, and a third of what moves a market's
# spending is common to all products it imports. Every sigma - 1 is half of what the
# other scripts draw, so that a discount cannot hand a market to one exporter.
#
# The two measurements, over 3 years: (a) an exporter's price in a market against its
# sales there, by the growth of the market, compared with its prices elsewhere; (h) its
# price in one market against its sales to all, by the growth of its other markets,
# compared with the other sellers there. The seeds of a kind are read as one panel of
# 108 products. A measurement rules a kind out if its 95% intervals there and on BACI lie
# further apart than the measurement has erred where the truth is known: 0.08 for (a),
# 0.05 for (h). Read as well, and not part of the rule: (b), an exporter's average price
# against its total sales.
#
# Usage (repo root; local, no EC2; about a quarter of an hour on one core with --run, 5 minutes without):
#   Rscript validation/known_truth_order_size.R --out DIR [--run] [--seeds 20261301,20261302,20261303]
#       [--kinds flat,discount,discount_shared,discount_own] [--json results/known_truth_order_size.json]
#       [--md docs/results/known_truth_order_size.md] [--note TEXT]
# --run makes the panels that are missing; without it finished ones are read. --kinds with
# fewer than four only makes panels. --note is added to the revision in the record.
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KTZ_COST <- 0.16                                                            # offsets the discount of 0.15 and leaves BACI's 0.01
KTZ_FLAT <- 0.01
KTZ_ERROR <- c(own = 0.08, all = 0.05)                                      # what the measurements have been off by at most: docs/next_session_queue.md, (g) and (h), step 1
KTZ_KINDS <- list(flat = list(gamma_level = KTZ_FLAT), discount = list(gamma_level = KTZ_FLAT, discount = TRUE), discount_shared = list(gamma_level = KTZ_COST, discount = TRUE, shared_supply = TRUE), discount_own = list(gamma_level = KTZ_COST, discount = TRUE))
KTZ_COMMON <- list(within_sd = 0.35, demand_sd = 0.2, demand_common = 0.6, common_cost = 0.7, shock_cor = 0.4, shock_scale = 1.6, sigma_scale = 0.5)
KTZ_LABEL <- c(flat = "costs flat, no discount", discount = "costs flat, larger orders cheaper", discount_shared = "costs rise with sales to all markets, larger orders cheaper", discount_own = "costs rise with sales in the market, larger orders cheaper")
KTZ_BACI <- c(own = "results/price_response_census_v0161.json", all = "results/exporter_supply_census_v0161.json")

ktz_file <- function(out, kind, seed) file.path(out, sprintf("%s_%d.rds", kind, seed))

#' One panel. @param d the discount for a market that buys 1% more. @param sb,h,t the sourced synthetic_baci.R, known_truth_product_ranking.R and
#'   known_truth_sigma_target.R. @return its file: raw, truth (the gammas: what costs do, without the discount).
ktz_panel <- function(out, kind, seed, d, sb, h, t) {
  f <- ktz_file(out, kind, seed); if (file.exists(f)) return(f); tmp <- file.path(out, sprintf("tmp_%s_%d", kind, seed)); on.exit(unlink(tmp, recursive = TRUE), add = TRUE); a <- file.path(tmp, "a", "BACI_HS92_V202601"); b <- file.path(tmp, "b", "BACI_HS92_V202601"); n <- t$KTT_IMPORTERS; k <- KTZ_KINDS[[kind]]
  w <- do.call(sb$make_synthetic_baci_dir, c(list(a, countries = h$KTP_COUNTRIES[seq_len(n)], seed = seed, p_trade = 25 / (n - 1), lines = h$ktp_lines(), sigma_good_sd = t$KTT_SIGMA_GOOD_SD, order_discount = if (isTRUE(k$discount)) d else 0), KTZ_COMMON, k[setdiff(names(k), "discount")])); sb$add_one_off_error(a, b, seed)
  x <- rbindlist(lapply(list.files(b, full.names = TRUE), fread, colClasses = list(character = "k")))[!is.na(q) & v > 0 & q > 0]
  saveRDS(list(raw = x[, .(cusval = sum(v), quantity = sum(q)), by = .(importer = j, exporter = i, good = substr(formatC(as.integer(k), width = 6, flag = "0"), 1, 4), year = t)], truth = as.data.table(w$gamma)[, .(importer, exporter, good = as.character(good), gamma = gamma_true)]), f); f
}

#' The slope of (a) that a kind's own curves imply, discount included, for each pair as prc_measure() wants it. It takes positive gammas only, so half a
#' percent is put on top of every slope; ktz_read() takes it off again.
ktz_true <- function(truth, kind, d) {
  k <- KTZ_KINDS[[kind]]; g <- (if (isTRUE(k$shared_supply)) 0 else truth$gamma) - if (isTRUE(k$discount)) d else 0; s <- g / (1 + g) + 0.5; if (any(s <= 0 | s >= 1)) stop("a slope that cannot be passed on"); truth[, .(importer, exporter, good, gamma = s / (1 - s))]
}

#' The two measurements, and (b), on a kind's panels read as one. @param p ktx_stack() of them. @param d the discount. @param pr,es the sourced censuses.
#' @return measure (own, together, all), lag, response, lo, hi, se (the wider of the two standard errors), true (what the slope should be: for `own` from
#'   the panels' curves, for `all` 0 unless the exporter's markets share its costs; missing otherwise).
ktz_read <- function(p, kind, d, pr, es, regions) {
  code <- pr$prc_code(copy(p$raw)); reg <- regions(code$countries %% 10000L); pick <- function(x, m) x[sample == "all" & years == "all", .(measure = m, lag, response, lo, hi, se = pmax(se, se_years))]
  a <- pr$prc_measure(code, ktz_true(p$truth, kind, d), region = NULL, chunk = 5e5); z <- es$esc_measure(code, paste(es$esc_continents(reg), code$countries %/% 10000L), pr, chunk = 5e5)
  own <- a$pairs[sample == "all" & years == "all"]; cbind(kind = kind, rbind(pick(a$pairs, "own")[, true := own$implied - 0.5], pick(a$together, "together")[, true := NA_real_], pick(z$slopes, "all")[, true := if (isTRUE(KTZ_KINDS[[kind]]$shared_supply)) NA_real_ else 0]))
}

#' BACI's own readings, from the two records. @param root the repository.
ktz_baci <- function(root) {
  j <- lapply(KTZ_BACI, function(f) fromJSON(file.path(root, f))); f <- function(x, m) as.data.table(x)[sample == "all" & years == "all", .(kind = "BACI", measure = m, lag, response, lo, hi, se = pmax(se, se_years), true = NA_real_)]
  rbind(f(j$own$pairs, "own"), f(j$own$together, "together"), f(j$all$slopes, "all"))
}

#' The rule: a kind is ruled out if one of the two measurements comes out differently on BACI, that is if the two 95% intervals lie further apart than
#' the measurement has erred at known truth.
#' @return kind; own_gap, all_gap (between the intervals, below 0 if they overlap); own, all (does the measurement tell the kind from BACI?); ruled_out.
ktz_reading <- function(readings, baci, main = 3L) {
  at <- function(d, m) d[measure == m & lag == main]; gap <- function(x, y) max(x$lo - y$hi, y$lo - x$hi)
  rbindlist(lapply(unique(readings$kind), function(k) { r <- readings[kind == k]; o <- gap(at(r, "own"), at(baci, "own")); a <- gap(at(r, "all"), at(baci, "all"))
    data.table(kind = k, own_gap = o, all_gap = a, own = o > KTZ_ERROR[["own"]], all = a > KTZ_ERROR[["all"]])[, ruled_out := own | all][] }))
}

ktz_md <- function(z, meta) {
  f <- function(x) formatC(x, digits = 3, format = "f"); ci <- function(x) sprintf("%s [%s, %s]", f(x$response), f(x$lo), f(x$hi)); at <- function(d, k, m, L) d[kind == k & measure == m & lag == L]; r <- rbind(z$readings, z$baci); ks <- c(names(KTZ_KINDS), "BACI"); lab <- c(KTZ_LABEL, BACI = "**BACI**"); v <- z$reading
  tab <- function(L) c("| | (a) its market | (a) in truth | (h) all its markets | (b) its average price |", "|---|---|---|---|---|", vapply(ks, function(k) { u <- at(r, k, "own", L); sprintf("| %s | %s | %s | %s | %s |", lab[[k]], ci(u), if (is.na(u$true)) "" else f(u$true), ci(at(r, k, "all", L)), ci(at(r, k, "together", L))) }, ""))
  c("# What BACI would show if larger orders were cheaper (patch 0207)", "", sprintf("Generated by `validation/known_truth_order_size.R` (rev %s, %s; seeds %s). The kinds of panel and what is read: the script's header. BACI's numbers: `%s`.", meta$git_rev, meta$timestamp, paste(meta$seeds, collapse = ", "), paste(KTZ_BACI, collapse = "`, `")), "",
    sprintf("**Reading by the rule (`docs/next_session_queue.md`, (o)).** A kind is ruled out if the intervals of a measurement, there and on BACI, lie more than %s (a) or %s (h) apart.", formatC(KTZ_ERROR[["own"]], digits = 2, format = "f"), formatC(KTZ_ERROR[["all"]], digits = 2, format = "f")), "", v[, sprintf("- %s: %s.", KTZ_LABEL[kind], fifelse(!ruled_out, "NOT RULED OUT", paste0("RULED OUT, by ", fifelse(own & all, "both measurements", fifelse(own, "(a)", "(h)")))))], "",
    sprintf("The discount: %s%% for an order 1%% larger, times the %s of a change in quantity that goes through the size of orders, makes %s%% for a market that buys 1%% more.", f(meta$discount$discount), formatC(meta$discount$part, digits = 2, format = "f"), formatC(meta$discount$used, digits = 2, format = "f")), "",
    "Percent by which an exporter's price rises when it sells 1% more, with 95% intervals: (a) in a market, against its sales there; (h) in one market, against its sales to all; (b) on average, against its sales to all. The truth of (a) follows from the panels' curves, discount included. That of (h) is 0 unless costs rise with sales to all markets.", "",
    unlist(lapply(c(3L, 1L, 5L), function(L) c(sprintf("## Changes over %d %s", L, if (L > 1L) "years" else "year"), "", tab(L), "")))) -> out; out[-length(out)]
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/"); out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_order_size.R --out DIR [--run] [--seeds 20261301,20261302,20261303] [--kinds K1,K2] [--json FILE] [--md FILE]"); t0 <- Sys.time(); say <- function(...) cat(sprintf("[%4.1f min] ", as.numeric(difftime(Sys.time(), t0, units = "mins"))), ..., "\n", sep = "")
  seeds <- as.integer(strsplit(get_arg("--seeds", "20261301,20261302,20261303"), ",")[[1L]]); kinds <- strsplit(get_arg("--kinds", paste(names(KTZ_KINDS), collapse = ",")), ",")[[1L]]; if (anyNA(seeds) || !all(kinds %in% names(KTZ_KINDS))) stop("--seeds takes whole numbers, --kinds names out of ", paste(names(KTZ_KINDS), collapse = ", ")); dir.create(out, recursive = TRUE, showWarnings = FALSE)
  src <- function(f) { e <- new.env(); sys.source(file.path(root, f), envir = e); e }; d <- src("R/price_studies.R")$price_studies_discount(); d$used <- round(d$taken_off, 2)
  if ("--run" %in% args) { sb <- src("validation/synthetic_baci.R"); h <- src("validation/known_truth_product_ranking.R"); t <- src("validation/known_truth_sigma_target.R"); for (k in kinds) for (s in seeds) { ktz_panel(out, k, s, d$used, sb, h, t); say(k, ", seed ", s) } }
  files <- unlist(lapply(kinds, ktz_file, out = out, seed = seeds)); if (length(m <- files[!file.exists(files)])) stop("no panel ", paste(basename(m), collapse = ", "), " in ", out, ": make them with --run"); if (!setequal(kinds, names(KTZ_KINDS))) { say("panels made; the reading needs all four kinds"); quit(save = "no") }
  pr <- src("analysis/price_response_census.R"); es <- src("analysis/exporter_supply_census.R"); rm <- src("R/region_map.R"); ps <- src("validation/known_truth_price_response.R"); ks <- src("validation/known_truth_exporter_supply.R")
  z <- list(readings = rbindlist(lapply(names(KTZ_KINDS), function(k) { r <- ktz_read(ks$ktx_stack(ktz_file(out, k, seeds), ps$ktr_stack), k, d$used, pr, es, rm$assign_regions); say(k, " read"); r })), baci = ktz_baci(root)); z$reading <- ktz_reading(z$readings, z$baci)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); if (!is.null(get_arg("--note"))) rev <- paste(rev, get_arg("--note")); meta <- list(script = "validation/known_truth_order_size.R", seeds = seeds, kinds = KTZ_KINDS, common = KTZ_COMMON, discount = d, allowance = as.list(KTZ_ERROR), git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  json <- get_arg("--json", file.path(root, "results/known_truth_order_size.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_order_size.md")); for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(c(list(meta = meta), z), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ktz_md(z, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); writeLines(c("", L[-(1:4)], "", paste("->", md)))
}
