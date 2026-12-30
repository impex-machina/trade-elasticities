# ============================================================================
# test-release-v0140-0171.R  (patch 0171, release v0.14.0: the gamma_V
# refreshes continued from v0.13.0's second refresh under the stop rule of
# patch 0169; the cap reached without the rule met; the product table's
# reproducibility rows re-measured; damping not adopted)
#
# Locks:
#   1. the card: the v0.14.0 entry with the release numbers and its data
#      revision, v0.13.0 pinned (since patch 0174 v0.15.0 sits above it; the
#      only-the-top-entry rule moved to the newest release's test);
#   2. once the manifest pins v0.14.0 or later: the v0.14.0 records the card
#      cites are in the repo and say what they say -- the gate, the full-data
#      sensitivity census (the rule NOT MET after 8 refreshes), the settling
#      census (UNSETTLED, the numbers the card quotes), the damping rehearsal
#      (NOT ADOPTED);
#   3. the queue records the release and the product rows' reading.
# ============================================================================

.r140_root <- function() dirname(locate_source_dir())
.r140_rd <- function(...) paste(readLines(file.path(.r140_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
.r140_tag <- function() {
  man <- utils::read.csv(file.path(.r140_root(), "data", "manifest.csv"), stringsAsFactors = FALSE)
  unique(sub("^.*/resolve/([^/]+)/.*$", "\\1", man$hf_url))
}
.r140_released <- function() {
  tg <- .r140_tag()
  length(tg) == 1L && sum(as.numeric(strsplit(sub("^v", "", tg), ".", fixed = TRUE)[[1]]) * c(1e6, 1e3, 1)) >= 14000
}

# (patch 0174) v0.15.0 sits above v0.14.0 since that release: the v0.14.0 entry is found by its version and
# must carry its data revision; the only-the-top-entry rule moved to the newest release's test
test_that("the card: the v0.14.0 entry with the release numbers and its data revision, v0.13.0 pinned", {
  card <- readLines(file.path(.r140_root(), "docs", "hf_dataset_card.md"), warn = FALSE, encoding = "UTF-8")
  hi <- grep("^> \\*\\*v[0-9]+\\.[0-9]+\\.[0-9]+ \\(", card)
  i0 <- grep("^> \\*\\*v0\\.14\\.0 \\(2026-12-(2[1-9]|3[01])\\)\\.\\*\\*", card)
  expect_length(i0, 1L)
  entry <- paste(sub("^> ?", "", card[i0:(hi[match(i0, hi) + 1L] - 1L)]), collapse = " ")
  for (s in c("3.1, 2.2, 1.8, 1.6, 1.6 and 1.5%", "7.4, 5.5, 4.5, 4.1, 3.8 and 3.8%", "the rule was not met within the cap, so the eighth's table ships",
              "70,075", "91% are Tier 1", "1,138 of 1,240 goods", "87%", "only 34%", "`gamma_v_resid` above 0.01 marks them",
              "three of four runs but passed the same-point check in none", "1.00 for γ and 0.98 for `opt_tariff`", "at 0.63 and 0.73",
              "6,841,382 unchanged", "0.8983 → 0.8986", "678 → 668", "`--stage2b-refresh-from`", "unchanged byte for byte",
              "gate_v0140.md", "sigma_update_sensitivity_census_v0140.md", "refresh_settling_census_v0140.md", "refresh_damp_census.md",
              "product_window_census.md", "`_v0140`", "rc/v0.14.0rc1/out_S/"))
    expect_true(grepl(s, entry, fixed = TRUE), info = s)
  expect_match(entry, "Data revision: `c1d2569a2d5b757a08d634fc0bb4f048f0ed2584`. \\*\\*v0\\.13\\.0 remains available pinned at revision `38c7a786e4b9c4f201e41ed831fe3849a7138c9b`\\.\\*\\*")
})

test_that("the rehearsal of the damped refreshes says what the card says (patch 0204: v0.14.0's own records are in the tag v0.17.0)", {
  skip_if_not_installed("jsonlite"); expect_true(file.exists(file.path(.r140_root(), "docs", "results", "refresh_damp_census.md")))
  dm <- jsonlite::fromJSON(file.path(.r140_root(), "results", "refresh_damp_census.json"), simplifyVector = FALSE)
  expect_identical(dm$verdict$reading, "NOT ADOPTED"); expect_identical(dm$verdict$met, 3L); expect_identical(dm$verdict$same_point, 0L)
})

# (patch 0174) the product censuses, the README and the record are rewritten by every release: they carry
# v0.14.0's numbers only while the manifest pins v0.14.0
test_that("the queue records v0.14.0 and the product rows' reading", {
  q <- .r140_rd("docs", "next_session_queue.md")
  expect_match(q, "**Done -- release v0.14.0 (2026-12-21, patch 0171):**", fixed = TRUE)
  expect_match(q, "**Reading of (b) -- 2026-12-21 (patch 0171):**", fixed = TRUE)
  expect_match(q, "by patch 0127's rule, publish", fixed = TRUE)
  expect_match(q, "by patch 0130's rule, reproduces", fixed = TRUE)
})
