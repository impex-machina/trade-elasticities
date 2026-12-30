#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_long_run.R  (patch 0205)
#
# The published sigmas lie too high (R/tariff_study.R; docs/results/
# sigma_exporter_prices_census_v0170.md). What becomes of a product's sigma when the level
# is taken from outside, and are the differences between products worth keeping then?
# On panels whose truth is known, the mean absolute error over the products of
#
#   published  the released sigmas as they are;
#   table      level + share * (sigma - mean), and never below 1: the average product at the
#              level that a study of tariffs finds, the others as far from it as trade shows.
#              This was to become a table in the dataset;
#   all        the same with a share of 1, which is what the README tells readers to do;
#   one        the level for every product;
#   factor     sigma - 1 lowered by one factor.
#
# `mean` is the released sigmas' average over the flows that the measure of 0197
# (analysis/sigma_exporter_prices_census.R) rests on over ten years. `share` is how much of
# the released differences between products that measure shows: the gap between the outer
# thirds over three years (`around`), over the gap as released, the mean of its two readings,
# not below 0 or above 1. `level` is the true average with the error of a study: tariffs that
# change for reasons of their own give the average sigma, and the errors below are averaged
# over 199 values of a normal error with the study's standard error of 0.32.
#
# The rule, fixed before the panels were read, is in docs/next_session_queue.md, (n), step 2.
# K1: with the study's error the table is nearer to the truth than the released sigmas in
# every kind. K2: with the level right its error is nowhere more than 5% above that of one
# number for all, and 10% below it in two kinds or more. K2 does not hold: there is no table.
#
# Described: what the rule for the products' order in (j) says of the released order, whose
# thirds here have a known gap.
#
# The panels are the three kinds of validation/known_truth_sigma_level.R, whose prices and
# sales move as BACI's do, with a true median sigma of about 1.7, 2.9 and 3.8: 36 products,
# 45 countries, 1995-2024, supply nearly flat. The released settings run on every panel.
# Four seeds of a kind are read as one panel of 144 products and 180 exporters, as there.
#
# Usage (repo root; local, no EC2; about 6 min a panel on one core, 7 min to read):
#   Rscript validation/known_truth_long_run.R --out DIR [--run] [--kinds low,middle,high]
#       [--ncores 1] [--seen] [--json results/known_truth_long_run.json]
#       [--md docs/results/known_truth_long_run.md] [--note TEXT]
# --run makes the panels and runs that are missing (of --kinds only), those of the older
# seeds included; without it finished ones are read. --seen reads the seeds of
# known_truth_sigma_level.R, on which the rule was written, by the rule; that record goes
# where --json and --md say.
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KLR_SEEDS <- list(low = 20261110:20261113, middle = 20261114:20261117, high = 20261118:20261121)
KLR_SE <- 0.32                                                              # the study's standard error after ten years (R/tariff_study.R)
KLR_ERRORS <- stats::qnorm((1:199) / 200) * KLR_SE
KLR_RULE <- list(worse = 1.05, better = 0.90)

#' The rows of the measure that count: all flows, all years, by `around`, at one supply slope, as it stands first and with the exporters' own averages
#' taken out second. @param x sxp_measure()'s `levels` or `thirds`.
klr_rows <- function(x, lag, slope, what = "all") {
  x <- as.data.table(x); i <- x$by == "around" & x$years == "all" & x$sample == what & x$lag == lag & abs(x$slope - slope) < 1e-9; y <- x[which(i)][order(net)]
  if (!identical(as.logical(y$net), c(FALSE, TRUE))) stop(sprintf("the measure has %d rows for `%s` over %d years, not two", nrow(y), what, lag), call. = FALSE); y
}

#' How much of the released differences between products trade shows. @return readings: the two; lo, hi: their 95% intervals; share.
klr_share <- function(thirds, slope, lag = 3L) { g <- klr_rows(thirds, lag, slope, "gap"); r <- g$sigma / g$published; list(readings = r, lo = g$lo / g$published, hi = g$hi / g$published, share = min(max(mean(r), 0), 1)) }

#' The products' sigmas at another level.
klr_lower <- function(sigma, level, mean, share) pmax(level + share * (sigma - mean), 1)

#' The panels of a kind as one, with the released sigma of every product. Products are given the codes of ktv_stack().
#' @param v known_truth_sigma_level.R, sourced. @param tabs the runs' finished tables, one per file. @return ktv_stack()'s raw and slope; products: good, true, released, n (flows of 100 thousand or more).
klr_stack <- function(files, tabs, v) {
  x <- v$ktv_stack(files); goods <- sort(unique(readRDS(files[1L])$raw$good)); ch <- substr(goods, 1L, 2L); k <- stats::ave(seq_along(goods), ch, FUN = seq_along); code <- function(g, j) sprintf("%s%02d", ch, (j - 1L) * max(k) + k)[match(g, goods)]
  r <- rbindlist(lapply(seq_along(tabs), function(j) as.data.table(readRDS(tabs[j]))[, .(released = stats::median(sigma)), by = .(good = sprintf("%04d", as.integer(as.character(good))))][, good := code(good, j)]))
  p <- merge(merge(x$sigma[, .(good, true = sigma)], r, by = "good"), x$raw[cusval >= 100, .(n = .N), by = good], by = "good"); if (nrow(p) != nrow(x$sigma) || anyNA(p)) stop("a product has no released sigma"); list(raw = x$raw, slope = x$slope, products = p)
}

#' Mean absolute errors over the products. @param p good, true, released, n. @param mean the released sigmas' average that is set to the level.
#' @return one row per version: right (the level is the true average), study (averaged over the study's error), low and high (the level off by two standard errors).
klr_errors <- function(p, mean, share, errors = KLR_ERRORS, se = KLR_SE) {
  L <- sum(p$true * p$n) / sum(p$n)
  is <- list(published = function(l) p$released, table = function(l) klr_lower(p$released, l, mean, share), all = function(l) klr_lower(p$released, l, mean, 1), one = function(l) rep(max(l, 1), nrow(p)), factor = function(l) pmax(1 + (p$released - 1) * (l - 1) / (mean - 1), 1))
  off <- function(f, d) base::mean(abs(f(L + d) - p$true)); rbindlist(lapply(names(is), function(k) data.table(what = k, right = off(is[[k]], 0), study = base::mean(vapply(errors, function(d) off(is[[k]], d), 0)), low = off(is[[k]], -2 * se), high = off(is[[k]], 2 * se))))
}

#' The measure on a stack, with the products cut into thirds by their released sigmas. @param values which sigmas it averages beside its own readings: "released" or "true". @param sx,pr the sourced censuses.
klr_measure <- function(x, sx, pr, left, values = "released") {
  code <- pr$prc_code(copy(x$raw)); four <- function(g) sprintf("%04d", as.integer(as.character(g))); rel <- x$products$released[match(four(code$goods), four(x$products$good))]; if (anyNA(rel)) stop("a product has no released sigma")
  f <- sx$sxp_measure; e <- new.env(parent = environment(f)); e$sxp_thirds <- function(own) sx$sxp_thirds(rel); environment(f) <- e
  f(code, x$products[, .(good, sigma = get(values))], pr = pr, slope = c(measured = x$slope), slope_se = 0, chunk = 6e5, left = left)
}

#' A kind of panel by the rule.
klr_read <- function(x, z) {
  s <- klr_share(z$thirds, x$slope); m <- klr_rows(z$levels, 10L, x$slope)$published[1L]; p <- x$products
  list(kind = data.table(true = sum(p$true * p$n) / sum(p$n), released = m, share = s$share, plain = s$readings[1L], plain_lo = s$lo[1L], plain_hi = s$hi[1L], net = s$readings[2L], net_lo = s$lo[2L], net_hi = s$hi[2L], r = stats::cor(p$released, p$true), slope = unname(stats::coef(stats::lm(true ~ released, p))[2L]), products = nrow(p)), errors = klr_errors(p, m, s$share))
}

#' What the rule of (j) says of the released order, and the true gap between the same thirds with the measure's own weights.
klr_order <- function(x, z, sx, pr, left) {
  g <- function(z) z$thirds[by == "same" & net == FALSE & sample == "gap" & years == "all" & lag == 3L]; a <- g(z); b <- g(klr_measure(x, sx, pr, left, "true")); stopifnot(nrow(a) == 1L, nrow(b) == 1L, all.equal(a$sigma, b$sigma)); data.table(products = nrow(x$products), gap = a$sigma, lo = a$lo, hi = a$hi, true = b$published, order = sx$sxp_order(z$thirds))
}

#' The rule. @param e klr_errors() of every kind, with the column kind.
klr_reading <- function(e, rule = KLR_RULE) {
  g <- function(version, col) e[[col]][e$what == version]; k1 <- all(g("table", "study") < g("published", "study")); ratio <- g("table", "right") / g("one", "right"); k2 <- all(ratio <= rule$worse) && sum(ratio <= rule$better) >= 2L; list(K1 = k1, K2 = k2, holds = k1 && k2)
}

klr_md <- function(z, meta) {
  f <- function(x, d = 2) formatC(x, digits = d, format = "f"); K <- z$kinds; E <- z$errors; yes <- function(b) if (b) "holds" else "does not hold"; nm <- c(published = "released sigmas", table = "**the table**", all = "all of the differences kept", one = "one number for all products", factor = "sigma - 1 lowered by one factor"); run <- function(s) sprintf("%d-%d", min(unlist(s)), max(unlist(s)))
  c("# Sigma at the level that tariffs show, where the truth is known (patch 0205)", "", sprintf("Generated by `validation/known_truth_long_run.R` (rev %s, %s). Panels, versions and errors: its header; the rule: `docs/next_session_queue.md`, (n), step 2. Seeds %s, %s.", meta$git_rev, meta$timestamp, paste(sprintf("%s (%s)", vapply(meta$seeds, run, ""), names(meta$seeds)), collapse = ", "), if (meta$seen) "on which the rule was written" else "not seen when the rule was fixed"), "",
    sprintf("**%s: %s.** K1 (nearer to the truth than the released sigmas in every kind, with the study's error) %s. K2 (the differences that the table keeps do no harm, and help in two kinds) %s: with the level right its error is %s times that of one number for all products.", if (meta$seen) "The rule on the panels it was written on" else "Reading by the rule", if (z$reading$holds) "both parts hold, so there is a table" else "it does not hold, so there is no table", yes(z$reading$K1), yes(z$reading$K2), paste(sprintf("%s (%s)", f(E[what == "table", right] / E[what == "one", right]), K$kind), collapse = ", ")), "",
    "Mean absolute error of the products' sigma:", "", "| kind | version | with the study's error | level right | level 0.64 too low | 0.64 too high |", "|---|---|---|---|---|---|", E[, sprintf("| %s | %s | %s | %s | %s | %s |", kind, nm[what], f(study), f(right), f(low), f(high))], "",
    "What the table is made of:", "", "| kind | true average | released average | share of the released differences kept | the two readings behind it [95% interval] | the share that would be best | products: r of released and true |", "|---|---|---|---|---|---|---|", K[, sprintf("| %s | %s | %s | %s | %s [%s, %s], %s [%s, %s] | %s | %s |", kind, f(true), f(released), f(share), f(plain), f(plain_lo), f(plain_hi), f(net), f(net_lo), f(net_hi), f(slope), f(r))],
    if (!is.null(z$orders)) c("", "The gap between the outer thirds of the products by released sigma, over three years by price changes over the same years, and what the rule for the products' order says of it (`docs/next_session_queue.md`, (j), step 2; on BACI: BORNE OUT):", "", "| kind | seeds | products | measured [95% interval] | true | by the rule |", "|---|---|---|---|---|---|", z$orders[, sprintf("| %s | %s | %d | %s [%s, %s] | %s | %s |", kind, seeds, products, f(gap), f(lo), f(hi), f(true), order)]))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/"); out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_long_run.R --out DIR [--run] [--kinds low,middle,high] [--ncores 1] [--seen] [--json FILE] [--md FILE] [--note TEXT]", call. = FALSE)
  src <- function(f) { e <- new.env(); sys.source(file.path(root, f), envir = e); e }; v <- src("validation/known_truth_sigma_level.R"); seen <- "--seen" %in% args; old <- v$KTV_SEEDS; seeds <- if (seen) old else KLR_SEEDS; every <- if (seen) old else Map(c, KLR_SEEDS, old[names(KLR_SEEDS)]); kinds <- strsplit(get_arg("--kinds", paste(names(seeds), collapse = ",")), ",", fixed = TRUE)[[1L]]; if (length(x <- setdiff(kinds, names(seeds)))) stop("no such kind: ", paste(x, collapse = ", "), call. = FALSE)
  kt <- src("validation/known_truth_stage2.R"); tab <- function(k, s) file.path(v$ktv_dir(out, k, s), "release", paste0(kt$KT_PREFIX, "_fixed_sigma.rds")); say <- function(...) { cat(format(Sys.time(), "%H:%M"), " ", ..., "\n", sep = ""); utils::flush.console() }; dir.create(out, recursive = TRUE, showWarnings = FALSE)
  if ("--run" %in% args) {
    kt$kt_source(root, kt); h <- src("validation/known_truth_product_ranking.R"); t <- src("validation/known_truth_sigma_target.R"); l <- src("validation/known_truth_release.R"); sb <- src("validation/synthetic_baci.R")
    for (k in kinds) for (s in every[[k]]) if (!file.exists(tab(k, s))) { w <- v$ktv_dir(out, k, s); if (!dir.exists(file.path(w, "BACI_HS92_V202601"))) unlink(v$ktv_file(out, k, s)); v$ktv_panel(out, k, s, sb, h, t, keep = TRUE); dir.create(dirname(tab(k, s)), showWarnings = FALSE); kt$kt_run(root, file.path(w, "BACI_HS92_V202601"), dirname(tab(k, s)), c(l$KTL_FLAGS, "--stage2-gamma-v-refresh", "0"), as.integer(get_arg("--ncores", "1")), defaults_of = NULL); say(k, ", seed ", s) }
    if (!setequal(kinds, names(seeds))) { say("made; read them all without --run"); quit(save = "no") }
  }
  need <- unlist(lapply(names(every), function(k) vapply(every[[k]], function(s) tab(k, s), ""))); if (length(m <- need[!file.exists(need)])) stop("missing: ", paste(m, collapse = ", "), ": make them with --run", call. = FALSE)
  pr <- src("analysis/price_response_census.R"); sx <- src("analysis/sigma_exporter_prices_census.R"); stack <- function(k, s) klr_stack(vapply(s, function(i) v$ktv_file(out, k, i), ""), vapply(s, function(i) tab(k, i), ""), v)
  R <- lapply(stats::setNames(names(seeds), names(seeds)), function(k) {
    x <- stack(k, seeds[[k]]); z <- klr_measure(x, sx, pr, v$KTV_LEFT); r <- klr_read(x, z); say(k, ": by the rule"); if (seen) return(r); one <- klr_order(x, z, sx, pr, v$KTV_LEFT)
    x <- stack(k, every[[k]]); two <- klr_order(x, klr_measure(x, sx, pr, v$KTV_LEFT), sx, pr, v$KTV_LEFT); say(k, ": the released order"); c(r, list(order = cbind(data.table(seeds = c(sprintf("%d-%d", min(seeds[[k]]), max(seeds[[k]])), sprintf("and %d-%d", min(old[[k]]), max(old[[k]])))), rbind(one, two))))
  })
  put <- function(n) rbindlist(lapply(names(R), function(k) cbind(data.table(kind = k), R[[k]][[n]]))); z <- list(kinds = put("kind"), errors = put("errors")); z <- c(list(reading = klr_reading(z$errors)), z, if (!seen) list(orders = put("order")))
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); if (!is.null(get_arg("--note"))) rev <- paste(rev, get_arg("--note"))
  meta <- list(script = "validation/known_truth_long_run.R", seen = seen, seeds = seeds, study_se = KLR_SE, rule = KLR_RULE, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  if (seen && (is.null(get_arg("--json")) || is.null(get_arg("--md")))) stop("--seen: say where the record goes (--json, --md)", call. = FALSE); json <- get_arg("--json", file.path(root, "results/known_truth_long_run.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_long_run.md"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE); write_json(c(list(meta = meta), z), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- klr_md(z, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); writeLines(c("", L[-(1:4)], "", paste("->", md)))
}
