# ============================================================================
# test-release-v0160-0182.R  (patch 0182, release v0.16.0: all of Stage 2 on
# annual x three-year moments, the ridge at the published balance, the search
# in ln gamma, one sigma per product)
#
# Locks:
#   1. the card: v0.16.0 on top with the numbers of its own records, <fill>
#      before the upload and the hub oid after, v0.15.0 pinned; only the top
#      entry may lack its revision; the two new files listed;
#   2. the records the card cites are in the repo, and the released table was
#      made under the settings the card names;
#   3. the manifest pins one tag and carries the two new files;
#   4. queue and note record the run.
# ============================================================================

.r160_root <- function() dirname(locate_source_dir())
.r160_rd <- function(...) paste(readLines(file.path(.r160_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
.r160_js <- function(f) jsonlite::fromJSON(file.path(.r160_root(), "results", f), simplifyVector = FALSE)
.r160_man <- function() utils::read.csv(file.path(.r160_root(), "data", "manifest.csv"), stringsAsFactors = FALSE)
.r160_here <- function() identical(unique(sub("^.*/resolve/([^/]+)/.*$", "\\1", .r160_man()$hf_url)), "v0.16.0")

test_that("the card: v0.16.0 on top with its records' numbers, v0.15.0 pinned, only the top entry may lack its revision", {
  skip_if_not_installed("jsonlite")
  card <- card_lines(.r160_root())
  hi <- grep("^> \\*\\*v[0-9]+\\.[0-9]+\\.[0-9]+ \\(", card); v16 <- hi[grepl("^> \\*\\*v0\\.16\\.0 \\(202[67]-[0-9-]+\\)\\.\\*\\*", card[hi])]; expect_length(v16, 1L)
  short <- paste(sub("^> ?", "", card[v16:(min(hi[hi > v16]) - 1L)]), collapse = " "); for (s in c("with one σ per product", "0.87 (0.66 under v0.15.0's settings)", "3.45 (2.68 in v0.15.0)", "f6989f1d15442b957a3d28e371854cf935dc6e08")) expect_true(grepl(s, short, fixed = TRUE), info = s)
  # patch 0210: short on the card, in full on the page of releases
  full <- which(startsWith(card, "> **v0.16.0 (2026-12-26), in full.**")); expect_length(full, 1L); e <- paste(sub("^> ?", "", card[full:(min(hi[hi > full]) - 1L)]), collapse = " ")
  for (s in c("`--stage2-moment-window 3`", "one σ per product", "`sigma_gamma`", "`updated_product`", "5.3 / (n + 5.3)", "`_sigma_by_product.csv`", "`_sigma_track.csv`", "0.017 (0.0085 in Stage 2a) instead of 0.1 and 0.05",
              "`--defaults-of v0.15.0`", "gate_v0160.md", "known_truth_release.md", "sigma_product_census_0180.md")) expect_true(grepl(s, e, fixed = TRUE), info = s)
  expect_match(e, "Data revision: `(<fill>|[0-9a-f]{40})`. \\*\\*v0\\.15\\.0 remains available pinned at revision `f6989f1d15442b957a3d28e371854cf935dc6e08`\\.\\*\\*")
  fills <- grep("Data revision: `<fill>`|`<fill>`", card); expect_lte(length(fills), 1L); if (length(fills)) expect_true(fills > hi[1] && fills < hi[2], info = "a <fill> outside the top entry")
  expect_match(gsub("\\s+", " ", paste(card, collapse = " ")), "Since v0.16.0 the published σ comes from these moments.", fixed = TRUE)
  skip_if(!.r160_here(), "a later release's tables are in results/")
  z <- .r160_js("stage2b_summary.json"); su <- z$sigma_update; pc <- function(x) sprintf("%.1f%%", 100 * x)
  for (s in c(sprintf("%.3f", su$level_sigma), sprintf("%.4f", z$gamma_median), sprintf("percentile %.2f to %.2f", su$product_sigma_p10, su$product_sigma_p90))) expect_true(grepl(s, e, fixed = TRUE), info = s)
  pv <- strsplit(grep("^\\| \\(a\\) \\|", strsplit(.r160_rd("docs", "results", "release_preview_v0160.md"), "\n")[[1]], value = TRUE)[1], " | ", fixed = TRUE)[[1]]; expect_true(grepl(sprintf("%s of rows are Tier 3", pv[7]), e, fixed = TRUE), info = pv[7])      # the same count for both releases
  w <- .r160_js("product_window_census.json")$reproducibility; expect_true(grepl(sprintf("correlate at %.2f for γ and %.2f for `opt_tariff`", w$gamma_median$spearman, w$opt_tariff_median$spearman), e, fixed = TRUE))
})

test_that("the records are in the repo, and the table was made under the settings the card names", {
  skip_if_not_installed("jsonlite"); ex <- function(...) expect_true(file.exists(file.path(.r160_root(), ...)), info = file.path(...))
  for (f in c("release_preview_v0160.csv", "sigma_update_sensitivity_census_v0160.md", "known_truth_release.md", "stage2_reliability_v0160_cfg.md")) ex("docs", "results", f)   # patch 0204: the gate and the table censuses of v0.16.0 are in the tag v0.17.0
  k <- .r160_js("known_truth_release.json"); expect_identical(unlist(k$meta$seeds), c(20261021L, 20261022L, 20261023L)); expect_length(k$runs, 9L)          # the record, not a stand-in for the layout
  skip_if(!.r160_here(), "a later release's tables are in results/")
  z <- .r160_js("stage2b_summary.json"); su <- z$sigma_update
  expect_identical(c(su$target, su$publish), c("level", "product")); expect_equal(c(su$moment_window, su$product_k, su$gamma_v_passes), c(3, 5.3, 1)); expect_equal(su$n_product + su$n_level, su$denominator)
  r <- z$gamma_v_refresh; expect_true(r$present); expect_equal(r$rule$until, 0.01); expect_equal(r$rule$cap, 12)
  readme <- .r160_rd("README.md"); expect_match(readme, "**the same for every importer** since v0.16.0", fixed = TRUE); expect_match(readme, sprintf("one number for every cell (%.3f)", su$level_sigma), fixed = TRUE)
})

test_that("the manifest: one tag, and the two files of the products' sigma", {
  m <- .r160_man(); expect_length(unique(sub("^.*/resolve/([^/]+)/.*$", "\\1", m$hf_url)), 1L); expect_true(all(grepl("^[0-9a-f]{64}$", m$sha256)))
  for (f in c("sigma_track.csv", "sigma_by_product.csv")) { i <- grep(paste0("stage2b/.*_", f, "$"), m$local_path); expect_length(i, 1L); expect_false(grepl("^0+$", m$sha256[i])); expect_gt(m$size_bytes[i], 0) }
  expect_match(.r160_rd("docs", "hf_dataset_card.md"), "| `stage2b/..._sigma_by_product.csv` | Per product: ", fixed = TRUE)
})

test_that("queue and note record the run", {
  q <- .r160_rd("docs", "measurement_log.md"); expect_match(q, "**Decision (2026-12-25): (a), as v0.16.0.**", fixed = TRUE); expect_match(q, "**Done -- release v0.16.0 (", fixed = TRUE)
  n <- .r160_rd("docs", "methodology", "stage2_country.md"); expect_match(n, "## The defaults since v0.16.0 (patch 0182)", fixed = TRUE); expect_match(n, "**On the full data** (`docs/results/gate_v0160.md`", fixed = TRUE)
})
