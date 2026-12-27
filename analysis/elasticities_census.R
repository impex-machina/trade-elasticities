#!/usr/bin/env Rscript
# ============================================================================
# analysis/elasticities_census.R  (patch 0188)
#
# The elasticities a Stage-2b table has under plain names, over its published
# rows. substitution_elasticity is sigma and differs by product only;
# demand_elasticity is sigma - (sigma - 1) * import_share, so within a product it
# differs through the shares alone; supply_elasticity is 1 / gamma.
#
#   rows    quantiles of the three, of import_share and of the gap
#           1 - demand / substitution, each row counted once; the mean of
#           supply_elasticity and 1 / the mean of gamma, which differ (medians do not);
#   trade   medians with each row weighted by its total_trade;
#   within  the part of the variance of ln(demand_elasticity) over the rows that
#           lies within products, which the shares alone make; the rest is sigma's;
#   large   the rows whose exporter supplies half of its market or more;
#   market  import_share summed over a market's published rows: what the table
#           covers of the importer's imports of the product;
#   levels  for every column of the table the coarsest level at which its values
#           are constant (missing ones left out): "table", "product", "market"
#           (importer x product) or "row"; "none" for a column without a value.
#           The dataset card and the README say which number varies by what;
#           tests/testthat/test-elasticities-0188.R holds them to this.
#
# The three are rebuilt from sigma, gamma and import_share on the way; the
# largest difference is in the record and should be zero up to rounding; the
# number of products with more than one sigma should be zero.
#
# Usage (repo root; local, no EC2, under a minute; on each release through
# scripts/refresh_table_censuses.R):
#   Rscript analysis/elasticities_census.R --stage2b PATH [--label v0161]
#       [--out results/elasticities_census_v0161.json] [--md docs/results/elasticities_census_v0161.md]
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

#' The coarsest level at which each column of a Stage-2b table is constant, over its published rows.
column_levels <- function(t) {
  d <- as.data.table(t)[is.na(trim_reason)]; o <- order(d$good, d$importer); g <- rleid(d$good[o]); m <- rleid(d$good[o], d$importer[o])
  level <- function(x) {
    x <- x[o]; k <- which(!is.na(x)); n <- length(k); if (!n) return("none"); if (n == 1L) return("table")
    x <- x[k]; same <- x[-1L] == x[-n]; if (all(same)) return("table")
    a <- k[-1L]; b <- k[-n]
    if (all(same[g[a] == g[b]])) "product" else if (all(same[m[a] == m[b]])) "market" else "row"
  }
  vapply(setdiff(names(d), c("importer", "exporter", "good")), function(k) level(d[[k]]), "")
}

#' @param t a Stage-2b table with the columns of attach_elasticities(), sigma, gamma, total_trade, tier and trim_reason.
elasticities_census <- function(t) {
  need <- c("importer", "exporter", "good", "sigma", "gamma", "substitution_elasticity", "demand_elasticity", "supply_elasticity", "import_share", "total_trade", "tier", "convergence", "trim_reason"); miss <- setdiff(need, names(t))
  if (length(miss)) stop("elasticities_census(): missing columns: ", paste(miss, collapse = ", "))
  d <- as.data.table(t)[is.na(trim_reason), .(importer, good, sigma, gamma, u = substitution_elasticity, e = demand_elasticity, y = supply_elasticity, s = import_share, w = total_trade, own = tier < 3L & convergence != -1L)]; d[, gap := 1 - e / u]
  q <- function(x, p) stats::quantile(x, p, names = FALSE)
  wm <- function(x) { o <- order(x); x[o][which(cumsum(d$w[o]) >= sum(d$w) / 2)[1L]] }          # weighted median
  l <- log(d$e); wi <- l - ave(l, d$good); big <- d$s >= 0.5; m <- d[, .(s = sum(s)), by = .(importer, good)]$s
  list(n_rows = nrow(d), products = uniqueN(d$good), markets = length(m), products_several_sigma = d[, uniqueN(sigma), by = good][V1 > 1L, .N],
       rebuilt_max_diff = d[, max(abs(u - sigma), abs(e - (sigma - (sigma - 1) * s)), abs(y * gamma - 1))],
       rows = list(substitution_p50 = q(d$u, .5), demand_p10 = q(d$e, .1), demand_p50 = q(d$e, .5), demand_p90 = q(d$e, .9), share_p50 = q(d$s, .5), share_p90 = q(d$s, .9), gap_p50 = q(d$gap, .5), gap_p90 = q(d$gap, .9),
                   supply_p10 = q(d$y, .1), supply_p50 = q(d$y, .5), supply_p90 = q(d$y, .9), supply_mean = mean(d$y), supply_of_mean_gamma = 1 / mean(d$gamma), supply_estimated_p50 = if (any(d$own)) q(d$y[d$own], .5) else NA_real_),
       trade = list(substitution_p50 = wm(d$u), demand_p50 = wm(d$e), supply_p50 = wm(d$y), share_p50 = wm(d$s), gap_p50 = wm(d$gap)),
       within = sum(wi^2) / sum((l - mean(l))^2),
       large = list(rows = sum(big), share_rows = mean(big), share_trade = sum(d$w[big]) / sum(d$w), demand_p50 = if (any(big)) q(d$e[big], .5) else NA_real_),
       market = list(covered_p50 = q(m, .5), covered_p05 = q(m, .05)), levels = as.list(column_levels(t)))
}

ec_md <- function(x, meta) {
  r <- x$rows; w <- x$trade; g <- x$large; fi <- function(v) format(v, big.mark = ",", scientific = FALSE); pc <- function(v, d = 1) sprintf("%.*f%%", d, 100 * v); f2 <- function(v) if (is.na(v)) "n/a" else sprintf("%.2f", v)
  lv <- c(product = "product", market = "importer x product", row = "importer x exporter x product", table = "the whole table", none = "no value")
  c(sprintf("# The elasticities of the published table (%s)", meta$label), "", sprintf("Table `%s` (sha256 %s...; rev %s, %s). Definitions: the header of `analysis/elasticities_census.R`.", basename(meta$stage2b), substr(meta$stage2b_sha256, 1, 12), meta$git_rev, meta$timestamp), "",
    sprintf("- %s published rows, %s products, %s markets (importer x product). `sigma` takes more than one value in %d products. The three elasticities rebuilt from `sigma`, `gamma` and `import_share`: largest difference %.1e.", fi(x$n_rows), fi(x$products), fi(x$markets), x$products_several_sigma, x$rebuilt_max_diff),
    "", "| | 10th percentile | median | 90th percentile | median, weighted by trade |", "|---|---|---|---|---|",
    sprintf("| `substitution_elasticity`, between a product's exporters | | %s | | %s |", f2(r$substitution_p50), f2(w$substitution_p50)),
    sprintf("| `demand_elasticity`, what an exporter faces | %s | %s | %s | %s |", f2(r$demand_p10), f2(r$demand_p50), f2(r$demand_p90), f2(w$demand_p50)),
    sprintf("| `supply_elasticity`, what an importer faces | %s | %s | %s | %s |", f2(r$supply_p10), f2(r$supply_p50), f2(r$supply_p90), f2(w$supply_p50)), "",
    sprintf("- Demand: at the median row the exporter supplies %s of the importer's imports of the product and faces an elasticity %s below the product's substitution elasticity; at the 90th percentile %s and %s. The median unit of trade comes from an exporter with %s of the market, whose elasticity is %s below it.", pc(r$share_p50, 2), pc(r$gap_p50, 2), pc(r$share_p90), pc(r$gap_p90), pc(w$share_p50), pc(w$gap_p50)),
    sprintf("- %s of the variance of its logarithm over the rows lies between products, where sigma differs, and %s within them, where only the shares do.", pc(1 - x$within), pc(x$within)),
    sprintf("- In %s rows (%s, with %s of trade) one exporter supplies half of the market or more; the median elasticity it faces is %s.", fi(g$rows), pc(g$share_rows), pc(g$share_trade), f2(g$demand_p50)),
    sprintf("- Supply: over the directly estimated rows the median is %s. The mean over the rows is %s, and 1 divided by the mean of `gamma` is %s: an average depends on which of the two is averaged, a median does not.", f2(r$supply_estimated_p50), f2(r$supply_mean), f2(r$supply_of_mean_gamma)),
    sprintf("- The table's rows cover %s of a market's imports at the median and %s at the 5th percentile; the rest comes from exporters without a published row.", pc(x$market$covered_p50), pc(x$market$covered_p05)),
    sprintf("- Which column takes one value per what, read off the table: %s.", paste(vapply(names(lv), function(v) { k <- names(x$levels)[unlist(x$levels) == v]; sprintf("%s: %s", lv[[v]], if (length(k)) paste0("`", k, "`", collapse = ", ") else "none") }, ""), collapse = "; ")))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default) { w <- which(args == flag); if (length(w) == 1L && length(args) > w) args[w + 1L] else default }
  s2b <- get_arg("--stage2b", "data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds"); label <- get_arg("--label", "run")
  out <- get_arg("--out", sprintf("results/elasticities_census_%s.json", label)); md <- get_arg("--md", sprintf("docs/results/elasticities_census_%s.md", label))
  if (!file.exists(s2b)) stop("Stage-2b table not found: ", s2b)
  sha <- function(p) { con <- file(p, "rb"); on.exit(close(con)); tolower(unclass(as.character(openssl::sha256(con)))) }
  t <- readRDS(s2b); setDT(t); x <- elasticities_census(t)
  meta <- list(stage2b = s2b, stage2b_sha256 = sha(s2b), label = label, git_rev = tryCatch(system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_), timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(out, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(c(list(meta = meta), x), out, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ec_md(x, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); cat(L[5:length(L)], sep = "\n"); cat("->", md, "\n")
}
