# ============================================================================
# test-no-personal-paths-0200.R
#
# (patch 0200) Records used to note the full path of the folder they were made
# in, and with it the name of whoever made them. They say "~" now, in every
# version of the history (docs/commit_map.md). Private words, such as a name or
# initials, are kept out by a list that stays on the computer.
#
# Locks:
#   1. what counts as a home folder (HOME_FOLDER, without_home());
#   2. no tracked file names one;
#   3. a run's summary, which is published, does not either;
#   4. scripts/check_private.R finds one in what is staged and in a commit
#      message, and so for the words in .git/info/private_words; --fix writes "~";
#   5. both hooks call it and stop the commit.
# The paths here are put together from pieces, so that this file has none.
# ============================================================================

.np_root <- function() dirname(locate_source_dir())
.np_env <- function() { e <- new.env(parent = globalenv()); for (f in c("R/utils_general.R", "scripts/check_private.R")) sys.source(file.path(.np_root(), f), envir = e); e }
.np_home <- function(sep = "\\", drive = "C:", users = "Users", who = "some.one") paste(drive, users, who, sep = sep)
.np_git <- function(d, ...) { o <- suppressWarnings(system2("git", c("-C", shQuote(d), "-c", "user.name=t", "-c", "user.email=t@example.org", "-c", "commit.gpgsign=false", ...), stdout = TRUE, stderr = TRUE)); structure(paste(o, collapse = "\n"), ok = is.null(attr(o, "status"))) }
.np_repo <- function() {
  d <- tempfile("np "); dir.create(file.path(d, "scripts", "hooks"), recursive = TRUE); dir.create(file.path(d, "R")); r <- .np_root()
  file.copy(file.path(r, "R", "utils_general.R"), file.path(d, "R")); file.copy(file.path(r, "scripts", "check_private.R"), file.path(d, "scripts")); for (h in c("pre-commit", "commit-msg")) file.copy(file.path(r, "scripts", "hooks", h), file.path(d, "scripts", "hooks"))
  .np_git(d, "init", "-q"); .np_git(d, "config", "core.autocrlf", "false"); .np_git(d, "add", "-A"); .np_git(d, "commit", "-q", "--no-verify", "-m", "start"); d
}
.np_put <- function(d, f, x) { dir.create(dirname(file.path(d, f)), recursive = TRUE, showWarnings = FALSE); con <- file(file.path(d, f), "wb"); writeLines(x, con, sep = "\n", useBytes = TRUE); close(con) }

test_that("a home folder is known in every spelling, and nothing else is", {
  e <- .np_env()
  for (p in c(.np_home(), .np_home("\\\\"), .np_home("/"), tolower(.np_home()), .np_home(who = "Some One"), .np_home("/", drive = ""), .np_home("/", drive = "/c"), .np_home("/", drive = "/mnt/c"), .np_home("/", drive = "", users = "home"), .np_home("/", drive = "file://", users = "home"))) {
    s <- if (grepl("\\\\", p, fixed = TRUE)) "\\\\" else if (grepl("\\", p, fixed = TRUE)) "\\" else "/"
    expect_identical(e$without_home(paste0("in `", p, s, "te_rc", s, "x.csv` and ", p, s, "y")), paste0("in `~", s, "te_rc", s, "x.csv` and ~", s, "y"), info = p)
    expect_identical(e$without_home(paste0('"', sub(" ", "", p), '"')), '"~"', info = p)
  }
  for (p in c("https://example.org/home/page", "https://example.org/users/page", "~/home/x", "C:/Users/<you>/x", "..\\te_rc\\x.csv", "home/x", "data/users/x", "a home / away game", NA)) expect_identical(e$without_home(p), as.character(p))
  expect_identical(e$cp_find(c("x", .np_home(), "a Private  Word here", "privateword"), "(?i)(?<![a-z0-9])(?:private\\s+word)(?![a-z0-9])"), c(NA, "a home folder", "a private word", NA))
})

test_that("no tracked file names a home folder", {
  skip_if(!isTRUE(attr(.np_git(.np_root(), "rev-parse"), "ok")), "needs git")
  expect_identical(.np_env()$cp_all(.np_root()), character(0), info = 'Rscript scripts/check_private.R --fix writes "~" for a home folder')
})

test_that("a run's summary does not say whose computer it ran on", {
  x <- paste(readLines(file.path(.np_root(), "R", "summary.R"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_match(x, "filepath          = without_home(cfg$filepath)", fixed = TRUE); expect_identical(lengths(regmatches(x, gregexpr("cfg$filepath", x, fixed = TRUE))), 2L)      # here and in parse_baci_source()
})

test_that("the check reads what is staged, a message, and this clone's private words", {
  skip_if(!nzchar(Sys.which("git")), "needs git"); e <- .np_env(); d <- .np_repo(); on.exit(unlink(d, recursive = TRUE), add = TRUE)
  expect_null(e$cp_words(d)); expect_identical(e$cp_staged(d), character(0)); expect_identical(e$cp_all(d), character(0))
  .np_put(d, "docs/a.md", c("one", "two", "three")); .np_git(d, "add", "-A"); .np_git(d, "commit", "-q", "--no-verify", "-m", "a")
  .np_put(d, "docs/a.md", c("one", paste("run:", .np_home()), "2 b", "three", "+++ x", .np_home("/", drive = "", users = "home"))); .np_put(d, "results/b.json", sprintf('{"run": "%s"}', .np_home("\\\\"))); .np_put(d, "c.txt", "said by jane DOE.")
  expect_identical(e$cp_staged(d), character(0)); .np_git(d, "add", "-A")                                                       # not staged: not in the commit
  want <- c("docs/a.md, line 2: a home folder", "docs/a.md, line 6: a home folder", "results/b.json, line 1: a home folder"); expect_identical(e$cp_staged(d), want)
  expect_identical(sort(e$cp_all(d)), sort(want))
  writeBin(charToRaw("\r\nJane Doe\r\n  x.y  \r\nJD\r\n"), file.path(d, ".git", "info", "private_words")); expect_identical(e$cp_staged(d), c("c.txt, line 1: a private word", want))
  expect_identical(which(!is.na(e$cp_find(c("JD's machine", "(JD, 2026)", "jd <- 1", "TE_JD_REPS", "JDK", "xJD", "Jane  doe", "X.Y", "xzy", "by JD"), e$cp_words(d)))), c(1L, 2L, 7L, 8L, 10L))                    # initials: in capitals only, and not inside a longer name
  .np_put(d, "docs/jane doe.md", c("janet doe, mjane doe, jane doer, xzy", "by X.Y")); .np_git(d, "add", "-A"); expect_identical(e$cp_staged(d)[1L], "the name of docs/jane doe.md: a private word"); expect_identical(grep("jane doe.md, line", e$cp_staged(d), value = TRUE), "docs/jane doe.md, line 2: a private word")
  expect_identical(sort(e$cp_fix(d)), c("docs/a.md", "results/b.json")); expect_identical(readLines(file.path(d, "docs", "a.md")), c("one", "run: ~", "2 b", "three", "+++ x", "~")); expect_identical(jsonlite::read_json(file.path(d, "results", "b.json"))$run, "~")
  .np_git(d, "add", "-A"); expect_identical(e$cp_staged(d), c("the name of docs/jane doe.md: a private word", "c.txt, line 1: a private word", "docs/jane doe.md, line 2: a private word")); expect_identical(e$cp_fix(d), character(0))
  .np_git(d, "commit", "-q", "--no-verify", "-m", "b"); .np_git(d, "rm", "-q", shQuote("docs/jane doe.md"), "c.txt"); expect_identical(e$cp_staged(d), character(0))                    # taking one out is no offence
})

test_that("both hooks run the check and stop the commit", {
  h <- function(f) paste(readLines(file.path(.np_root(), "scripts", "hooks", f), warn = FALSE), collapse = "\n")
  expect_match(h("pre-commit"), '"$RSCRIPT" scripts/check_private.R || {', fixed = TRUE); expect_lt(regexpr("scripts/check_private.R ||", h("pre-commit"), fixed = TRUE), regexpr("Skip gracefully", h("pre-commit"), fixed = TRUE))
  expect_match(h("commit-msg"), 'Rscript scripts/check_private.R --message "$1" || {', fixed = TRUE)
  skip_on_os("windows"); skip_if(!nzchar(Sys.which("git")) || !nzchar(Sys.which("bash")), "needs git and bash"); d <- .np_repo(); on.exit(unlink(d, recursive = TRUE), add = TRUE)
  old <- Sys.getenv("PATH"); on.exit(Sys.setenv(PATH = old), add = TRUE); Sys.setenv(PATH = paste(R.home("bin"), old, sep = .Platform$path.sep)); Sys.chmod(list.files(file.path(d, "scripts", "hooks"), full.names = TRUE), "755"); .np_git(d, "config", "core.hooksPath", "scripts/hooks")
  commit <- function(m) { .np_git(d, "add", "-A"); .np_git(d, "commit", "-q", "-m", shQuote(m)) }
  .np_put(d, "a.md", .np_home()); r <- commit("first"); expect_false(attr(r, "ok")); expect_match(r, "a.md, line 1: a home folder", fixed = TRUE); expect_no_match(r, "some.one", fixed = TRUE)
  .np_put(d, "a.md", "~"); r <- commit(paste("made in", .np_home("/"))); expect_false(attr(r, "ok")); expect_match(r, "the commit message, line 1: a home folder", fixed = TRUE)
  expect_true(attr(commit("made at home"), "ok")); expect_identical(as.character(.np_git(d, "log", "-1", "--format=%s")), "made at home")
})
