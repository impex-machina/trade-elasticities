# ============================================================================
# test-known-truth-0124.R  (patch 0124, audit #8: reading R4 recorded)
#
#   1. R4's verdicts (between products "recovered", within them "partial") are
#      the card's (the README reads v0.16.0's settings since patch 0182);
#   2. the harness titles each report with the patch whose readings it holds.
# ============================================================================

.k24_root <- function() dirname(locate_source_dir())
.k24_json <- function(f) jsonlite::fromJSON(file.path(.k24_root(), "results", f), simplifyVector = FALSE)

test_that("the R4 record says what the card quotes, and the card carries it", {
  kts <- .k24_json("known_truth_structured.json"); expect_identical(kts$readings$R4a_between_goods$verdict, "recovered"); expect_identical(kts$readings$R4b_within_goods$verdict, "partial")
  card <- paste(readLines(file.path(.k24_root(), "docs", "hf_dataset_card.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_match(card, "patches 0122\u20130", fixed = TRUE)   # 0124; 0126 extended the range
  expect_match(card, "Differences between products are recovered; differences\nbetween importers within a product weakly", fixed = TRUE)
  expect_false(grepl("is\nbeing measured on structured synthetic panels", card, fixed = TRUE))
})

test_that("each known-truth report is titled with its own patch", {
  t22 <- readLines(file.path(.k24_root(), "docs", "results", "known_truth_stage2.md"), n = 1L, warn = FALSE, encoding = "UTF-8")
  t23 <- readLines(file.path(.k24_root(), "docs", "results", "known_truth_structured.md"), n = 1L, warn = FALSE, encoding = "UTF-8")
  expect_identical(sub("\r$", "", t22), "# Known-truth recovery of the shipped pipeline (patch 0122)")
  expect_identical(sub("\r$", "", t23), "# Known-truth recovery of the shipped pipeline (patch 0123)")
  src <- paste(readLines(file.path(.k24_root(), "validation", "known_truth_stage2.R"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_match(src, 'sprintf("# Known-truth recovery of the shipped pipeline (patch %s)", if (is.null(meta$patch)) "0122" else meta$patch)', fixed = TRUE)
})
