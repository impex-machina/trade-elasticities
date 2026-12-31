#!/usr/bin/env Rscript
# ============================================================================
# paper/exhibits.R  (patch 0206; Tables 8, A8 and A9: patch 0207)
#
# The tables and figures of a paper on these estimates, made from the records of
# this repository. Nothing is estimated and nothing is downloaded: a clone and R
# are enough, and it takes seconds.
#
#   Rscript paper/exhibits.R [--out paper/exhibits] [--page paper/exhibits.md]
#                            [--redraw] [--no-figures]
#
# For every table: exhibits/tableN.tex (a LaTeX table with its caption and notes)
# and tableN.csv. For every figure: figureN.pdf, figureN.png and figureN.csv, the
# numbers that are drawn. All of them, with notes and sources, stand on one page,
# exhibits.md; exhibits/all.tex puts them into one LaTeX document.
#
# A figure whose numbers have not changed is left as it is, because the same
# drawing differs in its bytes from one computer to the next. --redraw draws all.
#
# Every number comes from a record (results/NAME.json, docs/results/NAME.md) or
# from another file named under the exhibit; docs/replication.md says how each of
# those is made. What other studies found is in R/tariff_study.R and
# R/price_studies.R, with table and page. An exhibit whose record is not there is
# left out and said so. tests/testthat/test-paper-0206.R makes the files again and
# compares.
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

# --- numbers as text ---------------------------------------------------------
MINUS <- "\u2212"; NONE <- "\u2013"
px_num <- function(x, d = 2L) { x <- as.numeric(x); o <- formatC(x, digits = d, format = "f", big.mark = ","); o <- sub("^-(0[.]?0*)$", "\\1", o); ifelse(is.finite(x), gsub("-", MINUS, o, fixed = TRUE), NONE) }
px_pct <- function(x, d = 1L) ifelse(is.finite(as.numeric(x)), paste0(px_num(100 * as.numeric(x), d), "%"), NONE)
px_int <- function(x) ifelse(is.finite(as.numeric(x)), formatC(round(as.numeric(x)), format = "d", big.mark = ","), NONE)
px_ci  <- function(x, lo, hi, d = 2L) sprintf("%s (%s to %s)", px_num(x, d), px_num(lo, d), px_num(hi, d))

# --- the same text for LaTeX ---------------------------------------------------
px_tex <- function(s) {
  s <- gsub("`([^`]+)`", "\u0001\\1\u0002", s)                               # `code`
  for (k in c("&", "%", "#", "_", "$")) s <- gsub(k, paste0("\\", k), s, fixed = TRUE)
  map <- c("\u03c3" = "$\\sigma$", "\u03b3" = "$\\gamma$", "\u03c9" = "$\\omega$", "\u03bb" = "$\\lambda$", "\u2212" = "$-$", "\u00d7" = "$\\times$", "\u0394" = "$\\Delta$",
           "\u2265" = "$\\geq$", "\u2264" = "$\\leq$", "\u2013" = "--", "\u2019" = "'", "\u201c" = "``", "\u201d" = "''", "\u0001" = "\\texttt{", "\u0002" = "}")
  for (k in names(map)) s <- gsub(k, map[[k]], s, fixed = TRUE)
  s
}

# --- where the numbers come from -----------------------------------------------
px_reader <- function(root) list(
  json  = function(name) { f <- file.path(root, "results", paste0(name, ".json")); if (file.exists(f)) jsonlite::fromJSON(f) else NULL },
  table = function(...) { f <- file.path(root, ...); if (file.exists(f)) data.table::fread(f, colClasses = list(character = intersect("good", names(data.table::fread(f, nrows = 0L))))) else NULL })
px_row <- function(x, ...) {                                                   # the one row of a record's table with these values
  k <- list(...); d <- as.data.table(x); for (col in names(k)) { v <- d[[col]]; d <- d[which(if (is.numeric(k[[col]])) abs(v - k[[col]]) < 1e-9 else v == k[[col]])] }
  if (nrow(d) != 1L) stop("paper/exhibits.R: ", nrow(d), " rows for ", paste(names(k), k, sep = " = ", collapse = ", ")); d
}

#' What R/price_studies.R has for Tables 7, 8 and A8. @param e the environment it was sourced into. @return slopes, discount, products, and the slopes over
#'   the shorter spans of Ganapati and Hottman's Table 12: of average prices, and at a given order size.
px_prices <- function(e) { g <- e$GANAPATI_HOTTMAN; g <- g[g$panel != e$GANAPATI_HOTTMAN_PANEL, ]; list(slopes = as.data.table(e$price_studies()), discount = e$price_studies_discount(), products = e$PRICE_STUDIES_PRODUCTS, periods = data.table(average = (g$price - 1) / g$quantity, given_size = (g$given_size - 1) / g$quantity)) }

HS_SECTIONS <- data.table(
  from = c(1L, 6L, 15L, 16L, 25L, 28L, 39L, 41L, 44L, 47L, 50L, 64L, 68L, 71L, 72L, 84L, 86L, 90L, 93L, 94L, 97L),
  section = c("Live animals and animal products", "Vegetable products", "Fats and oils", "Prepared food, drinks, tobacco", "Minerals and fuels", "Chemicals", "Plastics and rubber",
              "Leather and furs", "Wood", "Paper", "Textiles and clothing", "Footwear and headgear", "Stone, ceramics, glass", "Precious stones and metals", "Base metals",
              "Machinery and electronics", "Vehicles, aircraft, ships", "Instruments and clocks", "Arms", "Furniture, toys and other", "Art and antiques"))
GROUPS <- c(food = "Agriculture and food (HS 01\u201324)", minerals = "Minerals and fuels (25\u201327)", chemicals = "Chemicals and plastics (28\u201340)",
            light = "Leather, wood, paper, textiles, footwear (41\u201367)", metals = "Stone, glass, metals (68\u201383)", machinery = "Machinery, vehicles, instruments, other (84\u201397)")

# --- the exhibits --------------------------------------------------------------
#' @param r px_reader(). @param study R/tariff_study.R's table for the years asked. @param prices px_prices(). @return a list of exhibits in the order of
#'   the paper: id, kind (table or figure), title, notes, from (its sources) and head + body, or data + draw. A body row with only its first cell filled is
#'   a heading.
px_exhibits <- function(r, study, prices) {
  out <- list(); add <- function(...) out[[length(out) + 1L]] <<- list(...); missing <- character(0)
  need <- function(...) { n <- c(...); o <- lapply(n, r$json); bad <- n[vapply(o, is.null, NA)]; if (length(bad)) { missing <<- union(missing, bad); NULL } else stats::setNames(o, n) }
  h <- function(x, n) c(x, rep(NA_character_, n - 1L))                         # a heading inside a table
  rec <- function(...) sprintf("results/%s.json", c(...))
  R <- need("stage1_summary", "stage2b_summary", "elasticities_census_v0170", "product_summary_census", "price_response_census_v0161", "exporter_supply_census_v0161", "sigma_exporter_prices_census_v0170",
            "known_truth_release", "known_truth_flat_supply", "known_truth_sigma_level", "known_truth_price_response", "product_window_census", "sigma_product_census_0180", "stage2_reliability_v0160_cfg",
            "sigma_window_census_v0110", "sigma_update_sensitivity_census_0181", "sigma_order_census", "sigma_line_census_v0170", "known_truth_order_size")
  if (is.null(R)) stop("paper/exhibits.R: records missing: ", paste(missing, collapse = ", "))
  s1 <- R$stage1_summary; s2 <- R$stage2b_summary; el <- R$elasticities_census_v0170; ps <- R$product_summary_census$distribution
  pr <- R$price_response_census_v0161; xs <- R$exporter_supply_census_v0161; sx <- R$sigma_exporter_prices_census_v0170; PS <- copy(prices$slopes); setkey(PS, id)
  pv <- r$table("docs", "results", "release_preview_v0160.csv"); pv <- pv[, .(good, sigma = sigma_a, tariff = opt_tariff_a, trade)]

  # ---- Table 1 ----
  add(id = "1", kind = "table", title = "Sample and coverage", head = c("", "Number"), align = "p{11cm}r", from = rec("price_response_census_v0161", "stage1_summary", "stage2b_summary", "elasticities_census_v0170"),
      body = rbind(h("Trade data: CEPII BACI, HS 1992, release 202601", 2L),
                   c("Years", sprintf("%d\u2013%d", pr$years[1L], pr$years[2L])), c("Flows with a value and a quantity (importer \u00d7 exporter \u00d7 HS4 product \u00d7 year)", px_int(pr$rows)),
                   c("Importer \u00d7 exporter \u00d7 product combinations that ever trade", px_int(pr$flows)), c("Products (HS4 headings)", px_int(pr$goods)), c("Countries", px_int(pr$importers)),
                   h("First stage, by market (importer \u00d7 product)", 2L), c("Markets", px_int(s1$n_cells)), c("with a first estimate of \u03c3", px_int(s1$status_breakdown$ok)),
                   h("Main table, by importer \u00d7 exporter \u00d7 product", 2L), c("Combinations", px_int(el$n_rows)), c("Markets", px_int(el$markets)), c("Importers and exporters", sprintf("%s and %s", px_int(s2$n_importers), px_int(s2$n_exporters))),
                   c("Share of its imports of the product that they cover, median market", px_pct(el$market$covered_p50)), c("the same, market at the 5th percentile", px_pct(el$market$covered_p05)),
                   h("Supply side, by Soderbery's method", 2L), c("\u03b3 estimated from the combination's own trade", px_int(s2$sigma_robust$n_estimated)), c("their share of trade", px_pct(1 - s2$imputed$trade_share)),
                   c("\u03b3 set to the product's value, too few years", px_int(s2$imputed$n_rows)), c("\u03b3 among the 0.5% most extreme at either end, left out of all statistics", px_int(s2$n_trim_flagged))),
      notes = "A flow counts if BACI records both its value and its quantity, because a unit value needs both. HS6 lines are added up to the 1,240 four-digit headings. The first stage and the main table use changes from one year to the next, so a combination needs trade in consecutive years.")

  # ---- Table 2 ----
  five <- function(k, f) vapply(paste0(k, "_p", c(10, 25, 50, 75, 90)), function(j) f(el$rows[[j]]), ""); pcs <- function(x) if (x < 0.001) px_pct(x, 3L) else if (x < 0.01) px_pct(x, 2L) else px_pct(x)      # patch 0210: no gaps
  tw <- pv[order(tariff)]; tw <- tw$tariff[which(cumsum(tw$trade) >= sum(tw$trade) / 2)[1L]]
  add(id = "2", kind = "table", title = "What the method returns", head = c("", "One value per", "10%", "25%", "Median", "75%", "90%", "Median, weighted by trade"), align = "p{4.6cm}lrrrrrr",
      from = c(rec("product_summary_census", "elasticities_census_v0170", "stage2b_summary"), "docs/results/release_preview_v0160.csv"),
      body = rbind(h("Demand", 8L), c("Substitution elasticity \u03c3", "product", px_num(unlist(ps$sigma_median[c("p10", "p25", "p50", "p75", "p90")])), px_num(el$trade$substitution_p50)),
                   c("Demand elasticity an exporter faces", "combination", five("demand", px_num), px_num(el$trade$demand_p50)),
                   c("Its share of the market", "combination", five("share", pcs), px_pct(el$trade$share_p50)),
                   h("Supply", 8L), c("Inverse supply elasticity \u03b3", "combination", five("gamma", px_num), px_num(el$trade$gamma_p50)),
                   c("Supply elasticity 1/\u03b3", "combination", five("supply", px_num), px_num(el$trade$supply_p50)),
                   c("Optimal tariff, the product's median market", "product", px_pct(unlist(ps$opt_tariff_median[c("p10", "p25", "p50", "p75", "p90")]), 0L), px_pct(tw, 0L))),
      notes = c(sprintf("A combination is an importer, an exporter and a product. The demand elasticity an exporter faces is \u03c3 \u2212 (\u03c3 \u2212 1) \u00d7 its market share. \u03b3 is the percentage by which a price rises when 1%% more is bought, in quantity. Over the %s markets the median optimal tariff is %s.", px_int(s2$tariff_cells$cells), px_pct(s2$tariff_cells$median)),
                sprintf("Neither level is borne out: see Figure 2%s for supply, Figure 3 for \u03c3.", if (is.null(r$json("optimal_tariff_at_prices_v0170"))) "" else " and Table 7")))

  # ---- Figure 1 ----
  ten <- study(10L); m3 <- px_row(sx$levels, by = "around", net = FALSE, sample = "all", years = "all", lag = 3, slope = 0.028)
  add(id = "1", kind = "figure", title = "The substitution elasticities of the products, and the level that prices and tariffs show", w = 6.5, h = 3.2, data = pv[, .(good, sigma)], from = c("docs/results/release_preview_v0160.csv", rec("sigma_exporter_prices_census_v0170"), "R/tariff_study.R"),
      lines = data.table(what = c("BACI, exporters' price changes, over 3 years", "changes in tariffs, over 10 years", "published, average product"), at = c(m3$sigma, ten$est, m3$published)),
      notes = sprintf("Published \u03c3 of the %s products (one value each, lowest %s, highest %s). Lines: \u03c3 of the average product measured without the estimator, from what happens to an exporter's sales when all its other products get dearer (%s, 95%% interval %s to %s, over three years); from changes in tariffs ten years later (%s, %s to %s; Boehm, Levchenko and Pandalai-Nayar 2023); and as published, averaged on the rows of the first (%s).",
                      px_int(nrow(pv)), px_num(min(pv$sigma)), px_num(max(pv$sigma)), px_num(m3$sigma), px_num(m3$lo), px_num(m3$hi), px_num(ten$est), px_num(ten$lo), px_num(ten$hi), px_num(m3$published)))

  # ---- Table 3 ----
  sec <- HS_SECTIONS[findInterval(as.integer(substr(pv$good, 1L, 2L)), HS_SECTIONS$from), section]; qs <- function(x, p) stats::quantile(x, p, names = FALSE)
  b <- pv[, .(n = .N, lo = qs(sigma, 0.1), mid = stats::median(sigma), hi = qs(sigma, 0.9), share = sum(trade) / sum(pv$trade)), by = .(section = factor(sec, HS_SECTIONS$section))][order(section)]
  add(id = "3", kind = "table", title = "Substitution elasticities by section of the Harmonized System", head = c("Section", "Products", "10%", "Median \u03c3", "90%", "Share of trade"), align = "lrrrrr", from = "docs/results/release_preview_v0160.csv",
      body = rbind(b[, cbind(as.character(section), px_int(n), px_num(lo), px_num(mid), px_num(hi), px_pct(share))], c("All products", px_int(nrow(pv)), px_num(qs(pv$sigma, 0.1)), px_num(stats::median(pv$sigma)), px_num(qs(pv$sigma, 0.9)), px_pct(1))),
      notes = "\u03c3 as published. Compare products with it, not levels: Figure 4 shows what is borne out of the differences, Figure 3 what the level should be. Trade is the value over 1995\u20132024 in the panel the estimation uses.")

  # ---- Table 4 ----
  kt <- as.data.table(R$known_truth_release$runs)[arm == "release" & error == "baci"]; fl <- as.data.table(R$known_truth_flat_supply$runs); lv <- as.data.table(R$known_truth_sigma_level$released); a <- function(x, k) mean(x[[k]]); l <- function(k, v) mean(lv[kind == k][[v]])
  kinds <- c("low", "middle", "high"); five <- function(x1, x2, x3 = rep(NONE, 3L)) c(x1, x2, x3); g3 <- function(v) vapply(kinds, function(k) px_num(l(k, v)), "")
  add(id = "4", kind = "table", title = "What the estimator returns where the truth is known", align = "p{5.2cm}rrrrr", from = rec("known_truth_release", "known_truth_flat_supply", "known_truth_sigma_level"),
      head = c("", "Its assumptions hold", "Supply nearly flat", "Prices and sales move as on BACI: low \u03c3", "middle \u03c3", "high \u03c3"),
      body = rbind(h("Supply: the median product's \u03b3", 6L), c("True", five(px_num(a(kt, "gamma_true")), px_num(a(fl, "gamma_true"), 3L))), c("Returned over true", five(px_num(a(kt, "gamma") / a(kt, "gamma_true"), 1L), px_num(a(fl, "gamma") / a(fl, "gamma_true"), 1L))),
                   c("Returned optimal tariff over the true one", five(px_num(exp(a(kt, "products_tariff_level")), 1L), px_num(a(fl, "tariff") / a(fl, "tariff_true"), 1L))),
                   h("Demand: the median product's \u03c3", 6L), c("True", five(px_num(a(kt, "sigma_true")), px_num(a(fl, "sigma_true")), g3("true"))), c("Returned", five(px_num(a(kt, "sigma")), px_num(a(fl, "sigma")), g3("sigma"))),
                   c("Error in ln(\u03c3 \u2212 1), median product", five(px_num(a(kt, "products_sigma_error")), px_num(a(fl, "products_sigma_error")), g3("error"))),
                   h("Correlation with the truth", 6L), c("Products: \u03c3", five(px_num(a(kt, "products_sigma_r")), px_num(a(fl, "products_sigma_r")), g3("r"))), c("Products: \u03b3", five(px_num(a(kt, "products_gamma_r")), px_num(a(fl, "products_gamma_r")))),
                   c("Products: optimal tariff", five(px_num(a(kt, "products_tariff_r")), px_num(a(fl, "products_tariff_r")))), c("Importers within a product: \u03b3", five(px_num(a(kt, "within_good_gamma_r")), px_num(a(fl, "within_good_gamma_r")))),
                   c("Exporters within a market: \u03b3", five(px_num(a(kt, "within_r")), px_num(a(fl, "within_r")))), c("Panels", as.character(c(nrow(kt), nrow(fl), lv[, .N, by = kind][match(kinds, kind)]$N)))),
      notes = c("Simulated trade in BACI's layout, estimated with the settings of the release; means over the panels. First column: the estimator's assumptions hold and quantities carry one-off errors of the size BACI's show. Second: demand and cost shocks go together at 0.4, which the estimator rules out. Last three: prices and sales hardly go together, as on BACI.",
                "Correlations are of logarithms. The estimator does not tell flat supply from steep: it returns a steep curve for both. In the last three columns supply is nearly flat by design, and \u03b3 was not looked at."))

  # ---- Table 5 ----
  pw <- R$product_window_census$reproducibility; oe <- R$product_summary_census$odd_even; sp <- R$sigma_product_census_0180; rl <- as.data.table(R$stage2_reliability_v0160_cfg$split); sw <- R$sigma_window_census_v0110$early_vs_late; w <- function(z) px_ci(z$spearman, z$lo, z$hi)
  add(id = "5", kind = "table", title = "What comes back when the estimation is repeated on other years", head = c("Rank correlation between two estimates", "1995\u20132009 and 2010\u20132024", "Odd and even years"), align = "p{6cm}rr",
      from = rec("sigma_product_census_0180", "product_window_census", "product_summary_census", "stage2_reliability_v0160_cfg", "sigma_window_census_v0110"),
      body = rbind(h("Differences between products", 3L), c("\u03c3, the product's median market", w(sp$reproduce), NONE), c("\u03b3, the product's median combination", w(pw$gamma_median), w(oe$gamma_median)), c("Optimal tariff, the product's median market", w(pw$opt_tariff_median), w(oe$opt_tariff_median)),
                   h("Differences between the importers of a product", 3L), c("\u03c3 of the single market, first stage", px_num(sw$rho), NONE),
                   h("Differences between the exporters in a market", 3L), c("\u03b3, less the market's mean", px_num(rl[config == "v0160_period"]$rho_rank), px_num(rl[config == "v0160_cfg"]$rho_rank))),
      notes = c(sprintf("%d products drawn at random, each period estimated on its own from the first stage on; 95%% intervals with the products resampled. Odd and even years share the first two stages, and their moments reach into neighboring years, so the last column is an upper bound. \u03c3 comes from the stages they share, hence the dashes.", sp$reproduce$products),
                sprintf("Adding an importer's own \u03c3 to its product's lowers the error of predicting the other period by %s (%s to %s) in ln(\u03c3 \u2212 1); giving every product its own in place of one number for all lowers it by %s (%s to %s). So \u03c3 is published by product.",
                        px_num(sp$gain_cell$gain, 3L), px_num(sp$gain_cell$lo, 3L), px_num(sp$gain_cell$hi, 3L), px_num(sp$gain_product$gain, 3L), px_num(sp$gain_product$lo, 3L), px_num(sp$gain_product$hi, 3L))))

  # ---- Figure 2 ----
  P <- as.data.table(pr$pairs); at <- function(label, ...) { z <- px_row(P, ...); data.table(sample = label, z[, .(response, lo, hi, implied, n)]) }
  f2 <- rbind(at("over 1 year", sample = "all", years = "all", lag = 1), at("over 3 years", sample = "all", years = "all", lag = 3), at("over 5 years", sample = "all", years = "all", lag = 5),
              at("changes within 1995\u20132009", sample = "all", years = "early", lag = 3), at("changes within 2010\u20132024", sample = "all", years = "late", lag = 3), at("without years of a new HS edition", sample = "all", years = "no_new_hs", lag = 3),
              at("the 30 largest importers", sample = "largest", years = "all", lag = 3), at("the next 70 importers", sample = "middle", years = "all", lag = 3), at("the other importers", sample = "small", years = "all", lag = 3),
              at("flows above $1 million", sample = "large_flows", years = "all", lag = 3), at("exporters below 5% of the market", sample = "small_shares", years = "all", lag = 3), at("products traded by weight", sample = "by_weight", years = "all", lag = 3),
              at("by the growth of the whole market", sample = "market", years = "all", lag = 3), at("without importer \u00d7 year effects", sample = "no_importer_year", years = "all", lag = 3))
  f2[, panel := rep(c("All flows, by the length of the change", "Over 3 years, by sample"), c(3L, .N - 3L))]
  add(id = "2", kind = "figure", title = "How much an exporter's price rises when its sales in a market grow by 1%", w = 6.5, h = 4.3, data = f2, from = rec("price_response_census_v0161"),
      notes = c("Dots: the change in an exporter's unit value for 1% more sales in a market, both over the years given, with the growth of the other exporters' sales there as the instrument; exporter \u00d7 product \u00d7 year and importer \u00d7 year effects; 95% intervals. Diamonds: what the same regression would give if every price moved along the supply curve that Soderbery's method estimates for it.",
                sprintf("Sales are by value. A \u03b3 is for 1%% more in quantity; for 1%% more by value it makes \u03b3 / (1 + \u03b3), so that the median of %s in Table 2 is %s here. To agree with prices, every estimated \u03b3 would have to be multiplied by %s, and by %s at most (upper end of the interval over three years).", px_num(s2$gamma_median), px_num(s2$gamma_median / (1 + s2$gamma_median)), px_num(pr$factor$response, 3L), px_num(pr$factor$hi, 3L))))

  # ---- Table 6 ----
  S <- as.data.table(xs$slopes); one <- function(label, ...) { z <- px_row(S, ...); c(label, px_ci(z$response, z$lo, z$hi, 3L), px_int(z$n)) }; G <- as.data.table(xs$groups); gr <- function(k) { z <- px_row(G, sample = "all", group = k, years = "all"); c(GROUPS[[k]], px_ci(z$response, z$lo, z$hi, 3L), px_int(z$n)) }
  add(id = "6", kind = "table", title = "How much an exporter's price in one market rises when its sales to all markets grow by 1%", head = c("", "Price response, % (95% interval)", "Changes"), align = "p{8.2cm}rr", from = rec("exporter_supply_census_v0161"),
      body = rbind(h("All flows of $100 thousand or more", 3L), one("over 1 year", sample = "all", years = "all", lag = 1), one("over 3 years", sample = "all", years = "all", lag = 3), one("over 5 years", sample = "all", years = "all", lag = 5),
                   h("Over 3 years: other ways to measure it", 3L), one("against sellers from the same continent", sample = "continent", years = "all", lag = 3), one("by the growth of markets where it has less than 10%", sample = "below10", years = "all", lag = 3), one("by the growth of all else that its other markets import", sample = "imports", years = "all", lag = 3), one("flows of $1 million or more", sample = "large_flows", years = "all", lag = 3),
                   h("Over 3 years: by the exporter's share of world exports of the product", 3L), one("less than 1%", sample = "small", years = "all", lag = 3), one("1% to 10%", sample = "middle", years = "all", lag = 3), one("10% or more", sample = "large", years = "all", lag = 3),
                   h("Over 3 years: by group of products", 3L), t(vapply(names(GROUPS), gr, character(3L)))),
      notes = c("The exporter's price in one market against its sales of the product to all, by value, with the growth of its other markets as the instrument; importer \u00d7 product \u00d7 year and exporter \u00d7 year effects.",
                "This is what a very large buyer could do to an exporter's price. It is small, too, and a curve that all markets share is not there by the rule fixed beforehand (`docs/measurement_log.md`, (h))."))

  # ---- Figure 3 ----
  L <- as.data.table(sx$levels)[by == "around" & sample == "all" & years == "all" & abs(slope - 0.028) < 1e-9]; st <- study(c(1L, 3L, 5L, 7L, 10L))
  f3 <- rbind(L[, .(source = ifelse(net, "BACI, exporters' own trends taken out", "BACI, exporters' price changes"), years = lag, sigma, lo, hi)], st[, .(source = "changes in tariffs", years, sigma = est, lo, hi)], L[(!net), .(source = "published", years = lag, sigma = published, lo = NA_real_, hi = NA_real_)])[order(source, years)]
  add(id = "3", kind = "figure", title = "The substitution elasticity by the years since a price change", w = 6.5, h = 3.7, data = f3, from = c(rec("sigma_exporter_prices_census_v0170"), "R/tariff_study.R"),
      notes = c("\u03c3 of the average product with 95% intervals. BACI: how much less an exporter sells of a product when all its products from other HS chapters get dearer, with the supply response of Table 6 taken out. Tariffs: Boehm, Levchenko and Pandalai-Nayar (2023), Table 3; trade valued before the tariff, which is \u03c3 when supply is flat. Published: on the rows of the first.",
                "By a rule fixed beforehand BACI alone puts the published level too high over three years and leaves ten years open; the tariffs' number lies between BACI's two after ten years."))

  # ---- Figure 4 ----
  T3 <- as.data.table(sx$thirds)[by == "same" & !net & years == "all" & lag == 3 & abs(slope - 0.028) < 1e-9 & sample %in% c("low", "middle", "high")]; GG <- as.data.table(sx$groups)[by == "same" & !net & years == "all" & lag == 3 & abs(slope - 0.028) < 1e-9]
  f4 <- rbind(T3[match(c("high", "middle", "low"), sample), .(panel = "Thirds of the products by published \u03c3", what = c("the highest third", "the middle third", "the lowest third"), sigma, lo, hi, published)],
              GG[match(names(GROUPS), sample), .(panel = "Groups of products", what = unname(GROUPS), sigma, lo, hi, published)])
  gap <- px_row(sx$thirds, by = "same", net = FALSE, sample = "gap", years = "all", lag = 3, slope = 0.028); ga <- px_row(sx$thirds, by = "around", net = FALSE, sample = "gap", years = "all", lag = 3, slope = 0.028); own <- as.data.table(sx$products)[(!net)]
  add(id = "4", kind = "figure", title = "The order of products", w = 6.5, h = 3.7, data = f4, from = rec("sigma_exporter_prices_census_v0170"),
      notes = c(sprintf("\u03c3 over three years. Dots: measured from the price changes of all of an exporter's products over the same years, with 95%% intervals; diamonds: published, on the same rows. The highest third lies %s above the lowest, against %s as published; with price changes over a year more at either end, %s.", px_ci(gap$sigma, gap$lo, gap$hi), px_num(gap$published), px_ci(ga$sigma, ga$lo, ga$hi)),
                sprintf("Price changes over the same years carry one-off errors that pull all products toward 1 alike. They serve to compare products, and the level is that of Figure 3. Single products (%s of %s can be read) go with the published order at a rank correlation of %s.", px_int(own$products), px_int(own$of), px_ci(own$with_published, own$with_published_lo, own$with_published_hi))))

  # ---- Table 7 ----
  ot <- r$json("optimal_tariff_at_prices_v0170")
  all3 <- px_row(S, sample = "all", years = "all", lag = 3); tar <- function(b) b / (1 - b)      # one curve for all the exporter sells: the tariff is its gamma, b / (1 - b)
  if (is.null(ot)) missing <- c(missing, "optimal_tariff_at_prices_v0170") else { K <- as.data.table(ot$tariffs); ln <- function(w0, label) { z <- px_row(K, what = w0); c(label, px_num(z$factor, 3L), px_pct(c(z$p10, z$p50, z$p90), 1L), px_pct(z$above_5pct, 0L)) }
    add(id = "7", kind = "table", title = "The optimal tariff at the supply that prices show", head = c("", "Every \u03b3 times", "10%", "Median market", "90%", "Markets above 5%"), align = "p{5.6cm}rrrrr", from = rec("optimal_tariff_at_prices_v0170", "price_response_census_v0161", "exporter_supply_census_v0161"),
        body = rbind(ln("as_estimated", "As the method estimates it"), ln("upper", "At the most that prices allow"), ln("point", "At what prices show")),
        notes = c(sprintf("Soderbery's optimal tariff of each of %s markets (importer \u00d7 product), from the published \u03c3 and \u03b3 multiplied by the factor in the second column. The factors make the estimated curves agree with the price response of Figure 2 over three years: its point estimate and the upper end of its interval. A buyer that took all an exporter sells would face the response of Table 6, %s%% for 1%% (%s to %s), and have an optimal tariff of %s (%s to %s).",
                        px_int(ot$markets), px_num(all3$response, 3L), px_num(all3$lo, 3L), px_num(all3$hi, 3L), px_pct(tar(all3$response)), px_pct(tar(all3$lo)), px_pct(tar(all3$hi))),
                  sprintf("All of this is for average prices, as Soderbery's formula is. Where larger orders cost less a unit, what a buyer gains or loses follows from the price at a given order size (Ganapati and Hottman 2026), and BACI has no orders. With the %s that they find for US imports (Table 8), the same for every exporter, the formula gives %s (%s to %s).",
                          px_num(PS["ganapati_order", slope]), px_pct(PS["ganapati_order", slope], 0L), px_pct(PS["ganapati_order", lo], 0L), px_pct(PS["ganapati_order", hi], 0L)))) }

  # ---- Table 8 ----
  a3 <- px_row(P, sample = "all", years = "all", lag = 3); more <- function(b) b / (1 - b)          # for 1% more bought, where BACI's records have 1% more spent
  of <- function(k) { z <- PS[k]; c(z$short, z$what, if (is.na(z$slope)) sprintf("%s to %s", px_num(z$lo), px_num(z$hi)) else px_ci(z$slope, z$lo, z$hi)) }
  B <- as.data.table(pr$by_product); up <- mean(B$response > stats::qnorm(0.975) * B$se); down <- mean(B$response < -stats::qnorm(0.975) * B$se); half <- mean(B$response >= B$implied / 2); dc <- prices$discount; pe <- prices$periods; so <- prices$products$products
  steepest <- max(PS$slope, PS[is.na(slope)]$hi, na.rm = TRUE)
  add(id = "8", kind = "table", title = "How much prices rise when more is bought: this and other studies", head = c("Study", "What is compared", "Price change for 1% more bought, %"), align = "p{5.5cm}p{6.1cm}r", from = c(rec("price_response_census_v0161", "stage2b_summary"), "R/price_studies.R"),
      body = rbind(h("Average prices of a product from a country", 3L), c("This repository (Figure 2)", "an exporter's sales in one market and in its others, all importers, 1995\u20132024, over three years", px_ci(more(a3$response), more(a3$lo), more(a3$hi))),
                   of("amiti"), of("fajgelbaum"), of("khandelwal_2018"), of("khandelwal_2025"), of("ganapati"),
                   h("Single orders and suppliers, US imports", 3L), of("ganapati_order"), of("ganapati_discount"), of("alviarez"),
                   h("The method, on the data of the first line", 3L), c("As estimated (Table 2)", "the median combination's \u03b3", px_num(s2$gamma_median))),
      notes = c("Percent for 1% more in quantity, with 95% intervals; each number is a \u03b3. Studies of tariffs set the change of the price before duty against that of the quantity bought. Where a study prints the two apart, the number is their ratio, and the interval takes them as independent. `R/price_studies.R` has the table and page of each.",
                sprintf("In Ganapati and Hottman's data two slopes offset each other. At a given order size the price rises by %s; larger orders take off %s, which is %s times the %s of a change in quantity that goes through the size of orders. That makes %s, against %s measured on average prices. Over shorter spans, from a month to a year, average prices give %s to %s and a given order size %s to %s.",
                        px_num(PS["ganapati_order", slope], 3L), px_num(dc$taken_off, 3L), px_num(dc$discount, 3L), px_num(dc$part, 2L), px_num(PS["ganapati_order", slope] - dc$taken_off, 3L), px_num(PS["ganapati", slope], 3L), px_num(min(pe$average)), px_num(max(pe$average)), px_num(min(pe$given_size)), px_num(max(pe$given_size))),
                sprintf("BACI has neither orders nor firms, so the first line says nothing about what it costs a supplier to make more; Table A9 has what BACI rules out. The method sees no more than BACI does, and its median \u03b3 is %s times the steepest number of any study here.", px_num(s2$gamma_median / steepest, 1L)),
                sprintf("By product: Soderbery and Tobias (2026) sort US imports by how the price with the duty in it answered to the tariffs of 2018 and 2019, and find %s products where it rose by less than the duty, %s where it rose by as much and %s where it rose by more. Of the %s products that BACI can say something about, prices rise with sales for %s, fall for %s, and cannot be told from flat for the rest (Table A8).", px_int(so[["less"]]), px_int(so[["full"]]), px_int(so[["more"]]), px_int(nrow(B)), px_pct(up, 0L), px_pct(down, 0L))))

  # ---- Appendix: Table A1 ----
  A <- as.data.table(sx$levels)
  smp <- function(label, by, sample, years, lag, slope = 0.028) { k <- which(A$by == by & A$sample == sample & A$years == years & A$lag == lag & abs(A$slope - slope) < 1e-9); u <- A[k]; p <- u[(!net)]; n <- u[(net)]
    c(label, px_ci(p$sigma, p$lo, p$hi), if (nrow(n)) px_ci(n$sigma, n$lo, n$hi) else NONE, px_num(p$published)) }
  add(id = "A1", kind = "table", title = "The substitution elasticity measured on BACI, by sample", head = c("", "\u03c3 (95% interval)", "Exporters' own trends taken out", "Published"), align = "p{6.4cm}rrr", from = rec("sigma_exporter_prices_census_v0170"),
      body = rbind(h("Price changes over a year more at either end: for the level", 4L), smp("over 1 year", "around", "all", "all", 1), smp("over 3 years", "around", "all", "all", 3), smp("over 5 years", "around", "all", "all", 5), smp("over 10 years", "around", "all", "all", 10),
                   smp("over 3 years, within 1995\u20132009", "around", "all", "early", 3), smp("over 3 years, within 2010\u20132024", "around", "all", "late", 3), smp("over 3 years, without years of a new HS edition", "around", "all", "no_new_hs", 3),
                   smp("over 3 years, if supply did not slope at all", "around", "all", "all", 3, 0), smp("over 3 years, at the steepest supply BACI has shown", "around", "all", "all", 3, 0.135),
                   h("Price changes over the same years: for comparisons", 4L), smp("over 3 years", "same", "all", "all", 3), smp("flows of any size", "same", "every", "all", 3), smp("flows of $1 million or more", "same", "large", "all", 3),
                   smp("the 30 largest importers", "same", "largest", "all", 3), smp("the next 70 importers", "same", "middle", "all", 3), smp("the other importers", "same", "small", "all", 3)),
      notes = "How much less an exporter sells of a product when all its products from other HS chapters get dearer, plus 1. The supply response of Table 6 (0.028% for 1%) is taken out of its prices, except in the two rows that say otherwise. Published: the published \u03c3, averaged with the weights that the products have in the measure.")

  # ---- Table A2 ----
  kp <- as.data.table(R$known_truth_price_response$pairs)[sample == "all" & years == "all"]; rd <- as.data.table(R$known_truth_price_response$readings); nm <- c(flat = "Supply nearly flat", middling = "Supply of middling slope", steep = "Supply steep", shared = "One curve for all of an exporter's markets")
  add(id = "A2", kind = "table", title = "The check on supply where the truth is known", head = c("Simulated supply", "Over 1 year", "Over 3 years", "Over 5 years", "True, over 3 years", "Against a claim of 0.4"), align = "p{2.9cm}rrrrr", from = rec("known_truth_price_response"),
      body = t(vapply(names(nm), function(k) { z <- kp[kind == k][match(c(1, 3, 5), lag)]; c(nm[[k]], px_ci(z$response, z$lo, z$hi), px_num(z$true[2L]), tolower(rd[kind == k]$pairs)) }, character(6L))),
      notes = "The measure of Figure 2 on simulated trade (three panels of a kind read as one, 108 products): percent by which prices rise with 1% more sales in the exporter's market, by value. Demand and cost shocks go together at 0.4 in all of them. Last column: what the rule used on BACI says of a table that claims a price response of about 0.4, whatever the truth.")

  # ---- Table A3 ----
  V <- as.data.table(R$known_truth_sigma_level$levels)[sample == "all" & years == "all" & by == "around"]; sl0 <- as.data.table(R$known_truth_sigma_level$slopes); V <- V[abs(slope - sl0$slope[match(kind, sl0$kind)]) < 1e-6]
  add(id = "A3", kind = "table", title = "The check on the substitution elasticity where the truth is known", head = c("Simulated \u03c3, change over", "True", "Measured (95% interval)", "Exporters' own trends taken out"), align = "p{4.2cm}rrr", from = rec("known_truth_sigma_level"),
      body = do.call(rbind, lapply(kinds, function(k) rbind(h(c(low = "Low", middle = "Middle", high = "High")[[k]], 4L), t(vapply(c(1, 3, 5, 10), function(g) { p <- V[kind == k & lag == g & !net]; n <- V[kind == k & lag == g & (net)]; c(sprintf("%g year%s", g, if (g > 1) "s" else ""), px_num(p$published), px_ci(p$sigma, p$lo, p$hi), px_ci(n$sigma, n$lo, n$hi)) }, character(4L)))))),
      notes = "The measure of Figure 3 on simulated trade whose prices and sales go together as little as BACI's (four panels of a kind read as one, 144 products, 180 exporters). Where \u03c3 is high it comes out too high, not too low.")

  # ---- Table A4 ----
  C <- as.data.table(R$sigma_update_sensitivity_census_0181$trim_grid$curve); lab <- c("1.5" = "a factor of 4.5", "2" = "a factor of 7.4 (as published)", "3" = "a factor of 20", off = "none left out"); cap <- function(z) z$at_cap / z$cells
  add(id = "A4", kind = "table", title = "The substitution elasticity and the treatment of unit values", head = c("Yearly changes in a unit value left out: more than", "Median \u03c3", "Markets solved", "At the upper limit of 50", "Rank correlation with the published treatment"), align = "p{4.6cm}rrrr", from = rec("sigma_update_sensitivity_census_0181"),
      body = t(vapply(names(lab), function(k) { z <- C[threshold == k]; c(lab[[k]], px_num(z$median_sigma), px_int(z$ok), px_pct(cap(z), 0L), if (is.na(z$spearman)) "1" else px_num(z$spearman)) }, character(5L))),
      notes = "\u03c3 of each market solved again at the final \u03b3 with another rule for large yearly changes in unit values, on 25 products drawn at random. The published level comes from an earlier step of the estimation and is lower.")

  # ---- Table A5 ----
  t1 <- r$table("docs", "methodology", "liml_validation_tier1a.csv")
  add(id = "A5", kind = "table", title = "The first stage where the truth is known", head = c("True \u03c3, true \u03c9", "Runs with an estimate", "Median \u03c3", "95% intervals that hold the true \u03c3", "Median \u03c9", "95% intervals that hold the true \u03c9"), align = "lrrrrr", from = "docs/methodology/liml_validation_tier1a.csv",
      body = t1[, cbind(sprintf("%g, %g", sigma_true, omega_true), px_pct(success_rate, 0L), px_num(sigma_med), px_pct(sigma_cov, 0L), px_num(omega_med), px_pct(omega_cov, 0L))],
      notes = "Grant and Soderbery's (2024) heteroskedastic LIML, which starts the estimation, on simulated markets that keep its assumptions: one supply elasticity 1/\u03c9 for all exporters, 25 exporters, 30 years, 200 runs a row. This says that the code does what the method says, not that the method fits BACI.")

  # ---- Table A6 ----
  se <- r$table("docs", "methodology", "se_calibration_mc_summary.csv"); rg <- unique(se$regime); rn <- c("Equal variances, no shrinkage", "Unequal variances, no shrinkage", "Equal variances, shrinkage", "Unequal variances, shrinkage", "Unequal variances, shrinkage as strong as in the release"); cell <- function(g, f) px_num(se[regime == g & formula == f]$med_ratio)
  add(id = "A6", kind = "table", title = "Standard errors of the supply parameter where the truth is known", head = c("Simulated data", "Published formula", "Without the shrinkage", "White's sandwich", "Weight of the prior"), align = "p{6cm}rrrr", from = "docs/methodology/se_calibration_mc_summary.csv",
      body = t(vapply(seq_along(rg), function(i) c(rn[i], cell(rg[i], "pen_sandwich"), cell(rg[i], "unp_gn"), cell(rg[i], "sandwich"), px_num(se[regime == rg[i]]$shrink_wt_median[1L])), character(5L))),
      notes = "Median ratio of the estimated standard error of \u03b3 to the standard deviation of \u03b3 over 200 runs; 1 is right. The standard error counts sampling error alone. It does not count that \u03b3's level hangs on \u03c3 and on the prior (record of limitations, section 9).")

  # ---- Table A7 ----
  O <- R$sigma_order_census$orders; cl <- as.data.table(R$sigma_order_census$described$cls); e <- function(z) px_ci(z$est, z$lo, z$hi); lines <- as.data.table(R$sigma_line_census_v0170$gaps)[half == "both" & order == "lines"]
  add(id = "A7", kind = "table", title = "The order of products against outside measures", head = c("", "Products", "Published \u03c3"), align = "p{8cm}rr", from = rec("sigma_order_census", "sigma_exporter_prices_census_v0170", "sigma_line_census_v0170"),
      body = rbind(h("Rank correlation of \u03c3 (95% interval) with", 3L), c("the products' own \u03c3 from exporters' price changes", px_int(own$products), px_ci(own$with_published, own$with_published_lo, own$with_published_hi)), c("elasticities from tariffs, differences between countries (Fontagn\u00e9 et al. 2022)", px_int(O$cepii$products), e(O$cepii$new)),
                   c("the share of a product's lines traded on exchanges or by reference price (Rauch 1999)", px_int(O$rauch$products), e(O$rauch$new)), h("Median \u03c3 by Rauch's classes", 3L), cl[, cbind(paste0(toupper(substr(cls, 1L, 1L)), substring(cls, 2L)), px_int(n), px_num(new))]),
      notes = sprintf("The two outside measures go with each other at %s. Whether the HS6 lines of a heading differ in \u03c3 is not settled: the third of the lines that lie highest in their heading comes out %s above the lowest, and %s with the exporters' own trends taken out.", px_num(R$sigma_order_census$described$cepii_rauch), px_ci(lines[(!net)]$est, lines[(!net)]$lo, lines[(!net)]$hi), px_ci(lines[(net)]$est, lines[(net)]$lo, lines[(net)]$hi)))

  # ---- Table A8 ----
  G8 <- as.data.table(pr$together); to <- function(label, ...) { z <- px_row(G8, ...); c(label, px_ci(z$response, z$lo, z$hi, 3L), px_num(z$implied), px_int(z$n)) }; p3 <- px_row(pr$products, lag = 3); f8 <- copy(f2); f8[4:.N, sample := paste0("over 3 years, ", sub("^changes ", "", sample))]
  add(id = "A8", kind = "table", title = "The price response by sample and by product", head = c("", "Price response, % (95% interval)", "If prices moved as estimated", "Changes"), align = "p{7cm}rrr", from = rec("price_response_census_v0161"),
      body = rbind(h("(a) An exporter's price in a market against its sales there", 4L), f8[, cbind(sample, px_ci(response, lo, hi, 3L), px_num(implied), px_int(n))],
                   h("(b) An exporter's average price against its sales to all markets", 4L), to("over 1 year", sample = "all", years = "all", lag = 1), to("over 3 years", sample = "all", years = "all", lag = 3), to("over 5 years", sample = "all", years = "all", lag = 5), to("over 3 years, within 1995\u20132009", sample = "all", years = "early", lag = 3), to("over 3 years, within 2010\u20132024", sample = "all", years = "late", lag = 3),
                   to("over 3 years, exporters below 20% of their markets", sample = "below20", years = "all", lag = 3), to("over 3 years, against exporters of the same region", sample = "region", years = "all", lag = 3)),
      notes = c(sprintf("Percent by which prices rise with 1%% more sales, by value. (a) is Figure 2. For (b) exporters are compared with those that sell in other markets, all below 10%% of their markets unless said otherwise. By the rules fixed beforehand (a) finds the method's level %s, and (b) is %s: too much for flat supply, too little for a common curve. Most of (b) is not a supply curve, since the direct measure of one in Table 6 reads %s. What it is has not been measured; one candidate is the mix of HS6 lines.", tolower(pr$reading$pairs), tolower(pr$reading$together), px_num(all3$response, 3L)),
                sprintf("Single products, (a) over 3 years: of the %s that can be read (of %s), %s rise by more than can be told from zero, %s fall, and %s cannot be told from flat. The median is %s, the mean %s (standard error %s), the standard deviation of the true slopes %s, and the order comes back in the other half of the years at %s. For %s the price response reaches half of what the method implies.",
                        px_int(p3$products), px_int(p3$of), px_pct(up), px_pct(down), px_pct(1 - up - down), px_num(p3$median, 3L), px_num(p3$mean, 3L), px_num(p3$mean_se, 3L), px_num(p3$sd), px_num(p3$halves), px_pct(half))))

  # ---- Table A9 ----
  OS <- R$known_truth_order_size; K9 <- as.data.table(OS$readings); B9 <- as.data.table(OS$baci); J9 <- as.data.table(OS$reading); ci9 <- function(d, m) { z <- px_row(d, measure = m, lag = 3); px_ci(z$response, z$lo, z$hi) }; n9 <- c(flat = "Costs flat, no discount", discount = "Costs flat, larger orders cheaper", discount_shared = "Costs rise with sales to all markets, larger orders cheaper", discount_own = "Costs rise with sales in the one market, larger orders cheaper")
  add(id = "A9", kind = "table", title = "What BACI would show if larger orders were cheaper", head = c("Simulated supply", "Against sales in the market", "The same, in truth", "Against sales to all markets", "On BACI"), align = "p{5cm}rrrr", from = rec("known_truth_order_size", "price_response_census_v0161", "exporter_supply_census_v0161"),
      body = rbind(t(vapply(names(n9), function(k) c(n9[[k]], ci9(K9[kind == k], "own"), px_num(px_row(K9, kind = k, measure = "own", lag = 3)$true), ci9(K9[kind == k], "all"), if (J9[kind == k]$ruled_out) "ruled out" else "not ruled out"), character(5L))), c("BACI", ci9(B9, "own"), NONE, ci9(B9, "all"), NONE)),
      notes = sprintf("The measures of Figure 2 and of Table 6 over 3 years, on simulated trade (three panels of a kind read as one, 108 products): percent by which prices rise with 1%% more sales, by value. Larger orders: a unit costs %s%% less when a market buys 1%% more, as in Table 8. Costs that rise: by %s%% for 1%% more. The truth of the last measure is 0 unless costs rise with sales to all markets. A kind is ruled out if one of the two intervals lies further from BACI's than the measure has erred where the truth is known (%s and %s).", px_num(OS$meta$discount$used), px_num(OS$meta$kinds$discount_own$gamma_level), px_num(OS$meta$allowance$own), px_num(OS$meta$allowance$all)))

  attr(out, "missing") <- missing; out
}

# --- the figures -----------------------------------------------------------------
# One color per source throughout: BACI's prices blue, the published estimates orange, tariffs green.
PX_COL <- c(baci = "#257de0", published = "#f47230", tariffs = "#00a383", ink = "#191919", soft = "#666666", grid = "#e6e6e6")
px_theme <- function() ggplot2::theme_minimal(base_size = 9) + ggplot2::theme(text = ggplot2::element_text(colour = PX_COL[["ink"]]), axis.text = ggplot2::element_text(colour = PX_COL[["soft"]]), axis.title = ggplot2::element_text(colour = PX_COL[["soft"]]),
  panel.grid.minor = ggplot2::element_blank(), panel.grid.major = ggplot2::element_line(colour = PX_COL[["grid"]], linewidth = 0.3), strip.text = ggplot2::element_text(hjust = 0, face = "bold", colour = PX_COL[["ink"]]),
  legend.position = "top", legend.justification = "left", legend.title = ggplot2::element_blank(), legend.margin = ggplot2::margin(0, 0, 0, 0), plot.margin = ggplot2::margin(4, 8, 4, 4), plot.background = ggplot2::element_rect(fill = "white", colour = NA))

px_draw <- function(x) {
  aes <- ggplot2::aes; g <- ggplot2::ggplot; .data <- ggplot2::.data; d <- data.table::copy(x$data)
  if (x$id == "1") {
    l <- x$lines; col <- unname(PX_COL[c("baci", "tariffs", "published")]); br <- seq(1.5, 8.5, 0.125); top <- max(graphics::hist(d$sigma, br, plot = FALSE)$counts); l[, `:=`(y = top * 1.12, hj = c(1, 0, 0), dx = c(-0.06, 0.06, 0.06), lab = c("BACI's prices,\nover 3 years", "tariffs, over\n10 years", "published,\naverage product"))]
    return(g(d, aes(.data$sigma)) + ggplot2::geom_histogram(breaks = br, fill = PX_COL[["published"]], alpha = 0.35, colour = "white", linewidth = 0.3) + ggplot2::geom_vline(xintercept = l$at, colour = col, linewidth = 0.8) +
      ggplot2::geom_text(data = l, aes(.data$at + .data$dx, .data$y, label = sprintf("%s: %.1f", .data$lab, .data$at), hjust = .data$hj), size = 2.7, lineheight = 0.95, vjust = 1, colour = PX_COL[["ink"]]) +
      ggplot2::scale_x_continuous(breaks = 1:8, limits = c(0.6, 8.5), expand = c(0, 0)) + ggplot2::scale_y_continuous(limits = c(0, top * 1.14), expand = c(0, 0)) + ggplot2::labs(x = "\u03c3", y = "products") + px_theme() + ggplot2::theme(panel.grid.major.x = ggplot2::element_blank()))
  }
  two <- function(d, what, value, claim, xlab, lim, labels) {
    d <- data.table::data.table(.y = factor(d[[what]], rev(unique(d[[what]]))), .x = d[[value]], .lo = d$lo, .hi = d$hi, .c = d[[claim]], panel = factor(d$panel, unique(d$panel)))
    z <- rbind(d[, .(.y, panel, v = .x, what = labels[1L])], d[, .(.y, panel, v = .c, what = labels[2L])]); z[, what := factor(what, labels)]
    g(d, aes(y = .data$.y)) + ggplot2::geom_segment(aes(x = .data$.lo, xend = .data$.hi, yend = .data$.y), colour = PX_COL[["baci"]], linewidth = 0.6) + ggplot2::geom_point(data = z, aes(x = .data$v, colour = .data$what, shape = .data$what), size = 2.1) +
      ggplot2::facet_grid(panel ~ ., scales = "free_y", space = "free_y", switch = NULL) + ggplot2::scale_colour_manual(values = stats::setNames(unname(PX_COL[c("baci", "published")]), labels)) + ggplot2::scale_shape_manual(values = stats::setNames(c(16, 18), labels)) +
      ggplot2::scale_x_continuous(limits = lim) + ggplot2::labs(x = xlab, y = NULL) + px_theme() + ggplot2::theme(panel.grid.major.y = ggplot2::element_blank(), strip.text.y = ggplot2::element_blank(), panel.spacing = grid::unit(8, "pt"))
  }
  if (x$id == "2") return(two(d, "sample", "response", "implied", "price response to 1% more sales, %", c(-0.05, 0.45), c("measured", "implied by the estimated supply curves")) + ggplot2::geom_vline(xintercept = 0, colour = PX_COL[["soft"]], linewidth = 0.3))
  if (x$id == "4") return(two(d, "what", "sigma", "published", "\u03c3, over three years", c(0.3, 4.6), c("measured", "published")) + ggplot2::geom_vline(xintercept = 1, colour = PX_COL[["soft"]], linewidth = 0.3))
  lev <- c("published", "BACI, exporters' price changes", "BACI, exporters' own trends taken out", "changes in tariffs"); d[, source := factor(source, lev)]; d[, at := years + c(0, -0.12, 0.12, 0.3)[as.integer(source)] * (source != "published")]; d[source == "changes in tariffs", at := years]
  d[source == lev[2L], at := years - 0.16]; d[source == lev[3L], at := years + 0.16]
  end <- d[, .SD[which.max(years)], by = source]; end[, y := sigma]; end[source == lev[2L], y := sigma + 0.10]; end[source == lev[3L], y := sigma - 0.22]; end[source == lev[4L], y := sigma + 0.14]
  lb <- c("published", "BACI,\nexporters'\nprice changes", "BACI, their\nown trends\ntaken out", "changes in\ntariffs"); end[, lab := lb[as.integer(source)]]
  g(d, aes(.data$at, .data$sigma, colour = .data$source)) + ggplot2::geom_line(aes(linetype = .data$source), linewidth = 0.7) + ggplot2::geom_linerange(aes(ymin = .data$lo, ymax = .data$hi), data = d[is.finite(lo)], linewidth = 0.6) +
    ggplot2::geom_point(aes(shape = .data$source), data = d[source != "published"], size = 2.2, fill = "white") + ggplot2::geom_text(data = end, aes(x = 10.45, y = .data$y, label = .data$lab), hjust = 0, size = 2.7, lineheight = 0.95, colour = PX_COL[["ink"]]) +
    ggplot2::scale_colour_manual(values = stats::setNames(unname(PX_COL[c("published", "baci", "baci", "tariffs")]), lev), guide = "none") + ggplot2::scale_linetype_manual(values = stats::setNames(c("solid", "solid", "22", "solid"), lev), guide = "none") + ggplot2::scale_shape_manual(values = stats::setNames(c(NA, 16, 21, 17), lev), guide = "none") +
    ggplot2::scale_x_continuous(breaks = c(1, 3, 5, 7, 10), limits = c(0.6, 12.2), expand = c(0, 0)) + ggplot2::scale_y_continuous(breaks = 0:4, limits = c(0, 4.5), expand = c(0, 0)) + ggplot2::labs(x = "years since the price change", y = "\u03c3 of the average product") + px_theme() + ggplot2::theme(panel.grid.major.x = ggplot2::element_blank())
}

# --- writing them out --------------------------------------------------------------
px_write <- function(x, file) { con <- base::file(file, "wb"); on.exit(close(con)); writeLines(enc2utf8(x), con, sep = "\n", useBytes = TRUE) }
px_csv <- function(d) { f <- tempfile(fileext = ".csv"); on.exit(unlink(f)); data.table::fwrite(d, f, eol = "\n", na = ""); readLines(f, encoding = "UTF-8") }
px_name <- function(x) paste0(x$kind, x$id)
px_label <- function(x) sprintf("%s %s", if (x$kind == "table") "Table" else "Figure", x$id)
px_right <- function(x) strsplit(gsub("[{][^}]*[}]", "", x$align), "")[[1L]] == "r"            # the columns of numbers

px_table_tex <- function(x) {
  b <- x$body; row <- function(v) if (all(is.na(v[-1L]))) sprintf("\\multicolumn{%d}{l}{\\emph{%s}} \\\\", length(v), px_tex(v[1L])) else paste0(paste(px_tex(ifelse(is.na(v), "", v)), collapse = " & "), " \\\\")
  head <- px_tex(x$head); head <- ifelse(nchar(x$head) > 12L & px_right(x), sprintf("\\shortstack[r]{%s}", vapply(x$head, function(s) paste(px_tex(strwrap(s, 16L)), collapse = "\\\\"), "")), head)
  c(sprintf("%% %s: made by paper/exhibits.R from %s. Do not edit.", px_label(x), paste(x$from, collapse = ", ")), "\\begin{table}[htbp]", "\\centering", sprintf("\\caption{%s}", px_tex(x$title)), sprintf("\\label{tab:%s}", x$id), "\\footnotesize", sprintf("\\begin{tabular}{%s}", x$align), "\\toprule",
    paste0(paste(head, collapse = " & "), " \\\\"), "\\midrule", apply(b, 1L, row), "\\bottomrule", "\\end{tabular}", "\\par\\smallskip", sprintf("\\begin{minipage}{\\linewidth}\\footnotesize \\emph{Notes:} %s\\end{minipage}", paste(px_tex(x$notes), collapse = " ")), "\\end{table}")
}
px_figure_tex <- function(x) c(sprintf("%% %s: made by paper/exhibits.R from %s. Do not edit.", px_label(x), paste(x$from, collapse = ", ")), "\\begin{figure}[htbp]", "\\centering", sprintf("\\caption{%s}", px_tex(x$title)), sprintf("\\label{fig:%s}", x$id),
  sprintf("\\includegraphics[width=\\linewidth]{figure%s.pdf}", x$id), "\\par\\smallskip", sprintf("\\begin{minipage}{\\linewidth}\\footnotesize \\emph{Notes:} %s\\end{minipage}", paste(px_tex(x$notes), collapse = " ")), "\\end{figure}")

px_page <- function(ex, dir) {
  md <- function(s) gsub("|", "\\|", s, fixed = TRUE)
  one <- function(x) c(sprintf("## %s. %s", px_label(x), x$title), "", if (x$kind == "figure") sprintf("![%s](%s/figure%s.png)", x$title, dir, x$id) else {
    b <- x$body; c(paste0("| ", paste(md(x$head), collapse = " | "), " |"), paste0("|", paste(ifelse(px_right(x), "---:", "---"), collapse = "|"), "|"), apply(b, 1L, function(v) paste0("| ", paste(if (all(is.na(v[-1L]))) c(sprintf("*%s*", md(v[1L])), rep("", length(v) - 1L)) else md(ifelse(is.na(v), "", v)), collapse = " | "), " |"))) },
    "", paste("*Notes.*", paste(x$notes, collapse = " ")), "", sprintf("*Files:* %s. *Numbers from:* %s.", paste(sprintf("[`%s`](%s/%s)", f <- paste0(px_name(x), if (x$kind == "table") c(".tex", ".csv") else c(".pdf", ".tex", ".csv")), dir, f), collapse = ", "), paste(sprintf("[`%s`](../%s)", x$from, x$from), collapse = ", ")), "")
  c("# Tables and figures", "", "<!-- GENERATED by paper/exhibits.R from the records of this repository. Do not edit. -->", "",
    "Made by `Rscript paper/exhibits.R` from the records of this repository; nothing is estimated for them. What each one supports, and what it does not, is in the [paper's guide](README.md). Every record is made again as [`docs/replication.md`](../docs/replication.md) says. LaTeX: each table and figure has a `.tex` file of its own, and [`all.tex`](exhibits/all.tex) puts them into one document (packages `booktabs` and `graphicx`).", "",
    unlist(lapply(ex, one)))
}

px_all_tex <- function(ex) c("% All tables and figures in one document: pdflatex all.tex (made by paper/exhibits.R)", "\\documentclass[11pt]{article}", "\\usepackage[margin=2.2cm]{geometry}", "\\usepackage[T1]{fontenc}", "\\usepackage{booktabs,graphicx,array}", "\\begin{document}",
  unlist(lapply(seq_along(ex), function(i) c(if (startsWith(ex[[i]]$id, "A") && (i == 1L || !startsWith(ex[[i - 1L]]$id, "A"))) "\\setcounter{table}{0}\\renewcommand{\\thetable}{A\\arabic{table}}", sprintf("\\input{%s}", px_name(ex[[i]])), "\\clearpage"))), "\\end{document}")

#' Makes all files. @param out the folder. @param page the page (NULL: none). @param figures draw them. @param redraw also those whose numbers have not changed.
#' @return the exhibits, invisibly.
px_make <- function(root, out, page, figures = TRUE, redraw = FALSE, say = message) {
  e <- new.env(); for (f in c("tariff_study.R", "price_studies.R")) sys.source(file.path(root, "R", f), envir = e); ex <- px_exhibits(px_reader(root), function(y) data.table::as.data.table(e$tariff_study_at(y)), px_prices(e)); dir.create(out, recursive = TRUE, showWarnings = FALSE)
  for (x in ex) { f <- file.path(out, px_name(x))
    if (x$kind == "table") { b <- as.data.frame(x$body, stringsAsFactors = FALSE); b[is.na(b)] <- ""; names(b) <- ifelse(nzchar(x$head), x$head, "item"); px_write(px_csv(b), paste0(f, ".csv")); px_write(px_table_tex(x), paste0(f, ".tex")); next }
    new <- px_csv(x$data); old <- if (file.exists(paste0(f, ".csv"))) sub("\r$", "", readLines(paste0(f, ".csv"), encoding = "UTF-8", warn = FALSE)) else character(0); same <- identical(new, old) && all(file.exists(paste0(f, c(".pdf", ".png"))))
    px_write(px_figure_tex(x), paste0(f, ".tex")); if (!figures) next
    if (same && !redraw) { say(px_label(x), ": the same numbers, the drawing is kept"); next }
    if (!requireNamespace("ggplot2", quietly = TRUE)) stop("the figures need the package ggplot2"); p <- px_draw(x); cairo <- isTRUE(capabilities("cairo"))
    ggplot2::ggsave(paste0(f, ".pdf"), p, width = x$w, height = x$h, device = if (cairo) grDevices::cairo_pdf else "pdf"); if (cairo) ggplot2::ggsave(paste0(f, ".png"), p, width = x$w, height = x$h, dpi = 200, type = "cairo") else ggplot2::ggsave(paste0(f, ".png"), p, width = x$w, height = x$h, dpi = 200)
    px_write(new, paste0(f, ".csv")); say(px_label(x), ": drawn") }
  px_write(px_all_tex(ex), file.path(out, "all.tex")); if (!is.null(page)) px_write(px_page(ex, basename(out)), page)
  if (length(m <- attr(ex, "missing"))) say("left out, because the record is not there: ", paste(m, collapse = ", "))
  say(sprintf("%d tables and %d figures in %s", sum(vapply(ex, `[[`, "", "kind") == "table"), sum(vapply(ex, `[[`, "", "kind") == "figure"), out)); invisible(ex)
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  if (length(bad <- setdiff(grep("^--", args, value = TRUE), c("--out", "--page", "--redraw", "--no-figures")))) stop("unknown: ", paste(bad, collapse = " "), "\nusage: Rscript paper/exhibits.R [--out DIR] [--page FILE] [--redraw] [--no-figures]", call. = FALSE)
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1L])), ".."), winslash = "/")
  px_make(root, get_arg("--out", file.path(root, "paper", "exhibits")), get_arg("--page", file.path(root, "paper", "exhibits.md")), figures = !"--no-figures" %in% args, redraw = "--redraw" %in% args)
}
