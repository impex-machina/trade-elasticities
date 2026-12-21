# ============================================================================
# test-release-v0140-0171.R  (patch 0171, release v0.14.0: the gamma_V
# refreshes continued from v0.13.0's second refresh under the stop rule of
# patch 0169; the cap reached without the rule met; the product table's
# reproducibility rows re-measured; damping not adopted)
#
# Locks:
#   1. the card: v0.14.0 on top with the release numbers, <fill> before the
#      upload and the hub oid after, v0.13.0 pinned; only the top entry may
#      lack its revision;
#   2. once the manifest pins v0.14.0 (the release commit): every URL at that
#      tag; the records the README and the card cite are in the repo and say
#      what they say -- the gate, the full-data sensitivity census (the rule
#      NOT MET after 8 refreshes), the settling census (UNSETTLED, the
#      numbers the card quotes), the damping rehearsal (NOT ADOPTED), the
#      product census (publish, measured rather than carried) and the window
#      census (reproduces); the README and the record carry the v0.14.0
#      sentences;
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

test_that("the card: v0.14.0 on top with the release numbers, v0.13.0 pinned, only the top entry may lack its revision", {
  card <- readLines(file.path(.r140_root(), "docs", "hf_dataset_card.md"), warn = FALSE, encoding = "UTF-8")
  hi <- grep("^> \\*\\*v[0-9]+\\.[0-9]+\\.[0-9]+ \\(", card)
  expect_match(card[hi[1]], "^> \\*\\*v0\\.14\\.0 \\(2026-12-(2[1-9]|3[01])\\)\\.\\*\\*")
  entry <- paste(sub("^> ?", "", card[hi[1]:(hi[2] - 1L)]), collapse = " ")
  for (s in c("3.1, 2.2, 1.8, 1.6, 1.6 and 1.5%", "7.4, 5.5, 4.5, 4.1, 3.8 and 3.8%", "the rule was not met within the cap, so the eighth's table ships",
              "70,075", "91% are Tier 1", "1,138 of 1,240 goods", "87%", "only 34%", "`gamma_v_resid` above 0.01 marks them",
              "three of four runs but passed the same-point check in none", "1.00 for γ and 0.98 for `opt_tariff`", "at 0.63 and 0.73",
              "6,841,382 unchanged", "0.8983 → 0.8986", "678 → 668", "`--stage2b-refresh-from`", "unchanged byte for byte",
              "gate_v0140.md", "sigma_update_sensitivity_census_v0140.md", "refresh_settling_census_v0140.md", "refresh_damp_census.md",
              "product_window_census.md", "`_v0140`", "rc/v0.14.0rc1/out_S/"))
    expect_true(grepl(s, entry, fixed = TRUE), info = s)
  expect_match(entry, "Data revision: `(<fill>|[0-9a-f]{40})`. \\*\\*v0\\.13\\.0 remains available pinned at revision `38c7a786e4b9c4f201e41ed831fe3849a7138c9b`\\.\\*\\*")
  fills <- grep("Data revision: `<fill>`", card)
  expect_lte(length(fills), 1L)
  if (length(fills)) expect_true(fills > hi[1] && fills < hi[2], info = "a <fill> outside the top entry")
})

test_that("the release commit: every URL at v0.14.0; the cited records are in the repo and say what the documents say", {
  skip_if(!.r140_released(), sprintf("the manifest still pins %s; the v0.14.0 release commit brings the records", paste(.r140_tag(), collapse = ", ")))
  skip_if_not_installed("jsonlite")
  expect_identical(.r140_tag(), "v0.14.0")
  ex <- function(...) expect_true(file.exists(file.path(.r140_root(), ...)), info = file.path(...))
  for (f in c("gate_v0140.md", "sigma_update_sensitivity_census_v0140.md", "refresh_settling_census_v0140.md", "refresh_damp_census.md",
              "product_summary_census.md", "product_window_census.md", "stage2_shrinkage_census_v0140.md", "stage2b_convergence_census_v0140.md"))
    ex("docs", "results", f)
  for (f in c("sigma_update_sensitivity_census_v0140.json", "refresh_settling_census_v0140.json", "refresh_damp_census.json"))
    ex("results", f)
  j <- function(f) jsonlite::fromJSON(file.path(.r140_root(), "results", f), simplifyVector = FALSE)
  st <- j("refresh_settling_census_v0140.json")
  expect_identical(st$reading, "UNSETTLED"); expect_identical(st$last$refresh, 8L); expect_identical(st$last$movers, 70075L)
  expect_identical(st$last$goods, 1138L); expect_identical(st$last$goods_total, 1240L)
  pct <- function(x) round(100 * as.numeric(x))                                    # as the card and the README print them
  expect_identical(pct(st$last$tier1_share), 91); expect_identical(pct(st$last$back_share), 34); expect_identical(pct(st$last$reversed_share), 87)
  dm <- j("refresh_damp_census.json")
  expect_identical(dm$verdict$reading, "NOT ADOPTED"); expect_identical(dm$verdict$met, 3L); expect_identical(dm$verdict$same_point, 0L)
  su <- j("sigma_update_sensitivity_census_v0140.json")
  expect_identical(su$gamma_v_refresh$n_refresh, 8L); expect_identical(su$gamma_v_refresh$stop$reading, "NOT MET")
  ps <- j("product_summary_census.json")
  expect_identical(ps$reading, "publish"); expect_null(ps$meta$reproducibility_carried_from)
  r2 <- function(x) round(as.numeric(x), 2)
  expect_identical(r2(ps$odd_even$gamma_median$spearman), 1); expect_identical(r2(ps$odd_even$opt_tariff_median$spearman), 0.98)
  expect_identical(r2(ps$early_late$gamma_median$spearman), 0.63); expect_identical(r2(ps$early_late$opt_tariff_median$spearman), 0.73)
  expect_identical(j("product_window_census.json")$reading, "reproduces")
  expect_match(.r140_rd("docs", "results", "gate_v0140.md"), "published change +0.00%", fixed = TRUE)
  readme <- .r140_rd("README.md"); rec <- .r140_rd("docs", "known_limitations_record.md")
  expect_match(readme, "here the eighth, the cap, still did not meet it", fixed = TRUE)
  expect_match(readme, "The rows still moving at the end do not settle: of the 70,075 rows the eighth refresh moved by more than 1%", fixed = TRUE)
  expect_match(readme, "in this release the eighth still did not meet that rule", fixed = TRUE)
  expect_false(grepl("carried, not re-measured, to this table", readme, fixed = TRUE))   # the product rows are measured on this configuration
  expect_match(rec, "§12. The γ_V refreshes leave a tail that does not settle (since v0.14.0).", fixed = TRUE)
  expect_match(rec, "Damping the refreshes (patch 0170) met the rule on three of four 2% runs", fixed = TRUE)
})

test_that("the queue records v0.14.0 and the product rows' reading", {
  q <- .r140_rd("docs", "next_session_queue.md")
  expect_match(q, "**Done -- release v0.14.0 (2026-12-21, patch 0171):**", fixed = TRUE)
  expect_match(q, "**Reading of (b) -- 2026-12-21 (patch 0171):**", fixed = TRUE)
  expect_match(q, "by patch 0127's rule, publish", fixed = TRUE)
  expect_match(q, "by patch 0130's rule, reproduces", fixed = TRUE)
})
