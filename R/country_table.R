# ============================================================================
# R/country_table.R  (patch 0196, release v0.17.0)
#
# A run of Stage 2b writes one table, <prefix>_fixed_sigma.rds: one row per
# importer, exporter and product, with everything the estimation gives for it.
# Since v0.17.0 it is published as two files with the same rows in the same
# order:
#
#   <prefix>_fixed_sigma            the main table: the demand side
#   <prefix>_supply_for_comparison  the supply side (gamma, 1 / gamma, the
#                                   optimal tariffs) and what belongs to it
#
# because prices put the level of the supply side far below the estimates
# (docs/methodology/stage2_country.md, "The level of gamma, seen from
# outside"). It is there for comparison with papers that use the method.
#
# The rows that the Stage-2 trim flags (`trim_reason`) are flagged for their
# gamma alone. The label therefore belongs to the supply side, and every row of
# the main table can be used.
#
# A run's own table stays whole, and so does what the analysis scripts read:
# read_country_table() takes either form and puts a published pair together.
#
#   MAIN_COLUMNS                 the main table's columns; all others are the supply file's
#   split_country_table(dt)      a run's table -> list(main, supply)
#   join_country_table(m, s)     the two -> the run's table, column for column
#   supply_path(path)            the supply file that belongs to a main table
#   read_country_table(path)     a run's table as it is, or a published pair joined
# ============================================================================

COUNTRY_KEYS <- c("importer", "exporter", "good")
MAIN_COLUMNS <- c(COUNTRY_KEYS, "substitution_elasticity", "demand_elasticity", "import_share", "avg_trade", "total_trade",
                  "sigma", "sigma_source", "sigma_update", "sigma_stage1", "sigma_source_stage1")
# the order in which a run writes them; a column that is not named here comes last
RUN_COLUMNS <- c(COUNTRY_KEYS, "substitution_elasticity", "demand_elasticity", "supply_elasticity", "opt_tariff", "import_share", "avg_trade", "total_trade",
                 "sigma", "gamma", "gamma_se", "gamma_se_total", "sigma_robust", "sigma_se", "dgamma_dsigma", "gamma_se_status", "gamma_exposure", "gamma_shrink_wt",
                 "ref_exporter", "convergence", "obj_value", "tier", "opt_tariff_all", "opt_tariff_total", "gamma_v_resid", "trim_reason",
                 "sigma_source_stage1", "sigma_update", "sigma_stage1", "sigma_source", "sigma_used_for_gamma")

#' The two published files of a run's table: the main table's columns by name, every other column in the supply file, so
#' that a column nobody thought of cannot reach the main table.
split_country_table <- function(dt) {
  x <- if (data.table::is.data.table(dt)) dt else data.table::as.data.table(dt); miss <- setdiff(c(MAIN_COLUMNS, "gamma"), names(x))
  if (length(miss)) stop("split_country_table(): not a run's country table, these columns are missing: ", paste(miss, collapse = ", "), call. = FALSE)
  rest <- setdiff(names(x), MAIN_COLUMNS)
  list(main = x[, MAIN_COLUMNS, with = FALSE], supply = x[, c(COUNTRY_KEYS, rest), with = FALSE])
}

#' @param copy FALSE: the result shares its columns with the two arguments, which the caller must not use again (the full
#' table takes 2 GB, and as much again while it is copied).
join_country_table <- function(main, supply, copy = TRUE) {
  miss <- setdiff(COUNTRY_KEYS, intersect(names(main), names(supply))); if (length(miss)) stop("join_country_table(): no ", paste(miss, collapse = ", "), " in both files", call. = FALSE)
  if (nrow(main) != nrow(supply) || !all(vapply(COUNTRY_KEYS, function(k) identical(as.character(main[[k]]), as.character(supply[[k]])), NA)))
    stop("join_country_table(): the main table and the supply file do not have the same rows in the same order: they are from different releases", call. = FALSE)
  add <- setdiff(names(supply), COUNTRY_KEYS); twice <- intersect(add, names(main)); if (length(twice)) stop("join_country_table(): in both files: ", paste(twice, collapse = ", "), call. = FALSE)
  x <- c(as.list(main), as.list(supply)[add]); x <- x[c(intersect(RUN_COLUMNS, names(x)), setdiff(names(x), RUN_COLUMNS))]; if (copy) x <- data.table::copy(x)
  data.table::setDT(x)
  x[]
}

supply_path <- function(path) {
  p <- sub("_fixed_sigma([.](rds|parquet))$", "_supply_for_comparison\\1", path)
  if (identical(p, path)) stop("supply_path(): not the name of a main table, <prefix>_fixed_sigma.rds: ", basename(path), call. = FALSE)
  p
}

#' @param manifest where it names the main table that is being read, the supply file has to be the one it names too: the
#' supply file of another release can have the same rows with other numbers.
read_country_table <- function(path, manifest = file.path("data", "manifest.csv")) {
  x <- data.table::setDT(readRDS(path)); if (!all(names(x) %in% MAIN_COLUMNS)) return(x[])      # a run's own table, or part of one
  s <- supply_path(path); get <- "run Rscript scripts/download_outputs.R"
  if (!file.exists(s)) stop(basename(path), " is a published main table, which has no supply side, and ", basename(s), " is not beside it: ", get, call. = FALSE)
  if (file.exists(manifest) && requireNamespace("openssl", quietly = TRUE)) {
    man <- utils::read.csv(manifest, stringsAsFactors = FALSE); pin <- function(p) tolower(man$sha256[basename(man$local_path) == basename(p)])
    sha <- function(p) { con <- file(p, "rb"); on.exit(close(con)); tolower(as.vector(unclass(as.character(openssl::sha256(con))))) }
    if (identical(sha(path), pin(path)) && !identical(sha(s), pin(s))) stop(basename(path), " is the main table that ", manifest, " names, but ", basename(s), " is not its supply file: ", get, call. = FALSE)
  }
  join_country_table(x, readRDS(s), copy = FALSE)
}
