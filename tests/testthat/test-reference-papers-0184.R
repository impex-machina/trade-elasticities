# ============================================================================
# test-reference-papers-0184.R
#
# (patch 0184) The PDFs of the two reference papers are in the project's private
# S3 bucket, not in this public repository.
#
# Locks:
#   1. neither paper is tracked, and Git ignores a PDF in either folder;
#   2. docs/methodology/reference_papers.md names both files with their place in
#      the bucket, their checksum and the published article's DOI;
#   3. README and notes point there and no longer to a file in the repository.
# ============================================================================

.rp_root <- function() dirname(locate_source_dir())
.rp_rd <- function(...) paste(readLines(file.path(.rp_root(), ...), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
.rp_git <- function(...) { o <- suppressWarnings(tryCatch(system2("git", c("-C", shQuote(.rp_root()), ...), stdout = TRUE, stderr = FALSE), error = function(e) structure("", status = 1L))); if (is.null(attr(o, "status"))) as.character(o) else NULL }

test_that("neither paper is tracked, and Git ignores a PDF in their folders", {
  skip_if(is.null(.rp_git("rev-parse", "HEAD")), "not a Git checkout")
  expect_identical(.rp_git("ls-files", shQuote("docs/methodology/*.pdf"), shQuote("inst/*.pdf"), shQuote("*soderbery*.pdf")), character(0))
  for (f in c("docs/methodology/soderbery_2018.pdf", "inst/grant_soderbery_2024_heteroskedastic_estimation.pdf")) expect_identical(.rp_git("check-ignore", f), f)
})

test_that("the papers' place, checksums and DOIs are on file; README and notes point there", {
  d <- .rp_rd("docs", "methodology", "reference_papers.md"); readme <- .rp_rd("README.md")
  for (f in c("soderbery_2018.pdf", "grant_soderbery_2024_heteroskedastic_estimation.pdf")) {
    expect_match(d, sprintf("\\| `%s` \\| [0-9]+ \\| `[0-9a-f]{64}` \\|", gsub(".", "\\.", f, fixed = TRUE))); expect_true(grepl(paste0("s3://trade-elast-baci-hs92-v202601-hs4/references/", f), d, fixed = TRUE), info = f)
    for (g in list(c("README.md"), c("README.template.md"), c("docs", "methodology", "eq11_sign_correction.md"))) expect_false(grepl(paste0("(inst|docs/methodology)/", f), do.call(.rp_rd, as.list(g))), info = paste(f, g[length(g)]))
  }
  for (k in c("https://doi.org/10.1016/j.jinteco.2018.04.008", "https://doi.org/10.1016/j.jinteco.2023.103817")) { expect_true(grepl(k, d, fixed = TRUE), info = k); expect_true(grepl(k, readme, fixed = TRUE), info = k) }
  expect_true(grepl("docs/methodology/reference_papers.md", readme, fixed = TRUE))
})
