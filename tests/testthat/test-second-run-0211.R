# ============================================================================
# test-second-run-0211.R  (patch 0211)
#
#   1. --pooled-from: what Stage 2 takes over all products can come from the files of
#      a run on all of them, and a run on some then gives their estimates;
#   2. scripts/check_products.R sets a table made again beside the published one;
#   3. scripts/second_run.R makes the records with the commands that docs/replication.md
#      gives, compares them, and keeps the passages of two guides, which say what the
#      record says or, before there is one, that there is none;
#   4. analysis/soderbery2018_published.R reads Soderbery's file and sets it beside this
#      dataset;
#   5. docs/ai_use.md is found from README, card and paper guide, and what it says of
#      tests and commits is so;
#   6. the two signs of Eq. (11): exchanging the destinations leaves the equation as it
#      is with the derived signs, and does not with the printed ones.
#
# The run on some products beside the one on all is made in test-runner-e2e-smoke.R.
# ============================================================================

.sr_root <- function() dirname(locate_source_dir())
.sr_rd <- function(...) sub("\r$", "", readLines(file.path(.sr_root(), ...), warn = FALSE, encoding = "UTF-8"))
.sr_env <- function(...) { e <- new.env(parent = globalenv()); for (f in c(...)) sys.source(file.path(.sr_root(), f), envir = e); e }
.sr_git <- function(...) { o <- suppressWarnings(tryCatch(system2("git", c("-C", shQuote(.sr_root()), ...), stdout = TRUE, stderr = FALSE), error = function(e) structure("", status = 1L))); if (is.null(attr(o, "status"))) as.character(o) else NULL }
suppressPackageStartupMessages(library(data.table))

# --- 1. what is taken over all products ----------------------------------------------

test_that("--pooled-from reads what a run on all products took over them, and refuses a folder without it", {
  e <- .sr_env("R/iteration_helpers.R"); td <- tempfile("te_pool_"); d <- file.path(td, "stage2b"); dir.create(d, recursive = TRUE); dir.create(file.path(td, "stage2a")); on.exit(unlink(td, recursive = TRUE))
  expect_null(e$read_pooled(NULL)); expect_error(e$read_pooled(d), "no *_sigma_update_passes.csv", fixed = TRUE); f <- file.path(d, "x_sigma_update_passes.csv")
  fwrite(data.table(update_pass = 1L, level_sigma = 3.5), f); expect_error(e$read_pooled(d), "has no column prior_median_before, prior_median_after", fixed = TRUE)
  fwrite(data.table(update_pass = 1L, level_sigma = 1, prior_median_before = 0.8, prior_median_after = 0.9), f); expect_error(e$read_pooled(d), "lacks one of the numbers", fixed = TRUE)
  fwrite(data.table(update_pass = 1L, level_sigma = 3.5, prior_median_before = 0.8, prior_median_after = 0.9), f); p <- e$read_pooled(d); expect_equal(unlist(p$log), c(prior_median_before = 0.8, prior_median_after = 0.9, level_sigma = 3.5)); expect_null(p$tails); expect_null(p$tails_2a)
  # the bounds of the tails: the lowest and the highest gamma that were kept, from the supply file before the main table, which may have no gamma
  saveRDS(data.frame(gamma = c(0.01, 0.2, 3, 90, NA), trim_reason = c("gamma_lo", NA, NA, "gamma_hi", "na_sigma_or_gamma")), file.path(d, "x_fixed_sigma.rds")); expect_equal(e$read_pooled(d)$tails, c(0.2, 3))
  saveRDS(data.frame(gamma = c(0.3, 4), trim_reason = NA_character_), file.path(d, "x_supply_for_comparison.rds")); saveRDS(data.frame(gamma = c(0.5, 7, 80), trim_reason = c(NA, NA, "gamma_hi")), file.path(td, "stage2a", "x_fixed_sigma.rds")); p <- e$read_pooled(d); expect_equal(p$tails, c(0.3, 4)); expect_equal(p$tails_2a, c(0.5, 7))
  cli <- .sr_env("R/parse_cli.R"); expect_null(suppressWarnings(cli$parse_cli(c("--data", .sr_root())))$pooled_from); expect_identical(cli$parse_cli(c("--data", .sr_root(), "--pooled-from", d))$pooled_from, d)
})

test_that("with the level of all products, some products get the sigmas that they have among all", {
  e <- .sr_env("R/sigma_update.R", "R/utils_general.R"); set.seed(20261231); n <- 400L; prof <- data.table(importer = rep(1:40, 10L), good = rep(sprintf("%04d", 101:110), each = 40L), status = sample(c("ok", "floor"), n, TRUE, c(0.8, 0.2))); prof[, sigma := 1 + exp(rnorm(.N, 0.9 + as.integer(good) %% 7L / 5, 0.6))]
  all <- e$sigma_targets(prof, "product", product_k = 5.3); some <- prof[good %in% c("0102", "0107", "0110")]; own <- e$sigma_targets(some, "product", product_k = 5.3); with <- e$sigma_targets(some, "product", product_k = 5.3, level = all$level)
  df <- function(d) data.frame(lapply(as.list(d), unname)); expect_equal(df(with$by_good), df(all$by_good[good %in% some$good])); expect_equal(with$level, all$level); expect_true(max(abs(own$by_good$sigma / with$by_good$sigma - 1)) > 1e-3)          # without it they would not
  expect_equal(df(e$sigma_targets(prof, "product", product_k = 5.3, level = all$level)$by_good), df(all$by_good))
})

# --- 2. products made again ------------------------------------------------------------

test_that("check_products.R: rows, columns and the rule", {
  e <- .sr_env("scripts/check_products.R"); b <- data.table(importer = rep(c(842L, 276L), each = 2L), exporter = c(156L, 392L), good = "0101", gamma = c(1, 2, 3, NA), gamma_se = c(0.1, 0.2, 0.3, NA)); a <- copy(b)[4:1][, `:=`(importer = as.character(importer), good = 101L)]
  z <- e$ckp_compare(a, rbind(b, copy(b)[, good := "8703"]), c("gamma", "gamma_se")); expect_identical(c(z$rows, z$only_again, z$only_published), c(4L, 0L, 0L)); expect_equal(z$columns$values, c(3L, 3L)); expect_equal(z$columns$max, c(0, 0)); expect_identical(e$ckp_says(list(z)), "AS PUBLISHED")          # another product of the published table does not count
  a[exporter == 392L & importer == "842", gamma := 2.1]; z <- e$ckp_compare(a, b, "gamma"); expect_equal(z$columns$max, 0.05); expect_equal(z$columns$within_1pct, 2 / 3); expect_identical(e$ckp_says(list(z)), "DIFFERS")
  a[, gamma := NULL]; expect_error(e$ckp_compare(a, b, "gamma"), "no column gamma"); expect_error(e$ckp_compare(b[c(1L, 1L)], b, "gamma"), "twice"); m <- e$ckp_compare(b[1:3], b, "gamma"); expect_identical(m$only_published, 1L); expect_identical(e$ckp_says(list(m)), "DIFFERS")
  b2 <- copy(b)[1L, gamma := NA]; expect_equal(e$ckp_compare(b2, b, "gamma")$columns$max, Inf)                                                               # missing in one of the two is a difference
  o <- list(meta = list(date = "2027-01-01", release = "v0.17.0", seed = "20260926", r = "R", git_rev = "abc", products_published = 1240L), products = c("0101", "8703"), says = "AS PUBLISHED", tables = list(stage1 = e$ckp_compare(b, b, "gamma"), stage2a = z)); L <- e$ckp_md(o); expect_true(any(grepl("they come out as published", L, fixed = TRUE)))
  expect_identical(length(unique(lengths(regmatches(L[startsWith(L, "|")], gregexpr("|", L[startsWith(L, "|")], fixed = TRUE))))), 1L)
})

# --- 3. the records a second time --------------------------------------------------------

test_that("second_run.R makes each record with the command that the guide gives, and only records that are here", {
  e <- .sr_env("scripts/second_run.R"); root <- .sr_root(); expect_false("outside" %in% vapply(e$sr_steps("D", "R", "O"), `[[`, "", "id")); s <- e$sr_steps("../BACI_HS92_V202601", "RAW", "OUT", files = c("--cepii", "final_tariff_HS4.dta", "--concordance", "../concordance")); guide <- paste(.sr_rd("docs", "replication.md"), collapse = "\n"); ids <- vapply(s, `[[`, "", "id"); expect_identical(anyDuplicated(ids), 0L)
  for (x in s) { for (r in setdiff(x$records, "products_again")) expect_true(file.exists(file.path(root, "results", paste0(r, ".json"))), info = r)
    for (cmd in x$run) { expect_true(file.exists(file.path(root, cmd[1L])), info = cmd[1L]); expect_true(grepl(cmd[1L], guide, fixed = TRUE), info = cmd[1L]); src <- paste(.sr_rd(cmd[1L]), collapse = "\n"); for (f in grep("^--", cmd, value = TRUE)) expect_true(grepl(f, src, fixed = TRUE), info = paste(cmd[1L], f)) } }
  for (x in s[ids %in% c("prices", "supply", "sigma", "lines")]) { cmd <- x$run[[1L]]; expect_match(guide, paste(c("Rscript", cmd[1:3]), collapse = " "), fixed = TRUE) }
  sub <- .sr_env("scripts/subsample_runs.R"); expect_setequal(e$SR_FROM_RUNS, vapply(sub$ssr_readings("o", "r", "p", "s"), `[[`, "", "name"))
  # what the README, the card's first section and the exhibits quote from BACI is among them
  must <- c("price_response_census_v0161", "exporter_supply_census_v0161", "sigma_exporter_prices_census_v0170", "stage1_summary", "stage2b_summary", "product_window_census", "product_summary_census", "stage2_reliability_v0160_cfg", "sigma_product_census_0180", "sigma_line_census_v0170", "demand_by_year", "sigma_order_census"); expect_identical(setdiff(must, unlist(lapply(s, `[[`, "records"))), character(0))
})

test_that("second_run.R compares, says what moved, and fills its two passages of the guide in", {
  e <- .sr_env("scripts/second_run.R"); mv <- .sr_env("scripts/compare_record.R")$cmr_moved; old <- list(meta = list(timestamp = "a"), says = "TOO HIGH", x = list(1, 2, 300)); same <- e$sr_compare("r", old, list(meta = list(timestamp = "b"), says = "TOO HIGH", x = list(1, 2, 300)), 0.001, mv); expect_identical(c(same$values, same$moved), c(4L, 0L)); expect_identical(e$sr_words(same), "all 4 values agree")
  other <- e$sr_compare("r", old, list(says = "UNCLEAR", x = list(1, 2.1, 300)), 0.001, mv); expect_identical(other$moved, 2L); expect_match(e$sr_words(other), "2 of 4 values moved by more than 0.1%; furthest: `says`, TOO HIGH → UNCLEAR", fixed = TRUE); expect_identical(e$sr_words(e$sr_compare("r", old, NULL, 0.001, mv)), "not made")
  prod <- list(says = "AS PUBLISHED", products = as.list(sprintf("%04d", 1:25)), tables = list(stage1 = list(columns = list(list(column = "sigma", values = 100L, within_0.1pct = 1, within_1pct = 1))), stage2 = list(columns = list(list(column = "gamma", values = 300L, within_0.1pct = 0.96, within_1pct = 1)))))
  o <- list(meta = list(git_rev = "abc1234", release = "v0.17.0", r = "R"), steps = list(list(what = "a", date = "2027-01-01", minutes = 5), list(what = "b", date = "2027-01-02", minutes = 60)), products = prod, records = list(same)); two <- o; two$records <- list(same, other); bad <- o; bad$products$says <- "DIFFERS"; expect_true(e$sr_agree(o)); expect_false(e$sr_agree(two)); expect_false(e$sr_agree(bad))
  expect_match(e$sr_products_words(prod), "as published: 25 products, 400 values in 2 columns of the four tables; 97.00% within 0.1%, all within 1%", fixed = TRUE)
  g <- .sr_rd("docs", "replication.md"); f <- e$sr_guide(g, o); expect_true(any(grepl("On BACI everything came out the same. From 2027-01-01 to 2027-01-02 these were made again", f, fixed = TRUE))); expect_true("| `second_run` | how far each record came out from the committed one |" %in% f); expect_identical(e$sr_guide(f, o), f); expect_identical(e$sr_guide(f), e$sr_guide(g)); expect_error(e$sr_guide(g[-1L * grep("end of the entry", g)]), "the marks of the second run's entry")
  expect_true(any(e$sr_md(o) == "| `r` | all 4 values agree |")); expect_match(paste(e$sr_md(o), collapse = "\n"), "**Everything came out as committed.**", fixed = TRUE); expect_match(paste(e$sr_md(two), collapse = "\n"), "**1 of them came out as committed; the table says what moved in the other.**", fixed = TRUE)
  h <- .sr_rd("docs", "results", "README.md"); j <- e$sr_guide(h, o, "docs/results/README.md"); expect_true("| [`second_run`](second_run.md) | Do the records on BACI come out the same a second time? |" %in% j); expect_identical(e$sr_guide(j, NULL, "docs/results/README.md"), e$sr_guide(h, NULL, "docs/results/README.md"))
  # and what the guides say now is what the record gives, or that there is none
  rec <- file.path(.sr_root(), "results", "second_run.json"); now <- if (file.exists(rec)) jsonlite::fromJSON(rec, simplifyVector = FALSE); for (f in names(e$SR_GUIDES)) expect_identical(.sr_rd(f), e$sr_guide(.sr_rd(f), now, f), info = f)
})

# --- 4. Soderbery's published estimates ----------------------------------------------------

test_that("soderbery2018_published.R: countries, estimates, ranks and the two sets side by side", {
  e <- .sr_env("analysis/soderbery2018_published.R"); cc <- e$s18_codes(data.table(country_code = c(842L, 276L, 280L, 156L, 999L), country_name = "x", country_iso2 = "y", country_iso3 = c("USA", "DEU", "DEU", "CHN", "N/A"))); expect_identical(nrow(cc), 4L); expect_error(e$s18_codes(data.table(code = 1L, name = "x")), "ISO's three letters")
  x <- data.table(iiso = c("USA", "USA", "USA", "ROM"), eiso = c("DEU", "CHN", "CHN", "USA"), hs4 = c(101L, 101L, 8703L, 101L), niiso = 1L, neiso = 1L, omega = c(0.5, NA, 2e6, 1), omega_se = 1, sigma = c(3, NA, 4, 5), sigma_se = 1); h <- e$s18_table(x, cc)
  expect_identical(h$counts$rows, 4L); expect_identical(h$counts$estimated, 3L); expect_identical(h$counts$countries_not_in_baci, "ROM"); expect_identical(h$counts$placed, 2L); expect_setequal(h$table$exporter, c("276", "280", "156")); expect_identical(sort(unique(h$table$good)), c("0101", "8703")); expect_error(e$s18_table(x[, omega := NULL], cc), "has no column omega")
  r <- e$s18_rank("x", 1:50, c(2:50, 1)); expect_equal(r$rho, cor(1:50, c(2:50, 1), method = "spearman")); expect_true(r$lo < r$rho && r$rho < r$hi); expect_identical(e$s18_rank("x", c(1, NA, 3, 4, 5), 1:5)$n, 4L)
  set.seed(1); his <- CJ(importer = as.character(c(842, 276, 156, 392, 251)), exporter = as.character(c(4, 8, 12, 24, 28)), good = sprintf("%04d", 101:112)); his[, `:=`(gamma = exp(rnorm(.N)), sigma = 2 + as.integer(good) %% 5L + as.integer(importer) / 1000)]
  main <- unique(his[, .(good, substitution_elasticity = 3 + as.integer(good) %% 5L)]); sup <- copy(his)[, `:=`(importer = as.integer(importer), exporter = as.integer(exporter), good = as.integer(good), gamma = gamma^2, tier = 1L, sigma = NULL)]; first <- unique(his[, .(importer = as.integer(importer), good, sigma, convergence = 0L)])
  b <- e$s18_beside(his, main, sup, first); k <- setNames(b$ranks$rho, b$ranks$what); expect_equal(k[["\u03b3, by pair"]], 1); expect_equal(k[["\u03c3, by market: his and Stage 1's"]], 1); expect_equal(k[["\u03c3, by product"]], 1); expect_equal(b$levels$sigma$here$q50, median(main$substitution_elasticity))
  o <- list(meta = list(git_rev = "abc", date = "2027-01-01"), file = c(list(sha256 = strrep("a", 64L)), h$counts), beside = b); L <- e$s18_md(o, c("# title", "", "## Supply", "", "text")); expect_true("### Supply" %in% L && !any(L == "# title")); expect_false(any(grepl("NA|NULL", L)))
  o$check <- list(supply = list(pairs = list(list(sample = "all", years = "all", lag = 3L, response = 0.01, lo = 0, hi = 0.02, implied = 0.5), list(sample = "all", years = "early", lag = 3L, response = 0.02, lo = 0.01, hi = 0.03, implied = 0.44)))); expect_true(any(grepl("1995 to 2009, prices rise by 0.020% [0.010, 0.030] with 1% more sales by value over three years; his curves imply 0.440%", e$s18_md(o, "x"), fixed = TRUE)))
  L <- e$s18_md(o, c("# title", "", "## Supply", "", "## Sigma", "")); expect_identical(order(c(match("### Supply", L), grep("^In the years nearest", L), match("### Sigma", L), match("## 2. Beside this dataset", L))), 1:4)
  expect_match(paste(.sr_rd("docs", "measurement_log.md"), collapse = " "), "Supply, over three years: TOO STEEP if the 95% interval of the measured price response +lies below what the table implies"); expect_length(.sr_git("ls-files", "--", "*Elasticities_Soderbery2018.csv"), 0L)          # his file stays his
})

# --- 5. the use of AI -------------------------------------------------------------------------

test_that("docs/ai_use.md is found from README, card and paper guide, and what it counts is so", {
  a <- .sr_rd("docs", "ai_use.md"); t <- gsub("\\s+", " ", paste(gsub("^> ?", "", a), collapse = " ")); has <- function(x, f = t) expect_true(grepl(x, f, fixed = TRUE), info = x)
  has("(docs/ai_use.md)", paste(.sr_rd("README.md"), collapse = "\n")); has("blob/main/docs/ai_use.md)", paste(.sr_rd("docs", "hf_dataset_card.md"), collapse = "\n")); has("(../docs/ai_use.md)", paste(.sr_rd("paper", "README.md"), collapse = "\n"))
  # what most journals ask for: the tool, its maker and its version, what for, how it was checked, who answers, and that it is no author
  for (x in c("Claude", "Anthropic", "Claude Opus 5.5", "Claude Opus 5.6", "The model supplied no data and no results", "cannot be an author", "Declaration of generative AI and AI-assisted technologies in the manuscript preparation process", "On the submission form or in the cover letter", "answer[s] for")) has(x)
  n <- sum(vapply(list.files(file.path(.sr_root(), "tests", "testthat"), "^test-.*[.]R$", full.names = TRUE), function(f) sum(grepl("^\\s*test_that\\(", readLines(f, warn = FALSE))), 0L)); expect_gt(n, 600L); has("all of them, more than 600, on GitHub")
  if (identical(.sr_git("rev-parse", "--is-shallow-repository"), "false") && length(.sr_git("tag", "-l", "v0.17.1"))) { w <- .sr_git("log", "--format=%an", "v0.17.1"); m <- sum(grepl("fresh-eyes|fresh eyes|claude", w, ignore.case = TRUE)); has(sprintf("Of the %d commits up to v0.17.1, %d have an author name", length(w), m)) }
})

# --- 6. the two signs --------------------------------------------------------------------------

test_that("exchanging the two destinations leaves Eq. (11) as it is with the derived signs only", {
  # the terms of docs/methodology/eq11_sign_correction.md at one draw: sI, sV, pI, pV are the differenced shares and prices
  rhs <- function(v, g, s, sign) with(as.list(c(v, g, s)), { d <- sigI - 1; (gI / (1 + gI) * sI^2 + (gI * (sigI - 2) - 1) / (1 + gI) * sI * pI + gV / (1 + gV) * sV^2 + (1 - gV * (sigI - 2)) / (1 + gV) * sV * pI + sign * (gV * (sigV - 2) - 1) / (1 + gV) * sV * pV + sign * (1 - gI * (sigV - 2)) / (1 + gI) * sI * pV -
    (gV * (1 + gI) + gI * (1 + gV)) / ((1 + gI) * (1 + gV)) * sI * sV) / d + (sigI - sigV) / d * pV^2 + (sigV - sigI) / d * pV * pI })
  v <- c(sI = 0.7, sV = -0.4, pI = 0.3, pV = 1.1); g <- c(gI = 0.5, gV = 1.7); s <- c(sigI = 3, sigV = 3); swap <- function(sign) rhs(c(sI = v[["sV"]], sV = v[["sI"]], pI = v[["pV"]], pV = v[["pI"]]), c(gI = g[["gV"]], gV = g[["gI"]]), s, sign)
  expect_equal(rhs(v, g, s, 1), swap(1)); expect_gt(abs(rhs(v, g, s, -1) - swap(-1)), 0.1)
  # and with the derived signs it is the product of the two errors, whatever the sigmas: (sigma - 1) (Y - terms) = q e
  s <- c(sigI = 3, sigV = 4.5); q <- with(as.list(c(v, g)), pI - pV - gI / (1 + gI) * sI + gV / (1 + gV) * sV); er <- with(as.list(c(v, s)), sI - sV + (sigI - 1) * pI - (sigV - 1) * pV); Y <- (v[["pI"]] - v[["pV"]])^2
  expect_equal((s[["sigI"]] - 1) * (Y - rhs(v, g, s, 1)), q * er); expect_gt(abs((s[["sigI"]] - 1) * (Y - rhs(v, g, s, -1)) - q * er), 0.1)
})
