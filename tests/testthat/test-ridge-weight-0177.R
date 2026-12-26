# ============================================================================
# test-ridge-weight-0177.R
#
# (patch 0177) The ridge under a repaired sigma.
#   1. --stage2a-lambda: 0.05 by default, a number >= 0, and it reaches
#      Stage 2a in the first run of it and in the re-run at the updated sigma;
#   2. the ridge weighs more at a higher sigma (why the flag ranks products
#      worse at the published weights);
#   3. validation/known_truth_ridge_weight.R: the three rules, the better prior,
#      and that the committed record reads as its own numbers say;
#   4. the methodology note quotes the record.
# ============================================================================

.rw_root <- function() dirname(locate_source_dir())
.rw_run <- function(args) { out <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), args, stdout = TRUE, stderr = TRUE)); list(out = paste(out, collapse = "\n"), status = if (is.null(attr(out, "status"))) 0L else attr(out, "status")) }

test_that("--stage2a-lambda is 0.0085 unless given (0.05 through v0.15.0), and must be a number >= 0", {
  for (p in c("optparse", "data.table")) skip_if_not_installed(p); e <- new.env(); sys.source(file.path(.rw_root(), "R/parse_cli.R"), envir = e); td <- tempdir(); cli <- function(...) e$parse_cli(args = c("--data", td, "--out-dir", td, ...))
  expect_identical(cli()$stage2a_lambda, 0.0085); expect_identical(cli("--defaults-of", "v0.15.0")$stage2a_lambda, 0.05); expect_identical(cli("--stage2a-lambda", "0.015")$stage2a_lambda, 0.015); expect_identical(cli("--shrinkage-lambda", "0.03")$stage2a_lambda, 0.0085)
  expect_error(suppressWarnings(cli("--stage2a-lambda", "-1")), "stage2a-lambda must be a number >= 0"); expect_error(suppressWarnings(cli("--stage2a-lambda", "none")))
})

test_that("Stage 2a uses the weight it is given, and the default is every release's", {
  skip_if(nzchar(Sys.getenv("TE_SKIP_E2E")), "TE_SKIP_E2E is set"); for (p in c("data.table", "optparse", "Rcpp")) skip_if_not_installed(p)
  root <- .rw_root(); td <- normalizePath(tempfile("te_rw_"), winslash = "/", mustWork = FALSE); dir.create(td); on.exit(unlink(td, recursive = TRUE), add = TRUE)
  sb <- new.env(); sys.source(file.path(root, "validation/synthetic_baci.R"), envir = sb); baci <- file.path(td, "BACI_HS92_V202601")
  sb$make_synthetic_baci_dir(baci, n_goods = 3L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 124L, 410L, 528L, 724L), years = 1995:2014, seed = 20261015L)
  run <- function(d, ...) { r <- .rw_run(c(shQuote(file.path(root, "scripts/run_estimation.R")), "--data", shQuote(baci), "--out-dir", shQuote(file.path(td, d)), "--ncores", "1", "--defaults-of", "v0.15.0", ...)); expect_equal(r$status, 0L, info = r$out); r$out }
  dir.create(file.path(td, "a")); run("a", "--stage", "1"); P <- "baci_hs92_v202601_elast_country_hs4"; Q <- "baci_hs92_v202601_elast_regional_hs4"
  for (d in c("b", "c")) { dir.create(file.path(td, d)); file.copy(file.path(td, "a", paste0(P, c("_raw_cache.rds", "_feenstra_sigma.rds"))), file.path(td, d)) }
  short <- c("--stage2-gamma-v-passes", "1", "--stage2-gamma-v-refresh", "0", "--stage2-moment-window", "3", "--shrinkage-lambda", "0.03")
  expect_match(run("a", short), "Shrinkage lambda: 0.03 (Stage 2a: 0.05)\n", fixed = TRUE); run("b", short, "--stage2a-lambda", "0.05"); expect_match(run("c", short, "--stage2a-lambda", "0.015"), "Shrinkage lambda: 0.03 (Stage 2a: 0.015)", fixed = TRUE)
  rd <- function(d, s) data.table::as.data.table(readRDS(file.path(td, d, paste0(Q, s)))); wt <- function(d, s) { t <- rd(d, s); stats::median(t$gamma_shrink_wt[t$tier < 3], na.rm = TRUE) }
  for (s in c("_fixed_sigma.rds", "_fixed_sigma_sigmaupd1.rds")) {                                              # Stage 2a, and its re-run at the updated sigma
    expect_identical(rd("a", s)$gamma, rd("b", s)$gamma, info = s); expect_gt(mean(abs(log(rd("c", s)$gamma / rd("a", s)$gamma)) > 1e-4), 0.5); expect_lt(wt("c", s), wt("a", s))
  }
  # the same lambda weighs more at a higher sigma: ln gamma moves the residual by gamma / (1 + gamma)^2 times ds^2 / (sigma - 1) + ds dp
  g <- function(s) data.table::as.data.table(readRDS(file.path(td, "a", paste0(P, s))))[tier < 3 & convergence == 0 & gamma_shrink_wt > 0.01 & gamma_shrink_wt < 0.9999, .(importer, exporter, good, s = log(sigma - 1), w = stats::qlogis(gamma_shrink_wt))]
  m <- merge(g("_fixed_sigma_pass1.rds"), g("_fixed_sigma.rds"), by = c("importer", "exporter", "good")); expect_gt(nrow(m), 100L); expect_gt(stats::coef(stats::lm(I(w.y - w.x) ~ I(s.y - s.x), m))[[2]], 0.8)
})

test_that("known_truth_ridge_weight.R: the three rules, and the better prior", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); h <- new.env(); sys.source(file.path(.rw_root(), "validation/known_truth_ridge_weight.R"), envir = h)
  b <- function(n = 3L, sig = 0.22, tar = 0.55, lev = 0.1, gr = 0.55, pr = 0.75) data.table::data.table(error = "BACI's kind", read = FALSE, sigma_error_flag = 0.22, sigma_error_ridge = sig, product_level_published = 0.45, product_level_ridge = lev, tariff_error_published = 0.6, tariff_error_ridge = tar, gamma_r_published = 0.55, gamma_r_ridge = gr, product_r_published = 0.7, product_r_ridge = pr)[rep(1L, n)]
  rd <- function(...) h$krw_rule1(b(...))$reading; expect_identical(rd(), "PASSES"); expect_identical(rd(n = 2L), "NOT READ"); expect_identical(rd(sig = 0.28), "FAILS"); expect_identical(rd(lev = 0.3), "FAILS"); expect_identical(rd(lev = -0.5), "FAILS"); expect_identical(rd(tar = 0.6), "FAILS")
  expect_identical(rd(gr = 0.51), "FAILS"); expect_identical(rd(gr = 0.53), "PASSES"); expect_identical(rd(pr = 0.66), "FAILS"); expect_identical(h$krw_rule1(rbind(b(2L), b(1L, tar = 0.61)))$reading, "FAILS")
  o <- function(n = 10L, sig = 0.2, tar = 0.7, fl = 0.7) data.table::data.table(error = "normal, 0.1 x scale 1", read = TRUE, sigma_error_published = 0.4, sigma_error_ridge = sig, tariff_error_published = 0.8, tariff_error_ridge = tar, tariff_error_flag = fl)[rep(1L, n)]
  r2 <- function(w) h$krw_rule2(w)$reading; expect_identical(r2(o()), "CONFIRMED"); expect_identical(r2(o(9L)), "NOT READ"); expect_identical(r2(rbind(o(9L), o(1L, sig = 0.5))), "CONFIRMED"); expect_identical(r2(rbind(o(8L), o(2L, sig = 0.5))), "NOT CONFIRMED")
  expect_identical(r2(o(tar = 0.76)), "NOT CONFIRMED"); expect_identical(r2(rbind(o(9L), o(1L, tar = 0.95))), "NOT CONFIRMED"); expect_identical(r2(o(fl = 0.6)), "NOT CONFIRMED")
  g <- function(gr, pr) data.table::CJ(seed = 1:2, arm = c("published", "flag", "ridge"))[, `:=`(gamma_r = c(flag = 0.7, published = 0.6, ridge = gr)[arm], product_r = c(flag = 0.8, published = 0.8, ridge = pr)[arm])][]
  expect_identical(h$krw_rule3(g(0.68, 0.78))$reading, "ROBUST"); expect_equal(h$krw_rule3(g(0.68, 0.78))$gamma_published, 0.08); expect_identical(h$krw_rule3(g(0.66, 0.8))$reading, "NOT ROBUST"); expect_identical(h$krw_rule3(g(0.7, 0.76))$reading, "NOT ROBUST"); expect_identical(h$krw_rule3(data.table::data.table())$reading, "NOT READ")
  n <- data.table::CJ(importer = as.character(1:10), good = c("0101", "8703"))[, x := 0][]; m <- h$krw_mix(n, data.table::copy(n)[, x := 1]); expect_identical(nrow(m), 20L); expect_equal(m[, stats::var(x), by = importer]$V1, rep(0, 10)); expect_equal(sum(m$x), 8)
})

test_that("the record reads as its own numbers say, and the methodology note and the queue quote it", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); root <- .rw_root(); h <- new.env(); sys.source(file.path(root, "validation/known_truth_ridge_weight.R"), envir = h); d <- jsonlite::fromJSON(file.path(root, "results/known_truth_ridge_weight.json"))
  w <- data.table::as.data.table(d$worlds); g <- data.table::as.data.table(d$better_prior); expect_identical(h$krw_rule1(w)$reading, d$rule1$reading); expect_identical(h$krw_rule2(w)$reading, d$rule2$reading); expect_identical(h$krw_rule3(g)$reading, d$rule3$reading)
  expect_identical(d$rule1$worlds, 3L); expect_identical(d$rule2$worlds, 10L); expect_identical(d$rule3$worlds, 3L); expect_false("NOT READ" %in% c(d$rule1$reading, d$rule2$reading, d$rule3$reading))
  rd <- function(f) paste(readLines(file.path(root, f), warn = FALSE, encoding = "UTF-8"), collapse = "\n"); s <- rd("docs/methodology/stage2_country.md"); s <- substring(s, regexpr("## The ridge at a repaired \u03c3", s, fixed = TRUE)); b <- w[error == "BACI's kind"]; f <- function(x, k = 2) formatC(mean(x), digits = k, format = "f")
  row <- function(lab, x) sprintf("| %s | %s |", lab, paste(vapply(x, f, ""), collapse = " | ")); arms <- c("published", "flag", "ridge"); m <- function(k) lapply(arms, function(a) b[[paste0(k, "_", a)]]); q <- function(k) lapply(arms, function(a) g[arm == a][[k]])
  expect_match(s, row("error of \u03c3 \u2212 1", m("sigma_error")), fixed = TRUE); expect_match(s, row("products' r of `opt_tariff` with the truth", m("product_r")), fixed = TRUE); expect_match(s, row("median ridge weight", m("ridge_weight")), fixed = TRUE)
  expect_match(s, row("error of cells' `opt_tariff`", q("tariff_error")), fixed = TRUE); expect_match(s, row("products' r of \u03b3 with the truth", q("gamma_r")), fixed = TRUE); expect_match(s, sprintf("**%s**", d$rule2$reading), fixed = TRUE); expect_match(s, sprintf("**%s**", d$rule3$reading), fixed = TRUE)
  u <- rd("docs/next_session_queue.md"); expect_match(u, sprintf("(sigma's error %s as published and %s with the flag and the weaker ridge", f(b$sigma_error_published), f(b$sigma_error_ridge)), fixed = TRUE); for (z in c("rule1", "rule2", "rule3")) expect_match(u, sprintf("**%s**", d[[z]]$reading), fixed = TRUE)
})
