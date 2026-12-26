#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_shock_variances.R  (patch 0182)
#
# Can products look as if they differed in sigma because their shocks differ?
#
# The panels that support one sigma per product (validation/
# known_truth_sigma_target.R) draw every product's demand and supply shocks from
# one distribution. BACI's products differ in how much their unit values move,
# and v0.16.0's order of products by sigma follows that closely while it goes
# only weakly with outside measures of substitution (docs/results/
# sigma_order_census.md).
#
# Panels: known_truth_release.R's with BACI's kind of error, seeds 20261021 and
# 20261022, in which a product also has effects of s.d. 0.25 on the logs of its
# demand and of its supply shocks' s.d. (synthetic_baci.R's shock_good_sd; that
# gives the products' lasting unit-value variance BACI's spread, 0.45 in logs):
#   flat   sigma does not differ by product;
#   diff   it does (s.d. 0.3 on ln(sigma - 1));
#   prop   diff, with the error's variance proportional to that of the pair's
#          price changes instead of its power 0.6.
# Settings: new, v0.16.0's; old, v0.15.0's. Runs end after sigma has been solved
# (--stage2-sigma-only, one gamma_V pass).
#
# RULE (fixed 2026-12-26, before the runs). SPURIOUS if in `flat` the products'
# solved sigma (medians of ln(sigma - 1), new settings) spreads by an s.d. of
# 0.20 or more on average, two thirds of diff's true spread; CLEAN if by 0.15 or
# less (without shock differences: 0.08 to 0.13, docs/results/
# known_truth_sigma_target.md); PARTLY in between. And, fixed before `prop` was
# run: error in proportion to volatility EXPLAINS why v0.15.0's order goes with
# the outside measures more closely if in `prop` its rank correlation with the
# truth is at least the new one's on average; it DOES NOT if the new one's is
# higher by 0.05 or more; UNDECIDED otherwise.
#
# Usage (repo root; local, no EC2; ~10 min a panel on one core, seconds to read):
#   Rscript validation/known_truth_shock_variances.R --out DIR [--run] [--ncores 1]
#       [--json results/known_truth_shock_variances.json] [--md docs/results/known_truth_shock_variances.md]
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KSV_SEEDS <- c(20261021L, 20261022L); KSV_SHOCK_SD <- 0.25
KSV_PANELS <- list(flat = list(dir = "s%d_sg0", sigma_sd = 0, error = list()), diff = list(dir = "s%d_sg0.3", sigma_sd = 0.3, error = list()),
                   prop = list(dir = "s%d_sg0.3_prop", sigma_sd = 0.3, error = list(c0 = 1, power = 1, good_sd = 0)))
KSV_ARMS <- list(new = c("--stage2-sigma-only", "--shrinkage-lambda", "0.04", "--stage2a-lambda", "0.02"), old = c("--stage2-sigma-only", "--stage2-gamma-v-passes", "1"))

ksv_world <- function(w, seed, p, h, kt) {
  if (file.exists(file.path(w, "truth.rds"))) return(invisible(w)); tmp <- paste0(w, "_tmp"); on.exit(unlink(tmp, recursive = TRUE), add = TRUE)
  truth <- kt$make_synthetic_baci_dir(file.path(tmp, "BACI_HS92_V202601"), countries = h$KTP_COUNTRIES[seq_len(45L)], seed = seed, shock_scale = 3, p_trade = 10.5 / 44, good_sd = 0.7, importer_sd = 0.5, within_sd = 0.35,
                                      lines = h$ktp_lines(), sigma_good_sd = p$sigma_sd, shock_good_sd = KSV_SHOCK_SD)
  truth$error_by_pair <- do.call(kt$add_one_off_error, c(list(file.path(tmp, "BACI_HS92_V202601"), file.path(w, "BACI_HS92_V202601"), seed), p$error)); saveRDS(truth, file.path(w, "truth.rds")); invisible(w)
}

#' One profile against the truth: products' medians of ln(sigma - 1) over solved cells. @param prof importer, good, sigma, status.
ksv_score <- function(prof, truth) {
  p <- as.data.table(prof); y <- as.data.table(truth$sigma)[, .(good = as.integer(as.character(good)), yt = log(sigma_true - 1))]; ok <- p[status == "ok"]
  q <- merge(ok[, .(y = median(log(sigma - 1))), by = .(good = as.integer(good))], y[, .(yt = median(yt)), by = good], by = "good"); b <- truth$meta$demand_shock_effects; s <- truth$meta$supply_shock_effects; g <- as.character(sprintf("%04d", q$good))
  data.table(products = nrow(q), level_error = median(log(ok$sigma - 1)) - median(y$yt), at_cap = mean(p$status == "ceiling"), sd_solved = sd(q$y), sd_true = sd(q$yt), r = cor(q$y, q$yt), rank_r = cor(q$y, q$yt, method = "spearman"),
             with_demand_less_supply = if (length(b) && all(g %in% names(b))) cor(q$y, b[g] - s[g]) else NA_real_)
}

ksv_reading <- function(x) {
  f <- x[panel == "flat" & arm == "new"]; a <- x[panel == "prop" & arm == "new"][order(seed)]; b <- x[panel == "prop" & arm == "old"][order(seed)]
  sp <- if (nrow(f) < 2L) "NOT READ" else { m <- mean(f$sd_solved); if (m >= 0.20) "SPURIOUS" else if (m <= 0.15) "CLEAN" else "PARTLY" }
  pr <- if (nrow(a) < 2L || !identical(a$seed, b$seed)) "NOT READ" else { d <- mean(a$rank_r - b$rank_r); if (d <= 0) "EXPLAINS" else if (d >= 0.05) "DOES NOT" else "UNDECIDED" }
  list(spread = sp, proportional = pr, flat_sd = if (nrow(f)) mean(f$sd_solved) else NA_real_, diff_r_new = mean(x[panel == "diff" & arm == "new"]$r), diff_r_old = mean(x[panel == "diff" & arm == "old"]$r))
}

ksv_md <- function(x, r, meta) {
  f <- function(v, d = 2) ifelse(is.na(v), "--", formatC(v, digits = d, format = "f")); nm <- c(flat = "one sigma for all products", diff = "sigma differs by product", prop = "the same, error in proportion to volatility"); x <- x[order(match(panel, names(nm)), seed, match(arm, c("new", "old")))]
  c("# Products that differ in how volatile their shocks are, at known truth (patch 0182)", "", sprintf("%d panels; rev %s, %s. The panels, the settings and the rule: the header of `validation/known_truth_shock_variances.R`.", uniqueN(x[, .(panel, seed)]), meta$git_rev, meta$timestamp), "",
    if (r$spread == "NOT READ") "**Rule not read.**" else sprintf("**%s.** Where products share one sigma and differ in their shocks, their solved ln(sigma - 1) spreads by %s (0.08 to 0.13 where they differ in neither). Where sigma differs as well (true spread %s) the products' solved sigma goes with the true one at %s under v0.16.0's settings and at %s under v0.15.0's.",
                                                                    r$spread, f(r$flat_sd), f(mean(x[panel == "diff" & arm == "new"]$sd_true)), f(r$diff_r_new), f(r$diff_r_old)), "",
    if (r$proportional == "NOT READ") "**Error in proportion to volatility: not read.**" else sprintf("**Error in proportion to volatility: %s.** v0.15.0's order of products then goes with the true one at %s (rank), v0.16.0's at %s.", c(EXPLAINS = "explains the outside measures", `DOES NOT` = "does not explain the outside measures", UNDECIDED = "undecided")[[r$proportional]],
                                                                    f(mean(x[panel == "prop" & arm == "old"]$rank_r)), f(mean(x[panel == "prop" & arm == "new"]$rank_r))), "",
    "| panels | seed | settings | level's error in ln(sigma - 1) | cells at the cap | spread of the products' solved | true spread | r with the truth | rank r | r with demand less supply volatility |", "|---|---|---|---|---|---|---|---|---|---|",
    sprintf("| %s | %d | %s | %+.2f | %.0f%% | %s | %s | %s | %s | %s |", nm[x$panel], x$seed, c(new = "v0.16.0", old = "v0.15.0")[x$arm], x$level_error, 100 * x$at_cap, f(x$sd_solved), f(x$sd_true), ifelse(x$panel == "flat", "--", f(x$r)), ifelse(x$panel == "flat", "--", f(x$rank_r)), f(x$with_demand_less_supply)))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_shock_variances.R --out DIR [--run] [--ncores 1]"); run <- "--run" %in% args; ncores <- as.integer(get_arg("--ncores", "1"))
  json <- get_arg("--json", file.path(root, "results/known_truth_shock_variances.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_shock_variances.md"))
  kt <- new.env(); sys.source(file.path(root, "validation/known_truth_stage2.R"), envir = kt); kt$kt_source(root, kt); h <- new.env(); sys.source(file.path(root, "validation/known_truth_product_ranking.R"), envir = h); res <- list()
  for (k in names(KSV_PANELS)) for (seed in KSV_SEEDS) {
    p <- KSV_PANELS[[k]]; w <- file.path(out, sprintf(p$dir, seed)); if (run) ksv_world(w, seed, p, h, kt); if (!file.exists(file.path(w, "truth.rds"))) { cat(k, seed, ": no panel here (--run makes it)\n"); next }
    truth <- readRDS(file.path(w, "truth.rds"))
    for (a in if (k == "flat") "new" else names(KSV_ARMS)) {
      d <- file.path(w, a); pf <- file.path(d, paste0(kt$KT_PREFIX, "_sigma_update_pass1.csv"))
      if (run && !file.exists(pf)) { cat(sprintf("[%s] %s %d %s\n", format(Sys.time(), "%H:%M:%S"), k, seed, a)); dir.create(d, showWarnings = FALSE); s1 <- file.path(w, "new", paste0(kt$KT_PREFIX, c("_raw_cache.rds", "_feenstra_sigma.rds"))); if (a != "new" && all(file.exists(s1))) file.copy(s1, d, overwrite = TRUE)
        kt$kt_run(root, file.path(w, "BACI_HS92_V202601"), d, KSV_ARMS[[a]], ncores, defaults_of = if (a == "new") NULL else "v0.15.0") }
      if (file.exists(pf)) res[[length(res) + 1L]] <- data.table(panel = k, seed = seed, arm = a, ksv_score(fread(pf), truth))
    }
  }
  if (!length(res)) stop("no finished run under ", out); x <- rbindlist(res); r <- ksv_reading(x)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); meta <- list(script = "validation/known_truth_shock_variances.R", seeds = KSV_SEEDS, shock_sd = KSV_SHOCK_SD, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, reading = r, runs = x), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ksv_md(x, r, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); cat(L[5:length(L)], sep = "\n"); cat("\n->", md, "\n")
}
