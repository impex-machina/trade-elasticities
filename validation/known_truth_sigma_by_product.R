#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_sigma_by_product.R  (patch 0178)
#
# analysis/sigma_product_census.R asks whether BACI's products differ in sigma.
# Does the update find product differences where there are none? In the worlds
# read here sigma differs by cell, around one level; the products differ in
# their gammas (and, with error of BACI's kind, in the size of the error). Per
# run, over products: the standard deviation of the median error of ln(sigma - 1)
# as solved (<prefix>_sigma_update_pass1.csv, before any shrinkage) beside the
# sampling error such a median has (1.2533 s.d. / sqrt(cells)), and its
# correlation with the product's true median ln gamma. What the products'
# medians show beyond sampling error is invented.
#
# Arms: the published configuration (products of annual changes), the flag
# (--stage2-moment-window 3) and the flag with the weaker ridge, from the --out
# folders of validation/known_truth_product_ranking.R and
# validation/known_truth_uv_noise.R (_good_importer worlds) and from
# validation/known_truth_ridge_weight.R. Nothing is estimated. Described: the
# numbers were seen before this script was written.
#
# Usage (repo root; seconds):
#   Rscript validation/known_truth_sigma_by_product.R --worlds DIR[,DIR...]
#       [--json results/known_truth_sigma_by_product.json] [--md docs/results/known_truth_sigma_by_product.md]
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KSP_ARMS <- c(published = "shipped", flag = "window", ridge = "window_ridge")

#' One run: how much products differ in the error of their solved sigma. @param p the profile; @param truth the world's truth.rds; NULL below five products.
ksp_products <- function(p, truth) {
  p <- as.data.table(p)[status == "ok" & sigma > 1, .(importer = as.character(as.integer(importer)), good = as.character(as.integer(good)), sigma)]
  s <- unique(as.data.table(truth$sigma)[, .(importer = as.character(as.integer(importer)), good = as.character(as.integer(good)), sigma_true)]); g <- as.data.table(truth$gamma)[, .(lg = median(log(gamma_true))), by = .(good = as.character(as.integer(good)))]
  d <- merge(p, s, by = c("importer", "good"))[, e := log(sigma - 1) - log(sigma_true - 1)]; m <- merge(d[, .(e = median(e), y = median(log(sigma - 1)), yt = median(log(sigma_true - 1)), se = 1.2533 * sd(e) / sqrt(.N), n = .N), by = good], g, by = "good"); if (nrow(m) < 5L) return(NULL)
  list(products = nrow(m), cells = median(m$n), sd_solved = sd(m$y), sd_true = sd(m$yt), sd_error = sd(m$e), sampling_se = sqrt(mean(m$se^2)), r_gamma = cor(m$e, m$lg))
}

ksp_md <- function(x, meta) {
  f <- function(v, d = 2) ifelse(is.na(v), "--", formatC(v, digits = d, format = "f")); fs <- function(v) sprintf("%+.2f", v); b <- x[error == "BACI's kind"]; rg <- function(a, k, g = f) paste(g(range(b[arm == a][[k]])), collapse = " to ")
  c("# Does the update invent product differences in sigma? (patch 0178)", "",
    sprintf("%d worlds in which products differ in gamma and not in sigma; rev %s, %s. Definitions: the header of `validation/known_truth_sigma_by_product.R`.", length(unique(x$world)), meta$git_rev, meta$timestamp), "",
    if (nrow(b)) c(sprintf("**With products of annual changes, yes.** In the worlds with error of BACI's kind the products' median error differs by %s in ln(sigma - 1) (standard deviation over products; sampling alone gives %s), and it goes with the product's gamma, r %s. **With annual x three-year products, no:** %s with the published ridge weights and %s with the weaker ridge, no more than sampling gives (%s and %s).",
      rg("published", "sd_error"), rg("published", "sampling_se"), rg("published", "r_gamma", fs), rg("flag", "sd_error"), rg("ridge", "sd_error"), rg("flag", "sampling_se"), rg("ridge", "sampling_se")), ""),
    "| seed | error | arm | products | solved cells a product | s.d. over products: solved | true | of the error | sampling error | r of the error with the product's ln gamma |", "|---|---|---|---|---|---|---|---|---|---|",
    sprintf("| %d | %s | %s | %d | %g | %s | %s | %s | %s | %s |", x$seed, x$error, x$arm, x$products, x$cells, f(x$sd_solved), f(x$sd_true), f(x$sd_error), f(x$sampling_se), fs(x$r_gamma)))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), ".."), winslash = "/")
  dirs <- get_arg("--worlds"); if (is.null(dirs)) stop("usage: Rscript validation/known_truth_sigma_by_product.R --worlds DIR[,DIR...] [--json F] [--md F]")
  json <- get_arg("--json", file.path(root, "results/known_truth_sigma_by_product.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_sigma_by_product.md"))
  h <- new.env(); sys.source(file.path(root, "validation/known_truth_sigma_track.R"), envir = h); out <- list()
  for (w in unlist(lapply(strsplit(dirs, ",")[[1]], list.dirs, recursive = FALSE))) {
    k <- h$kst_world(basename(w)); if (is.null(k) || !isTRUE(k$products) || !file.exists(file.path(w, "truth.rds"))) next
    truth <- readRDS(file.path(w, "truth.rds"))
    for (a in names(KSP_ARMS)) { f <- list.files(file.path(w, KSP_ARMS[[a]]), pattern = "_country_hs4_sigma_update_pass1\\.csv$", full.names = TRUE); if (length(f) == 1L) { r <- ksp_products(fread(f), truth); if (!is.null(r)) out[[length(out) + 1L]] <- as.data.table(c(list(world = basename(w), seed = k$seed, error = k$error, arm = a), r)) } }
  }
  if (!length(out)) stop("no run with a sigma profile under ", dirs)
  x <- rbindlist(out)[order(match(sub(",.*$", "", error), c("BACI's kind", "normal", "none")), error, seed, match(arm, names(KSP_ARMS)))]
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_); meta <- list(script = "validation/known_truth_sigma_by_product.R", git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, runs = x), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); writeLines(enc2utf8(ksp_md(x, meta)), md, useBytes = TRUE); cat(sprintf("%d runs in %d worlds -> %s\n", nrow(x), length(unique(x$world)), md))
}
