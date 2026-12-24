#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_ridge_weight.R  (patch 0177)
#
# --stage2-moment-window 3 repairs sigma and the level of opt_tariff, and at
# the published ridge weights it ranks products worse
# (docs/results/known_truth_product_ranking.md). The ridge is why: a gamma moves
# the fitted moments less at a higher sigma (by gamma / (1 + gamma)^2 times
# ds^2 / (sigma - 1) + ds dp, and the like in the reference exporter's shocks), so
# the same lambda pulls harder toward the prior once sigma is repaired. Does a
# weaker ridge give the ranking back?
#
# Arms (Stage 1 as published in all of them; no gamma_V refreshes):
#   published    the shipped configuration;
#   flag         --stage2-moment-window 3, ridge weights as published (0.1 in
#                Stage 2b, 0.05 in Stage 2a);
#   ridge        the flag with both weights at 0.3 of that:
#                --stage2-moment-window 3 --shrinkage-lambda 0.03 --stage2a-lambda 0.015;
# and, where they have been run (seed 20261018), described:
#   ridge_alone  the published moments with the weaker ridge;
#   ridge_tenth  the flag with both weights at a tenth.
# The worlds and the first two arms come from the --out folders of
# validation/known_truth_product_ranking.R (error of BACI's kind) and
# validation/known_truth_uv_noise.R (normal error in every year; --gap-share:
# thin exporters with gaps). --run makes the third where it is missing.
#
# Metrics as in validation/known_truth_sigma_track.R: median absolute errors in
# logs of sigma - 1 and of the cells' opt_tariff; for products, the correlation
# of the median gamma and of the median opt_tariff with the true ones, and the
# latter's level (median log ratio).
#
# RULE 1 (fixed 2026-12-24, with this arm among several variants seen on seed
# 20261018 and not run on 20261019 and 20261020). On the three worlds with
# BACI's kind of error the arm PASSES if
#   A1 its sigma error is at most the flag's + 0.05 in each;
#   A2 its products' level of opt_tariff is nearer 0 than the published one's in
#      each, and within 0.25 of 0 on average;
#   A3 its cells' opt_tariff error is below the published one's in each;
#   A4 its products' r, of gamma and of opt_tariff, is below the published one's
#      by at most 0.03 on average.
# RULE 2 (fixed 2026-12-24 after rule 1 was read and before the arm was run on
# any of them). On the ten other worlds with error whose products do not differ
# by design it is CONFIRMED if
#   L1 its sigma error is below the published one's in at least 9 of the 10;
#   L2 its cells' opt_tariff error is lower than the published one's by at least
#      0.05 on average, and higher by more than 0.10 in none;
#   L3 that error is above the flag's by at most 0.05 on average.
# The worlds without error, and those with products that differ by design and
# normal error (_good_importer), are described.
#
# A better prior. In the worlds of rule 1 the Stage-1 prior is poor (r with the
# truth 0.37 on average, about 10 cells a product), and toward a poor prior any
# weaker ridge ranks better. BACI's prior is better: 61 cells a product, and a
# root reliability between halves of the importers of 0.86. So the three arms are
# run again with a prior as good as that: the Stage-1 rows of 40% of the
# importers come from the same world without error (seed 20261018: r with the
# truth 0.86, root reliability 0.85). One gamma_V pass, which moves the products'
# r by at most 0.03 (gp_ in the folders' names).
# RULE 3 (fixed 2026-12-24 before any of these runs): the weaker ridge is ROBUST
# if its products' r, of gamma and of opt_tariff, is on average below neither the
# flag's nor the published one's by more than 0.03.
#
# BACI's balance (patch 0178). On BACI's 2% sample the median row's ridge weight
# is 0.948 as published and 0.970 under the arm `ridge`: its odds are 1.78 times
# the published ones, where in these worlds they are 0.78 times. The flag's odds
# here are 2.54 times the published ones and scale with lambda, so BACI's balance
# is both weights at 0.70 of theirs (1.78 / 2.54): the arm `ridge70`,
#   --stage2-moment-window 3 --shrinkage-lambda 0.07 --stage2a-lambda 0.035,
# run with the prior as good as BACI's (--run-prior).
# RULE 4 (fixed 2026-12-24 before these runs): the configuration of BACI's 2% run
# KEEPS THE RANKING if this arm's products' r, of gamma and of opt_tariff, is on
# average not below the published one's by more than 0.03.
#
# Usage (repo root; local, no EC2; seconds, plus with --run ~5 min a small world and
# ~25 min one of the three on one core, and with --run-prior ~40 min each of them):
#   Rscript validation/known_truth_ridge_weight.R --worlds DIR[,DIR...] [--run] [--run-prior] [--ncores 1]
#       [--json results/known_truth_ridge_weight.json] [--md docs/results/known_truth_ridge_weight.md]
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KRW_ARMS <- c(published = "shipped", flag = "window", ridge = "window_ridge", ridge_alone = "ridge_alone", ridge_tenth = "window_ridge_tenth")   # the folders
KRW_FLAGS <- list(ridge = c("--stage2-moment-window", "3", "--shrinkage-lambda", "0.03", "--stage2a-lambda", "0.015"),
                  ridge_alone = c("--shrinkage-lambda", "0.03", "--stage2a-lambda", "0.015"),
                  ridge_tenth = c("--stage2-moment-window", "3", "--shrinkage-lambda", "0.01", "--stage2a-lambda", "0.005"),
                  ridge70 = c("--stage2-moment-window", "3", "--shrinkage-lambda", "0.07", "--stage2a-lambda", "0.035"),
                  published = character(), flag = c("--stage2-moment-window", "3"))
KRW_PRIOR_SHARE <- 0.4

#' A Stage-1 table with the rows of a share of the importers from another one.
krw_mix <- function(noisy, clean, share = KRW_PRIOR_SHARE, seed = 1L) {
  stopifnot(identical(names(noisy), names(clean))); imp <- sort(unique(as.character(noisy$importer))); set.seed(seed); k <- sample(imp)[seq_len(round(share * length(imp)))]
  rbind(clean[as.character(importer) %in% k], noisy[!as.character(importer) %in% k])
}

#' Rule 1. @param w one row per world: error, and <metric>_<arm> columns.
krw_rule1 <- function(w) {
  r <- w[error == "BACI's kind"]; if (nrow(r) < 3L) return(list(worlds = nrow(r), reading = "NOT READ"))
  a1 <- max(r$sigma_error_ridge - r$sigma_error_flag); lev <- mean(r$product_level_ridge); near <- sum(abs(r$product_level_ridge) < abs(r$product_level_published))
  low <- sum(r$tariff_error_ridge < r$tariff_error_published); dg <- mean(r$gamma_r_ridge - r$gamma_r_published); dt <- mean(r$product_r_ridge - r$product_r_published)
  ok <- c(A1 = a1 <= 0.05, A2 = near == nrow(r) && abs(lev) <= 0.25, A3 = low == nrow(r), A4 = min(dg, dt) >= -0.03)
  list(worlds = nrow(r), A1_worst = a1, A2_nearer = near, A2_level = lev, A3_lower = low, A4_gamma = dg, A4_tariff = dt, passed = as.list(ok), reading = if (all(ok)) "PASSES" else "FAILS")
}

#' Rule 2, on the worlds that kst_world() marks as read.
krw_rule2 <- function(w) {
  r <- w[read == TRUE]; if (nrow(r) < 10L) return(list(worlds = nrow(r), reading = "NOT READ"))
  l1 <- sum(r$sigma_error_ridge < r$sigma_error_published); d <- r$tariff_error_ridge - r$tariff_error_published; f <- mean(r$tariff_error_ridge - r$tariff_error_flag)
  ok <- c(L1 = l1 >= ceiling(0.9 * nrow(r)), L2 = mean(d) <= -0.05 && max(d) <= 0.10, L3 = f <= 0.05)
  list(worlds = nrow(r), L1 = l1, L2_mean = mean(d), L2_worst = max(d), L3_mean = f, passed = as.list(ok), reading = if (all(ok)) "CONFIRMED" else "NOT CONFIRMED")
}

#' Rule 3. @param g one row per world and arm: seed, arm, gamma_r, product_r.
krw_rule3 <- function(g) {
  if (!length(g) || !nrow(g)) return(list(worlds = 0L, reading = "NOT READ"))
  d <- function(k, base) mean(g[arm == "ridge"][order(seed)][[k]] - g[arm == base][order(seed)][[k]]); x <- c(gamma_flag = d("gamma_r", "flag"), tariff_flag = d("product_r", "flag"), gamma_published = d("gamma_r", "published"), tariff_published = d("product_r", "published"))
  c(list(worlds = length(unique(g$seed))), as.list(x), list(reading = if (all(x >= -0.03)) "ROBUST" else "NOT ROBUST"))
}

#' Rule 4, on the same rows: the arm at BACI's balance against the published configuration.
krw_rule4 <- function(g) {
  if (!length(g) || !nrow(g) || !all(g[, any(arm == "ridge70"), by = seed]$V1)) return(list(worlds = 0L, reading = "NOT READ"))
  d <- function(k) mean(g[arm == "ridge70"][order(seed)][[k]] - g[arm == "published"][order(seed)][[k]]); x <- c(gamma_published = d("gamma_r"), tariff_published = d("product_r"))
  c(list(worlds = length(unique(g$seed))), as.list(x), list(reading = if (all(x >= -0.03)) "KEEPS THE RANKING" else "LOSES RANKING"))
}

krw_md <- function(w, r1, r2, r3, r4, extra, g, meta) {
  f <- function(x, d = 2) ifelse(is.na(x), "--", formatC(x, digits = d, format = "f")); fs <- function(x, d = 2) ifelse(is.na(x), "--", sprintf(paste0("%+.", d, "f"), x))
  w <- w[order(match(sub(",.*$", "", error), c("BACI's kind", "normal", "none")), products == FALSE, seed)]; b <- w[error == "BACI's kind"]
  m3 <- function(k, d = 2, s = FALSE) { g <- if (s) fs else f; sprintf("%s, %s and %s", g(mean(b[[paste0(k, "_published")]]), d), g(mean(b[[paste0(k, "_flag")]]), d), g(mean(b[[paste0(k, "_ridge")]]), d)) }
  pr <- function(z, k, s = FALSE) ifelse(z$products, (if (s) fs else f)(z[[k]]), "--")
  row <- function(z) paste0("| ", paste(c(z$seed, z$error, f(z$sigma_error_published), f(z$sigma_error_flag), f(z$sigma_error_ridge), f(z$tariff_error_published), f(z$tariff_error_flag), f(z$tariff_error_ridge), pr(z, "gamma_r_published"), pr(z, "gamma_r_flag"), pr(z, "gamma_r_ridge"),
    pr(z, "product_r_published"), pr(z, "product_r_flag"), pr(z, "product_r_ridge"), pr(z, "product_level_published", TRUE), pr(z, "product_level_flag", TRUE), pr(z, "product_level_ridge", TRUE)), collapse = " | "), " |")
  c("# Moments without one-off error and a weaker ridge, at known truth (patch 0177)", "",
    sprintf("%d worlds of `validation/known_truth_product_ranking.R` and `validation/known_truth_uv_noise.R`; rev %s, %s. The arms, the metrics and the rules: the header of `validation/known_truth_ridge_weight.R`.", nrow(w), meta$git_rev, meta$timestamp), "",
    if (r1$reading == "NOT READ") "**Rule 1 not read**: fewer than three worlds with BACI's kind of error." else
      sprintf("**Rule 1: %s** on the %d worlds with BACI's kind of error. A1: its sigma error is above the flag's by %s at most. A2: its products' level of opt_tariff is nearer the truth than the published one's in %d, %s on average. A3: its cells' opt_tariff error is lower than the published one's in %d. A4: its products' r less the published one's is %s for gamma and %s for opt_tariff on average.",
              r1$reading, r1$worlds, fs(r1$A1_worst, 3), r1$A2_nearer, fs(r1$A2_level), r1$A3_lower, fs(r1$A4_gamma, 3), fs(r1$A4_tariff, 3)), "",
    if (r2$reading == "NOT READ") sprintf("**Rule 2 not read**: %d of the ten worlds it is read on.", r2$worlds) else
      sprintf("**Rule 2: %s** on the %d other worlds. L1: its sigma error is below the published one's in %d. L2: its cells' opt_tariff error less the published one's is %s on average and %s at worst. L3: less the flag's it is %s on average.", r2$reading, r2$worlds, r2$L1, fs(r2$L2_mean, 3), fs(r2$L2_worst, 3), fs(r2$L3_mean, 3)), "",
    if (nrow(b)) c(sprintf("On the %d worlds with BACI's kind of error, means of published, flag and ridge: sigma error %s; cells' opt_tariff error %s; products' r of gamma %s, of opt_tariff %s; the level of opt_tariff %s; the median row's ridge weight (`gamma_shrink_wt`) %s.", nrow(b),
      m3("sigma_error"), m3("tariff_error"), m3("gamma_r"), m3("product_r"), m3("product_level", s = TRUE), m3("ridge_weight")), ""),
    "p, f and r: published, flag, and flag with the weaker ridge. Errors are median absolute ones, in logs. Products only where they differ by design.", "",
    "| seed | error | sigma - 1: p | f | r | cells' opt_tariff: p | f | r | products' r of gamma: p | f | r | of opt_tariff: p | f | r | its level: p | f | r |", paste0("|", strrep("---|", 17)), vapply(seq_len(nrow(w)), function(i) row(w[i]), ""), "",
    if (nrow(extra)) c("## The ridge alone, and a ridge weaker still", "", "Described, not read by a rule:", "",
      "| seed | arm | sigma - 1 | cells' opt_tariff | products' r of gamma | of opt_tariff | its level | median ridge weight |", "|---|---|---|---|---|---|---|---|",
      sprintf("| %d | %s | %s | %s | %s | %s | %s | %s |", extra$seed, c(published = "published", ridge_alone = "published moments, both weights x 0.3", flag = "flag, weights as published", ridge = "flag, both weights x 0.3", ridge_tenth = "flag, both weights x 0.1")[extra$arm],
              f(extra$sigma_error), f(extra$tariff_error), f(extra$gamma_r), f(extra$product_r), fs(extra$product_level), f(extra$ridge_weight)), ""),
    if (nrow(g)) c("## With a prior as good as BACI's", "",
      sprintf("**Rule 3: %s** on %d %s. The weaker ridge's products' r less the flag's is %s for gamma and %s for opt_tariff on average, less the published one's %s and %s.", r3$reading, r3$worlds, if (r3$worlds == 1L) "world" else "worlds", fs(r3$gamma_flag, 3), fs(r3$tariff_flag, 3), fs(r3$gamma_published, 3), fs(r3$tariff_published, 3)), "",
      "| seed | arm | prior's r with the truth | sigma - 1 | cells' opt_tariff | products' r of gamma | of opt_tariff | level of gamma | of opt_tariff | median ridge weight |", "|---|---|---|---|---|---|---|---|---|---|",
      sprintf("| %d | %s | %s | %s | %s | %s | %s | %s | %s | %s |", g$seed, g$arm, f(g$prior_r), f(g$sigma_error), f(g$tariff_error), f(g$gamma_r), f(g$product_r), fs(g$gamma_level), fs(g$product_level), f(g$ridge_weight)), "",
      if (r4$reading == "NOT READ") character() else c(sprintf("**Rule 4: %s** on %d worlds: at the balance BACI's 2%% run has (`ridge70`, both weights x 0.70), products' r less the published one's is %s for gamma and %s for opt_tariff on average.", r4$reading, r4$worlds, fs(r4$gamma_published, 3), fs(r4$tariff_published, 3)), ""),
      sprintf("Rule 3 reads products. In single cells the error of opt_tariff is %s for the weaker ridge, %s%s for the flag at the published weights and %s as published, on average.", f(mean(g[arm == "ridge"]$tariff_error)), if (r4$reading == "NOT READ") "" else sprintf("%s at BACI's balance, ", f(mean(g[arm == "ridge70"]$tariff_error))), f(mean(g[arm == "flag"]$tariff_error)), f(mean(g[arm == "published"]$tariff_error))), ""),
    "These worlds satisfy the model apart from the error, and have fewer importers per product and fewer exporters per cell than BACI.")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  dirs <- get_arg("--worlds"); if (is.null(dirs)) stop("usage: Rscript validation/known_truth_ridge_weight.R --worlds DIR[,DIR...] [--run] [--run-prior] [--ncores 1]")
  json <- get_arg("--json", file.path(root, "results/known_truth_ridge_weight.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_ridge_weight.md")); ncores <- as.integer(get_arg("--ncores", "1"))
  kt <- new.env(); sys.source(file.path(root, "validation/known_truth_stage2.R"), envir = kt); kt$kt_source(root, kt)
  h <- new.env(); for (f in c("known_truth_product_ranking.R", "known_truth_sigma_track.R")) sys.source(file.path(root, "validation", f), envir = h); pc <- new.env(); sys.source(file.path(root, "analysis/stage1_prior_census.R"), envir = pc)
  P <- kt$KT_PREFIX; tab_of <- function(w, a) file.path(w, KRW_ARMS[[a]], paste0(P, "_fixed_sigma.rds")); done <- function(w, a) file.exists(file.path(w, KRW_ARMS[[a]], paste0(P, "_summary.txt"))); out <- list(); extra <- list(); gp <- list()
  for (w in unlist(lapply(strsplit(dirs, ",")[[1]], list.dirs, recursive = FALSE))) {
    k <- h$kst_world(basename(w)); if (is.null(k) || !file.exists(file.path(w, "truth.rds")) || !done(w, "published") || !done(w, "flag")) next
    if (!done(w, "ridge")) {
      if (!"--run" %in% args) { cat(basename(w), ": no run with the weaker ridge (--run makes it)\n", sep = ""); next }
      cat(sprintf("[%s] %s: the flag with the weaker ridge\n", format(Sys.time(), "%H:%M:%S"), basename(w))); d <- file.path(w, KRW_ARMS[["ridge"]]); dir.create(d, showWarnings = FALSE)
      file.copy(file.path(w, "shipped", paste0(P, c("_raw_cache.rds", "_feenstra_sigma.rds"))), d, overwrite = TRUE)
      kt$kt_run(root, file.path(w, "BACI_HS92_V202601"), d, c("--stage2-gamma-v-refresh", "0", KRW_FLAGS$ridge), ncores)
    }
    truth <- readRDS(file.path(w, "truth.rds"))
    score <- function(file) {
      t <- as.data.table(readRDS(file)); s <- h$kst_score(t, truth, h$ktp_products, h$ktp_scores, kt$optimal_tariff)
      c(s, list(ridge_weight = t[is.na(trim_reason) & tier < 3 & convergence == 0, stats::median(gamma_shrink_wt, na.rm = TRUE)], gamma_level = h$ktp_scores(h$ktp_products(t, truth, kt$optimal_tariff))$gamma_level))
    }
    one <- function(a) score(tab_of(w, a))
    arms <- names(KRW_ARMS)[vapply(names(KRW_ARMS), function(a) done(w, a), logical(1))]; s <- stats::setNames(lapply(arms, one), arms); base <- c("published", "flag", "ridge")
    out[[length(out) + 1L]] <- as.data.table(c(list(world = basename(w)), k, unlist(lapply(base, function(n) stats::setNames(s[[n]], paste0(names(s[[n]]), "_", n))), recursive = FALSE)))
    if (length(arms) > 3L) extra[[length(extra) + 1L]] <- rbindlist(lapply(intersect(c("published", "ridge_alone", "flag", "ridge", "ridge_tenth"), arms), function(a) as.data.table(c(list(seed = k$seed, arm = a), s[[a]]))))
    # the three arms again, with a better prior
    gd <- function(a) file.path(w, paste0("gp_", a)); s1 <- file.path(w, "gp_stage1.rds"); have <- function(a = base) all(file.exists(file.path(gd(a), paste0(P, "_summary.txt")))); want <- c(base, "ridge70")   # patch 0178
    if (k$error == "BACI's kind" && !have(want) && "--run-prior" %in% args) {
      cl <- sub("_baci$", "_none", w); cf <- file.path(cl, "shipped", paste0(P, "_feenstra_sigma.rds"))
      if (!file.exists(cf)) { cat(sprintf("[%s] %s: Stage 1 without error\n", format(Sys.time(), "%H:%M:%S"), basename(w))); kt$kt_run(root, file.path(cl, "BACI_HS92_V202601"), dirname(cf), c("--stage", "1"), ncores) }
      if (!file.exists(s1)) saveRDS(krw_mix(as.data.table(readRDS(file.path(w, "shipped", paste0(P, "_feenstra_sigma.rds")))), as.data.table(readRDS(cf))), s1)
      for (a in want) if (!file.exists(file.path(gd(a), paste0(P, "_summary.txt")))) {
        cat(sprintf("[%s] %s: %s with a better prior\n", format(Sys.time(), "%H:%M:%S"), basename(w), a)); dir.create(gd(a), showWarnings = FALSE)
        file.copy(file.path(w, "shipped", paste0(P, "_raw_cache.rds")), gd(a), overwrite = TRUE); file.copy(s1, file.path(gd(a), paste0(P, "_feenstra_sigma.rds")), overwrite = TRUE)
        kt$kt_run(root, file.path(w, "BACI_HS92_V202601"), gd(a), c("--stage2-gamma-v-refresh", "0", "--stage2-gamma-v-passes", "1", KRW_FLAGS[[a]]), ncores)
      }
    }
    if (k$error == "BACI's kind" && have()) {
      p <- h$ktp_prior(readRDS(s1), truth, pc, kt$stage2_sigma_clean)
      gp[[length(gp) + 1L]] <- rbindlist(lapply(Filter(have, c("published", "flag", "ridge70", "ridge")), function(a) as.data.table(c(list(seed = k$seed, arm = a, prior_r = p$prior_r, prior_rel_root = p$prior_rel_root), score(file.path(gd(a), paste0(P, "_fixed_sigma.rds")))))))
    }
  }
  if (!length(out)) stop("no world with a published, a flag and a ridge run under ", dirs)
  w <- rbindlist(out); extra <- if (length(extra)) rbindlist(extra) else data.table(); g <- if (length(gp)) rbindlist(gp)[order(seed)] else data.table(); r1 <- krw_rule1(w); r2 <- krw_rule2(w); r3 <- krw_rule3(g); r4 <- krw_rule4(g)
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_)
  meta <- list(script = "validation/known_truth_ridge_weight.R", git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, rule1 = r1, rule2 = r2, rule3 = r3, rule4 = r4, worlds = w, described = extra, better_prior = g), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
  writeLines(enc2utf8(krw_md(w, r1, r2, r3, r4, extra, g, meta)), md, useBytes = TRUE)
  cat(sprintf("rule 1 %s on %d worlds, rule 2 %s on %d, rule 3 %s on %d, rule 4 %s on %d -> %s\n", r1$reading, r1$worlds, r2$reading, r2$worlds, r3$reading, r3$worlds, r4$reading, r4$worlds, md))
}
