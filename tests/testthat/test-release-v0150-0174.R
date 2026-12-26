# ============================================================================
# test-release-v0150-0174.R  (patch 0174, release v0.15.0: the gamma_V
# refreshes with the sticky lookup of patches 0172-0173, continued from
# v0.13.0's second refresh; the cap reached without the stop rule met, the
# tail about half v0.14.0's; the product table's reproducibility rows
# re-measured on the sticky 2% runs)
#
# Locks:
#   1. the card: the v0.15.0 entry with the release numbers and its data
#      revision, v0.14.0 pinned (the top entry is the newest release's test's);
#   2. once the manifest pins v0.15.0 or later: the v0.15.0 records the card
#      cites are in the repo and say what they say -- the gate, the
#      full-data sensitivity census (NOT MET after 8 refreshes), the
#      settling census (UNSETTLED, the numbers the card quotes), the tail
#      census (SMOOTH), the six table censuses;
#   3. the queue records the release and the run's reading.
# ============================================================================

.r150_root <- function() dirname(locate_source_dir())
.r150_rd <- function(...) paste(readLines(file.path(.r150_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
.r150_tag <- function() {
  man <- utils::read.csv(file.path(.r150_root(), "data", "manifest.csv"), stringsAsFactors = FALSE)
  unique(sub("^.*/resolve/([^/]+)/.*$", "\\1", man$hf_url))
}
.r150_released <- function() {
  tg <- .r150_tag()
  length(tg) == 1L && sum(as.numeric(strsplit(sub("^v", "", tg), ".", fixed = TRUE)[[1]]) * c(1e6, 1e3, 1)) >= 15000
}

test_that("the card: the v0.15.0 entry with the release numbers and its data revision, v0.14.0 pinned", {
  card <- readLines(file.path(.r150_root(), "docs", "hf_dataset_card.md"), warn = FALSE, encoding = "UTF-8")
  hi <- grep("^> \\*\\*v[0-9]+\\.[0-9]+\\.[0-9]+ \\(", card)
  v15 <- hi[grepl("^> \\*\\*v0\\.15\\.0 \\(2026-12-22\\)\\.\\*\\*", card[hi])]; expect_length(v15, 1L)
  entry <- paste(sub("^> ?", "", card[v15:(min(hi[hi > v15]) - 1L)]), collapse = " ")
  for (s in c("the sticky exporter γ_V lookup (patches 0172–0173, the default since 0173)", "`--stage2-gamma-v-refresh-no-sticky` restores v0.14.0's lookup",
              "met the stop rule in three and left the product table the same in all four", "`--stage2b-refresh-from`", "unchanged byte for byte",
              "2.9, 1.9, 1.3, 1.1, 0.9 and 0.8%", "6.9, 4.4, 2.8, 2.2, 1.7 and 1.5%", "3.1, 2.2, 1.8, 1.6, 1.6 and 1.5%; 7.4, 5.5, 4.5, 4.1, 3.8 and 3.8%",
              "the rule was not met within the cap and the eighth's table ships", "9,081–12,124", "4,995,296", "0.84% moved",
              "reads SMOOTH", "0.2% of the eighth refresh's movers", "against 39.9% in v0.14.0", "81 lookup rows switched, against 17,102",
              "37,470", "(v0.14.0: 70,075)", "87% of those", "46% were back within 1%", "`gamma_v_resid` above 0.01 marks",
              "1.00 for γ and 0.98 for `opt_tariff`", "at 0.63 and 0.73", "6,841,382 unchanged", "0.8986 → 0.8985", "668 → 659",
              "gate_v0150.md", "sigma_update_sensitivity_census_v0150.md", "refresh_settling_census_v0150.md", "refresh_tail_census_v0150.md",
              "refresh_sticky_census.md", "`_v0150`", "rc/v0.15.0rc1/out_T/"))
    expect_true(grepl(s, entry, fixed = TRUE), info = s)
  expect_match(entry, "Data revision: `f6989f1d15442b957a3d28e371854cf935dc6e08`. \\*\\*v0\\.14\\.0 remains available pinned at revision `c1d2569a2d5b757a08d634fc0bb4f048f0ed2584`\\.\\*\\*")
})

test_that("the v0.15.0 records are in the repo and say what the card says", {
  skip_if(!.r150_released(), sprintf("the manifest still pins %s; the v0.15.0 release commit brings the records", paste(.r150_tag(), collapse = ", ")))
  skip_if_not_installed("jsonlite")
  ex <- function(...) expect_true(file.exists(file.path(.r150_root(), ...)), info = file.path(...))
  for (f in c("gate_v0150.md", "sigma_update_sensitivity_census_v0150.md", "refresh_settling_census_v0150.md", "refresh_tail_census_v0150.md",
              "stage2_shrinkage_census_v0150.md", "stage2b_convergence_census_v0150.md", "sigma_fallback_hierarchy_census_v0150.md",
              "pole_na_se_census_v0150.md", "stage2_fallback_census_v0150.md", "stage2a_handoff_census_v0150.md"))
    ex("docs", "results", f)
  for (f in c("sigma_update_sensitivity_census_v0150.json", "refresh_settling_census_v0150.json", "refresh_tail_census_v0150.json"))
    ex("results", f)
  j <- function(f) jsonlite::fromJSON(file.path(.r150_root(), "results", f), simplifyVector = FALSE)
  st <- j("refresh_settling_census_v0150.json")
  expect_identical(st$reading, "UNSETTLED"); expect_identical(st$last$refresh, 8L); expect_identical(st$last$movers, 37470L)
  pct <- function(x) round(100 * as.numeric(x))                                    # as the card and the README print them
  expect_identical(pct(st$last$back_share), 46); expect_identical(pct(st$last$reversed_share), 87)
  tc <- j("refresh_tail_census_v0150.json")
  expect_length(tc$runs, 1L); expect_identical(tc$runs[[1]]$reading, "SMOOTH")
  su <- j("sigma_update_sensitivity_census_v0150.json")
  expect_identical(su$gamma_v_refresh$n_refresh, 8L); expect_identical(su$gamma_v_refresh$stop$reading, "NOT MET")
  expect_match(.r150_rd("docs", "results", "gate_v0150.md"), "published change +0.00%", fixed = TRUE)
})

test_that("the queue records v0.15.0 and the run's reading; the note the full data", {
  q <- .r150_rd("docs", "next_session_queue.md")
  expect_match(q, "**Done -- release v0.15.0 (2026-12-22, patch 0174):**", fixed = TRUE)
  expect_match(q, "**Reading of the v0.15.0 run -- 2026-12-22 (patch 0174): SHIP.**", fixed = TRUE)
  expect_match(q, "but under v0.14.0's eighth on both -- so v0.15.0 ships refresh 8's table", fixed = TRUE)
  expect_match(q, "**Proposed by fresh-eyes audit #11 (2026-11-09) -- all measured or decided since, in patches 0165-0167 (below):**", fixed = TRUE)
  expect_false(grepl("decisions pending -- none is adopted", q, fixed = TRUE))
  expect_match(q, "The v0.15.0 run showed it (patch 0174, reading below)", fixed = TRUE)
  expect_match(.r150_rd("docs", "methodology", "stage2_country.md"), "On the full data (v0.15.0, patch 0174) it did not meet the rule either, but it halved the tail", fixed = TRUE)
})
