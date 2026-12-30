#' R/tariff_study.R  (patch 0205)
#'
#' How much trade falls when a tariff rises, 1 to 10 years later: the estimates of
#'
#'   Boehm, C.E., Levchenko, A.A. and Pandalai-Nayar, N. (2023), "The Long and Short
#'   (Run) of Trade Elasticities", American Economic Review 113(4), 861-905,
#'   https://doi.org/10.1257/aer.20210225 (Table 3, baseline).
#'
#' They follow changes in tariffs on 183 economies' imports by HS6 line, 1995 to 2018, with
#' BACI's trade flows: when a country changes the tariff that holds for all members of the
#' WTO, the flows it applies to are compared with those from its partners in trade
#' agreements. The numbers are percent by which trade, valued without the tariff, falls for
#' 1% of tariff. Where supply is as flat as BACI shows, the buyer pays the whole tariff, and
#' the number is sigma.
#'
#' README, card and record give them beside what BACI shows without tariffs
#' (docs/results/sigma_exporter_prices_census_v0170.md); scripts/build_readme.R reads them
#' here. validation/known_truth_long_run.R takes over the standard error after ten years.
TARIFF_STUDY <- list(
  short = "Boehm, Levchenko and Pandalai-Nayar 2023", doi = "https://doi.org/10.1257/aer.20210225", where = "Table 3, baseline",
  years = c(1L, 3L, 5L, 7L, 10L), est = c(0.76, 1.02, 1.24, 2.06, 2.12), se = c(0.11, 0.15, 0.19, 0.23, 0.32))

#' The estimate after so many years with its 95% interval.
tariff_study_at <- function(years, s = TARIFF_STUDY) {
  i <- match(as.integer(years), s$years); if (anyNA(i)) stop("the tariff study has no estimate after ", paste(years[is.na(i)], collapse = ", "), " years", call. = FALSE)
  list(years = s$years[i], est = s$est[i], se = s$se[i], lo = s$est[i] - stats::qnorm(0.975) * s$se[i], hi = s$est[i] + stats::qnorm(0.975) * s$se[i])
}
