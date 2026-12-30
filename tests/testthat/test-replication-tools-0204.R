# ============================================================================
# test-replication-tools-0204.R  (patch 0204)
#
# The scripts that docs/replication.md rests on: comparing a record with the
# committed one, from a run to the data files, and the runs on 2% of the products.
# test-runner-e2e-smoke.R runs the second on the pipeline's own output.
# ============================================================================

.rt4_root <- function() normalizePath(file.path(locate_source_dir(), ".."), winslash = "/")
.rt4_env <- function(f) { e <- new.env(); sys.source(file.path(.rt4_root(), "scripts", f), envir = e); e }

test_that("compare_record.R lists what moved and leaves out when and where a record was made", {
  k <- .rt4_env("compare_record.R"); J <- function(x) jsonlite::fromJSON(x, simplifyVector = FALSE)
  a <- J('{"meta": {"git_rev": "a", "minutes": 3}, "reading": "UNCLEAR", "x": 0.5, "rows": [{"k": "a", "v": 100}, {"k": "b", "v": 200}], "p": 1e-9, "none": null}')
  b <- J('{"meta": {"git_rev": "b", "minutes": 9}, "reading": "UNCLEAR", "x": 0.5002, "rows": [{"k": "a", "v": 100}, {"k": "b", "v": 200.1}], "p": 2e-9, "none": null}')
  m <- k$cmr_moved(a, b); expect_identical(nrow(m), 0L); expect_identical(attr(m, "values"), 8L)
  b$rows[[2]]$v <- 210; b$reading <- "BORNE OUT"; b$new <- 1; m <- k$cmr_moved(a, b); expect_setequal(m$at, c("rows[2]$v", "reading", "new")); expect_identical(m[m$at == "new", "old"], "nothing"); expect_identical(m$at[3L], "rows[2]$v")
  expect_identical(nrow(k$cmr_moved(a, b, 0.1)), 2L)
  x <- c("s,v", "a,1", "b,2"); y <- c("s,v", "a,1", "b,2.1"); m <- k$cmr_moved(k$cmr_parse(x, TRUE), k$cmr_parse(y, TRUE)); expect_identical(m$at, "v[2]"); expect_identical(attr(m, "values"), 4L)      # the validation tables
})

test_that("compare_record.R reads the committed version from Git and says by its exit status whether a number moved", {
  skip_if(Sys.which("git") == "" || !dir.exists(file.path(.rt4_root(), ".git")), "no Git history here"); rs <- file.path(R.home("bin"), "Rscript"); f <- "results/sigma_order_own.json"; old <- setwd(.rt4_root()); on.exit(setwd(old), add = TRUE)
  skip_if(length(suppressWarnings(system2("git", c("status", "--porcelain", "--", f), stdout = TRUE, stderr = FALSE))) > 0L, "the record is being changed")
  o <- suppressWarnings(system2(rs, c("--vanilla", "scripts/compare_record.R", f), stdout = TRUE, stderr = FALSE)); expect_null(attr(o, "status")); expect_match(paste(o, collapse = "\n"), "values agree (within 0.001)", fixed = TRUE)
  t <- tempfile(fileext = ".json"); on.exit(unlink(t), add = TRUE); x <- jsonlite::fromJSON(f, simplifyVector = FALSE); x$orders[[1L]] <- c(x$orders[[1L]], list(extra = 1)); jsonlite::write_json(x, t, auto_unbox = TRUE, digits = NA, null = "null")
  o <- suppressWarnings(system2(rs, c("--vanilla", "scripts/compare_record.R", f, "--with", shQuote(t)), stdout = TRUE, stderr = FALSE)); expect_identical(attr(o, "status"), 2L)
})

test_that("make_data_files.R makes every file of the manifest that comes from a run, and compares by key", {
  root <- .rt4_root(); k <- .rt4_env("make_data_files.R"); td <- tempfile("mdf_"); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE); P <- "baci_hs92_v202601_elast"
  file.create(file.path(td, paste0(P, "_regional_hs4_fixed_sigma", c("", "_sigmaupd1", "_sigmaupd2", "_sigmaupd10"), ".rds"))); p <- k$mdf_plan(td, P); expect_identical(p$from[grepl("regional", p$from)], paste0(P, "_regional_hs4_fixed_sigma_sigmaupd10.rds"))
  pq <- .rt4_env("export_parquet.R"); src <- sub("^data/derived/", "", pq$PQ_SOURCES); man <- data.table::fread(file.path(root, "data", "manifest.csv")); want <- sub("^data/derived/", "", man$local_path); want <- want[!startsWith(want, "validation/")]
  expect_setequal(unique(c(p$to, src, pq$pq_path(src))), want)
  a <- data.table::data.table(importer = c(1L, 1L, 2L), good = c("0101", "0102", "0101"), x = c(1, 2, 3), s = c("a", NA, "b")); b <- data.table::copy(a)[c(3, 1, 2)]; b$good <- as.integer(b$good); z <- k$mdf_compare(a, b); expect_identical(c(z$rows, z$only_a, z$only_b), c(3L, 0L, 0L)); expect_identical(z$columns$share, c(0, 0))
  b$x[2L] <- 1.01; b <- b[-3L]; z <- k$mdf_compare(a, b); expect_identical(c(z$rows, z$only_a, z$only_b), c(2L, 1L, 0L)); expect_equal(z$columns[column == "x", c(share, size)], c(0.5, 0.01 / 1.01), tolerance = 1e-8)
})

test_that("subsample_runs.R asks the runner and the readings for what they know", {
  root <- .rt4_root(); k <- .rt4_env("subsample_runs.R"); src <- function(...) paste(readLines(file.path(root, ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n"); cli <- src("R", "parse_cli.R")
  for (f in grep("^--", unlist(k$SSR_FLAGS), value = TRUE)) expect_true(grepl(paste0('"', f, '"'), cli, fixed = TRUE), info = f)
  r <- k$ssr_readings("out", "rec", "data/derived", "s1.rds"); expect_length(r, 7L)
  for (x in r) { t <- src(x$script); for (f in grep("^--", x$args, value = TRUE)) expect_true(grepl(f, t, fixed = TRUE), info = paste(x$script, f)); expect_true(all(x$needs %in% names(k$SSR_FLAGS)), info = x$name); expect_true(file.exists(file.path(root, "results", paste0(x$name, ".json"))), info = x$name) }
  expect_true(all(unlist(k$SSR_FROM) %in% names(k$SSR_FLAGS))); expect_identical(k$ssr_inputs("early", "out", "s1.rds"), list(from = NULL, to = NULL)); expect_length(k$ssr_inputs("odd", "out", "s1.rds")$from, 2L); expect_identical(k$ssr_inputs("full", "out", "s1.rds")$from, "s1.rds")
})

test_that("an earlier release's files go into a folder of their own, checked against its own manifest", {
  skip_if(!nzchar(Sys.which("git"))); skip_if_not_installed("openssl"); root <- normalizePath(file.path(locate_source_dir(), "..")); e <- new.env(); sys.source(file.path(root, "R", "load_outputs.R"), envir = e)
  repo <- tempfile("te_rel_"); dir.create(file.path(repo, "data"), recursive = TRUE); on.exit(unlink(repo, recursive = TRUE)); g <- function(...) system2("git", c("-C", shQuote(repo), "-c", "user.name=a", "-c", "user.email=a@example.org", "-c", "commit.gpgsign=false", "-c", "tag.gpgsign=false", "-c", "core.hooksPath=none", ...), stdout = FALSE, stderr = FALSE)
  old <- charToRaw("the old file"); sha <- function(b) unclass(as.character(openssl::sha256(b))); put <- function(b, rev) writeLines(c("local_path,hf_url,sha256", sprintf("data/derived/a/x.rds,https://example.org/resolve/%s/a/x.rds,%s", rev, sha(b))), file.path(repo, "data", "manifest.csv"))
  g("init", "-q"); put(old, "main"); g("add", "-A"); g("commit", "-q", "-m", "one"); g("tag", "v0.1.0"); put(charToRaw("the new file"), "v0.2.0"); g("commit", "-q", "-a", "-m", "two")
  f <- e$release_manifest("v0.1.0", repo); expect_identical(data.table::fread(f)$sha256, sha(old)); expect_error(e$release_manifest("v9.9.9", repo), "git fetch --tags"); expect_error(e$release_manifest("main; ls", repo), "not a release")
  url <- NULL; to <- file.path(repo, "te_v0.1.0"); suppressMessages(e$load_outputs(manifest_path = f, revision = "v0.1.0", dir = to, downloader = function(u, d, ...) { url <<- u; writeBin(old, d) }))
  expect_identical(url, "https://example.org/resolve/v0.1.0/a/x.rds"); expect_identical(readBin(file.path(to, "data", "derived", "a", "x.rds"), "raw", 100L), old); expect_false(file.exists(file.path(repo, "data", "derived")))
  expect_error(suppressMessages(e$load_outputs(manifest_path = f, dir = file.path(repo, "b"), downloader = function(u, d, ...) writeBin(charToRaw("another"), d))), "Checksum mismatch")
  run <- function(...) suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), c("--vanilla", "scripts/download_outputs.R", ...), stdout = TRUE, stderr = TRUE)); wd <- setwd(root); on.exit(setwd(wd), add = TRUE)
  expect_match(paste(run("--release", "v0.1.0"), collapse = " "), "--release needs --dir", fixed = TRUE); expect_match(paste(run("--release", "v0.1.0", "--dir", "x", "--manifest", "y"), collapse = " "), "already says which manifest", fixed = TRUE)
})
