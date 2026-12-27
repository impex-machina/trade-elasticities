# ============================================================================
# test-queue-0187.R
#
# (patch 0187) docs/next_session_queue.md went on saying "One change is queued:
# --stage2-sigma-update-scope 2a2b" after that had become the default and shipped
# with v0.13.0. The file now opens with what is open and what is queued.
#
# Locks:
#   1. a setting listed under "Queued now" is not the default already;
#   2. the steps the open questions point to are in the record;
#   3. while nothing is queued, no other document says that something is.
# ============================================================================

.qu_docs <- function(...) file.path(dirname(locate_source_dir()), "docs", ...)
.qu_read <- function(f) readLines(f, warn = FALSE, encoding = "UTF-8")
.qu_part <- function(x, head) {
  at <- which(x == paste("##", head)); stopifnot(length(at) == 1L); end <- c(grep("^## ", x), length(x) + 1L)
  trimws(paste(x[(at + 1L):(min(end[end > at]) - 1L)], collapse = " "))
}
# the `--flag value` settings of a text that a run has without being told
.qu_shipped <- function(text) {
  set <- gsub("`", "", unlist(regmatches(text, gregexpr("`--[a-z0-9-]+ [^`]+`", text))), fixed = TRUE)
  e <- new.env(parent = globalenv()); sys.source(file.path(locate_source_dir(), "parse_cli.R"), envir = e)
  opts <- e$parse_cli(c("--data", tempdir())); key <- gsub("-", "_", sub("^--(\\S+) .*$", "\\1", set)); val <- sub("^\\S+ +", "", set)
  set[vapply(seq_along(set), function(i) !is.null(opts[[key[i]]]) && identical(as.character(opts[[key[i]]]), val[i]), NA)]
}

test_that("a setting listed as queued is not the default already", {
  x <- .qu_read(.qu_docs("next_session_queue.md"))
  expect_equal(grep("^## ", x, value = TRUE), paste("##", c("Open questions", "Queued now", "Record")))
  expect_length(.qu_shipped(.qu_part(x, "Queued now")), 0L)
  # the opening this patch corrected, and a setting that is not the default
  expect_equal(.qu_shipped("One change is queued (below): `--stage2-sigma-update-scope 2a2b`."), "--stage2-sigma-update-scope 2a2b")
  expect_length(.qu_shipped("One change is queued: `--stage2-sigma-update-scope 2b`."), 0L)
})

test_that("the steps the open questions point to are in the record", {
  x <- .qu_read(.qu_docs("next_session_queue.md")); open <- .qu_part(x, "Open questions")
  to <- unlist(regmatches(open, gregexpr("\\(\\(e\\), steps? [0-9]+( and [0-9]+)?\\)", open))); expect_gt(length(to), 0L)
  for (n in unlist(regmatches(to, gregexpr("[0-9]+", to)))) expect_true(any(startsWith(x, paste0(n, ". *"))), info = paste("step", n))
  for (f in unlist(regmatches(open, gregexpr("docs/results/[A-Za-z0-9_]+\\.md", open)))) expect_true(file.exists(.qu_docs("..", f)), info = f)
})

test_that("no other document calls a change queued while the list is empty", {
  if (!startsWith(.qu_part(.qu_read(.qu_docs("next_session_queue.md")), "Queued now"), "Nothing.")) skip("a change is queued")
  for (f in list.files(.qu_docs("methodology"), "\\.md$", full.names = TRUE))
    expect_false(grepl("queued in `docs/next_session_queue.md`", paste(.qu_read(f), collapse = " "), fixed = TRUE), info = basename(f))
})
