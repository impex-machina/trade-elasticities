# ============================================================================
# test-audit8-0131.R  (patch 0131: the independent periods' level gap)
#
#   The README's product-table section states the independent periods' level
#   gap (results/product_window_census.json) as the scale of uncertainty for
#   the table's values, not the shared-prior halves' 0.2%; the card's v0.11.1
#   correction carries the result.
# ============================================================================

.a31_root <- function() dirname(locate_source_dir())

test_that("README: the independent periods' level gap, from the census the README is built from", {
  pw <- jsonlite::fromJSON(file.path(.a31_root(), "results", "product_window_census.json"), simplifyVector = FALSE); gr <- pw$reproducibility
  pc <- function(v) sprintf("%.0f%%", 100 * (exp(as.numeric(v)) - 1)); readme <- generated_docs_text(.a31_root())   # patch 0143: README.md + the long-form record
  expect_match(readme, sprintf("a product's median \u03b3 differs by a median of %s (%s at the 90th percentile) and its median `opt_tariff` by %s (%s)",
                               pc(gr$gamma_median$gap_median), pc(gr$gamma_median$gap_p90), pc(gr$opt_tariff_median$gap_median), pc(gr$opt_tariff_median$gap_p90)), fixed = TRUE)
  expect_match(readme, "its ranking of products is better supported than its levels", fixed = TRUE)
  expect_false(grepl("moves by a median 0.2%", readme, fixed = TRUE))
})

test_that("card: the v0.11.1 correction carries the independent result", {
  card <- paste(readLines(file.path(.a31_root(), "docs", "hf_dataset_card.md"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_match(card, "product medians correlate at 0.64 for \u03b3\n> and 0.76 for `opt_tariff`", fixed = TRUE)
  expect_match(card, "by a median of 25.5% for \u03b3 (94.9% at the 90th percentile) and 16.0% for `opt_tariff`", fixed = TRUE)
  expect_false(grepl("is reported in the README's product-table section", card, fixed = TRUE))
})
