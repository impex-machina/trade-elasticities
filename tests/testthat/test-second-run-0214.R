# ============================================================================
# test-second-run-0214.R  (patch 0214)
#
# The second run on BACI (2026-12-31) found two records that came out with other
# numbers, and neither was the fault of the numbers. One had been made before its
# script was improved. The other's script opened the published main table alone,
# which has had no supply side since v0.17.0, and so found no trim reasons. Locks:
#   1. analysis/sigma_update_sensitivity_census.R counts the same rows in a
#      published pair of files as in the run's own table;
#   2. scripts/second_run.R, run as a whole on finished steps: it says in which
#      parts a record moved, puts a note beside it, names the commit of each step,
#      and writes what it found with the right exit status; the guide says what
#      it leaves out;
#   3. README has a sentence on it, made of its record, and cites the code with the
#      year of CITATION.cff;
#   4. a price record made since patch 0193 has all of its rows, and the one for three
#      years agrees with the products' own entries and with the log.
# ============================================================================

.s4_root <- function() dirname(locate_source_dir())
.s4_rd <- function(...) sub("\r$", "", readLines(file.path(.s4_root(), ...), warn = FALSE, encoding = "UTF-8"))
.s4_js <- function(...) jsonlite::fromJSON(paste(.s4_rd("results", ...), collapse = "\n"), simplifyVector = FALSE)
.s4_env <- function(...) { e <- new.env(parent = globalenv()); for (f in c(...)) sys.source(file.path(.s4_root(), f), envir = e); e }
.s4_run <- function(args, wd) { old <- setwd(wd); on.exit(setwd(old)); o <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), shQuote(args), stdout = TRUE, stderr = TRUE)); list(status = if (is.null(attr(o, "status"))) 0L else attr(o, "status"), out = paste(o, collapse = "\n")) }
# the functions of the README's builder, without what it does
.s4_builder <- function() { b <- new.env(); for (x in parse(file.path(.s4_root(), "scripts", "build_readme.R"), keep.source = FALSE)) if (is.call(x) && identical(x[[1]], as.name("<-")) && is.call(x[[3]]) && identical(x[[3]][[1]], as.name("function"))) eval(x, b); b }
suppressPackageStartupMessages(library(data.table))

# --- 1. trim reasons -----------------------------------------------------------------

test_that("the published pair gives the trim reasons of the run's own table", {
  skip_if_not_installed("jsonlite"); u <- .s4_env("R/country_table.R"); pre <- "x_elast_country_hs4_fixed_sigma.rds"; td <- normalizePath(tempfile("te_pair_"), winslash = "/", mustWork = FALSE); for (k in c("run", "pair", "main")) dir.create(file.path(td, k), recursive = TRUE); on.exit(unlink(td, recursive = TRUE))
  t <- data.table(importer = "1", exporter = as.character(1:9), good = "0101"); for (k in setdiff(u$RUN_COLUMNS, names(t))) set(t, j = k, value = 1); t[, trim_reason := c(NA, "gamma_hi", "gamma_lo", NA, NA, "gamma_lo", "gamma_hi", NA, NA)]; p <- u$split_country_table(t); f <- file.path(td, c("run", "pair", "main"), pre)
  saveRDS(t, f[1]); saveRDS(p$main, f[2]); saveRDS(p$supply, u$supply_path(f[2])); saveRDS(p$main, f[3]); go <- function(k) { j <- file.path(td, paste0(k, ".json")); o <- .s4_run(c("analysis/sigma_update_sensitivity_census.R", "--run", file.path(td, k), "--json", j, "--md", file.path(td, paste0(k, ".md"))), .s4_root()); list(o = o, z = if (file.exists(j)) jsonlite::fromJSON(j)$trim_reasons) }
  run <- go("run"); expect_identical(run$o$status, 0L, info = run$o$out); expect_equal(run$z, data.frame(trim_reason = c("published", "gamma_lo", "gamma_hi"), rows = c(5L, 2L, 2L)))          # as many at both ends: the low one first, whichever the table has first
  pair <- go("pair"); expect_identical(pair$o$status, 0L, info = pair$o$out); expect_identical(pair$z, run$z); alone <- go("main"); expect_false(alone$o$status == 0L); expect_match(alone$o$out, "is a published main table, which has no supply side")
  # the committed record: every row of the table once, and as many flagged as the summary of the release has
  z <- .s4_js("sigma_update_sensitivity_census_v0160.json")$trim_reasons; n <- setNames(vapply(z, function(x) as.integer(x$rows), 0L), vapply(z, `[[`, "", "trim_reason")); s <- .s4_js("stage2b_summary.json"); expect_identical(names(n), c("published", "gamma_lo", "gamma_hi")); expect_equal(c(n[["published"]], sum(n[-1L])), c(s$n_cells, s$n_trim_flagged))
})

# --- 2. the second run -----------------------------------------------------------------

test_that("second_run.R says where a record moved, and why where a note is given", {
  e <- .s4_env("scripts/second_run.R"); mv <- .s4_env("scripts/compare_record.R")$cmr_moved; old <- list(says = "A", rows = list(list(lag = 1, mean = NULL, sd = 2), list(lag = 3, mean = 1, sd = 2))); new <- old; new$rows[[1L]] <- list(lag = 1, mean = 0.5, sd = 3)
  r <- e$sr_compare("r", old, new, 0.001, mv); expect_identical(c(r$moved, r$values), c(2L, 7L)); expect_identical(unlist(r$parts), "rows[1]"); expect_match(e$sr_words(r), "^2 of 7 values moved by more than 0.1%; furthest: `rows\\[1\\]\\$mean`, nothing")
  n <- e$sr_compare("r", old, new, 0.001, mv, "Why it did"); expect_identical(e$sr_words(n), "2 of 7 values moved by more than 0.1%. Why it did"); same <- e$sr_compare("s", old, old, 0.001, mv, "not needed"); expect_null(same$note); expect_identical(e$sr_words(same), "all 7 values agree")
  o <- function(...) list(records = list(...)); expect_identical(e$sr_count(o(same, n))$table, "the table says what moved in the other, and why"); expect_identical(e$sr_count(o(same, r, n))$table, "the table says what moved in the others"); expect_identical(e$sr_count(o(n, n)), list(agree = 0L, table = "the table says what moved in the others, and why")); expect_identical(e$sr_time(95), "about 95 minutes")
})

test_that("second_run.R as a whole, on steps that are done", {
  skip_if_not_installed("jsonlite"); skip_if(Sys.which("git") == "", "no git"); td <- normalizePath(tempfile("te_second_"), winslash = "/", mustWork = FALSE); repo <- file.path(td, "repo"); out <- file.path(td, "out"); on.exit(unlink(td, recursive = TRUE, force = TRUE)); for (d in c("scripts", "results", "docs/results")) dir.create(file.path(repo, d), recursive = TRUE); for (d in c("done", "records", "2pct/records")) dir.create(file.path(out, d), recursive = TRUE); dir.create(file.path(td, "data"))
  e <- .s4_env("scripts/second_run.R"); s <- e$sr_steps("D", "R", out); names(s) <- vapply(s, `[[`, "", "id"); for (f in c("scripts/second_run.R", "scripts/compare_record.R")) expect_true(file.copy(file.path(.s4_root(), f), file.path(repo, f))); for (g in names(e$SR_GUIDES)) writeLines(enc2utf8(e$sr_guide(.s4_rd(g), NULL, g)), file.path(repo, g), useBytes = TRUE)
  git <- function(...) expect_identical(as.integer(system2("git", c("-C", shQuote(repo), ...), stdout = FALSE, stderr = FALSE)), 0L); git("init", "-q"); for (x in c("user.name=t", "user.email=t@example.org", "core.autocrlf=false", "commit.gpgsign=false", "core.hooksPath=none")) git("config", strsplit(x, "=", fixed = TRUE)[[1L]])
  # a small repository: every record is the same few numbers, committed and made again
  wj <- function(x, f) jsonlite::write_json(x, f, auto_unbox = TRUE, digits = 8); rec <- list(meta = list(git_rev = "x"), says = "A", products = list(list(lag = 1L, median = 0.5), list(lag = 3L, median = 0.25))); for (x in s[names(s) != "products"]) for (r in x$records) { wj(rec, file.path(repo, "results", paste0(r, ".json"))); wj(rec, e$sr_made(x, r, out)) }; git("add", "-A"); git("commit", "-q", "-m", "x"); head <- system2("git", c("-C", shQuote(repo), "rev-parse", "--short", "HEAD"), stdout = TRUE)
  tab <- function(k) list(columns = list(list(column = k, values = 10L, within_0.1pct = 1, within_1pct = 1))); wj(list(meta = list(release = "v0.17.0"), says = "AS PUBLISHED", products = list("0101", "0102"), tables = list(stage1 = tab("sigma"), stage2 = tab("gamma"))), e$sr_made(s$products, "products_again", out)); writeLines("x", file.path(out, "records", "products_again.md"))
  for (x in s) wj(list(id = x$id, what = x$what, date = if (x$id == "halves") "2027-01-02" else "2027-01-01", minutes = 3), file.path(out, "done", paste0(x$id, ".json"))); k <- length(unlist(lapply(s, `[[`, "records"))) - 1L
  go <- function(...) .s4_run(c("scripts/second_run.R", "--data", file.path(td, "data"), "--out", out, ...), repo); rd <- function(f) paste(sub("\r$", "", readLines(file.path(repo, f), warn = FALSE, encoding = "UTF-8")), collapse = "\n"); has <- function(x, f) expect_true(grepl(x, rd(f), fixed = TRUE), info = paste(f, x)); js <- function() jsonlite::fromJSON(file.path(repo, "results", "second_run.json"), simplifyVector = FALSE); md <- "docs/results/second_run.md"
  # a step is left: nothing is written
  file.rename(file.path(out, "done", "order.json"), file.path(out, "order.json")); r <- go("--only", "prices"); expect_identical(r$status, 3L, info = r$out); expect_match(r$out, "left: order"); expect_false(file.exists(file.path(repo, "results", "second_run.json"))); file.rename(file.path(out, "order.json"), file.path(out, "done", "order.json"))
  # all agree
  r <- go(); expect_identical(r$status, 0L, info = r$out); z <- js(); expect_length(z$records, k); expect_true(all(vapply(z$records, function(x) x$made && x$moved == 0L && is.null(x$parts), NA))); expect_identical(z$meta$git_rev, head); has("**Everything came out as committed.**", md); has(sprintf("set beside the records of commit `%s`", head), md); has("On BACI everything came out the same. From 2027-01-01 to 2027-01-02 these were made again", "docs/replication.md"); has("[`products_again`](products_again.md)", "docs/results/README.md"); expect_true(file.exists(file.path(repo, "results", "products_again.json")))
  # one moved, in one part; then a note says why, and the commits are named of steps that did not keep theirs
  rec$products[[1L]]$median <- 9; wj(rec, e$sr_made(s$prices, s$prices$records, out)); r <- go(); expect_identical(r$status, 2L, info = r$out); has(sprintf("**%d of them came out as committed; the table says what moved in the other.**", k - 1L), md); has("1 of 5 values moved by more than 0.1%; furthest: `products[1]$median`, 0.5 \u2192 9 |", md)
  wj(list(notes = list(price_response_census_v0161 = "Its first row was made otherwise"), code = list(prices = "abc1234")), file.path(out, "about.json")); r <- go(); expect_identical(r$status, 2L, info = r$out); m <- Filter(function(x) x$moved > 0L, js()$records); expect_length(m, 1L); expect_identical(m[[1L]]$parts, list("products[1]")); expect_identical(m[[1L]]$moved, 1L)
  has("| 1 of 5 values moved by more than 0.1%. Its first row was made otherwise |", md); has("| whether prices answer to demand | 2027-01-01 | 3 | `abc1234` |", md); has("| whether exporters have one supply curve | 2027-01-01 | 3 |  |", md); has(sprintf("On BACI %d of %d records came out the same; the table says what moved in the other, and why. From 2027-01-01", k - 1L, k), "docs/replication.md")
  wj(list(notes = list(no_such_record = "x")), file.path(out, "about.json")); r <- go(); expect_identical(r$status, 1L); expect_match(r$out, "no step or record no_such_record")
})

test_that("the guide names every record from BACI that README, codebook or exhibits quote and the second run leaves out", {
  e <- .s4_env("scripts/second_run.R"); mine <- unlist(lapply(e$sr_steps("D", "R", "O", files = c("--cepii", "a", "--concordance", "b")), `[[`, "records")); all <- sub("[.]json$", "", list.files(file.path(.s4_root(), "results"), "[.]json$")); g <- .s4_rd("docs", "replication.md")
  named <- function(x) intersect(gsub("`", "", unlist(regmatches(x, gregexpr("`[A-Za-z0-9_]+`", x)))), all); p <- paste(.s4_rd("paper", "exhibits.R"), collapse = "\n"); quoted <- union(named(grep("^[|] ([*]|the codebook )", g, value = TRUE)), all[vapply(all, function(r) grepl(sprintf("\"%s\"", r), p, fixed = TRUE), NA)]); expect_gte(length(intersect(quoted, mine)), 20L)
  left <- grep("^known_truth_|^stage2_dgp_summary$", setdiff(quoted, mine), value = TRUE, invert = TRUE); a <- grep("^Not among them are what was measured", g); expect_length(a, 1L); expect_setequal(left, setdiff(named(g[a:(a + 2L)]), mine)); expect_setequal(left, c("country_table_split", "sigma_cepii_check"))
  r <- function(f) .s4_js(f); expect_equal(r("sigma_order_census.json")$orders$cepii$new$est, r("sigma_cepii_check.json")$products$spearman, tolerance = 1e-5)          # "whose correlation is in sigma_order_census as well"
})

# --- 3. README --------------------------------------------------------------------------

test_that("README's sentence on the second run is what the record gives", {
  skip_if_not_installed("jsonlite"); b <- .s4_builder(); r <- function(moved, ...) list(record = "r", made = TRUE, values = 5L, moved = moved, ...); z <- function(says, ...) list(products = list(says = says, products = as.list(1:25)), records = list(...)); expect_identical(b$second_run_text(NULL), "")
  first <- " That has been done for the estimates of 25 products and for 2 records from BACI behind this page, the documents and the paper's tables. "; list <- "the [list](docs/results/second_run.md) "
  expect_identical(b$second_run_text(z("AS PUBLISHED", r(0L), r(0L))), paste0(first, "All of it came out as before; ", list, "has the details."))
  expect_identical(b$second_run_text(z("AS PUBLISHED", r(0L), r(3L))), paste0(first, "The estimates came out as published and 1 of the records as before; ", list, "says what moved in the other."))
  expect_identical(b$second_run_text(z("AS PUBLISHED", r(0L), r(3L, note = "x"))), paste0(first, "The estimates came out as published and 1 of the records as before; ", list, "says what moved in the other, and why."))
  expect_match(b$second_run_text(z("DIFFERS", r(0L), r(0L))), "The estimates came out not all as published and 2 of the records as before", fixed = TRUE)
  f <- file.path(.s4_root(), "results", "second_run.json"); top <- paste(.s4_rd("README.md")[1:25], collapse = "\n"); now <- if (file.exists(f)) b$second_run_text(.s4_js("second_run.json")) else ""; expect_true(grepl(paste0("[`docs/replication.md`](docs/replication.md) says how.", now, "\n\n[!["), top, fixed = TRUE))
})

test_that("the code is cited with the year of its release, everywhere", {
  d <- sub("^date-released: ", "", grep("^date-released: ", .s4_rd("CITATION.cff"), value = TRUE)); expect_match(d, "^[0-9]{4}-[0-9]{2}-[0-9]{2}$"); y <- substr(d, 1L, 4L); expect_true(any(.s4_rd("README.md") == sprintf("> impex-machina (%s). *trade-elasticities*, %s [Computer software].", y, sub("^version: ", "", grep("^version: ", .s4_rd("CITATION.cff"), value = TRUE)))))
  b <- strsplit(paste(.s4_rd("paper", "references.bib"), collapse = "\n"), "\n@", fixed = TRUE)[[1L]]; b <- grep("{impexmachina_code,", b, fixed = TRUE, value = TRUE); expect_length(b, 1L); expect_match(b, sprintf("year += [{]%s[}]", y)); expect_true(grepl(sprintf("the published programs (impex-machina %s)", y), paste(.s4_rd("docs", "ai_use.md"), collapse = " "), fixed = TRUE)); expect_true(any(startsWith(.s4_rd("docs", "releases.md"), sprintf("- **%s**, %s. ", sub("^version: ", "", grep("^version: ", .s4_rd("CITATION.cff"), value = TRUE)), d))))
})

# --- 4. the price record -----------------------------------------------------------------

test_that("a price record made since patch 0193 has all of its rows", {
  skip_if_not_installed("jsonlite"); z <- .s4_js("price_response_census_v0161.json"); md <- .s4_rd("docs", "results", "price_response_census_v0161.md"); again <- file.exists(file.path(.s4_root(), "results", "second_run.json")); if (again) expect_identical(z$meta$min_importers, 10L)          # the one of the second run has taken the first one's place
  expect_identical(vapply(z$products, function(x) x$lag, 0L), c(1L, 3L, 5L)); rows <- grep("^[|] [135] years? [|] .* of 1,240 [|]", md, value = TRUE); expect_length(rows, 3L); if (!is.null(z$meta$min_importers)) { for (x in z$products) expect_true(all(vapply(x, is.numeric, NA)), info = x$lag); expect_false(any(grepl("--|too few", rows))) }
  # the row for three years is what the products' own entries give, and the log quotes it
  m <- z$products[[2L]]; expect_length(z$by_product, m$products); two <- Filter(function(x) is.numeric(x$early) && is.numeric(x$late), z$by_product); expect_length(two, m$halves_products); get <- function(k) vapply(two, `[[`, 0, k); expect_equal(stats::cor(get("early"), get("late"), method = "spearman"), m$halves, tolerance = 1e-6); expect_equal(stats::median(vapply(z$by_product, `[[`, 0, "response")), m$median, tolerance = 1e-6)
  f <- function(k) formatC(m[[k]], digits = 2L, format = "f"); expect_true(grepl(sprintf("come back in the other half of the years at %s (%s to %s), so they are no candidate for ordering products, and go with the published gammas at %s (%s to %s)", f("halves"), f("halves_lo"), f("halves_hi"), f("with_published"), f("with_published_lo"), f("with_published_hi")), paste(.s4_rd("docs", "measurement_log.md"), collapse = "\n"), fixed = TRUE))
})
