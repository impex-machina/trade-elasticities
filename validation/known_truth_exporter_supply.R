#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_exporter_supply.R  (patch 0194)
#
# One supply curve per exporter and product: can analysis/exporter_supply_census.R
# tell it from a curve per pair and measure how steep it is, and is a supply side
# built on it right? The rule for this script is in docs/measurement_log.md,
# (h), step 1.
#
# Seven kinds of panel (validation/synthetic_baci.R), each with 36 products, 45
# countries, about 25 exporters a market, 1995-2024 and one-off errors of BACI's
# kind in the quantities:
#   shared            one curve per exporter and product, median h 0.16: the level
#                     that analysis/price_response_census.R suggests for BACI;
#   shared_steep      the same with 0.7;
#   shared_inelastic  as shared, but a market spends 0.5% more on a product when its
#                     price index there rises by 1%: buyers who cannot do without it;
#   shared_elastic    the same with 0.5% less;
#   flat              a curve per pair, median gamma 0.042;
#   steep             a curve per pair, median gamma 0.7, what the published table says;
#   steep_inelastic   the same with spending that rises with the price.
# Where spending answers to prices, an exporter's own costs move what its markets
# buy, and the plainest reading of the slope goes wrong. In all of them demand and
# cost shocks go together at 0.4, half of the variance of an exporter's cost shocks
# is common to its destinations, and a third of what moves a market's spending is
# common to all products it imports. h (or gamma) differs from product to product
# (s.d. 0.7 in logs) and from exporter to exporter (0.35).
#
# The slope. The seeds of a kind are read as one panel of 108 products, the countries
# of every seed being countries of their own, and set against what the same
# regression would give if every price moved along the true curves alone; without a
# shared curve that is 0.
#
# The supply side. On each `shared` panel the pipeline runs as a release does
# (about 15 min a panel on one core). What every importer faces from every exporter,
# and its optimal tariff, then follow from the pipeline's sigmas, the panel's trade
# and ONE number for h, the level just measured (R/exporter_supply.R). The truth is
# the same worked out from the true h of every exporter and the true sigma of every
# importer. Beside it stands the table as it is released, with a gamma per pair.
#
# Usage (repo root; local, no EC2; about an hour and a quarter on one core with --run, 5 min without):
#   Rscript validation/known_truth_exporter_supply.R --out DIR [--run] [--seeds 20261034,20261035,20261036]
#       [--ncores 1] [--json results/known_truth_exporter_supply.json]
#       [--md docs/results/known_truth_exporter_supply.md] [--note TEXT]
# --run makes the panels and runs that are missing; without it finished ones are
# read. --note is added to the revision in the record.
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KTX_DESIGN <- c(20261021:20261026, 20261031:20261033)                       # seen when the rule was fixed
KTX_KINDS <- list(shared = list(gamma_level = 0.16, shock_scale = 1.6, shared_supply = TRUE), shared_steep = list(gamma_level = 0.7, shock_scale = 1.6, shared_supply = TRUE),
                  shared_inelastic = list(gamma_level = 0.16, shock_scale = 1.6, shared_supply = TRUE, spend_price = 0.5), shared_elastic = list(gamma_level = 0.16, shock_scale = 1.6, shared_supply = TRUE, spend_price = -0.5),
                  flat = list(gamma_level = 0.042, shock_scale = 1.6), steep = list(gamma_level = 0.7, shock_scale = 3), steep_inelastic = list(gamma_level = 0.7, shock_scale = 3, spend_price = 0.5))
KTX_COMMON <- list(good_sd = 0.7, importer_sd = 0.5, within_sd = 0.35, demand_sd = 0.2, demand_common = 0.6, common_cost = 0.7, shock_cor = 0.4)
KTX_VERDICT <- list(shared = "ONE CURVE", shared_steep = "ONE CURVE", shared_inelastic = "ONE CURVE", shared_elastic = c("ONE CURVE", "UNCLEAR"), flat = "NO SHARED CURVE", steep = "NO SHARED CURVE", steep_inelastic = "NO SHARED CURVE")
KTX_RULE <- list(slope = 0.05, level = 0.35, importers = 0.90, error = 0.5)

ktx_file <- function(out, kind, seed) file.path(out, sprintf("%s_%d.rds", kind, seed))
ktx_dir <- function(out, seed) file.path(out, sprintf("run_%d", seed))

#' One panel. @param sb,h,t the sourced synthetic_baci.R, known_truth_product_ranking.R and known_truth_sigma_target.R. @return its file: raw, truth (the
#'   gammas) and sigma. A `shared` panel's BACI folder is kept for the pipeline.
ktx_panel <- function(out, kind, seed, sb, h, t) {
  f <- ktx_file(out, kind, seed); if (file.exists(f)) return(f); tmp <- file.path(out, sprintf("tmp_%s_%d", kind, seed)); on.exit(unlink(tmp, recursive = TRUE), add = TRUE); a <- file.path(tmp, "a", "BACI_HS92_V202601"); b <- file.path(if (kind == "shared") ktx_dir(out, seed) else tmp, "BACI_HS92_V202601"); n <- t$KTT_IMPORTERS
  w <- do.call(sb$make_synthetic_baci_dir, c(list(a, countries = h$KTP_COUNTRIES[seq_len(n)], seed = seed, p_trade = 25 / (n - 1), lines = h$ktp_lines(), sigma_good_sd = t$KTT_SIGMA_GOOD_SD), KTX_COMMON, KTX_KINDS[[kind]])); sb$add_one_off_error(a, b, seed)
  x <- rbindlist(lapply(list.files(b, full.names = TRUE), fread, colClasses = list(character = "k")))[!is.na(q) & v > 0 & q > 0]
  saveRDS(list(raw = x[, .(cusval = sum(v), quantity = sum(q)), by = .(importer = j, exporter = i, good = substr(formatC(as.integer(k), width = 6, flag = "0"), 1, 4), year = t)], truth = as.data.table(w$gamma)[, .(importer, exporter, good = as.character(good), gamma = gamma_true)], sigma = as.data.table(w$sigma)[, .(importer, good = as.character(good), sigma = sigma_true)]), f); f
}

#' The seeds of a kind as one panel. Each seed's world has products, chapters and countries of its own: what a country buys of everything else must not
#' mix two worlds. @param stack known_truth_price_response.R's ktr_stack(), which keeps the products apart. @return raw and truth, a country's code being
#' 10,000 times the seed's number plus its own.
ktx_stack <- function(files, stack) {
  p <- stack(files); n <- length(files); C <- length(unique(substr(p$raw$good, 1L, 2L))) / n; own <- function(d) { j <- 10000L * ((as.integer(substr(d$good, 1L, 2L)) - 1L) %/% as.integer(C) + 1L); d[, `:=`(importer = as.integer(as.character(importer)) + j, exporter = as.integer(as.character(exporter)) + j)][] }; list(raw = own(p$raw), truth = own(p$truth))
}

#' A kind's slope against the truth. @param p ktx_stack() of its panels. @param es,pr the sourced censuses.
ktx_read <- function(p, kind, es, pr, regions) {
  code <- pr$prc_code(copy(p$raw)); t <- matrix(0, length(code$countries), length(code$goods)); if (isTRUE(KTX_KINDS[[kind]]$shared_supply)) { o <- unique(p$truth[, .(exporter, good, gamma)]); t[cbind(match(as.integer(o$exporter), code$countries), match(o$good, code$goods))] <- o$gamma / (1 + o$gamma) }
  z <- es$esc_measure(code, paste(es$esc_continents(regions(code$countries %% 10000L)), code$countries %/% 10000L), pr, chunk = 5e5, truth = t); r <- es$esc_reading(z$slopes, z$split, z$groups)
  b <- if (r$from == "all" && r$by != "one") z$slopes[sample == "all" & years == "all" & lag == es$ESC_MAIN, response] else r$level$slope      # one number for h: the stacked panels' HS codes stand for nothing
  list(slopes = cbind(kind = kind, z$slopes), split = cbind(kind = kind, z$split), reading = data.table(kind = kind, curve = r$curve, should_be = paste(KTX_VERDICT[[kind]], collapse = " or "), from = r$from, level = b, true = z$slopes[sample == r$from & years == "all" & lag == es$ESC_MAIN, true], by = r$by))
}

#' How far numbers are from the truth. @param p,true a positive number and its truth. @param good,importer their product and market.
#' @return median, true, level (median ln ratio), error (median absolute one), and correlations of logs: over all, between the importers of a product, between products.
ktx_score <- function(p, true, good, importer) {
  x <- data.table(p, true, good, importer)[is.finite(p) & p > 0 & is.finite(true) & true > 0]; m <- stats::median; w <- x[, .(r = stats::cor(log(p), log(true)), n = .N), by = good][n > 2L]; g <- x[, .(p = m(p), true = m(true)), by = good]
  data.table(n = nrow(x), median = m(x$p), true = m(x$true), level = m(log(x$p / x$true)), error = m(abs(log(x$p / x$true))), r = stats::cor(log(x$p), log(x$true)), r_importers = mean(w$r), r_products = stats::cor(log(g$p), log(g$true)))
}

#' The supply side built on one slope, and the released one, against the truth. @param p a panel. @param tab the pipeline's table. @param slope the response of prices
#'   to 1% more sales. @param es,xs the sourced census and R/exporter_supply.R.
#' @return a row for each of the two tables and of opt_tariff (importer x product) and supply_elasticity (pair).
ktx_supply <- function(p, tab, slope, es, xs) {
  int <- function(x) as.integer(as.character(x)); tab <- as.data.table(tab); if ("trim_reason" %in% names(tab)) tab <- tab[is.na(trim_reason)]; tab <- tab[, .(importer = int(importer), exporter = int(exporter), good = int(good), sigma, gamma, opt_tariff)]
  flows <- p$raw[, .(value = sum(cusval)), by = .(importer = int(importer), exporter = int(exporter), good = int(good))]; h <- unique(p$truth[, .(exporter = int(exporter), good = int(good), h = gamma)]); s <- p$sigma[, .(importer = int(importer), good = int(good), sigma)]; flows <- flows[h, on = .(exporter, good), nomatch = NULL][unique(s[, .(importer, good)]), on = .(importer, good), nomatch = NULL]
  true <- flows[, { I <- unique(importer); V <- unique(exporter); M <- matrix(0, length(I), length(V)); at <- cbind(match(importer, I), match(exporter, V)); M[at] <- value; hv <- h[match(V, exporter)]; G <- good[1L]; k <- s[good == G]; k <- k$sigma[match(I, k$importer)]; list(importer = importer, exporter = exporter, tariff = xs$exs_tariff(M, k, hv)[at[, 1L]], inverse = xs$exs_faced(M, k, hv)[at]) }, by = .(good = good)]
  new <- xs$exs_table(copy(flows)[, h := es$esc_h(slope)], unique(tab[, .(good, sigma)])); x <- merge(merge(true, new[, .(importer, exporter, good, new_tariff = opt_tariff, new_inverse = inverse)], by = c("importer", "exporter", "good")), tab[, .(importer, exporter, good, old_tariff = opt_tariff, old_inverse = gamma)], by = c("importer", "exporter", "good")); cells <- unique(x, by = c("importer", "good"))
  row <- function(what, table, d, p, t) cbind(what = what, table = table, ktx_score(d[[p]], d[[t]], d$good, d$importer)); rbind(row("opt_tariff", "released", cells, "old_tariff", "tariff"), row("opt_tariff", "one_curve", cells, "new_tariff", "tariff"), row("supply", "released", x, "old_inverse", "inverse"), row("supply", "one_curve", x, "new_inverse", "inverse"))
}

#' How well the pipeline's sigma stands on such a panel, product by product: correlation, error and level in ln(sigma - 1). And how the exporters' true h lie.
ktx_sigma <- function(p, tab) {
  x <- as.data.table(tab); if ("trim_reason" %in% names(x)) x <- x[is.na(trim_reason)]; int <- function(v) as.integer(as.character(v)); a <- x[, .(s = stats::median(sigma)), by = .(good = int(good))]; b <- p$sigma[, .(t = stats::median(sigma)), by = .(good = int(good))]; k <- merge(a, b, by = "good")[, .(s = log(s - 1), t = log(t - 1))]
  h <- unique(p$truth[, .(exporter, good, gamma)])$gamma; data.table(sigma_r = stats::cor(k$s, k$t), sigma_error = stats::median(abs(k$s - k$t)), sigma_level = stats::median(k$s - k$t), h_median = stats::median(h), h_sd = stats::sd(log(h)))
}

#' The rule's three parts. @param readings of all kinds. @param supply ktx_supply() of every run.
ktx_reading <- function(readings, supply) {
  m <- supply[what == "opt_tariff", lapply(.SD, mean), by = table, .SDcols = c("level", "error", "r_importers")]; n <- m[table == "one_curve"]; all <- nrow(readings) == length(KTX_KINDS)
  k <- list(k1 = all && all(abs(readings$level - readings$true) <= KTX_RULE$slope), k2 = all && all(mapply(function(k, v) v %in% KTX_VERDICT[[k]], readings$kind, readings$curve)), k3 = nrow(n) == 1L && abs(n$level) <= KTX_RULE$level && n$r_importers >= KTX_RULE$importers && n$error <= KTX_RULE$error); list(rule = k, holds = all(unlist(k)))
}

ktx_md <- function(z, meta) {
  f <- function(x, d = 2) formatC(x, digits = d, format = "f"); ci <- function(x) sprintf("%s [%s, %s]", f(x$response, 3), f(x$lo, 3), f(x$hi, 3)); r <- z$reading; yes <- function(x) if (x) "yes" else "no"; yr <- function(L) paste(L, ifelse(L > 1L, "years", "year")); lab <- c(all = "all other markets", below10 = "markets of which the exporter has less than 10%", imports = "all else that the markets import", continent = "all, against sellers of the same continent", large_flows = "all, flows of $1 million or more")
  s <- z$slopes[years == "all" & sample %in% names(lab)]; d <- z$split; m <- z$supply[, lapply(.SD, mean), by = .(what, table), .SDcols = c("median", "true", "level", "error", "r", "r_importers", "r_products")]; tb <- c(released = "as released, a gamma per pair", one_curve = "one curve per exporter"); pc <- function(x) paste0(f(100 * x, 1), "%")
  row <- function(x, first, show) sprintf("| %s | %s | %s (%s) | %s | %s | %s | %s | %s |", first, tb[x$table], show(x$median), show(x$true), f(x$error), f(x$level), f(x$r), f(x$r_importers), f(x$r_products)); hd <- c("| | table | median (the truth) | error | too high (+) or low (-) by | r, all | r, between importers | r, between products |", "|---|---|---|---|---|---|---|---|")
  c("# One supply curve per exporter, at known truth (patch 0194)", "", sprintf("Generated by `validation/known_truth_exporter_supply.R` (rev %s, %s; seeds %s, none of them used to choose the measure). The kinds of panel and what is read: the script's header.", meta$git_rev, meta$timestamp, paste(meta$seeds, collapse = ", ")), "",
    sprintf("**Reading by the rule (`docs/measurement_log.md`, (h), step 1): it %s.**", if (r$holds) "holds" else "does not hold"), "", sprintf("- K1, the level by the rule for BACI is within %s of the truth in every kind: %s.", f(KTX_RULE$slope), yes(r$rule$k1)), sprintf("- K2, the rule for BACI tells the kinds apart: %s.", yes(r$rule$k2)), sprintf("- K3, the optimal tariffs built on one curve per exporter have the right level (within %s in logs), miss the truth by %s at most at the median market, and order a product's importers as it does (r of %s or more): %s.", f(KTX_RULE$level), f(KTX_RULE$error), f(KTX_RULE$importers), yes(r$rule$k3)), "",
    "| kind | what the rule for BACI makes of it | should be | the level | read by | the truth |", "|---|---|---|---|---|---|", z$readings[, sprintf("| %s | %s | %s | %s | %s | %s |", kind, curve, should_be, f(level, 3), lab[from], f(true, 3))], "",
    "## The slope", "", "| kind | by the growth of | change over | price response to 1% more sales by value, % [95% interval] | the truth |", "|---|---|---|---|---|", s[order(match(kind, names(KTX_KINDS)), match(sample, names(lab)), lag), sprintf("| %s | %s | %s | %s | %s |", kind, lab[sample], yr(lag), ci(.SD), f(true, 3))], d[, sprintf("| %s | %s | 3 years | %s | %s |", kind, c(largest = "the largest other market", rest = "all the rest", difference = "the difference of the two")[part], ci(.SD), f(true, 3))], "",
    sprintf("## The supply side where h is about 0.16, mean of %d runs", uniqueN(z$supply$seed)), "", sprintf("Built on the level measured on these panels, %s, one number for every product and exporter (h = %s; the exporters' true ones have a median of %s and an s.d. of %s in logs). The products' sigma, on which they rest as well, correlates with the true one at %s and is off by %s in ln(sigma - 1). Errors are median absolute differences in logs, correlations are of logs.", f(z$slope, 3), f(z$slope / (1 - z$slope), 3), f(mean(z$sigma$h_median)), f(mean(z$sigma$h_sd)), f(mean(z$sigma$sigma_r)), f(mean(z$sigma$sigma_error))), "",
    hd, row(m[what == "opt_tariff"], "`opt_tariff`", pc), "", "What a pair's importer faces, as an inverse elasticity (1 / `supply_elasticity`):", "", hd, row(m[what == "supply"], "inverse", function(x) formatC(x, digits = 2, format = "fg")), "",
    "By run (`opt_tariff`):", "", hd, z$supply[what == "opt_tariff", row(.SD, seed, pc), by = seed]$V1)
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/"); out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_exporter_supply.R --out DIR [--run] [--seeds 20261034,20261035,20261036] [--ncores 1] [--json FILE] [--md FILE]"); t0 <- Sys.time(); say <- function(...) cat(sprintf("[%4.1f min] ", as.numeric(difftime(Sys.time(), t0, units = "mins"))), ..., "\n", sep = "")
  seeds <- as.integer(strsplit(get_arg("--seeds", "20261034,20261035,20261036"), ",")[[1L]]); if (anyNA(seeds)) stop("--seeds takes whole numbers"); dir.create(out, recursive = TRUE, showWarnings = FALSE); src <- function(f) { e <- new.env(); sys.source(file.path(root, f), envir = e); e }
  kt <- src("validation/known_truth_stage2.R"); kt$kt_source(root, kt); h <- src("validation/known_truth_product_ranking.R"); t <- src("validation/known_truth_sigma_target.R"); sb <- src("validation/synthetic_baci.R"); done <- function(s) file.exists(file.path(ktx_dir(out, s), "release", paste0(kt$KT_PREFIX, "_summary.txt")))
  if ("--run" %in% args) { l <- src("validation/known_truth_release.R"); for (k in names(KTX_KINDS)) for (s in seeds) { ktx_panel(out, k, s, sb, h, t); say(k, ", seed ", s) }
    for (s in seeds) if (!done(s)) { d <- file.path(ktx_dir(out, s), "release"); dir.create(d, showWarnings = FALSE); kt$kt_run(root, file.path(ktx_dir(out, s), "BACI_HS92_V202601"), d, l$KTL_FLAGS, as.integer(get_arg("--ncores", "1")), defaults_of = NULL); say("pipeline, seed ", s) } }
  files <- unlist(lapply(names(KTX_KINDS), ktx_file, out = out, seed = seeds)); if (length(m <- files[!file.exists(files)])) stop("no panel ", paste(basename(m), collapse = ", "), " in ", out, ": make them with --run"); if (length(m <- seeds[!done(seeds)])) stop("no finished run of the pipeline for seed ", paste(m, collapse = ", "), ": make it with --run")
  pr <- src("analysis/price_response_census.R"); es <- src("analysis/exporter_supply_census.R"); xs <- src("R/exporter_supply.R"); rm <- src("R/region_map.R"); ps <- src("validation/known_truth_price_response.R"); z <- lapply(names(KTX_KINDS), function(k) { r <- ktx_read(ktx_stack(ktx_file(out, k, seeds), ps$ktr_stack), k, es, pr, rm$assign_regions); say(k, " read"); r })
  z <- list(readings = rbindlist(lapply(z, `[[`, "reading")), slopes = rbindlist(lapply(z, `[[`, "slopes")), split = rbindlist(lapply(z, `[[`, "split")), slope = z[[match("shared", names(KTX_KINDS))]]$reading$level)
  runs <- lapply(seeds, function(s) { p <- readRDS(ktx_file(out, "shared", s)); tab <- readRDS(file.path(ktx_dir(out, s), "release", paste0(kt$KT_PREFIX, "_fixed_sigma.rds"))); list(supply = cbind(seed = s, ktx_supply(p, tab, z$slope, es, xs)), sigma = cbind(seed = s, ktx_sigma(p, tab))) })
  z$supply <- rbindlist(lapply(runs, `[[`, "supply")); z$sigma <- rbindlist(lapply(runs, `[[`, "sigma")); z$reading <- ktx_reading(z$readings, z$supply)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); if (!is.null(get_arg("--note"))) rev <- paste(rev, get_arg("--note")); meta <- list(script = "validation/known_truth_exporter_supply.R", seeds = seeds, seen = KTX_DESIGN, kinds = KTX_KINDS, common = KTX_COMMON, rule = KTX_RULE, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  json <- get_arg("--json", file.path(root, "results/known_truth_exporter_supply.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_exporter_supply.md")); for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(c(list(meta = meta), z), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ktx_md(z, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); writeLines(c("", L[-(1:4)], "", paste("->", md)))
}
