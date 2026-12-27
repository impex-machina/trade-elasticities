# ============================================================================
# test-commit-map-0185.R
#
# (patch 0185) The history was rewritten once, to take the two papers' PDFs and
# an email address out of every version. All commits up to patch 0184 have new
# hashes; docs/commit_map.csv translates the old ones, which records keep.
#
# Locks:
#   1. the table: 343 commits, whole hashes, none twice, and the first seven
#      characters are enough to look one up;
#   2. every git_rev in results/*.json from before 2026-12-27 is in the table or
#      named in docs/commit_map.md;
#   3. with the whole history at hand: the new hashes are in it, the old ones and
#      the two papers are not.
# ============================================================================

.cm_root <- function() dirname(locate_source_dir())
.cm_git <- function(...) { o <- suppressWarnings(tryCatch(system2("git", c("-C", shQuote(.cm_root()), ...), stdout = TRUE, stderr = FALSE), error = function(e) structure("", status = 1L))); if (is.null(attr(o, "status"))) as.character(o) else NULL }
.cm_whole <- function() identical(.cm_git("rev-parse", "--is-shallow-repository"), "false")
.cm_map <- function() utils::read.csv(file.path(.cm_root(), "docs", "commit_map.csv"), colClasses = "character")
.cm_revs <- function(before = "2026-12-27") {
  walk <- function(x) if (is.list(x)) c(if (is.character(x$git_rev) && is.character(x$timestamp) && substr(x$timestamp, 1L, 10L) < before) x$git_rev, unlist(lapply(unname(x), walk)))
  r <- unlist(lapply(list.files(file.path(.cm_root(), "results"), "\\.json$", full.names = TRUE), function(f) walk(jsonlite::read_json(f))))
  unique(unlist(regmatches(r, gregexpr("\\b[0-9a-f]{7,40}\\b", r))))
}

test_that("the table is complete and seven characters find a commit", {
  m <- .cm_map(); expect_identical(names(m), c("old", "new", "date")); expect_identical(nrow(m), 343L)
  expect_true(all(grepl("^[0-9a-f]{40}$", c(m$old, m$new)))); expect_false(anyDuplicated(substr(c(m$old, m$new), 1L, 7L)) > 0L)
  expect_true(all(grepl("^2026-(0[5-9]|1[0-2])-[0-3][0-9]$", m$date)))
})

test_that("the hashes that records keep can be looked up", {
  r <- .cm_revs(); expect_gt(length(r), 40L); known <- vapply(r, function(h) any(startsWith(.cm_map()$old, h)), NA)
  doc <- paste(readLines(file.path(.cm_root(), "docs", "commit_map.md"), warn = FALSE), collapse = "\n")
  expect_identical(r[!known & !vapply(r, function(h) grepl(paste0("`", substr(h, 1L, 7L), "`"), doc, fixed = TRUE), NA)], character(0))
})

test_that("this history is the rewritten one", {
  skip_if(!.cm_whole(), "needs the whole history"); m <- .cm_map(); h <- .cm_git("rev-list", "HEAD")
  expect_true(all(m$new %in% h)); expect_false(any(m$old %in% h), info = "an old clone: make a new one (docs/commit_map.md)")
  expect_identical(.cm_git("log", "--format=%h", "HEAD", "--", shQuote("docs/methodology/soderbery_2018.pdf"), shQuote("inst/grant_soderbery_2024_heteroskedastic_estimation.pdf")), character(0))
})
