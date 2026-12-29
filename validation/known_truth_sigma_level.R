#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_sigma_level.R  (patch 0197)
#
# Panels whose prices and sales move as BACI's do, at three levels of the true
# sigma. Two questions: does analysis/sigma_exporter_prices_census.R measure the
# level and the products' order, and what do the released settings return? The
# rule for the first is in docs/next_session_queue.md, (j), step 1; the second is
# described.
#
# What earlier panels lacked. On those of validation/known_truth_flat_supply.R a
# pair's lasting price and sales changes correlate at about -0.7: what gets dearer
# for good sells less, which is all an estimator needs to see. On BACI the two
# hardly move together. In a public extract of it (Hugging Face,
# ngc443538/BACI_HS07_Y2009_Y2023_CHN_USA_iso3: imports of the United States and
# China, HS 2007, 2009-2023) the median product's lasting variance of price, its
# covariance with sales and the variance of sales are 0.098, 0.006 and 0.424 for the
# United States and 0.111, 0.014 and 0.552 for China. The panels here come close to
# that at every level of sigma, by the size of the demand shocks and by how far they
# go together with cost shocks: what gets dearer is at the same time more wanted, as
# when its quality rises. The estimator takes that not to happen.
#
# The panels (validation/synthetic_baci.R): 36 products, 45 countries, 1995-2024,
# one-off errors of BACI's kind in the quantities, markets' spending that moves, half
# of the variance of an exporter's cost shocks common to its destinations. Supply is
# nearly flat, with a median gamma of 0.018; over the flows that are read, prices rise
# by 0.026 to 0.028% with 1% more sales, as on BACI. All of
# an exporter's products share a yearly cost change (s.d. 0.035), a yearly change in
# the demand for them (0.15) and a one-off error in the records (0.025), so that an
# exporter's average price and average sales move over 3 years by about 0.09 and
# 0.26, as in the extract (0.08 to 0.11 and 0.25 to 0.28). The three kinds:
#   low      median sigma about 1.7
#   middle   about 2.9
#   high     about 3.8
# Four seeds of a kind, others for each kind, are read as one panel of 144 products
# and 180 exporters.
#
# The measure is given the supply slope of the panel and set against the true sigmas
# (a product's: the mean over its importers, weighted by their flows). The rule for
# BACI then reads it four ways: against the truth; against twice and half the true
# sigma - 1; and, for the order, against sigmas dealt out so that each third of the
# products has as many high true ones as low ones.
#
# The released settings run on two panels of each kind, without the refreshes of
# gamma_V, which leave sigma as it is.
#
# Usage (repo root; local, no EC2; about an hour on one core with --run, 5 min without):
#   Rscript validation/known_truth_sigma_level.R --out DIR [--run] [--kinds low,middle,high]
#       [--ncores 1] [--json results/known_truth_sigma_level.json]
#       [--md docs/results/known_truth_sigma_level.md] [--note TEXT]
# --run makes the panels and runs that are missing (of --kinds only); without it
# finished ones are read. --note is added to the revision in the record.
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KTV_DESIGN <- 20261021:20261028                                             # seen when the rule was fixed
KTV_SEEDS <- list(low = 20261037:20261040, middle = 20261041:20261044, high = 20261045:20261048)
KTV_KINDS <- list(low = list(sigma_scale = 0.35, shock_cor = 0.40, demand_scale = 0.92), middle = list(sigma_scale = 1, shock_cor = 0.87, demand_scale = 1.10), high = list(sigma_scale = 1.5, shock_cor = 0.95, demand_scale = 1.5))
KTV_COMMON <- list(shock_scale = 3, cost_scale = 0.45, gamma_level = 0.018, good_sd = 0.7, importer_sd = 0.5, within_sd = 0.35, demand_sd = 0.2, common_cost = 0.7, exporter_cost = 0.035, exporter_demand = 0.15)
KTV_ERROR <- 0.025                                                          # an exporter's one-off error, the same in all its quantities of a year
KTV_RUNS <- 2L                                                              # panels of a kind the pipeline runs on
KTV_LEFT <- 50L                                                             # flows of other chapters behind an exporter's averages (200 on BACI)
KTV_BACI <- list(us = c(var_p = 0.098, cov = 0.006, var_v = 0.424), china = c(var_p = 0.111, cov = 0.014, var_v = 0.552))
KTV_TIMES <- c(1, 2, 0.5)                                                   # the true sigma - 1 times this in the place of the published one

ktv_dir <- function(out, kind, seed) file.path(out, sprintf("%s_%d", kind, seed))
ktv_file <- function(out, kind, seed) file.path(ktv_dir(out, kind, seed), "panel.rds")

#' How prices and sales move in a panel. @param raw importer, exporter, good, year, cusval, quantity.
#' @return var_p, cov, var_v: the median product's lasting variance of price, its covariance with sales and the variance of sales, from annual changes times
#'   the three-year change around them, net of the market's mean; sd_p, sd_r: s.d. of an exporter's average change over 3 years, flows of 100 thousand or more.
ktv_moves <- function(raw) {
  d <- copy(raw)[, `:=`(p = log(cusval / quantity), r = log(cusval))]; b <- d[, .(importer, exporter, good, year, p, r)]; at <- function(k) b[d[, .(importer, exporter, good, year = year + k)], on = .(importer, exporter, good, year)][, .(p, r)]; a1 <- at(-1L); f <- at(1L); g <- at(-2L)
  x <- cbind(b[, .(importer, good, year)], p1 = b$p - a1$p, r1 = b$r - a1$r, p3 = f$p - g$p, r3 = f$r - g$r)[is.finite(p1) & is.finite(p3) & abs(p1) < 2]; x[, n := .N, by = .(importer, good, year)]; x <- x[n >= 4]; x[, `:=`(p1 = p1 - mean(p1), r1 = r1 - mean(r1), p3 = p3 - mean(p3), r3 = r3 - mean(r3)), by = .(importer, good, year)]; m <- x[, .(vp = mean(p1 * p3), vv = mean(r1 * r3), c = mean(p1 * r3 + r1 * p3) / 2), by = good]
  a3 <- at(-3L); y <- cbind(b[, .(importer, exporter, good, year)], p = b$p - a3$p, r = b$r - a3$r, r0 = a3$r)[is.finite(p) & r0 >= log(100)]; y[, n := .N, by = .(importer, good, year)]; y <- y[n >= 4]; y[, `:=`(p = p - mean(p), r = r - mean(r)), by = .(importer, good, year)]; e <- y[, .(p = mean(p), r = mean(r), n = .N), by = .(exporter, year)][n >= KTV_LEFT]
  list(var_p = stats::median(m$vp), cov = stats::median(m$c), var_v = stats::median(m$vv), sd_p = stats::sd(e$p), sd_r = stats::sd(e$r))
}

#' A BACI folder summed over the HS6 lines of each product, flows without a quantity left out.
ktv_raw <- function(dir) { x <- rbindlist(lapply(list.files(dir, full.names = TRUE), fread, colClasses = list(character = "k")))[!is.na(q) & v > 0 & q > 0]; x[, .(cusval = sum(v), quantity = sum(q)), by = .(importer = j, exporter = i, good = substr(formatC(as.integer(k), width = 6, flag = "0"), 1, 4), year = t)] }

#' One panel. @param sb,h,t the sourced synthetic_baci.R, known_truth_product_ranking.R and known_truth_sigma_target.R. @param keep keep its BACI folder for the
#'   pipeline. @return its file: raw, truth, slope (the mean supply slope over the flows of 100 thousand or more) and moves.
ktv_panel <- function(out, kind, seed, sb, h, t, keep = FALSE) {
  f <- ktv_file(out, kind, seed); if (file.exists(f)) return(f); w <- ktv_dir(out, kind, seed); tmp <- file.path(w, "tmp"); on.exit(unlink(tmp, recursive = TRUE), add = TRUE); a <- file.path(tmp, "BACI_HS92_V202601"); b <- file.path(if (keep) w else file.path(tmp, "b"), "BACI_HS92_V202601"); n <- t$KTT_IMPORTERS
  truth <- do.call(sb$make_synthetic_baci_dir, c(list(a, countries = h$KTP_COUNTRIES[seq_len(n)], seed = seed, p_trade = 10.5 / (n - 1), lines = h$ktp_lines(), sigma_good_sd = t$KTT_SIGMA_GOOD_SD), KTV_COMMON, KTV_KINDS[[kind]])); sb$add_one_off_error(a, b, seed, exporter_sd = KTV_ERROR)
  raw <- ktv_raw(b)
  g <- as.data.table(truth$gamma)[, .(importer = as.integer(importer), exporter = as.integer(exporter), good = as.character(good), s = gamma_true / (1 + gamma_true))]; n <- raw[cusval >= 100, .N, by = .(importer, exporter, good)]; slope <- g[n, on = .(importer, exporter, good)][!is.na(s), sum(s * N) / sum(N)]
  saveRDS(list(raw = raw, truth = truth, slope = slope, moves = ktv_moves(raw)), f); f
}

#' How prices and sales move in a panel of validation/known_truth_flat_supply.R, from which patch 0193 concluded that sigma can be used. @param kf that
#' script, sourced. @return its file: ktv_moves() and the seed.
ktv_earlier <- function(out, kf, sb, h, t, seed = kf$KTF_SEEN) {
  f <- file.path(out, "earlier.rds"); if (file.exists(f)) return(f); tmp <- file.path(out, "tmp_earlier"); on.exit(unlink(tmp, recursive = TRUE), add = TRUE); b <- file.path(kf$ktf_panel(tmp, seed, kf$KTF_COR, sb, h, t), "BACI_HS92_V202601"); saveRDS(c(list(seed = seed), ktv_moves(ktv_raw(b))), f); f
}

#' The seeds of a kind as one panel, each with products and countries of its own (chapters may be shared: no exporter sells in two panels). @return raw; sigma: good, sigma (the mean over the importers,
#' weighted by their flows of 100 thousand or more); slope: the mean of the panels'.
ktv_stack <- function(files) {
  p <- lapply(files, readRDS); goods <- sort(unique(p[[1L]]$raw$good)); ch <- substr(goods, 1L, 2L); k <- ave(seq_along(goods), ch, FUN = seq_along); if (max(k) * length(p) > 99L) stop("too many panels to give each product a code of its own"); new <- function(g, j) sprintf("%s%02d", ch, (j - 1L) * max(k) + k)[match(g, goods)]
  raw <- rbindlist(lapply(seq_along(p), function(j) copy(p[[j]]$raw)[, `:=`(good = new(good, j), importer = as.integer(importer) + 10000L * j, exporter = as.integer(exporter) + 10000L * j)])); s <- rbindlist(lapply(seq_along(p), function(j) as.data.table(p[[j]]$truth$sigma)[, .(importer = as.integer(importer) + 10000L * j, good = new(as.character(good), j), s = sigma_true)]))
  s <- s[raw[cusval >= 100, .N, by = .(importer, good)], on = .(importer, good)][, .(sigma = sum(s * N) / sum(N)), by = good]; list(raw = raw, sigma = s, slope = mean(vapply(p, `[[`, 0, "slope")))
}

#' The true sigmas dealt out among the products so that every third of what is dealt goes to as many products with a high true one as with a low one.
ktv_deal <- function(s) { n <- length(s); o <- order(s); hand <- rep(c(1L, 2L, 3L, 3L, 2L, 1L), length.out = n); v <- sort(s); third <- rep(1:3, tabulate(hand, 3L)); new <- numeric(n); for (k in 1:3) new[o[hand == k]] <- v[third == k]; new }

#' A kind read by the measure. @param x ktv_stack(). @param sx,pr the sourced censuses.
#' @return levels, thirds: sxp_measure()'s, `published` being the truth; verdicts: by horizon and KTV_TIMES; order, dealt: the order's verdict on the true
#'   order and on the sigmas dealt out; products: how many single products could be read and how their order follows the truth.
ktv_read <- function(x, sx, pr) {
  slope <- c(measured = x$slope, none = 0, steepest = sx$SXP_SLOPE[["steepest"]]); one <- function(s) sx$sxp_measure(pr$prc_code(copy(x$raw)), s, pr = pr, slope = slope, slope_se = 0, chunk = 6e5, left = KTV_LEFT); z <- one(x$sigma); d <- one(copy(x$sigma)[, sigma := ktv_deal(sigma)]); p <- z$products[net == FALSE]
  list(levels = z$levels[sample == "all" & years == "all"], thirds = z$thirds, verdicts = CJ(lag = c(sx$SXP_MAIN, sx$SXP_LONG), times = KTV_TIMES, sorted = FALSE)[, verdict := mapply(function(L, k) sx$sxp_level(z$levels, L, k, x$slope), lag, times)][], order = sx$sxp_order(z$thirds), dealt = sx$sxp_order(d$thirds), slope = x$slope,
       products = if ("with_published" %in% names(p)) p[, .(products, of, r = with_published, lo = with_published_lo, hi = with_published_hi)] else p[, .(products, of, r = NA_real_, lo = NA_real_, hi = NA_real_)])
}

#' What the released settings return on a panel. @param d the run's folder. @param truth the panel's.
ktv_released <- function(d, truth, prefix) {
  x <- as.data.table(readRDS(file.path(d, paste0(prefix, "_fixed_sigma.rds")))); if ("trim_reason" %in% names(x)) x <- x[is.na(trim_reason)]; m <- merge(x[, .(sigma = stats::median(sigma)), by = .(good = as.integer(as.character(good)))], as.data.table(truth$sigma)[, .(true = stats::median(sigma_true)), by = .(good = as.integer(as.character(good)))], by = "good"); y <- log(m$sigma - 1); t <- log(m$true - 1)
  p <- fread(file.path(d, paste0(prefix, "_sigma_update_pass1.csv"))); list(true = stats::median(m$true), sigma = stats::median(m$sigma), r = stats::cor(y, t), error = stats::median(abs(y - t)), at_cap = mean(p$status == "ceiling"))
}

#' The rule, T1 to T3. @param v one row per kind, horizon and factor: kind, lag, times, verdict. @param o one row per kind: order, dealt.
ktv_reading <- function(v, o, main = 3L) {
  t1 <- !any(v[times == 1, verdict] %in% c("TOO HIGH", "TOO LOW")); d <- v[times == 2 & lag == main, verdict]; t2 <- sum(d == "TOO HIGH") >= 2L && !any(d == "IN LINE"); t3 <- sum(o$order == "BORNE OUT") >= 2L && !any(o$order == "NOT BORNE OUT") && !any(o$dealt == "BORNE OUT"); list(T1 = t1, T2 = t2, T3 = t3, holds = t1 && t2 && t3)
}

ktv_md <- function(z, meta) {
  f <- function(x, d = 2) ifelse(is.finite(x), formatC(x, digits = d, format = "f"), "--"); ci <- function(x) sprintf("%s [%s, %s]", f(x$sigma), f(x$lo), f(x$hi)); yr <- function(L) paste(L, ifelse(L > 1L, "years", "year")); r <- z$reading; K <- names(KTV_KINDS); L <- z$levels[slope > 0 & slope < 0.1]; yes <- function(b) if (b) "holds" else "does not hold"
  cell <- function(k, b, nt, l) { x <- L[kind == k & by == b & net == nt & lag == l]; if (nrow(x)) ci(x[1L]) else "--" }; true <- function(k, l) f(L[kind == k & by == "around" & net == FALSE & lag == l, published][1L]); lv <- sort(unique(L$lag)); vd <- function(k, l, x) z$verdicts[kind == k & lag == l & times == x, verdict]; u <- z$released
  c("# Sigma's level and order at known truth, on panels that move as BACI does (patch 0197)", "", sprintf("Generated by `validation/known_truth_sigma_level.R` (rev %s, %s). Panels and rule: its header and `docs/next_session_queue.md`, (j), step 1. Seeds %s, not seen when the rule was fixed.", meta$git_rev, meta$timestamp, paste(vapply(K, function(k) sprintf("%s-%s (%s)", min(meta$seeds[[k]]), max(meta$seeds[[k]]), k), ""), collapse = ", ")), "",
    sprintf("**Reading by the rule: %s.** T1 (the truth is never called too high or too low) %s, T2 (twice the true sigma - 1 is found too high) %s, T3 (the true order is borne out, a dealt one is not) %s.", if (r$holds) "all three hold, so the measure is run on BACI" else "it does not hold, so the measure is not run on BACI", yes(r$T1), yes(r$T2), yes(r$T3)), "",
    "## What the released settings return", "", sprintf("The configuration of the release on two panels of each kind. In these panels, as on BACI, prices and sales hardly move together; on those of `docs/results/known_truth_flat_supply.md`, where sigma came out right, they do."), "", "| panel | true median sigma | released | products: r with the truth | error in ln(sigma - 1) | cells whose own sigma is at the cap |", "|---|---|---|---|---|---|", u[, sprintf("| %s, %d | %s | %s | %s | %s | %s%% |", kind, seed, f(true), f(sigma), f(r), f(error), f(100 * at_cap, 0))], "",
    "## The measure over all of an exporter's products", "", "Sigma [95% interval], four panels of a kind read together. `around`: by an exporter's average price change over one year more at either end; `same`: over the same years, which a one-off error in its records pulls towards 1. `net`: with the exporters' own averages taken out. The truth is a product's mean over its importers, weighted by flows and by what the product adds to the reading, so it lies a little above the medians of the first table.", "", "| kind | change over | the truth | around | around, net | same | same, net |", "|---|---|---|---|---|---|---|", unlist(lapply(K, function(k) vapply(lv, function(l) sprintf("| %s | %s | %s | %s | %s | %s | %s |", k, yr(l), true(k, l), cell(k, "around", FALSE, l), cell(k, "around", TRUE, l), cell(k, "same", FALSE, l), cell(k, "same", TRUE, l)), ""))), "",
    "What the rule for BACI makes of it, if the published sigma - 1 were the true one, twice that or half of it:", "", "| kind | change over | the truth | twice | half |", "|---|---|---|---|---|", unlist(lapply(K, function(k) vapply(sort(unique(z$verdicts$lag)), function(l) sprintf("| %s | %s | %s | %s | %s |", k, yr(l), vd(k, l, 1), vd(k, l, 2), vd(k, l, 0.5)), ""))), "",
    "The products' order over 3 years, by `same`:", "", "| kind | highest less lowest third [95% interval] | the truth | the rule on the true order | on sigmas dealt out | single products read | their order with the truth's |", "|---|---|---|---|---|---|---|", z$orders[, sprintf("| %s | %s [%s, %s] | %s | %s | %s | %d of %d | %s [%s, %s] |", kind, f(sigma), f(lo), f(hi), f(true), order, dealt, products, of, f(r), f(r_lo), f(r_hi))], "",
    "## How the panels move", "", "| | lasting variance of price | its covariance with sales | lasting variance of sales | s.d. of an exporter's average price change over 3 years | of its average sales change |", "|---|---|---|---|---|---|", z$moves[, lapply(.SD, mean), by = kind, .SDcols = c("var_p", "cov", "var_v", "sd_p", "sd_r")][, sprintf("| %s, mean of %d panels | %s | %s | %s | %s | %s |", kind, length(meta$seeds[[1L]]), f(var_p, 3), f(cov, 3), f(var_v, 3), f(sd_p), f(sd_r))], sprintf("| `docs/results/known_truth_flat_supply.md`, seed %d | %s | %s | %s | %s | %s |", z$earlier$seed, f(z$earlier$var_p, 3), f(z$earlier$cov, 3), f(z$earlier$var_v, 3), f(z$earlier$sd_p), f(z$earlier$sd_r)), sprintf("| BACI, imports of %s | %s | %s | %s | 0.08 to 0.11 | 0.25 to 0.28 |", c("the United States", "China"), f(c(KTV_BACI$us[["var_p"]], KTV_BACI$china[["var_p"]]), 3), f(c(KTV_BACI$us[["cov"]], KTV_BACI$china[["cov"]]), 3), f(c(KTV_BACI$us[["var_v"]], KTV_BACI$china[["var_v"]]), 3)))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/"); out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_sigma_level.R --out DIR [--run] [--kinds low,middle,high] [--ncores 1] [--json FILE] [--md FILE] [--note TEXT]"); t0 <- Sys.time(); say <- function(...) cat(sprintf("[%4.1f min] ", as.numeric(difftime(Sys.time(), t0, units = "mins"))), ..., "\n", sep = "")
  kinds <- strsplit(get_arg("--kinds", paste(names(KTV_KINDS), collapse = ",")), ",")[[1L]]; if (length(x <- setdiff(kinds, names(KTV_KINDS)))) stop("no such kind: ", paste(x, collapse = ", ")); src <- function(f) { e <- new.env(); sys.source(file.path(root, f), envir = e); e }; dir.create(out, recursive = TRUE, showWarnings = FALSE)
  kt <- src("validation/known_truth_stage2.R"); kt$kt_source(root, kt); h <- src("validation/known_truth_product_ranking.R"); t <- src("validation/known_truth_sigma_target.R"); l <- src("validation/known_truth_release.R"); sb <- src("validation/synthetic_baci.R"); run_dir <- function(k, s) file.path(ktv_dir(out, k, s), "release"); done <- function(k, s) file.exists(file.path(run_dir(k, s), paste0(kt$KT_PREFIX, "_summary.txt")))
  if ("--run" %in% args) { for (k in kinds) for (s in KTV_SEEDS[[k]]) { ktv_panel(out, k, s, sb, h, t, keep = s %in% KTV_SEEDS[[k]][seq_len(KTV_RUNS)]); say(k, ", seed ", s) }; ktv_earlier(out, src("validation/known_truth_flat_supply.R"), sb, h, t)
    for (k in kinds) for (s in KTV_SEEDS[[k]][seq_len(KTV_RUNS)]) if (!done(k, s)) { dir.create(run_dir(k, s), showWarnings = FALSE); kt$kt_run(root, file.path(ktv_dir(out, k, s), "BACI_HS92_V202601"), run_dir(k, s), c(l$KTL_FLAGS, "--stage2-gamma-v-refresh", "0"), as.integer(get_arg("--ncores", "1")), defaults_of = NULL); say("released settings, ", k, ", seed ", s) }
    if (!setequal(kinds, names(KTV_KINDS))) { say("made; read them all without --run"); quit(save = "no") } }
  K <- names(KTV_KINDS); files <- lapply(stats::setNames(K, K), function(k) ktv_file(out, k, KTV_SEEDS[[k]])); if (length(m <- unlist(files)[!file.exists(unlist(files))])) stop("missing: ", paste(m, collapse = ", "), ": make them with --run"); if (!file.exists(file.path(out, "earlier.rds"))) stop("missing: ", file.path(out, "earlier.rds"), ": make it with --run"); runs <- rbindlist(lapply(K, function(k) data.table(kind = k, seed = KTV_SEEDS[[k]][seq_len(KTV_RUNS)]))); if (length(m <- which(!mapply(done, runs$kind, runs$seed)))) stop("no finished run for ", runs[m, paste(kind, seed, collapse = "; ")], ": make it with --run")
  pr <- src("analysis/price_response_census.R"); sx <- src("analysis/sigma_exporter_prices_census.R"); R <- lapply(stats::setNames(K, K), function(k) { r <- ktv_read(ktv_stack(files[[k]]), sx, pr); say(k, " read"); r }); put <- function(n) rbindlist(lapply(K, function(k) cbind(data.table(kind = k), R[[k]][[n]])))
  g <- put("thirds")[by == "same" & net == FALSE & sample == "gap" & years == "all" & lag == sx$SXP_MAIN]; p <- put("products"); orders <- data.table(kind = K, sigma = g$sigma, lo = g$lo, hi = g$hi, true = g$published, order = vapply(R, `[[`, "", "order"), dealt = vapply(R, `[[`, "", "dealt"), products = p$products, of = p$of, r = p$r, r_lo = p$lo, r_hi = p$hi)
  z <- list(levels = put("levels"), thirds = put("thirds"), verdicts = put("verdicts"), orders = orders, released = rbindlist(lapply(seq_len(nrow(runs)), function(i) as.data.table(c(as.list(runs[i]), ktv_released(run_dir(runs$kind[i], runs$seed[i]), readRDS(ktv_file(out, runs$kind[i], runs$seed[i]))$truth, kt$KT_PREFIX))))),
            moves = rbindlist(lapply(K, function(k) rbindlist(lapply(KTV_SEEDS[[k]], function(s) as.data.table(c(list(kind = k, seed = s), readRDS(ktv_file(out, k, s))[["moves"]])))))), slopes = data.table(kind = K, slope = vapply(R, `[[`, 0, "slope")), earlier = readRDS(file.path(out, "earlier.rds"))); z <- c(list(reading = ktv_reading(z$verdicts, z$orders, sx$SXP_MAIN)), z)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); if (!is.null(get_arg("--note"))) rev <- paste(rev, get_arg("--note"))
  meta <- list(script = "validation/known_truth_sigma_level.R", seeds = KTV_SEEDS, seen = KTV_DESIGN, kinds = KTV_KINDS, common = KTV_COMMON, exporter_error = KTV_ERROR, baci = lapply(KTV_BACI, as.list), flags = paste(c(l$KTL_FLAGS, "--stage2-gamma-v-refresh 0"), collapse = " "), git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  json <- get_arg("--json", file.path(root, "results/known_truth_sigma_level.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_sigma_level.md")); for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(c(list(meta = meta), z), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ktv_md(z, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); writeLines(c("", L[-(1:4)], "", paste("->", md)))
}
