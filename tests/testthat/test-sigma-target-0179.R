# ============================================================================
# test-sigma-target-0179.R
#
# (patch 0179) --stage2-sigma-target: one sigma per cell, one number, or one
# per product.
#   1. sigma_targets(): the level, the product's weight n / (n + K), products
#      without a solved cell, and the per-cell shrinkage of patch 0154;
#   2. the options: the default is every release's rule, and what is refused;
#   3. the runner: under 'level' and 'product' every row, its label and the
#      pass log follow; the release gate rebuilds them and catches a table that
#      does not follow;
#   4. scripts/apply_sigma_track.R takes the sigma run's target or another one;
#   5. analysis/sigma_product_census.R reports K;
#   6. validation/known_truth_sigma_target.R: the reading, and the record;
#   7. the methodology note and the queue quote the records.
# ============================================================================

.tg_root <- function() dirname(locate_source_dir())
.tg_env <- function(...) { h <- new.env(); for (f in c(...)) sys.source(file.path(.tg_root(), f), envir = h); h$.datatable.aware <- TRUE; h }
.tg_run <- function(args, wd) { old <- setwd(wd); on.exit(setwd(old), add = TRUE); out <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), args, stdout = TRUE, stderr = TRUE)); list(out = paste(out, collapse = "\n"), status = if (is.null(attr(out, "status"))) 0L else attr(out, "status")) }

test_that("sigma_targets(): the level, a product's own sigma by its number of solved cells, and the shrinkage per cell", {
  skip_if_not_installed("data.table"); e <- .tg_env("R/sigma_update.R"); y <- c(0.2, 0.6, 1.0, 1.4, 1.6, 0.9)
  p <- data.table::data.table(importer = 1:8, good = c("101", "101", "101", "102", "102", "103", "104", "101"), sigma = c(1 + exp(y), 50, 1), status = c(rep("ok", 6), "ceiling", "floor")); L <- stats::median(y); lev <- 1 + exp(L)
  a <- e$sigma_targets(p, "level"); expect_equal(a$level, lev); expect_equal(a$sigma, rep(lev, 8)); expect_true(all(a$by_good$weight == 0))
  b <- e$sigma_targets(p, "product", product_k = 2); g <- b$by_good; expect_identical(g$good, c("101", "102", "103")); expect_identical(g$n, c(3L, 2L, 1L)); expect_equal(g$weight, c(3, 2, 1) / c(5, 4, 3)); expect_equal(g$own, 1 + exp(c(0.6, 1.5, 0.9)))
  expect_equal(g$sigma, 1 + exp(L + g$weight * (c(0.6, 1.5, 0.9) - L))); expect_equal(b$sigma, c(rep(g$sigma[1], 3), rep(g$sigma[2], 2), g$sigma[3], lev, g$sigma[1]))   # the unsolved cell of 101 takes its product's, 104 has none solved: the level
  expect_equal(e$sigma_targets(p, "product", product_k = 0)$by_good$sigma, g$own); expect_equal(e$sigma_targets(p, "product", product_k = 1e9)$sigma, rep(lev, 8), tolerance = 1e-6)
  v <- e$sigma_target_of(c("102", "104", "999"), b); expect_equal(v$sigma, c(g$sigma[2], lev, lev)); expect_identical(v$sigma_source, c("updated_product", "updated_level", "updated_level")); expect_true(all(e$sigma_target_of("101", a)$sigma_source == "updated_level"))
  z <- e$sigma_targets(p, "cell", shrink_b = 0.146); expect_equal(z$b_full, 0.292 / 1.146); expect_equal(z$sigma, c(1 + exp(L + z$b_full * (y - L)), lev, lev))
  expect_error(e$sigma_targets(p, "product"), "needs product_k"); expect_error(e$sigma_targets(p, "cell"), "needs shrink_b"); expect_error(e$sigma_targets(p, "importer"), "target must be"); expect_error(e$sigma_targets(p[status != "ok"], "level"), "no cell with a solved sigma")
  expect_false(.tg_env("R/utils_general.R")$sigma_is_cell_specific("updated_product"))
})

test_that("the options: absent is every release's rule, and what does not go together is refused", {
  for (p in c("optparse", "data.table")) skip_if_not_installed(p); e <- .tg_env("R/parse_cli.R"); td <- tempdir(); cli <- function(...) e$parse_cli(args = c("--data", td, "--out-dir", td, ...))
  o <- cli("--defaults-of", "v0.15.0"); expect_identical(o$stage2_sigma_target, "cell"); expect_null(o$stage2_sigma_product_k); o <- cli("--stage2-sigma-target", "product", "--stage2-sigma-product-k", "9"); expect_identical(o$stage2_sigma_target, "product"); expect_equal(o$stage2_sigma_product_k, 9)
  expect_identical(cli("--stage2-sigma-target", "level")$stage2_sigma_target, "level"); expect_error(cli("--stage2-sigma-target", "importer"), "must be 'cell', 'level' or 'product'"); expect_equal(cli("--stage2-sigma-target", "product")$stage2_sigma_product_k, 5.3)   # patch 0182: the default where it is read
  expect_error(cli("--stage2-sigma-target", "product", "--stage2-sigma-product-k", "-1"), "needs --stage2-sigma-product-k"); expect_error(cli("--stage2-sigma-target", "cell", "--stage2-sigma-product-k", "9"), "is read with --stage2-sigma-target product or --stage2-sigma-publish product only"); expect_error(cli("--stage2-sigma-target", "level", "--stage2-sigma-update", "off"), "need --stage2-sigma-update import")
  s <- paste(readLines(file.path(.tg_root(), "R/estimate_parallel.R"), warn = FALSE), collapse = "\n"); expect_match(s, "\"stage2_sigma_target\", \"stage2_sigma_product_k\"", fixed = TRUE)   # a checkpoint of another target is not resumed
})

test_that("a run under each target: rows, labels, pass log, gate and the sigma track", {
  skip_if(nzchar(Sys.getenv("TE_SKIP_E2E")), "TE_SKIP_E2E is set"); for (p in c("data.table", "optparse", "Rcpp")) skip_if_not_installed(p)
  root <- .tg_root(); td <- normalizePath(tempfile("te_tg_"), winslash = "/", mustWork = FALSE); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE); e <- .tg_env("R/sigma_update.R"); sb <- .tg_env("validation/synthetic_baci.R"); baci <- file.path(td, "BACI_HS92_V202601")
  sb$make_synthetic_baci_dir(baci, n_goods = 3L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 124L, 410L, 528L, 724L), years = 1995:2014, seed = 20261015L, sigma_good_sd = 0.4)
  P <- "baci_hs92_v202601_elast_country_hs4"; f <- function(d, s) file.path(td, d, paste0(P, s)); tab <- function(d) data.table::as.data.table(readRDS(f(d, "_fixed_sigma.rds"))); q <- function(...) shQuote(file.path(...))
  run <- function(d, ...) { dir.create(file.path(td, d), showWarnings = FALSE); r <- .tg_run(c(q(root, "scripts/run_estimation.R"), "--data", shQuote(baci), "--out-dir", q(td, d), "--ncores", "1", "--defaults-of", "v0.15.0", "--stage2-gamma-v-passes", "1", "--stage2-gamma-v-refresh", "0", ...), td); expect_equal(r$status, 0L, info = r$out); r }
  run("def"); up <- c("--stage2b-resume-from", shQuote(f("def", "_fixed_sigma_pass1.rds"))); s1 <- function(d) { dir.create(file.path(td, d), showWarnings = FALSE); file.copy(c(f("def", "_raw_cache.rds"), f("def", "_feenstra_sigma.rds")), file.path(td, d)) }
  prof <- data.table::fread(f("def", "_sigma_update_pass1.csv"), colClasses = list(character = c("importer", "good"))); lv <- e$sigma_targets(prof, "level"); pr <- e$sigma_targets(prof, "product", product_k = 4)
  s1("lev"); run("lev", "--stage2-sigma-target", "level", up); x <- tab("lev"); expect_equal(unique(x$sigma), lv$level, tolerance = 1e-10); expect_identical(unique(x$sigma_source), "updated_level")
  s1("prod"); r <- run("prod", "--stage2-sigma-target", "product", "--stage2-sigma-product-k", "4", up); x <- tab("prod"); expect_match(r$out, "target: one sigma per good", fixed = TRUE); expect_match(r$out, "updated_product", fixed = TRUE); expect_identical(unique(x$sigma_source), "updated_product")
  g <- unique(x[, .(good = as.character(good), sigma)]); expect_identical(nrow(g), 3L); expect_equal(g[order(good)]$sigma, pr$by_good[order(good)]$sigma, tolerance = 1e-10); expect_gt(stats::sd(g$sigma), 0.01); expect_true(all(is.na(x$sigma_se))); expect_true(all(x$sigma_robust %in% FALSE)); expect_true(any(is.finite(x$sigma_stage1)))
  expect_equal(unique(x[, .(importer, good, sigma_update)])[order(importer, good)]$sigma_update, unique(tab("def")[, .(importer, good, sigma_update)])[order(importer, good)]$sigma_update)   # what the update solved stays in the table
  ul <- data.table::fread(f("prod", "_sigma_update_passes.csv")); expect_identical(ul$sigma_target, "product"); expect_equal(ul$sigma_product_k, 4); expect_identical(ul$products_own, 3L); expect_equal(ul$level_sigma, lv$level, tolerance = 1e-12); expect_true(is.na(ul$shrink_b_full)); expect_true(file.exists(f("prod", "_sigma_by_product_pass1.csv")))
  # the gate
  gate <- function(d, new = f(d, "_fixed_sigma.rds"), ulog = f(d, "_sigma_update_passes.csv")) { md <- file.path(td, "gate.md"); z <- .tg_run(c(q(root, "analysis/gate_release.R"), "--old", shQuote(f("def", "_fixed_sigma.rds")), "--new", shQuote(new), "--stage1", shQuote(f(d, "_feenstra_sigma.rds")), "--max-row-change", "0.5", "--out", shQuote(md), "--label", "t",
    "--profile", shQuote(f(d, "_sigma_update_pass1.csv")), "--update-log", shQuote(ulog)), root); list(status = z$status, md = paste(readLines(md), collapse = "\n"), out = z$out) }
  for (d in c("def", "lev", "prod")) { z <- gate(d); expect_false(grepl("- H[456] ", z$md), info = z$md) }; expect_match(z$md, "one sigma per good, n / (n + 4) of its own (3 goods", fixed = TRUE)
  bad <- data.table::copy(x)[1L, sigma := sigma * 1.01]; o <- file.path(td, "bad.rds"); saveRDS(bad, o); z <- gate("prod", o); expect_equal(z$status, 1L); expect_match(z$md, "H4 1 rows carry a sigma the sigma update's rules do not imply (one sigma per good", fixed = TRUE)
  bad <- data.table::copy(x)[1L, sigma_source := "updated_level"]; saveRDS(bad, o); z <- gate("prod", o); expect_equal(z$status, 1L); expect_match(z$md, "- H6 ", fixed = TRUE)
  # sigma on its own track: the sigma run's target by default, another one on request
  s1("only"); run("only", "--stage2-sigma-target", "product", "--stage2-sigma-product-k", "4", "--stage2-sigma-only", up); track <- function(...) .tg_run(c(q(root, "scripts/apply_sigma_track.R"), "--table", q(td, "def"), "--out", q(td, "tr.rds"), ...), td)
  z <- track("--sigma", q(td, "only")); expect_equal(z$status, 0L, info = z$out); expect_match(z$out, "one sigma per product with weight n / (n + 4)", fixed = TRUE); y <- data.table::as.data.table(readRDS(file.path(td, "tr.rds"))); expect_identical(y$gamma, tab("def")$gamma); expect_identical(unique(y$sigma_source), "updated_product")
  expect_equal(unique(y[, .(good = as.character(good), sigma)])[order(good)]$sigma, g[order(good)]$sigma, tolerance = 1e-10); expect_identical(y$sigma_used_for_gamma, tab("def")$sigma)
  z <- track("--sigma", q(td, "def"), "--target", "level"); expect_equal(z$status, 0L, info = z$out); expect_equal(unique(readRDS(file.path(td, "tr.rds"))$sigma), lv$level, tolerance = 1e-10); z <- track("--sigma", q(td, "only"), "--shrink", "0.146"); expect_match(z$out, "--shrink is read with --target cell", fixed = TRUE)
  expect_match(track("--sigma", q(td, "def"), "--shrink", "0")$out, "pass --target level", fixed = TRUE); expect_match(track("--sigma", q(td, "def"), "--target", "product")$out, "needs --product-k", fixed = TRUE); expect_match(track("--sigma", q(td, "only"), "--target", "cell")$out, "pass --shrink B", fixed = TRUE)
  # one number in the run, one per product in its table (a release's way): the run's gammas, the products' sigma, and a record the gate rebuilds it from
  end <- file.path(td, "end.rds"); z <- .tg_run(c(q(root, "scripts/apply_sigma_track.R"), "--table", q(td, "lev"), "--sigma", q(td, "lev"), "--target", "product", "--product-k", "4", "--out", shQuote(end)), td); expect_equal(z$status, 0L, info = z$out); y <- data.table::as.data.table(readRDS(end)); lv_t <- tab("lev")
  expect_identical(y$gamma, lv_t$gamma); expect_identical(y$sigma_used_for_gamma, lv_t$sigma); expect_equal(unique(y[, .(good = as.character(good), sigma)])[order(good)]$sigma, g[order(good)]$sigma, tolerance = 1e-10); tl <- file.path(td, "end_sigma_track.csv"); lg <- data.table::fread(tl)
  expect_identical(lg$sigma_target, "product"); expect_equal(lg$sigma_product_k, 4); expect_identical(lg$moment_window, 1L); expect_true(lg$track); expect_identical(lg$gammas, basename(f("lev", "_fixed_sigma.rds"))); z <- gate("lev", end, tl); expect_false(grepl("- H[456] ", z$md), info = z$md)
  expect_match(gate("lev", end)$md, "- H4 ", fixed = TRUE)                                                                                                 # the run's own log says one number for every cell
})

test_that("the product census reports K, and leaves it out where nothing carries over", {
  skip_if_not_installed("data.table"); h <- .tg_env("analysis/sigma_product_census.R"); set.seed(7); G <- 600L; I <- 60L; p <- stats::rnorm(G, 0, 0.3); one <- function() data.table::CJ(importer = as.character(1:I), good = sprintf("%04d", 1:G))[, y := 1 + p[as.integer(good)] + stats::rnorm(.N, 0, 0.7)][]
  k <- h$spc_k(h$spc_products(one(), one(), 10L)); expect_equal(k$window, pi / 2 * 0.49 / 0.09, tolerance = 0.25); expect_equal(k$full, k$window / 2)                        # the sampling variance of a median over the products' variance
  m <- data.table::data.table(m_e = 1:6, m_l = 6:1, n_e = 20L, n_l = 20L); expect_true(is.na(h$spc_k(m)$full)); expect_true(is.na(h$spc_k(m[1:3])$full))
  d <- jsonlite::fromJSON(file.path(.tg_root(), "results/sigma_product_census.json")); expect_equal(h$spc_k(data.table::as.data.table(d$products))$full, 9.22, tolerance = 0.001)      # BACI, patch 0178's record
})

test_that("known_truth_sigma_target.R: the reading, and the record reads as its own numbers say", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); h <- .tg_env("validation/known_truth_sigma_target.R"); e <- .tg_env("R/sigma_update.R")
  s <- function(se = -0.1, r = 0.9, te = 0, gr = 0, pr = 0) data.table::CJ(seed = 1:3, arm = c("level", "product"))[, `:=`(sigma_error = 0.4 + ifelse(arm == "product", se, 0), sigma_product_r = ifelse(arm == "product", r, NA), tariff_error = 0.4 + ifelse(arm == "product", te, 0), gamma_r = 0.9 + ifelse(arm == "product", gr, 0), product_r = 0.9 + ifelse(arm == "product", pr, 0))][]
  fl <- function(d) data.table::data.table(seed = 4:6, level = 0.2, product = 0.2 + d); rd <- function(x, d = 0.01) h$ktt_reading(x, fl(d))$reading
  expect_identical(rd(s()), "SUPPORTED"); expect_identical(rd(s(se = 0.01)), "NOT SUPPORTED"); x <- s(); x[seed == 2L & arm == "product", sigma_error := 0.41]; expect_identical(rd(x), "NOT SUPPORTED"); expect_identical(rd(s(r = 0.75)), "NOT SUPPORTED")
  expect_identical(rd(s(te = 0.03)), "NOT SUPPORTED"); expect_identical(rd(s(gr = -0.04)), "NOT SUPPORTED"); expect_identical(rd(s(pr = -0.04)), "NOT SUPPORTED"); expect_identical(rd(s(), 0.04), "NOT SUPPORTED"); expect_identical(h$ktt_reading(s()[seed < 3L], fl(0))$reading, "NOT READ"); expect_identical(h$ktt_reading(s(), data.table::data.table())$reading, "NOT READ")
  set.seed(8); d <- data.table::CJ(importer = 1:30, good = 101:112); g <- stats::rnorm(12, 0, 0.4); d[, yt := 0.6 + g[good - 100L] + stats::rnorm(.N, 0, 0.1)]; truth <- list(sigma = d[, .(importer, good, sigma_true = 1 + exp(yt))]); p <- d[, .(importer = as.character(importer), good = as.character(good), sigma = 1 + exp(yt + stats::rnorm(.N, 0, 0.5)), status = "ok")]
  f <- h$ktt_flat(p, truth, e$sigma_targets); expect_identical(f$cells, 360L); expect_lt(f$product, 0.6 * f$level); tab <- p[, .(importer, exporter = "1", good, sigma = e$sigma_targets(p, "product", product_k = 9)$sigma)]; expect_gt(h$ktt_products(tab, truth)$sigma_product_r, 0.9); expect_true(is.na(h$ktt_products(data.table::copy(tab)[, sigma := 3], truth)$sigma_product_r))
  j <- jsonlite::fromJSON(file.path(.tg_root(), "results/known_truth_sigma_target.json")); r <- data.table::as.data.table(j$runs); expect_identical(data.table::uniqueN(r$seed), 3L); expect_setequal(unique(r$arm), c("published", "cell", "level", "product", "level_product", "track_level", "track_product")); expect_identical(h$ktt_reading(r, data.table::as.data.table(j$flat))$reading, j$rule$reading)
  a <- function(x) r[arm == x][order(seed)]; expect_equal(a("level_product")$gamma_r, a("level")$gamma_r); expect_equal(a("level_product")$sigma_error, a("product")$sigma_error, tolerance = 0.01); expect_true(all(a("level_product")$product_r > a("product")$product_r))   # the products' sigma at the end: gammas of one arm, sigma of the other
})

test_that("the methodology note and the queue quote the records", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); root <- .tg_root(); rd <- function(f) paste(readLines(file.path(root, f), warn = FALSE, encoding = "UTF-8"), collapse = "\n"); s <- rd("docs/methodology/stage2_country.md"); u <- rd("docs/next_session_queue.md")
  j <- jsonlite::fromJSON(file.path(root, "results/known_truth_sigma_target.json")); r <- data.table::as.data.table(j$runs); f <- function(x, k = 2) sub("-", "\u2212", formatC(mean(x), digits = k, format = "f")); arms <- c("published", "level", "product", "level_product", "track_product")
  for (z in list(c("error of \u03c3 \u2212 1, cells", "sigma_error"), c("error of cells' `opt_tariff`", "tariff_error"), c("products' r of \u03b3 with the truth", "gamma_r"), c("products' r of `opt_tariff` with the truth", "product_r"))) expect_match(s, sprintf("| %s | %s |", z[1], paste(vapply(arms, function(a) f(r[arm == a][[z[2]]]), ""), collapse = " | ")), fixed = TRUE)
  expect_match(s, sprintf("one \u03c3 per product throughout is **%s**", j$rule$reading), fixed = TRUE); expect_match(u, sprintf("one sigma per product is **%s** by the rule in the header of `validation/known_truth_sigma_target.R`", j$rule$reading), fixed = TRUE); expect_match(u, "--stage2-sigma-target level", fixed = TRUE)
  k <- .tg_env("analysis/sigma_product_census.R")$spc_k(data.table::as.data.table(jsonlite::fromJSON(file.path(root, "results/sigma_product_census.json"))$products)); expect_match(s, sprintf("it is %.0f for a window and %.1f for the full period", k$window, k$full), fixed = TRUE); expect_false(grepl("%(", s, fixed = TRUE)); expect_false(grepl("{'", s, fixed = TRUE))
})

test_that("release_preview.R sets both ways beside the published table, product by product", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); root <- .tg_root(); h <- .tg_env("analysis/release_preview.R"); td <- normalizePath(tempfile("te_rp_"), winslash = "/", mustWork = FALSE); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  t <- data.table::CJ(importer = as.character(1:4), good = c("803", "1002", "9018"), exporter = as.character(1:5)); t[, `:=`(sigma = 2.7, gamma = exp(as.integer(good) / 1e4 + as.integer(exporter) / 10), tier = ifelse(exporter == "5", 3L, 1L), convergence = ifelse(exporter == "5", -1L, 0L), opt_tariff = 0.5 + as.integer(good) / 1e4, avg_trade = ifelse(exporter == "5", 1, 9), trim_reason = NA_character_)]
  a <- data.table::copy(t)[, `:=`(sigma = c(`803` = 5, `1002` = 4, `9018` = 3)[good], gamma = gamma * 0.9, opt_tariff = opt_tariff * 0.8)]; b <- data.table::copy(t)[, sigma := a$sigma]; more <- rbind(t, data.table::copy(t)[good == "803"][, good := "2201"])   # the published table holds more products than the sample
  dir.create(file.path(td, "pub")); dir.create(file.path(td, "a")); f <- "baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds"; saveRDS(more, file.path(td, "pub", f)); saveRDS(a, file.path(td, "a", f)); saveRDS(b, file.path(td, "b.rds"))
  P <- h$rpv_products(more, c(803L, 1002L, 9018L)); A <- h$rpv_products(a); expect_identical(P$products$good, c(803L, 1002L, 9018L)); expect_equal(P$imputed_rows, 0.2); expect_equal(P$imputed_trade, 1 / 37); z <- h$rpv_against(P, A); expect_equal(z$gamma[["ratio"]], 0.9); expect_equal(z$opt_tariff[["ratio"]], 0.8); expect_equal(z$opt_tariff[["rank"]], 1); expect_equal(z$sigma[["n"]], 4)
  r <- .tg_run(c(shQuote(file.path(root, "analysis/release_preview.R")), "--published", shQuote(file.path(td, "pub")), "--a", shQuote(file.path(td, "a")), "--b", shQuote(file.path(td, "b.rds")), "--md", shQuote(file.path(td, "x.md"))), td); expect_equal(r$status, 0L, info = r$out)
  m <- readLines(file.path(td, "x.md")); expect_match(grep("^\\| 0803 ", m, value = TRUE), "| 0803 | bananas | 4 | 2.70 | 5.00 | 5.00 |", fixed = TRUE); expect_match(grep("^\\| 1002 ", m, value = TRUE), "| 1002 |  | 4 |", fixed = TRUE); expect_false(any(grepl("^\\| 2201 ", m))); expect_match(grep("^\\| \\(b\\) ", m, value = TRUE), "| 1.00 | 1.00 | 1.00 | 1.00 |", fixed = TRUE)
})
