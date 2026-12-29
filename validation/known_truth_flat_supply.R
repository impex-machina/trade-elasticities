#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_flat_supply.R  (patch 0193)
#
# What the released configuration makes of nearly flat supply.
#
# On BACI an exporter's price in a market hardly moves when the market buys more
# (analysis/price_response_census.R), so supply to a single market is close to
# flat, and the published gammas say that it is steep. Here supply is flat by
# construction and the pipeline runs as a release does. Two questions: does it
# see that supply is flat, and does sigma come out right although gamma does
# not? The rule for the second is in docs/next_session_queue.md, (g), step 3.
#
# The panels are the harder ones of validation/known_truth_direct_supply.R (36
# products, 45 importers, 1995-2024, one-off errors of BACI's kind in the
# quantities, markets' spending that moves, half of the variance of an
# exporter's cost shocks common to its destinations) with a median gamma of
# 0.042 in place of 0.7: a price rises by about 0.04% when a pair sells 1% more.
# Demand and cost shocks go together at 0.4, which the estimator takes not to
# happen (--cor 0 makes panels on which they do not). The configuration is that of
# validation/known_truth_release.R, and so are the scores.
#
# (patch 0197) What is found about sigma here does not carry over to BACI: on these
# panels lasting changes of price and sales correlate at about -0.7, on BACI hardly
# at all. Panels that move as BACI does: validation/known_truth_sigma_level.R.
#
# Usage (repo root; local, no EC2; about 25 min a run on one core, seconds to read):
#   Rscript validation/known_truth_flat_supply.R --out DIR [--run] [--seeds 20261021,20261022,20261023]
#       [--cor 0.4] [--ncores 1] [--json results/known_truth_flat_supply.json]
#       [--md docs/results/known_truth_flat_supply.md] [--note TEXT]
# --run makes the panels and runs that are missing; without it finished ones are
# read. --note is added to the revision in the record.
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KTF_LEVEL <- 0.042                                                          # the median gamma of the panels
KTF_SEEN <- 20261021L                                                       # read before the rule was fixed
KTF_COR <- 0.4                                                              # the shocks of the panels the rule is read on
KTF_RULE <- list(r = 0.80, error = 0.20)

ktf_dir <- function(out, seed, cor) file.path(out, sprintf("s%d_g%g_r%g", seed, KTF_LEVEL, cor))

#' One panel. @param sb,h,t the sourced synthetic_baci.R, known_truth_product_ranking.R and known_truth_sigma_target.R. @return its folder.
ktf_panel <- function(out, seed, cor, sb, h, t) {
  w <- ktf_dir(out, seed, cor); if (file.exists(file.path(w, "truth.rds"))) return(w); tmp <- file.path(out, sprintf("tmp_%d_%g", seed, cor)); on.exit(unlink(tmp, recursive = TRUE), add = TRUE); a <- file.path(tmp, "BACI_HS92_V202601"); n <- t$KTT_IMPORTERS
  truth <- sb$make_synthetic_baci_dir(a, countries = h$KTP_COUNTRIES[seq_len(n)], seed = seed, shock_scale = 3, p_trade = 10.5 / (n - 1), good_sd = 0.7, importer_sd = 0.5, within_sd = 0.35, lines = h$ktp_lines(), sigma_good_sd = t$KTT_SIGMA_GOOD_SD, demand_sd = 0.2, common_cost = 0.7, shock_cor = cor, gamma_level = KTF_LEVEL)
  sb$add_one_off_error(a, file.path(w, "BACI_HS92_V202601"), seed); saveRDS(truth, file.path(w, "truth.rds")); w
}

#' The median product's gamma, opt_tariff and sigma in a run, and the true ones on the same products.
ktf_levels <- function(tab, truth, h, tariff) {
  p <- h$ktp_products(tab, truth, tariff); x <- as.data.table(tab); if ("trim_reason" %in% names(x)) x <- x[is.na(trim_reason)]; s <- x[, .(sigma = stats::median(sigma)), by = .(good = as.integer(as.character(good)))]
  t <- as.data.table(truth$sigma)[, .(true = stats::median(sigma_true)), by = .(good = as.integer(as.character(good)))]; s <- merge(s, t, by = "good"); m <- stats::median
  list(gamma = m(p$gamma), gamma_true = m(p$gamma_true), tariff = m(p$tariff), tariff_true = m(p$tariff_true), sigma = m(s$sigma), sigma_true = m(s$true))
}

#' The rule. @param s one row per run: seed, cor, products_sigma_r, products_sigma_error. @return runs it was read on, the two means, holds.
ktf_reading <- function(s) {
  a <- s[cor == KTF_COR & !seed %in% KTF_SEEN]; if (!nrow(a)) return(list(runs = 0L, sigma_r = NA_real_, sigma_error = NA_real_, holds = NA)); r <- mean(a$products_sigma_r); e <- mean(a$products_sigma_error)
  list(runs = nrow(a), sigma_r = r, sigma_error = e, holds = r >= KTF_RULE$r && e <= KTF_RULE$error)
}

ktf_md <- function(z, meta) {
  f <- function(x, d = 2) formatC(x, digits = d, format = "f"); r <- z$reading; s <- z$runs; pair <- function(a, b, d) sprintf("%s (%s)", f(a, d), f(b, d))
  row <- function(x, lab) sprintf("| %s | %s | %s | %s | %s | %s | %s | %s |", lab, pair(x$gamma, x$gamma_true, 3), pair(x$tariff, x$tariff_true, 3), pair(x$sigma, x$sigma_true, 2), f(x$products_sigma_r), f(x$products_sigma_error), f(x$products_gamma_r), f(x$products_tariff_r))
  a <- s[, c(list(runs = .N), lapply(.SD, mean)), by = cor, .SDcols = c("gamma", "gamma_true", "tariff", "tariff_true", "sigma", "sigma_true", "products_sigma_r", "products_sigma_error", "products_gamma_r", "products_tariff_r")]; how <- function(x) ifelse(x > 0, sprintf("shocks that go together at %g", x), "unrelated shocks")
  c("# What the released configuration makes of nearly flat supply (patch 0193)", "", sprintf("Generated by `validation/known_truth_flat_supply.R` (rev %s, %s). Panels and scores: its header. A product's value is its median; the truth is in parentheses.", meta$git_rev, meta$timestamp), "",
    if (!r$runs) "The rule (`docs/next_session_queue.md`, (g), step 3) is not read: every panel here had been read before it was fixed." else
      sprintf("**Reading by the rule (`docs/next_session_queue.md`, (g), step 3): sigma %s.** On the %d panels that had not been read when it was fixed, the products' sigma correlates with the true one at %s (at least %.2f was asked for) and is off by %s in ln(sigma - 1) at the median product (at most %.2f).", if (r$holds) "comes out right although gamma does not" else "is in doubt as well", r$runs, f(r$sigma_r), KTF_RULE$r, f(r$sigma_error), KTF_RULE$error), "",
    "| panels | median product's gamma | its opt_tariff | its sigma | products: r of sigma | error in ln(sigma - 1) | r of gamma | r of opt_tariff |", "|---|---|---|---|---|---|---|---|",
    row(a, sprintf("**%s, mean of %d**", how(a$cor), a$runs)), row(s, sprintf("%d, %s", s$seed, how(s$cor))), "",
    "Correlations are of logs, over 36 products. Where supply is steep (a median gamma of 0.7) the same configuration has 0.87 for sigma, 0.56 for gamma and 0.77 for `opt_tariff` (`docs/results/known_truth_release.md`).", "",
    "On these panels what gets dearer for good sells less: lasting changes of price and sales correlate at about -0.7. On BACI the two hardly go together, so what is found here about sigma does not carry over (`docs/results/known_truth_sigma_level.md`, patch 0197).")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/"); out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_flat_supply.R --out DIR [--run] [--seeds S,S,S] [--cor 0.4] [--ncores 1]")
  seeds <- as.integer(strsplit(get_arg("--seeds", "20261021,20261022,20261023"), ",")[[1L]]); cors <- as.numeric(strsplit(get_arg("--cor", "0.4"), ",")[[1L]]); if (anyNA(c(seeds, cors))) stop("--seeds and --cor take numbers"); src <- function(f) { e <- new.env(); sys.source(file.path(root, f), envir = e); e }
  kt <- src("validation/known_truth_stage2.R"); kt$kt_source(root, kt); h <- src("validation/known_truth_product_ranking.R"); t <- src("validation/known_truth_sigma_target.R"); l <- src("validation/known_truth_release.R"); sb <- src("validation/synthetic_baci.R")
  done <- function(d) file.exists(file.path(d, paste0(kt$KT_PREFIX, "_summary.txt"))); res <- list()
  for (cr in cors) for (seed in seeds) {
    w <- ktf_dir(out, seed, cr); d <- file.path(w, "release"); if ("--run" %in% args) { ktf_panel(out, seed, cr, sb, h, t); if (!done(d)) { cat(sprintf("[%s] %d, %g\n", format(Sys.time(), "%H:%M:%S"), seed, cr)); dir.create(d, showWarnings = FALSE); kt$kt_run(root, file.path(w, "BACI_HS92_V202601"), d, l$KTL_FLAGS, as.integer(get_arg("--ncores", "1")), defaults_of = NULL) } }
    if (!done(d)) { cat(seed, cr, ": no finished run here (--run makes it)\n"); next }
    truth <- readRDS(file.path(w, "truth.rds")); tab <- as.data.table(readRDS(file.path(d, paste0(kt$KT_PREFIX, "_fixed_sigma.rds")))); res[[length(res) + 1L]] <- as.data.table(c(list(seed = seed, cor = cr), ktf_levels(tab, truth, h, kt$optimal_tariff), l$ktl_score(d, truth, t, h, kt)))
  }
  if (!length(res)) stop("no finished run under ", out); s <- rbindlist(res); z <- list(reading = ktf_reading(s), runs = s)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); if (!is.null(get_arg("--note"))) rev <- paste(rev, get_arg("--note"))
  meta <- list(script = "validation/known_truth_flat_supply.R", gamma_level = KTF_LEVEL, seeds = sort(unique(s$seed)), seen = KTF_SEEN, rule = c(list(cor = KTF_COR), KTF_RULE), flags = paste(l$KTL_FLAGS, collapse = " "), git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  json <- get_arg("--json", file.path(root, "results/known_truth_flat_supply.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_flat_supply.md")); for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(c(list(meta = meta), z), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ktf_md(z, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); writeLines(c("", L[-(1:4)], "", paste("->", md)))
}
