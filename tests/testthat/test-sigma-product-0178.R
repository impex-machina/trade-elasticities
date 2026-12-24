# ============================================================================
# test-sigma-product-0178.R
#
# (patch 0178) Does sigma differ by product?
#   1. analysis/sigma_product_census.R finds product differences that are there,
#      does not find any where there are none, and says so from the command line;
#   2. validation/known_truth_sigma_by_product.R measures what the update invents,
#      and its record shows it for products of annual changes and not for annual x
#      three-year ones;
#   3. rule 4 of validation/known_truth_ridge_weight.R (the ridge at BACI's
#      balance), and the record reads as its own numbers say;
#   4. the methodology note and the queue quote the records.
# ============================================================================

.sp_root <- function() dirname(locate_source_dir())
.sp_env <- function(f) { h <- new.env(); sys.source(file.path(.sp_root(), f), envir = h); h }
# two periods of ln(sigma - 1): product, cell and noise parts
.sp_sim <- function(sdp, sdc, sde, seed, G = 25L, I = 80L) {
  set.seed(seed); d <- data.table::CJ(importer = as.character(100L + seq_len(I)), good = sprintf("%04d", 100L + seq_len(G))); p <- stats::rnorm(G, 0, sdp); d[, base := 1 + p[as.integer(factor(good))] + stats::rnorm(.N, 0, sdc)]
  one <- function(shift) d[stats::runif(.N) < 0.85, .(importer, good, y = base + shift + stats::rnorm(.N, 0, sde))]; list(e = one(0), l = one(0.15))
}

test_that("the census finds product differences in sigma that are there, and none that are not", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); h <- .sp_env("analysis/sigma_product_census.R"); boot <- .sp_env("R/utils_general.R")$paired_gain_cluster_boot
  a <- .sp_sim(0.3, 0, 0.7, 1L); x <- h$spc_census(a$e, a$l, 10L, boot, B = 300L); expect_identical(x$reading, "BY PRODUCT"); expect_gt(x$reproduce$spearman, 0.8); expect_gt(x$across_importers, 0.7); expect_gt(x$b, 0.7); expect_gt(x$gain_product$lo, 0); expect_lt(x$errors$products_product, 0.6 * x$errors$products_level); expect_lt(abs(x$w), 0.1)
  a <- .sp_sim(0, 0.25, 0.7, 2L); x <- h$spc_census(a$e, a$l, 10L, boot, B = 300L); expect_identical(x$reading, "ONE NUMBER"); expect_lt(abs(x$across_importers), 0.4); expect_gt(x$w, 0.03)                                # a value per cell alone does not make products differ
  a <- .sp_sim(0.3, 0.5, 0.4, 3L); x <- h$spc_census(a$e, a$l, 10L, boot, B = 300L); expect_identical(x$reading, "BY PRODUCT AND CELL"); expect_gt(x$gain_cell$lo, 0); expect_gt(x$w, 0.4)
  expect_identical(h$spc_census(a$e[good < "0104"], a$l[good < "0104"], 10L, boot, B = 50L)$reading, "NOT READ")
  m <- h$spc_products(a$e, a$l, 10L); expect_equal(m[good == "0101"]$m_e, stats::median(a$e[good == "0101"]$y) - stats::median(a$e$y))
})

test_that("a product is left out of the fit that predicts it", {
  skip_if_not_installed("data.table"); h <- .sp_env("analysis/sigma_product_census.R"); a <- .sp_sim(0.3, 0, 0.5, 4L, G = 8L, I = 40L); d <- h$spc_predict(a$e, a$l, 10L); expect_identical(data.table::uniqueN(d$good), 8L)
  b <- data.table::copy(a); b$l <- data.table::copy(a$l)[good == "0101", y := y + 5]; q <- h$spc_predict(b$e, b$l, 10L); one <- function(z, g) z[good == g & direction == "early->late"]$b[1]; expect_equal(one(d, "0101"), one(q, "0101")); expect_false(isTRUE(all.equal(one(d, "0102"), one(q, "0102"))))
})

test_that("the census runs from the command line on two runs' profiles", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); root <- .sp_root(); td <- normalizePath(tempfile("te_sp_"), winslash = "/", mustWork = FALSE); on.exit(unlink(td, recursive = TRUE), add = TRUE); a <- .sp_sim(0.3, 0, 0.7, 5L)
  for (k in c("e", "l")) { dir.create(file.path(td, k), recursive = TRUE); z <- data.table::copy(a[[k]])[, .(importer, good, sigma = 1 + exp(y), status = "ok")]; z <- rbind(z, data.table::data.table(importer = "900", good = "0101", sigma = 50, status = "ceiling")); data.table::fwrite(z, file.path(td, k, "baci_hs92_v202601_elast_country_hs4_sigma_update_pass1.csv")) }
  run <- function(...) { o <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), c(shQuote(file.path(root, "analysis/sigma_product_census.R")), ...), stdout = TRUE, stderr = TRUE)); list(out = paste(o, collapse = "\n"), status = if (is.null(attr(o, "status"))) 0L else attr(o, "status")) }
  r <- run("--early", shQuote(file.path(td, "e")), "--late", shQuote(file.path(td, "l")), "--json", shQuote(file.path(td, "x.json")), "--md", shQuote(file.path(td, "x.md"))); expect_equal(r$status, 0L, info = r$out); expect_match(r$out, "sigma by product: BY PRODUCT |", fixed = TRUE)
  j <- jsonlite::fromJSON(file.path(td, "x.json")); expect_identical(j$reading, "BY PRODUCT"); expect_equal(j$cells$early, nrow(a$e)); expect_match(paste(readLines(file.path(td, "x.md")), collapse = "\n"), "**Reading: BY PRODUCT.**", fixed = TRUE)
  expect_gt(run("--early", shQuote(td), "--late", shQuote(file.path(td, "l")))$status, 0L)
})

test_that("known_truth_sigma_by_product.R measures what the update invents, and the record shows it", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); root <- .sp_root(); h <- .sp_env("validation/known_truth_sigma_by_product.R"); set.seed(6); d <- data.table::CJ(importer = 1:40, good = 101:112); g <- stats::rnorm(12, 0, 0.7)
  truth <- list(sigma = d[, .(importer, good, sigma_true = 1 + exp(stats::rnorm(.N, 0.5, 0.2)))], gamma = data.table::CJ(importer = 1:40, exporter = 1:3, good = 101:112)[, gamma_true := exp(g[good - 100L])][])
  prof <- function(slope) truth$sigma[, .(importer, good, sigma = 1 + exp(log(sigma_true - 1) - slope * g[good - 100L] + stats::rnorm(.N, 0, 0.3)), status = "ok")]
  x <- h$ksp_products(prof(0.4), truth); expect_lt(x$r_gamma, -0.9); expect_gt(x$sd_error, 3 * x$sampling_se); y <- h$ksp_products(prof(0), truth); expect_lt(y$sd_error, 2 * y$sampling_se); expect_null(h$ksp_products(prof(0)[good < 104], truth))
  r <- data.table::as.data.table(jsonlite::fromJSON(file.path(root, "results/known_truth_sigma_by_product.json"))$runs)[error == "BACI's kind"]; expect_identical(nrow(r), 9L)
  expect_true(all(r[arm == "published", sd_error > 2 * sampling_se & r_gamma < -0.8])); expect_true(all(r[arm != "published", sd_error < sampling_se]))
})

test_that("the ridge at BACI's balance: rule 4, and the record", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); root <- .sp_root(); h <- .sp_env("validation/known_truth_ridge_weight.R")
  g <- function(gr, pr) data.table::CJ(seed = 1:3, arm = c("published", "flag", "ridge", "ridge70"))[, `:=`(gamma_r = ifelse(arm == "ridge70", gr, 0.9), product_r = ifelse(arm == "ridge70", pr, 0.9))][]
  expect_identical(h$krw_rule4(g(0.88, 0.875))$reading, "KEEPS THE RANKING"); expect_identical(h$krw_rule4(g(0.86, 0.9))$reading, "LOSES RANKING"); expect_identical(h$krw_rule4(g(0.9, 0.86))$reading, "LOSES RANKING"); expect_identical(h$krw_rule4(g(0.9, 0.9)[arm != "ridge70"])$reading, "NOT READ")
  d <- jsonlite::fromJSON(file.path(root, "results/known_truth_ridge_weight.json")); expect_identical(h$krw_rule4(data.table::as.data.table(d$better_prior))$reading, d$rule4$reading); expect_identical(d$rule4$worlds, 3L)
})

test_that("the methodology note and the queue quote the records", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); root <- .sp_root(); rd <- function(f) paste(readLines(file.path(root, f), warn = FALSE, encoding = "UTF-8"), collapse = "\n"); s <- rd("docs/methodology/stage2_country.md"); u <- rd("docs/next_session_queue.md")
  d <- jsonlite::fromJSON(file.path(root, "results/known_truth_ridge_weight.json")); g <- data.table::as.data.table(d$better_prior); f <- function(x, k = 2) formatC(mean(x), digits = k, format = "f")
  for (z in list(c("error of cells' `opt_tariff`", "tariff_error"), c("products' r of \u03b3 with the truth", "gamma_r"), c("median ridge weight", "ridge_weight"))) expect_match(s, sprintf("| %s | %s |", z[1], paste(vapply(c("published", "flag", "ridge70", "ridge"), function(a) f(g[arm == a][[z[2]]]), ""), collapse = " | ")), fixed = TRUE)
  expect_identical(d$rule4$reading, "LOSES RANKING"); expect_match(u, sprintf("(products' r less the published one's %s for gamma and %s for `opt_tariff`", sprintf("%+.3f", d$rule4$gamma_published), sprintf("%+.3f", d$rule4$tariff_published)), fixed = TRUE)
  r <- data.table::as.data.table(jsonlite::fromJSON(file.path(root, "results/known_truth_sigma_by_product.json"))$runs)[error == "BACI's kind"]; e <- r[arm == "published"]$sd_error; expect_match(s, sprintf("are off by %s\u2013%s in ln(\u03c3 \u2212 1)", f(min(e)), f(max(e))), fixed = TRUE)
  expect_match(u, "--shrinkage-lambda 0.017 --stage2a-lambda 0.0085", fixed = TRUE); expect_match(s, "--shrinkage-lambda 0.017 --stage2a-lambda 0.0085", fixed = TRUE)
})
