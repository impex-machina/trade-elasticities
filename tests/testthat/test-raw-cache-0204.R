# ============================================================================
# test-raw-cache-0204.R  (patch 0204)
#
# BACI's yearly files are read, cleaned and added up to HS4 one at a time, so that
# the raw cache can be made on an ordinary PC. The table has to be the one that
# reading everything at once gave.
# ============================================================================

.rc4_env <- function() { e <- new.env(); for (f in c("hs_codes.R", "utils_general.R", "load_baci.R", "prepare_data.R")) sys.source(file.path(locate_source_dir(), f), envir = e); e }
.rc4_cfg <- function(path, ...) utils::modifyList(list(filepath = path, value = "v", quan = "q", good = "k", importer = "j", exporter = "i", time = "t", minyear = 1995, maxyear = NA, agg_level = "hs4"), list(...), keep.null = TRUE)
# prepare_raw_data() as it was through patch 0202: everything in memory at once
.rc4_before <- function(e, cfg) { f <- function(cfg) {
  raw <- load_baci(cfg$filepath); data.table::setnames(raw, old = c(cfg$value, cfg$quan, cfg$good, cfg$importer, cfg[["exporter"]], cfg$time), new = c("cusval", "quantity", "good", "importer", "exporter", "year"), skip_absent = TRUE)
  raw <- raw[cusval > 0 & quantity > 0 & !is.na(cusval) & !is.na(quantity)]; universe <- pad_hs6(unique(raw$good)); universe <- universe[nchar(universe) == 6L]; if (cfg$agg_level == "hs4") universe <- hs6_to_hs4(universe)
  raw <- raw[year >= cfg$minyear]; if (!is.na(cfg$maxyear)) raw <- raw[year <= cfg$maxyear]; raw[, good := pad_hs6(good)]; raw <- raw[nchar(good) == 6L]
  if (cfg$agg_level == "hs4") { raw[, good := hs6_to_hs4(good)]; raw <- raw[, .(cusval = sum(cusval), quantity = sum(quantity)), by = .(year, good, importer, exporter)] }
  list(table = raw, universe = sort(unique(as.character(universe))))
}; environment(f) <- e; f(cfg) }

test_that("reading BACI one year at a time gives the same table, row for row", {
  skip_if_not_installed("data.table"); library(data.table); e <- .rc4_env(); for (n in c("fread", "rbindlist", "setnames", "uniqueN", ":=", ".SD", "data.table")) assign(n, getExportedValue("data.table", n), envir = e)
  d <- tempfile("raw4_"); dir.create(d); on.exit(unlink(d, recursive = TRUE), add = TRUE); set.seed(4L)
  for (y in 1995:1999) { n <- 400L; x <- unique(data.table(t = y, i = sample(c(842L, 156L, 276L, 76L), n, TRUE), j = sample(c(124L, 392L, 699L, 710L), n, TRUE), k = sample(c("010110", "010190", "870321", "870322", "870323", "999999"), n, TRUE), v = round(stats::rexp(n, 1 / 50), 3), q = round(stats::rexp(n, 1 / 9), 3)), by = c("i", "j", "k"))
    x[sample(.N, 4L), q := NA]; x[1L, v := 0]; if (y == 1997L) x <- x[!startsWith(k, "8703")]; fwrite(x, file.path(d, sprintf("BACI_HS92_Y%d_V202601.csv", y))) }
  writeLines("country_code,country_name\n842,USA", file.path(d, "country_codes_V202601.csv"))   # BACI's archive holds such lists too
  one <- function(lab, cfg) { utils::capture.output({ a <- .rc4_before(e, cfg); b <- e$prepare_raw_data(cfg) }); expect_identical(as.list(b)[names(b)], as.list(a$table)[names(a$table)], info = lab); expect_identical(attr(b, "goods_universe"), a$universe, info = lab); expect_gt(nrow(b), 10L); invisible(b) }
  all <- one("all years", .rc4_cfg(d)); expect_identical(names(all), c("year", "good", "importer", "exporter", "cusval", "quantity")); expect_identical(attr(all, "goods_universe"), c("0101", "8703", "9999"))
  one("a window", .rc4_cfg(d, minyear = 1996, maxyear = 1997)); one("HS6", .rc4_cfg(d, agg_level = "hs6")); one("one file", .rc4_cfg(file.path(d, "BACI_HS92_Y1997_V202601.csv")))
})

test_that("a year that is spread over two files is added up all the same", {
  skip_if_not_installed("data.table"); library(data.table); e <- .rc4_env(); for (n in c("fread", "rbindlist", "setnames", "uniqueN", ":=", ".SD", "data.table")) assign(n, getExportedValue("data.table", n), envir = e)
  d <- tempfile("raw4_"); dir.create(d); on.exit(unlink(d, recursive = TRUE), add = TRUE)
  fwrite(data.table(t = 2000L, i = 842L, j = 124L, k = "870321", v = 1.5, q = 1), file.path(d, "BACI_HS92_Y2000_V202601a.csv")); fwrite(data.table(t = 2000L, i = 842L, j = 124L, k = "870322", v = 2.5, q = 3), file.path(d, "BACI_HS92_Y2000_V202601b.csv"))
  utils::capture.output(b <- e$prepare_raw_data(.rc4_cfg(d))); expect_identical(nrow(b), 1L); expect_equal(c(b$cusval, b$quantity), c(4, 4))
})

test_that("check_raw_cache.R tells a cache that is BACI's from one that is not", {
  skip_if_not_installed("data.table"); k <- new.env(); sys.source(file.path(locate_source_dir(), "..", "scripts", "check_raw_cache.R"), envir = k)
  a <- data.table::data.table(year = 2000L, good = c("0101", "0102"), importer = c(842L, 124L), exporter = c(124L, 842L), cusval = c(1, 2), quantity = c(3, 4)); b <- data.table::copy(a); expect_true(k$crc_year(a, b)$same)
  b$cusval[2L] <- 2 * (1 + 1e-13); z <- k$crc_year(a, b); expect_true(z$same); expect_match(z$note, "the same rows", fixed = TRUE); b$cusval[2L] <- 2.1; expect_false(k$crc_year(a, b)$same)
  expect_false(k$crc_year(a, a[1L])$same); z <- k$crc_year(a, a[2:1]); expect_true(z$same); expect_match(z$note, "the same rows in another order", fixed = TRUE); b <- data.table::copy(a); b$importer[2L] <- 125L; expect_false(k$crc_year(a, b)$same); expect_false(k$crc_year(a, b[2:1])$same)
})
