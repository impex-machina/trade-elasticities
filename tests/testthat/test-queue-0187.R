# ============================================================================
# test-queue-0187.R
#
# (patch 0187) docs/measurement_log.md went on saying "One change is queued:
# --stage2-sigma-update-scope 2a2b" after that had become the default and shipped
# with v0.13.0. Since patch 0210 it is a log of measurements and has no list of
# queued changes.
#
# Locks:
#   1. its parts, and that nothing in the texts calls a change queued;
#   2. the steps the open questions point to are in the record.
# ============================================================================

.qu_docs <- function(...) file.path(dirname(locate_source_dir()), "docs", ...)
.qu_read <- function(f) readLines(f, warn = FALSE, encoding = "UTF-8")
.qu_part <- function(x, head) {
  at <- which(x == paste("##", head)); stopifnot(length(at) == 1L); end <- c(grep("^## ", x), length(x) + 1L)
  trimws(paste(x[(at + 1L):(min(end[end > at]) - 1L)], collapse = " "))
}
test_that("the log has its parts, and no text calls a change queued", {
  x <- .qu_read(.qu_docs("measurement_log.md")); expect_equal(grep("^## ", x, value = TRUE), paste("##", c("The rules at a glance", "Open questions", "Record")))
  for (f in c(.qu_docs("measurement_log.md"), list.files(.qu_docs("methodology"), "\\.md$", full.names = TRUE))) for (k in c("queued in `docs/measurement_log.md`", "Queued now", "One change is queued:"))
    expect_false(grepl(k, sub("(?s)\n## Record\n.*$", "", paste(.qu_read(f), collapse = "\n"), perl = TRUE), fixed = TRUE), info = paste(basename(f), k))
})

test_that("the steps the open questions point to are in the record", {
  x <- .qu_read(.qu_docs("measurement_log.md")); open <- .qu_part(x, "Open questions")
  to <- unlist(regmatches(open, gregexpr("\\(\\(e\\), steps? [0-9]+( and [0-9]+)?\\)", open))); expect_gt(length(to), 0L)
  for (n in unlist(regmatches(to, gregexpr("[0-9]+", to)))) expect_true(any(startsWith(x, paste0(n, ". *"))), info = paste("step", n))
  for (f in unlist(regmatches(open, gregexpr("docs/results/[A-Za-z0-9_]+\\.md", open)))) expect_true(file.exists(.qu_docs("..", f)), info = f)
})
