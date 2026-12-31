# ============================================================================
# test-readme-record-split.R  (patch 0143, fresh-eyes audit #9)
#
# The README's Known limitations are the short form; the long form -- the same
# bullets with every measurement and release note, as README.md carried them
# through patch 0142 -- is docs/known_limitations_record.md, rendered by
# scripts/build_readme.R from docs/known_limitations_record.template.md with
# the same environment and under the same lock (hook + CI compare both). Locks:
#   1. both generated files match a fresh build (the lock, in-suite);
#   2. the record carries its numbered sections -- eleven, and since v0.14.0 a
#      twelfth on the gamma_V refreshes' unsettled tail (patch 0171), present
#      only when that release's census is; a thirteenth since v0.16.0 and a
#      fourteenth since patch 0193 -- numbered without gaps, and the
#      clause-generated bullets, and nothing rendered contains a leftover
#      placeholder;
#   3. the README's section is short, links to the record, and keeps the
#      current headline numbers;
#   4. the hook, the CI step and the e2e smoke test know the second output, and
#      since patch 0210 the third, docs/codebook.md.
# ============================================================================

.rs_root <- function() dirname(locate_source_dir())

.rs_build <- function(root) {
  out <- tempfile(fileext = ".md"); rec <- tempfile(fileext = ".md"); cb <- tempfile(fileext = ".md")
  old <- setwd(root); on.exit(setwd(old), add = TRUE)
  prev <- Sys.getenv(c("README_BUILD_OUTPUT", "README_RECORD_BUILD_OUTPUT", "README_CODEBOOK_BUILD_OUTPUT"), unset = NA)
  Sys.setenv(README_BUILD_OUTPUT = out, README_RECORD_BUILD_OUTPUT = rec, README_CODEBOOK_BUILD_OUTPUT = cb)
  on.exit({ for (i in 1:3) if (is.na(prev[i])) Sys.unsetenv(names(prev)[i]) else do.call(Sys.setenv, as.list(prev[i])) }, add = TRUE)
  rs <- file.path(R.home("bin"), "Rscript")
  st <- system2(rs, "scripts/build_readme.R", stdout = TRUE, stderr = TRUE)
  list(status = attr(st, "status") %||% 0L, out = out, rec = rec, cb = cb, log = st)
}

.rs_norm <- function(path) paste(gsub("\r$", "", readLines(path, warn = FALSE, encoding = "UTF-8")), collapse = "\n")

test_that("README.md, docs/known_limitations_record.md and docs/codebook.md match a fresh build", {
  skip_if_not_installed("glue"); skip_if_not_installed("jsonlite")
  root <- .rs_root()
  b <- .rs_build(root)
  expect_equal(b$status, 0L, info = paste(utils::tail(b$log, 10), collapse = "\n"))
  expect_identical(.rs_norm(b$out), .rs_norm(file.path(root, "README.md")))
  expect_identical(.rs_norm(b$rec), .rs_norm(file.path(root, "docs", "known_limitations_record.md")))
  expect_identical(.rs_norm(b$cb), .rs_norm(file.path(root, "docs", "codebook.md")))
})

test_that("the record is complete and placeholder-free", {
  root <- .rs_root()
  rec <- readLines(file.path(root, "docs", "known_limitations_record.md"), warn = FALSE, encoding = "UTF-8")
  expect_false(any(grepl("{{", rec, fixed = TRUE)))
  expect_true(any(grepl("^# Known limitations", rec)))
  expect_true(any(grepl("GENERATED FILE", rec, fixed = TRUE)))
  secs <- grep("^- \\*\\*\u00a7[0-9]+\\. ", rec, value = TRUE)
  # patch 0171: section 12 when the refreshes did not settle; patch 0182: section 13, the moments, the ridge and one sigma per product; patch 0193: section 14, the level of gamma; patch 0197: section 15, the level of sigma
  nr <- as.integer(sub("^- \\*\\*\u00a7([0-9]+)\\. .*$", "\\1", secs)); expect_true(identical(nr, 1:15) || identical(nr, c(1:11, 13:15)))
  expect_match(secs[nr == 13L], "\u00a713. Since v0.16.0: moments without the one-off error, a ridge to match, and one \u03c3 per product.", fixed = TRUE)
  expect_match(secs[nr == 14L], "\u00a714. The level of \u03b3, against what prices show.", fixed = TRUE)
  expect_match(secs[nr == 15L], "\u00a715. The level of \u03c3 and the products' order.", fixed = TRUE)
  # the clause-generated bullets the README cites by name
  expect_true(any(grepl("^- \\*\\*Stage 1's Step-2 route overstates", rec)))
  expect_true(any(grepl("^- \\*\\*A ridge that does not scale with price volatility", rec)))
  # signature long-form sentences the README no longer carries
  txt <- paste(rec, collapse = "\n")
  expect_true(grepl("The Broda\u2013Weinstein row weights are not fn. 14 as printed", txt, fixed = TRUE))
  if (!12L %in% nr) expect_true(grepl("Number 12 is not in use: it was a limitation that this release no longer has.", txt, fixed = TRUE))          # patch 0210
  expect_true(grepl("docs/releases.md", txt, fixed = TRUE))
})

test_that("the README's Known limitations are the short form and point to the record", {
  root <- .rs_root()
  readme <- readLines(file.path(root, "README.md"), warn = FALSE, encoding = "UTF-8")
  i0 <- grep("^## Known limitations", readme); i1 <- grep("^## License", readme)
  expect_length(i0, 1L); expect_length(i1, 1L); expect_lt(i0, i1)
  sec <- readme[i0:(i1 - 1L)]
  words <- sum(lengths(strsplit(sec[nzchar(sec)], "\\s+")))
  expect_lt(words, 1550L)                                  # the long form ran to ~2,900 words through patch 0142; 1,400 until patch 0197 added a limitation
  txt <- paste(sec, collapse = "\n")
  expect_true(grepl("[`docs/known_limitations_record.md`](docs/known_limitations_record.md)", txt, fixed = TRUE))
  expect_true(grepl("The result is \u03c3 by product, for comparing products.", txt, fixed = TRUE))          # patch 0196: the supply side is in a file of its own; patch 0198: trade bears out the differences between products, not the level
  for (phrase in c("\u03c3 is one number per product", "read `gamma_se` as a lower bound", "(record \u00a7"))
    expect_true(grepl(phrase, txt, fixed = TRUE), info = phrase)
  expect_false(grepl("{{", txt, fixed = TRUE))
  bullets <- grep("^- \\*\\*", sec, value = TRUE)
  expect_length(bullets, 11L)                              # patch 0193: the level of gamma, first; patch 0197: the level of sigma, second
})

test_that("the hook, the CI step and the e2e smoke test build the record too", {
  root <- .rs_root()
  hook <- paste(readLines(file.path(root, "scripts", "hooks", "pre-commit"), warn = FALSE), collapse = "\n")
  ci   <- paste(readLines(file.path(root, ".github", "workflows", "test.yml"), warn = FALSE), collapse = "\n")
  e2e  <- paste(readLines(file.path(root, "tests", "testthat", "test-runner-e2e-smoke.R"), warn = FALSE), collapse = "\n")
  for (txt in list(hook, ci, e2e)) for (k in c("README_RECORD_BUILD_OUTPUT", "README_CODEBOOK_BUILD_OUTPUT")) expect_true(grepl(k, txt, fixed = TRUE), info = k)
  expect_true(grepl("docs/known_limitations_record.md", ci, fixed = TRUE))
  tpl <- paste(readLines(file.path(root, "scripts", "build_readme.R"), warn = FALSE), collapse = "\n")
  expect_true(grepl("RECORD_TEMPLATE_PATH <- \"docs/known_limitations_record.template.md\"", tpl, fixed = TRUE))
})
