#!/usr/bin/env Rscript
# scripts/build_readme.R
#
# Generate README.md from README.template.md and the JSON files in results/.
# Run from the repo root.
#
# The drift lock has two layers (post-v0.4.1 audit -- before then, this
# header claimed CI enforcement that did not exist; only the opt-in local
# hook did):
#   1. CI (.github/workflows/test.yml, "Verify README.md matches its build
#      inputs"): rebuilds to a temp file and fails the workflow on any
#      difference from the committed README.md. This is the enforced gate.
#   2. The optional local pre-commit hook (scripts/hooks/pre-commit;
#      install with `git config core.hooksPath scripts/hooks`), which runs
#      the same check at commit time and soft-skips if Rscript is absent.
#
# Inputs
#   results/stage1_summary.json     (emitted by analysis/00_setup.R)
#   results/stage2b_summary.json    (emitted by analysis/00_setup.R)
#   README.template.md              (this directory's sibling at repo root)
#
# Output
#   README.md                       (overwritten; override with the
#                                    README_BUILD_OUTPUT env var, e.g. to
#                                    build to a temp file for diff-checking
#                                    without touching the committed README)
#   docs/known_limitations_record.md, docs/codebook.md   (from the templates of the same name)
#
# Exit codes
#   0  success
#   1  template referenced a field not in any results/*.json
#   2  rendered output still contains "{{" or "}}" (placeholder leak)
#   3  template or results/ files missing
#
# Encoding: every read and write is explicit UTF-8. The README contains
# Greek letters (sigma, gamma) and an em-dash; on Windows, R's default
# encoding is the system code page (commonly cp1252), which would corrupt
# them silently. Explicit UTF-8 makes the round-trip robust across
# Windows local dev and Linux CI.

suppressPackageStartupMessages({
  library(jsonlite)
  library(glue)
})

# --- I/O setup -------------------------------------------------------------

TEMPLATE_PATH <- "README.template.md"
# Output path defaults to README.md but can be redirected via the
# README_BUILD_OUTPUT env var. The pre-commit hook (scripts/hooks/pre-commit)
# sets this to a temp file so it can diff the regenerated README against the
# committed one without modifying the working tree.
OUTPUT_PATH   <- Sys.getenv("README_BUILD_OUTPUT", unset = "README.md")
RESULTS_DIR   <- "results"
# (patch 0143) the long-form Known-limitations record, rendered from its own
# template with the same environment, under the same lock (hook + CI compare
# both outputs). README_RECORD_BUILD_OUTPUT redirects it the way
# README_BUILD_OUTPUT redirects the README.
RECORD_TEMPLATE_PATH <- "docs/known_limitations_record.template.md"
RECORD_OUTPUT_PATH   <- Sys.getenv("README_RECORD_BUILD_OUTPUT", unset = "docs/known_limitations_record.md")
# (patch 0210) the codebook, the third generated file: every column of every published file. README has the main table's
# columns in short, from the same rows. A build that sends README elsewhere sends the codebook there as well, with .codebook
# behind README's name, unless README_CODEBOOK_BUILD_OUTPUT names a file.
CODEBOOK_TEMPLATE_PATH <- "docs/codebook.template.md"
CODEBOOK_OUTPUT_PATH   <- Sys.getenv("README_CODEBOOK_BUILD_OUTPUT", unset = if (OUTPUT_PATH == "README.md") "docs/codebook.md" else paste0(OUTPUT_PATH, ".codebook"))

if (!file.exists(TEMPLATE_PATH)) {
  message(sprintf("FATAL: template not found at %s (run from repo root)", TEMPLATE_PATH))
  quit(status = 3L)
}
if (!file.exists(RECORD_TEMPLATE_PATH)) {
  message(sprintf("FATAL: record template not found at %s (run from repo root)", RECORD_TEMPLATE_PATH))
  quit(status = 3L)
}
if (!file.exists(CODEBOOK_TEMPLATE_PATH)) {
  message(sprintf("FATAL: codebook template not found at %s (run from repo root)", CODEBOOK_TEMPLATE_PATH))
  quit(status = 3L)
}
if (!dir.exists(RESULTS_DIR)) {
  message(sprintf("FATAL: results/ not found (run analysis/00_setup.R first)"))
  quit(status = 3L)
}

# --- Load every results/*.json into a single nested list `r` ---------------
# r$stage1, r$stage2b, etc. The naming convention strips "_summary.json" so
# the template references {{r$stage1$n_cells}}, not {{r$stage1_summary$n_cells}}.
# Future emits (pillar2_synthetic.json, pillar3_se_calib.json) get picked
# up automatically without touching this script.

json_files <- list.files(RESULTS_DIR, pattern = "\\.json$", full.names = TRUE)
if (length(json_files) == 0L) {
  message("FATAL: no JSON files in results/")
  quit(status = 3L)
}

r <- list()
for (path in json_files) {
  key <- sub("_summary$", "", tools::file_path_sans_ext(basename(path)))
  r[[key]] <- fromJSON(path, simplifyVector = FALSE)
}
message(sprintf("build_readme.R: loaded %d JSON file(s) into r$%s",
                length(r), paste(names(r), collapse = ", r$")))

# --- Manifest file count ---------------------------------------------------
# The repo-structure tree quotes how many published files the manifest
# lists. Derive it from data/manifest.csv rather than hardcoding: a
# hardcoded count in the template is exactly the drift class this
# architecture exists to kill. (Pre-audit, the template said "12" while
# the manifest held 11 rows; the hub's twelfth object is the unmanifested
# zero-byte data/derived/.gitkeep, a git empty-dir placeholder.)

MANIFEST_PATH <- "data/manifest.csv"
if (!file.exists(MANIFEST_PATH)) {
  message(sprintf("FATAL: manifest not found at %s (run from repo root)",
                  MANIFEST_PATH))
  quit(status = 3L)
}
manifest_n_files <- nrow(utils::read.csv(MANIFEST_PATH,
                                         stringsAsFactors = FALSE))

# --- Required-key wrapper: loud failure on NULL/NA -------------------------
# Templates access fields via req() to get an informative error if a key is
# missing or NA. Bare `r$stage1$nonexistent` silently returns NULL and would
# stringify to "" -- which is exactly the drift the architecture is meant to
# kill.
#
# Usage in template:  {{req(r$stage1, "n_cells")}}
#                     {{req(r$stage1$provenance_rates$interior_full_universe, "numerator")}}

req <- function(obj, key) {
  if (is.null(obj)) {
    stop(sprintf("req(): parent object is NULL; cannot fetch '%s'", key),
         call. = FALSE)
  }
  val <- obj[[key]]
  if (is.null(val)) {
    # Build a path hint by walking the call stack for context
    stop(sprintf("README needs '%s', not found in results/*.json", key),
         call. = FALSE)
  }
  if (length(val) == 1L && is.na(val)) {
    stop(sprintf("README needs '%s', present but NA in results/*.json", key),
         call. = FALSE)
  }
  val
}

# --- Display formatters ----------------------------------------------------
# Formatting lives here, not in the template. Display precision is a one-
# line code change; template doesn't need to know about big.mark or sprintf.

# Integer with thousands separator: 8128124 -> "8,128,124"
format_int <- function(x) formatC(as.integer(x), big.mark = ",", format = "d")

# Percentage to 1 decimal: 0.4067 -> "40.7%"
format_pct <- function(num, den) sprintf("%.1f%%", 100 * num / den)

# Proportion-to-percentage: 0.375 -> "37.5%". Distinct from format_pct,
# which takes numerator+denominator (and is right when CI should detect
# drift in either part). Use format_prop_pct when the JSON already stores
# a proportion as a single scalar (e.g. pillar2_summary success rates).
format_prop_pct <- function(p) sprintf("%.1f%%", 100 * p)

# Generic numeric to N significant figures (default 3): 2.875208 -> "2.875"
format_num <- function(x, digits = 3L) formatC(x, digits = digits, format = "f")

# --- Freshness helpers (patch 0109) ------------------------------------------
# A census describes the shipped table only if it was computed ON the shipped
# table. From patch 0109 the census scripts record the sha256 of the Stage-2b
# table they read (meta$stage2b_sha256); data/manifest.csv holds the shipped
# table's. pick_census() looks at the release-tagged files of a census
# (results/<prefix>_v<digits>.json, e.g. _v090 = v0.9.0, _v0101 = v0.10.1, plus
# an untagged file with a declared vintage), returns the one computed on the
# shipped table if there is one and otherwise the newest, and stale_note() then
# says in the README which table the numbers come from. Through patch 0108 the
# template named one census by release (`_v090`) and kept quoting it as the
# shipped table's after v0.10.0 changed every gamma; a stale census now reads
# as dated rather than as current.
.nz <- function(a, b) if (is.null(a) || (length(a) == 1L && is.na(a))) b else a
MANIFEST <- utils::read.csv(MANIFEST_PATH, stringsAsFactors = FALSE)
shipped_sha256 <- function(table = "stage2b") {
  pat <- switch(table,
                stage2b = "^data/derived/stage2b/.*_fixed_sigma\\.rds$",
                stage2a = "^data/derived/stage2a/.*_fixed_sigma\\.rds$",
                stage1  = "^data/derived/stage1/.*_feenstra_sigma\\.rds$",
                stop("shipped_sha256(): unknown table ", table, call. = FALSE))
  v <- MANIFEST$sha256[grepl(pat, MANIFEST$local_path)]
  if (length(v) != 1L) stop(sprintf("shipped_sha256(): expected one manifest row for %s, found %d", table, length(v)), call. = FALSE)
  tolower(v)
}
release_of_suffix <- function(s) {          # "v090" -> "v0.9.0", "v0101" -> "v0.10.1"
  d <- sub("^v", "", s)
  if (nchar(d) == 3L) return(sprintf("v%s.%s.%s", substr(d, 1, 1), substr(d, 2, 2), substr(d, 3, 3)))
  if (nchar(d) == 4L) return(sprintf("v%s.%s.%s", substr(d, 1, 1), substr(d, 2, 3), substr(d, 4, 4)))
  s
}
pick_census <- function(prefix, legacy = character(0), table = "stage2b", res = r) {
  keys <- grep(sprintf("^%s_v[0-9]{3,4}$", prefix), names(res), value = TRUE)
  cand <- c(stats::setNames(vapply(sub(paste0("^", prefix, "_"), "", keys), release_of_suffix, ""), keys), legacy)
  cand <- cand[names(cand) %in% names(res) & !duplicated(names(cand))]
  if (!length(cand)) stop(sprintf("README needs a %s census in results/", prefix), call. = FALSE)
  ver <- function(v) sum(as.numeric(strsplit(sub("^v", "", v), ".", fixed = TRUE)[[1]]) * c(1e6, 1e3, 1))
  cand <- cand[order(-vapply(cand, ver, 0))]
  sha <- shipped_sha256(table)
  fresh <- vapply(names(cand), function(k) identical(tolower(.nz(res[[k]]$meta[[paste0(table, "_sha256")]], "")), sha), TRUE)
  k <- if (any(fresh)) names(cand)[which(fresh)[1L]] else names(cand)[1L]
  # (patch 0144) a dated census is a refresh away when it reads only the tables
  if (!any(fresh))
    message(sprintf("build_readme.R: %s reads the %s %s table, not the shipped one; scripts/refresh_table_censuses.R re-runs the table censuses (no EC2)",
                    k, cand[[k]], table))
  list(data = res[[k]], key = k, vintage = cand[[k]], fresh = any(fresh))
}
stale_note <- function(p, open = " (", close = ")") {
  if (isTRUE(p$fresh)) return("")
  sprintf("%scensus of the %s table, not yet re-run on the shipped table%s", open, p$vintage, close)
}
spearman_brown <- function(r1) 2 * r1 / (1 + r1)
# Pillar 2's sigma cap. Captures through patch 0108 carry no cap field: they ran
# estimate_cell_liml()'s library default (10). The shipped cap comes from
# stage1_summary.json (00_setup.R emits it from patch 0109; 50 since v0.9.0).
pillar2_cap_note <- function(p2, s1) {
  cap <- .nz(p2[["sigma_cap"]], 10)
  shipped <- .nz(s1[["sigma_cap"]], 50)
  if (isTRUE(all.equal(as.numeric(cap), as.numeric(shipped)))) return("")
  sprintf(" (captured at a \u03c3 cap of %s, the estimator's library default, while the shipped Stage 1 uses %s)",
          format(cap), format(shipped))
}
# (patch 0112) The shipped Stage-2 SEs are the sandwich form (v0.7.4+), whose
# shrink weight is the half-curvature share: data share = 1 - gamma_shrink_wt.
# A census run with --shrink-wt-def legacy reports 2(1-s)/(2-s) instead -- the
# first v0.10.2 README quoted one (corrected in b98134f) -- so the build refuses it.
shrink_census_ok <- function(p) identical(p$data$meta$shrink_wt_def, "half")
# (patch 0113) whether Pillar 3 concentrated the import-side constant out as the
# shipped estimator does (captures from patch 0113 record it; earlier ones did not).
pillar3_constant_clause <- function(p3) {
  if (isTRUE(p3[["import_constant"]])) return("with the import-side constant concentrated out as the shipped estimator does")
  "that does not include the import-side constant concentrated out since v0.8.0"
}
# (patch 0116) a census pick that may legitimately be absent: NULL when no
# release-tagged file exists yet, so a template clause reading it renders
# empty and the README lock holds until the census is committed.
pick_census_opt <- function(prefix, table = "stage2b", res = r) {
  if (!length(grep(sprintf("^%s_v[0-9]{3,4}$", prefix), names(res)))) return(NULL)
  pick_census(prefix, table = table, res = res)
}
# --- end freshness helpers (patch 0109) --------------------------------------

# --- Release tag (patch 0141, fresh-eyes audit #9) ---------------------------
# The Parquet example quotes the hub tag of the release the manifest pins
# (hf://datasets/.../trade-elasticities@<tag>/...). Derive it from the
# manifest's hf_url column (resolve/<tag>/<path>) rather than typing it into
# the template: the template carried a typed `@v0.11.2` after v0.11.3 shipped,
# so a reader following the example loaded the v0.11.2 Parquet, which lacks
# the `total_trade` and `opt_tariff_total` columns the table above it
# documents. Every manifest row must pin the same tag, and it must look like a
# release (vX.Y.Z); anything else is a build error, not a README.
manifest_release_tag <- function(hf_url) {
  hf_url <- as.character(hf_url)
  hit <- grepl("/resolve/[^/]+/", hf_url)
  if (!all(hit))
    stop(sprintf("manifest_release_tag(): %d manifest hf_url value(s) carry no resolve/<tag>/ segment",
                 sum(!hit)), call. = FALSE)
  tags <- unique(sub("^.*/resolve/([^/]+)/.*$", "\\1", hf_url))
  if (length(tags) != 1L)
    stop(sprintf("manifest_release_tag(): the manifest pins more than one tag: %s",
                 paste(tags, collapse = ", ")), call. = FALSE)
  if (!grepl("^v[0-9]+\\.[0-9]+\\.[0-9]+$", tags))
    stop(sprintf("manifest_release_tag(): '%s' is not a release tag (vX.Y.Z)", tags), call. = FALSE)
  tags
}
release_tag <- manifest_release_tag(MANIFEST$hf_url)
# --- end release tag (patch 0141) --------------------------------------------
# (patch 0210) Code, documents, tables and figures have releases of their own between those of the
# data. CITATION.cff names the current one, and its day, whose year README's citation has (patch 0214).
code_release <- local({
  v <- sub("^version: ", "", grep("^version: ", readLines("CITATION.cff", warn = FALSE), value = TRUE))
  if (length(v) != 1L || !grepl("^v[0-9]+[.][0-9]+[.][0-9]+$", v)) stop("CITATION.cff names no code release (version: vX.Y.Z)", call. = FALSE)
  v
})
code_year <- local({
  d <- sub("^date-released: ", "", grep("^date-released: ", readLines("CITATION.cff", warn = FALSE), value = TRUE))
  if (length(d) != 1L || !grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", d)) stop("CITATION.cff does not say when the code was released (date-released: YYYY-MM-DD)", call. = FALSE)
  substr(d, 1L, 4L)
})
# (patch 0214) README's sentence on the measurements made a second time (scripts/second_run.R); nothing before there is a record of it.
second_run_text <- function(z) {
  if (is.null(z)) return("")
  rec <- req(z, "records"); same <- sum(vapply(rec, function(x) isTRUE(x$made) && identical(as.integer(x$moved), 0L), NA)); left <- length(rec) - same; pub <- identical(as.character(req(z$products, "says")), "AS PUBLISHED")
  why <- left > 0L && all(vapply(Filter(function(x) !isTRUE(x$made) || x$moved > 0L, rec), function(x) !is.null(x$note), NA))
  sprintf(" That has been done for the estimates of %d products and for %d records from BACI behind this page, the documents and the paper's tables. %s; the [list](docs/results/second_run.md) %s.", length(req(z$products, "products")), length(rec),
          if (pub && left == 0L) "All of it came out as before" else sprintf("The estimates came out %s and %d of the records as before", if (pub) "as published" else "not all as published", same),
          if (left == 0L) "has the details" else sprintf("says what moved in the other%s%s", if (left > 1L) "s" else "", if (why) ", and why" else ""))
}

# --- patch 0116 phrases (fresh-eyes audit #7) ---------------------------------
# A1: the provenance bullet. Through patch 0115 it read "the rest fall to the
# Step 2 fallback", written before boundary routing (v0.6.0): 71% of the
# universe outside the interior is Step 2 (16%), boundary optima (20%) and
# cells with no estimate (35%).
provenance_lead <- function(s1) {
  rs <- req(s1, "routing_summary"); n <- req(s1, "n_cells")
  sprintf("On the full universe, %s of\n  (importer, HS4) cells are identified at the HLIML interior and %s (%s cells) by the\n  Step 2 (Fuller LIML) fallback, of which %s of the full universe (%s cells)\n  are clamped at the \u03c3/\u03c9 caps and report the cap, not an estimate",
          format_pct(req(rs, "hliml_interior"), n), format_pct(req(rs, "step2_total"), n), format_int(req(rs, "step2_total")),
          format_pct(req(rs, "clamped_total"), n), format_int(req(rs, "clamped_total")))
}
# (patch 0210) the same in short, for the README: which round gave a market its first sigma
provenance_short <- function(s1) {
  rs <- req(s1, "routing_summary"); n <- req(s1, "n_cells"); p <- function(k) format_pct(req(rs, k), n); none <- n - req(rs, "hliml_interior") - req(rs, "step2_total") - req(rs, "boundary_total")
  sprintf(paste0("Of the %s markets %s have the estimate of the third round (HLIML), %s that of the second (Step 2, Fuller's LIML), because the third round's lies outside what the model allows, ",
                 "%s the best point on the edge of that region, and %s none (too few years or exporters, or no admissible solution). In %s \u03c3 or \u03c9 sits at the upper limit of the second round's search and is not an estimate. `final_source` and the flags in the Stage-1 table say which is which"),
          format_int(n), p("hliml_interior"), p("step2_total"), p("boundary_total"), format_pct(none, n), p("clamped_total"))
}
provenance_tail <- function(s1) {
  rs <- req(s1, "routing_summary"); n <- req(s1, "n_cells")
  sprintf("; the remaining %s (%s cells) return no estimate (thin or short panels, too few exporters, a singular first step, or no admissible point on any route)",
          format_pct(req(rs, "pre_discard"), n), format_int(req(rs, "pre_discard")))
}
# (patch 0158) the sigma update (v0.12.0): shares of published rows by
# sigma_source and the update's parameters, from stage2b_summary.json's
# sigma_update block; "n/a" when the block is absent or a field is NA (a table
# that predates the update, or a release without the passes log beside it).
su_field <- function(s2b, key) {
  blk <- s2b[["sigma_update"]]; if (is.null(blk)) return(NA_real_)
  v <- blk[[key]]; if (is.null(v) || length(v) != 1L) return(NA_real_)
  v <- suppressWarnings(as.numeric(v)); if (is.na(v) || !is.finite(v)) NA_real_ else v
}
su_num <- function(s2b, key, digits = 3L) { v <- su_field(s2b, key); if (is.na(v)) "n/a" else format_num(v, digits) }
su_pct <- function(s2b, key) { v <- su_field(s2b, key); d <- su_field(s2b, "denominator"); if (is.na(v) || is.na(d) || d == 0) "n/a" else format_pct(v, d) }

# (patch 0163) Table rows that GitHub would truncate. GitHub-flavoured Markdown
# splits a table row on every unescaped "|" -- code spans included -- and DROPS
# the cells beyond the header's count. v0.12.0's `sigma` row held
# "(median |d ln(sigma - 1)| 0.97, r 0.04)" with the bars unescaped: the cell
# ended at "(median" on the repository page and the 1,381 characters after it
# -- among them "read the published sigma - 1 as likely overstated by 5-9%" --
# were not shown (cmark-gfm renders it so). Returns the 1-based numbers of the
# table rows whose cell count differs from their header's; render_one() stops
# the build on any.
md_table_cell_mismatches <- function(lines) {
  bar <- "(?<!\\\\)\\|"                                       # a "|" not preceded by a backslash
  n_cells <- function(row) {
    row <- sub(paste0(bar, "\\s*$"), "", sub("^\\s*\\|", "", row), perl = TRUE)
    lengths(regmatches(row, gregexpr(bar, row, perl = TRUE))) + 1L
  }
  is_row <- startsWith(lines, "|")
  is_delim <- grepl("^\\|\\s*:?-+:?\\s*(\\|\\s*:?-+:?\\s*)*\\|?\\s*$", lines)
  bad <- integer(0); i <- 1L; n <- length(lines)
  while (i < n) {
    if (is_row[i] && is_delim[i + 1L]) {
      k <- n_cells(lines[i]); j <- i + 2L
      while (j <= n && is_row[j]) { if (n_cells(lines[j]) != k) bad <- c(bad, j); j <- j + 1L }
      i <- j
    } else i <- i + 1L
  }
  bad
}

n_robust <- function(s2b) { rb <- s2b[["sigma_robust"]]; v <- if (is.null(rb)) NULL else rb[["robust"]]; if (is.null(v)) NA_real_ else suppressWarnings(as.numeric(v)) }
# the standard-error bullet (README) and section 9 (record): where gamma_se_total exists since the update
se_total_scope <- function(s2b, form = c("bullet", "record")) {
  form <- match.arg(form); n <- n_robust(s2b)
  none <- !is.na(n) && n == 0
  if (none && no_stage1_rows(s2b))   # patch 0168
    return(if (form == "bullet") "since v0.12.0 on no row: the update's profile has no SE, and since v0.13.0 no row keeps a Stage-1 \u03c3"
           else "since v0.12.0 on no row: the update's profile carries no SE, and since\n  v0.13.0 no row keeps a Stage-1 \u03c3")
  if (form == "bullet")
    return(if (none) "since v0.12.0 on no row: the update's profile has no SE, and the rows that keep a Stage-1 \u03c3 are imputed rows without one"
           else sprintf("since v0.12.0 at most on the %s of rows that keep a Stage-1 \u03c3, since the update's profile has no SE", su_pct(s2b, "n_stage1")))
  if (none) "since v0.12.0 on no row: the update's profile carries no SE, and the rows that\n  keep a Stage-1 \u03c3 are imputed rows without one"
  else "since v0.12.0 at most on the rows that\n  keep a Stage-1 \u03c3: the update's profile carries no SE"
}

# A7: the optimizer's own non-convergence, from analysis/stage2b_convergence_census.R
# (empty until a census is committed). (patch 0118) The Nelder-Mead restart runs
# for EVERY cell whose L-BFGS-B fit did not converge, not only at the iteration
# cap: on the v0.11.0 table 93% of the non-converged rows carry code 52 (a failed
# line search) and 7% code 1 (the cap). The 0116 wording said "at the iteration
# cap"; the split is now read from the census. (patch 0121) A published code 1
# is the cap of whichever optimizer's point was published: L-BFGS-B reached its
# cap on 7 cells of the v0.11.0 run (the fallback census), which hold at most
# ~1,270 of the 2,397 code-1 rows -- the rest are Nelder-Mead restarts
# published at their own cap.
convergence_clause <- function(p) {
  if (is.null(p)) return("")
  cc <- req(p$data, "census")
  codes <- cc[["codes_estimated"]]
  cnt <- function(k) if (is.null(codes[[k]])) 0 else as.numeric(codes[[k]])
  nn <- as.numeric(req(cc, "n_nonconverged"))
  if (nn == 0) return(sprintf(" The cell optimizer converged on every one of the %s fitted cells%s (`docs/results/%s.md`).", format_int(req(cc, "n_cells_estimated")), stale_note(p), p$key))   # patch 0182
  split <- if (nn > 0 && cnt("52") + cnt("1") > 0)
    sprintf("; a failed L-BFGS-B line search on %s of those rows and an iteration cap on %s \u2014 L-BFGS-B's, or the Nelder\u2013Mead restart's where its point was published", format_pct(cnt("52"), nn), format_pct(cnt("1"), nn)) else ""
  sprintf(" The cell optimizer did not converge on %s of directly estimated rows (%s of %s fitted cells%s%s): those cells publish the better of the L-BFGS-B point and the Nelder\u2013Mead restart, with `gamma_se_status` `non_converged` and no SE (`docs/results/%s.md`).",
          if (nn < 5e-4 * as.numeric(req(cc, "n_estimated"))) "fewer than 0.1%" else format_pct(nn, req(cc, "n_estimated")), format_int(req(cc, "n_cells_nonconverged")),
          format_int(req(cc, "n_cells_estimated")), split, stale_note(p, "; ", ""), p$key)
}
# (patch 0118) M1 recorded: the sigma-pole rule at known truth
# (validation/pole_rule_accuracy.R -> results/pole_rule_accuracy.json; synthetic,
# so no table hash). Empty until the JSON is committed.
pole_accuracy_clause <- function(pa) {
  if (is.null(pa) || is.null(pa[["by_sigma"]])) return("")
  bs <- pa[["by_sigma"]]
  g <- function(k) vapply(bs, function(x) as.numeric(x[[k]]), 0)
  s <- g("sigma_true"); e1 <- g("tariff_err_P1"); e2 <- g("tariff_err_P2"); dr <- g("pole_drop_share_of_usable")
  fmt <- function(v) if (length(v)) paste(as.character(v), collapse = ", ") else "none"   # per value: format() pads 8 to 8.0 beside 1.2
  hi <- s >= 3
  sprintf(" At known truth the rule does not make the tariff its \u03c3 implies more accurate (patch 0117: the simulated markets of `validation/validate_liml.R` at \u03c3 = %s): the median tariff error is higher with the rule at \u03c3 = %s and lower at \u03c3 = %s, and at \u03c3 \u2265 3 the rule drops %s\u2013%s of usable fits \u2014 cells far from the pole whose standard errors are large. Its measured benefit is the stability above (`docs/results/pole_rule_accuracy.md`).",
          fmt(s), fmt(s[e2 > e1]), fmt(s[e2 < e1]),
          if (any(hi)) format_prop_pct(min(dr[hi])) else "NA", if (any(hi)) format_prop_pct(max(dr[hi])) else "NA")
}
# M4: Pillar 2's sigma coverage, the grid points below 80% and the grid's floor.
pillar2_coverage_clause <- function(p2) {
  t1a <- req(p2, "tier1a")
  cov <- vapply(t1a, function(x) as.numeric(x[["sigma_cov"]]), 0)
  st  <- vapply(t1a, function(x) as.numeric(x[["sigma_true"]]), 0)
  ot  <- vapply(t1a, function(x) as.numeric(x[["omega_true"]]), 0)
  hl  <- vapply(t1a, function(x) if (is.null(x[["sigma_cov_hliml"]])) NA_real_ else as.numeric(x[["sigma_cov_hliml"]]), 0)
  low <- order(cov); low <- low[cov[low] < 0.8]
  one_omega <- length(low) > 0L && all(ot[low] == max(ot))
  pts <- vapply(seq_along(low), function(i) {
    k <- low[i]
    sprintf("%s at \u03c3 = %s%s%s", format_prop_pct(cov[k]), format(st[k]),
            if (one_omega) "" else sprintf(", \u03c9 = %s", format(ot[k])),
            if (i == 1L && is.finite(hl[k]) && hl[k] < cov[k]) sprintf(" (%s on interior-HLIML fits)", format_prop_pct(hl[k])) else "")
  }, "")
  where <- if (!length(low)) "" else sprintf(", but below 80%% at %d of %d points%s: %s",
                                             length(low), length(cov),
                                             if (one_omega) sprintf(", %s at the grid's largest \u03c9 (%s)", if (length(low) == 2L) "both" else if (length(low) > 2L) "all" else "that one", format(max(ot))) else "",
                                             paste(pts, collapse = " and "))
  sprintf(" The nominal 95%% interval for \u03c3 covers the truth in a median %s of replications across the grid%s. The grid's smallest \u03c3 is %s, so these figures do not describe cells near the \u03c3 = 1 pole, where the \u03c3-pole rule acts.",
          format_prop_pct(stats::median(cov)), where, format(min(st)))
}

# (patch 0120) M3 recorded: the window censuses of patch 0119, run on the 2%
# product subsample (no table hash: the newest release-tagged file is used).
pick_latest <- function(prefix, res = r) {
  keys <- grep(sprintf("^%s_v[0-9]{3,4}$", prefix), names(res), value = TRUE)
  if (!length(keys)) return(NULL)
  ver <- function(k) { v <- release_of_suffix(sub(paste0("^", prefix, "_"), "", k)); sum(as.numeric(strsplit(sub("^v", "", v), ".", fixed = TRUE)[[1]]) * c(1e6, 1e3, 1)) }
  k <- keys[which.max(vapply(keys, ver, 0))]
  list(data = res[[k]], key = k)
}
# (patch 0169) the newest census of a prefix that carries `field` (a release run may skip a diagnostic:
# v0.14.0's full-data census has the refreshes but no trim grid, which stays the v0.13.0 run's)
pick_latest_with <- function(prefix, field, res = r) {
  keys <- grep(sprintf("^%s_v[0-9]{3,4}$", prefix), names(res), value = TRUE)
  keys <- keys[vapply(keys, function(k) length(res[[k]][[field]]) > 0L, TRUE)]
  if (!length(keys)) return(NULL)
  pick_latest(prefix, res = res[keys])
}
window_drift_clause <- function(p) {
  if (is.null(p)) return("")
  z <- req(req(p$data, "quantities"), "cell_tariff")
  ratio <- as.numeric(req(z, "ratio_robust"))
  reading <- if (ratio > 2) "above the factor of 2 at which a 2010\u20132024 estimate describes current conditions better than the full-panel average"
             else if (ratio < 1.5) "below 1.5, so the full-panel average describes current conditions as well as a 2010\u20132024 estimate would, and none is published"
             else "between 1.5 and 2, short of the factor of 2 at which a 2010\u20132024 estimate would describe current conditions better than the full-panel average"
  sprintf(" Whether that drift calls for a recent-window estimate was measured as well (patch 0119): on the same subsample the cell's log `opt_tariff` differs between 1995\u20132009 and 2010\u20132024 by %s times the variance of its odd/even-year difference, %s (`docs/results/%s.md`).",
          format_num(ratio, 2L), reading, p$key)
}
sigma_window_clause <- function(p) {
  if (is.null(p)) return("")
  el <- req(p$data, "early_vs_late")
  rho <- as.numeric(req(el, "rho"))
  if (rho >= 0.3)
    return(sprintf(" On the 2%% subsample, \u03c3 estimated on 1995\u20132009 and on 2010\u20132024 ranks the cells clean in both alike (rank \u03c1 %s on ln(\u03c3 \u2212 1); `docs/results/%s.md`).", format_num(rho, 2L), p$key))
  sprintf(" Cell-level \u03c3 is weakly reproducible across periods: on the 2%% subsample, \u03c3 estimated on 1995\u20132009 and on 2010\u20132024 ranks the %s cells clean in both almost independently (rank \u03c1 %s on ln(\u03c3 \u2212 1)); \u03c3 \u2212 1 differs by more than a factor of 2 in %s of them, with no shift in level, while only %s of the changes exceed 1.96 combined standard errors inflated 1.5\u00d7 \u2014 the standard errors are as wide as the disagreement. A 15-year panel does not pin down how \u03c3 varies across importers within a product, and the full panel only doubles it: read cell-level \u03c3, and the \u03b3 and `opt_tariff` built on it, as weakly identified in that dimension (`docs/results/%s.md`).",
          format_int(req(el, "cells")), format_num(rho, 2L), format_prop_pct(req(el, "share_change_gt_x2")),
          format_prop_pct(req(req(el, "share_z"), "se_x1.5")), p$key)
}

sigma_eb_period_clause <- function(p, kt) {
  if (is.null(p)) return("")
  el <- req(p$data, "early_to_late"); le <- req(p$data, "late_to_early")
  mae <- function(x, k) as.numeric(req(req(x, k), "median_abs_err"))
  const_best <- all(vapply(list(el, le), function(x) mae(x, "constant") < min(mae(x, "published"), mae(x, "eb")), TRUE))
  core <- sprintf("one global \u03c3 (each period's fallback) predicts a cell's estimate in the other period with a median absolute error in ln(\u03c3 \u2212 1) of %s (1995\u20132009 \u2192 2010\u20132024) and %s (the reverse), against %s and %s for the cell's own published \u03c3 and %s and %s for its empirical-Bayes posterior",
                  format_num(mae(el, "constant"), 2L), format_num(mae(le, "constant"), 2L), format_num(mae(el, "published"), 2L),
                  format_num(mae(le, "published"), 2L), format_num(mae(el, "eb"), 2L), format_num(mae(le, "eb"), 2L))
  out <- if (const_best) sprintf(" Out of sample the global value does better still (patch 0122): %s \u2014 cell-level differences in \u03c3 do not carry from one period to the other (`docs/results/%s.md`).", core, p$key)
         else sprintf(" Out of sample (patch 0122): %s (`docs/results/%s.md`).", core, p$key)
  r3 <- if (is.null(kt)) NULL else kt$readings$R3_sigma_eb
  if (!is.null(r3) && identical(r3$verdict, "closed at known truth") && !is.null(r3$worlds))
    out <- paste0(out, sprintf(" Empirical-Bayes shrinkage of \u03c3 is not adopted: at known truth it lowered the \u03c3 error by 10%% or more in %d of %d worlds (`docs/results/known_truth_stage2.md`)%s.",
                               as.integer(r3$worlds_sigma_err_down_10pct), as.integer(r3$worlds),
                               if (const_best) ", and on this split it is beaten by the constant it shrinks toward" else ""))
  out
}


routing_bullet <- function(kr, ab = NULL) {
  if (is.null(kr)) return("")
  bs <- req(kr, "by_scale"); ov <- req(kr, "overall"); real <- kr$real_routes
  pick <- function(rows, route, scale = NULL) {
    x <- Filter(function(z) identical(z$route, route) && (is.null(scale) || isTRUE(all.equal(as.numeric(z$scale), scale))), rows)
    if (!length(x)) stop(sprintf("README needs the routing row %s%s", route, if (is.null(scale)) "" else paste0(" at scale ", scale)), call. = FALSE)
    x[[1]]
  }
  f <- function(v) formatC(exp(as.numeric(v)), digits = 2, format = "f")
  s1 <- pick(bs, "step2_weighted", 1); s3 <- pick(bs, "step2_weighted", 3); h1 <- pick(bs, "hliml", 1); h3 <- pick(bs, "hliml", 3)
  so <- pick(ov, "step2_weighted")
  real_txt <- ""
  if (!is.null(real)) {
    r2 <- Filter(function(z) identical(z$route, "step2_weighted"), real)
    if (length(r2)) real_txt <- sprintf(" In the shipped Stage 1 the Step-2 route carries %s cells (%s of the cells with an estimate), %s of them in the set whose median is the fallback \u03c3.",
                                        format_int(as.integer(r2[[1]]$cells)), sprintf("%.1f%%", 100 * as.numeric(r2[[1]]$share_of_estimated)), format_int(as.integer(r2[[1]]$clean)))
  }
  verdict <- if (identical(kr$reading$verdict, "biased")) " By the rule fixed in patch 0127 that is \"biased\"." else ""
  # (patch 0130) the A/B of patch 0129 (results/routing_ab.json, `ab`)
  if (!is.null(ab)) {
    ov <- req(req(ab, "known_truth"), "overall")[[1]]; pr <- req(ab, "period"); sh <- req(ab, "shipped")
    verdict <- paste0(verdict, sprintf(
      " The alternative, the boundary search, is usable on %s of those cells (patch 0129): at known truth it is less biased (%s against %s) but noisier (median error %s against %s), and on the real 1995\u20132009 / 2010\u20132024 split it predicts the other period's \u03c3 worse (median error %s and %s against %s and %s). By the rule fixed in patch 0129 that is \"%s\"; switching would move the fallback \u03c3 only from %s to %s (`docs/results/routing_ab.md`).",
      format_int(as.integer(req(sh, "with_usable_boundary"))), sprintf("%+.2f", as.numeric(ov$bias_bd)), sprintf("%+.2f", as.numeric(ov$bias_s2)),
      format_num(as.numeric(ov$error_bd), 2L), format_num(as.numeric(ov$error_s2), 2L),
      format_num(as.numeric(pr$early_to_late$mae_bd), 2L), format_num(as.numeric(pr$late_to_early$mae_bd), 2L),
      format_num(as.numeric(pr$early_to_late$mae_s2), 2L), format_num(as.numeric(pr$late_to_early$mae_s2), 2L),
      req(req(ab, "reading"), "verdict"), format_num(as.numeric(req(sh, "fallback_now")), 3L), format_num(as.numeric(req(sh, "fallback_after")), 3L)))
  }
  sprintf("\n- **Stage 1's Step-2 route overstates \u03c3 at known truth.** On the known-truth worlds (`validation/known_truth_routing.R`, %d worlds), cells whose closed form is inadmissible and that Stage 1 routes through the Step-2 cascade carry \u03c3 \u2212 1 overstated by a median factor of %s and %s at baseline and triple shock volatility, against %s and %s on the closed form's cells; after the edge and pole rules the published factor is %s (`docs/results/known_truth_routing.md`).%s%s",
          length(req(req(kr, "meta"), "worlds")), f(s1$bias_raw), f(s3$bias_raw), f(h1$bias_raw), f(h3$bias_raw), f(so$bias_pub), real_txt, verdict)
}

# (patch 0135) The precision-scaled ridge experiment (patches 0132-0135):
# readings R5 and R6 of validation/known_truth_stage2.R, the empirical-Bayes
# tau^2 and the adoption and tariff checks (analysis/ridge_tau2_eb.R).
# NULL-tolerant: the bullet appears once R5 is committed, and each later
# sentence once its JSON is.
ridge_experiment_bullet <- function(kr5, keb, eb, ck, tc = NULL) {
  if (is.null(kr5)) return("")
  r5 <- req(req(kr5, "readings"), "R5_ridge_scale")
  arm <- function(a) { x <- Filter(function(z) identical(z$arm, a), req(r5, "per_arm")); if (!length(x)) stop("README needs R5 arm ", a, call. = FALSE); x[[1]] }
  sh <- arm("shipped"); t1 <- arm("ridge_t01")
  f2 <- function(v) format_num(as.numeric(v), 2L)
  # (patch 0136) the title follows the outcome: closed once the tariff check
  # (or the adoption reading) says no
  closed <- (!is.null(tc) && !identical(tc$reading, "proceed to a release")) || (!is.null(ck) && !identical(ck$reading, "adopt-candidate"))
  title <- if (closed) "A ridge that does not scale with price volatility was tested and not adopted (patches 0132\u20130136)."
           else "A ridge that does not scale with price volatility is being tested (patches 0132\u20130135; not in the published data)."
  out <- sprintf(paste0("\n- **", title, "** ",
                        "Under `--stage2-ridge-scale cell` each cell's Stage-2b data term is divided by its own noise variance and \u03bb becomes the prior precision ",
                        "1/\u03c4\u00b2 of ln \u03b3 around the product prior. At known truth it recovers importer differences within a product at r %s / %s (\u03c4\u00b2 = 0.1) ",
                        "against %s / %s under the shipped ridge, keeping the product-level signal (verdict by the rule: \"%s\"; `docs/results/known_truth_ridge.md`); ",
                        "exporter differences within a cell stay unrecovered."),
                 f2(t1$within_good_gamma_r[[1]]), f2(t1$within_good_gamma_r[[2]]), f2(sh$within_good_gamma_r[[1]]), f2(sh$within_good_gamma_r[[2]]), req(r5, "verdict"))
  if (!is.null(keb)) {
    r6 <- req(req(keb, "readings"), "R6_eb"); pw <- req(r6, "per_world")
    ratio <- stats::median(vapply(pw, function(z) as.numeric(z$tau2_eb) / as.numeric(z$true_var), 0))
    out <- paste0(out, sprintf(paste0(" \u03c4\u00b2 is set by empirical Bayes from two halves of the years (alternate four-year blocks, so that no year's level enters both): ",
                                      "at known truth the estimate lands in the useful range in %s of the six simulated worlds, overstating the true variance by a median %s%%."),
                               sprintf("%.0f%%", 100 * as.numeric(req(r6, "share_in_range"))), sprintf("%.0f", 100 * (ratio - 1))))
  }
  if (!is.null(eb) && !is.null(ck)) {
    out <- paste0(out, sprintf(paste0(" On the 2%% product subsample it gives \u03c4\u00b2 = %s; there, importer differences within a product reproduce across the halves at %s ",
                                      "against %s under the shipped ridge, and product medians move by a median %s%% (`docs/results/ridge_tau2_check.md`)."),
                               format_num(as.numeric(req(req(eb, "tau2"), "tau2_eb")), 2L), format_num(as.numeric(req(req(ck, "candidate"), "pearson")), 3L),
                               format_num(as.numeric(req(req(ck, "shipped"), "pearson")), 3L), sprintf("%.0f", 100 * (exp(as.numeric(req(ck, "product_median_shift"))) - 1))))
  }
  if (!is.null(tc)) {
    out <- paste0(out, sprintf(" Cell-level `opt_tariff` reproduces across the halves at %s against %s under the shipped ridge (the rule fixed beforehand allowed 0.02 less; verdict: \"%s\"; `docs/results/ridge_tariff_check.md`).",
                               format_num(as.numeric(req(tc, "tariff_candidate")), 3L), format_num(as.numeric(req(tc, "tariff_shipped")), 3L), req(tc, "reading")))
    if (!is.null(tc$gamma_candidate) && !is.null(tc$gamma_shipped))
      out <- paste0(out, sprintf(" Row-level ln \u03b3 reproduces at %s against %s.", format_num(as.numeric(tc$gamma_candidate), 3L), format_num(as.numeric(tc$gamma_shipped), 3L)))
  }
  if (closed)
    out <- paste0(out, " At this \u03c4\u00b2 the looser shrinkage admits more noise than signal in the published columns, so the shipped ridge stays; the flags remain in the code, off by default (`docs/methodology/stage2_country.md`).")
  out
}


# --- Stage-2 DGP harness line (G4, v0.4.1) ---------------------------------
# One rendered sentence for the validation section, built from
# results/stage2_dgp_summary.json. NULL-tolerant on the fields added in
# v0.4.1 (test_D / test_E) so the README builds against both the v0.4.0
# import-only artifact and the extended import+export one.

dgp_harness_line <- function(dgp) {
  if (is.null(dgp)) {
    return("Not run yet.")
  }
  verdict  <- if (isTRUE(req(dgp, "overall_pass"))) "All tests passed" else "**Some tests FAILED**"
  meta     <- req(dgp, "meta")
  coverage <- if (!is.null(dgp$test_D))
    "the import and the export side, Eqs. (10) and (11), the latter with [the signs that Eqs. (8) and (9) give](docs/methodology/eq11_sign_correction.md)"
  else
    "the import side only, Eq. (10)"
  quick_note <- if (isTRUE(meta$quick)) ", a short run that no release should rest on" else ""
  # (patch 0110) Test F: the export side against the model's primitives
  if (!is.null(dgp$test_F)) {
    fg <- dgp$test_F$grid
    sh <- max(vapply(fg, function(x) if (!isTRUE(all.equal(x$gam_I, x$gam_V))) x$resid_ratio_share else 0, 0))
    va <- max(vapply(fg, function(x) x$resid_ratio_value, 0))
    coverage <- sprintf("%s. On export values, the form used since v0.11.0, the export side holds (its residual at the truth is at most %.1f%% of the outcome); in shares, the form of the printed Eq. (8), it misses by up to %.1f%% when \u03b3_I \u2260 \u03b3_V", coverage, 100 * va, 100 * sh)
  }
  sprintf("%s on %s (commit `%s`, seed %s%s): %s.",
          verdict, substr(req(meta, "timestamp"), 1, 10), req(meta, "git_rev"), req(meta, "seed"), quick_note, coverage)
}

# --- Asymmetry conditional -------------------------------------------------
# stage2b$n_importers_asymmetry_vs_stage1 = stage1.n_importers - stage2b.n_importers.
# Currently 1. Prose has to change shape on 0 and >1; the helper encapsulates
# all three branches so the template stays readable.

# Pillar-2 direction phrases (v0.5.1): the README used to hard-code
# "yield declining as sample size grows" and "predominantly downward". Both
# were artifacts of the pre-0020 harness (row/label misalignment); the wording
# is now derived from the JSON so the sentence cannot contradict the numbers.
yield_direction_phrase <- function(t1b) {
  lo <- req(t1b, "success_rate_at_smallest_n")
  hi <- req(t1b, "success_rate_at_largest_n")
  if (hi > lo + 0.02) "rises" else if (hi < lo - 0.02) "falls" else "is flat"
}
sigma_bias_sign_phrase <- function(t1a) {
  b <- sapply(t1a, function(x) x$sigma_bias)
  n_neg <- sum(b < 0); n <- length(b)
  sprintf("negative at %d of %d grid points", n_neg, n)
}

# v0.6.0 (patch 0031): boundary-HLIML cells (adjust 6/7/8, routed only where
# the closed form and Step 2 both failed). Silent when the run has none
# (v0.5.x tables), so the sentence is unchanged for legacy JSONs.
# (patch 0051) SE clause for the boundary sentence, driven by the run's own
# edge_se block (absent on pre-v0.7.1 JSONs -> the old "no SE" reading).
edge_se_clause <- function(es) {
  if (is.null(es) || !identical(es[["method"]], "hncs")) return(", no SE")
  n_se <- es[["n_boundary_with_se"]]
  if (is.null(n_se)) n_se <- es[["n_boundary_with_sigma_se"]]   # pre-0055 JSON
  sprintf("; SEs from the HNCS sandwich projected onto the edge on %s of them (\u03c3 on the \u03c9 edges, \u03c9 on the \u03c3-cap edge); `edge_se_status` names the %s where the projected curvature was not usable",
          format_int(n_se + 0L), format_int(es[["n_boundary_status_fail"]] + 0L))
}

# (patch 0064) Step-2 VCE clause for the Standard-errors bullet, driven by
# the run's own step2_vce block (absent, or rule "legacy", on tables shipped
# before v0.7.3 -> empty, so the bullet is byte-identical on old JSONs).
step2_vce_clause <- function(sv) {
  if (is.null(sv) || !identical(sv[["method"]], "kclass")) return("")
  f2 <- function(x) sprintf("%.2f", x)
  sprintf(" Stage-1 `sigma_se` on the %s Step-2 (Fuller LIML fallback) cells uses the k-class sandwich from v0.7.3; through v0.7.2 an OLS meat overstated it several-fold. Median relative SE (`sigma_se`/`sigma`): %s on Step-2 cells, %s on interior HLIML cells, %s on boundary cells.",
          format_int(sv[["n_step2"]] + 0L), f2(sv[["rel_se_median_step2"]]),
          f2(sv[["rel_se_median_hliml"]]), f2(sv[["rel_se_median_boundary"]]))
}

# (patch 0064) Exporter-cluster bootstrap clause, driven by
# results/bootstrap_se_summary.json (emitted by 00_setup.R only from a
# branch-tagged per-cell file; absent -> empty). Greek/symbols as Unicode
# escapes to keep this file ASCII-clean (see asymmetry_phrase).
bootstrap_clause <- function(bs) {
  if (is.null(bs) || is.null(bs[["by_route"]])) return("")
  br <- bs[["by_route"]]
  g <- function(route, key) br[[route]][[key]]
  f2 <- function(x) sprintf("%.2f", x)
  pc <- function(x) sprintf("%.0f%%", 100 * x)
  s2f <- bs[["step2_by_f"]]
  f7 <- if (!is.null(s2f) && !is.null(s2f[["F>=7"]])) s2f[["F>=7"]][["ratio_mad_same_median"]] else NA_real_
  # (patch 0065) the medians are over the core cells -- three-exporter cells
  # resample to near-degenerate panels and F-undefined cells barely
  # bootstrap; say so, and say how many, rather than imply all cells.
  n_core <- bs[["n_cells_core"]]
  core_phrase <- if (!is.null(n_core) && n_core < bs[["n_cells"]])
    sprintf("; medians over the %s cells with at least four exporters and a defined weak-instrument F", format_int(n_core + 0L)) else ""
  paste0(
    sprintf(" An exporter-cluster bootstrap (%s cells \u00d7 %s replicates, branch-tagged; `validation/bootstrap_se_cells.csv`%s) puts the robust (MAD) dispersion of the replicates that stay on a cell's own branch at %s\u00d7 the analytic SE for interior HLIML cells, %s\u00d7 for boundary cells and %s\u00d7 for Step-2 cells, with %s, %s and %s of replicates staying on the published branch; the unconditional SD-based ratios are %s\u00d7, %s\u00d7 and %s\u00d7, the difference being branch switching and heavy tails.",
            format_int(bs[["n_cells"]] + 0L), format_int(bs[["B"]] + 0L), core_phrase,
            f2(g("hliml", "ratio_mad_same_median")), f2(g("hliml_boundary", "ratio_mad_same_median")), f2(g("step2_weighted", "ratio_mad_same_median")),
            pc(g("hliml", "share_same_route_median")), pc(g("hliml_boundary", "share_same_route_median")), pc(g("step2_weighted", "share_same_route_median")),
            f2(g("hliml", "ratio_sd_median")), f2(g("hliml_boundary", "ratio_sd_median")), f2(g("step2_weighted", "ratio_sd_median"))),
    if (is.finite(f7)) sprintf(" Step-2 cells with strong instruments (Kleibergen-Paap F \u2265 7) sit at %s\u00d7 within their own branch: their \u03c3 depends on which exporters the cell contains, so read Step-2 `sigma_se` as a composition-conditional lower bound and consult the per-cell bootstrap dispersion alongside it.", f2(f7)) else ""
  )
}

# (patch 0080) Optimizer-fallback clause for the gamma-heterogeneity bullet,
# driven by results/stage2_fallback_census.json (emitted by
# analysis/stage2_fallback_census.R from the rc run's universe fallback table);
# empty when the JSON is absent, so the README is byte-identical at apply.
# The template reads it with r[["stage2_fallback_census"]] (exact): r$... would
# partial-match any other results/*.json whose name extends it.
fallback_clause <- function(p) {
  # (patch 0109) p is a pick_census() result: "On the shipped table" only when
  # the census was computed on it, otherwise the table it was computed on.
  fc <- p$data
  if (is.null(fc) || is.null(fc[["n_cells"]])) return("")
  pc <- function(x) sprintf("%.0f%%", 100 * x)
  where <- if (isTRUE(p$fresh)) "On the shipped table" else
    sprintf("On the %s table (the census has not been re-run on the shipped table)", p$vintage)
  if (fc[["n_cells"]] == 0) return(sprintf(" %s no cell needed the restart (`docs/results/%s.md`).", where, p$key))   # patch 0182: the search in ln gamma
  # (patch 0118) "reached that cap" -> "did not converge": the restart runs for every
  # cell whose L-BFGS-B fit did not converge, mostly a failed line search (code 52).
  codes <- fc[["lbfgsb_codes"]]
  ne <- as.numeric(.nz(fc[["n_lbfgsb_error"]], 0)); nc <- as.numeric(.nz(fc[["n_comparable"]], fc[["n_cells"]]))
  cs <- if (is.null(codes)) "" else sprintf(" (code 52, a failed line search, on %s; code 1, the iteration cap, on %s%s)",
                                            format_int(.nz(codes[["52"]], 0) + 0L), format_int(.nz(codes[["1"]], 0) + 0L),
                                            if (ne > 0) sprintf("; an error on %s", format_int(ne)) else "")
  # (patch 0182) the restart is compared where both searches gave a point
  if (ne > 0) return(sprintf(" %s the L-BFGS-B fit did not converge on %s cells%s and the restart ran; where both gave a point, its objective was higher than the discarded one on %s of %s cells (%s), and it had reported convergence on %s of the %s cells (`docs/results/%s.md`).",
                             where, format_int(fc[["n_cells"]] + 0L), cs, format_int(fc[["n_nm_worse"]] + 0L), format_int(nc), pc(fc[["share_nm_worse"]]), format_int(fc[["n_nm_converged"]] + 0L), format_int(fc[["n_cells"]] + 0L), p$key))
  sprintf(" %s the L-BFGS-B fit did not converge on %s cells%s and the restart ran; its objective was higher than the discarded point on %s of them (%s), and it had reported convergence on %s, rows that v0.8.2 labelled `ok` at a stalled point (`docs/results/%s.md`).",
          where, format_int(fc[["n_cells"]] + 0L), cs, format_int(fc[["n_nm_worse"]] + 0L), pc(fc[["share_nm_worse"]]),
          format_int(fc[["n_nm_converged"]] + 0L), p$key)
}

boundary_phrase <- function(rs, n_cells, es = NULL) {
  bt <- rs[["boundary_total"]]
  if (is.null(bt) || !is.finite(bt) || bt == 0) return("")
  # \u03c9 / \u03c3 = omega / sigma, written as Unicode escapes so this file
  # stays ASCII-clean (see asymmetry_phrase); the literal Greek letters used
  # here before patch 0045 rendered as raw bytes under a non-UTF-8 locale and
  # broke the README lock check there.
  sprintf("; a further %s (%s cells) are constrained boundary HLIML optima -- %s on the \u03c9 floor, %s at the \u03c3 cap, %s at the \u03c9 cap -- routed where the closed-form HLIML point was inadmissible and Step 2 supplied no admissible \u03c9 (`final_source == \"hliml_boundary\"`%s)",
          format_pct(bt, n_cells), format_int(bt),
          format_int(rs[["boundary_omega_floor"]]), format_int(rs[["boundary_sigma_cap"]]),
          format_int(rs[["boundary_omega_cap"]]), edge_se_clause(es))
}

# beyond_inf_phrase (patch 0047): quantifies the v0.6.1 defect from the
# run's own table when the run still carries it (rule "floor"), and is
# silent under reject, where the count is zero by construction. The README
# never states a number the current data cannot reproduce.
beyond_inf_phrase <- function(no) {
  n <- no[["n_cf_beyond_inf_interior"]]
  if (is.null(n) || is.na(n) || n == 0) return("")
  sprintf(" (%s cells, %s of the universe, in this table)", format_int(n),
          format_pct(n, no[["denominator"]]))
}

asymmetry_phrase <- function(n_asym) {
  if (n_asym == 0L) {
    return("")  # no parenthetical at all
  } else if (n_asym == 1L) {
    return(" (one importer present at Stage 1 has no country-pair \u03b3 at Stage 2b after the minimum-destinations filter)")
  } else {
    return(sprintf(" (%s importers present at Stage 1 have no country-pair \u03b3 at Stage 2b after the minimum-destinations filter)",
                   format_int(n_asym)))
  }
}
# Note: \u03b3 is the Greek lowercase gamma. Written as a Unicode escape
# rather than the literal character so this file stays ASCII-clean and
# diffs trivially against any editor / git config. R unescapes \uXXXX in
# string literals regardless of source-file encoding.

# --- patch 0168 phrases (release v0.13.0) -------------------------------------
# The configuration v0.13.0 ships (patches 0165-0168): the closed-form profile, two gamma_V
# refreshes after the update, the 2a2b scope (the published Stage 2a is the re-run at the
# updated sigma), no sigma tail in the trim once sigma is the shrunk update, and the level for
# the unprofiled cells that had a Stage-1 sigma. The phrases read stage2b_summary.json -- the
# pass-log columns of the sigma_update block and the gamma_v_refresh block (00_setup.R, patch
# 0168) -- and the sensitivity censuses, and keep the v0.12.x wording on a summary without
# those fields, so each sentence follows the table it describes.
su_str <- function(s2b, key) {
  blk <- s2b[["sigma_update"]]; v <- if (is.null(blk)) NULL else blk[[key]]
  if (is.null(v) || length(v) != 1L || is.na(v) || identical(as.character(v), "NA")) NA_character_ else as.character(v)
}
gvr_steps <- function(s2b) { g <- s2b[["gamma_v_refresh"]]; if (is.null(g) || is.null(g[["steps"]])) list() else g[["steps"]] }
gvr_n <- function(s2b) length(gvr_steps(s2b))
gvr_step <- function(s2b, i, key) {
  st <- gvr_steps(s2b); if (length(st) < i) return(NA_real_)
  v <- suppressWarnings(as.numeric(st[[i]][[key]])); if (length(v) != 1L || !is.finite(v)) NA_real_ else v
}
gvr_resid <- function(s2b, key) {
  g <- s2b[["gamma_v_refresh"]]; v <- if (is.null(g) || is.null(g[["resid"]])) NULL else g[["resid"]][[key]]
  v <- suppressWarnings(as.numeric(v)); if (length(v) != 1L || !is.finite(v)) NA_real_ else v
}
num_word <- function(n) if (length(n) == 1L && n %in% 1:12) c("one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve")[n] else format(n)   # patch 0182: to twelve (the cap)
.p1 <- function(v) if (is.na(v)) "n/a" else format_prop_pct(v)
.g2 <- function(v) if (is.na(v)) "n/a" else formatC(v, digits = 2, format = "g")
# (patch 0169) the stop rule the refreshes ran under (00_setup.R's gamma_v_refresh$rule; absent before 0169 or with no rule)
gvr_rule <- function(s2b) {
  g <- s2b[["gamma_v_refresh"]]; ru <- if (is.null(g)) NULL else g[["rule"]]
  if (is.null(ru) || !length(ru)) return(NULL)
  u <- suppressWarnings(as.numeric(ru[["until"]])); cp <- suppressWarnings(as.numeric(ru[["cap"]]))
  if (length(u) != 1L || !is.finite(u) || u <= 0) return(NULL)
  list(until = u, cap = if (length(cp) == 1L && is.finite(cp)) as.integer(cp) else NA_integer_, met = isTRUE(as.logical(ru[["met"]])))
}
.tol_pct <- function(u) sprintf("%g%%", 100 * u)
.ord_word <- function(i) if (length(i) == 1L && i %in% 1:12) c("first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth", "eleventh", "twelfth")[i] else sprintf("%dth", i)
# (patch 0174) the sticky lookup (patches 0172-0173; the default since 0173, first shipped in v0.15.0):
# stage2b_summary.json's gamma_v_refresh$sticky (00_setup.R), NULL when no refresh ran with it -- the
# first sticky refresh, how many, and the rows the last one kept. Through patch 0173 a table refreshed
# with it stopped the build (gvr_sticky_guard); since 0174 the README and the record word it.
gvr_sticky <- function(s2b) {
  g <- s2b[["gamma_v_refresh"]]; sk <- if (is.null(g)) NULL else g[["sticky"]]
  if (is.null(sk) || !length(sk)) return(NULL)
  fr <- suppressWarnings(as.integer(sk[["from"]]))
  if (length(fr) != 1L || is.na(fr)) return(NULL)
  n <- suppressWarnings(as.integer(sk[["n_sticky"]])); k <- suppressWarnings(as.numeric(sk[["carried_last"]]))
  list(from = fr, n = if (length(n) == 1L) n else NA_integer_, kept = if (length(k) == 1L && is.finite(k)) k else NA_real_)
}
no_stage1_rows <- function(s2b) isTRUE(su_field(s2b, "n_stage1") == 0)

# (patch 0171) when the refreshes reach the cap without meeting the stop rule, what the rows still moving
# do: results/refresh_settling_census_<release>.json (SETTLE, analysis/refresh_settling_census.R). Empty
# when the rule was met, there is no rule, or no census.
.p0 <- function(v) if (is.null(v) || !length(v) || is.na(v)) "n/a" else sprintf("%.0f%%", 100 * as.numeric(v))
gvr_settle_facts <- function(s2b, settle) {
  ru <- gvr_rule(s2b)
  if (is.null(settle) || is.null(settle$data) || is.null(ru) || isTRUE(ru$met)) return(NULL)
  L <- settle$data[["last"]]
  if (is.null(L) || !length(L$movers) || as.numeric(L$movers) == 0) return(NULL)
  # (patch 0174) the census reading words the clause and the section; a census without one is v0.14.0's kind
  rd <- settle$data[["reading"]]
  rd <- if (is.null(rd) || !length(rd) || is.na(rd[[1]])) "UNSETTLED" else toupper(as.character(rd[[1]]))
  if (!rd %in% c("UNSETTLED", "DRIFT", "TWO-VALUE CYCLE", "SETTLED")) rd <- "UNSETTLED"
  list(movers = format_int(L$movers), refresh = .ord_word(as.integer(L$refresh)), tier1 = .p0(L$tier1_share),
       goods = format_int(L$goods), goods_total = format_int(L$goods_total), back = .p0(L$back_share),
       reversed = .p0(L$reversed_share), doc = sprintf("`docs/results/%s.md`", settle$key), reading = rd)
}
gvr_settle_clause <- function(s2b, settle) {
  f <- gvr_settle_facts(s2b, settle)
  if (is.null(f)) return("")
  who <- sprintf("of the %s rows the %s refresh moved by more than 1%% (%s of them Tier 1, in %s of %s goods)", f$movers, f$refresh, f$tier1, f$goods, f$goods_total)
  switch(f$reading,
    "DRIFT" = sprintf(paste0(" The rows still moving at the end are still converging: %s, %s were back within 1%% of their value two refreshes earlier, and only %s of the rows that moved by more than 1%% in both of the last two refreshes reversed direction (%s) \u2014 ",
                             "they drift toward their fixed point, so more refreshes would move them further. For them the published \u03b3 is where the %s refresh left it, not a fixed point; `gamma_v_resid` above 0.01 marks them."),
                      who, f$back, f$reversed, f$doc, f$refresh),
    "TWO-VALUE CYCLE" = sprintf(paste0(" The rows still moving at the end alternate between two values: %s, %s were back within 1%% of their value two refreshes earlier, and %s of the rows that moved by more than 1%% in both of the last two refreshes reversed direction (%s). ",
                                       "For them the published \u03b3 is the value the %s refresh landed on, one of the two; `gamma_v_resid` above 0.01 marks them."),
                                who, f$back, f$reversed, f$doc, f$refresh),
    "SETTLED" = sprintf(paste0(" The rows still moving at the end are few: %s, %s were back within 1%% of their value two refreshes earlier (%s); on the rows that census reads the last refresh moved at most 1%% of them and of cells by more than 1%%. ",
                               "For them the published \u03b3 is where the %s refresh left it; `gamma_v_resid` above 0.01 marks them."),
                        who, f$back, f$doc, f$refresh),
    sprintf(paste0(" The rows still moving at the end do not settle: %s, ",
                   "%s were back within 1%% of their value two refreshes earlier, and %s of the rows that moved by more than 1%% in both of the last two refreshes reversed direction (%s). ",
                   "For them the published \u03b3 is where the %s refresh left it, not a fixed point; `gamma_v_resid` above 0.01 marks them."),
            who, f$back, f$reversed, f$doc, f$refresh))
}
# (patch 0174) the sticky lookup in the record's section 12: what it is, what the 2% rehearsal read
# (results/refresh_sticky_census.json, patch 0173) and the rows the last refresh kept. Empty without it.
gvr_sticky_record <- function(s2b, sticky = NULL) {
  sk <- gvr_sticky(s2b)
  if (is.null(sk)) return("")
  v <- if (is.null(sticky)) NULL else sticky[["verdict"]]
  rh <- if (is.null(v) || is.null(v$met) || is.null(v$runs) || is.null(v$same_products)) "" else
    sprintf("; on the 2%% runs it met the rule in %s of %s and left the product table the same in %s (`docs/results/refresh_sticky_census.md`)",
            num_word(as.integer(v$met)), num_word(as.integer(v$runs)),
            if (identical(as.integer(v$same_products), as.integer(v$runs))) sprintf("all %s", num_word(as.integer(v$runs))) else num_word(as.integer(v$same_products)))
  sprintf(" Since v0.15.0 the refreshes from the %s on run with the sticky lookup (patches 0172\u20130173): a row that drops out of the exporter \u03b3_V lookup between refreshes keeps its last value instead of falling back to the Stage-2a regional median%s; on the full data it did not meet the rule within the cap%s.",
          .ord_word(sk$from), rh, if (is.na(sk$kept)) "" else sprintf(", and the last refresh kept %s such rows", format_int(sk$kept)))
}
gvr_settle_section <- function(s2b, settle, damp = NULL, sticky = NULL) {
  f <- gvr_settle_facts(s2b, settle)
  if (is.null(f)) return("")
  ru <- gvr_rule(s2b); n <- gvr_n(s2b)
  dv <- if (is.null(damp)) NULL else damp[["verdict"]]
  dtxt <- if (is.null(dv)) "" else
    sprintf(" Damping the refreshes (patch 0170) met the rule on %s of %s 2%% runs but its endpoint could not be shown to be the undamped refreshes' (the same-point check passed on %s), so by the rule fixed before the rehearsal it is not used (`docs/results/refresh_damp_census.md`).",
            num_word(as.integer(dv$met)), num_word(as.integer(dv$runs)),
            if (as.integer(dv$same_point) == 0L) "none of them" else sprintf("%s of them", num_word(as.integer(dv$same_point))))
  title <- switch(f$reading, "DRIFT" = "stop before their tail has converged", "TWO-VALUE CYCLE" = "leave a tail that alternates between two values",
                  "SETTLED" = "stop at the cap with a small tail", "leave a tail that does not settle")
  what <- switch(f$reading,
    "DRIFT" = sprintf("%s were back within 1%% of their value two refreshes earlier and only %s of those that moved in both of the last two refreshes reversed direction (%s): they drift toward their fixed point rather than jump back and forth, so more refreshes would move them further.",
                      f$back, f$reversed, f$doc),
    "TWO-VALUE CYCLE" = sprintf("%s were back within 1%% of their value two refreshes earlier and %s of those that moved in both of the last two refreshes reversed direction (%s): they alternate between two values.",
                                f$back, f$reversed, f$doc),
    "SETTLED" = sprintf("%s were back within 1%% of their value two refreshes earlier (%s); on the rows that census reads the last refresh moved at most 1%% of them and of cells.",
                        f$back, f$doc),
    sprintf("%s were back within 1%% of their value two refreshes earlier and %s of those that moved in both of the last two refreshes reversed direction (%s): they jump back and forth rather than converge.",
            f$back, f$reversed, f$doc))
  sprintf(paste0("\n- **\u00a712. The \u03b3_V refreshes %s (since v0.14.0).** The refreshes run until one moves fewer than %s of directly estimated rows and of cells' ",
                 "`opt_tariff` by more than 1%% (patch 0169), %s at most; in this release the %s still moved %s of rows and %s of cells%s.%s ",
                 "Of the %s rows the %s refresh moved by more than 1%%, %s are Tier 1 and they sit in %s of %s goods; %s%s ",
                 "Their published \u03b3 is where the last refresh left it; read `gamma_v_resid` above 0.01 as unsettled."),
          title, .tol_pct(ru$until), if (is.na(ru$cap)) "the cap" else num_word(ru$cap), f$refresh,
          .p1(gvr_step(s2b, n, "share_rows_gt_1pct")), .p1(gvr_step(s2b, n, "share_cells_tariff_gt_1pct")),
          if (n >= 3L) sprintf(" (the two before it: %s and %s, %s and %s)", .p1(gvr_step(s2b, n - 2L, "share_rows_gt_1pct")), .p1(gvr_step(s2b, n - 2L, "share_cells_tariff_gt_1pct")),
                               .p1(gvr_step(s2b, n - 1L, "share_rows_gt_1pct")), .p1(gvr_step(s2b, n - 1L, "share_cells_tariff_gt_1pct"))) else "",
          gvr_sticky_record(s2b, sticky),
          f$movers, f$refresh, f$tier1, f$goods, f$goods_total, what, dtxt)
}
# (patch 0210) the record's opening says why number 12 is missing when the refreshes have settled
record_gap_note <- function(s2b, settle, damp = NULL, sticky = NULL)
  if (nzchar(gvr_settle_section(s2b, settle, damp, sticky))) "" else " Number 12 is not in use: it was a limitation that this release no longer has."
# Known limitations, "Data and sample" (and record section 11): the update's sensitivity to the
# unit-value threshold, from the full-data census when there is one (patch 0168), else the 2% one
uv_curve_val <- function(p, thr, key) {
  cv <- if (is.null(p)) NULL else p[["trim_grid"]][["curve"]]
  for (z in cv) if (identical(as.character(z[["threshold"]]), thr)) {
    v <- suppressWarnings(as.numeric(z[[key]])); return(if (length(v) == 1L && is.finite(v)) v else NA_real_)
  }
  NA_real_
}
uv_census <- function(full, sub) if (!is.null(full) && !is.null(full$data[["trim_grid"]])) full else if (!is.null(sub)) list(data = sub, key = "sigma_update_sensitivity_census") else NULL
uv_threshold_phrase <- function(full, sub, detail = FALSE) {
  p <- uv_census(full, sub)
  if (is.null(p) || is.null(p$data[["trim_grid"]])) return("how the updated \u03c3 moves with the threshold has not been measured")
  f2 <- function(v) if (is.na(v)) "n/a" else format_num(v, 2L)
  curve4 <- function(d) c(f2(uv_curve_val(d, "off", "median_sigma")), f2(uv_curve_val(d, "3", "median_sigma")), f2(uv_curve_val(d, "2", "median_sigma")), f2(uv_curve_val(d, "1.5", "median_sigma")))
  v <- curve4(p$data); is_full <- !identical(p$key, "sigma_update_sensitivity_census")
  s <- sprintf("%s, with \u03b3 held at its final values, the median updated \u03c3 is %s untrimmed, %s at 3, %s at the shipped 2 and %s at 1.5, with no plateau",
               if (is_full) sprintf("on the full panel (the %s run's diagnostic)", release_of_suffix(sub("^sigma_update_sensitivity_census_", "", p$key))) else "on the 2% subsample",   # patch 0169: the census's release, not typed
               v[1], v[2], v[3], v[4])
  if (detail) s <- paste0(s, uv_threshold_detail(full, sub))
  paren <- c(if (is_full && !is.null(sub) && !is.null(sub[["trim_grid"]])) sprintf("the 2%% subsample: %s", paste(curve4(sub), collapse = " / ")),
             sprintf("`docs/results/%s.md`", p$key))
  sprintf("%s (%s)", s, paste(paren, collapse = "; "))
}
uv_threshold_detail <- function(full, sub) {
  p <- uv_census(full, sub); b <- if (is.null(p)) NULL else p$data[["trim_grid"]][["between_1.5_and_3"]]
  if (is.null(b)) return("")
  sprintf(", the level ln(\u03c3 \u2212 1) %s apart between 1.5 and 3, with a Spearman correlation of %s between the cells' values at those two",
          format_num(as.numeric(req(b, "level_gap")), 2L), format_num(as.numeric(req(b, "spearman")), 2L))
}
# --- end patch 0168 phrases ---------------------------------------------------

# --- patch 0182 phrases (release v0.16.0) -------------------------------------
# One sigma per product, set at the end of a run whose passes ran at one sigma for every cell. The phrases below replace
# the ones written for a sigma per cell (v0.12.0 to v0.15.0); they stop on a table of that kind, so the text and the
# table cannot part. What the older releases did is in the card's changelog.
one_sigma_per_product <- function(s2b) {
  if (!identical(su_str(s2b, "publish"), "product")) stop("README: this template describes a table with one sigma per product (stage2b_summary.json sigma_update$publish)", call. = FALSE)
  invisible(TRUE)
}
.pc0 <- function(v) sprintf("%.0f%%", 100 * as.numeric(v))
.steps_text <- function(s2b) {                       # "22.3, 4.8 and 1.5%" of rows and of cells, refresh by refresh
  j <- function(k) { v <- vapply(seq_len(gvr_n(s2b)), function(i) sprintf("%.1f", 100 * gvr_step(s2b, i, k)), ""); if (length(v) > 1L) paste(paste(v[-length(v)], collapse = ", "), "and", v[length(v)]) else v }
  sprintf("%s%% of rows and %s%% of cells", j("share_rows_gt_1pct"), j("share_cells_tariff_gt_1pct"))
}
# the Overview's bullet on sigma and the passes that follow it
overview_sigma_text <- function(s2b) {
  one_sigma_per_product(s2b); n <- gvr_n(s2b); ru <- gvr_rule(s2b); if (n < 1L || is.null(ru)) stop("README: the overview needs the refreshes and their stop rule (_gamma_v_refresh.csv)", call. = FALSE)
  sprintf(paste0("Stage 1's \u03c3 rests on the assumption that all exporters\n  of a cell share one \u03b3. After a first pass of Stage 2b, \u03c3 is solved again for every cell from\n  the import block of the Stage-2 objective at the estimated \u03b3, and Stages 2a and 2b run once\n  more at the median of these \u03c3, one number for every cell (%s). Stage 2b then repeats, each\n",
                 "  time with an exporter's \u03b3 at its reference destination (\u03b3_V) taken from the pass before, %s. In the finished\n  table every product carries one \u03c3, the same for all importers: the median over its cells'\n  solutions, pulled toward the common number where they are few."),
          su_num(s2b, "level_sigma"),
          if (ru$met) sprintf("until a pass moves fewer than %s of\n  directly estimated rows and of cells' `opt_tariff` by more than 1%% (%s passes in this release)", .tol_pct(ru$until), num_word(n))
          else sprintf("until a pass moves fewer than %s of\n  directly estimated rows and of cells' `opt_tariff` by more than 1%%, or %s times (in this release the\n  %s still did not meet that rule)", .tol_pct(ru$until), num_word(ru$cap), .ord_word(n)))
}
# What the released configuration recovers at known truth: means over the panels of validation/known_truth_release.R
ktr_mean <- function(ktr, k, error = "baci", arm = "release") {
  x <- Filter(function(z) identical(z$error, error) && identical(z$arm, arm), req(ktr, "runs")); if (!length(x)) return(NA_real_)
  mean(vapply(x, function(z) as.numeric(req(z, k)), 1))
}
.r2 <- function(v) if (is.na(v)) "n/a" else format_num(v, 2L)
.ktr_core <- function(ktr) sprintf("the published \u03c3, median \u03b3 and median `opt_tariff` of a product correlate with the true ones at %s, %s and %s; between the importers of a product \u03b3 and `opt_tariff` do so at %s and %s, and between the exporters of a cell \u03b3 at %s",
                                   .r2(ktr_mean(ktr, "products_sigma_r")), .r2(ktr_mean(ktr, "products_gamma_r")), .r2(ktr_mean(ktr, "products_tariff_r")), .r2(ktr_mean(ktr, "within_good_gamma_r")), .r2(ktr_mean(ktr, "within_good_tariff_r")), .r2(ktr_mean(ktr, "within_r")))
release_truth_overview <- function(ktr, k = NULL) {
  if (is.null(ktr)) return("")
  like <- if (is.null(k)) "" else " Where prices and sales move as BACI's do, \u03c3 is recovered less well."
  sprintf("\n\nChecked against known truth (`validation/known_truth_release.R`): on synthetic panels built to the estimator's own assumptions, with one-off errors in the quantities as BACI's show them, %s.%s On the supply side read products, not pairs; see Known limitations.", .ktr_core(ktr), like)
}
release_truth_support <- function(ktr, kf = NULL, prc = NULL, k = NULL) {
  if (is.null(ktr)) return("")
  order <- if (is.null(prc)) "" else { q <- Filter(function(z) as.integer(z$lag) == 3L, req(prc$data, "products"))[[1L]]; sprintf(" Prices bear out part of the products' order by \u03b3: it goes with their own price response at a rank correlation of %s (95%% interval %s to %s).", .sg(q$with_published, 2L), .sg(q$with_published_lo, 2L), .sg(q$with_published_hi, 2L)) }
  flat <- if (is.null(kf)) "" else sprintf(" Where supply is nearly flat, as prices suggest for BACI, the products' three are %s, %s and %s (`docs/results/known_truth_flat_supply.md`).", .r2(.kf_mean(kf, "products_sigma_r")), .r2(.kf_mean(kf, "products_gamma_r")), .r2(.kf_mean(kf, "products_tariff_r")))
  if (!is.null(k)) flat <- paste0(flat, sprintf(" Where prices and sales hardly correlate, as on BACI, \u03c3's is %s (`docs/results/known_truth_sigma_level.md`).", .skl_range(k, "r")))
  sprintf(" On synthetic panels built to the estimator's own assumptions, with one-off errors in the quantities as BACI's show them (%d panels, %d products, %d importers), %s (`docs/results/known_truth_release.md`).%s The panels are far smaller than BACI, so the figures are not its own.%s",
          length(req(req(ktr, "meta"), "seeds")), as.integer(req(ktr$meta, "products")), as.integer(req(ktr$meta, "importers")), .ktr_core(ktr), flat, order)
}
# What a product's sigma may be read as: the check against CEPII's tariff-based elasticities (analysis/sigma_cepii_check.R)
sigma_meaning_sentence <- function(ce) {
  if (is.null(ce) || identical(ce[["reading"]], "NOT READ")) return("That products differ in it is established here; that they differ in how easily buyers switch between origins is not, for want of a comparison with an independent source.")
  p <- req(ce, "products"); z <- sprintf("%s (95%% interval %s to %s, %s products; `docs/results/sigma_cepii_check.md`)", .r2(as.numeric(p$spearman)), .r2(as.numeric(p$lo)), .r2(as.numeric(p$hi)), format_int(p$products))
  if (identical(req(ce, "reading"), "SUBSTITUTION") && as.numeric(p$spearman) < 0.3)   # with ~1,200 products an interval above zero is no sign of size (wording fixed 2026-12-26, before the numbers)
    return(sprintf("Across products it goes only weakly with CEPII's trade elasticities, which are identified from tariffs: Spearman correlation %s. So a higher \u03c3 is at most a loose sign of easier substitution between origins.", z))
  if (identical(req(ce, "reading"), "SUBSTITUTION")) sprintf("Across products it goes with CEPII's trade elasticities, which are identified from tariffs: Spearman correlation %s. So a higher \u03c3 can be read as easier substitution between origins.", z)
  else sprintf("Across products it does not go with CEPII's trade elasticities, which are identified from tariffs: Spearman correlation %s. Read it as a product's own number that comes back in other years, not as its ease of substitution.", z)
}
# the products' order of sigma against outside measures of substitution (analysis/sigma_order_census.R, validation/known_truth_shock_variances.R)
sigma_outside_text <- function(ce, so, sv) {
  if (is.null(so) || is.null(sv)) return(sigma_meaning_sentence(ce))
  if (!identical(req(so, "reading"), "MIXED") || !identical(req(sv, "reading")$spread, "PARTLY")) stop("README: the records on the products' order of sigma no longer read MIXED and PARTLY; the sentence on what it means has to be written again", call. = FALSE)
  o <- req(so, "orders"); d <- req(so, "described"); .g <- function(x, w = "") sprintf("%s (%s%s to %s)", .r2(as.numeric(x$new$est)), w, .r2(as.numeric(x$new$lo)), .r2(as.numeric(x$new$hi)))
  sprintf(paste0("The products' order comes back in other years and with other importers (codebook, `sigma`), but it goes only weakly with outside measures of how easily buyers switch between origins: at %s with CEPII's tariff-based elasticities and at %s with Rauch's classes, against %s and %s for v0.15.0's products, which hardly differed in \u03c3 (`docs/results/sigma_order_census.md`). ",
                 "Some of the spread need not be \u03c3: simulated products that share one \u03c3 but differ in how volatile their demand and supply are spread by %s in ln(\u03c3 \u2212 1), BACI's by %s (`docs/results/known_truth_shock_variances.md`). Read a product's \u03c3 as a loose guide to substitution, not as a ranking."),
          .g(req(o, "cepii"), "95% interval "), .g(req(o, "rauch")), .r2(as.numeric(o$cepii$old$est)), .r2(as.numeric(o$rauch$old$est)), .r2(as.numeric(sv$reading$flat_sd)), .r2(as.numeric(d$spread_new)))
}
sigma_order_record <- function(so, sv) {
  if (is.null(so) || is.null(sv)) return("")
  o <- req(so, "orders"); d <- req(so, "described"); e <- function(x) .r2(as.numeric(x$est)); p <- Filter(function(z) identical(z$panel, "prop"), sv$runs); m <- function(a) .r2(mean(vapply(Filter(function(z) identical(z$arm, a), p), function(z) as.numeric(z$rank_r), numeric(1)))); f <- d$face$skill_new; k <- stats::setNames(lapply(d$cls, function(z) format_num(as.numeric(z$new), 1L)), vapply(d$cls, function(z) z$cls, ""))
  sprintf(paste0(" The products' order against outside measures (rule fixed before any product's error share was looked at: %s): with CEPII's elasticities %s, v0.15.0's products %s; given the share of error in the product's unit values %s and %s. With the share of a product's lines that Rauch classes as exchange-traded or reference-priced %s and %s; given it %s and %s, so the error accounts for the gap against Rauch and for part of the one against CEPII. The median \u03c3 is %s for exchange-traded, %s for reference-priced and %s for differentiated products. The two outside measures go with each other at %s. At face value the products' differences bring \u03c3 no closer to CEPII's elasticities than one number for all would (share of the variance explained %+.2f, 95%% interval %+.2f to %+.2f). ",
                 "At known truth v0.16.0's order is the better one in every panel, also where products differ in how volatile their shocks are (%s against %s) and where the error grows with that volatility (rank correlation %s against %s), so why v0.15.0's follows CEPII's more closely is open (`docs/results/sigma_order_census.md`, `docs/results/known_truth_shock_variances.md`)."),
          req(so, "reading"), e(o$cepii$new), e(o$cepii$old), e(o$cepii$new_given), e(o$cepii$old_given), e(o$rauch$new), e(o$rauch$old), e(o$rauch$new_given), e(o$rauch$old_given), k[["exchange-traded"]], k[["reference price"]], k[["differentiated"]], .r2(as.numeric(d$cepii_rauch)), as.numeric(f$est), as.numeric(f$lo), as.numeric(f$hi),
          .r2(as.numeric(sv$reading$diff_r_new)), .r2(as.numeric(sv$reading$diff_r_old)), m("new"), m("old"))
}
# (patch 0189) gamma's level depends on sigma, and the ridge hides it. When demand for an exporter's goods rises by 1%, its price rises by
# gamma / (1 + sigma gamma) percent (demand x = b p^-sigma, supply p = x^gamma). same_response_gamma(): the gamma behind the same rise at another
# sigma, g / (1 + (s - at) g); NA where none is.
same_response_gamma <- function(g, s, at) { d <- 1 + (s - at) * g; ifelse(d > 0, g / d, NA_real_) }
.gl_parts <- function(s2b, at) {
  g <- as.numeric(req(s2b, "gamma_median")); s <- su_field(s2b, "level_sigma"); if (is.na(g) || is.na(s)) stop("README: the sentence on gamma's level needs the median gamma and the sigma the gammas were estimated at", call. = FALSE)
  o <- same_response_gamma(g, s, at); list(g = format_num(g, 3L), s = format_num(s, 3L), rise = g / (1 + s * g), at = sprintf("%s at \u03c3 = %g", ifelse(is.na(o), "no finite one", paste("of", vapply(o, .r2, ""))), at), gamma = g)
}
gamma_level_text <- function(s2b) {
  z <- .gl_parts(s2b, c(2.5, 4))
  sprintf(paste0(" The level of \u03b3 depends on it, and neither `gamma_se` nor the published \u03b3 shows how much. An exporter's prices and values tie \u03b3 and \u03c3 together without fixing either: behind the median \u03b3, %s, stands a price that rises by %.2f%% when demand rises by 1%%, \u03b3 / (1 + \u03c3\u03b3), and the same rise would mean a \u03b3 %s and %s. ",
                 "At another \u03c3 the published \u03b3's would move far less than that, because the ridge keeps them near their product's prior. So `gamma_se` says too little about the level of `gamma` (record \u00a79); what prices say about it is in Known limitations."),
          z$g, z$rise, z$at[1], z$at[2])
}
gamma_level_record <- function(s2b, shrink, ktu) {
  z <- .gl_parts(s2b, c(2.5, 3, 4)); m <- function(a, x, k) { v <- vapply(Filter(function(q) identical(q$arm, a) && (is.null(q[["solution"]]) || q$solution %in% c("first", "second")), x), function(q) as.numeric(req(q, k)), 1); mean(v) }
  kt <- if (is.null(ktu)) "" else { a <- m("u1", ktu$levels, "level_sigma"); b <- m("u2", ktu$levels, "level_sigma")
    sprintf(" At known truth \u03b3's estimated at a common \u03c3 of %s instead of %s raise the products' median \u03b3 by %s; at a \u03b3 of %s the same price response would mean %s (`results/known_truth_sigma_second_update.json`).", .r2(b), .r2(a),
            .pct1(exp(m("u2", ktu$runs, "products_gamma_level") - m("u1", ktu$runs, "products_gamma_level")) - 1), z$g, .pct1(same_response_gamma(z$gamma, a, b) / z$gamma - 1)) }
  sprintf(paste0(" **The level of \u03b3 depends on \u03c3 as well**, and no standard error here shows it. When demand for an exporter's goods rises by 1%%, its price rises by \u03b3 / (1 + \u03c3\u03b3) percent. At the median \u03b3 (%s) and the common \u03c3 (%s) that is %.3f, and the same number means a \u03b3 %s, %s and %s: ",
                 "an exporter's prices and values tie its \u03b3 to \u03c3 and fix neither. The published \u03b3's follow \u03c3 far less than that, because the ridge keeps them near their product's prior (median `gamma_shrink_wt` %s) and, in Stage 2a, that prior near Stage 1's. When v0.12.0 solved \u03c3 again, a directly estimated row's \u03b3 moved by 3.6%% at the median and by 48%% at the 90th percentile, and the median \u03b3 from 0.804 to 0.822 (`docs/results/known_truth_eq11.md`, section 11).%s ",
                 "A level of \u03b3 that stays where it is when \u03c3 moves comes from the prior; the data do not confirm it."),
          z$g, z$s, z$rise, z$at[1], z$at[2], z$at[3], format_num(req(shrink$data$q1$shrink_wt, "p50")), kt)
}
# (patch 0193) the level of gamma against what prices show: the newest analysis/price_response_census.R, `fresh` if it was made on the shipped table.
# It takes 20 to 40 minutes and the raw data, so a release that changes gamma may come before it: the text then names the table it was made on.
pick_price_response <- function(res = r) {
  p <- pick_latest("price_response_census", res); if (is.null(p)) return(NULL)
  p$vintage <- release_of_suffix(sub("^price_response_census_", "", p$key)); sha <- p$data$meta[["stage2b_sha256"]]
  p$fresh <- if (is.null(sha)) identical(p$vintage, release_tag) else identical(tolower(sha), shipped_sha256())
  if (!p$fresh) p$fresh <- identical(split_from(res[["country_table_split"]]), p$vintage)   # patch 0196
  p
}
# (patch 0196) the release whose country table the shipped two files are, value for value (scripts/split_supply_side.R --from); NULL where the record
# is missing, is not about the shipped files, or names none
split_from <- function(z, sha = shipped_sha256()) if (!is.null(z) && identical(tolower(z$main$sha256), sha)) z$meta[["from"]]
supply_file_origin <- function(z) {
  f <- split_from(z); paste0("Through v0.16.1 these columns were in the main table", if (is.null(f)) "." else sprintf("; every value here is the one that %s had there.", f))
}
.sg <- function(v, d) sub("-", "\u2212", formatC(as.numeric(v), digits = d, format = "f"), fixed = TRUE)
.prc_row <- function(p, part, lag = 3L, sample = "all", years = "all") {
  x <- Filter(function(z) identical(z$sample, sample) && identical(z$years, years) && as.integer(z$lag) == lag, req(p$data, part))
  if (length(x) != 1L) stop(sprintf("README: %s has %d rows '%s, %s, %d years' in %s", p$key, length(x), sample, years, lag, part), call. = FALSE)
  x[[1L]]
}
.prc_iv <- function(x, d, lead = "95% interval ") sprintf("%s%% (%s%s to %s)", .sg(x$response, d), lead, .sg(x$lo, d), .sg(x$hi, d))
.k2 <- function(v) trimws(.g2(as.numeric(v)))
.prc_check <- function(p) if (!identical(as.character(req(p$data$reading, "pairs")), "TOO HIGH")) stop("README: ", p$key, " reads ", p$data$reading$pairs, "; only TOO HIGH has a wording", call. = FALSE)
.prc_on <- function(p) if (isTRUE(p$fresh)) "" else sprintf(", measured on the %s table", p$vintage)
# (patch 0195) whether an exporter has one supply curve for all that it sells: the newest analysis/exporter_supply_census.R. It reads prices and
# sales and none of our estimates, so a later release does not date it.
pick_exporter_supply <- function(res = r) pick_latest("exporter_supply_census", res)
.exs_check <- function(x) if (!identical(as.character(req(x$data$reading, "curve")), "NO SHARED CURVE")) stop("README: ", x$key, " reads ", x$data$reading$curve, "; only NO SHARED CURVE has a wording", call. = FALSE)
# the first section's paragraph, word for word on the card as well
# (patch 0210) "1% more" is by value in what is measured and by quantity in the definition of γ; the texts say which, and how the two go together.
supply_level_text <- function(p, x = NULL, g = NULL) {
  if (is.null(p)) return(""); .prc_check(p); a <- .prc_row(p, "pairs"); k <- req(p$data, "factor")
  all <- if (is.null(x)) "" else { .exs_check(x); sprintf("Even a very large buyer can move an exporter's prices only a little: the exporter's price in one market rises by %s when its sales to all markets grow by 1%% because its other markets have grown. ", .prc_iv(.prc_row(x, "slopes"), 2L, "")) }
  sprintf(paste0("**The main table has no supply side, because prices do not bear out its level.** Soderbery's (2018) method also gives \u03b3, the inverse of the supply elasticity that an importer faces from an exporter, and an optimal tariff made from it. But when a market buys 1%% more from an exporter, by value, because demand there has grown, the exporter's price there rises by %s, not by the %s%% that the estimated \u03b3 imply%s.%s To match, every \u03b3 would have to be multiplied by %s, or by %s at most. ",
                 "%sSo supply is close to perfectly elastic as far as average prices between two countries show, and the estimated \u03b3 and tariffs are far too high. %s The estimates of supply are in a file of their own, for comparison with papers that use the method."),
          .prc_iv(a, 2L), .sg(a$implied, 2L), .prc_on(p), if (is.null(g)) "" else sprintf(" (\u03b3 itself is per 1%% more in quantity and therefore a larger number, %s at the median.)", .sg(g, 2L)), .sg(k$response, 2L), .sg(k$hi, 2L), all, order_size_text())
}
# (patch 0207) What can stand behind a flat average price: the slopes that another study finds for single orders (R/price_studies.R), and which of such
# worlds BACI rules out (validation/known_truth_order_size.R). The words are for two slopes that cancel, and for the reading of 2026-12-30.
PRICES <- local({ e <- new.env(); sys.source("R/price_studies.R", envir = e); e })
.ps_row <- function(id) { z <- PRICES$price_studies(); z <- z[z$id == id, ]; if (nrow(z) != 1L) stop("README: R/price_studies.R has no ", id, call. = FALSE); z }
.ps_check <- function() { a <- .ps_row("ganapati"); g <- .ps_row("ganapati_order"); d <- .ps_row("ganapati_discount"); if (!(a$lo < 0 && a$hi > 0 && g$lo > 0 && d$hi < 0)) stop("README: in R/price_studies.R the two slopes behind an average price do not cancel; the sentences need another wording", call. = FALSE) }
order_size_text <- function() { .ps_check(); sprintf("A single supplier is another matter. In US import records the price at a given order size rises when more is bought, and larger orders cost less ([Ganapati and Hottman 2026](%s)); in average prices, which are all that BACI has, the two cancel.", PRICES$PRICE_STUDIES_URL[["ganapati"]]) }
.kos_check <- function(k) { z <- req(k, "reading"); out <- vapply(z, function(x) isTRUE(x$ruled_out), NA); names(out) <- vapply(z, function(x) as.character(x$kind), ""); if (!identical(out, c(flat = FALSE, discount = TRUE, discount_shared = TRUE, discount_own = FALSE))) stop("README: known_truth_order_size reads another way now; the sentences on it need another wording", call. = FALSE) }
.kos_at <- function(k, part, kind, measure) { x <- Filter(function(z) identical(as.character(z$kind), kind) && identical(as.character(z$measure), measure) && as.integer(z$lag) == 3L, req(k, part)); if (length(x) != 1L) stop("README: known_truth_order_size has ", length(x), " readings of ", measure, " for ", kind, call. = FALSE); x[[1L]] }
order_size_record <- function(k) {
  if (is.null(k)) return(""); .ps_check(); .kos_check(k); g <- .ps_row("ganapati_order"); a <- .ps_row("ganapati"); d <- PRICES$price_studies_discount(); v <- function(kind, m) paste0(.sg(.kos_at(k, "readings", kind, m)$response, 3L), "%"); b <- function(m) paste0(.sg(.kos_at(k, "baci", "BACI", m)$response, 3L), "%")
  sprintf(paste0(" All of this is about average prices between two countries. BACI has neither orders nor firms, and a flat average price can hide costs that rise where larger orders cost less. In US import records Ganapati and Hottman (2026) find both within two years of the tariffs of 2018 and 2019: when 1%% more is bought, in quantity, the price at a given order size rises by %s%% (%s to %s), larger orders take off %s%%, and the average price moves by %s%% (`R/price_studies.R`). ",
                 "On synthetic panels cheaper larger orders by themselves would show in the first of the measurements above, at %s over three years for BACI's %s, and offset by costs that all of an exporter's markets share they would show in the last, at %s for BACI's %s. Offset by costs of the one market they would show in neither (`docs/results/known_truth_order_size.md`; `docs/methodology/stage2_country.md`, \"Behind a flat average price\")."),
          .sg(g$slope, 3L), .sg(g$lo, 3L), .sg(g$hi, 3L), .sg(d$taken_off, 3L), .sg(a$slope, 3L), v("discount", "own"), b("own"), v("discount_shared", "all"), b("all"))
}
level_note <- function(p, way) if (is.null(p)) "" else { .prc_check(p); sprintf(" **Its level is far too %s: do not use it** (README, *Known limitations*).", way) }
# what the released configuration makes of flat supply (validation/known_truth_flat_supply.R): means over the panels whose shocks go together, the harder ones
.kf_mean <- function(kf, k) { m <- req(kf, "meta"); mean(vapply(Filter(function(z) as.numeric(z$cor) == as.numeric(m$rule$cor), req(kf, "runs")), function(z) as.numeric(req(z, k)), 1)) }
.kf_sigma <- function(kf) { if (!isTRUE(req(kf, "reading")$holds)) stop("README: sigma is in doubt where supply is flat; the sentences on it need another wording", call. = FALSE); TRUE }
# Known limitations, short form
supply_level_bullet <- function(p, kf, x = NULL) {
  if (is.null(p)) return(""); .prc_check(p); a <- .prc_row(p, "pairs"); k <- req(p$data, "factor"); src <- sprintf("`docs/results/%s.md`", c(p$key, x$key))
  all <- if (is.null(x)) "" else { .exs_check(x); sprintf(" An exporter's total sales move its prices little, too: by %s for each 1%%. What raises all exporters' prices at once would not show, nor would costs that rise in one market where larger orders cost less", .prc_iv(.prc_row(x, "slopes"), 3L, "")) }
  t <- if (is.null(kf)) "" else sprintf("The estimation cannot tell: where true supply is nearly flat it returns a median \u03b3 of %s all the same. ", .r2(.kf_mean(kf, "gamma")))
  sprintf(paste0("- **The level of \u03b3 is far too high, so the main table has no supply side.** When a market buys 1%% more from an exporter, by value, because demand there has grown, the price there rises by %s over three years, not by the %s%% that the estimated \u03b3 imply%s. Over one year and five, in both halves of the period and for importers of any size the gap is as wide. To match, every \u03b3 would have to be multiplied by %s (%s to %s). ",
                 "%sThe supply files are for comparison: do not use their levels%s (%s; record \u00a714).\n"),
          .prc_iv(a, 3L), .sg(a$implied, 2L), .prc_on(p), .k2(k$response), .k2(k$lo), .k2(k$hi), t, if (nzchar(all)) paste0(".", all) else "", paste(src, collapse = ", "))
}
.exs_group <- function(k) { n <- c(food = "agriculture and food", minerals = "minerals and fuels", chemicals = "chemicals and plastics", light = "leather, wood, paper, textiles and footwear", metals = "stone, glass and metals", machinery = "machinery, vehicles and instruments"); if (!k %in% names(n)) stop("README: no name for the group of products ", k, call. = FALSE); n[[k]] }
# the long record, section 14
supply_level_record <- function(p, kf, x = NULL, os = NULL) {
  if (is.null(p)) return(""); .prc_check(p); L <- c(1L, 3L, 5L); at <- function(part) lapply(L, function(l) .prc_row(p, part, l)); a <- at("pairs"); b <- at("together"); k <- req(p$data, "factor"); three <- function(x, d, lead) paste(.prc_iv(x[[1L]], d, lead), .prc_iv(x[[2L]], d, ""), .prc_iv(x[[3L]], d, ""), sep = " / ")
  o <- Filter(function(z) !identical(z$sample, "no_importer_year") && !(identical(z$sample, "all") && identical(z$years, "all")), p$data$pairs); v <- function(x, f) vapply(x, function(z) as.numeric(z[[f]]), 0); q <- Filter(function(z) as.integer(z$lag) == 3L, req(p$data, "products"))[[1L]]; co <- function(x, f) sprintf("%s (%s to %s)", .sg(x[[f]], 2L), .sg(x[[paste0(f, "_lo")]], 2L), .sg(x[[paste0(f, "_hi")]], 2L))
  t <- if (is.null(kf) || !.kf_sigma(kf)) "" else sprintf(" The published level is no evidence against this. From panels with nearly flat supply (median \u03b3 %s) the released configuration returns %s, while \u03c3 comes out right there: the products' \u03c3 correlates with the true one at %s and is off by %s in ln(\u03c3 \u2212 1) at the median product (not so where prices and sales move as BACI's do: \u00a715). The products' order by \u03b3 and by `opt_tariff` is recovered less well there than where supply is steep, at %s and %s (`docs/results/known_truth_flat_supply.md`).",
                                                          .r2(.kf_mean(kf, "gamma_true")), .r2(.kf_mean(kf, "gamma")), .r2(.kf_mean(kf, "products_sigma_r")), .r2(.kf_mean(kf, "products_sigma_error")), .r2(.kf_mean(kf, "products_gamma_r")), .r2(.kf_mean(kf, "products_tariff_r")))
  all <- if (is.null(x)) "" else {                                           # patch 0195
    .exs_check(x); s <- function(...) .prc_iv(.prc_row(x, "slopes", ...), 3L, ""); h <- function(v) .sg(max(0, v / (1 - v)), 3L); w <- .prc_row(x, "slopes"); g <- Filter(function(z) identical(z$sample, "all") && identical(z$years, "all"), req(x$data, "groups")); g <- g[[which.max(vapply(g, function(z) as.numeric(z$response), 0))]]; big <- Filter(function(z) identical(z$part, "largest"), req(x$data, "split"))[[1L]]
    sprintf(paste0(" That compares exporters which sell in different markets. Compared with the other sellers in the same market (`analysis/exporter_supply_census.R`), an exporter's price there rises by %s / %s / %s when its sales to all markets grow by 1%% because its other markets have grown. By the rule fixed before the numbers there is NO SHARED CURVE for all that an exporter sells: the upper end over three years would have to reach 0.05%%. ",
                   "The slope is small rather than absent. It is steepest for %s among the groups of products, at %s, and is %s for exporters with 10%% or more of the world's exports of a product; the growth of the largest other market alone gives %s. As one curve per exporter it would be an inverse elasticity of %s (%s to %s), and no importer's optimal tariff could be higher than that. ",
                   "What raises the prices of all exporters of a product at once shows in none of these comparisons, nor would it in the published \u03b3, which rest on differences between exporters as well (`docs/results/%s.md`; `docs/methodology/stage2_country.md`, \"One supply curve per exporter\")."),
            s(1L), s(3L), s(5L), .exs_group(g$group), .prc_iv(g, 3L, ""), s(3L, "large"), .prc_iv(big, 3L, ""), h(w$response), h(w$lo), h(w$hi), x$key)
  }
  sprintf(paste0("\n- **\u00a714. The level of \u03b3, against what prices show.** On Soderbery's supply curve an exporter's price in a market rises by \u03b3 percent when it sells 1%% more there in quantity, and by \u03b3 / (1 + \u03b3) percent when it sells 1%% more by value, because demand has grown. BACI's price is value over quantity, so the second is what can be measured, and \"1%% more\" means by value from here on. `analysis/price_response_census.R` measures that without \u03c3 and without the estimator's assumption that demand and cost shocks are unrelated: a pair's price change against its change in sales, as far as the growth of the other exporters' sales in the market moves it, compared with the exporter's other markets and net of what the importer's year has in common. ",
                 "Over one, three and five years the response is %s; the published \u03b3 imply %s, %s and %s%%%s. In the other readings (halves of the period, years without a new HS edition, importers by size, flows above $1 million, products traded by weight, small shares, the growth of the whole market) it lies between %s%% and %s%%, and no upper end exceeds %s%%. By the rule fixed before the numbers the level is TOO HIGH: to give what prices show over three years every \u03b3 would have to be multiplied by %s (%s to %s). (That is less than one number over the other, because \u03b3 / (1 + \u03b3) grows more slowly than \u03b3.)%s ",
                 "When all of an exporter's markets together buy 1%% more by value, its average price rises by %s%s: %s of what the published \u03b3 would imply for its total sales, by the rule %s.%s%s Since v0.17.0 the main table and the product table therefore have no supply side; it is in two files of its own, for comparison. The products' own slopes over three years come back in the other half of the period at a rank correlation of %s (%s) and go with the products' published \u03b3 at %s (`docs/results/%s.md`; `docs/methodology/stage2_country.md`, \"The level of \u03b3, seen from outside\"; the rules: `docs/measurement_log.md`, (g))."),
          three(a, 3L, "95% interval "), .sg(a[[1L]]$implied, 2L), .sg(a[[2L]]$implied, 2L), .sg(a[[3L]]$implied, 2L), .prc_on(p), .sg(min(v(o, "response")), 3L), .sg(max(v(o, "response")), 3L), .sg(max(v(o, "hi")), 3L), .k2(k$response), .k2(k$lo), .k2(k$hi), t,
          three(b, 3L, ""), if (all(v(p$data$together, "lo") > 0)) ", above zero in every reading" else "", .pc0(as.numeric(b[[2L]]$response) / as.numeric(b[[2L]]$implied)), req(p$data$reading, "together"), all, order_size_record(os), co(q, "halves"), req(p$data$reading, "products"), co(q, "with_published"), p$key)
}
# (patch 0197) sigma's level and the products' order by it, on panels whose prices and sales move as BACI's do (validation/known_truth_sigma_level.R).
.skl_kinds <- function(k) { x <- req(k, "released"); n <- unique(vapply(x, function(z) as.character(req(z, "kind")), "")); lapply(stats::setNames(n, n), function(w) { z <- Filter(function(v) identical(as.character(v$kind), w), x); sapply(c("true", "sigma", "r", "error", "at_cap"), function(f) mean(vapply(z, function(v) as.numeric(req(v, f)), 0))) }) }
.skl_pairs <- function(k, d = 1L) { p <- vapply(.skl_kinds(k), function(v) sprintf("%s where it is %s", .sg(v[["sigma"]], d), .sg(v[["true"]], d)), ""); paste(paste(p[-length(p)], collapse = ", "), "and", p[length(p)]) }
.skl_range <- function(k, f, d = 2L) { v <- vapply(req(k, "released"), function(z) as.numeric(req(z, f)), 0); sprintf("%s to %s", .sg(min(v), d), .sg(max(v), d)) }
.skl_holds <- function(k) if (!isTRUE(req(k, "reading")$holds)) stop("README: the measure of sigma's level fails at known truth; only a reading that holds has a wording", call. = FALSE)
# (patch 0198) both as all of BACI shows them (analysis/sigma_exporter_prices_census.R), and the two orders of products against the products' own sigmas
# (analysis/sigma_order_own.R), read by the rules of docs/measurement_log.md, (j). The words are for these readings; others need others.
pick_exporter_prices <- function(res = r) {
  p <- pick_latest("sigma_exporter_prices_census", res); if (is.null(p)) return(NULL)
  sha <- MANIFEST$sha256[grepl("^data/derived/product/.*_product_summary\\.csv$", MANIFEST$local_path)]; p$vintage <- release_of_suffix(sub("^sigma_exporter_prices_census_", "", p$key)); p$fresh <- identical(tolower(sha), tolower(as.character(req(req(p$data, "meta"), "products_sha256")))); p$own <- res[["sigma_order_own"]]; p
}
.sxp_check <- function(p) {
  v <- req(p$data, "reading"); v <- c(req(v, "level")$years_3, v$level$years_10, req(v, "order"), if (is.null(p$own)) "NOT COMPARED" else req(p$own, "reading"))
  if (!identical(as.character(v), c("TOO HIGH", "UNCLEAR", "BORNE OUT", "CLOSED"))) stop("README: ", p$key, " and sigma_order_own read ", paste(v, collapse = ", "), "; only TOO HIGH over 3 years, UNCLEAR over 10, BORNE OUT and CLOSED have a wording", call. = FALSE)
}
.sxp_row <- function(p, part, lag, net = FALSE, by = "around", sample = "all", years = "all", slope = "measured") {
  w <- as.numeric(req(req(p$data, "meta"), "slope")[[slope]]); x <- Filter(function(z) identical(as.character(z$by), by) && identical(isTRUE(z$net), net) && identical(as.character(z$sample), sample) && identical(as.character(z$years), years) && as.integer(z$lag) == lag && abs(as.numeric(z$slope) - w) < 1e-9, req(p$data, part))
  if (length(x) != 1L) stop(sprintf("README: %s has %d rows '%s, %s, %s, %s, %d years, slope %s' in %s", p$key, length(x), by, if (net) "net" else "plain", sample, years, lag, slope, part), call. = FALSE); x[[1L]]
}
.sxp_iv <- function(z, d = 1L) sprintf("%s (%s to %s)", .sg(z$sigma, d), .sg(z$lo, d), .sg(z$hi, d))
.sxp_less <- function(z) .sg(as.numeric(z$published) - as.numeric(z$sigma), 1L)
.sxp_on <- function(p) if (isTRUE(p$fresh)) "" else sprintf(" (set against %s's \u03c3)", p$vintage)
# (patch 0205) The third source for sigma's level: what trade does in the years after a tariff has changed (R/tariff_study.R). The words are for a study that lies below the
# published level at every horizon and between BACI's two readings over ten years.
TARIFF <- local({ e <- new.env(); sys.source("R/tariff_study.R", envir = e); e })
.trf_at <- function(years) TARIFF$tariff_study_at(years)
.trf_iv <- function(years, d = 1L) { z <- .trf_at(years); sprintf("%s (%s to %s)", .sg(z$est, d), .sg(z$lo, d), .sg(z$hi, d)) }
.trf_ref <- function() sprintf("[%s](%s)", TARIFF$TARIFF_STUDY$short, TARIFF$TARIFF_STUDY$doi)
.trf_check <- function(p) {
  two <- vapply(c(FALSE, TRUE), function(n) as.numeric(.sxp_row(p, "levels", 10L, n)$sigma), 0); z <- .trf_at(10L)$est
  if (any(vapply(c(1L, 3L, 5L, 10L), function(l) .trf_at(l)$hi >= as.numeric(.sxp_row(p, "levels", l)$published), NA)) || z <= min(two) || z >= max(two)) stop("README: the tariff study does not lie below the published level at every horizon, or not between BACI's two readings over ten years; the sentences on sigma's level need another wording", call. = FALSE)
}
.trf_less <- function(p, lag) .sg(as.numeric(.sxp_row(p, "levels", lag)$published) - .trf_at(lag)$est, 1L)
# the first section's paragraph with its table, word for word on the card as well
sigma_level_text <- function(p, k = NULL) {
  if (is.null(p)) return(""); .sxp_check(p); .trf_check(p); L <- c(1L, 3L, 5L, 10L); line <- function(name, f) sprintf("| %s | %s |", name, paste(vapply(L, f, ""), collapse = " | ")); g <- .sxp_row(p, "thirds", 3L, sample = "gap")
  off <- if (is.null(k)) "" else sprintf(" On simulated data that move as BACI's do, lowering every \u03c3 by the same amount to the level of ten years takes %s off a product's mean error, and giving every product that level takes off %s (`docs/results/known_truth_long_run.md`).", .klr_off(k, "all"), .klr_off(k, "one"))
  paste0("**\u03c3 tells products apart, but its level is too high.** The estimator takes for granted that what gets dearer for good sells less. On BACI that hardly shows, because what gets dearer is often better, more wanted or another mix of goods as well. So \u03c3 was measured a second way, on all of BACI and without the estimator", .sxp_on(p), ": when all other products of an exporter get dearer, how much less does it sell of this one? A third source is changes in tariffs, which make a good dearer without making it better (", .trf_ref(), "). For the average product they give (95% intervals in parentheses):\n\n",
         "| \u03c3, by the change over | 1 year | 3 years | 5 years | 10 years |\n|---|---|---|---|---|\n", line("measured", function(l) .sxp_iv(.sxp_row(p, "levels", l))), "\n", line("measured, each exporter's own trend taken out", function(l) .sxp_iv(.sxp_row(p, "levels", l, TRUE))), "\n", line("changes in tariffs", .trf_iv), "\n", line("published, average over products", function(l) .sg(.sxp_row(p, "levels", l)$published, 1L)), "\n\n",
         "By a rule fixed beforehand BACI alone puts the published level too high over three years and leaves ten years open, because its two readings part. The tariffs' number lies between those two, and well below the published level. The differences between products are borne out: over three years the third with the highest published \u03c3 lies ", .sxp_iv(g), " above the third with the lowest, against ", .sg(g$published, 1L), " as published. ",
         "So use \u03c3 and `demand_elasticity` to compare products, as a loose guide and not as a ranking. ", sprintf("Where the level counts, lower \u03c3 by the table's gap for your horizon: by %s to %s for three years, by about %s for ten (gaps of the unrounded numbers). Do not go below 1.", .sxp_less(.sxp_row(p, "levels", 3L)), .trf_less(p, 3L), .trf_less(p, 10L)), off, " `demand_elasticity` follows from \u03c3 by the formula in the table above.")
}
# what the products' sigmas gain at that level where the truth is known (validation/known_truth_long_run.R): errors averaged over the study's own, by kind of panel
.klr_check <- function(k) if (!identical(req(k, "meta")$seen, FALSE) || !isTRUE(req(k, "reading")$K1) || isTRUE(k$reading$K2) || isTRUE(k$reading$holds)) stop("README: known_truth_long_run reads another way now; only K1 without K2, on panels not seen before, has a wording", call. = FALSE)
.klr_err <- function(k, what, col = "study") { K <- vapply(req(k, "kinds"), function(z) as.character(req(z, "kind")), ""); if (!identical(K, c("low", "middle", "high"))) stop("README: known_truth_long_run has other kinds of panel", call. = FALSE); vapply(K, function(w) { x <- Filter(function(e) identical(as.character(e$kind), w) && identical(as.character(e$what), what), req(k, "errors")); if (length(x) != 1L) stop("README: known_truth_long_run has ", length(x), " rows '", w, ", ", what, "'", call. = FALSE); as.numeric(req(x[[1L]], col)) }, 0) }
.klr_off <- function(k, what) { .klr_check(k); v <- 1 - .klr_err(k, what) / .klr_err(k, "published"); if (any(v <= 0)) stop("README: at known truth sigma does not come nearer to the truth in every kind of panel; the sentence needs another wording", call. = FALSE); sprintf("%s to %s", .pc0(min(v)), .pc0(max(v))) }
# CEPII's elasticities, from differences in tariffs between countries (theirs is 1 - sigma; medians by Rauch's classes, analysis/sigma_order_census.R)
.sxp_between <- function(so = r[["sigma_order_census"]]) {
  v <- 1 + vapply(req(req(so, "described"), "cls"), function(z) as.numeric(z$cepii), 0)
  sprintf("%s to %s by class of product ([Fontagn\u00e9, Guimbard and Orefice 2022](https://doi.org/10.1016/j.jinteco.2022.103593))", .sg(min(v), 1L), .sg(max(v), 1L))
}
# Known limitations, short form
sigma_level_bullet <- function(p) {
  if (is.null(p)) return(""); .sxp_check(p); .trf_check(p); m <- Filter(function(z) identical(as.character(z$importers), "all"), req(p$data, "moves"))[[1L]]; st <- function(net) .sg(.sxp_row(p, "levels", 3L, net, slope = "steepest")$sigma, 1L)
  sprintf(paste0("- **The level of \u03c3 is too high.** \u03c3 rests on prices and sales mirroring each other, and on BACI their lasting changes hardly correlate (%s at the median product). Measured without the estimator (first section) it is lower over three years in every sample. ",
                 "That rests on supply as flat as prices show: at the steepest slope BACI has shown its two readings would be %s and %s. If all that an exporter sells gets better, both come out too low. Changes in tariffs give less still at first, and %s after ten years (%s). Differences in tariffs between countries give far more, %s, but they also hold what else two countries have in common. No better order is at hand: the products' own \u03c3 go with the published one at %s and with v0.15.0's at %s (`docs/results/%s.md`, `docs/results/sigma_order_own.md`; record \u00a715).\n"),
          .sg(m$cor, 2L), st(FALSE), st(TRUE), .trf_iv(10L), .trf_ref(), .sxp_between(), .r2(as.numeric(p$own$orders$plain$new$est)), .r2(as.numeric(p$own$orders$plain$old$est)), p$key)
}
# the long record, section 15
sigma_level_record <- function(k, s2b = NULL, p = NULL) {
  if (is.null(k) || is.null(p)) return(""); .skl_holds(k); .sxp_check(p); .trf_check(p); K <- names(.skl_kinds(k)); cap <- vapply(req(k, "released"), function(z) as.numeric(req(z, "at_cap")), 0); m <- function(kind, f) { z <- Filter(function(v) identical(as.character(v$kind), kind), req(k, "moves")); mean(vapply(z, function(v) as.numeric(req(v, f)), 0)) }
  lev <- function(kind, by, lag) { z <- Filter(function(v) identical(as.character(v$kind), kind) && identical(as.character(v$by), by) && !isTRUE(v$net) && as.integer(v$lag) == lag && as.numeric(v$slope) > 0 && as.numeric(v$slope) < 0.1, req(k, "levels")); if (length(z) != 1L) stop("README: known_truth_sigma_level has ", length(z), " readings for ", kind, ", ", by, ", ", lag, " years", call. = FALSE); z[[1L]] }
  meas <- function(kind) { a <- lev(kind, "around", 3L); sprintf("%s (%s to %s) for %s", .sg(a$sigma, 2L), .sg(a$lo, 2L), .sg(a$hi, 2L), .sg(a$published, 2L)) }; o <- req(k, "orders"); mv <- lapply(c("all", "United States", "China"), function(w) Filter(function(z) identical(as.character(z$importers), w), req(p$data, "moves"))[[1L]]); names(mv) <- c("all", "us", "cn"); three <- function(z) sprintf("%s, %s and %s", .sg(z$var_p, 3L), .sg(z$var_v, 3L), .sg(z$cov, 3L))
  L <- c(1L, 3L, 5L, 10L); lv <- function(l, net = FALSE, ...) .sxp_row(p, "levels", l, net, ...); by <- function(net) sprintf("%s over one year, %s over three, %s over five and %s over ten", .sxp_iv(lv(1L, net), 2L), .sxp_iv(lv(3L, net), 2L), .sxp_iv(lv(5L, net), 2L), .sxp_iv(lv(10L, net), 2L)); gap <- function(by) .sxp_row(p, "thirds", 3L, by = by, sample = "gap"); pr <- lapply(c(FALSE, TRUE), function(n) Filter(function(z) identical(isTRUE(z$net), n), req(p$data, "products"))[[1L]]); or <- req(p$own, "orders")
  below <- function(z) min(vapply(z, function(v) as.numeric(v$published) - as.numeric(v$hi), 0)); far <- below(c(lapply(c("largest", "middle", "small", "large", "every"), function(w) lv(3L, by = "same", sample = w)), Filter(function(z) !isTRUE(z$net), req(p$data, "groups")))); short <- vapply(K, function(w) { z <- lev(w, "same", 3L); as.numeric(z$published) - as.numeric(z$sigma) }, 0)
  if (below(lapply(c("early", "late"), function(y) lv(3L, years = y))) <= 0 || far <= max(short)) stop("README: in one of the samples sigma's interval over 3 years reaches the published level, or comes no further below it than the measure falls short; the sentences need another wording", call. = FALSE)
  paste0(sprintf(paste0("\n- **\u00a715. The level of \u03c3 and the products' order.** Given \u03b3, a pair's \u03c3 is the one at which the variance of its price changes, the variance of its sales changes and their covariance fit together if demand and cost shocks are unrelated. With \u03b3 near 0 the covariance should then be \u2212(\u03c3 \u2212 1) times the variance of price. ",
                 "On BACI (products of an annual change and the three-year change around it, net of the market's mean; the median product) the variance of price, that of sales and the covariance are %s; for the imports of the United States %s, for China's %s. The two hardly go together, so the shocks do: what gets dearer is often better, more wanted or another mix of goods as well. The estimator, which rules that out, finds a \u03c3 far above 1 all the same. At a \u03b3 of 0 these numbers would give %s. At a covariance of 0, and with one \u03b3 for all exporters, its \u03c3 \u2212 1 would be \u03b3 / (1 + \u03b3) times the ratio of the variance of sales to that of price, so its level comes from the level of \u03b3 (\u00a714). ",
                 "On the panels of `docs/results/known_truth_flat_supply.md`, from which patch 0193 concluded that \u03c3 can be used, price and sales correlate at about \u22120.7. On panels where they do so as little as on BACI (variance of price %s to %s, of sales %s to %s, covariance %s to %s) and supply is nearly flat, the released settings return a median \u03c3 of %s; the products' \u03c3 follow the truth at %s and are off by %s in ln(\u03c3 \u2212 1) at the median product, and %s of the cells' own solutions end at the cap%s. ",
                 "**Measured another way** (`analysis/sigma_exporter_prices_census.R`): when all other products of an exporter get dearer, how much less does it sell of this one? Its average price change over one year more at either end, less what its own sales growth explains at the supply slope of \u00a714, stands for its costs. On the same panels, four of a kind read together, this gives over three years %s, %s and %s. By the rule fixed before those seeds were read, it never calls the true level too high or too low, finds a \u03c3 \u2212 1 of twice the true one in %s kinds of three, and bears out the true order of products in %s and a dealt one in none (`docs/results/known_truth_sigma_level.md`). Single products follow the truth by it at %s to %s, where they can be read. "),
          three(mv$all), three(mv$us), three(mv$cn), .sg(mv$all$at_flat, 2L), .sg(min(vapply(K, m, 0, "var_p")), 3L), .sg(max(vapply(K, m, 0, "var_p")), 3L), .sg(min(vapply(K, m, 0, "var_v")), 3L), .sg(max(vapply(K, m, 0, "var_v")), 3L), .sg(min(vapply(K, m, 0, "cov")), 3L), .sg(max(vapply(K, m, 0, "cov")), 3L),
          .skl_pairs(k, 2L), .skl_range(k, "r"), .skl_range(k, "error"), sprintf("%s to %s", .pc0(min(cap)), .pc0(max(cap))), if (is.null(s2b)) "" else sprintf(" (on BACI %s)", format_pct(su_field(s2b, "at_cap"), su_field(s2b, "cells_profiled"))),
          meas(K[1L]), meas(K[2L]), meas(K[3L]), num_word(sum(vapply(req(k, "verdicts"), function(z) as.integer(z$lag) == 3L && as.numeric(z$times) == 2 && identical(as.character(z$verdict), "TOO HIGH"), NA))), num_word(sum(vapply(o, function(z) identical(as.character(z$order), "BORNE OUT"), NA))), .sg(min(vapply(o, function(z) as.numeric(z$r), 0)), 2L), .sg(max(vapply(o, function(z) as.numeric(z$r), 0)), 2L)),
         sprintf(paste0("**On BACI** its rule, fixed before any number for all importers was seen, reads the published level TOO HIGH over three years and UNCLEAR over ten, and the products' order BORNE OUT (`docs/results/%s.md`)%s. \u03c3 averages %s. With each exporter's own average change taken out it is %s. The published \u03c3 average %s on the same rows. Over three years the interval ends below the published level in both halves of the period as well. By price changes over the same years, which come out %s to %s too low at known truth, it ends %s or more below it for importers of any size, flows of any size and every group of products. Over ten years the data hold only two changes that do not overlap, so the intervals there are, if anything, too narrow. ",
                 "The first reading rests on the supply slope of %s that is taken out. Over three years it would be %s at a slope of 0 and %s at %s, the steepest that BACI has shown; the second would be %s and %s, so it stays below the published level either way. ",
                 "The third of the products with the highest published \u03c3 lies %s above the third with the lowest by price changes over the same years, which the rule reads and which are precise but pull \u03c3 towards 1, and %s by the measure above, against %s as published. The products' own \u03c3, where they can be read (%s of %s), go with the published ones at a rank correlation of %s (%s to %s). About half of their spread is noise, so the true order would reach about %s; v0.15.0's order reaches %s, so no better one is at hand (`docs/results/sigma_order_own.md`). In the other half of the years they come back at %s, too weakly to be published themselves. ",
                 "What the measure cannot tell: a change in the quality or the mix of all that an exporter sells would pull it down. **Changes in tariffs** are free of that fault, because no exporter makes them. %s follow BACI's trade flows by HS6 line, 1995 to 2018, after a country has changed the tariff it applies to all members of the WTO, against its imports from partners to whom that tariff does not apply (their Table 3). For 1%% of tariff trade falls by %s%% after one year, %s after three, %s after five, %s after seven and %s after ten. With supply as flat as prices show, the buyer pays the whole tariff, and these are \u03c3; the later ones also hold what new exporters add. After ten years, where BACI's two readings part, theirs lies inside the intervals of both and below the published level. Differences in tariffs between countries give far more, %s, whose elasticity is 1 \u2212 \u03c3. They also hold whatever else a pair of countries with low tariffs has in common: the study's own estimate falls from 7.0 to 1.0 once that is taken out (its Table 1)."),
          p$key, .sxp_on(p), by(FALSE), by(TRUE), .sg(lv(3L)$published, 2L), .sg(min(short), 1L), .sg(max(short), 1L), .sg(floor(10 * far) / 10, 1L), .sg(req(p$data$meta, "slope")$measured, 3L), .sg(lv(3L, slope = "none")$sigma, 2L), .sg(lv(3L, slope = "steepest")$sigma, 2L), .sg(p$data$meta$slope$steepest, 3L), .sg(lv(3L, TRUE, slope = "none")$sigma, 2L), .sg(lv(3L, TRUE, slope = "steepest")$sigma, 2L),
          .sxp_iv(gap("same"), 2L), .sxp_iv(gap("around"), 2L), .sg(gap("same")$published, 2L), format_int(pr[[1L]]$products), format_int(pr[[1L]]$of), .r2(as.numeric(pr[[1L]]$with_published)), .r2(as.numeric(pr[[1L]]$with_published_lo)), .r2(as.numeric(pr[[1L]]$with_published_hi)), .r2(as.numeric(or$plain$ceiling)), .r2(as.numeric(or$plain$old$est)), .r2(as.numeric(pr[[1L]]$halves)), .trf_ref(), .trf_iv(1L, 2L), .trf_iv(3L, 2L), .trf_iv(5L, 2L), .trf_iv(7L, 2L), .trf_iv(10L, 2L), .sxp_between()))
}
# (patch 0205) the long record, section 15: sigma at the tariffs' level where the truth is known, why there is no table of it, and what the rule for the order says there
sigma_lowered_record <- function(k, p) {
  if (is.null(k) || is.null(p)) return(""); .klr_check(k); three <- function(v, d = 2L) sprintf("%s, %s and %s", .sg(v[1L], d), .sg(v[2L], d), .sg(v[3L], d)); K <- k$kinds; n <- function(z, f) as.numeric(req(z, f)); ratio <- .klr_err(k, "table", "right") / .klr_err(k, "one", "right"); w <- req(req(k, "meta")$rule, "worse")
  if (which.max(ratio) != 1L || ratio[1L] <= w || any(ratio[-1L] > w)) stop("README: known_truth_long_run fails elsewhere than at the lowest level of sigma; the sentences need another wording", call. = FALSE)
  O <- req(k, "orders"); o <- function(kind, i) { x <- Filter(function(z) identical(as.character(z$kind), kind), O); if (length(x) != 2L) stop("README: known_truth_long_run has ", length(x), " readings of the order for ", kind, call. = FALSE); x[[i]] }; iv <- function(z) sprintf("%s (%s to %s)", .sg(z$gap, 2L), .sg(z$lo, 2L), .sg(z$hi, 2L)); far <- function(v, lo, hi) .sg(as.numeric(v) * 2 * stats::qnorm(0.975) / (as.numeric(hi) - as.numeric(lo)), 1L)
  a <- o("low", 1L); b <- o("low", 2L); m <- o("middle", 2L); g <- .sxp_row(p, "thirds", 3L, by = "same", sample = "gap"); if (!identical(c(a$order, b$order, m$order), c("BORNE OUT", "UNCLEAR", "BORNE OUT"))) stop("README: known_truth_long_run reads the released order another way now; the sentences need another wording", call. = FALSE)
  sprintf(paste0(" **At the tariffs' level** (`validation/known_truth_long_run.R`). On more panels that move as BACI's do, where \u03c3 averages %s, a product's \u03c3 is off by %s as released. If every \u03c3 is lowered by the same amount to the level of ten years, with the study's error in it, it is off by %s; if every product gets that level, by %s; and by %s if the products keep their differences as far as trade shows them. That last version was to become a table in the dataset. By the rule fixed before those panels were read it does not: at the lowest level of \u03c3, and with the level right, it is off by %s times as much as one number for all, where %s was the most allowed. ",
                 "There the released order says next to nothing (r = %s), and the measure credits it with %s of its differences all the same. The rule that reads BACI's order as BORNE OUT does so there as well, by a gap of %s where the true one is %s. With twice as many panels it does not, by %s for %s, and at the middle level, where there is an order, it finds it, by %s for %s. On BACI the gap is %s, %s standard errors above 0 against %s there (`docs/results/known_truth_long_run.md`; `docs/measurement_log.md`, (n))."),
          three(vapply(K, n, 0, "true"), 1L), three(.klr_err(k, "published")), three(.klr_err(k, "all")), three(.klr_err(k, "one")), three(.klr_err(k, "table")), .sg(ratio[1L], 2L), .sg(w, 2L), .sg(n(K[[1L]], "r"), 2L), .sg(n(K[[1L]], "share"), 2L), iv(a), .sg(a$true, 2L), iv(b), .sg(b$true, 2L), iv(m), .sg(m$true, 2L), .sxp_iv(g, 2L), far(g$sigma, g$lo, g$hi), far(a$gap, a$lo, a$hi))
}
# (patch 0204) sigma by HS6 line: whether the lines of a heading differ in it (analysis/sigma_line_census.R), beside the products by the same measure. The words
# are for UNCLEAR; another reading needs others.
.slc_gap <- function(p, net = FALSE, half = "both") {
  x <- Filter(function(z) identical(as.character(z$half), half) && identical(isTRUE(z$net), net), req(p$data, "gaps")); if (length(x) != 1L) stop("README: ", p$key, " has ", length(x), " gaps for ", half, call. = FALSE); x[[1L]]
}
.slc_iv <- function(z, lead = "") sprintf("%s (%s%s to %s)", .sg(z$est, 2L), lead, .sg(z$lo, 2L), .sg(z$hi, 2L))
.slc_check <- function(p) {
  if (!identical(as.character(req(p$data, "reading")), "UNCLEAR") || any(vapply(req(p$data, "levels"), function(z) !identical(as.character(z$reading), "UNCLEAR"), NA))) stop("README: ", p$key, " does not read UNCLEAR throughout; only that has a wording", call. = FALSE)
  if (.slc_gap(p)$lo <= 0 || .slc_gap(p, TRUE)$lo > 0) stop("README: ", p$key, " is unclear for another reason than the exporters' own averages; the sentences need another wording", call. = FALSE)
}
# below the product table, the finest level that is published
sigma_line_text <- function(p, x) {
  if (is.null(p) || is.null(x)) return(""); .slc_check(p); g <- .sxp_row(x, "thirds", 3L, by = "same", sample = "gap")
  sprintf(paste0("\n\n**There is no table by HS6 line.** Whether the lines of a heading differ in \u03c3 was tested on all of BACI, by what happens to sales over three years when all of an exporter's products get dearer. The third of the lines that lie highest in their heading by a \u03c3 of their own comes out only %s above the lowest third, and %s with the exporters' own averages taken out. By the rule fixed beforehand that does not settle it. Between products the same measure shows %s, so little would be gained by going further down (`docs/results/%s.md`; record \u00a715)."),
          .slc_iv(.slc_gap(p), "95% interval "), .slc_iv(.slc_gap(p, TRUE)), .sxp_iv(g, 2L), p$key)
}
# the long record, end of section 15
sigma_line_record <- function(p, x) {
  if (is.null(p) || is.null(x)) return(""); .slc_check(p); h <- req(p$data, "halves"); g <- .slc_gap(p); early <- .slc_gap(p, half = "early"); late <- .slc_gap(p, half = "late"); v <- req(p$data, "levels")
  if (early$est <= 0 || late$est <= 0) stop("README: ", p$key, ": the gap is not above 0 in both halves; the sentence needs another wording", call. = FALSE)
  sprintf(paste0(" **By HS6 line** (`analysis/sigma_line_census.R`). A line's own \u03c3 comes from the moments of all its markets added up before \u03c3 is solved (`analysis/sigma_pooled.R`). %s lines of %s headings were cut into thirds by how far they lie from their heading; the thirds come from one half of the years and are read in the other, by price changes over the same three years. The highest third lies %s above the lowest, and %s with the exporters' own averages taken out, where the lines' own \u03c3 lie %s apart; it is %s in 1995\u20132009 and %s in 2010\u20132024. ",
                 "The rule was fixed before any number by line and checked where the truth is known (`docs/results/known_truth_sigma_pooled.md`). It reads UNCLEAR, also with the median line's \u03c3 at %s and %s instead of %s, so no table by line is published. What one could add is small: a line's deviation comes back in the other half of the years at a rank correlation of %s (%s to %s) (`docs/results/%s.md`; `docs/measurement_log.md`, (l))."),
          format_int(req(p$data, "read")), format_int(req(p$data, "headings")), .slc_iv(g, "95% interval "), .slc_iv(.slc_gap(p, TRUE)), .sg(g$own, 2L), .slc_iv(early), .slc_iv(late), .r2(as.numeric(v[[1L]]$level)), .r2(as.numeric(v[[2L]]$level)), .r2(as.numeric(req(p$data, "level"))), .r2(as.numeric(h$r)), .r2(as.numeric(h$lo)), .r2(as.numeric(h$hi)), p$key)
}
# sigma is solved once, at the first pass's gammas: what a second solution would give, on BACI and at known truth (validation/known_truth_sigma_second_update.R)
# (patch 0183) what the tail trim does to a cell, and how far from the prior a ridge weight near 1 can be: analysis/tail_trim_census.R
.pct1 <- function(v) sprintf("%.1f%%", 100 * as.numeric(v))
trim_cells_text <- function(p) {
  if (is.null(p)) return("")
  z <- req(p$data, "trim")
  sprintf(paste0(" The rule looks at \u03b3 alone, not at trade. It reaches %s of the cells with an estimate, takes out the largest supplier in %s and moves `opt_tariff` by more than 10%% in %s; the median over all cells is %s with it and %s without (`docs/results/%s.md`). ",
                 "The tariff columns of a flagged row hold its cell's value from before the trim, up to %.0f, where the published ones end at %.1f."),
          .pct1(req(z, "share_touched")), .pct1(req(z, "share_largest_out")), .pct1(req(z, "share_moved")), format_num(as.numeric(req(z, "tariff_median_with")), 3L), format_num(as.numeric(req(z, "tariff_median_without")), 3L), p$key,
          as.numeric(req(z, "tariff_max_flagged")), as.numeric(req(z, "tariff_max_published")))
}
shrink_wt_text <- function(p) {
  if (is.null(p)) return("")
  z <- req(p$data, "ridge"); up <- function(v) .pct1(exp(as.numeric(v)) - 1)
  sprintf(" It is measured at the estimate: where the data are flat there, it is near 1 even if they pull \u03b3 away from the prior. That is rare on published rows: of those with a weight of %.1f or more, half lie within %s of the prior and %s are more than a factor of two away. Among the rows the tail trim took out (`trim_reason`) it is common.",
          as.numeric(req(z, "high")), up(req(z, "dist_p50")), .pct1(req(z, "share_beyond_2x")))
}
second_update_sentence <- function(d) {
  if (is.null(d)) return("")
  z <- req(d, "rule"); b <- req(d, "baci_2pct"); if (!req(z, "reading") %in% c("HARMFUL", "NO DIFFERENCE")) stop("README: the record on a second sigma update reads ", z$reading, "; the pipeline solves sigma once", call. = FALSE)
  sprintf(" \u03c3 is solved once, at the \u03b3 of the first pass. Solved again at the final \u03b3 the common \u03c3 would be %s instead of %s on the 2%% subsample, further from what trade shows, and at known truth the first solution is the closer one (`docs/results/known_truth_sigma_second_update.md`).",
          .r2(as.numeric(req(b, "level_again"))), .r2(as.numeric(req(b, "level_first"))))
}
# the unit-value rule of the panel sigma is solved on: the 2% census of the release's settings
uv_threshold_text <- function(d) {
  if (is.null(d) || is.null(d[["trim_grid"]])) return("how \u03c3 moves with that threshold has not been measured for this release's moments")
  v <- function(t) .r2(uv_curve_val(d, t, "median_sigma"))
  once <- r[["known_truth_sigma_second_update"]][["baci_2pct"]][["level_first"]]
  sprintf("with \u03b3 held at its final values the common \u03c3 is %s with no such rule, %s with a threshold of 3, %s with 2 and %s with 1.5 (2%% subsample, `docs/results/sigma_update_sensitivity_census_0181.md`%s)", v("off"), v("3"), v("2"), v("1.5"),
          if (is.null(once)) "" else sprintf("; solved at the first pass's \u03b3 with 2, as released, it is %s there", .r2(as.numeric(once))))
}
sigma_row_text <- function(s2b, spc, ktr, ce, uv, k = NULL, sxp = NULL) {
  one_sigma_per_product(s2b); L <- su_num(s2b, "level_sigma")
  rp <- if (is.null(spc)) "" else sprintf(" One value per product is what reproduces: solved separately on 1995\u20132009 and on 2010\u20132024 the products' \u03c3 correlate at %s (95%% interval %s to %s, %d products), and between two halves of the importers at %s, while what a cell adds to its product does not carry over to the other period (`docs/results/%s.md`).",
                                          .r2(as.numeric(spc$data$reproduce$spearman)), .r2(as.numeric(spc$data$reproduce$lo)), .r2(as.numeric(spc$data$reproduce$hi)), as.integer(spc$data$reproduce$products), .r2(as.numeric(spc$data$across_importers)), spc$key)
  kt <- if (is.null(ktr)) "" else sprintf(" At known truth, with errors of BACI's kind, the products' \u03c3 correlates with the true one at %s and is off by %s in ln(\u03c3 \u2212 1) at the median product (`docs/results/known_truth_release.md`)%s.", .r2(ktr_mean(ktr, "products_sigma_r")), .r2(ktr_mean(ktr, "products_sigma_error")),
                                          if (is.null(k)) "" else sprintf("; where prices and sales move as BACI's do, it is %s and %s (`docs/results/known_truth_sigma_level.md`)", .skl_range(k, "r"), .skl_range(k, "error")))
  sprintf(paste0("Import-demand (substitution) elasticity of the product, **the same for every importer** since v0.16.0 (through v0.15.0 each importer \u00d7 product cell had its own, shrunk toward one number) and, as in the model, for every exporter: the model's \u03c3, also in `substitution_elasticity`. Each cell's \u03c3 is solved from the import block (Eq. (10)) of the Stage-2 objective at the estimated \u03b3 (`sigma_update`); the product's is the median of its n solutions in ln(\u03c3 \u2212 1), ",
                 "moved toward the common level %s by the weight K / (n + K) with K = %s, which leaves the median product %s of its own value. Across products \u03c3 runs from %s at the 10th percentile to %s at the median and %s at the 90th.%s%s%s The level also depends on the unit-value rule of the panel it is solved on, which drops changes with \\|\u0394 ln p\\| \u2265 2: %s. %s"),
          L, su_num(s2b, "product_k", 1L), .pc0(su_field(s2b, "product_weight_p50")), su_num(s2b, "product_sigma_p10", 2L), su_num(s2b, "product_sigma_p50", 2L), su_num(s2b, "product_sigma_p90", 2L), rp, kt, sigma_level_note(sxp), uv_threshold_text(uv),
          if (is.null(r[["sigma_order_census"]])) sigma_meaning_sentence(ce) else "It goes only weakly with outside measures of how easily buyers switch between origins: a loose guide to substitution, not a ranking (README, *Known limitations*).")
}
cells_at_cap_phrase <- function(s2b) {
  n <- su_field(s2b, "cells_profiled")
  sprintf("of the %s cells solved, %s end at the upper limit of 50 and %s at the lower, and are left out: with errors of BACI's kind counting them as high values makes the products' \u03c3 worse (`docs/results/known_truth_sigma_target.md`)",
          format_int(n), format_pct(su_field(s2b, "at_cap"), n), format_pct(su_field(s2b, "at_floor"), n))
}
sigma_se_columns_text <- function(s2b) {
  if (!isTRUE(n_robust(s2b) == 0)) stop("README: some row has sigma_robust TRUE; the row on gamma_se_total says that none has", call. = FALSE)
  "They need a standard error of \u03c3, which Stage 1 gives and Stage 2's own solution does not. So since v0.12.0 the three numbers are `NA` on every row, and `sigma_robust` is `FALSE` on the estimated cells and `NA` on those imputed throughout. `gamma_se` is the standard error to read."
}
# (patch 0188) the elasticities under plain names: what each is, and how it behaves in the shipped table (ec: elasticities_census)
# (patch 0198) the pointer that both columns carry which have sigma's level in them
sigma_level_note <- function(p, here = FALSE) if (is.null(p)) "" else { .sxp_check(p); sprintf(" **Its level is too high** (%sfirst section).", if (here) "" else "README, ") }          # here: in the README itself
demand_row_text <- function(ec, sxp = NULL) {
  z <- if (is.null(ec)) "" else sprintf(" At the median row it is %s below \u03c3%s; weighted by trade its median is %s against %s for \u03c3, because most trade comes from large suppliers (`docs/results/%s.md`).",
                                         .share_text(req(ec$data$rows, "gap_p50")), stale_note(ec), .r2(as.numeric(req(ec$data$trade, "demand_p50"))), .r2(as.numeric(req(ec$data$trade, "substitution_p50"))), ec$key)
  paste0("Since v0.16.1. **The demand elasticity the row's exporter faces** in the row's market: by how many percent the importer buys less from it when its price rises by 1%, the other exporters' prices and the importer's spending on imports of the product given. It is `sigma - (sigma - 1) * import_share`: close to \u03c3 for a small supplier, close to 1 for one that supplies nearly everything. ",
         "Nothing in it is estimated for the pair: within a product the rows differ only because the shares do, so a difference between two exporters is a difference in market share.", z, " It has no standard error, because the published \u03c3 has none.", sigma_level_note(sxp))
}
supply_row_text <- function(ec) {
  z <- if (is.null(ec)) "" else sprintf(" Its median over the rows is %s%s, from %s at the 10th percentile to %s at the 90th.", .r2(as.numeric(req(ec$data$rows, "supply_p50"))), stale_note(ec), .r2(as.numeric(req(ec$data$rows, "supply_p10"))), .r2(as.numeric(req(ec$data$rows, "supply_p90"))))
  m <- if (is.null(ec)) "" else sprintf(" (the mean of this column over the rows is %s, 1 / the mean of `gamma` %s)", .r2(as.numeric(req(ec$data$rows, "supply_mean"))), .r2(as.numeric(req(ec$data$rows, "supply_of_mean_gamma"))))
  paste0("Since v0.16.1. **The supply elasticity the row's importer faces** from the row's exporter: by how many percent the exporter ships more to it when its price rises by 1%, the exporter's costs given. It is `1 / gamma`, whatever the exporter's market share and whatever it ships to other importers", ".", z,
         " It holds what `gamma` holds: the pair's estimate, mostly pulled toward the product's value, or that value itself (`tier` 3), and no guide to how one exporter of a product differs from another (README, *Known limitations*). Use medians: an average depends on whether this or `gamma` is averaged", m, ". `gamma_se` is the standard error of `gamma`; for an interval here, invert the ends of that one.")
}
.share_text <- function(v) { v <- 100 * as.numeric(v); if (v < 0.01) "less than 0.01%" else if (v < 1) sprintf("%.2f%%", v) else sprintf("%.1f%%", v) }
elasticities_record <- function(ec) {
  z <- if (is.null(ec)) "" else sprintf(" Of the variance of its logarithm over the published rows %s lies between products, where \u03c3 differs, and %s within them, where only the shares do; in %s of rows, with %s of trade, one exporter supplies half of the market or more, and the median elasticity it faces is %s (`docs/results/%s.md`)%s.",
                                         format_prop_pct(1 - as.numeric(req(ec$data, "within"))), format_prop_pct(as.numeric(req(ec$data, "within"))), format_prop_pct(as.numeric(req(ec$data$large, "share_rows"))), format_prop_pct(as.numeric(req(ec$data$large, "share_trade"))), .r2(as.numeric(req(ec$data$large, "demand_p50"))), ec$key, stale_note(ec))
  paste0(" The demand elasticity a single exporter faces, `demand_elasticity` (since v0.16.1), is \u03c3 \u2212 (\u03c3 \u2212 1) \u00d7 its share of the importer's imports of the product: the model's demand equation at that share, with nothing estimated for the pair.", z)
}
sigma_source_text <- function(s2b) {
  one_sigma_per_product(s2b); n <- su_field(s2b, "n_product"); d <- su_field(s2b, "denominator"); l <- su_field(s2b, "n_level")
  if (n + l != d) stop("README: sigma_source holds labels other than updated_product and updated_level", call. = FALSE)
  if (l == 0) "`updated_product` on every row: the product's own \u03c3 (see `sigma`). A product without a solved cell would carry the common level and read `updated_level`; this release has none."
  else sprintf("`updated_product` on %s of rows: the product's own \u03c3 (see `sigma`); `updated_level` on the rest, products without a solved cell, which carry the common level.", format_pct(n, d))
}
imputed_sentence <- function(s2b) {
  z <- req(s2b, "imputed")
  sprintf("The rows set to the prior are %s of those without a `trim_reason` and have %s of their trade.", format_pct(req(z, "n_rows"), req(z, "denominator")), format_prop_pct(as.numeric(req(z, "trade_share"))))
}
tariff_total_sentence <- function(s2b) {
  z <- s2b[["tariff_cells"]]; if (is.null(z)) return("")
  a <- as.numeric(req(z, "median")); b <- as.numeric(req(z, "median_total"))
  sprintf(" Over cells its median is %s, against %s for `opt_tariff`%s.", format_num(b, 3L), format_num(a, 3L), if (b > a) ": long-standing exporters tend to supply less elastically than brief ones" else "")
}
# the `gamma_v_resid` row
gamma_v_resid_text <- function(s2b, census = NULL, settle = NULL) {
  n <- gvr_n(s2b); ru <- gvr_rule(s2b); if (n < 1L || is.null(ru)) stop("README: the gamma_v_resid row needs the refreshes and their stop rule", call. = FALSE)
  sk <- gvr_sticky(s2b)
  sprintf(paste0("How far the row's \u03b3 moved in the last pass of Stage 2b, \\|ln \u03b3 \u2212 ln \u03b3_prev\\|. Each pass reads \u03b3_V, the exporter's \u03b3 at its reference destination, from the table before it, and they run until one moves fewer than %s of directly estimated rows and the `opt_tariff` of fewer than %s of cells by more than 1%%, at most %s times%s. Here the %s %s: %s moved by more than 1%%, pass by pass%s. ",
                 "The column is filled on the %s directly estimated, converged, published rows: median %s, 99th percentile %s, below 0.01 on %s. A large value marks a row that was still moving.%s"),
          .tol_pct(ru$until), .tol_pct(ru$until), if (is.na(ru$cap)) "n/a" else num_word(ru$cap),
          if (is.null(sk)) "" else sprintf("; from the %s on, a row that drops out of that lookup keeps its last value", .ord_word(sk$from)), .ord_word(n), if (ru$met) "met that rule" else "still did not meet that rule",
          .steps_text(s2b), if (is.null(census) || is.null(census$key)) "" else sprintf(" (`docs/results/%s.md`)", census$key),
          format_int(gvr_resid(s2b, "n_filled")), .g2(gvr_resid(s2b, "p50")), .g2(gvr_resid(s2b, "p99")), .p1(gvr_resid(s2b, "share_lt_1e2")), gvr_settle_clause(s2b, settle))
}
# (patch 0210) README has the product table in short; its columns are in the codebook, as is what is known of its supply side.
product_table_text <- function(ps, pw = NULL, spc = NULL, s2b = NULL) {
  if (is.null(ps)) return("")
  if (is.null(ps$distribution$sigma_weight)) stop("README: the product table's census has no sigma_weight; rebuild it with analysis/product_summary.R on this release's table", call. = FALSE)
  sprintf(paste0("\n\n### The product-level table\n\n",
                 "`data/derived/product/baci_hs92_v202601_elast_hs4_product_summary.csv` has one row per HS4 product (%s): its \u03c3, how many importers it rests on, and counts. ",
                 "It has no demand elasticity, because that depends on the exporter's share of the market. The product is the level the estimates support (Known limitations). Read `good` as character. ",
                 "Neither this table nor the main one carries intervals for \u03c3."),
          format_int(as.integer(req(req(ps, "meta"), "products"))))
}
product_supply_text <- function(ps, pw, spc) {
  if (is.null(ps)) return("")
  sp <- function(x, k) .r2(as.numeric(req(req(x, k), "spearman"))); pc <- function(v) sprintf("%.0f%%", 100 * (exp(as.numeric(v)) - 1)); ind <- ""
  if (!is.null(pw)) {
    r <- req(pw, "reproducibility"); g <- req(r, "gamma_median"); o <- req(r, "opt_tariff_median")
    ind <- sprintf("Estimated independently on 1995\u20132009 and on 2010\u20132024 (each period's own Stages 1, 2a and 2b, the same %d products) product medians correlate at %s for \u03b3 and %s for `opt_tariff`%s: \"%s\" by a rule fixed before the numbers (`docs/results/product_window_census.md`). Between those periods a product's median \u03b3 differs by a median of %s (%s at the 90th percentile) and its median `opt_tariff` by %s (%s). Part of that is change over time, but it is the scale of uncertainty to read the values with: the ranking of products is better supported than the levels, and those are far too high (README, *Known limitations*).",
                   as.integer(req(g, "products")), sp(r, "gamma_median"), sp(r, "opt_tariff_median"), if (is.null(spc)) "" else sprintf(", and the products' \u03c3 at %s", .r2(as.numeric(spc$data$reproduce$spearman))), req(pw, "reading"),
                   pc(g$gap_median), pc(g$gap_p90), pc(o$gap_median), pc(o$gap_p90))
  }
  paste0("Made like the product table, from the supply file's rows without a `trim_reason`. ", ind, " There are no intervals: resampling a product's importers would leave its prior, the main source of uncertainty, untouched and give far too narrow ones.")
}
# (patch 0210) a table of columns: name, type, meaning. README leaves the types out.
# note: what to add to the rows of the product's sigma and of what is made from it.
columns_table <- function(rows, type = TRUE, note = "") {
  rows <- lapply(rows, function(x) { if (grepl("^`(substitution_elasticity|demand_elasticity|sigma)`", x[1L])) x[length(x)] <- paste0(x[length(x)], note); x })
  z <- vapply(rows, function(x) { if (length(x) != 3L) stop("columns_table(): a row needs a name, a type and a meaning: ", x[1L], call. = FALSE); if (type) sprintf("| %s | %s | %s |", x[1L], x[2L], x[3L]) else sprintf("| %s | %s |", x[1L], x[3L]) }, "")
  paste(c(if (type) c("| Column | Type | Meaning |", "|---|---|---|") else c("| Column | Meaning |", "|---|---|"), z), collapse = "\n")
}
MAIN_ROWS <- list(
  c("`importer`, `exporter`", "text", "Country codes of BACI."),
  c("`good`", "text", "HS4 product, **as text with its leading zero** (`\"0302\"`, not `302`)."),
  c("`substitution_elasticity`", "number", "**\u03c3, how readily buyers switch between the exporters of the product.** One number per product."),
  c("`demand_elasticity`", "number", "**The demand elasticity this exporter faces in this market**, \u03c3 \u2212 (\u03c3 \u2212 1) \u00d7 `import_share`: by how many percent the importer buys less from it when its price rises by 1%."),
  c("`import_share`", "0 to 1", "The exporter's share of the importer's imports of the product, 1995\u20132024 together."),
  c("`avg_trade`, `total_trade`", "1,000 US dollars", "The pair's mean and total trade over the years that the estimation uses, which are not all in which it traded."),
  c("`sigma`", "number", "The model's \u03c3, the same number as `substitution_elasticity`."),
  c("`sigma_source`", "text", "Where the row's \u03c3 comes from."),
  c("`sigma_update`", "number", "The \u03c3 solved for this market alone; the product's is made from its markets'. By itself it does not come back in other years."),
  c("`sigma_stage1`, `sigma_source_stage1`", "number, text", "The \u03c3 that the estimation started from in this market, and where that came from."))
PRODUCT_ROWS <- list(
  c("`good`", "text", "The product."),
  c("`substitution_elasticity`, `sigma_median`", "number", "\u03c3 of the product, the same number under two names."),
  c("`sigma_cells`", "whole number", "Importers whose own \u03c3 it is made from."),
  c("`sigma_weight`", "0 to 1", "The weight of their median; the rest is the common level."),
  c("`n_cells`, `n_rows`", "whole number", "Importers and rows of the product in the main table."),
  c("`trade`", "1,000 US dollars", "`avg_trade`, summed over these rows."))
SUPPLY_ROWS <- list(
  c("`importer`, `exporter`, `good`", "text", "The keys, as in the main table."),
  c("`supply_elasticity`", "number", "1 / \u03b3: by how many percent the exporter ships more to this importer when its price rises by 1%. **Far too low: do not use it.**"),
  c("`gamma`", "number", "\u03b3, the inverse of that: by how many percent the exporter's price rises when the importer buys 1% more from it, in quantity. **Far too high: do not use it.**"),
  c("`gamma_se`", "number", "Standard error of `gamma`, \u03c3 being given."),
  c("`gamma_se_status`", "text", "`ok`, or why there is no standard error."),
  c("`gamma_shrink_wt`", "0 to 1", "How much of the estimate is the product's prior: 0, the data alone; 1, the prior alone."),
  c("`tier`", "0 to 3", "What the row's \u03b3 rests on. 0: the market's reference exporter. 1: import and export side. 2: import side only. 3: nothing of its own; it is the prior."),
  c("`opt_tariff`", "share of the price", "The importer's optimal tariff on the product by Soderbery's formula (0.6 is 60%), from the exporters with an estimate of their own. One number per market. **Far too high: do not use it.**"),
  c("`opt_tariff_all`", "share of the price", "The same with the exporters of tier 3."),
  c("`opt_tariff_total`", "share of the price", "The same as `opt_tariff`, exporters weighted by all their trade and not by its yearly mean."),
  c("`trim_reason`", "text", "Missing where the row's \u03b3 counts; `gamma_lo` and `gamma_hi` mark the lowest and highest 0.5%. **Leave marked rows out.**"),
  c("`sigma_used_for_gamma`", "number", "The \u03c3 at which \u03b3 was estimated, the same on every row."),
  c("`ref_exporter`", "text", "The market's reference exporter, with which the others are compared."),
  c("`gamma_exposure`", "whole number", "Number of equations that contain the row's \u03b3."),
  c("`convergence`", "whole number", "0: the search converged. \u22121: set to the prior. Other numbers: it did not converge."),
  c("`obj_value`", "number", "The objective at the solution. One number per market."),
  c("`gamma_v_resid`", "number", "How far \u03b3 moved in the last pass, in logs."),
  c("`gamma_se_total`, `sigma_se`, `dgamma_dsigma`", "number", "Empty in this release."),
  c("`sigma_robust`", "true/false", "Never true in this release."))
PRODUCT_SUPPLY_ROWS <- list(
  c("`good`", "text", "The product."),
  c("`gamma_median`", "number", "Median \u03b3 over the rows with an estimate of their own. **Far too high: do not use it.**"),
  c("`supply_elasticity_median`", "number", "1 / `gamma_median`. **Far too low: do not use it.**"),
  c("`opt_tariff_median`, `opt_tariff_total_median`", "share of the price", "Medians of `opt_tariff` and `opt_tariff_total` over the product's markets. **Far too high: do not use them.**"),
  c("`n_rows_estimated`", "whole number", "Rows behind `gamma_median`."))
# the long record: section 3's order, section 4's reliability and recovery, section 13
truth_order_sentence <- function(ktr) {
  if (is.null(ktr)) return("Read the ordering of exporters within a cell, like their spread, as conditional on the settings.")
  sprintf("The ordering is stable across \u03bb, but at known truth it does not follow the true one (mean rank correlation within cells %s under this release's settings, `docs/results/known_truth_release.md`): read neither the ordering nor the spread of exporters' \u03b3 within a cell as exporter-level information.", .r2(ktr_mean(ktr, "within_rank_r")))
}
# (patch 0182) what two correlations of within-cell gammas amount to, in words: r in the same period, r between the periods
within_reading <- function(same, between) {
  w <- function(r) if (r >= 0.5) "well" else if (r >= 0.3) "moderately" else if (r >= 0.1) "weakly" else "not"
  sprintf("the pattern of exporters within a cell reproduces %s within a period and %s between periods", w(same), w(between))
}
within_short <- function(rel) {   # the README's short form of the same
  p <- function(k) { x <- Filter(function(z) identical(z$config, k), rel$split); if (!length(x)) stop("README: no configuration ", k, " in stage2_reliability_v0160_cfg.json", call. = FALSE); as.numeric(req(x[[1]], "r_within")) }
  a <- p("v0160_cfg"); b <- p("v0160_period"); z <- within_reading(a, b); sprintf("%s (r = %s between odd and even years, %s between 1995\u20132009 and 2010\u20132024, 2%% subsample)", sub("^the pattern", "The pattern", z), .r2(a), .r2(b))
}
within_reliability_sentence <- function(rel) {
  if (is.null(rel)) stop("README: section 4 of the record needs results/stage2_reliability_v0160_cfg.json (analysis/stage2_reliability.R on the odd / even and the two period runs)", call. = FALSE)
  pick <- function(k) { x <- Filter(function(z) identical(z$config, k), rel$split); if (!length(x)) stop("README: no configuration ", k, " in stage2_reliability_v0160_cfg.json", call. = FALSE); x[[1]] }
  a <- pick("v0160_cfg"); b <- pick("v0160_period"); r1 <- as.numeric(req(a, "r_within"))
  sprintf("On the 2%% product subsample, an exporter's deviation from its cell mean correlates between odd- and even-year observations of the same period, under this release's settings, at r = %s (rank \u03c1 %s; \u2248 %s at full panel length by Spearman\u2013Brown), and between 1995\u20132009 and 2010\u20132024 at r = %s (`docs/results/stage2_reliability_v0160_cfg.md`). With the annual moments of v0.12.0 the first was 0.38, but there a year's error entered the changes on both sides of it, and so both halves (`docs/results/stage2_reliability_ship.md`). The new moments reach into the neighbouring years as well, so %s is still an upper bound: %s.",
          format_num(r1), format_num(as.numeric(req(a, "rho_rank"))), format_num(spearman_brown(r1), 2L), format_num(as.numeric(req(b, "r_within"))), .r2(r1), within_reading(r1, as.numeric(req(b, "r_within"))))
}
truth_within_sentence <- function(ktr) {
  if (is.null(ktr)) return("")
  sprintf(" Reproducible is not the same as recovered: on known-truth panels the within-cell deviations of the published \u03b3 correlate with the true ones at %s (`docs/results/known_truth_release.md`; the settings through v0.15.0 without error in the data: `docs/results/known_truth_stage2.md`). The within-cell spread of the published \u03b3 is not exporter-level supply information even when every assumption holds.", .r2(ktr_mean(ktr, "within_r")))
}
moments_record_text <- function(mw, s2b) {
  z <- req(s2b, "imputed"); e <- req(mw, "error")
  sprintf("BACI's annual unit-value changes reverse the next year (first autocorrelation %s) and trade does not move with them: the trace of errors in the quantities that last one year (`docs/results/moment_window_census.md`). In the square of an annual change such an error counts twice, and the model reads it as price variation that trade did not respond to, so \u03c3 comes out too low: on known-truth panels with such errors the \u03c3 \u2212 1 of v0.15.0's settings is 43\u201350%% too low at the median (`docs/results/known_truth_product_ranking.md`). The product of an annual change and the three-year change around it has no expected term in them. It takes four consecutive years of trade by the exporter and by its reference, so more rows are set to the product's prior: %s of them, against 26.7%% in v0.15.0; they carry %s of trade.",
          .r2(as.numeric(req(e, "r1"))), format_pct(req(z, "n_rows"), req(z, "denominator")), format_prop_pct(as.numeric(req(z, "trade_share"))))
}
ridge_record_text <- function(s2b, shrink, old = r[["stage2_shrinkage_census_v0150"]]) {
  sprintf("These products are smaller than the squares and \u03c3 is higher, and either makes the same ridge pull harder. \u03bb = 0.017 in Stage 2b and 0.0085 in Stage 2a, for 0.1 and 0.05, leave it the share it had: the median `gamma_shrink_wt` is %s, against %s in v0.15.0. The optimizer searches in ln \u03b3 since then, because under the weaker ridge the old search stopped short of the optimum in large cells (`docs/results/stage2_search_census.md`).",
          format_num(as.numeric(req(shrink$data$q1$shrink_wt, "p50"))), format_num(as.numeric(req(req(req(old, "q1"), "shrink_wt"), "p50"))))
}
sigma_product_record_text <- function(spc, s2b) {
  if (is.null(spc)) return("")
  d <- spc$data; f3 <- function(v) format_num(as.numeric(v), 3L)
  sprintf("On the two periods of the 2%% subsample a product's median \u03c3 predicts its median in the other period with an error of %s in ln(\u03c3 \u2212 1), one number for all products with %s (gain %s, 95%% interval %s to %s with the products resampled); what a cell adds to its product is worth %s (%s to %s), so none is published (`docs/results/%s.md`). K = %s is the number of solved importers at which a product's own value and the common level count alike. \u03b3 is estimated at the common level and the products' \u03c3 set afterwards, because at known truth the products' \u03b3 and tariffs rank worse when the passes run at the products' own \u03c3 (`docs/results/known_truth_sigma_target.md`). %s.",
          f3(d$errors$products_product), f3(d$errors$products_level), f3(d$gain_product$gain), f3(d$gain_product$lo), f3(d$gain_product$hi), f3(d$gain_cell$gain), f3(d$gain_cell$lo), f3(d$gain_cell$hi), spc$key, su_num(s2b, "product_k", 1L), sub("^of", "Of", cells_at_cap_phrase(s2b)))
}
release_truth_record <- function(ktr) {
  if (is.null(ktr)) return("")
  two <- function(k, f = .r2) sprintf("%s (%s)", f(ktr_mean(ktr, k)), f(ktr_mean(ktr, k, arm = "published"))); lv <- function(v) sprintf("%+.0f%%", 100 * (exp(v) - 1))
  sprintf("At known truth with errors of BACI's kind, this release's settings beside v0.15.0's in parentheses (`validation/known_truth_release.R`, means over %d panels): correlation of the products' \u03c3 with the true one %s, of their median \u03b3 %s, of their median `opt_tariff` %s; level of the median product's `opt_tariff` %s; importers within a product, \u03b3 %s and `opt_tariff` %s; exporters within a cell, \u03b3 %s; median error of a cell's ln(\u03c3 \u2212 1) %s and of its ln `opt_tariff` %s (`docs/results/known_truth_release.md`).",
          length(req(req(ktr, "meta"), "seeds")), two("products_sigma_r"), two("products_gamma_r"), two("products_tariff_r"), two("products_tariff_level", lv), two("within_good_gamma_r"), two("within_good_tariff_r"), two("within_r"), two("sigma_err"), two("opt_tariff_err"))
}
# --- end patch 0182 phrases ---------------------------------------------------

# --- Render ----------------------------------------------------------------

template <- readLines(TEMPLATE_PATH, encoding = "UTF-8", warn = FALSE)
template_text <- paste(template, collapse = "\n")

# glue with double-brace delimiters. .envir provides r, req, and formatters
# to the template's expressions. .trim = FALSE preserves leading whitespace
# in multi-line expressions.
render_env <- new.env(parent = baseenv())
render_env$r <- r
render_env$req <- req
render_env$format_int <- format_int
render_env$format_pct <- format_pct
render_env$format_prop_pct <- format_prop_pct
render_env$dgp_harness_line <- dgp_harness_line
render_env$format_num <- format_num
render_env$asymmetry_phrase <- asymmetry_phrase
render_env$yield_direction_phrase <- yield_direction_phrase
render_env$boundary_phrase <- boundary_phrase
render_env$beyond_inf_phrase <- beyond_inf_phrase
render_env$sigma_bias_sign_phrase <- sigma_bias_sign_phrase
render_env$step2_vce_clause <- step2_vce_clause        # patch 0064
render_env$bootstrap_clause <- bootstrap_clause        # patch 0064
render_env$fallback_clause <- fallback_clause          # patch 0080
render_env$manifest_n_files <- manifest_n_files
render_env$release_tag <- release_tag                  # patch 0141: the manifest's hub tag
render_env$code_release <- code_release                # patch 0210: CITATION.cff's
render_env$code_year <- code_year                      # patch 0214
render_env$second_run_text <- second_run_text          # patch 0214
# (patch 0109) census picks for the template: the shipped table's census if
# one exists, else the newest with its vintage stated (stale_note()).
render_env$SHRINK   <- pick_census("stage2_shrinkage_census")
if (!shrink_census_ok(render_env$SHRINK))
  stop(sprintf("README: %s was computed with --shrink-wt-def %s; the shipped table's sandwich SEs need 'half' (data share = 1 - gamma_shrink_wt). Re-run analysis/stage2_shrinkage_census.R with --shrink-wt-def half.",
               render_env$SHRINK$key, .nz(render_env$SHRINK$data$meta$shrink_wt_def, "<unrecorded>")), call. = FALSE)
render_env$FALLBACK <- pick_census("stage2_fallback_census", legacy = c(stage2_fallback_census = "v0.9.0"))
render_env$stale_note <- stale_note
render_env$spearman_brown <- spearman_brown
render_env$pillar2_cap_note <- pillar2_cap_note
render_env$pillar3_constant_clause <- pillar3_constant_clause   # patch 0113
render_env$provenance_lead <- provenance_lead                   # patch 0116
render_env$provenance_short <- provenance_short                 # patch 0210
render_env$provenance_tail <- provenance_tail                   # patch 0116
render_env$su_num <- su_num; render_env$su_pct <- su_pct   # patch 0158: the sigma update
render_env$se_total_scope <- se_total_scope   # patch 0163
for (.f in c("uv_threshold_phrase", "uv_threshold_detail", "gvr_settle_clause", "gvr_settle_section", "record_gap_note"))   # patch 0168; 0171: the settling clause and the record's section
  assign(.f, get(.f), envir = render_env)
for (.f in c("overview_sigma_text", "release_truth_overview", "release_truth_support", "sigma_meaning_sentence", "sigma_outside_text", "sigma_order_record", "second_update_sentence", "uv_threshold_text", "sigma_row_text", "demand_row_text", "supply_row_text", "elasticities_record", "cells_at_cap_phrase",
             "sigma_se_columns_text", "sigma_source_text", "imputed_sentence", "tariff_total_sentence", "gamma_v_resid_text", "product_table_text",
             "truth_order_sentence", "within_reliability_sentence", "within_short", "truth_within_sentence", "moments_record_text", "ridge_record_text", "sigma_product_record_text", "release_truth_record"))   # patch 0182
  assign(.f, get(.f), envir = render_env)
render_env$trim_cells_text <- trim_cells_text; render_env$shrink_wt_text <- shrink_wt_text   # patch 0183
render_env$gamma_level_text <- gamma_level_text; render_env$gamma_level_record <- gamma_level_record   # patch 0189
for (.f in c("supply_level_text", "level_note", "supply_level_bullet", "supply_level_record")) assign(.f, get(.f), envir = render_env)   # patch 0193
render_env$PRC <- pick_price_response()                                 # patch 0193: how much prices rise with demand; NULL until committed
render_env$SPLIT <- r[["country_table_split"]]; render_env$supply_file_origin <- supply_file_origin   # patch 0196: NULL until the first release in two files
render_env$EXS <- pick_exporter_supply()                                # patch 0195: the same for all that an exporter sells; NULL until committed
for (.f in c("sigma_level_text", "sigma_level_note", "sigma_level_bullet", "sigma_level_record")) assign(.f, get(.f), envir = render_env)   # patch 0197
render_env$SXP <- pick_exporter_prices()                                # patch 0198: sigma's level and the products' order on BACI; NULL until committed
for (.f in c("sigma_line_text", "sigma_line_record")) assign(.f, get(.f), envir = render_env)   # patch 0204
render_env$sigma_lowered_record <- sigma_lowered_record                  # patch 0205
for (.f in c("columns_table", "MAIN_ROWS", "PRODUCT_ROWS", "SUPPLY_ROWS", "PRODUCT_SUPPLY_ROWS", "product_supply_text", "su_field")) assign(.f, get(.f), envir = render_env)   # patch 0210
render_env$KLR <- r[["known_truth_long_run"]]                           # patch 0205: sigma at the level that tariffs show, where the truth is known
render_env$KOS <- r[["known_truth_order_size"]]                         # patch 0207: what BACI would show if larger orders were cheaper
render_env$SLC <- pick_latest("sigma_line_census")                      # patch 0204: whether HS6 lines differ in sigma; NULL until committed
render_env$KSL <- r[["known_truth_sigma_level"]]                        # patch 0197: what the released settings make of sigma where prices and sales move as BACI's do
render_env$KFLAT <- r[["known_truth_flat_supply"]]                      # patch 0193: what the released configuration makes of flat supply
render_env$ELC <- pick_census_opt("elasticities_census")                # patch 0188: the elasticities under plain names; NULL until committed
render_env$SFH <- pick_census_opt("sigma_fallback_hierarchy_census")    # patch 0204: Stage 1's median, which README quotes
render_env$TRIMC <- pick_census_opt("tail_trim_census")                 # patch 0183: what the tail trim does to a cell; NULL until committed
render_env$KTU <- r[["known_truth_sigma_second_update"]]                # patch 0182: sigma solved once or twice
render_env$SORD <- r[["sigma_order_census"]]; render_env$SSHK <- r[["known_truth_shock_variances"]]   # patch 0182: the products' order against outside measures
render_env$KTR <- r[["known_truth_release"]]                            # patch 0182: the released configuration at known truth
render_env$REL <- r[["stage2_reliability_v0160_cfg"]]                    # patch 0182: the split halves of the release's settings (2% subsample)
render_env$MWC <- r[["moment_window_census"]]                           # patch 0182: what BACI's unit values show
render_env$CEPII <- r[["sigma_cepii_check"]]                            # patch 0182: NULL until the comparison is committed
render_env$UVT <- r[["sigma_update_sensitivity_census_0181"]]          # patch 0182: the threshold curve under the release's moments (2% subsample)
.spc <- intersect(c("sigma_product_census_0180", "sigma_product_census_0178"), names(r)); render_env$SPC <- if (length(.spc)) list(data = r[[.spc[1]]], key = .spc[1]) else NULL   # patch 0182
render_env$STICKY <- r[["refresh_sticky_census"]]                       # patch 0174: the 2% rehearsal of the sticky lookup (patch 0173), NULL until committed
render_env$SETTLE <- pick_latest("refresh_settling_census")             # patch 0171: the release run's settling census (_v0140), NULL until committed
render_env$DAMP <- r[["refresh_damp_census"]]                           # patch 0171: the damping rehearsal of patch 0170, NULL until committed
render_env$SUSC <- r[["sigma_update_sensitivity_census"]]              # patch 0168: the 2% census of patch 0165 (the measurement that set the defaults)
render_env$SUSC_FULL <- pick_latest("sigma_update_sensitivity_census")  # patch 0168: the full-data census of a release run (_v0130), NULL until committed
render_env$SUSC_TRIM <- pick_latest_with("sigma_update_sensitivity_census", "trim_grid")   # patch 0169: the newest with the threshold curve
render_env$convergence_clause <- convergence_clause             # patch 0116
render_env$pillar2_coverage_clause <- pillar2_coverage_clause   # patch 0116
render_env$CONV <- pick_census_opt("stage2b_convergence_census")   # patch 0116: NULL until committed
render_env$pole_accuracy_clause <- pole_accuracy_clause           # patch 0118
render_env$window_drift_clause <- window_drift_clause   # patch 0120
render_env$sigma_window_clause <- sigma_window_clause   # patch 0120
render_env$WDRIFT <- pick_latest("window_drift_census")  # patch 0120: the 2% subsample census of patch 0119
render_env$SWIN <- pick_latest("sigma_window_census")    # patch 0120
render_env$sigma_eb_period_clause <- sigma_eb_period_clause           # patch 0123
render_env$SEB <- pick_latest("sigma_eb_period_census")                # patch 0123
render_env$KT <- r[["known_truth_stage2"]]                             # patch 0123: its reading of the EB sigma
render_env$routing_bullet <- routing_bullet                           # patch 0128
render_env$PS <- r[["product_summary_census"]]                          # patch 0128
render_env$KR <- r[["known_truth_routing"]]                             # patch 0128
render_env$AB <- r[["routing_ab"]]                                      # patch 0130
render_env$PW <- r[["product_window_census"]]                           # patch 0130: NULL until committed
render_env$ridge_experiment_bullet <- ridge_experiment_bullet           # patch 0135
render_env$KR5 <- r[["known_truth_ridge"]]; render_env$KEB <- r[["known_truth_eb"]]     # patch 0135
render_env$EB <- r[["ridge_tau2_eb"]]; render_env$CK <- r[["ridge_tau2_check"]]; render_env$TC <- r[["ridge_tariff_check"]]

# (patch 0143) one render for both templates: README.md and the long-form
# Known-limitations record share the environment above.
render_one <- function(text, out_path, what) {
  rendered <- tryCatch(
    glue::glue(text,
               .open = "{{", .close = "}}",
               .envir = render_env,
               .trim = FALSE),
    error = function(e) {
      message("FATAL during ", what, " render: ", conditionMessage(e))
      quit(status = 1L)
    }
  )
  # --- Post-render sanity check ------------------------------------------
  # Any remaining "{{" or "}}" in the rendered output means a placeholder
  # wasn't substituted (typo in key name, double-brace literal that should
  # have been escaped, etc.). Bail loudly rather than committing a broken
  # file.
  if (grepl("\\{\\{|\\}\\}", rendered)) {
    message(sprintf("FATAL: rendered %s contains leftover placeholders ({{ or }}).", what))
    message("       Likely template typo. Search the output for '{{' to find it.")
    broken_path <- paste0(out_path, ".broken")
    writeLines(as.character(rendered), con = file(broken_path, encoding = "UTF-8"))
    message(sprintf("       Wrote broken output to %s for inspection.", broken_path))
    quit(status = 2L)
  }
  # (patch 0163) a table row with more cells than its header loses the excess on
  # GitHub: stop rather than publish a row that renders cut off.
  r_lines <- strsplit(as.character(rendered), "\n", fixed = TRUE)[[1L]]
  bad_rows <- md_table_cell_mismatches(r_lines)
  if (length(bad_rows)) {
    message(sprintf("FATAL: rendered %s has %d table row(s) whose cell count differs from the header's (an unescaped '|' inside a cell: write it \\|): line(s) %s.",
                    what, length(bad_rows), paste(bad_rows, collapse = ", ")))
    message("       First such row starts: ", substr(r_lines[bad_rows[1L]], 1L, 80L))
    quit(status = 3L)
  }
  # --- Write the output --------------------------------------------------
  # Explicit UTF-8 connection. writeLines with a connection avoids the default
  # system-encoding behavior on Windows.
  dir.create(dirname(out_path), showWarnings = FALSE, recursive = TRUE)
  con <- file(out_path, open = "wb", encoding = "UTF-8")
  writeLines(as.character(rendered), con = con, useBytes = TRUE)
  close(con)
  message(sprintf("build_readme.R: wrote %s (%d bytes)", out_path, file.info(out_path)$size))
}
render_one(template_text, OUTPUT_PATH, "README")
record_text <- paste(readLines(RECORD_TEMPLATE_PATH, encoding = "UTF-8", warn = FALSE), collapse = "\n")
render_one(record_text, RECORD_OUTPUT_PATH, "record")
codebook_text <- paste(readLines(CODEBOOK_TEMPLATE_PATH, encoding = "UTF-8", warn = FALSE), collapse = "\n")   # patch 0210
render_one(codebook_text, CODEBOOK_OUTPUT_PATH, "codebook")
