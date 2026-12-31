#!/usr/bin/env Rscript
# ============================================================================
# scripts/check_products.R  (patch 0211)
#
# The published rows of some products, made again from BACI's yearly files on a PC and
# set beside the published ones.
#
# The full estimation needs a large machine because it holds all products at once. But
# every product is estimated by itself. Only a few numbers are taken over all of them: the
# level of sigma, Stage 2b's default gamma_V, and the bounds beyond which the tails of
# gamma are cut (0.5% at each end). The published files have them (--pooled-from of
# scripts/run_estimation.R), so a run on a few products can give the published rows.
#
# Two runs, so that a difference can be placed:
#   stage1   Stage 1 from BACI, set beside the published Stage-1 table;
#   stage2   Stages 2a and 2b from BACI and the published Stage-1 table, with these
#            numbers and as many passes as the published run made, set beside the
#            published tables of Stage 2.
#
# What can still differ: the bounds of the tails moved a little from pass to pass in the
# published run, and its files have those of the last. A gamma beyond them is not lent to
# the other importers of its exporter, so where one lay beyond them in an earlier pass
# only, some rows of its product move.
#
# Usage (repo root; the published files in data/derived):
#   Rscript scripts/check_products.R --data ../BACI_HS92_V202601 --out ../te_products [--ncores N]
#       [--product-sample 0.02] [--product-seed 20260926] [--raw RAW] [--published data/derived]
#       [--json OUT/products_again.json] [--md OUT/products_again.md] [--read-only]
# On 2% of the products about 1 1/2 hours with 10 cores and 10 GB of memory. Another seed
# gives other products. --raw takes a raw cache of all products (docs/replication.md,
# section 1) instead of reading the yearly files again. A finished run is not made again,
# one that was cut short starts afresh.
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

CKP_CTRY <- "baci_hs92_v202601_elast_country_hs4"; CKP_REG <- "baci_hs92_v202601_elast_regional_hs4"
CKP_COLUMNS <- list(stage1 = c("sigma", "gamma"), stage2a = "gamma", stage2b_main = c("substitution_elasticity", "demand_elasticity", "import_share"), stage2b_supply = c("gamma", "gamma_se", "opt_tariff"))

ckp_code <- function(x) if (is.numeric(x)) as.character(as.integer(x)) else sub("^0+(?=.)", "", as.character(x), perl = TRUE)
ckp_key <- function(x) do.call(paste, c(lapply(intersect(c("importer", "exporter", "good"), names(x)), function(k) ckp_code(x[[k]])), sep = "|"))

#' One made again beside the published one, on the products that were made again.
#' @param a the table made again. @param b the published one. @param columns what is compared.
#' @return list(rows: in both, only_again, only_published, columns = data.table(column, values, within_0.1pct, within_1pct, p99, max)), differences relative to the published value.
ckp_compare <- function(a, b, columns) {
  a <- as.data.table(a); b <- as.data.table(b); b <- b[ckp_code(b$good) %in% unique(ckp_code(a$good))]; ka <- ckp_key(a); kb <- ckp_key(b); m <- match(kb, ka); ib <- which(!is.na(m)); ia <- m[ib]
  if (anyDuplicated(ka) || anyDuplicated(kb)) stop("a row stands twice", call. = FALSE)
  one <- function(k) { x <- a[[k]][ia]; y <- b[[k]][ib]; if (is.null(x) || is.null(y)) stop("no column ", k, call. = FALSE)
    d <- abs(x - y) / pmax(abs(y), 1e-9); d[is.na(x) & is.na(y)] <- NA; d[is.na(x) != is.na(y)] <- Inf; d <- d[!is.na(d)]
    data.table(column = k, values = length(d), within_0.1pct = mean(d <= 0.001), within_1pct = mean(d <= 0.01), p99 = unname(stats::quantile(d, 0.99, type = 1)), max = max(d)) }
  list(rows = length(ib), only_again = nrow(a) - length(ib), only_published = nrow(b) - length(ib), columns = rbindlist(lapply(columns, one)))
}

#' AS PUBLISHED: the same rows, and at least 99% of the values of every column within 1%. The rule was set with the script, before any run on BACI.
ckp_says <- function(z) if (all(vapply(z, function(t) t$only_again == 0L && t$only_published == 0L && all(t$columns$within_1pct >= 0.99), TRUE))) "AS PUBLISHED" else "DIFFERS"

ckp_md <- function(o) {
  n <- function(v) format(v, big.mark = ",", trim = TRUE); pc <- function(v) ifelse(v == 1, "all", ifelse(v > 0.9999, "all but a few", sprintf("%.2f%%", 100 * v))); sm <- function(v) ifelse(!is.finite(v), "missing in one", ifelse(v < 1e-6, "below 0.0001%", sprintf("%.3g%%", 100 * v)))
  lab <- c(stage1 = "Stage 1: importer × product", stage2a = "Stage 2a: region × region × product", stage2b_main = "main table", stage2b_supply = "supply file"); row <- function(k) { t <- o$tables[[k]]; c <- t$columns; sprintf("| %s | `%s` | %s | %s | %s | %s | %s |", c(lab[[k]], rep("", nrow(c) - 1L)), c$column, n(c$values), pc(c$within_0.1pct), pc(c$within_1pct), sm(c$p99), sm(c$max)) }
  miss <- vapply(o$tables, function(t) t$only_again + t$only_published, 0L)
  c("# The published rows of some products, made again", "", "Written by `scripts/check_products.R`; its header says how and why.", "",
    sprintf("On %s, %d of the %s products (seed %s) were estimated again from BACI's yearly files, on a PC with %s, and set beside the published files of release %s: **%s**.", o$meta$date, length(o$products), n(o$meta$products_published), o$meta$seed, o$meta$r, o$meta$release, c("AS PUBLISHED" = "they come out as published", "DIFFERS" = "they do not all come out as published")[[o$says]]), "",
    "Stage 1 is made from BACI alone. Stage 2 starts from the published Stage-1 table; the few numbers that are taken over all products come from the published files.", "",
    "| Table | Column | Values | Within 0.1% | Within 1% | 99 in 100 are closer than | Furthest |", "|---|---|---:|---:|---:|---:|---:|", unlist(lapply(names(o$tables), row)), "",
    if (all(miss == 0L)) "Every table has the same rows as the published one." else paste0("Rows in one of the two only: ", paste(sprintf("%s %d", lab[names(miss)[miss > 0L]], miss[miss > 0L]), collapse = ", "), "."),
    "What can still move a row of Stage 2: the bounds of the tails that are cut moved from pass to pass in the published run, and its files have only the last.", "",
    paste0("Products: ", paste(o$products, collapse = ", "), "."), "", sprintf("Rule, set with the script: \"as published\" means the same rows and at least 99%% of each column within 1%%. Code: `%s`.", o$meta$git_rev))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  data <- get_arg("--data"); out <- get_arg("--out"); pub <- get_arg("--published", "data/derived"); raw <- get_arg("--raw"); seed <- get_arg("--product-seed", "20260926"); frac <- get_arg("--product-sample", "0.02"); ro <- "--read-only" %in% args
  if (is.null(out) || is.null(data) && !ro) stop("usage: Rscript scripts/check_products.R --data ../BACI_HS92_V202601 --out ../te_products [--ncores N] [--product-sample 0.02] [--product-seed 20260926] [--raw RAW] [--published data/derived] [--json F] [--md F] [--read-only]", call. = FALSE)
  json <- get_arg("--json", file.path(out, "products_again.json")); md <- get_arg("--md", file.path(out, "products_again.md")); P <- function(...) file.path(pub, ...); s1 <- paste0(CKP_CTRY, "_feenstra_sigma.rds"); tab <- paste0(CKP_CTRY, "_fixed_sigma.rds")
  need <- c(P("stage1", s1), P("stage2a", paste0(CKP_REG, "_fixed_sigma.rds")), P("stage2b", c(tab, paste0(CKP_CTRY, c("_supply_for_comparison.rds", "_sigma_update_passes.csv", "_gamma_v_refresh.csv"))))); gone <- c(need, data, raw)[!file.exists(c(need, data, raw))]
  if (length(gone)) stop("not found: ", paste(gone, collapse = ", "), if (any(gone %in% need)) "; Rscript scripts/download_outputs.R gets the published files", call. = FALSE)
  rs <- file.path(R.home("bin"), "Rscript"); say <- function(...) { cat(format(Sys.time(), "%H:%M"), " ", ..., "\n", sep = ""); utils::flush.console() }; passes <- nrow(fread(need[6L])); cores <- get_arg("--ncores")
  runs <- list(stage1 = list(done = s1, flags = c("--stage", "1")), stage2 = list(done = tab, flags = c("--pooled-from", P("stage2b"), "--stage2-gamma-v-refresh", passes, "--stage2-gamma-v-refresh-until", "0")))
  cache <- file.path(out, names(runs), paste0(CKP_CTRY, "_raw_cache.rds"))
  if (!ro) for (r in names(runs)) {
    d <- file.path(out, r); if (file.exists(file.path(d, runs[[r]]$done)) && file.exists(file.path(d, "finished"))) { say(r, ": there already"); next }
    dir.create(d, recursive = TRUE, showWarnings = FALSE); unlink(setdiff(list.files(d, full.names = TRUE), file.path(d, basename(cache[1L])))); mine <- file.path(d, basename(cache[1L])); have <- setdiff(c(raw, cache[file.exists(cache)]), mine)   # an unfinished run starts afresh; BACI is read once
    if (!file.exists(mine) && length(have) && !suppressWarnings(file.link(have[1L], mine))) file.copy(have[1L], mine)
    if (r == "stage2") file.copy(need[1L], file.path(d, s1), overwrite = TRUE); say(r, ": started; log in ", file.path(d, "run.log")); t0 <- Sys.time()
    a <- c("scripts/run_estimation.R", "--data", data, "--out-dir", d, "--product-sample", frac, "--product-seed", seed, if (!is.null(cores)) c("--ncores", cores), runs[[r]]$flags)
    s <- suppressWarnings(system2(rs, shQuote(a), stdout = file.path(d, "run.log"), stderr = file.path(d, "run.log"))); if (!identical(as.integer(s), 0L) || !file.exists(file.path(d, runs[[r]]$done))) stop(r, " did not finish: see ", file.path(d, "run.log"), call. = FALSE)
    writeLines(sprintf("%.0f", as.numeric(difftime(Sys.time(), t0, units = "mins"))), file.path(d, "finished")); say(sprintf("%s: done in %s minutes", r, readLines(file.path(d, "finished"))))
  }
  g <- function(r, f) readRDS(file.path(out, r, f)); reg <- list.files(file.path(out, "stage2"), sprintf("^%s_fixed_sigma_sigmaupd[0-9]+[.]rds$", CKP_REG)); again <- g("stage2", tab); b <- lapply(need[1:4], readRDS)   # Stage 2a is run again at the solved sigma; the last one is published
  z <- list(stage1 = ckp_compare(g("stage1", s1), b[[1L]], CKP_COLUMNS$stage1), stage2a = ckp_compare(g("stage2", if (length(reg)) reg[order(as.integer(gsub("^.*_sigmaupd|[.]rds$", "", reg)), decreasing = TRUE)][1L] else paste0(CKP_REG, "_fixed_sigma.rds")), b[[2L]], CKP_COLUMNS$stage2a),
            stage2b_main = ckp_compare(again, b[[3L]], CKP_COLUMNS$stage2b_main), stage2b_supply = ckp_compare(again, b[[4L]], CKP_COLUMNS$stage2b_supply))
  man <- fread("data/manifest.csv"); tag <- unique(sub("^.*/resolve/([^/]+)/.*$", "\\1", man$hf_url)); rev <- suppressWarnings(tryCatch(system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE), error = function(e) NA)); mins <- vapply(names(runs), function(r) as.numeric(readLines(file.path(out, r, "finished"))), 0)
  o <- list(meta = list(date = format(Sys.Date()), timestamp = format(Sys.time(), tz = "UTC", usetz = TRUE), git_rev = rev[1L], release = tag[1L], seed = seed, share = as.numeric(frac), r = sprintf("R %s.%s on %s", R.version$major, R.version$minor, Sys.info()[["sysname"]]), minutes = as.list(mins), products_published = uniqueN(b[[3L]]$good), passes = passes),
            products = sort(sprintf("%04d", as.integer(unique(ckp_code(again$good))))), says = ckp_says(z), tables = z)
  for (f in c(json, md)) dir.create(dirname(f), recursive = TRUE, showWarnings = FALSE); write_json(o, json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "string"); L <- ckp_md(o); con <- file(md, "wb"); writeLines(enc2utf8(L), con, sep = "\n", useBytes = TRUE); close(con)
  cat(L, sep = "\n"); cat("\nwritten: ", json, ", ", md, "\n", sep = ""); quit(save = "no", status = if (o$says == "AS PUBLISHED") 0L else 2L)
}
