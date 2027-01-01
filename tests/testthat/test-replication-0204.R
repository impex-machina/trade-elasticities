# ============================================================================
# test-replication-0204.R  (patch 0204)
#
# Everything the README mentions and everything that is an output can be made
# again (the author's rule of 2026-12-30). docs/replication.md says how, and this test keeps
# it true: every record and data file has an entry, every entry has its files, the
# scripts and flags it names exist, and README and record of limitations rest on
# records that are here.
# ============================================================================

.rep_root <- function() normalizePath(file.path(locate_source_dir(), ".."), winslash = "/")
.rep_read <- function(...) { p <- file.path(.rep_root(), ...); sub("\r$", "", readLines(p, warn = FALSE, encoding = "UTF-8")) }
.rep_code <- function(x) { m <- regmatches(x, gregexpr("`[^`]+`", x)); lapply(m, function(v) substr(v, 2L, nchar(v) - 1L)) }
.rep_doc <- function() .rep_read("docs", "replication.md")
# the table rows of the guide: the section they stand in and their cells
.rep_rows <- function(doc = .rep_doc()) {
  sec <- cumsum(grepl("^##+ ", doc)); head <- c("", sub("^#+ ", "", doc[grepl("^##+ ", doc)])); k <- grepl("^\\| ", doc) & !grepl("^\\|[-|]+\\|$", doc) & !grepl("^\\| (Record|Data file) \\|", doc)
  cells <- strsplit(sub("\\|\\s*$", "", sub("^\\|", "", doc[k])), "(?<!\\\\)\\|", perl = TRUE)
  list(section = head[sec[k] + 1L], first = lapply(cells, function(v) unlist(.rep_code(v[1L]))), rest = vapply(cells, function(v) paste(v[-1L], collapse = "|"), ""))
}
.rep_stem <- function(f) sub("[.][A-Za-z]+$", "", basename(f))
# The files of a folder that are in the repository or about to be: what Git ignores is somebody's own, such as a console
# log that stayed behind on one computer, and no output of the project. Without Git, all that are there.
.rep_files <- function(..., root = .rep_root()) {
  d <- file.path(...); x <- if (nzchar(Sys.which("git"))) suppressWarnings(system2("git", c("-C", shQuote(root), "-c", "core.quotePath=false", "ls-files", "--cached", "--others", "--exclude-standard", "--", d), stdout = TRUE, stderr = FALSE))
  if (!length(x) || !is.null(attr(x, "status"))) x <- file.path(d, list.files(file.path(root, d))); x <- file.path(root, unique(x[dirname(x) == d])); x[file.exists(x) & !dir.exists(x)]
}

test_that("every record has an entry in docs/replication.md, and every entry has its files", {
  root <- .rep_root(); x <- .rep_rows(); rec <- unique(unlist(x$first[grepl("^3[.]", x$section)])); expect_gt(length(rec), 60L)
  have <- c(.rep_files("results"), .rep_files("docs", "results")); have <- have[basename(have) != "README.md"]; expect_gt(length(have), 100L)          # patch 0210: the folder has a guide
  expect_identical(setdiff(unique(.rep_stem(have)), rec), character(0), info = "records without an entry")
  expect_identical(setdiff(rec, .rep_stem(have)), character(0), info = "entries without a file")
  expect_identical(anyDuplicated(unlist(x$first[grepl("^3[.]", x$section)])), 0L)
})

test_that("every published data file has an entry, and the committed validation files are those it names", {
  root <- .rep_root(); x <- .rep_rows(); f <- unlist(x$first[grepl("^2[.]", x$section)]); man <- data.table::fread(file.path(root, "data", "manifest.csv"))
  expect_setequal(f, sub("^data/derived/", "", man$local_path))
  meth <- basename(grep("[.](csv|txt)$", .rep_files("docs", "methodology"), value = TRUE)); expect_setequal(meth, c(basename(grep("^validation/", f, value = TRUE)), "liml_validation_console.txt"))
})

test_that("a file that Git ignores is no output; a new one that it does not ignore is", {
  skip_if(!nzchar(Sys.which("git"))); r <- tempfile("te_files_"); dir.create(file.path(r, "docs", "sub"), recursive = TRUE); on.exit(unlink(r, recursive = TRUE)); g <- function(...) system2("git", c("-C", shQuote(r), ...), stdout = FALSE, stderr = FALSE)
  put <- function(f, x = "x") writeLines(x, file.path(r, f)); put(".gitignore", "docs/own.txt"); for (f in c("docs/a.csv", "docs/gone.csv", "docs/own.txt", "docs/new.csv", "docs/sub/b.csv")) put(f); g("init", "-q"); g("add", "docs/a.csv", "docs/gone.csv", "docs/sub/b.csv", ".gitignore"); unlink(file.path(r, "docs/gone.csv"))
  expect_setequal(basename(.rep_files("docs", root = r)), c("a.csv", "new.csv")); unlink(file.path(r, ".git"), recursive = TRUE); if (!dir.exists(file.path(r, ".git"))) expect_setequal(basename(.rep_files("docs", root = r)), c("a.csv", "new.csv", "own.txt"))
})

test_that("the scripts, flags and revisions that the guide names exist", {
  root <- .rep_root(); doc <- .rep_doc(); all <- paste(doc, collapse = "\n")
  s <- unique(unlist(regmatches(all, gregexpr("(analysis|validation|scripts|tests/testthat)/[A-Za-z0-9_/-]+[.](R|py|sh)", all)))); expect_gt(length(s), 40L); expect_identical(s[!file.exists(file.path(root, s))], character(0))
  cmd <- c(grep("^Rscript ", doc, value = TRUE), grep("^(Rscript )?(analysis|validation|scripts)/[A-Za-z0-9_/-]+[.]R .*--", unlist(.rep_code(doc)), value = TRUE)); expect_gt(length(cmd), 45L)
  src <- function(p) { t <- .rep_read(p); if (basename(p) == "run_estimation.R") t <- c(t, .rep_read("R", "parse_cli.R")); paste(t, collapse = "\n") }; none <- character(0)
  for (z in cmd) { p <- regmatches(z, regexpr("(analysis|validation|scripts)/[A-Za-z0-9_/-]+[.]R", z)); fl <- unique(unlist(regmatches(z, gregexpr("(?<= )--[a-z0-9-]+", z, perl = TRUE)))); t <- src(p)
    none <- c(none, sprintf("%s %s", p, fl[!vapply(fl, function(k) grepl(paste0(k, "(?![a-z0-9-])"), t, perl = TRUE), NA)])) }
  expect_identical(grep("--", none, value = TRUE, fixed = TRUE), character(0), info = "flags the script does not know")
  old <- unlist(.rep_code(.rep_rows()$rest[grepl("^3[.]6", .rep_rows()$section)])); fl <- unique(unlist(regmatches(old, gregexpr("--[a-z0-9][a-z0-9-]+", old)))); cli <- paste(c(.rep_read("R", "parse_cli.R"), .rep_read("validation", "known_truth_stage2.R"), .rep_read("analysis", "ridge_tau2_eb.R")), collapse = "\n")
  expect_identical(fl[!vapply(fl, function(k) grepl(k, cli, fixed = TRUE), NA)], character(0))
  rev <- grep("^[0-9a-f]{7}$", unlist(.rep_code(vapply(strsplit(.rep_rows()$rest[grepl("^3[.]6", .rep_rows()$section)], "|", fixed = TRUE), `[`, "", 1L))), value = TRUE); map <- data.table::fread(file.path(root, "docs", "commit_map.csv")); expect_gt(length(rev), 10L)
  expect_identical(rev[!rev %in% substr(map$new, 1L, 7L)], character(0))
})

test_that("README, record of limitations and the guide name only records that are here", {
  root <- .rep_root(); rec <- unlist(.rep_rows()$first)
  for (f in c("README.md", "docs/known_limitations_record.md", "docs/codebook.md", "docs/replication.md")) { t <- paste(.rep_read(f), collapse = "\n"); n <- unique(unlist(regmatches(t, gregexpr("(docs/)?results/[A-Za-z0-9_.-]+[.](md|json|csv)", t)))); n <- n[!grepl("NAME", n)]
    if (f != "docs/replication.md") { expect_gt(length(n), 5L); expect_identical(n[!file.exists(file.path(root, n))], character(0), info = f) }; expect_identical(setdiff(.rep_stem(n), rec), character(0), info = f) }
  t <- paste(.rep_read("README.md"), collapse = "\n"); expect_match(t, "(docs/replication.md)", fixed = TRUE)
})

# the records behind a template's computed numbers, by section: its placeholders, and the names scripts/build_readme.R gives the records
.rep_used <- function(template, whole = FALSE) {
  have <- sub("[.]json$", "", list.files(file.path(.rep_root(), "results"), pattern = "[.]json$")); newest <- function(p) { k <- sort(grep(paste0("^", p, "_v[0-9]{3,4}$"), have, value = TRUE)); if (length(k)) k[length(k)] else p }
  b <- unlist(strsplit(sub("#.*$", "", .rep_read("scripts", "build_readme.R")), ";", fixed = TRUE)); b <- regmatches(b, regexec("render_env[$]([A-Z][A-Z0-9_]*) +<- (.*)$", b)); b <- b[lengths(b) == 3L]
  own <- c("pick_price_response()" = "price_response_census", "pick_exporter_supply()" = "exporter_supply_census", "pick_exporter_prices()" = "sigma_exporter_prices_census")
  of <- unlist(lapply(b, function(v) { e <- trimws(v[3L]); n <- if (e %in% names(own)) own[[e]] else sub('^[^"]*"([a-z0-9_]+)".*$', "\\1", e); stats::setNames(if (startsWith(e, "pick")) newest(n) else n, v[2L]) })); of[["SPC"]] <- "sigma_product_census_0180"
  t <- .rep_read(template); sec <- if (whole) rep(1L, length(t)) else cumsum(grepl("^##+ ", t))
  lapply(split(t, sec), function(z) { h <- sub("^#+ ", "", z[1L]); z <- paste(z, collapse = "\n"); p <- unlist(regmatches(z, gregexpr("(?s)[{][{].*?[}][}]", z, perl = TRUE))); hit <- function(re) unique(unlist(regmatches(p, gregexpr(re, p, perl = TRUE))))
    x <- hit("\\b[A-Z][A-Z0-9_]*\\b"); k <- hit("(?<=\\br[$])[a-z0-9_]+"); k <- ifelse(k %in% have, k, paste0(k, "_summary")); list(section = h, records = intersect(unique(c(unname(of[intersect(x, names(of))]), k, hit('(?<=\\br\\[\\[")[a-z0-9_]+'))), have)) })
}

test_that("a number whose record is not named beside it has it in the guide's table", {
  doc <- .rep_doc(); at <- grep("^\\| In the README \\| Records \\|$", doc); expect_length(at, 1L); z <- doc[(at + 2L):length(doc)]; z <- z[seq_len(which(!startsWith(z, "|"))[1L] - 1L)]
  cell <- strsplit(z, "|", fixed = TRUE); tab <- stats::setNames(lapply(cell, function(v) .rep_code(v[3L])[[1L]]), gsub("^ *[*]?|[*]? *$", "", vapply(cell, `[`, "", 2L))); expect_identical(setdiff(unlist(tab), unlist(.rep_rows()$first)), character(0))
  named <- function(x) unique(.rep_stem(unlist(regmatches(x, gregexpr("results/[A-Za-z0-9_]+[.](md|json|csv)", x))))); rd <- .rep_read("README.md"); at <- grep("^##+ ", rd); n <- 0L; miss <- character(0)
  for (s in .rep_used("README.template.md")) if (length(s$records)) { i <- match(s$section, sub("^#+ ", "", rd[at])); if (is.na(i)) { miss <- c(miss, sprintf("the top: %s", setdiff(s$records, named(rd[seq_len(at[1L] - 1L)])))); next }; own <- named(rd[at[i]:(c(at, length(rd) + 1L)[i + 1L] - 1L)]); row <- names(tab)[startsWith(s$section, names(tab))]; n <- n + 1L; expect_length(row, 1L)
    miss <- c(miss, sprintf("%s: %s", s$section, setdiff(s$records, c(own, tab[[row[1L]]])))) }
  expect_identical(n, length(tab) - 2L); s <- .rep_used("docs/known_limitations_record.template.md", whole = TRUE)[[1L]]; expect_gt(length(s$records), 30L)
  k <- .rep_used("docs/codebook.template.md", whole = TRUE)[[1L]]; miss <- c(miss, sprintf("codebook: %s", setdiff(k$records, c(named(.rep_read("docs", "codebook.md")), tab[["the codebook"]]))))          # patch 0210
  miss <- c(miss, sprintf("record: %s", setdiff(s$records, c(named(.rep_read("docs", "known_limitations_record.md")), tab[["the record of limitations"]])))); expect_identical(miss[!grepl(": $", miss)], character(0))
})

test_that("the numbers of earlier settings that the record gives in words are its records' numbers", {
  root <- .rep_root(); J <- function(n) jsonlite::fromJSON(file.path(root, "results", paste0(n, ".json")), simplifyVector = FALSE); t <- gsub("\\s+", " ", paste(.rep_read("docs", "known_limitations_record.md"), collapse = " "))
  split <- function(n) { d <- J(n)$split; stats::setNames(lapply(d, function(z) list(r = as.numeric(z$r_within), sd = as.numeric(z$sd_within_a))), vapply(d, function(z) z$config, "")) }; f3 <- function(v) formatC(v, digits = 3L, format = "f"); f2 <- function(v) formatC(v, digits = 2L, format = "f")
  a <- split("stage2_reliability_m_expval"); expect_match(t, sprintf("split-half reliability is %s with it and %s without (`docs/results/stage2_reliability_m_expval.md`)", f3(a$m_expval$r), f3(a$m_ref_base$r)), fixed = TRUE)
  b <- split("stage2_reliability_m_lambda"); expect_match(t, sprintf("flat (r = %s / %s / %s) while the within-cell standard deviation scales with \u03bb (%s / %s / %s)", f3(b$lam003$r), f3(b$lam010_base$r), f3(b$lam030$r), f2(b$lam003$sd), f2(b$lam010_base$sd), f2(b$lam030$sd)), fixed = TRUE)
  c3 <- split("stage2_reliability_m_reference"); r <- range(vapply(c3, `[[`, 0, "r")); expect_match(t, sprintf("three rules give r = %s\u2013%s (`docs/results/stage2_reliability_m_reference.md`)", f3(r[1L]), f3(r[2L])), fixed = TRUE)
  d <- split("stage2_reliability_v091_pole"); expect_match(t, sprintf("within-cell \u03b3 from %s to %s on the 2%% subsample, `docs/results/stage2_reliability_v091_pole.md`", f3(d$base$r), f3(d$pole1$r)), fixed = TRUE)
  e <- split("stage2_reliability_v091_subsample"); expect_match(t, sprintf("from r = %s to %s;", f3(e$base$r), f3(e$raw$r)), fixed = TRUE); expect_match(t, sprintf("lowers it to %s and widens within-cell dispersion by %.0f%%; both together %s.", f3(e$bwsum$r), 10 * round(10 * (e$bwsum$sd / e$base$sd - 1)), f3(e$both$r)), fixed = TRUE)
  u <- J("sigma_uv_trim_sensitivity_cap50_t2"); m <- unlist(u); m <- suppressWarnings(as.numeric(m)); expect_true(any(abs(m - 2.496) < 6e-4, na.rm = TRUE) && any(abs(m - 3.781) < 6e-4, na.rm = TRUE)); expect_match(t, "raised the median \u03c3 from 2.50 to 3.78 there", fixed = TRUE)
})
