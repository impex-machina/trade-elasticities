# ============================================================================
# test-publication-0210.R  (patch 0210)
#
# What a first-time user, a referee or a journal's data editor meets here:
#   1. the codebook describes every column of every published file, and no other;
#   2. the guide of each folder names every file in it, and none that is gone;
#   3. "1% more" says whether by value or in quantity, and the two numbers for
#      gamma (0.42 and 0.78) belong together;
#   4. code and data have releases of their own: CITATION.cff, README, the
#      bibliography and the page of releases say the same;
#   5. credit and license of the package that Stage 1 is ported from, and of BACI;
#   6. no private storage, no plans for letters, no unfinished figure, and no patch
#      numbers where a user reads;
#   7. the log's table of rules: each rule was committed before BACI's numbers;
#   8. Tables 2 and 4 of the paper have no gaps;
#   9. the hook and GitHub's check guard the codebook as they do the README;
#  10. every link from one document to another leads to a file and a heading, and
#      every table has the same number of cells in each row: GitHub shows the
#      others as raw text or drops what is too much;
#  11. on Hugging Face a release's tag has the card that describes its files:
#      scripts/hf_tag_release.py moves it there, and only if no data file differs.
# ============================================================================

.pu_root <- function() dirname(locate_source_dir())
.pu_rd <- function(...) readLines(file.path(.pu_root(), ...), warn = FALSE, encoding = "UTF-8")
.pu_flat <- function(...) gsub("\\s+", " ", paste(.pu_rd(...), collapse = " "))
.pu_has <- function(text, ...) for (x in c(...)) testthat::expect_true(grepl(x, text, fixed = TRUE), info = x)
.pu_js <- function(f) jsonlite::fromJSON(file.path(.pu_root(), "results", paste0(f, ".json")))
.pu_git <- function(...) { o <- suppressWarnings(tryCatch(system2("git", c("-C", shQuote(.pu_root()), ...), stdout = TRUE, stderr = FALSE), error = function(e) structure("", status = 1L))); if (is.null(attr(o, "status"))) as.character(o) else NULL }
.pu_files <- function(...) { f <- .pu_git("ls-files", "--cached", "--others", "--exclude-standard", "--", ...); if (is.null(f)) testthat::skip("not a Git checkout"); f <- unique(f); f[file.exists(file.path(.pu_root(), f))] }
.pu_split <- function(x) strsplit(trimws(gsub("\\s+", " ", x)), " ", fixed = TRUE)[[1]]

# As published with v0.17.0. The main table's and the supply file's are in R/country_table.R.
.pu_columns <- list(
  stage1 = .pu_split("importer good sigma omega rho gamma_common omega_floored sigma_capped omega_capped sigma_se omega_se rho_se fstat_kp fstat_het jstat jstat_pval jstat_h stockyogo_pass stockyogo_cv
    stockyogo_pass_gs25 stockyogo_cv_gs25 sargan_pass jstat_h_pval_gs sargan_pass_gs gs_pass_both adjust final_source hliml_status hliml_method hliml_cf_admissibility hliml_negative_omega boundary_corner
    edge_se_method step2_vce_method stage1_uv_trim edge_se_status hliml_boundary_edge hliml_Q sigma_hliml_cf omega_hliml_cf rho_hliml_cf hliml_cf_status hliml_cf_admissible hliml_cf_inversion hliml_Q_cf
    sigma_hliml_bd omega_hliml_bd hliml_bd_edge hliml_bd_usable hliml_Q_bd sigma_step2 omega_step2 rho_step2 step2_inversion_status sigma_hliml omega_hliml rho_hliml n_obs n_exporters kappa lambda_min status gamma convergence"),
  stage2a = .pu_split("exporter avg_trade total_trade importer sigma gamma gamma_se gamma_se_total sigma_robust sigma_se dgamma_dsigma gamma_se_status gamma_exposure gamma_shrink_wt ref_exporter convergence obj_value tier good
    opt_tariff opt_tariff_all opt_tariff_total gamma_v_resid trim_reason"),
  product = .pu_split("good substitution_elasticity sigma_median n_cells n_rows trade sigma_cells sigma_weight"),
  product_supply = .pu_split("good supply_elasticity_median opt_tariff_median opt_tariff_total_median gamma_median n_rows_estimated"),
  run = .pu_split("refresh usable_rows tier1_rows tier1_abs_dlng_p90 rows abs_dlng_p50 abs_dlng_p90 abs_dlng_p99 abs_dlng_max share_rows_gt_1pct cells share_cells_tariff_gt_1pct tariff_abs_dln_p50 until cap rule_met damp lookup_ln_mean
    sticky carried_rows good n own weight sigma update_pass cells_profiled cells_updated at_floor at_cap sigma_median_before sigma_median_after shrink_b_half shrink_b_full level_sigma unprofiled moment_window gamma_v_passes sigma_target
    sigma_product_k products_own product_weight_p50 product_sigma_p10 product_sigma_p50 product_sigma_p90 track gammas scope prior_median_before prior_median_after stage2a_rows cells_unprofiled_level trim_sigma_tail sigma_median_shrunk"))

test_that("the codebook describes every column of every published file, and no other", {
  e <- new.env(); sys.source(file.path(.pu_root(), "R", "country_table.R"), envir = e); L <- .pu_rd("docs", "codebook.md")
  part <- function(h) { k <- grep("^## ", L); i <- which(L == paste("##", h)); expect_length(i, 1L); paste(L[i:(min(c(k[k > i], length(L) + 1L)) - 1L)], collapse = "\n") }
  supply <- c(e$COUNTRY_KEYS, setdiff(e$RUN_COLUMNS, e$MAIN_COLUMNS))
  for (k in list(list("The main table", e$MAIN_COLUMNS), list("The supply file", supply), list("The product table", .pu_columns$product), list("Supply by product", .pu_columns$product_supply), list("Stage 1", .pu_columns$stage1))) {
    b <- codebook_columns(k[[1]]); expect_setequal(b, k[[2]]); expect_false(anyDuplicated(b) > 0L, info = k[[1]]) }
  expect_length(.pu_columns$stage1, 64L)
  .pu_has(gsub("\\s+", " ", part("Stage 2a")), "without `supply_elasticity` and `sigma_used_for_gamma` and with `sigma`, `avg_trade` and `total_trade`")
  expect_setequal(.pu_columns$stage2a, setdiff(c(supply, "sigma", "avg_trade", "total_trade"), c("supply_elasticity", "sigma_used_for_gamma")))
  for (x in .pu_columns$run) expect_true(grepl(paste0("`", x, "`"), part("Records of the run"), fixed = TRUE), info = x)
  v <- part("Validation"); for (f in c("liml_validation_tier1a", "liml_validation_tier1b", "se_calibration_mc_summary", "se_calibration_mc_per_param", "bootstrap_se_cells", "bootstrap_se_summary")) { .pu_has(v, sprintf("**`%s.csv`.**", f)); for (x in names(utils::read.csv(file.path(.pu_root(), "docs", "methodology", paste0(f, ".csv")), nrows = 1L, check.names = FALSE))) expect_true(grepl(paste0("`", x, "`"), v, fixed = TRUE), info = paste(f, x)) }
  # every published file is in the first table, by its path without the ending
  man <- utils::read.csv(file.path(.pu_root(), "data", "manifest.csv"), stringsAsFactors = FALSE); p <- unique(sub("[.](rds|csv|parquet|txt)$", "", sub("^data/derived/", "", man$local_path))); top <- paste(L[seq_len(grep("^## In all files", L))], collapse = "\n")
  for (x in p[!grepl("^validation/|_summary$|_gamma_v_refresh$|_sigma_", p) | grepl("^product/", p)]) expect_true(grepl(paste0("`", x, "`"), top, fixed = TRUE), info = x)
  expect_length(grep("^validation/", p), 6L); expect_length(grep("^stage2b/.*(_summary|_gamma_v_refresh|_sigma_[a-z_]+)$", p[!grepl("fixed_sigma$", p)]), 5L)
  # and where the files are at hand, theirs
  at <- function(re) { f <- man$local_path[grepl(re, man$local_path)]; f <- file.path(.pu_root(), f); f[file.exists(f)] }
  for (k in list(list("stage1/.*_feenstra_sigma[.]rds$", .pu_columns$stage1), list("stage2a/.*[.]rds$", .pu_columns$stage2a))) for (f in at(k[[1]])) expect_setequal(names(readRDS(f)), k[[2]])
  for (k in list(list("product/.*_product_summary[.]csv$", .pu_columns$product), list("product/.*_product_supply_for_comparison[.]csv$", .pu_columns$product_supply))) for (f in at(k[[1]])) expect_setequal(names(utils::read.csv(f, nrows = 1L)), k[[2]])
  for (f in at("stage2b/.*[.]csv$")) expect_identical(setdiff(names(utils::read.csv(f, nrows = 1L)), .pu_columns$run), character(0), info = f)
})

test_that("each folder's guide names every file of the folder, and none that is gone", {
  for (d in c("scripts", "analysis", "validation", "docs/results")) {
    f <- .pu_files(d); f <- basename(f[dirname(f) == d]); f <- setdiff(f, c("README.md", ".gitkeep")); g <- paste(c(.pu_rd(d, "README.md"), if (d == "validation") .pu_rd("docs", "methodology", "README.md")), collapse = "\n"); expect_gt(length(f), 25L)
    named <- unlist(regmatches(g, gregexpr("(?<=`)[A-Za-z0-9_.-]+(?=`)", g, perl = TRUE))); want <- if (d == "docs/results") sub("[.]md$", "", f) else f
    expect_identical(setdiff(want, named), character(0), info = d)
    if (d %in% c("scripts", "analysis")) expect_identical(setdiff(grep("[.](R|py)$", named, value = TRUE), c(f, "product_summary.R")), character(0), info = d)
    if (d == "docs/results") { l <- unlist(regmatches(g, gregexpr("(?<=\\]\\()[A-Za-z0-9_]+[.]md(?=\\))", g, perl = TRUE))); expect_setequal(l, grep("[.]md$", f, value = TRUE)) } }
  # the README sends a reader to each of them
  .pu_has(.pu_flat("README.md"), "`scripts/`, `analysis/`, `validation/`, `docs/results/` and `docs/methodology/` have a README each"); expect_true(file.exists(file.path(.pu_root(), "docs", "methodology", "README.md")))
  # what is said of a cloud machine is marked as not needed
  .pu_has(.pu_flat("scripts", "box", "README.md"), "Nothing here is needed to replicate the estimates")
})

test_that("1% more says by value or in quantity, and gamma's two numbers belong together", {
  for (f in c("README.md", "docs/hf_dataset_card.md", "docs/codebook.md", "docs/methodology/estimator.md", "docs/own_data.md", "docs/known_limitations_record.md", "paper/README.md")) {
    x <- .pu_flat(f); at <- gregexpr("1% more", x, fixed = TRUE)[[1]]; if (at[1] < 0L) next
    for (i in at) { near <- substr(x, max(1L, i - 130L), i + 130L); expect_true(grepl("value|quantity|order 1%", near), info = paste(f, near)) } }
  skip_if_not_installed("jsonlite"); s2 <- .pu_js("stage2b_summary"); a <- .pu_js("price_response_census_v0161")$pairs; a <- a[a$sample == "all" & a$years == "all" & a$lag == 3, ]
  expect_equal(s2$gamma_median / (1 + s2$gamma_median), a$implied, tolerance = 0.06)          # medians of the same thing on two sets of rows
  .pu_has(.pu_flat("README.md"), sprintf("not by the %.2f%% that the estimated \u03b3 imply. (\u03b3 itself is per 1%% more in quantity and therefore a larger number, %.2f at the median.)", a$implied, s2$gamma_median), "for 1% more in value the price rises by \u03b3 / (1 + \u03b3) percent")
})

test_that("code and data are numbered apart, and every place says the same", {
  cff <- .pu_rd("CITATION.cff"); v <- sub("^version: ", "", grep("^version: ", cff, value = TRUE)); expect_length(v, 1L); d <- sub("^ +version: ", "", grep("^ +version: ", cff, value = TRUE)); expect_length(d, 1L)
  tag <- unique(sub("^.*/resolve/([^/]+)/.*$", "\\1", utils::read.csv(file.path(.pu_root(), "data", "manifest.csv"), stringsAsFactors = FALSE)$hf_url)); expect_identical(d, tag); expect_true(numeric_version(sub("^v", "", v)) >= numeric_version(sub("^v", "", tag)))
  r <- .pu_flat("README.md"); .pu_has(r, sprintf("*Trade Elasticities (BACI HS92 V202601)*, %s", tag), sprintf("*trade-elasticities*, %s [Computer software]", v), sprintf("%s is the current release of the estimates; %s is that of the code and documents", tag, v))
  b <- strsplit(paste(.pu_rd("paper", "references.bib"), collapse = "\n"), "\n@", fixed = TRUE)[[1]]; ver <- function(k) sub("(?s)^.*version += [{]([^}]+)[}].*$", "\\1", grep(k, b, fixed = TRUE, value = TRUE), perl = TRUE); expect_identical(ver("{impexmachina_data,"), tag); expect_identical(ver("{impexmachina_code,"), v)
  rel <- .pu_flat("docs", "releases.md"); .pu_has(rel, "## Releases of the code alone", sprintf("- **%s**, ", v)); .pu_has(.pu_flat("paper", "README.md"), sprintf("%s of the data, and that of the code in [`CITATION.cff`]", tag))
})

test_that("the package that Stage 1 is ported from, and BACI, have their credit and license", {
  .pu_has(.pu_flat("README.md"), "is a port to R of the Stata and Mata programs in Grant and Soderbery's replication package", "https://doi.org/10.17632/3ffp863bs8.1", "https://creativecommons.org/licenses/by/4.0/", "docs/methodology/stata_port_deviations.md", "https://spdx.org/licenses/etalab-2.0.html", "We thank Matthew Grant and Anson Soderbery")
  head <- paste(.pu_rd("R", "liml_estimator.R")[1:60], collapse = " "); .pu_has(head, "10.17632/3ffp863bs8.1"); expect_match(head, "CC.BY.4\\.0"); .pu_has(.pu_flat("docs", "methodology", "stata_port_deviations.md"), "10.17632/3ffp863bs8.1")
  .pu_has(paste(.pu_rd("paper", "references.bib"), collapse = "\n"), "{Soderbery2024package,", "10.17632/3ffp863bs8.1"); for (f in list("docs/hf_dataset_card.md", "paper/README.md")) expect_match(.pu_flat(f), "Etalab Open Licen[cs]e 2.0", info = f)
})

test_that("nothing internal stands in a public text", {
  f <- .pu_files("."); f <- f[grepl("[.](md|R|py|sh|cpp|yml|cff|bib|hpp)$|^[.]gitignore$|hooks/", f) & !startsWith(f, "renv/")]; expect_gt(length(f), 300L); me <- "tests/testthat/test-publication-0210.R"
  for (x in setdiff(f, me)) { t <- .pu_rd(x); s <- unlist(regmatches(t, gregexpr("s3://[A-Za-z0-9._-]+", t))); expect_identical(setdiff(s, c("s3://NAME", "s3://te-test")), character(0), info = x)
    expect_length(grep("\\b(TODO|FIXME)\\b", t), 0L) }
  docs <- f[grepl("[.]md$", f)]; for (x in docs) { t <- .pu_flat(x); for (k in c("flagged to the author", "correspondence with the author", "courteous query", "Figure 1 (to draw)", "Paper paragraph (draft)", "should not be used as it stands", "N+7", "fresh_eyes_review_", "past-chat", "private S3")) expect_false(grepl(k, t, fixed = TRUE), info = paste(x, k)) }
  # no patch numbers where a user reads: the first page, the codebook, the method, the guides, and the card above its releases
  card <- .pu_rd("docs", "hf_dataset_card.md"); for (x in list(.pu_rd("README.md"), .pu_rd("docs", "codebook.md"), .pu_rd("docs", "methodology", "estimator.md"), .pu_rd("docs", "own_data.md"), .pu_rd("docs", "replication.md"), .pu_rd("paper", "README.md"), card[seq_len(which(card == "## Releases"))])) expect_length(grep("\\bpatch(es)? 0[0-9]{3}\\b", x), 0L)
  for (x in c("README.md", "README.template.md", "docs/hf_dataset_card.md", "docs/codebook.md", "paper/README.md")) expect_false(any(grepl("HuggingFace", .pu_rd(x), fixed = TRUE)), info = x)
})

test_that("each rule of the log's table was committed before the numbers it reads", {
  L <- .pu_rd("docs", "measurement_log.md"); i <- which(L == "## The rules at a glance"); expect_length(i, 1L); r <- L[i:(grep("^## ", L)[grep("^## ", L) > i][1] - 1L)]; r <- grep("^\\| .*`[0-9a-f]{7}`", r, value = TRUE); expect_gte(length(r), 9L)
  h <- lapply(r, function(x) regmatches(x, gregexpr("(?<=`)[0-9a-f]{7}(?=`)", x, perl = TRUE))[[1]]); two <- lengths(h) == 2L; expect_identical(sum(!two), sum(grepl("the same commit", r, fixed = TRUE)))
  if (!identical(.pu_git("rev-parse", "--is-shallow-repository"), "false")) skip("needs the whole history")
  for (k in seq_along(h)) { for (x in h[[k]]) expect_identical(.pu_git("cat-file", "-t", x), "commit", info = x); if (two[k]) { b <- .pu_git("merge-base", h[[k]][1], h[[k]][2]); expect_identical(substr(b, 1L, 7L), h[[k]][1], info = r[k]) } }
})

test_that("tables 2 and 4 of the paper have no gaps", {
  L <- .pu_rd("paper", "exhibits.md"); tab <- function(k) { i <- grep(sprintf("^## Table %s[.] ", k), L); expect_length(i, 1L); x <- L[i:(grep("^## ", L)[grep("^## ", L) > i][1] - 1L)]; x <- grep("^\\| [^*-]", x, value = TRUE)[-1L]; do.call(rbind, lapply(strsplit(x, " | ", fixed = TRUE), function(v) trimws(gsub("|", "", v, fixed = TRUE)))) }
  a <- tab("2"); expect_identical(dim(a), c(6L, 8L)); expect_false(any(a %in% c("\u2013", "", "NA")))
  b <- tab("4"); expect_identical(ncol(b), 6L); expect_false(any(b[, 2:3] %in% c("\u2013", "", "NA"))); gap <- apply(b[, 4:6] == "\u2013", 1L, any); expect_true(all(grepl("\u03b3|tariff|True|Returned", b[gap, 1L]))); expect_identical(sum(!gap), 5L)          # sigma, its error, its order and the panels
})

test_that("every link between the documents leads somewhere", {
  slug <- function(h) gsub(" ", "-", gsub("[^a-z0-9 _-]", "", tolower(h))); f <- .pu_files("."); f <- f[grepl("[.]md$", f)]; n <- 0L
  for (x in f) { t <- paste(.pu_rd(x), collapse = "\n"); t <- gsub("(?s)```.*?```", "", t, perl = TRUE); at <- unlist(regmatches(t, gregexpr("(?<=\\]\\()[^)\\s]+", t, perl = TRUE))); at <- sub("^https://github.com/impex-machina/trade-elasticities/(blob|tree)/main/", "/", at); at <- unique(at[!grepl("^[a-z]+:", at)])
    for (a in at) { n <- n + 1L; p <- sub("#.*$", "", a); p <- if (!nzchar(p)) x else if (startsWith(p, "/")) sub("^/", "", p) else file.path(dirname(x), p); expect_true(file.exists(file.path(.pu_root(), p)), info = paste(x, a))
      if (grepl("#", a, fixed = TRUE) && file.exists(file.path(.pu_root(), p))) expect_true(sub("^.*#", "", a) %in% slug(sub("^#+ ", "", grep("^#+ ", .pu_rd(p), value = TRUE))), info = paste(x, a)) } }
  expect_gt(n, 250L)
})

test_that("every table of every document is one on GitHub, too", {
  f <- .pu_files("."); f <- f[grepl("[.]md$", f)]; n <- 0L; cells <- function(x) lengths(regmatches(x, gregexpr("(?<!\\\\)[|]", x, perl = TRUE)))
  for (x in f) { L <- trimws(sub("^> ?", "", .pu_rd(x))); i <- which(grepl("^[|]", L) & cumsum(grepl("^```", L)) %% 2L == 0L); if (!length(i)) next
    for (b in split(i, cumsum(c(1L, diff(i) != 1L)))) { if (b[1L] > 1L && nzchar(L[b[1L] - 1L])) next; n <- n + 1L; expect_true(length(b) >= 2L && grepl("^[|][-: |]+[|]$", L[b[2L]]) && length(unique(cells(L[b]))) == 1L, info = sprintf("%s, line %d", x, b[1L])) } }          # a line of running text can begin with a |, too
  expect_gt(n, 150L)
})

test_that("the hook and GitHub's check compare the codebook too", {
  for (f in list(c("scripts", "hooks", "pre-commit"), c(".github", "workflows", "test.yml"))) .pu_has(paste(do.call(.pu_rd, as.list(f)), collapse = "\n"), "README_CODEBOOK_BUILD_OUTPUT=", "docs/codebook.md")
})

# A stand-in for the hub: a folder for each commit, and in state.json the newest one and the tags
.pu_hub <- c("import hashlib, json, os, shutil", "from pathlib import Path", "from types import SimpleNamespace as N",
             "H = Path(os.environ['FAKE_HUB']); S = H / 'state.json'",
             "def rd(): return json.loads(S.read_text())",
             "def wr(s): S.write_text(json.dumps(s))",
             "def at(r): return rd()['head'] if r is None else rd()['tags'].get(r, r)",
             "class HfApi:",
             "    def dataset_info(self, repo, revision=None, files_metadata=False):",
             "        c = at(revision)",
             "        return N(sha=c, siblings=[N(rfilename=p.relative_to(H / c).as_posix(), blob_id=hashlib.sha1(p.read_bytes()).hexdigest()) for p in sorted((H / c).rglob('*')) if p.is_file()])",
             "    def list_repo_refs(self, repo, repo_type): return N(tags=[N(name=k, target_commit=v) for k, v in rd()['tags'].items()])",
             "    def delete_tag(self, repo, tag, repo_type): s = rd(); del s['tags'][tag]; wr(s)",
             "    def create_tag(self, repo, tag, revision, repo_type, exist_ok=False): s = rd(); assert tag not in s['tags']; s['tags'][tag] = revision; wr(s)",
             "    def upload_file(self, path_or_fileobj, path_in_repo, repo_id, repo_type, commit_message):",
             "        s = rd(); c = 'c%d' % len(list(H.iterdir())); shutil.copytree(H / s['head'], H / c)",
             "        (H / c / path_in_repo).write_bytes(path_or_fileobj); s['head'] = c; wr(s); return N(commit_url=c)",
             "def hf_hub_download(repo, name, repo_type, revision=None, force_download=False): return str(H / at(revision) / name)")

test_that("on the hub a release's tag follows the card, and only if no data file differs", {
  py <- Sys.which(c("py", "python3")); py <- py[nzchar(py)]; if (!length(py)) skip("no Python")
  td <- normalizePath(tempfile("hub_"), winslash = "/", mustWork = FALSE); oid <- strrep("a1", 20L); hub <- file.path(td, "hub")
  for (d in c("lib", "docs", "data", file.path("hub", oid, "product"))) dir.create(file.path(td, d), recursive = TRUE)
  code <- .pu_rd("scripts", "hf_tag_release.py"); k <- which(code == 'REPO, KIND = "impex-machina/trade-elasticities", "dataset"'); expect_length(k, 1L)
  old <- Sys.getenv(c("PYTHONPATH", "FAKE_HUB", "HF_HUB_OFFLINE"), unset = NA); wd <- setwd(td)
  on.exit({ setwd(wd); for (k in names(old)) if (is.na(old[[k]])) Sys.unsetenv(k) else do.call(Sys.setenv, as.list(old[k])); unlink(td, recursive = TRUE) }, add = TRUE)
  Sys.setenv(PYTHONPATH = file.path(td, "lib"), FAKE_HUB = hub, HF_HUB_OFFLINE = "1")
  code[k] <- 'REPO, KIND = "nobody/nothing", "dataset"'; writeLines(code, "tag.py")                                    # never the real dataset, whatever Python loads
  writeLines(.pu_hub, "lib/huggingface_hub.py"); at <- suppressWarnings(system2(py[[1L]], c("-c", shQuote("import huggingface_hub as h; print(h.__file__)")), stdout = TRUE, stderr = TRUE))
  if (!any(grepl(basename(td), at, fixed = TRUE))) skip("Python does not load the stand-in")
  writeLines("sigma", file.path(hub, oid, "product", "table.csv")); writeLines("the card of v0.1.0", file.path(hub, oid, "README.md"))
  state <- function() jsonlite::fromJSON(file.path(hub, "state.json")); put <- function(head, tags) writeLines(jsonlite::toJSON(list(head = head, tags = tags), auto_unbox = TRUE), file.path(hub, "state.json"))
  card <- function(x) writeLines(c(x, "", sprintf("> **v0.2.0 (2026-01-02).** Data revision: `%s`.", oid), ">", "> **v0.1.0 (2026-01-01).** The first."), "docs/hf_dataset_card.md")
  run <- function() { o <- suppressWarnings(system2(py[[1L]], c("tag.py", "--card"), stdout = TRUE, stderr = TRUE)); list(status = if (is.null(attr(o, "status"))) 0L else attr(o, "status"), text = paste(o, collapse = "\n")) }
  put(oid, list(v0.2.0 = oid)); card("# What the files of v0.2.0 are")
  a <- run(); expect_identical(a$status, 0L, info = a$text); s <- state(); expect_false(identical(s$head, oid)); expect_identical(s$tags$v0.2.0, s$head)
  expect_identical(readLines(file.path(hub, s$tags$v0.2.0, "README.md")), readLines("docs/hf_dataset_card.md")); expect_identical(readLines(file.path(hub, s$tags$v0.2.0, "product", "table.csv")), "sigma")
  b <- run(); expect_identical(b$status, 0L, info = b$text); expect_identical(state(), s)                              # once more: nothing to do
  writeLines("another sigma", file.path(hub, s$head, "product", "table.csv")); put(s$head, list(v0.2.0 = oid))         # a data file that the card's revision does not have
  d <- run(); expect_identical(d$status, 1L); expect_match(d$text, "product/table.csv: not the same"); expect_identical(state()$tags$v0.2.0, oid)
  writeLines("sigma", file.path(hub, s$head, "product", "table.csv")); put(s$head, structure(list(), names = character()))   # stopped after the old tag was taken away
  e <- run(); expect_identical(e$status, 0L, info = e$text); expect_identical(state()$tags$v0.2.0, s$head)
})
