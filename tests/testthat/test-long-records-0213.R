# Patch 0213: on Windows R cuts the lines that it reads from a program at 8,095 bytes. A
# record written as one long line then came back from `git show` with a break in the middle
# of a number, and scripts/second_run.R stopped there after an hour and a half. cmr_git()
# (scripts/compare_record.R) reads Git's version through a file instead.

.lr_root <- function() { for (p in c(".", "..", "../..")) if (file.exists(file.path(p, "scripts", "compare_record.R"))) return(normalizePath(p)); skip("repository root not found") }
# system2() as on Windows
.lr_cut <- function(x, at = 8095L) unlist(lapply(x, function(s) { b <- charToRaw(s); if (length(b) <= at) s else vapply(split(b, (seq_along(b) - 1L) %/% at), rawToChar, "") }), use.names = FALSE)
.lr_windows <- function(command, args = character(), stdout = "", stderr = "", ...) { r <- base::system2(command, args, stdout = stdout, stderr = stderr, ...); if (isTRUE(stdout) && is.character(r)) .lr_cut(r) else r }

test_that("a record of one long line comes from Git in one piece, also where R cuts what a program prints", {
  skip_if_not(nzchar(Sys.which("git"))); skip_if_not_installed("jsonlite"); root <- .lr_root(); old <- setwd(root); on.exit(setwd(old)); f <- "results/sigma_line_census_v0170.json"
  skip_if(!identical(suppressWarnings(system2("git", c("cat-file", "-e", paste0("HEAD:", f)), stdout = FALSE, stderr = FALSE)), 0L), "not a checkout with this record"); e <- new.env(); sys.source(file.path("scripts", "compare_record.R"), envir = e); e$system2 <- .lr_windows
  x <- e$cmr_git("HEAD", f); expect_gt(max(nchar(x, "bytes")), 8095); a <- e$cmr_parse(x); expect_gt(length(e$cmr_leaves(a)), 20000L)
  raw <- .lr_windows("git", c("show", paste0("HEAD:", f)), stdout = TRUE); expect_gt(length(raw), length(x)); expect_error(e$cmr_parse(raw), "invalid char")          # the way it was
  expect_identical(e$cmr_git("HEAD", gsub("/", "\\", f, fixed = TRUE)), x); expect_error(e$cmr_git("HEAD", "results/no_such_record.json"), "Git has no results/no_such_record.json at HEAD")
})

test_that("no script reads a file's content from Git's output, but for the manifest, whose lines are short", {
  root <- .lr_root(); f <- list.files(file.path(root, c("scripts", "analysis", "validation", "R", "paper")), "[.]R$", full.names = TRUE, recursive = TRUE); expect_gt(length(f), 100L)
  hit <- vapply(f, function(p) any(grepl("\"show\"", l <- readLines(p, warn = FALSE, encoding = "UTF-8"), fixed = TRUE) & grepl("stdout = TRUE", l, fixed = TRUE)), TRUE); expect_identical(basename(f[hit]), "load_outputs.R")
  expect_lt(max(nchar(readLines(file.path(root, "data", "manifest.csv"), warn = FALSE), "bytes")), 8095)
  s <- readLines(file.path(root, "scripts", "second_run.R"), warn = FALSE, encoding = "UTF-8"); expect_false(any(grepl("git(\"show\"", s, fixed = TRUE))); expect_true(any(grepl("cmr$cmr_git(\"HEAD\"", s, fixed = TRUE)))
})
