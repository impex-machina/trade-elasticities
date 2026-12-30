#!/usr/bin/env Rscript
# ===========================================================================
# scripts/check_private.R  (patch 0200)
#
# Keeps two things out of this public repository:
#   * home folders. A record that names the folder it was made in names the person
#     whose computer that was. Records say "~" instead (without_home(), R/utils_general.R);
#   * the words in .git/info/private_words, one per line, for instance a name.
#     Git never commits or pushes what lies in .git, so that list stays on the
#     computer. Whole words count, in any case; initials (capitals only) count
#     in capitals only.
#
#   Rscript scripts/check_private.R                  what is staged: added lines, file names (scripts/hooks/pre-commit)
#   Rscript scripts/check_private.R --message FILE   a commit message (scripts/hooks/commit-msg)
#   Rscript scripts/check_private.R --all            every tracked file
#   Rscript scripts/check_private.R --fix            writes "~" for home folders in files that are new or changed
#
# It ends with status 1 if it finds something, and says where but not what.
# ===========================================================================

.cp_git <- function(root, ...) {
  o <- suppressWarnings(system2("git", c("-C", shQuote(root), "-c", "core.quotePath=false", ...), stdout = TRUE, stderr = FALSE))
  if (!is.null(attr(o, "status"))) stop("git ", ..1, " failed in ", root, call. = FALSE); o
}

#' The private words of this clone, one pattern each, or NULL if it has none.
cp_words <- function(root) {
  f <- .cp_git(root, "rev-parse", "--git-path", "info/private_words")[1L]; if (!grepl("^(/|[A-Za-z]:)", f)) f <- file.path(root, f); if (!file.exists(f)) return(NULL)
  w <- trimws(readLines(f, warn = FALSE, encoding = "UTF-8")); w <- w[nzchar(w)]; if (!length(w)) return(NULL)
  p <- gsub("\\s+", "\\\\s+", gsub("([][{}()+*^$|\\\\?.])", "\\\\\\1", w)); caps <- grepl("^[A-Z]+$", w)
  paste0(ifelse(caps, "(?<![A-Za-z0-9_])", "(?i)(?<![a-z0-9])"), p, ifelse(caps, "(?![A-Za-z0-9_])", "(?![a-z0-9])"))
}

#' What is private in each of `x`: "a home folder", "a private word" or NA.
cp_find <- function(x, words = NULL) {
  hit <- function(p) { h <- logical(length(x)); for (q in p) h <- h | grepl(q, x, perl = TRUE, useBytes = TRUE); h }
  ifelse(hit(HOME_FOLDER), "a home folder", ifelse(hit(words), "a private word", NA_character_))
}

.cp_report <- function(where, what) paste0(where, ": ", what)[!is.na(what)]

#' Places in what is staged: the names of the files, and the lines the commit adds.
cp_staged <- function(root) {
  w <- cp_words(root); o <- c("--cached", "--no-renames", "--diff-filter=d"); f <- .cp_git(root, "diff", o, "--name-only"); d <- .cp_git(root, "diff", o, "-U0", "--no-color", "--no-ext-diff")
  names <- .cp_report(paste("the name of", f), cp_find(f, w)); if (!length(d)) return(names)
  file <- cumsum(grepl("^diff --git ", d, useBytes = TRUE)); at <- grepl("^@@ ", d, useBytes = TRUE); hunk <- cumsum(at)
  add <- grepl("^[+]", d, useBytes = TRUE) & stats::ave(as.integer(at), file, FUN = cumsum) > 0L                         # not the "+++" line above a file's first hunk
  from <- as.integer(sub("^@@ -[0-9,]+ [+]([0-9]+).*$", "\\1", d[at], useBytes = TRUE)); nth <- stats::ave(as.integer(add), hunk, FUN = cumsum); i <- which(add)
  c(names, .cp_report(paste0(f[file[i]], ", line ", from[hunk[i]] + nth[i] - 1L), cp_find(d[i], w)))
}

#' Places in every tracked file, as it is in the working tree.
cp_all <- function(root) {
  w <- cp_words(root); f <- .cp_git(root, "ls-files"); out <- .cp_report(paste("the name of", f), cp_find(f, w))
  for (p in f) { x <- .cp_text(file.path(root, p)); if (is.null(x)) next; x <- strsplit(x, "\n", fixed = TRUE, useBytes = TRUE)[[1L]]; out <- c(out, .cp_report(sprintf("%s, line %d", rep(p, length(x)), seq_along(x)), cp_find(x, w))) }
  out
}

.cp_text <- function(p) {      # a text file as one string of bytes; NULL if it is missing, empty or not text
  n <- file.size(p); if (is.na(n) || !n || dir.exists(p)) return(NULL); b <- readBin(p, "raw", n); if (any(b == 0L)) NULL else rawToChar(b)
}

#' Writes "~" for home folders in the files that are new or changed. Private words are not touched: what should stand there is for you to say.
cp_fix <- function(root) {
  s <- .cp_git(root, "status", "--porcelain", "--untracked-files=all", "--no-renames"); f <- sub('^"(.*)"$', "\\1", substring(s[substr(s, 2L, 2L) != "D" & substr(s, 1L, 1L) != "D"], 4L)); done <- character(0)
  for (p in f) { q <- file.path(root, p); x <- .cp_text(q); if (is.null(x)) next; y <- gsub(HOME_FOLDER, "~", x, perl = TRUE, useBytes = TRUE); if (!identical(charToRaw(x), charToRaw(y))) { writeBin(charToRaw(y), q); done <- c(done, p) } }
  done
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1L])), ".."), winslash = "/")
  source(file.path(root, "R", "utils_general.R"))
  if (length(bad <- setdiff(args[startsWith(args, "--")], c("--message", "--all", "--fix")))) stop("unknown option ", bad[1L], call. = FALSE)
  if ("--fix" %in% args) { f <- cp_fix(root); cat(if (length(f)) paste0("wrote ~ for a home folder in: ", paste(f, collapse = ", "), " (now git add again)\n") else "no home folder in the files that are new or changed\n"); quit(save = "no") }
  m <- match("--message", args)
  p <- if (!is.na(m)) { x <- readLines(args[m + 1L], warn = FALSE, encoding = "UTF-8"); .cp_report(paste("the commit message, line", seq_along(x)), cp_find(x, cp_words(root))) } else if ("--all" %in% args) cp_all(root) else cp_staged(root)
  if (length(p)) { message("Personal, and this repository is public:"); message(paste0("  ", utils::head(p, 20L), collapse = "\n")); if (length(p) > 20L) message("  and ", length(p) - 20L, " more"); if (is.na(m) && any(endsWith(p, "a home folder"))) message('Rscript scripts/check_private.R --fix writes "~" for a home folder; then git add again.'); quit(save = "no", status = 1L) }
}
