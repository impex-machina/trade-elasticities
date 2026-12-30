#' R/load_baci.R
#'
#' BACI data loading. Dispatches on file extension: .csv, .rds, or .dta
#' (.dta requires the optional 'haven' package via a requireNamespace guard).
#' Extracted from feen94_het_baci.R (lines 441-489) at refactor step 3;
#' content identical to the original, only sectioned.
#'
#' Exported functions:
#'   load_baci(filepath)  — load a BACI file (.csv / .rds / .dta) as a data.table
#'   baci_files(dir)      — BACI's yearly files in a directory (patch 0204)
#'
#' Depends on: none (haven optional, only for .dta)

# ===========================================================================
#  DATA LOADING
# ===========================================================================

#' BACI's trade data files in a directory, one per year, in the order of their names.
#' Matches only BACI_HS*_Y####_V*.csv: the archive also holds country_codes*.csv and
#' product_codes*.csv. Without such a file every .csv is taken, with a warning.
baci_files <- function(dir) {
  csv_files <- list.files(dir, pattern = "BACI_HS.*_Y\\d{4}_V.*\\.csv$",
                          full.names = TRUE, recursive = FALSE)
  if (length(csv_files) == 0L) {
    csv_files <- list.files(dir, pattern = "\\.csv$",
                            full.names = TRUE, recursive = FALSE)
    warning("No files matching BACI_HS*_Y*_V*.csv pattern found. ",
            "Loading all ", length(csv_files), " CSV files in directory. ",
            "Remove metadata CSVs (country_codes, product_codes) ",
            "from the directory to avoid errors.")
  }
  if (length(csv_files) == 0L) stop("No CSV files found in: ", dir)
  csv_files
}

#' Load BACI data from either a single CSV/RDS or a directory of per-year CSVs.
#'
#' BACI is distributed as one CSV per year inside a zip archive.
#' This function handles both cases.
load_baci <- function(filepath) {
  if (dir.exists(filepath)) {
    csv_files <- baci_files(filepath)
    cat(sprintf("  Loading %d BACI trade data files from: %s\n",
                length(csv_files), filepath))
    dt_list <- lapply(csv_files, fread, colClasses = list(character = "k"))
    raw <- rbindlist(dt_list)
  } else if (grepl("\\.csv$", filepath, ignore.case = TRUE)) {
    raw <- fread(filepath, colClasses = list(character = "k"))
  } else if (grepl("\\.rds$", filepath, ignore.case = TRUE)) {
    raw <- as.data.table(readRDS(filepath))
  } else if (grepl("\\.dta$", filepath, ignore.case = TRUE)) {
    if (!requireNamespace("haven", quietly = TRUE))
      stop("Package 'haven' required to read .dta files.")
    raw <- as.data.table(haven::read_dta(filepath))
  } else {
    stop("Unsupported file type: ", filepath)
  }
  raw
}


# ===========================================================================
#  ESTIMATE ONE (IMPORTER, PRODUCT) PAIR
# ===========================================================================

#' Lightweight failure indicator for cell-level diagnostics.
#' Returned instead of NULL so that estimate_product_fixed_sigma can log the reason.
