#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_price_response.R  (patch 0192)
#
# Does analysis/price_response_census.R read the level of supply right where the
# truth is known, and does its rule give the right answer? The rule for this
# script is in docs/next_session_queue.md, (g), step 1.
#
# Four kinds of panel (validation/synthetic_baci.R), each with 36 products, 45
# countries, about 25 exporters a market, 1995-2024 and one-off errors of BACI's
# kind in the quantities:
#   flat      one supply curve per pair, median gamma 0.042: an exporter's price
#             rises by about 0.04% when it sells 1% more;
#   middling  the same with 0.25 (about 0.2%);
#   steep     the same with 0.7 (about 0.4%), what the published table claims;
#   shared    one supply curve per exporter and product, in its sales to all
#             markets together, median 0.7. A pair's own market has no slope then.
# In all of them demand and cost shocks go together (correlation 0.4), as when
# better varieties cost more; every version of the estimator takes that not to
# happen. Markets' spending moves (s.d. 0.2 a year), and half of the variance of
# an exporter's cost shocks is common to its destinations. The shocks are scaled so
# that a pair's sales move from year to year about as much as in BACI: a median
# absolute change of 0.5 to 0.6 in logs (imports of the United States and China
# in a public extract: 0.5 and 0.6).
#
# The three seeds of a kind are read as one panel of 108 products. Each is read
# twice: against its true gammas, which says how far the slopes are off, and
# against a table that claims steep supply, the true gammas times 0.7 over their
# level, which says what the rule makes of it.
#
# Usage (repo root; local, no EC2; about 9 minutes on one core to make the
# panels, 4 to read them):
#   Rscript validation/known_truth_price_response.R --out DIR [--run] [--kinds flat,shared,middling,steep]
#       [--seeds 20261027,20261028,20261029] [--json results/known_truth_price_response.json]
#       [--md docs/results/known_truth_price_response.md] [--note TEXT]
# --run makes the panels that are missing; without it finished ones are read.
# --note is added to the revision in the record, as in "with patch 0192".
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KTR_DESIGN <- 20261021:20261022                                             # seen when the rule was fixed
KTR_KINDS <- list(flat = list(gamma_level = 0.042, shock_scale = 1.6), shared = list(gamma_level = 0.7, shock_scale = 1.6, shared_supply = TRUE),
                  middling = list(gamma_level = 0.25, shock_scale = 2.4), steep = list(gamma_level = 0.7, shock_scale = 3))
KTR_COMMON <- list(good_sd = 0.7, importer_sd = 0.5, within_sd = 0.35, demand_sd = 0.2, common_cost = 0.7, shock_cor = 0.4)
KTR_CLAIM <- 0.7                                                            # the level the table claims in every kind
KTR_VERDICT <- list(flat = c("TOO HIGH", "FLAT AS WELL"), shared = c("TOO HIGH", "SLOPES UP"), steep = c("IN LINE", "SLOPES UP"))

#' One panel. @param sb,h,t the sourced synthetic_baci.R, known_truth_product_ranking.R and known_truth_sigma_target.R. @return file with raw, truth.
ktr_panel <- function(out, kind, seed, sb, h, t) {
  f <- file.path(out, sprintf("%s_%d.rds", kind, seed)); if (file.exists(f)) return(f); tmp <- file.path(out, sprintf("tmp_%s_%d", kind, seed)); on.exit(unlink(tmp, recursive = TRUE), add = TRUE); a <- file.path(tmp, "a", "BACI_HS92_V202601"); b <- file.path(tmp, "b", "BACI_HS92_V202601"); n <- t$KTT_IMPORTERS
  w <- do.call(sb$make_synthetic_baci_dir, c(list(a, countries = h$KTP_COUNTRIES[seq_len(n)], seed = seed, p_trade = 25 / (n - 1), lines = h$ktp_lines(), sigma_good_sd = t$KTT_SIGMA_GOOD_SD), KTR_COMMON, KTR_KINDS[[kind]])); sb$add_one_off_error(a, b, seed)
  x <- rbindlist(lapply(list.files(b, full.names = TRUE), fread, colClasses = list(character = "k")))[!is.na(q) & v > 0 & q > 0]
  saveRDS(list(raw = x[, .(cusval = sum(v), quantity = sum(q)), by = .(importer = j, exporter = i, good = substr(formatC(as.integer(k), width = 6, flag = "0"), 1, 4), year = t)], truth = as.data.table(w$gamma)[, .(importer, exporter, good = as.character(good), gamma = gamma_true)]), f); f
}

#' The seeds of a kind as one panel: each seed's products under codes, and in chapters, of their own.
ktr_stack <- function(files) {
  p <- lapply(files, readRDS); goods <- sort(unique(p[[1L]]$raw$good)); ch <- substr(goods, 1L, 2L); C <- length(unique(ch)); if (C * length(p) > 97L) stop("too many panels to give each product a chapter of its own"); k <- ave(seq_along(goods), ch, FUN = seq_along)
  new <- function(d, j) { d <- copy(d); d[, good := sprintf("%02d%02d", (j - 1L) * C + match(ch, unique(ch)), k)[match(good, goods)]][] }
  list(raw = rbindlist(lapply(seq_along(p), function(j) new(p[[j]]$raw, j))), truth = rbindlist(lapply(seq_along(p), function(j) new(p[[j]]$truth, j))))
}

#' A kind read against its truth and against the claim. @param pr the sourced census. @param regions countries -> region.
#' @return pairs, together (rows of prc_measure() with `true`, the slope there should be), products (against the truth), reading and factor (against the claim).
ktr_read <- function(p, kind, pr, regions) {
  code <- pr$prc_code(copy(p$raw)); m <- function(g) pr$prc_measure(code, p$truth[, .(importer, exporter, good, gamma = gamma * g)], region = regions(code$countries), chunk = 5e5)
  a <- m(1); b <- m(KTR_CLAIM / KTR_KINDS[[kind]]$gamma_level); shared <- isTRUE(KTR_KINDS[[kind]]$shared_supply); own <- unique(p$truth[, .(exporter, good, s = gamma / (1 + gamma))])
  z <- list(pairs = cbind(kind = kind, a$pairs[, true := if (shared) 0 else implied][, claimed := b$pairs$implied][, implied := NULL]), together = cbind(kind = kind, a$together[, true := if (shared) stats::median(own$s) else implied][, claimed := b$together$implied][, implied := NULL]), products = cbind(kind = kind, a$products), factor = data.table(kind = kind, true = if (shared) 0 else KTR_KINDS[[kind]]$gamma_level / KTR_CLAIM, response = b$factor$response, lo = b$factor$lo, hi = b$factor$hi))
  z$reading <- c(list(kind = kind), pr$prc_reading(b$pairs, b$together, b$products)[c("pairs", "together", "products")]); z
}

#' The rule's three parts. @param pairs,together,readings of all kinds.
ktr_reading <- function(pairs, together, readings, main = 3L) {
  a <- pairs[sample == "all" & years == "all"]; b <- together[sample == "all" & years == "all" & lag == main]; v <- vapply(names(KTR_VERDICT), function(k) identical(unname(unlist(readings[kind == k, .(pairs, together)])), KTR_VERDICT[[k]]), NA)
  k <- list(k1 = all(abs(a$response - a$true) <= 0.1), k2 = all(abs(b$response - b$true) <= 0.1), k3 = all(v)); list(rule = k, holds = all(unlist(k)))
}

ktr_md <- function(z, meta) {
  f <- function(x, d = 2) formatC(x, digits = d, format = "f"); ci <- function(x, d) sprintf("%s [%s, %s]", f(x$response, d), f(x$lo, d), f(x$hi, d)); r <- z$reading; yr <- function(L) paste(L, ifelse(L > 1L, "years", "year")); of <- function(t, s, y = "all") t[sample == s & years == y]
  hd <- function(...) c(sprintf("| %s |", paste(c(...), collapse = " | ")), sprintf("|%s", strrep("---|", length(c(...))))); row <- function(x, d, by = NULL) x[, sprintf("| %s%s | %s | %s | %s | %s |", kind, if (is.null(by)) "" else paste(" |", by[sample]), yr(lag), ci(.SD, d), f(true, d), f(claimed))]; cols <- c("change over", "price response [95% interval]", "the truth", "what the table claims")
  c("# The price response at known truth (patch 0192)", "", sprintf("Generated by `validation/known_truth_price_response.R` (rev %s, %s; seeds %s, none of them used to choose the measure). The kinds of panel and what is read: the script's header.", meta$git_rev, meta$timestamp, paste(meta$seeds, collapse = ", ")), "",
    sprintf("**Reading by the rule (`docs/next_session_queue.md`, (g), step 1): it %s.**", if (r$holds) "holds" else "does not hold"), "", sprintf("- K1, (a) is within 0.10 of the truth at every horizon in every kind: %s.", if (r$rule$k1) "yes" else "no"), sprintf("- K2, (b) is within 0.10 of the truth over 3 years in every kind: %s.", if (r$rule$k2) "yes" else "no"), sprintf("- K3, the rule for BACI gives the right answer against a table that claims steep supply: %s.", if (r$rule$k3) "yes" else "no"), "",
    "What the rule for BACI makes of each kind against that claim:", "", hd("kind", "a pair's own market", "an exporter's markets together", "the products' order in the other half"), z$readings[, sprintf("| %s | %s | %s | %s |", kind, pairs, together, products)], "",
    "## (a) A pair's own market", "", hd("kind", cols), row(of(z$pairs, "all"), 3), "", "Two other ways to read it. That a market's spending does not hang on one exporter's price, which the first one needs, is true in these panels.", "", hd("kind", "read by", cols), row(rbind(of(z$pairs, "market"), of(z$pairs, "small_shares"))[order(match(kind, names(KTR_KINDS)))], 3, c(market = "the growth of the whole market", small_shares = "pairs below 5% of their market")), "",
    "The factor by which the claimed gammas would have to be multiplied to give the response over 3 years (no part of the rule):", "", hd("kind", "found [95% interval]", "the truth"), z$factors[, { g <- function(k) ifelse(is.na(k), "more than 1", f(k)); sprintf("| %s | %s [%s, %s] | %s |", kind, g(response), g(lo), g(hi), f(true)) }], "",
    "## (b) An exporter's markets together", "", hd("kind", cols), row(of(z$together, "all"), 2), "", "The truth for `shared` is the median slope of the exporters' curves.", "",
    "## Products", "", "Each product's own slope, as in (a). Rank correlations.", "", hd("kind", "change over", "products", "share of the spread that is real", "order in the other half", "with the true gammas"), z$products[, sprintf("| %s | %s | %d | %s%% | %s | %s |", kind, yr(lag), products, f(100 * real, 0), f(halves), f(with_published))])
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/"); out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_price_response.R --out DIR [--run] [--kinds flat,shared,middling,steep] [--seeds 20261027,20261028,20261029] [--json FILE] [--md FILE]"); t0 <- Sys.time(); say <- function(...) cat(sprintf("[%4.1f min] ", as.numeric(difftime(Sys.time(), t0, units = "mins"))), ..., "\n", sep = "")
  seeds <- as.integer(strsplit(get_arg("--seeds", "20261027,20261028,20261029"), ",")[[1L]]); kinds <- strsplit(get_arg("--kinds", paste(names(KTR_KINDS), collapse = ",")), ",")[[1L]]; if (anyNA(seeds) || !all(kinds %in% names(KTR_KINDS))) stop("--seeds takes whole numbers, --kinds names out of ", paste(names(KTR_KINDS), collapse = ", ")); dir.create(out, recursive = TRUE, showWarnings = FALSE)
  src <- function(f) { e <- new.env(); sys.source(file.path(root, f), envir = e); e }; if ("--run" %in% args) { sb <- src("validation/synthetic_baci.R"); h <- src("validation/known_truth_product_ranking.R"); t <- src("validation/known_truth_sigma_target.R"); for (k in kinds) for (s in seeds) { ktr_panel(out, k, s, sb, h, t); say(k, ", seed ", s) } }
  f <- function(k) file.path(out, sprintf("%s_%d.rds", k, seeds)); miss <- unlist(lapply(kinds, f)); miss <- miss[!file.exists(miss)]; if (length(miss)) stop("no panel ", paste(basename(miss), collapse = ", "), " in ", out, ": make them with --run"); if (!setequal(kinds, names(KTR_KINDS))) { say("panels made; the reading needs all four kinds"); quit(save = "no") }
  pr <- src("analysis/price_response_census.R"); rm <- src("R/region_map.R"); z <- lapply(kinds, function(k) { r <- ktr_read(ktr_stack(f(k)), k, pr, rm$assign_regions); say(k, " read"); r }); z <- list(readings = rbindlist(lapply(z, function(x) as.data.table(x$reading))), pairs = rbindlist(lapply(z, `[[`, "pairs")), together = rbindlist(lapply(z, `[[`, "together")), products = rbindlist(lapply(z, `[[`, "products")), factors = rbindlist(lapply(z, `[[`, "factor"))); z$reading <- ktr_reading(z$pairs, z$together, z$readings)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); if (!is.null(get_arg("--note"))) rev <- paste(rev, get_arg("--note")); meta <- list(script = "validation/known_truth_price_response.R", seeds = seeds, kinds = KTR_KINDS, common = KTR_COMMON, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  json <- get_arg("--json", file.path(root, "results/known_truth_price_response.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_price_response.md")); for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(c(list(meta = meta), z), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ktr_md(z, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); cat("\n", paste(L[-(1:4)], collapse = "\n"), "\n\n-> ", md, "\n", sep = "")
}
