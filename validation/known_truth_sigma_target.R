#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_sigma_target.R  (patch 0179)
#
# On BACI a cell's own sigma does not carry over from one period to the next
# under --stage2-moment-window 3, and a product's does (docs/results/
# sigma_product_census.md). --stage2-sigma-target product gives every cell of a
# product one sigma, the median over the product's solved cells pulled toward
# the level. What does that do to the published numbers where the truth is known?
#
# Worlds: as in validation/known_truth_product_ranking.R (36 goods, 45
# importers, products that differ in gamma, error of BACI's kind), whose
# products differ in sigma as well: a product effect with s.d. 0.3 on
# ln(sigma - 1), shared by its importers, on top of the cells' own spread.
#
# Arms (one gamma_V pass, no refreshes):
#   published  the shipped configuration;
#   cell       --stage2-moment-window 3 --shrinkage-lambda 0.04 --stage2a-lambda
#              0.02 (both ridge weights x 0.4, which keeps the published balance
#              in these worlds), one sigma per cell shrunk toward the level;
#   level      the same with --stage2-sigma-target level;
#   product    the same with --stage2-sigma-target product
#              --stage2-sigma-product-k 9 (K from BACI's census, 9.2).
# level and product start from cell's first pass, so the three share one profile.
# Not runs (scripts/apply_sigma_track.R with that profile):
#   level_product  level's table, whose cells then take one sigma per product;
#   track_level and track_product  the published gammas beside the new sigma.
#
# RULE (fixed 2026-12-24, before any run with the option). One sigma per product
# is SUPPORTED if, over the three worlds,
#   T1 its sigma error over cells (median |d ln(sigma - 1)|) is below one
#      number's in each;
#   T2 its products' sigma correlates with their true median at 0.80 or more on
#      average (ln(sigma - 1));
#   T3 its cells' opt_tariff error is not above one number's by more than 0.02
#      on average, and its products' r of gamma and of opt_tariff is not below
#      one number's by more than 0.03;
#   T4 in the three worlds whose products do not differ in sigma (--flat: the
#      --out folder of validation/known_truth_product_ranking.R with
#      known_truth_ridge_weight.R's `window_ridge` runs; read from the profiles,
#      nothing is estimated) its sigma error is not above one number's by more
#      than 0.03 on average.
# level_product was added after the rule had been read (2026-12-24: SUPPORTED,
# with products' r a little below one number's in each world) and has no rule:
# its sigma is product's and its gammas are level's. The differences between
# arms in products' r come with a bootstrap of each world's goods
# (ktp_compare() of validation/known_truth_product_ranking.R).
#
# Usage (repo root; local, no EC2; ~50 min a world on one core, seconds to read):
#   Rscript validation/known_truth_sigma_target.R --out DIR [--run] [--seeds 20261021,20261022,20261023]
#       [--flat DIR] [--ncores 1] [--json results/known_truth_sigma_target.json] [--md docs/results/known_truth_sigma_target.md]
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KTT_K <- 9
KTT_BASE <- c("--stage2-gamma-v-passes", "1", "--stage2-gamma-v-refresh", "0")
KTT_NEW <- c(KTT_BASE, "--stage2-moment-window", "3", "--shrinkage-lambda", "0.04", "--stage2a-lambda", "0.02")
KTT_ARMS <- list(published = KTT_BASE, cell = c(KTT_NEW, "--stage2-sigma-target", "cell"), level = c(KTT_NEW, "--stage2-sigma-target", "level"),
                 product = c(KTT_NEW, "--stage2-sigma-target", "product", "--stage2-sigma-product-k", KTT_K))
KTT_SIGMA_GOOD_SD <- 0.3; KTT_IMPORTERS <- 45L

ktt_world_dir <- function(out, seed) file.path(out, sprintf("s%d_c%d_sg%s_baci", seed, KTT_IMPORTERS, KTT_SIGMA_GOOD_SD))

#' The world of one seed: BACI-format files with the error, and truth.rds. @param h known_truth_product_ranking.R, @param kt known_truth_stage2.R.
ktt_world <- function(out, seed, h, kt) {
  w <- ktt_world_dir(out, seed); if (file.exists(file.path(w, "truth.rds"))) return(w)
  tmp <- file.path(out, sprintf("tmp_%d", seed)); on.exit(unlink(tmp, recursive = TRUE), add = TRUE)
  truth <- kt$make_synthetic_baci_dir(file.path(tmp, "BACI_HS92_V202601"), countries = h$KTP_COUNTRIES[seq_len(KTT_IMPORTERS)], seed = seed, shock_scale = 3, p_trade = 10.5 / (KTT_IMPORTERS - 1),
                                      good_sd = 0.7, importer_sd = 0.5, within_sd = 0.35, lines = h$ktp_lines(), sigma_good_sd = KTT_SIGMA_GOOD_SD)
  truth$error_by_pair <- kt$add_one_off_error(file.path(tmp, "BACI_HS92_V202601"), file.path(w, "BACI_HS92_V202601"), seed); saveRDS(truth, file.path(w, "truth.rds")); w
}

#' True ln(sigma - 1) by cell, keys as plain numbers.
ktt_truth <- function(truth) as.data.table(truth$sigma)[, .(importer = as.integer(importer), good = as.integer(good), yt = log(sigma_true - 1))]

#' Products' sigma in a table against their true medians.
ktt_products <- function(tab, truth) {
  x <- as.data.table(tab); if ("trim_reason" %in% names(x)) x <- x[is.na(trim_reason)]
  m <- merge(unique(x[, .(importer = as.integer(importer), good = as.integer(good), y = log(sigma - 1))]), ktt_truth(truth), by = c("importer", "good"))[, .(y = median(y), yt = median(yt)), by = good]
  list(sigma_product_r = if (sd(m$y) > 1e-8) cor(m$y, m$yt) else NA_real_, sigma_product_error = median(abs(m$y - m$yt)), sigma_product_sd = sd(m$y), sigma_product_sd_true = sd(m$yt))
}

#' T4: the error of one number and of one per product over a profile's cells. @param targets sigma_targets() of R/sigma_update.R.
ktt_flat <- function(prof, truth, targets, k = KTT_K) {
  p <- as.data.table(prof); m <- match(paste(as.integer(p$importer), as.integer(p$good)), ktt_truth(truth)[, paste(importer, good)]); yt <- ktt_truth(truth)$yt[m]
  e <- function(tg) median(abs(log(tg$sigma - 1) - yt), na.rm = TRUE); a <- targets(p, "level"); b <- targets(p, "product", product_k = k); list(cells = sum(is.finite(yt)), level = e(a), product = e(b), sd_product = sd(log(b$by_good$sigma - 1)))
}

#' The error of one sigma per product over a profile's cells at other values of K (described).
ktt_by_k <- function(prof, truth, targets, ks = c(0, 3, 9, 20, 50)) {
  p <- as.data.table(prof); t <- ktt_truth(truth); yt <- t$yt[match(paste(as.integer(p$importer), as.integer(p$good)), t[, paste(importer, good)])]
  stats::setNames(vapply(ks, function(k) median(abs(log(targets(p, "product", product_k = k)$sigma - 1) - yt), na.rm = TRUE), numeric(1)), paste0("k", ks))
}

#' (patch 0181) The cells whose profile ends at the cap are left out of the level and of the products' medians. What if they counted as
#' the highest (at the floor: the lowest) values instead? One row per way: the products' median error, r with the true medians, level.
ktt_cap <- function(prof, truth) {
  p <- as.data.table(prof); t <- ktt_truth(truth); p[, `:=`(good = as.integer(good), yt = t$yt[match(paste(as.integer(importer), as.integer(good)), t[, paste(importer, good)])])]; p <- p[is.finite(yt) & status %in% c("ok", "ceiling", "floor")]
  p[, y := ifelse(status == "ok", log(sigma - 1), ifelse(status == "ceiling", Inf, -Inf))]; hi <- max(p$y[is.finite(p$y)]); lo <- min(p$y[is.finite(p$y)]); m <- function(v) min(max(median(v), lo), hi)
  g <- p[, .(yt = median(yt), out = if (any(status == "ok")) m(y[status == "ok"]) else NA_real_, all = m(y)), by = good]
  rbindlist(lapply(c("out", "all"), function(k) { e <- g[[k]] - g$yt; data.table(at_cap = k, share = mean(p$status == "ceiling"), error = median(abs(e), na.rm = TRUE), r = cor(g[[k]], g$yt, use = "complete.obs"), level = m(if (k == "out") p$y[p$status == "ok"] else p$y) - median(p$yt)) }))
}

#' The rule. @param s one row per world and arm; @param flat one row per world without product differences.
ktt_reading <- function(s, flat) {
  a <- s[arm == "product"][order(seed)]; b <- s[arm == "level"][order(seed)]; if (nrow(a) < 3L || !identical(a$seed, b$seed) || !length(flat) || nrow(flat) < 3L) return(list(worlds = nrow(a), reading = "NOT READ"))
  d <- function(k) mean(a[[k]] - b[[k]]); t4 <- mean(flat$product - flat$level)
  ok <- c(T1 = all(a$sigma_error < b$sigma_error), T2 = mean(a$sigma_product_r) >= 0.80, T3 = d("tariff_error") <= 0.02 && d("gamma_r") >= -0.03 && d("product_r") >= -0.03, T4 = t4 <= 0.03)
  list(worlds = nrow(a), T1_better = sum(a$sigma_error < b$sigma_error), T1_mean = d("sigma_error"), T2 = mean(a$sigma_product_r), T3_cells = d("tariff_error"), T3_gamma = d("gamma_r"), T3_tariff = d("product_r"), T4 = t4, passed = as.list(ok), reading = if (all(ok)) "SUPPORTED" else "NOT SUPPORTED")
}

ktt_md <- function(s, flat, r, cmp, bk, cap, meta) {
  f <- function(x, d = 2) ifelse(is.na(x), "--", formatC(x, digits = d, format = "f")); fs <- function(x, d = 2) ifelse(is.na(x), "--", sprintf(paste0("%+.", d, "f"), x))
  nm <- c(published = "published", cell = "one sigma per cell", level = "one number", product = "one per product", level_product = "one number, then one per product in the table", track_level = "published gammas, one number", track_product = "published gammas, one per product"); cols <- c("sigma_error", "sigma_product_r", "tariff_error", "gamma_r", "product_r", "product_level", "ridge_weight")
  row <- function(z, a) sprintf("| %s | %s | %s | %s | %s | %s | %s | %s |", a, f(z$sigma_error, 3), f(z$sigma_product_r), f(z$tariff_error, 3), f(z$gamma_r, 3), f(z$product_r, 3), fs(z$product_level), f(z$ridge_weight, 3)); hd <- c("| %s | sigma - 1, cells | r of products' sigma | cells' opt_tariff | products' r of gamma | of opt_tariff | its level | ridge weight |", "|---|---|---|---|---|---|---|---|")
  m <- s[, lapply(.SD, mean), by = arm, .SDcols = cols][match(names(nm), arm)][!is.na(arm)]; s <- s[order(seed, match(arm, names(nm)))]
  c("# One sigma, one per product, or one per cell, at known truth (patch 0179)", "",
    sprintf("%d worlds whose products differ in sigma (s.d. %g on ln(sigma - 1)) and in gamma, with error of BACI's kind; rev %s, %s. The arms, the metrics and the rule: the header of `validation/known_truth_sigma_target.R`.", length(unique(s$seed)), KTT_SIGMA_GOOD_SD, meta$git_rev, meta$timestamp), "",
    if (r$reading == "NOT READ") "**Rule not read**: it needs three worlds with both arms and three without product differences." else
      sprintf("**One sigma per product: %s.** Against one number for every cell: T1, its sigma error is lower in %d of %d worlds, by %s on average. T2, its products' sigma correlates with the true medians at %s. T3, its cells' opt_tariff error differs by %s, its products' r of gamma by %s and of opt_tariff by %s. T4, where products do not differ in sigma its error is %s %s.",
              r$reading, r$T1_better, r$worlds, f(-r$T1_mean, 3), f(r$T2), fs(r$T3_cells, 3), fs(r$T3_gamma, 3), fs(r$T3_tariff, 3), f(abs(r$T4), 3), if (r$T4 > 0) "higher" else "lower"), "",
    "Means over the worlds. Errors are median absolute ones, in logs.", "", sprintf(hd[1], "arm"), hd[2], row(m, nm[m$arm]), "",
    if (length(cmp)) c("Differences in products' r, means over the worlds with 95% intervals (goods resampled within each):", "", "| arm | less | r of gamma | r of opt_tariff |", "|---|---|---|---|",
      vapply(cmp, function(z) sprintf("| %s | %s | %s [%s, %s] | %s [%s, %s] |", nm[[z$arm]], nm[[z$base]], fs(z$gamma, 3), fs(z$gamma_ci[1], 3), fs(z$gamma_ci[2], 3), fs(z$tariff, 3), fs(z$tariff_ci[1], 3), fs(z$tariff_ci[2], 3)), ""), ""),
    if (length(bk) && nrow(bk)) c(sprintf("K matters little: over the profiles' cells the sigma error of one per product is %s at K = %s (means over the worlds).", paste(f(colMeans(bk[, !"seed"]), 3), collapse = ", "), paste(sub("^k", "", setdiff(names(bk), "seed")), collapse = ", ")), ""),
    if (length(cap) && nrow(cap)) { z <- cap[, lapply(.SD, mean), by = at_cap, .SDcols = c("share", "error", "r", "level")]; o <- z[at_cap == "out"]; a <- z[at_cap == "all"]
      c(sprintf("The cells whose profile ends at the cap (%.0f%%) are left out of the medians. Counted as the highest values instead, the products' median error is %s, not %s, their r with the true medians %s, not %s, and the level is off by %s, not %s (means over the worlds; patch 0181).", 100 * o$share, f(a$error, 3), f(o$error, 3), f(a$r), f(o$r), fs(a$level), fs(o$level)), "") },
    "World by world:", "", sprintf(hd[1], "seed, arm"), hd[2], row(s, sprintf("%d, %s", s$seed, nm[s$arm])), "",
    if (length(flat) && nrow(flat)) c("Worlds whose products do not differ in sigma (error over the profile's cells):", "", "| seed | cells | one number | one per product | s.d. of the products' sigma it finds |", "|---|---|---|---|---|", sprintf("| %d | %d | %s | %s | %s |", flat$seed, flat$cells, f(flat$level, 3), f(flat$product, 3), f(flat$sd_product, 3)), ""),
    "The size of the product differences was set, not estimated: BACI's product medians have a standard deviation of about 0.3 as well (`docs/results/sigma_product_census_0180.md`).")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_sigma_target.R --out DIR [--run] [--seeds S,S,S] [--flat DIR] [--ncores 1]")
  seeds <- as.integer(strsplit(get_arg("--seeds", "20261021,20261022,20261023"), ",")[[1]]); flat_dir <- get_arg("--flat"); ncores <- as.integer(get_arg("--ncores", "1"))
  json <- get_arg("--json", file.path(root, "results/known_truth_sigma_target.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_sigma_target.md"))
  kt <- new.env(); sys.source(file.path(root, "validation/known_truth_stage2.R"), envir = kt); kt$kt_source(root, kt); sys.source(file.path(root, "R/sigma_update.R"), envir = kt)
  h <- new.env(); for (f in c("known_truth_product_ranking.R", "known_truth_sigma_track.R")) sys.source(file.path(root, "validation", f), envir = h)
  P <- kt$KT_PREFIX; done <- function(w, a) file.exists(file.path(w, a, paste0(P, "_summary.txt"))); res <- list(); flat <- list(); goods <- list(); bk <- list(); cap <- list()
  for (seed in seeds) {
    w <- if ("--run" %in% args) ktt_world(out, seed, h, kt) else ktt_world_dir(out, seed); if (!file.exists(file.path(w, "truth.rds"))) { cat(seed, ": no world here (--run makes it)\n", sep = ""); next }
    for (a in names(KTT_ARMS)) if (!done(w, a) && "--run" %in% args) {
      cat(sprintf("[%s] %d: %s\n", format(Sys.time(), "%H:%M:%S"), seed, a)); d <- file.path(w, a); dir.create(d, showWarnings = FALSE)
      if (a != "published") file.copy(file.path(w, "published", paste0(P, c("_raw_cache.rds", "_feenstra_sigma.rds"))), d, overwrite = TRUE)
      kt$kt_run(root, file.path(w, "BACI_HS92_V202601"), d, c(KTT_ARMS[[a]], if (a %in% c("level", "product")) c("--stage2b-resume-from", shQuote(file.path(w, "cell", paste0(P, "_fixed_sigma_pass1.rds"))))), ncores)
    }
    arms <- Filter(function(a) done(w, a), names(KTT_ARMS)); truth <- readRDS(file.path(w, "truth.rds")); tab <- function(a) as.data.table(readRDS(file.path(w, a, paste0(P, "_fixed_sigma.rds")))); tabs <- stats::setNames(lapply(arms, tab), arms)
    pf <- file.path(w, "cell", paste0(P, "_sigma_update_pass1.csv"))
    if (all(c("published", "cell") %in% arms)) { p <- fread(pf, colClasses = list(character = c("importer", "good"))); bk[[length(bk) + 1L]] <- as.data.table(c(list(seed = seed), as.list(ktt_by_k(p, truth, kt$sigma_targets)))); cap[[length(cap) + 1L]] <- cbind(data.table(seed = seed), ktt_cap(p, truth)); for (tg in c("level", "product")) tabs[[paste0("track_", tg)]] <- kt$apply_sigma_track(tabs$published, p, target = tg, product_k = if (tg == "product") KTT_K else NA_real_)$table
      if ("level" %in% arms) tabs$level_product <- kt$apply_sigma_track(tabs$level, p, target = "product", product_k = KTT_K)$table }
    for (a in names(tabs)) goods[[a]][[as.character(seed)]] <- h$ktp_products(tabs[[a]], truth, kt$optimal_tariff)
    for (a in names(tabs)) res[[length(res) + 1L]] <- as.data.table(c(list(seed = seed, arm = a), h$kst_score(tabs[[a]], truth, h$ktp_products, h$ktp_scores, kt$optimal_tariff), ktt_products(tabs[[a]], truth),
      list(ridge_weight = tabs[[a]][is.na(trim_reason) & tier < 3 & convergence == 0, median(gamma_shrink_wt, na.rm = TRUE)])))
  }
  if (!is.null(flat_dir)) for (w in list.dirs(flat_dir, recursive = FALSE)) {
    k <- h$kst_world(basename(w)); f <- file.path(w, "window_ridge", paste0(P, "_sigma_update_pass1.csv")); if (is.null(k) || k$error != "BACI's kind" || !file.exists(f)) next
    flat[[length(flat) + 1L]] <- as.data.table(c(list(seed = k$seed), ktt_flat(fread(f, colClasses = list(character = c("importer", "good"))), readRDS(file.path(w, "truth.rds")), kt$sigma_targets)))
  }
  if (!length(res)) stop("no finished run under ", out); s <- rbindlist(res); flat <- if (length(flat)) rbindlist(flat)[order(seed)] else data.table(); r <- ktt_reading(s, flat)
  cmp <- lapply(Filter(function(z) length(goods[[z[1]]]) > 0L && identical(names(goods[[z[1]]]), names(goods[[z[2]]])), list(c("level", "product"), c("level", "level_product"), c("published", "level_product"), c("track_product", "level_product"))),
                function(z) c(list(arm = z[2], base = z[1]), h$ktp_compare(goods[[z[1]]], goods[[z[2]]])[c("seeds", "gamma", "gamma_ci", "tariff", "tariff_ci")]))
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); meta <- list(script = "validation/known_truth_sigma_target.R", git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, rule = r, runs = s, compare = cmp, by_k = if (length(bk)) rbindlist(bk) else NULL, cap = if (length(cap)) rbindlist(cap) else NULL, flat = flat), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); writeLines(enc2utf8(ktt_md(s, flat, r, cmp, if (length(bk)) rbindlist(bk) else NULL, if (length(cap)) rbindlist(cap) else NULL, meta)), md, useBytes = TRUE); cat(sprintf("one sigma per product: %s, %d worlds -> %s\n", r$reading, r$worlds, md))
}
