# ============================================================================
# test-package-snapshots-0186.R
#
# (patch 0186) renv.lock names dated snapshots of CRAN instead of the newest
# CRAN, so that renv::restore() installs the pinned versions, also years from
# now. With the newest CRAN, renv 1.2.2 took what a package needs from its
# newest version: a new installation got rlang 1.3.0 and S7 1.0.1 in place of
# the pinned versions and could fail at haven, as the GitHub test run did.
#
# Locks:
#   1. renv.lock names dated snapshots only;
#   2. the GitHub test run restores from them, on a fixed image;
#   3. its check of the installed versions passes on the pinned versions and
#      stops on another version or a missing package.
# ============================================================================

.ps_root <- function() dirname(locate_source_dir())
.ps_workflow <- function() readLines(file.path(.ps_root(), ".github", "workflows", "test.yml"), warn = FALSE)

test_that("renv.lock names dated snapshots only", {
  lock <- jsonlite::read_json(file.path(.ps_root(), "renv.lock")); repos <- lock$R$Repositories
  url <- vapply(repos, function(r) r$URL, ""); expect_gt(length(url), 0L)
  expect_match(url, "^https://packagemanager\\.posit\\.co/cran/[0-9]{4}-[0-9]{2}-[0-9]{2}$")
  expect_false(anyNA(as.Date(sub(".*/", "", url), "%Y-%m-%d")))
  named <- vapply(repos, function(r) r$Name, ""); expect_false(anyDuplicated(named) > 0L)
  expect_true(all(vapply(lock$Packages, function(p) p$Repository, "") %in% named))
})

test_that("the GitHub test run restores from those snapshots, on a fixed image", {
  code <- grep("^\\s*#", .ps_workflow(), value = TRUE, invert = TRUE)
  expect_length(grep("use-public-rspm: false", code, fixed = TRUE), 1L)
  expect_length(grep("RSPM:|REPOS_OVERRIDE|cloud\\.r-project|/latest", code), 0L)
  expect_match(grep("runs-on:", code, value = TRUE), "ubuntu-[0-9.]+$")
})

test_that("the run's version check stops on another version or a missing package", {
  yml <- .ps_workflow(); at <- grep("- name: Check that the installed packages are the pinned versions", yml, fixed = TRUE); expect_length(at, 1L)
  from <- at + which(grepl("^\\s+run: \\|$", yml[-seq_len(at)]))[1L]; to <- at + which(grepl("^\\s+shell: Rscript \\{0\\}$", yml[-seq_len(at)]))[1L]
  expect_gt(at, grep("setup-renv", yml, fixed = TRUE)); expect_lt(to, grep("Run testthat suite", yml, fixed = TRUE))
  check <- parse(text = yml[(from + 1L):(to - 1L)])
  run <- function(versions) {
    dir <- tempfile("lock"); dir.create(dir); old <- setwd(dir); on.exit({ setwd(old); unlink(dir, recursive = TRUE) })
    jsonlite::write_json(list(Packages = lapply(versions, function(v) list(Version = v))), "renv.lock", auto_unbox = TRUE)
    eval(check, new.env(parent = globalenv()))
  }
  have <- sapply(c("jsonlite", "testthat"), function(p) utils::packageDescription(p, fields = "Version"), simplify = FALSE)
  expect_output(run(have), "all 2 packages are the versions pinned in renv.lock", fixed = TRUE)
  expect_error(run(utils::modifyList(have, list(jsonlite = "0.0.1"))), paste0("jsonlite 0.0.1 (", have$jsonlite, ")"), fixed = TRUE)
  expect_error(run(c(have, list(notapackage0186 = "1.0"))), "notapackage0186 1.0 (not installed)", fixed = TRUE)
})
