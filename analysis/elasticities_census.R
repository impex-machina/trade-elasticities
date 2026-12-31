#!/usr/bin/env Rscript
# ============================================================================
# analysis/elasticities_census.R  (patch 0188)
#
# The elasticities a Stage-2b table has under plain names.
# substitution_elasticity is sigma and differs by product only;
# demand_elasticity is sigma - (sigma - 1) * import_share, so within a product it
# differs through the shares alone; supply_elasticity is 1 / gamma.
#
# (patch 0196) The demand side is taken over every row, as the main table has
# them since v0.17.0. The supply side leaves out the rows whose gamma the trim
# flagged (`trim_reason`), as every statistic of gamma does. Through v0.16.1 the
# flagged rows were left out of both.
#
#   rows    the 10th, 25th, 50th, 75th and 90th percentile of the three, of import_share
#           and of gamma (patch 0210), and two of the gap 1 - demand / substitution,
#           each row counted once; the mean of
#           supply_elasticity and 1 / the mean of gamma, which differ (medians do not);
#   trade   medians with each row weighted by its total_trade;
#   within  the part of the variance of ln(demand_elasticity) over the rows that
#           lies within products, which the shares alone make; the rest is sigma's;
#   large   the rows whose exporter supplies half of its market or more;
#   market  import_share summed over a market's rows: what the table covers of
#           the importer's imports of the product;
#   levels  for every column of the table the coarsest level at which its values
#           are constant (missing ones left out): "table", "product", "market"
#           (importer x product) or "row"; "none" for a column without a value.
#           Over every row for the main table's columns, over the rows that are
#           not flagged for the supply file's;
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

#' The coarsest level at which each column of a Stage-2b table is constant. @param main the main table's columns.
column_levels <- function(t, main) {
  at <- function(cols, i) {
    o <- i[order(t$good[i], t$importer[i])]; g <- rleid(t$good[o]); m <- rleid(t$good[o], t$importer[o])
    level <- function(x) {
      x <- x[o]; k <- which(!is.na(x)); n <- length(k); if (!n) return("none"); if (n == 1L) return("table")
      x <- x[k]; same <- x[-1L] == x[-n]; if (all(same)) return("table")
      a <- k[-1L]; b <- k[-n]
      if (all(same[g[a] == g[b]])) "product" else if (all(same[m[a] == m[b]])) "market" else "row"
    }
    vapply(cols, function(k) level(t[[k]]), "")
  }
  k <- setdiff(names(t), c("importer", "exporter", "good")); c(at(intersect(k, main), seq_len(nrow(t))), at(setdiff(k, main), which(is.na(t$trim_reason))))[k]
}

#' @param t a Stage-2b table with the columns of attach_elasticities(), sigma, gamma, total_trade, tier and trim_reason.
#' @param main MAIN_COLUMNS of R/country_table.R.
elasticities_census <- function(t, main) {
  need <- c("importer", "exporter", "good", "sigma", "gamma", "substitution_elasticity", "demand_elasticity", "supply_elasticity", "import_share", "total_trade", "tier", "convergence", "trim_reason"); miss <- setdiff(need, names(t))
  if (length(miss)) stop("elasticities_census(): missing columns: ", paste(miss, collapse = ", "))
  if (!is.data.table(t)) t <- as.data.table(t); d <- t[, .(importer, good, sigma, gamma, u = substitution_elasticity, e = demand_elasticity, y = supply_elasticity, s = import_share, w = total_trade, own = tier < 3L & convergence != -1L, ok = is.na(trim_reason))]; d[, gap := 1 - e / u]; b <- d[ok == TRUE, .(gamma, y, w, own)]
  q <- function(x, p) stats::quantile(x, p, names = FALSE)
  wm <- function(x, w = d$w) { o <- order(x); x[o][which(cumsum(w[o]) >= sum(w) / 2)[1L]] }          # weighted median
  five <- function(x, k) stats::setNames(as.list(q(x, c(.1, .25, .5, .75, .9))), paste0(k, "_p", c(10, 25, 50, 75, 90)))   # patch 0210
  l <- log(d$e); wi <- l - ave(l, d$good); big <- d$s >= 0.5; m <- d[, .(s = sum(s)), by = .(importer, good)]$s
  list(n_rows = nrow(d), n_supply = nrow(b), products = uniqueN(d$good), markets = length(m), products_several_sigma = d[, uniqueN(sigma), by = good][V1 > 1L, .N],
       rebuilt_max_diff = max(d[, max(abs(u - sigma), abs(e - (sigma - (sigma - 1) * s)))], b[, max(abs(y * gamma - 1))]),
       rows = c(five(d$u, "substitution"), five(d$e, "demand"), five(d$s, "share"), five(b$y, "supply"), five(b$gamma, "gamma"),
                list(gap_p50 = q(d$gap, .5), gap_p90 = q(d$gap, .9), supply_mean = mean(b$y), supply_of_mean_gamma = 1 / mean(b$gamma), supply_estimated_p50 = if (any(b$own)) q(b$y[b$own], .5) else NA_real_)),
       trade = list(substitution_p50 = wm(d$u), demand_p50 = wm(d$e), supply_p50 = wm(b$y, b$w), gamma_p50 = wm(b$gamma, b$w), share_p50 = wm(d$s), gap_p50 = wm(d$gap)),
       within = sum(wi^2) / sum((l - mean(l))^2),
       large = list(rows = sum(big), share_rows = mean(big), share_trade = sum(d$w[big]) / sum(d$w), demand_p50 = if (any(big)) q(d$e[big], .5) else NA_real_),
       market = list(covered_p50 = q(m, .5), covered_p05 = q(m, .05)), levels = as.list(column_levels(t, main)))
}

ec_md <- function(x, meta) {
  r <- x$rows; w <- x$trade; g <- x$large; fi <- function(v) format(v, big.mark = ",", scientific = FALSE); pc <- function(v, d = 1) sprintf("%.*f%%", d, 100 * v); f2 <- function(v) if (is.na(v)) "n/a" else sprintf("%.2f", v)
  line <- function(name, k, f = f2) sprintf("| `%s | %s | %s |", name, paste(vapply(r[paste0(k, "_p", c(10, 25, 50, 75, 90))], f, ""), collapse = " | "), f(w[[paste0(k, "_p50")]]))   # patch 0210
  lv <- c(product = "product", market = "importer x product", row = "importer x exporter x product", table = "the whole table", none = "no value")
  c(sprintf("# The elasticities of the published table (%s)", meta$label), "", sprintf("Table `%s` (sha256 %s...; rev %s, %s). Definitions: the header of `analysis/elasticities_census.R`.", basename(meta$stage2b), substr(meta$stage2b_sha256, 1, 12), meta$git_rev, meta$timestamp), "",
    sprintf("- %s rows, %s products, %s markets (importer x product). `sigma` takes more than one value in %d products. The three elasticities rebuilt from `sigma`, `gamma` and `import_share`: largest difference %.1e.", fi(x$n_rows), fi(x$products), fi(x$markets), x$products_several_sigma, x$rebuilt_max_diff),
    sprintf("- The supply side is in the supply file (`..._supply_for_comparison`, for comparison only: the level of `gamma` is far too high). Its lines below leave out the %s rows whose `gamma` the trim flagged (`trim_reason`); on the demand side every row counts.", fi(x$n_rows - x$n_supply)),
    "", "| over the rows, percentile | 10 | 25 | 50 | 75 | 90 | 50, weighted by trade |", "|---|---|---|---|---|---|---|",
    line("substitution_elasticity`, between a product's exporters", "substitution"), line("demand_elasticity`, what an exporter faces", "demand"),
    line("import_share`, the exporter's share of the market", "share", function(v) pc(v, if (v < 0.001) 4 else if (v < 0.01) 2 else 1)), line("supply_elasticity`, what an importer faces", "supply"), line("gamma`, its inverse", "gamma"), "",
    sprintf("- Demand: at the median row the exporter supplies %s of the importer's imports of the product and faces an elasticity %s below the product's substitution elasticity; at the 90th percentile %s and %s. The median unit of trade comes from an exporter with %s of the market, whose elasticity is %s below it.", pc(r$share_p50, 2), pc(r$gap_p50, 2), pc(r$share_p90), pc(r$gap_p90), pc(w$share_p50), pc(w$gap_p50)),
    sprintf("- %s of the variance of its logarithm over the rows lies between products, where sigma differs, and %s within them, where only the shares do.", pc(1 - x$within), pc(x$within)),
    sprintf("- In %s rows (%s, with %s of trade) one exporter supplies half of the market or more; the median elasticity it faces is %s.", fi(g$rows), pc(g$share_rows), pc(g$share_trade), f2(g$demand_p50)),
    sprintf("- Supply: over the directly estimated rows the median is %s. The mean over the rows is %s, and 1 divided by the mean of `gamma` is %s: an average depends on which of the two is averaged, a median does not.", f2(r$supply_estimated_p50), f2(r$supply_mean), f2(r$supply_of_mean_gamma)),
    sprintf("- The table's rows cover %s of a market's imports at the median and %s at the 5th percentile; the rest comes from exporters without a row.", pc(x$market$covered_p50), pc(x$market$covered_p05)),
    sprintf("- Which column takes one value per what, read off the table: %s.", paste(vapply(names(lv), function(v) { k <- names(x$levels)[unlist(x$levels) == v]; sprintf("%s: %s", lv[[v]], if (length(k)) paste0("`", k, "`", collapse = ", ") else "none") }, ""), collapse = "; ")))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  get_arg <- function(flag, default) { w <- which(args == flag); if (length(w) == 1L && length(args) > w) args[w + 1L] else default }
  s2b <- get_arg("--stage2b", "data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds"); label <- get_arg("--label", "run")
  out <- get_arg("--out", sprintf("results/elasticities_census_%s.json", label)); md <- get_arg("--md", sprintf("docs/results/elasticities_census_%s.md", label))
  if (!file.exists(s2b)) stop("Stage-2b table not found: ", s2b)
  sha <- function(p) { con <- file(p, "rb"); on.exit(close(con)); tolower(unclass(as.character(openssl::sha256(con)))) }
  source(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1])), "..", "R", "country_table.R")); t <- read_country_table(s2b); x <- elasticities_census(t, MAIN_COLUMNS)   # patch 0196
  meta <- list(stage2b = s2b, stage2b_sha256 = sha(s2b), label = label, git_rev = tryCatch(system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1], error = function(e) NA_character_), timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  for (p in c(out, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE)
  write_json(c(list(meta = meta), x), out, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ec_md(x, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); cat(L[5:length(L)], sep = "\n"); cat("->", md, "\n")
}
