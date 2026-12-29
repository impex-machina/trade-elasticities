# ===========================================================================
# R/exporter_supply.R  (patch 0194)
#
# The supply side when an exporter has one supply curve for a product, in what it
# sells of it to all markets together, in place of one per pair:
#
#   p_V = exp(eta_V) X_V^h,   X_V = sum over importers of x_IV.
#
# h is the inverse elasticity of that curve: by how many percent V's price rises,
# in all of its markets alike, when it sells 1% more in all. Demand is the
# model's (Soderbery 2018, Eqs. (1) and (2)): one elasticity of substitution
# sigma between the exporters of a product, and a given spending per market.
#
# Nothing on the supply side is then estimated for a pair. What an importer
# faces follows from h, sigma and trade shares:
#
#   exs_faced()   the inverse supply elasticity importer I faces from exporter V,
#                 the other exporters' prices given;
#   exs_tariff()  I's optimal tariff on the product, one rate for all exporters,
#                 with everything that it sets off: V's price falls in all its
#                 markets, the others buy more of it, and that presses on the
#                 prices of their other suppliers;
#   exs_table()   both for a table of trade flows, product by product.
#
# Derivations: docs/methodology/stage2_country.md, "One supply curve per
# exporter". Nothing in the pipeline calls this: on BACI such a curve is nearly flat
# (docs/results/exporter_supply_census_v0161.md, patch 0195), and the way is closed.
# ===========================================================================

# shares of a trade matrix (importers x exporters): s, the importer's in what the exporter sells; w, the exporter's in what the importer buys
.exs_shares <- function(V) {
  if (!is.matrix(V) || !is.numeric(V) || anyNA(V) || any(V < 0)) stop("exs: a matrix of trade values, importers in rows and exporters in columns, none missing or negative")
  r <- rowSums(V); k <- colSums(V); if (any(r <= 0) || any(k <= 0)) stop("exs: an importer or exporter without trade in the product")
  list(s = sweep(V, 2L, k, "/"), w = V / r)
}
.exs_par <- function(x, n, what) { if (!(length(x) %in% c(1L, n)) || anyNA(x) || !is.numeric(x)) stop("exs: ", what, " must be one number, or one for each of ", n); rep_len(as.numeric(x), n) }

#' The inverse supply elasticity each importer faces from each exporter: by how many percent V's price rises when I buys 1% more from it.
#'
#' If I buys more, V's sales rise by I's share s of them, its price by h times that, and at the higher price V's other markets buy less, each by
#' its own demand elasticity e = sigma - (sigma - 1) w (w: V's share of that market). So
#'   gamma_IV = h s / (1 + h sum over the others of s_J e_J),
#' between 0 for a buyer that hardly counts among V's customers and h for its only one.
#' @param V trade values of one product, importers x exporters. @param sigma > 1: one number, or one per importer. @param h >= 0: one number, or one per exporter.
#' @return a matrix like V; 0 where there is no trade. The supply elasticity is its inverse.
exs_faced <- function(V, sigma, h) {
  z <- .exs_shares(V); sigma <- .exs_par(sigma, nrow(V), "sigma"); h <- .exs_par(h, ncol(V), "h"); if (any(sigma <= 1) || any(h < 0)) stop("exs: sigma must be above 1 and h not negative")
  se <- z$s * (sigma - (sigma - 1) * z$w); H <- matrix(h, nrow(V), ncol(V), byrow = TRUE); H * z$s / (1 + H * (matrix(colSums(se), nrow(V), ncol(V), byrow = TRUE) - se))
}

#' Every importer's optimal tariff on a product, one rate for all of its exporters.
#'
#' The tariff that maximizes what the importer's buyers get less what is paid to foreigners meets
#'   t = (sum over V of x_IV dp_V) / (sum over V of p_V dx_IV),
#' the changes being those that the tariff brings about. In logs they solve one linear system per product,
#'   (1 + h_V sum_J s_JV sigma_J) dp_V - h_V sum_K [sum_J s_JV (sigma_J - 1) w_JK] dp_K = - h_V s_IV,
#' with one right-hand side per importer. For a market that buys all of an exporter's goods, and nobody else's, t is h. 1 / t is the elasticity
#' of supply that the importer faces from all exporters together.
#' @param V,sigma,h as in exs_faced(). @return one number per importer (a share of the price before duty: 0.05 is 5%).
exs_tariff <- function(V, sigma, h) {
  z <- .exs_shares(V); sigma <- .exs_par(sigma, nrow(V), "sigma"); h <- .exs_par(h, ncol(V), "h"); if (any(sigma <= 1) || any(h < 0)) stop("exs: sigma must be above 1 and h not negative")
  A <- diag(1 + h * colSums(z$s * sigma), ncol(V)) - h * crossprod(z$s, (sigma - 1) * z$w); dp <- solve(A, -h * t(z$s))             # exporters x importers
  dx <- -sweep(dp, 2L, sigma, "*") - 1 + rep(sigma - 1, each = ncol(V)) * rep(rowSums(z$w * t(dp)), each = ncol(V)); colSums(t(V) * dp) / colSums(t(V) * dx)
}

#' The supply side of a whole table: what every importer faces from every exporter, and its optimal tariff on every product.
#' @param flows importer, exporter, good, value (one row per pair and product, summed over the years) and h, the inverse elasticity of the exporter's
#'   curve for the product. @param sigma good, sigma: one per product; products without one are left out.
#' @return a data.table of the flows with trade: importer, exporter, good, value, import_share (the exporter's, in what the importer buys of the
#'   product), export_share (the importer's, in what the exporter sells of it), inverse (exs_faced()), supply_elasticity (1 / inverse), opt_tariff.
exs_table <- function(flows, sigma) {
  need <- c("importer", "exporter", "good", "value", "h"); x <- data.table::as.data.table(flows); if (length(m <- setdiff(need, names(x)))) stop("exs_table: no column ", paste(m, collapse = ", ")); if (!all(c("good", "sigma") %in% names(sigma)) || anyDuplicated(sigma$good)) stop("exs_table: sigma needs one row per product, with good and sigma")
  x <- x[value > 0 & good %in% sigma$good, need, with = FALSE]; if (anyDuplicated(x, by = c("importer", "exporter", "good"))) stop("exs_table: more than one row for a pair and product: sum over the years first"); sg <- stats::setNames(as.numeric(sigma$sigma), as.character(sigma$good))
  x[, c("import_share", "export_share", "inverse", "opt_tariff") := {
    I <- unique(importer); V <- unique(exporter); i <- match(importer, I); v <- match(exporter, V); M <- matrix(0, length(I), length(V)); M[cbind(i, v)] <- value; k <- sg[[as.character(good[1L])]]; hv <- h[match(V, exporter)]; if (any(h != hv[v])) stop("exs_table: more than one h for an exporter's product")
    list(value / rowSums(M)[i], value / colSums(M)[v], exs_faced(M, k, hv)[cbind(i, v)], exs_tariff(M, k, hv)[i]) }, by = .(product = good)]
  x[, supply_elasticity := 1 / inverse]; x[, h := NULL]; data.table::setcolorder(x, c("importer", "exporter", "good", "value", "import_share", "export_share", "inverse", "supply_elasticity", "opt_tariff")); x[]
}
