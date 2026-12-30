# ============================================================================
# test-demand-by-year-0201.R
#
# (patch 0201) scripts/demand_by_year.R: the demand elasticity by year, a dataset
# beside the main table. Locks:
#   1. the formula with a year's share, worked out by hand; what is wrong is said;
#   2. the check against the main table, and how far a year lies from it;
#   3. the script from end to end: its files, the record, and that all years
#      together are the main table's;
#   4. what it refuses, before anything is written.
# ============================================================================

.by_root <- function() normalizePath(dirname(locate_source_dir()), winslash = "/")
.by_env <- function() { skip_if_not_installed("data.table"); suppressPackageStartupMessages(library(data.table)); e <- new.env(); sys.source(file.path(.by_root(), "scripts", "demand_by_year.R"), envir = e); e }
.by_sigma <- function() data.table::data.table(good = c("0101", "2709", "8703"), sigma = c(3, 5, 2.5))
# importer 842 buys 0101 from three, 2709 from one; importer 36 buys 8703 from two; the second pair of 0101 trades in one year only
.by_raw <- function() data.table::data.table(year = c(2018L, 2018L, 2019L, 2019L, 2019L, 2018L, 2019L, 2019L), good = c("0101", "0101", "0101", "0101", "2709", "8703", "8703", "8703"), importer = c(842L, 842L, 842L, 842L, 842L, 36L, 36L, 36L),
                                             exporter = c(156L, 276L, 156L, 392L, 124L, 392L, 392L, 410L), cusval = c(75, 25, 10, 30, 7, 5, 1, 4), quantity = 1)

test_that("a year's elasticity is sigma less (sigma - 1) times the year's share", {
  e <- .by_env(); r <- .by_raw(); s <- .by_sigma(); x <- e$dby_table(r[year == 2018L], s); y <- e$dby_table(r[year == 2019L], s); all <- e$dby_table(r, s)
  expect_identical(names(x), c("good", "importer", "exporter", "value", "import_share", "substitution_elasticity", "demand_elasticity")); expect_equal(x$import_share, c(0.75, 0.25, 1)); expect_equal(x$demand_elasticity, c(3 - 2 * 0.75, 3 - 2 * 0.25, 1))
  expect_equal(y$import_share, c(0.25, 0.75, 1, 0.2, 0.8)); expect_equal(y$demand_elasticity, c(2.5, 1.5, 1, 2.5 - 1.5 * 0.2, 2.5 - 1.5 * 0.8)); expect_equal(all[good == "0101"]$import_share, c(85, 25, 30) / 140); expect_identical(all$good, sort(all$good))
  for (z in list(x, y, all)) expect_null(e$dby_wrong(z)); b <- data.table::copy(x)[1L, import_share := 0.5]; expect_match(e$dby_wrong(b), "do not add up to 1"); expect_match(e$dby_wrong(data.table::copy(x)[1L, demand_elasticity := 3.1]), "outside 1 and sigma"); expect_match(e$dby_wrong(data.table::copy(x)[1L, demand_elasticity := NA]), "missing")
  expect_identical(e$dby_years("2018:2020"), 2018:2020); expect_identical(e$dby_years("2024,2012,2018:2019"), c(2012L, 2018L, 2019L, 2024L)); for (k in c("2018-2020", "all", "18:20", "system('x')")) expect_error(e$dby_years(k), "takes years such as")
})

test_that("the main table's shares are the check, and the distance from it counts by trade", {
  e <- .by_env(); r <- .by_raw(); s <- .by_sigma(); all <- e$dby_table(r, s); main <- all[!(good == "0101" & exporter == 276L), .(importer = as.character(importer), exporter = factor(exporter), good = as.integer(good), import_share)]
  expect_lt(e$dby_gap(all, main), 1e-15); expect_equal(e$dby_gap(all, data.table::copy(main)[2L, import_share := import_share + 0.01]), 0.01); expect_error(e$dby_gap(all[exporter != 124L], main), "1 pairs of the main table have no flow")
  x <- e$dby_table(r[year == 2018L], s); k <- all[!(good == "0101" & exporter == 276L), .(good, importer, exporter)]; m <- e$dby_moved(x, all, k); d <- abs(x$demand_elasticity - all[x, on = .(good, importer, exporter)]$demand_elasticity)
  expect_identical(c(m$rows, m$not_in_main), c(3L, 1L)); expect_equal(c(m$p50, m$p90), unname(quantile(d, c(0.5, 0.9)))); expect_equal(m$beyond[[1L]], vapply(e$DBY_STEPS, function(b) sum(x$value[d > b]) / sum(x$value), 0)); expect_equal(m$by_trade_p50, d[x$value == 75])
  skip_if_not_installed("nanoparquet"); f <- tempfile(fileext = ".parquet"); on.exit(unlink(f)); w <- x[, .(year = 2018L, good, importer, exporter, import_share, substitution_elasticity, demand_elasticity)]; expect_gt(e$dby_write(w, f), 0); z <- as.data.frame(nanoparquet::read_parquet(f))
  expect_identical(z$good, w$good); expect_type(z$good, "character"); expect_equal(z$demand_elasticity, w$demand_elasticity, tolerance = 1e-6); expect_identical(sapply(z[2:4], class), c(good = "character", importer = "integer", exporter = "integer")); expect_false(file.exists(paste0(f, ".part")))
})

test_that("the script writes a file a year and a record, and refuses what does not belong together", {
  skip_if_not_installed("nanoparquet"); skip_if_not_installed("openssl"); e <- .by_env(); root <- .by_root(); d <- tempfile("te_by_"); dir.create(d); on.exit(unlink(d, recursive = TRUE)); p <- function(...) file.path(d, ...); r <- .by_raw(); s <- .by_sigma(); all <- e$dby_table(r, s)
  saveRDS(r[, good := as.integer(good)], p("raw.rds")); utils::write.csv(data.frame(good = c(101L, 2709L, 8703L), substitution_elasticity = s$sigma), p("products.csv"), row.names = FALSE); main <- as.data.frame(all[, .(importer = as.character(importer), exporter = as.character(exporter), good, import_share)]); saveRDS(main, p("main.rds"))
  run <- function(...) { a <- c(raw = p("raw.rds"), out = p("out"), products = p("products.csv"), table = p("main.rds"), json = p("r.json"), md = p("r.md")); b <- c(...); a[names(b)] <- b; o <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), c(shQuote(file.path(root, "scripts", "demand_by_year.R")), as.vector(rbind(paste0("--", names(a)), shQuote(a)))), stdout = TRUE, stderr = TRUE)); list(ok = is.null(attr(o, "status")), text = paste(o, collapse = "\n")) }
  o <- run(); expect_true(o$ok, info = o$text); f <- sort(list.files(p("out"))); expect_identical(f, sprintf("baci_hs92_v202601_elast_country_hs4_demand_by_year_%d.parquet", 2018:2019)); x <- lapply(file.path(p("out"), f), function(q) as.data.frame(nanoparquet::read_parquet(q)))
  expect_identical(names(x[[1L]]), c("year", "good", "importer", "exporter", "import_share", "substitution_elasticity", "demand_elasticity")); expect_identical(vapply(x, nrow, 0L), c(3L, 5L)); expect_identical(unique(x[[2L]]$year), 2019L); expect_equal(x[[2L]]$demand_elasticity, c(2.5, 1.5, 1, 2.2, 1.3), tolerance = 1e-6); expect_identical(x[[1L]]$good, c("0101", "0101", "8703"))
  j <- jsonlite::fromJSON(p("r.json")); expect_identical(j$years$rows, c(3L, 5L)); expect_lt(j$gap, 1e-15); expect_false(j$meta$published); m <- readLines(p("r.md")); expect_true(any(grepl("| United States | Japan | 0101 | 3.00 |", m, fixed = TRUE)) && any(grepl("| Australia | South Korea | 8703 cars | 2.50 |", m, fixed = TRUE))); expect_true(any(grepl("In 2019 the elasticity of", m, fixed = TRUE)))
  o <- run(years = "2018", out = p("one")); expect_true(o$ok, info = o$text); expect_length(list.files(p("one")), 1L)
  no <- function(pattern, ...) { o <- run(out = p("none"), ...); expect_false(o$ok); expect_match(o$text, pattern); expect_length(list.files(p("none")), 0L) }
  main$import_share[1L] <- main$import_share[1L] + 1e-6; saveRDS(main, p("other.rds")); no("another raw cache, or another release", table = p("other.rds")); utils::write.csv(data.frame(good = c(101L, 2709L), substitution_elasticity = 3), p("few.csv"), row.names = FALSE); no("no published sigma for 1 products", products = p("few.csv")); no("holds 2018-2019", years = "2017:2018"); no("no file", raw = p("nothing.rds"))
  o <- run(out = file.path(root, "data", "derived", "by_year")); expect_false(o$ok); expect_match(o$text, "must lie outside data/derived"); expect_false(dir.exists(file.path(root, "data", "derived", "by_year")))
})
