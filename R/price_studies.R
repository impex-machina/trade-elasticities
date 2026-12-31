#' R/price_studies.R  (patch 0207)
#'
#' How much a foreign price rises when 1% more is bought: other studies' numbers, each
#' with its table and page, and what follows from them by a division or a product.
#' paper/exhibits.R makes Table 8 of them, validation/known_truth_order_size.R takes the
#' size of the discount on larger orders from here, and scripts/build_readme.R quotes
#' them. No estimate uses them.
#'
#' Two kinds of number. `slope` is a slope as the study prints it. `price` and `quantity`
#' are responses to a tariff as printed, in logs for 1 in ln(1 + tariff): of the price
#' before duty and of the quantity bought; the slope is their ratio. The interval of a
#' ratio takes the two estimates as independent, since no study prints their covariance.
#' `lo`, `hi`: a range over specifications, where the study gives no standard error.
#'
#' Read from the papers' own pages on 2026-12-30.

#' Ganapati and Hottman (2026), Table 12 (p. 39): what US tariffs of 2018 and 2019 did to imports by origin and HS10 line, at five ways to cut time.
#' price: the average price with the duty in it (column 1); given_size: the same at a given order size (column 3, their IV estimate of the discount);
#' quantity (6), size of an order (7), number of orders (8). size and number add up to quantity.
GANAPATI_HOTTMAN <- data.frame(
  panel = c("A", "B", "C", "D", "E"), time = c("monthly, 2018", "monthly, 2017 to 2019", "quarterly, 2017 to 2019", "yearly, 2017 to 2019", "two years, 2017 to 2019"),
  price = c(1.047, 1.038, 1.069, 1.178, 1.093), price_se = c(0.0546, 0.0302, 0.0362, 0.0578, 0.0654), given_size = c(0.604, 0.537, 0.568, 0.645, 0.602), given_size_se = c(0.0447, 0.0238, 0.0299, 0.0522, 0.0591),
  quantity = c(-1.914, -2.517, -2.739, -3.210, -3.283), quantity_se = c(0.0897, 0.0526, 0.0639, 0.104, 0.118), size = c(-1.551, -1.697, -1.751, -1.886, -1.737), number = c(-0.362, -0.820, -0.988, -1.324, -1.546))
GANAPATI_HOTTMAN_PANEL <- "E"                                                # two years: the nearest to the 3 years of analysis/price_response_census.R

PRICE_STUDIES <- local({
  g <- GANAPATI_HOTTMAN[GANAPATI_HOTTMAN$panel == GANAPATI_HOTTMAN_PANEL, ]
  list(
    amiti = list(cite = "AmitiReddingWeinstein2019", short = "Amiti, Redding and Weinstein (2019)", where = "Table 1, columns 1 and 2 (p. 197)", what = "US tariffs of 2018, twelve months", price = -0.012, price_se = 0.023, quantity = -1.310, quantity_se = 0.090),
    fajgelbaum = list(cite = "FajgelbaumEtAl2020", short = "Fajgelbaum et al. (2020)", where = "Table IV, column 5 (p. 26; the third digit on p. 27)", what = "US tariffs of 2018, monthly", slope = -0.002, slope_se = 0.05),
    khandelwal_2018 = list(cite = "FajgelbaumKhandelwal2026", short = "Fajgelbaum and Khandelwal (2026)", where = "Table 5, panel C (p. 28 of the conference draft)", what = "US tariffs of 2018 and 2019, quarterly", slope = 0.11, slope_se = 0.06),
    khandelwal_2025 = list(cite = "FajgelbaumKhandelwal2026", short = "Fajgelbaum and Khandelwal (2026)", where = "Table 5, panel A, column 3 (p. 28 of the conference draft)", what = "US tariffs of 2025, quarterly", slope = 0.06, slope_se = 0.05),
    ganapati = list(cite = "GanapatiHottman2026", short = "Ganapati and Hottman (2026)", where = "Table 12, panel E, columns 1 and 6 (p. 39)", what = "US tariffs of 2018 and 2019, two years", price = g$price - 1, price_se = g$price_se, quantity = g$quantity, quantity_se = g$quantity_se),
    ganapati_order = list(cite = "GanapatiHottman2026", short = "Ganapati and Hottman (2026)", where = "Table 12, panel E, columns 3 and 6 (p. 39)", what = "price at a given order size, the same tariffs", price = g$given_size - 1, price_se = g$given_size_se, quantity = g$quantity, quantity_se = g$quantity_se),
    ganapati_discount = list(cite = "GanapatiHottman2026", short = "Ganapati and Hottman (2026)", where = "Table 3, column 2 (p. 16)", what = "larger orders, same buyer, seller and month", slope = -0.284, slope_se = 0.00151),
    alviarez = list(cite = "AlviarezEtAl2026", short = "Alviarez et al. (2026)", where = "p. 29 of the version of December 8, 2026", what = "a supplier's cost, for its average US buyer", lo = 0.24, hi = 0.35))
})

#' Where the README links to a study.
PRICE_STUDIES_URL <- c(ganapati = "https://www2.census.gov/library/working-papers/2026/adrm/ces/CES-WP-26-17.pdf")

#' Soderbery and Tobias's products by how they pass a tariff on to the price with the duty in it: less than in full, in full, by more. From the slides of
#' December 10, 2025, slide 25 (PDF page), of the paper that references.bib has as SoderberyTobias2026. mean: over all products.
PRICE_STUDIES_PRODUCTS <- list(cite = "SoderberyTobias2026", url = "https://iatrc.aaec.vt.edu/wp-content/uploads/2026/05/Anson-Soderberry-PassHetero.pdf", products = c(less = 494L, full = 832L, more = 621L), mean = 1.068)

#' The slopes, percent by which the price rises for 1% more bought, with 95% intervals.
#' @return data.frame: id, cite, short, where, what, slope, lo, hi, how: "ratio" (worked out here), "printed" or "range" (slope is missing).
price_studies <- function(s = PRICE_STUDIES) {
  z <- stats::qnorm(0.975); one <- function(id) {
    x <- s[[id]]; how <- if (!is.null(x$price)) "ratio" else if (!is.null(x$slope)) "printed" else "range"
    b <- switch(how, ratio = x$price / x$quantity, printed = x$slope, range = NA_real_); se <- switch(how, ratio = sqrt((x$price_se / x$quantity)^2 + (x$price * x$quantity_se / x$quantity^2)^2), printed = x$slope_se, range = NA_real_)
    data.frame(id = id, cite = x$cite, short = x$short, where = x$where, what = x$what, slope = b, lo = if (how == "range") x$lo else b - z * se, hi = if (how == "range") x$hi else b + z * se, how = how)
  }
  do.call(rbind, lapply(names(s), one))
}

#' What larger orders take off an average price for 1% more bought: the discount for an order 1% larger times the part of a change in quantity that goes
#' through the size of orders. @return discount, part and their product, as positive numbers.
price_studies_discount <- function(s = PRICE_STUDIES, panels = GANAPATI_HOTTMAN, panel = GANAPATI_HOTTMAN_PANEL) {
  g <- panels[panels$panel == panel, ]; part <- g$size / g$quantity; list(discount = -s$ganapati_discount$slope, part = part, taken_off = -s$ganapati_discount$slope * part)
}
