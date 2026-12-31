# ============================================================================
# test-paper-0206.R  (patch 0206)
#
# What a paper is written from is held to the code and the records:
#   1. paper/exhibits/ and paper/exhibits.md are what paper/exhibits.R makes of the
#      records, and docs/replication.md says how each record is made;
#   2. docs/methodology/estimator.md: its sections 3, 5, 6 and 8, followed word for
#      word from yearly values and quantities, give the objective, the solved sigma,
#      the standard error and the tariff of the code; its tables of settings are the
#      defaults, and no setting is missing from them;
#   3. the numbers in these texts are those of the records;
#   4. the files, sections and flags they name exist;
#   5. the two new scripts: the optimal tariffs at smaller gammas, and the check of
#      any table of elasticities on trade whose supply curves are known;
#   6. the bibliography, and the dataset card with its history in docs/releases.md.
# ============================================================================

.pa_root <- function() normalizePath(dirname(locate_source_dir()), winslash = "/")
.pa_rd <- function(...) sub("\r$", "", readLines(file.path(.pa_root(), ...), warn = FALSE, encoding = "UTF-8"))
.pa_flat <- function(...) gsub("\\s+", " ", paste(.pa_rd(...), collapse = " "))
.pa_env <- function(...) { e <- new.env(parent = globalenv()); for (f in c(...)) sys.source(file.path(.pa_root(), f), envir = e); e$.datatable.aware <- TRUE; e }
.pa_js <- function(name, ...) jsonlite::fromJSON(file.path(.pa_root(), "results", paste0(name, ".json")), ...)
.pa_has <- function(text, ...) for (x in c(...)) expect_true(grepl(x, text, fixed = TRUE), info = x)
.pa_code <- function(x) { m <- regmatches(x, gregexpr("`[^`]+`", x)); lapply(m, function(v) substr(v, 2L, nchar(v) - 1L)) }
.pa_n <- function(x, d = 2L) gsub("-", "\u2212", formatC(as.numeric(x), digits = d, format = "f"), fixed = TRUE)
.pa_lib <- function() { s <- tempfile(); sink(s); on.exit({ sink(); unlink(s) }, add = TRUE); suppressMessages(suppressWarnings(for (f in c("feen94_het_baci.R", "build_config.R", "parse_cli.R")) source(file.path(locate_source_dir(), f), local = FALSE))); invisible(TRUE) }
.pa_defaults <- function() { d <- tempfile("BACI_HS92_V202601_"); dir.create(d); o <- parse_cli(c("--data", d)); list(options = o, config = build_config(o)) }
.pa_texts <- c("docs/methodology/estimator.md", "docs/methodology/README.md", "docs/own_data.md", "paper/README.md")
# (patch 0208) The files of a folder that are in the repository or about to be. What Git ignores is somebody's own, such as the copy of a paper or what LaTeX leaves behind, and no concern of a test. Without Git, all that are there.
.pa_git <- function(...) { x <- if (nzchar(Sys.which("git"))) suppressWarnings(system2("git", c("-C", shQuote(.pa_root()), ...), stdout = TRUE, stderr = FALSE)); if (is.null(attr(x, "status"))) x }
.pa_files <- function(d) { x <- if (!is.null(.pa_git("rev-parse", "HEAD"))) .pa_git("ls-files", "--cached", "--others", "--exclude-standard", "--", shQuote(d)); if (is.null(x)) x <- file.path(d, list.files(file.path(.pa_root(), d))); sort(unique(basename(x[file.exists(file.path(.pa_root(), x))]))) }

# --- 1. the exhibits ---------------------------------------------------------------

test_that("the exhibits are those of the current records, and each source can be made again", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p)
  e <- .pa_env("paper/exhibits.R"); d <- tempfile("te_exhibits_"); out <- file.path(d, "exhibits"); dir.create(out, recursive = TRUE); on.exit(unlink(d, recursive = TRUE)); page <- file.path(d, "exhibits.md")
  ex <- e$px_make(.pa_root(), out, page, figures = FALSE, say = function(...) NULL); expect_identical(attr(ex, "missing"), character(0))
  id <- vapply(ex, e$px_name, ""); fig <- startsWith(id, "figure"); expect_identical(sum(fig), 4L); expect_identical(sum(!fig), 17L)
  expect_setequal(.pa_files("paper/exhibits"), c("all.tex", paste0(rep(id[!fig], each = 2L), c(".csv", ".tex")), paste0(rep(id[fig], each = 4L), c(".csv", ".pdf", ".png", ".tex"))))
  for (f in list.files(out)) expect_identical(.pa_rd("paper", "exhibits", f), readLines(file.path(out, f), encoding = "UTF-8"), info = f)
  expect_identical(.pa_rd("paper", "exhibits.md"), readLines(page, encoding = "UTF-8"))
  for (x in ex[fig]) expect_identical(.pa_rd("paper", "exhibits", paste0(e$px_name(x), ".csv")), e$px_csv(x$data), info = e$px_name(x))          # what is drawn; a drawing itself differs from system to system
  from <- unique(unlist(lapply(ex, `[[`, "from"))); expect_identical(from[!file.exists(file.path(.pa_root(), from))], character(0)); expect_gt(length(from), 18L)
  guide <- .pa_flat("docs", "replication.md"); man <- utils::read.csv(file.path(.pa_root(), "data", "manifest.csv"), stringsAsFactors = FALSE)
  for (f in from) expect_true(grepl(paste0("`", sub("[.][a-z]+$", "", basename(f)), "`"), guide, fixed = TRUE) || basename(f) %in% basename(man$local_path) || grepl(paste0("`", f, "`"), guide, fixed = TRUE), info = f)
  # what the notes and the guide call Table 2 or Figure 3 is there, and every exhibit is used in the guide
  names_in <- function(x) { m <- regmatches(x, gregexpr("(Tables?|Figures?) A?[0-9]+((, | and )A?[0-9]+(?![0-9.%]))*", x, perl = TRUE)); unique(unlist(lapply(unlist(m), function(s) paste0(tolower(sub("s? .*$", "", s)), regmatches(s, gregexpr("A?[0-9]+", s))[[1L]])))) }
  expect_identical(setdiff(names_in(unlist(lapply(ex, `[[`, "notes"))), id), character(0))
  used <- names_in(.pa_flat("paper", "README.md")); expect_identical(setdiff(used, id), character(0)); expect_identical(setdiff(id, c(used, "table3")), character(0))
  # patch 0210: no number of the tables is typed, and what was drawn is near the median gamma that the simulated panels are drawn around
  r4 <- as.data.table(.pa_js("known_truth_release")$runs)[arm == "release" & error == "baci"]; expect_identical(unname(ex[[which(id == "table4")]]$body[2L, 2L]), e$px_num(mean(r4$gamma_true))); expect_lt(abs(log(mean(r4$gamma_true) / formals(.pa_env("validation/synthetic_baci.R")$make_synthetic_baci_dir)$gamma_level)), 0.35)
})

# --- 2. the estimator --------------------------------------------------------------

# Sections 3 and 5 for one market, written from the text and not from the code. y: year, i (importer), j (exporter), v, q of one product.
.pa_market <- function(y, I, sigma, gV) {
  y <- y[v > 0 & q > 0][, .(year, i, j, x = v, p = log(v / q))][, s := log(x / sum(x)), by = .(year, i)]                                        # 3, point 1; the share of the market
  ch <- merge(y, y[, .(year = year + 1L, i, j, x1 = x, p1 = p, s1 = s)], by = c("year", "i", "j"))[, .(year, i, j, x, x1, dp = p - p1, ds = s - s1, dx = log(x / x1))][abs(dp) < 2]          # points 2 and 3
  w <- ch[, .(year, i, j, P = dp, S = ds, X = dx)]; for (h in c(-1L, 1L)) w <- merge(w, ch[, .(year = year + h, i, j, dp, ds, dx)], by = c("year", "i", "j"))[, .(year, i, j, P = P + dp, S = S + ds, X = X + dx)]          # the three-year change
  u <- merge(merge(ch, w, by = c("year", "i", "j")), y[, .(T = .N), by = .(i, j)], by = c("i", "j")); u[, W := T^1.5 * (1 / x + 1 / x1)^(-1 / 2)]                              # Broda and Weinstein's weights
  k <- ch[i == I, .(n = .N, x = sum(x)), by = j][order(-n, -x)]$j[1L]                                                                            # point 5: the reference
  pr <- function(a, b, A, B) (a * B + A * b) / 2; E <- function(z, W) sum(W * z) / sum(W); f <- function(g) g / (1 + g)
  m <- merge(u[i == I & j != k], u[i == I & j == k, .(year, pk = dp, sk = ds, PK = P, SK = S)], by = "year"); m[, `:=`(a = ds - sk, A = S - SK, b = dp - pk, B = P - PK)]
  far <- ch[, .(d = uniqueN(i) - 1L), by = j]; n <- merge(m[, .(n = .N, x = sum(x)), by = j], far, by = "j")[n >= 3L]; if (!nrow(n)) return(NULL); n[, w := x * pmin(n, 10) / 10][, w := w * .N / sum(w)]
  import <- function(e, g) { z <- m[j == e]; r <- (g[[e]] - g[[k]]) / g[[k]]; sh <- function(p, s, q) (1 + g[[e]]) * p - g[[e]] * s - r * q; E(pr(z$a + (sigma - 1) * z$b, sh(z$b, z$a, z$pk), z$A + (sigma - 1) * z$B, sh(z$B, z$A, z$PK)), z$W) / ((sigma - 1) * (1 + g[[e]])) }
  other <- function(e) ch[j == e & i != I, .(x = sum(x)), by = i][order(-x)]$i[1L]                                                               # V, the largest of the other markets
  both <- function(e) merge(u[i == I & j == e], u[i == other(e) & j == e, .(year, pv = dp, xv = dx, PV = P, XV = X)], by = "year")
  export <- function(e, g) { z <- both(e); gI <- f(g[[e]]); gv <- f(gV(other(e), e)); q <- function(p, x, p2, x2) (p - gI * x) - (p2 - gv * x2); d <- function(p, x, p2, x2) (x + (sigma - 1) * p) - (x2 + (sigma - 1) * p2)
    E(pr(q(z$dp, z$dx, z$pv, z$xv), d(z$dp, z$dx, z$pv, z$xv), q(z$P, z$X, z$PV, z$XV), d(z$P, z$X, z$PV, z$XV)), z$W) / (sigma - 1) }
  one <- c(if (far[j == k]$d >= 1L) k, n[d >= 2L]$j); one <- one[vapply(one, function(e) nrow(both(e)) >= 1L, NA)]; wm <- ifelse(one == k, max(n$w), n$w[match(one, n$j)])
  list(k = k, j = n$j, w = n$w, wm = wm, m = m, E = E, pr = pr,
       r = function(g) { r <- vapply(n$j, import, 0, g = g); c(if (length(one) >= 2L) r - sum(n$w * r) / sum(n$w) else r, vapply(one, export, 0, g = g)) })
}
# What the code makes of the same market with the defaults: its moments, and its objective at any gammas.
.pa_setup <- function(seed = 20261230L) {
  .pa_lib(); set.seed(seed); n <- c("4", "8", "12", "31", "36", "40", "51", "56"); y <- data.table::CJ(year = 1995:2012, i = n, j = n)[i != j][stats::runif(.N) < 0.82]          # with gaps
  y[, v := exp(stats::rnorm(.N, 5, 0.5) + 0.8 * match(j, n) %% 4 + 0.6 * match(i, n) %% 3)][, q := v / exp(0.3 * match(j, n) + stats::rnorm(.N, 0, 0.45))][stats::runif(.N) < 0.02, q := q * 9]          # and jumps
  cfg <- .pa_defaults()$config; cfg$use_regions <- FALSE; utils::capture.output(dt <- suppressMessages(prepare_data(cfg, raw_cache = y[, .(year, good = "0101", importer = i, exporter = j, cusval = v, quantity = q)])$dt))
  s <- 2.9; cfg$sigma_lookup <- data.table::data.table(importer = n, good = "0101", sigma = s); cfg$sigma_V_lookup <- data.table::copy(cfg$sigma_lookup); cfg$sigma_fallback <- cfg$sigma_V_default <- s; cfg$shrinkage_priors <- data.table::data.table(good = "0101", ln_gamma_prior = log(0.55))
  g <- data.table::CJ(importer = n, exporter = n)[importer != exporter][, `:=`(good = "0101", gamma = exp(stats::rnorm(.N, -0.5, 0.6)))]; data.table::setkeyv(g, c("importer", "exporter")); cfg$gamma_V_exporter_lookup <- g
  list(y = y, countries = n, sigma = s, gbar = 0.55, lambda = cfg$shrinkage_lambda, gV = function(V, e) g[list(V, e)]$gamma, moments = function(I) estimate_importer_product_fixed_sigma(dt, I, dt, cfg, return_moments = TRUE))
}

test_that("estimator.md, followed to the letter, gives the code's objective, solved sigma and standard errors", {
  for (p in c("data.table", "Rcpp", "optparse")) skip_if_not_installed(p); suppressPackageStartupMessages(library(data.table)); assert_cpp_files_present(locate_cpp_dir())
  z <- .pa_setup(); solved <- 0L; errors <- 0L; tiers <- 0L; set.seed(5)
  for (I in z$countries) {
    doc <- .pa_market(z$y, I, z$sigma, z$gV); m <- z$moments(I); key <- c(m$ref_exporter, m$exporter_order); expect_identical(doc$k, m$ref_exporter); expect_setequal(doc$j, m$exporter_order); expect_length(doc$wm, m$exp_mom$M); tiers <- tiers + length(doc$j)
    g <- stats::setNames(exp(stats::rnorm(length(z$countries), -0.4, 0.7)), z$countries); W <- c(doc$w, doc$wm)
    mine <- sum(W * doc$r(g)^2) + z$lambda * sum((log(g[c(doc$k, doc$j)]) - log(z$gbar))^2)                                                       # "What is minimized"
    code <- het_obj_fixed_sigma(unname(g[key]), m$sigma, m$imp_Y, m$imp_X, m$exp_mom$exp_Y, m$exp_mom$exp_X, m$exp_mom$jmap, m$exp_mom$sig_V, m$exp_mom$gam_V, m$wt_imp, m$exp_mom$wt_exp, m$ln_gamma_prior, z$lambda, m$paper_exact_eq11, m$ridge_all_coords, m$prior_form, m$import_constant, m$prior_eps)
    expect_equal(mine, code, tolerance = 1e-10, info = I)
    # section 6: sigma at given gammas
    yz <- vapply(doc$j, function(e) { x <- doc$m[j == e]; f <- g[[e]] / (1 + g[[e]]); cj <- (g[[e]] - g[[doc$k]]) / (g[[doc$k]] * (1 + g[[e]])); E <- function(a, b, A, B) doc$E(doc$pr(a, b, A, B), x$W); ab <- E(x$a, x$b, x$A, x$B)
      c(E(x$b, x$b, x$B, x$B) - f * ab - cj * E(x$b, x$pk, x$B, x$PK), f * E(x$a, x$a, x$A, x$A) - ab + cj * E(x$a, x$pk, x$A, x$PK)) }, c(0, 0))
    s <- 1 + sum(doc$w * yz[2L, ]^2) / sum(doc$w * yz[1L, ] * yz[2L, ]); p <- sigma_profile_import(m, unname(g[key]), method = "closed"); if (identical(p$status, "ok")) { solved <- solved + 1L; expect_equal(s, p$sigma, tolerance = 1e-9, info = I) } else expect_true(s < 1.02 || s > 50, info = I)
    # section 8: the standard error of gamma at these gammas
    q <- c(doc$k, doc$j); J <- vapply(q, function(e) { h <- 1e-5 * g[[e]]; up <- dn <- g; up[[e]] <- g[[e]] + h; dn[[e]] <- g[[e]] - h; (doc$r(up) - doc$r(dn)) / (2 * h) }, numeric(length(W))); H <- crossprod(J, W * J); A <- solve(H + z$lambda * diag(1 / g[q]^2)); df <- length(W) - length(q) - 1L
    if (df >= 1L) { errors <- errors + 1L; se <- sqrt(diag(sum(W * doc$r(g)^2) / df * A %*% H %*% A)); own <- compute_penalized_gn_se(unname(g[key]), m$sigma, m$imp_Y, m$imp_X, m$exp_mom$exp_Y, m$exp_mom$exp_X, m$exp_mom$jmap, m$exp_mom$sig_V, m$exp_mom$gam_V, m$wt_imp, m$exp_mom$wt_exp, z$lambda, ln_gamma_prior = m$ln_gamma_prior, prior_form = m$prior_form, import_constant = m$import_constant)
      expect_true(all(own$status == "ok")); expect_equal(unname(se[match(key, q)]), own$se, tolerance = 1e-5, info = I) }
  }
  expect_gt(solved, 2L); expect_gt(errors, 2L); expect_lt(tiers, length(z$countries) * (length(z$countries) - 2L))          # some exporters have too few usable years and get no equation
})

test_that("estimator.md: Stage 1's two coefficients, the products' sigma, demand and the optimal tariff", {
  for (p in c("data.table", "Rcpp", "optparse")) skip_if_not_installed(p); suppressPackageStartupMessages(library(data.table)); .pa_lib(); set.seed(8)
  for (i in 1:20) { s <- 1 + exp(stats::runif(1, -1, 2)); w <- exp(stats::runif(1, -2, 1.5)); x <- invert_structural(w / ((1 + w) * (s - 1)), (w * (s - 2) - 1) / ((1 + w) * (s - 1)), negative_omega = "reject"); expect_equal(c(x$sigma, x$omega), c(s, w), tolerance = 1e-8) }
  L <- .pa_env("R/liml_estimator.R"); expect_identical(eval(formals(L$estimate_cell_liml)$omega_start_cap), 10)                                 # "0 < omega < 10"
  prof <- data.table(importer = as.character(1:12), good = rep(c("0101", "0102", "0103"), c(7L, 3L, 2L)), sigma = c(2, 3, 4, 2.5, 6, 1.7, 9, 3, 5, 50, NA, 50), status = c(rep("ok", 9L), "ceiling", "flat", "ceiling")); ok <- prof[status == "ok"]; L0 <- stats::median(log(ok$sigma - 1))
  want <- ok[, .(n = .N, m = stats::median(log(sigma - 1))), by = good][, .(good, s = 1 + exp(L0 + n / (n + 5.3) * (m - L0)))]; got <- sigma_targets(prof, "product", product_k = .pa_defaults()$config$stage2_sigma_product_k)
  expect_equal(got$by_good$sigma, want$s); expect_equal(got$level, 1 + exp(L0)); expect_equal(got$sigma[11:12], rep(1 + exp(L0), 2L))
  g <- exp(stats::rnorm(6)); x <- stats::runif(6, 1, 9); s <- 3.3; expect_equal(optimal_tariff(g, s, x), sum(x * g / (1 + s * g)) / sum(x / (1 + s * g)))
  e <- attach_elasticities(data.table(importer = 4L, exporter = 8L, good = "0101", sigma = s, gamma = 0.4, import_share = 0.25)); expect_equal(c(e$demand_elasticity, e$supply_elasticity), c(s - (s - 1) * 0.25, 2.5))
  r <- .pa_env("R/region_map.R")$build_region_map(); one <- r[, .N, by = region]; expect_identical(c(sum(one$N <= 3L), sum(one$N > 10L)), c(13L, 7L)); expect_setequal(r[region == "CHN"]$cty_code, c("156", "344", "446"))          # "the 13 large countries (China with Hong Kong and Macao) and 7 regions"
})

test_that("the tables of settings are the code's defaults, and no setting is missing", {
  skip_if_not_installed("optparse"); .pa_lib(); d <- .pa_defaults(); L <- .pa_rd("docs", "methodology", "estimator.md"); row <- grep("^\\| .*`", L[grep("^## 9[.]", L):grep("^## 10[.]", L)], value = TRUE); expect_gt(length(row), 35L)
  own <- c(stage2_sigma_update = "stage2_sigma_update_mode", stage2_gamma_v_refresh_until = "stage2_refresh_until", stage2_gamma_v_refresh_damp = "stage2_damp_weight", stage2_gamma_v_refresh_sticky_from = "stage2_sticky_from"); seen <- character(0)
  for (x in row) { cell <- strsplit(x, "|", fixed = TRUE)[[1L]]; name <- setdiff(.pa_code(cell[3L])[[1L]], "R/build_config.R"); value <- .pa_code(cell[4L])[[1L]]; expect_length(value, length(name))
    for (i in seq_along(name)) { k <- gsub("-", "_", sub("^--", "", name[i])); if (k %in% names(own)) k <- own[[k]]; have <- if (startsWith(name[i], "--")) { seen <- c(seen, k); d$options[[k]] } else d$config[[k]]
      expect_false(is.null(have), info = name[i]); expect_true(identical(as.character(have), value[i]) || isTRUE(suppressWarnings(as.numeric(have) == as.numeric(value[i]))), info = paste(name[i], value[i])) } }
  # what is left: what a run is given, and what is off or has no effect with the settings of the tables. A new option belongs in one of the two
  rest <- d$options[setdiff(names(d$options), seen)]; run <- c("data", "out_dir", "ncores", "stage", "maxyear", "product_sample", "product_seed", "t_parity", "help"); expect_true(all(run %in% names(rest)))
  off <- list(stage1_uv_trim = NA, stage2_sigma_fallback_pin = NA, stage2_ridge_tau2 = NA, stage2_gamma_v_table = "", stage2_sigma_only = FALSE, stage2_sticky_off = FALSE,
              stage2_prior_eps = 0.01, stage2_sigma_shrink_b = 0.146,                                                                              # of the prior `shiftlog` and of one sigma per market
              min_dests_spec = 2, stage2_damp_from = 3, stage2_sticky_lookup = TRUE)                                                              # other names of settings in the tables
  expect_setequal(setdiff(names(rest), run), names(off)); for (k in names(off)) expect_true(if (is.na(off[[k]])) is.na(rest[[k]]) else rest[[k]] == off[[k]], info = k)
  expect_identical(c(rest$stage, rest$t_parity, as.character(rest$product_sample)), c("all", "all", "1")); expect_true(is.na(rest$maxyear))
})

# --- 3. the numbers ----------------------------------------------------------------

test_that("the numbers in the texts are those of the records", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); suppressPackageStartupMessages(library(data.table)); n <- .pa_n; est <- .pa_flat("docs", "methodology", "estimator.md"); own <- .pa_flat("docs", "own_data.md"); paper <- .pa_flat("paper", "README.md"); row <- function(x, ...) { k <- list(...); d <- as.data.table(x); for (i in names(k)) d <- d[d[[i]] == k[[i]]]; expect_identical(nrow(d), 1L); d }
  pr <- .pa_js("price_response_census_v0161"); a <- row(pr$pairs, sample = "all", years = "all", lag = 3); sx <- .pa_js("sigma_exporter_prices_census_v0170"); l3 <- row(sx$levels, by = "around", net = FALSE, sample = "all", years = "all", lag = 3, slope = 0.028); ten <- .pa_env("R/tariff_study.R")$tariff_study_at(10L); fl <- .pa_js("known_truth_flat_supply")$runs
  rl <- as.data.table(.pa_js("stage2_reliability_v0160_cfg")$split); kt <- as.data.table(.pa_js("known_truth_release")$runs)[arm == "release" & error == "baci"]; w50 <- .pa_js("stage2_shrinkage_census_v0170")$q1$shrink_wt$p50; s2 <- .pa_js("stage2b_summary"); sp <- .pa_js("sigma_product_census_0180")
  .pa_has(est, sprintf("come back in other years at %s;", n(sp$reproduce$spearman)), sprintf("about %s for the average product, against %s over three years on BACI's own prices and %s over ten years from tariffs", n(l3$published, 1L), n(l3$sigma, 1L), n(ten$est, 1L)),
          sprintf("1%% more sales, by value, go with an average price higher by %s%% (%s to %s), not by %s%%", n(a$response, 3L), n(a$lo, 3L), n(a$hi, 3L), n(a$implied)), sprintf("where the true \u03b3 is %s the estimate is %s", n(mean(fl$gamma_true), 3L), n(mean(fl$gamma))),
          sprintf("rank correlation %s between two periods, %s with the truth", n(rl[config == "v0160_period"]$rho_rank), n(mean(kt$within_r))), sprintf("it makes up %.0f%% of the curvature", 100 * w50), sprintf("$1+\\exp(L)$, %s on BACI", n(s2$sigma_update$level_sigma, 3L)))
  expect_true(1 / pr$factor$response > 90 && 1 / pr$factor$response < 110); for (x in list(est, own)) .pa_has(x, "about 100 times"); expect_identical(as.integer(s2$gamma_v_refresh$n_refresh), 7L); .pa_has(est, "On BACI that was the seventh.")
  expect_equal(s2$sigma_robust$n_estimated / pr$flows, 0.3, tolerance = 0.02); .pa_has(own, "three in ten of the pairs that ever trade get a \u03b3 of their own", sprintf("the median on BACI is %s", n(w50))); expect_equal(exp(2), 7.4, tolerance = 0.002)
  k <- as.data.table(.pa_js("known_truth_price_response")$pairs)[sample == "all" & years == "all"]; k[, gap := response - true]; expect_true(all(abs(k[kind != "shared"]$gap) < 0.025) && all(k[kind == "shared"]$gap < 0.085)); .pa_has(own, "to within 0.02, or up to 0.08 too high")
  op <- as.data.table(sx$products)[(!net)]; .pa_has(paper, sprintf("rank correlation %s with its own \u03c3 measured another way", n(op$with_published)), sprintf("On %d products drawn at random", sp$reproduce$products)); r <- sx$reading; expect_identical(c(r$level$years_3, r$level$years_10, r$order), c("TOO HIGH", "UNCLEAR", "BORNE OUT")); expect_identical(pr$reading$pairs, "TOO HIGH")
  .pa_has(paper, "That \u03c3 is 1.9, or 2.1"); expect_identical(c(n(l3$sigma, 1L), n(ten$est, 1L)), c("1.9", "2.1"))
  b <- .pa_defaults_text <- .pa_flat("docs", "methodology", "README.md"); .pa_has(b, "| Which \u03bb with these moments? | 0.017 and 0.0085 |")
})

# --- 4. files, sections, flags -----------------------------------------------------

test_that("the files, sections, scripts and flags that the texts name exist", {
  root <- .pa_root(); slug <- function(h) gsub(" ", "-", gsub("[^a-z0-9 _-]", "", tolower(h)))
  for (f in c(.pa_texts, "paper/exhibits.md", "docs/replication.md", "docs/releases.md", "README.md", "docs/hf_dataset_card.md")) {
    t <- .pa_rd(f); at <- unlist(regmatches(t, gregexpr("(?<=\\]\\()[^)\\s]+", t, perl = TRUE))); at <- sub("^https://github.com/impex-machina/trade-elasticities/(blob|tree)/main/", "/", at); at <- at[!grepl("^[a-z]+:", at)]; own <- startsWith(at, "#"); at[own] <- paste0(basename(f), at[own])
    file <- ifelse(startsWith(at, "/"), file.path(root, sub("^/", "", at)), file.path(root, dirname(f), at)); p <- sub("#.*$", "", file); expect_identical(at[!file.exists(p)], character(0), info = f)
    for (i in grep("#", file, fixed = TRUE)) expect_true(sub("^.*#", "", file[i]) %in% slug(sub("^#+ ", "", grep("^#+ ", readLines(p[i], warn = FALSE, encoding = "UTF-8"), value = TRUE))), info = paste(f, at[i])) }
  gone <- character(0)
  for (f in .pa_texts) { s <- unique(unlist(.pa_code(.pa_rd(f)))); s <- grep("^([.]{2}/)*((analysis|validation|scripts|R|results|docs|paper|data)/)?[A-Za-z0-9_/.-]+[.](R|md|json|csv|tex|bib|txt)$", s, value = TRUE); s <- s[!grepl("NAME|check[.](md|json)$|_v[0-9]{4}_|^[.][.]/te_", s)]
    has <- vapply(s, function(x) any(file.exists(file.path(root, c(dirname(f), ".", "paper/exhibits", "docs", "docs/results", "docs/methodology", "validation", "analysis", "scripts", "R", "results"), x))), NA); gone <- c(gone, if (any(!has)) paste(f, s[!has])) }
  expect_identical(gone, character(0))
  heads <- sub("^#+ ", "", grep("^#+ ", .pa_rd("docs", "methodology", "stage2_country.md"), value = TRUE)); for (h in c("The level of \u03b3, seen from outside", "One supply curve per exporter", "The level of \u03c3, seen from outside", "The defaults since v0.16.0")) expect_true(any(startsWith(heads, h)), info = h)
  rec <- grep("^- \\*\\*\u00a79[.]", .pa_rd("docs", "known_limitations_record.md"), value = TRUE); expect_length(rec, 1L); expect_match(rec, "standard error", ignore.case = TRUE)          # Table A6: "record of limitations, section 9"
  q <- .pa_flat("docs", "measurement_log.md"); for (k in c("(g) *The level of gamma", "(h) *One supply curve per exporter", "(j) *The level of sigma and the products' order", "(n) *Sigma's level over ten years")) .pa_has(q, k)
  n <- 0L; for (f in .pa_texts) for (z in grep("^Rscript ", .pa_rd(f), value = TRUE)) { n <- n + 1L; s <- strsplit(z, " ", fixed = TRUE)[[1L]][2L]; expect_true(file.exists(file.path(root, s)), info = z); src <- paste(c(.pa_rd(s), if (basename(s) == "run_estimation.R") .pa_rd("R", "parse_cli.R")), collapse = "\n")
    for (k in unlist(regmatches(z, gregexpr("(?<= )--[a-z0-9-]+", z, perl = TRUE)))) expect_true(grepl(paste0(k, "(?![a-z0-9-])"), src, perl = TRUE), info = paste(s, k)) }; expect_gt(n, 9L)
  own <- .pa_flat("docs", "own_data.md"); cli <- paste(.pa_rd("R", "parse_cli.R"), collapse = "\n"); for (k in c("--agg-level", "--stage2-sigma-product-k", "--stage2-sigma-publish", "--shrinkage-lambda", "--stage2a-lambda", "--stage2-sigma-update-trim-grid", "--minyear", "--maxyear", "--product-sample", "--product-seed")) { .pa_has(own, k); .pa_has(cli, sprintf("\"%s\"", k)) }
})

# (patch 0209) Markdown is read before the formulas, so a formula can be taken apart by it: one between "$$" with a line that begins like a list, a quote or a heading, or is nothing but an equals sign; one between "$" where two of its "_" or "*" stand like marks of emphasis (CommonMark's rule for them). ```math and $`...`$ are safe from both. Returns the formulas of a text that are taken apart.
.pa_inline <- "(?<![A-Za-z0-9$\\\\])[$](?![ \n$])([^$\n]|\n(?!\n))+?(?<![ \n])[$](?![0-9$])"
.pa_plain <- function(t) gsub("`[^`\n]*`", "", gsub("[$]`[^`\n]*`[$]", "", gsub("(?s)```.*?```", "", t, perl = TRUE)))
.pa_emphasis <- function(p) { # the places of the marks that make emphasis in a paragraph, table cell or list entry
  ch <- strsplit(paste0(" ", p, " "), "")[[1L]]; at <- which(ch %in% c("_", "*")); at <- at[ch[at - 1L] != "\\" & ch[at - 1L] != ch[at]]; pu <- ch %in% strsplit("!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~", "")[[1L]]; sp <- ch %in% c(" ", "\t", "\n"); open <- list("_" = integer(0), "*" = integer(0)); hit <- integer(0)
  for (i in at) { k <- ch[i]; b <- i - 1L; n <- i + 1L; while (ch[n] == k) n <- n + 1L; left <- !sp[n] && (!pu[n] || sp[b] || pu[b]); right <- !sp[b] && (!pu[b] || sp[n] || pu[n]); u <- k == "_"
    if (right && (!u || !left || pu[n]) && length(open[[k]])) { hit <- c(hit, tail(open[[k]], 1L), i); open[[k]] <- head(open[[k]], -1L) } else if (left && (!u || !right || pu[b])) open[[k]] <- c(open[[k]], i) }
  hit - 1L
}
.pa_broken <- function(t) {
  t <- .pa_plain(t); own <- unlist(regmatches(t, gregexpr("(?s)[$][$].+?[$][$]", t, perl = TRUE))); own <- grep("\n {0,3}(([-+*]|1[.)])[ \t]+[^ \t\n]|>|#{1,6}[ \t\n]|(=+|-+)[ \t]*\n)", own, value = TRUE, perl = TRUE)
  p <- unlist(strsplit(gsub("(?s)[$][$].+?[$][$]", "", t, perl = TRUE), "\n[ \t]*\n|\n(?=[ \t]*([-+*]|[0-9]+[.)]) )|\n(?=[ \t]*[|>#])", perl = TRUE)); p <- unlist(lapply(p, function(x) if (grepl("^[ \t]*[|]", x)) strsplit(x, "|", fixed = TRUE)[[1L]] else x))
  as.character(c(own, unlist(lapply(p[grepl("$", p, fixed = TRUE)], function(x) { r <- gregexpr(.pa_inline, x, perl = TRUE)[[1L]]; if (r[1L] < 0L) return(NULL); e <- r + attr(r, "match.length") - 1L; m <- substring(x, r, e); h <- .pa_emphasis(x); m[grepl("[\\\\^_]", m) & vapply(seq_along(m), function(i) any(h >= r[i] & h <= e[i]), NA)] }))))
}

test_that("formulas are written so that GitHub shows them", {
  # GitHub drops a backslash before punctuation, so a thin space ("\\,") turns into a comma; a bar splits a table's cell; and a dollar sign right after "~", or after "(" and before a sign, opens no formula
  cut <- function(t) { m <- unlist(regmatches(t, gregexpr(paste0("(?s)[$][$].+?[$][$]|", .pa_inline), t, perl = TRUE))); m[grepl("[\\\\^_]", m)] }
  docs <- if (!is.null(.pa_git("rev-parse", "HEAD"))) .pa_git("ls-files", "--cached", "--others", "--exclude-standard"); if (is.null(docs)) docs <- file.path("docs", list.files(file.path(.pa_root(), "docs"), recursive = TRUE)); docs <- grep("[.]md$", docs, value = TRUE); docs <- docs[file.exists(file.path(.pa_root(), docs))]; expect_gt(length(docs), 50L)
  n <- 0L; for (f in docs) { raw <- paste(.pa_rd(f), collapse = "\n"); t <- .pa_plain(raw)
    m <- cut(t); n <- n + length(m); row <- cut(grep("^[|]", strsplit(t, "\n", fixed = TRUE)[[1L]], value = TRUE))
    expect_identical(grep("\\\\[[:punct:]]", m, value = TRUE), character(0), info = f); expect_identical(grep("|", row, value = TRUE, fixed = TRUE), character(0), info = f); expect_identical(unlist(regmatches(t, gregexpr("~[$][^$ \n]*[\\\\^_][^$\n]*[$]|[(][$][^A-Za-z0-9\\\\][^$\n]*[\\\\^_][^$\n]*[$]", t))), character(0), info = f)
    apart <- .pa_broken(raw); expect_identical(apart, character(0), info = paste(c(f, apart), collapse = "\n")) }
  expect_gt(n, 300L)
  # the rule itself, on small cases of what GitHub takes apart (nine formulas of docs/methodology/stage2_derivation.md and stage2_country.md were, until patch 0209) and of what it shows
  apart <- c("the identity $X^{imp}_{j,2} = X^{imp}_{j,1}$ holds", "cells $m = 1 - \\text{value}_{qobs}/\\text{value}_{all}$", "$$\ny =\n  a\n+ b\n$$", "$$\n- a\n$$", "$$\ny\n=\nx\n$$"); whole <- c("$\\gamma_j$ and $\\gamma_{jk}$", "$\\partial \\text{pred}^{exp}_m / \\partial \\gamma_k$ is zero", "$$\ny = \\underbrace{a^{i}_j b^{i}_j}_{\\text{c}}\n          + d\n$$", "$`X^{imp}_{j,2} = X^{imp}_{j,1}`$", "```math\ny =\n  a\n+ b\n```", "- $a^{i}_j$\n- $b^{i}_{j}$", "| $a^{i}_j$ | $b^{i}_{j}$ |")
  for (x in apart) expect_length(.pa_broken(x), 1L); for (x in whole) expect_length(.pa_broken(x), 0L)
})

test_that("what patch 0206 took out is gone, and nothing leans on it", {
  # by name: their folders may still be there, with files of somebody's own (a paper's PDF in inst/, docs/methodology/reference_papers.md)
  root <- .pa_root(); for (f in c("inst/legacy_verification/sandwich_se.R", "inst/legacy_verification/verify_jacobian.R", "docs/methodology/supplementary/README.md", "docs/methodology/validation_section_draft.md", "docs/methodology/refactor_history.md", paste0("analysis/", c("01_pillar1_empirical_overview", "02_pillar1_sigma_provenance", "03_pillar1_se_status_breakdown", "04_pillar1_heterogeneity", "05_pillar2_synthetic_recovery", "06_pillar3_se_calibration"), ".R"))) expect_false(file.exists(file.path(root, f)), info = f)
  code <- file.path(root, rep(c("analysis", "validation", "scripts", "R", "paper"), vapply(c("analysis", "validation", "scripts", "R", "paper"), function(d) length(list.files(file.path(root, d), "[.]R$")), 0L)), unlist(lapply(c("analysis", "validation", "scripts", "R", "paper"), function(d) list.files(file.path(root, d), "[.]R$"))))
  for (p in c(code, file.path(root, c("README.md", "docs/known_limitations_record.md", .pa_texts)))) { t <- paste(readLines(p, warn = FALSE, encoding = "UTF-8"), collapse = "\n"); expect_false(grepl("validation_section_draft|refactor_history|0[1-6]_pillar|--rerun-pillars|legacy_verification", t), info = p) }
  expect_match(.pa_flat("analysis", "master.R"), "paper/exhibits.R", fixed = TRUE)
})

test_that("what LaTeX leaves beside the exhibits is not taken for one of them", {
  skip_if(is.null(.pa_git("rev-parse", "HEAD")), "not a Git checkout"); left <- paste0("paper/exhibits/all.", c("aux", "log", "out", "pdf", "synctex.gz")); for (f in left) expect_identical(.pa_git("check-ignore", f), f)
  for (f in paste0("paper/exhibits/", c("all.tex", "table1.tex", "figure1.pdf"))) expect_null(.pa_git("check-ignore", f), info = f)
})

# --- 5. the two new scripts --------------------------------------------------------

test_that("optimal_tariff_at_prices.R: a market's tariff at smaller gammas, and the check against the table's own", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); suppressPackageStartupMessages(library(data.table)); e <- .pa_env("analysis/optimal_tariff_at_prices.R"); u <- .pa_env("R/utils_general.R"); set.seed(3)
  t <- CJ(importer = 1:30, good = c("0101", "0102"), exporter = 101:106); t[, `:=`(sigma = 1 + exp(stats::rnorm(1L, 0.9, 0.2))), by = good]; t[, `:=`(gamma = exp(stats::rnorm(.N, -0.4, 0.6)), avg_trade = exp(stats::rnorm(.N, 5)), tier = sample(0:3, .N, TRUE), convergence = 0L, trim_reason = NA_character_)]; t[tier == 3L, convergence := -1L]; t[7L, `:=`(tier = 1L, trim_reason = "gamma_hi")]
  keep <- t[tier < 3L & is.na(trim_reason)]; own <- keep[, .(opt_tariff = u$optimal_tariff(gamma, sigma[1L], avg_trade)), by = .(importer, good)]; x <- e$tariffs_at_prices(t, list(as_estimated = 1, upper = 0.032, point = 0.01), own); expect_identical(x$markets, nrow(own)); expect_lt(x$largest_difference, 1e-12)
  small <- keep[, .(v = u$optimal_tariff(0.032 * gamma, sigma[1L], avg_trade)), by = .(importer, good)]$v; z <- x$tariffs[what == "upper"]; expect_equal(c(z$p10, z$p50, z$p90, z$mean, z$above_1pct), c(stats::quantile(small, c(0.1, 0.5, 0.9), names = FALSE), mean(small), mean(small > 0.01))); expect_equal(x$tariffs$p50[1L], stats::median(own$opt_tariff))
  expect_error(e$tariffs_at_prices(t, list(as_estimated = 1), own[-1L]), "not the same markets"); expect_error(e$market_tariffs(copy(t)[, sigma := NULL], 1), "missing columns: sigma"); expect_gt(e$tariffs_at_prices(t, list(as_estimated = 1), copy(own)[3L, opt_tariff := opt_tariff + 0.5])$largest_difference, 0.49)
  # the record: of the table that the manifest names
  j <- .pa_js("optimal_tariff_at_prices_v0170"); man <- utils::read.csv(file.path(.pa_root(), "data", "manifest.csv"), stringsAsFactors = FALSE); expect_identical(j$meta$stage2b_sha256, tolower(man$sha256[grepl("stage2b/.*_fixed_sigma[.]rds$", man$local_path)]))
  f <- .pa_js("price_response_census_v0161")$factor; s2 <- .pa_js("stage2b_summary"); expect_equal(j$tariffs$factor, c(1, f$hi, f$response), tolerance = 1e-6); expect_equal(j$markets, s2$tariff_cells$cells); expect_lt(j$largest_difference, 1e-6); expect_equal(j$tariffs$p50[1L], s2$tariff_cells$median, tolerance = 1e-5)
  expect_true(all(diff(j$tariffs$p50) < 0)); expect_true(all(j$tariffs$p50[2:3] < 1.6 * j$tariffs$factor[2:3])); expect_false(grepl("[A-Za-z]:/|/home/|Users", j$meta$stage2b))
})

test_that("check_elasticities.R: tables of any shape, and the reading on trade whose supply curves are known", {
  for (p in c("data.table", "jsonlite")) skip_if_not_installed(p); suppressPackageStartupMessages(library(data.table)); e <- .pa_env("analysis/check_elasticities.R"); td <- tempfile("te_check_"); dir.create(td); on.exit(unlink(td, recursive = TRUE)); f <- file.path(td, "t.csv")
  fwrite(data.table(hs4 = c(101L, 8703L), omega = c(0.5, 2), sig = c(3, 4)), f); x <- e$ce_table(f, c(good = "hs4", gamma = "omega", sigma = "sig")); expect_identical(names(x), c("good", "gamma", "sigma")); expect_identical(x$good, c("0101", "8703"))
  fwrite(data.table(good = 101L, supply_elasticity = 4, substitution_elasticity = 3), f); x <- e$ce_table(f); expect_equal(c(x$gamma, x$sigma), c(0.25, 3)); expect_error(e$ce_table(f, c(price = "good")), "no such column here: price"); expect_error(e$ce_table(f, c(gamma = "omega")), "the table has no column omega"); fwrite(data.table(good = 10121L, gamma = 1), f); expect_error(e$ce_table(f), "do not have the 4 digits"); fwrite(data.table(good = 101L, tariff = 1), f); expect_error(e$ce_table(f), "needs `good` and `gamma` or `sigma`")
  code <- list(d = data.table(imp = c(1L, 1L, 2L), exp = c(2L, 3L, 3L), g = c(1L, 1L, 2L)), countries = c(4L, 276L, 842L), goods = c("0101", "0102")); who <- e$ce_countries(code$countries)
  by3 <- e$ce_gamma(code, data.table(importer = "4", exporter = c("276", "842"), good = "0101", gamma = c(0.3, 0.7)), who); expect_identical(c(by3$found, by3$pairs), c(2L, 3L)); expect_equal(by3$gamma$gamma, c(0.3, 0.7)); expect_equal(e$ce_gamma(code, data.table(good = c("0101", "0102"), gamma = c(0.3, 0.9)), who)$gamma$gamma, c(0.3, 0.3, 0.9))
  rg <- .pa_env("R/region_map.R"); r <- e$ce_countries(code$countries, "table1", rg$assign_regions); expect_identical(r[2:3], c("DEU", "USA")); reg <- e$ce_gamma(code, data.table(importer = r[1L], exporter = "USA", good = "0101", gamma = 0.4), r); expect_identical(reg$found, 1L)
  fwrite(data.table(code = c(4L, 276L), name = c("AFG", "GER")), f); expect_identical(e$ce_countries(code$countries, f), c("AFG", "GER", NA)); expect_identical(vapply(list(c(0, 0.2, 0.4), c(0.3, 0.5, 0.4), c(0.5, 0.7, 0.4), c(NA, NA, 0.4)), function(v) e$ce_supply_says(data.frame(lo = v[1L], hi = v[2L], implied = v[3L])), ""), c("TOO STEEP", "IN LINE", "TOO FLAT", "NOT READ"))
  # simulated trade: the true gammas are in line with its prices, ten times as much is not; read from yearly files, by the script itself
  sb <- .pa_env("validation/synthetic_baci.R"); dir <- file.path(td, "BACI_HS92_V202601"); tr <- sb$make_synthetic_baci_dir(dir, n_goods = 8L, countries = c(842L, 276L, 392L, 156L, 251L, 826L, 380L, 124L, 410L, 528L, 724L, 56L, 484L, 699L, 757L), years = 2005:2024, seed = 20261230L, shock_scale = 3, good_sd = 0.7); g <- as.data.table(tr$gamma)[, .(importer, exporter, good, gamma = gamma_true)]
  says <- function(k, ...) { p <- file.path(td, paste0("k", k, ".csv")); fwrite(copy(g)[, gamma := gamma * k], p); o <- file.path(td, paste0("out", k)); rs <- file.path(R.home("bin"), "Rscript")
    old <- setwd(.pa_root()); on.exit(setwd(old)); z <- suppressWarnings(system2(rs, c("analysis/check_elasticities.R", "--elasticities", shQuote(p), "--out", shQuote(o), "--only", "supply", ...), stdout = TRUE, stderr = TRUE)); expect_null(attr(z, "status"), info = paste(utils::tail(z, 8L), collapse = "\n")); jsonlite::fromJSON(file.path(o, "check.json")) }
  raw <- file.path(td, "raw.rds"); a <- says(1, "--data", shQuote(dir), "--keep-raw", shQuote(raw)); expect_true(file.exists(raw)); b <- says(10, "--raw", shQuote(raw)); expect_identical(c(a$supply$says, b$supply$says), c("IN LINE", "TOO STEEP")); expect_equal(a$supply$pairs$response, b$supply$pairs$response, tolerance = 1e-9); expect_lt(b$supply$factor$hi, 1)
  expect_match(paste(readLines(file.path(td, "out10", "check.md"), encoding = "UTF-8"), collapse = "\n"), "supply curves are **steeper than prices show** over three years. To agree with them every gamma would have to be multiplied by", fixed = TRUE)
})

# --- 6. literature, card and history -------------------------------------------------

test_that("the bibliography has what the texts cite, each entry with an identifier", {
  b <- paste(.pa_rd("paper", "references.bib"), collapse = "\n"); en <- strsplit(b, "\n@", fixed = TRUE)[[1L]][-1L]; expect_gt(length(en), 20L); key <- sub("^[a-z]+[{]([^,]+),(.|\n)*$", "\\1", en); expect_identical(anyDuplicated(key), 0L)
  field <- function(x, k) { m <- regmatches(x, regexpr(paste0("(?s)\n\\s*", k, "\\s*=\\s*[{](.*?)[}],?\\s*(\n|$)"), x, perl = TRUE)); if (length(m)) gsub("[{}\\\\\"']", "", sub(paste0("(?s)^\\s*", k, "\\s*=\\s*[{]"), "", m, perl = TRUE)) else "" }
  who <- vapply(en, field, "", k = "author"); year <- trimws(gsub("[,\n ]", "", vapply(en, field, "", k = "year"))); id <- paste0(vapply(en, field, "", k = "doi"), vapply(en, field, "", k = "url")); expect_identical(key[!nzchar(id)], character(0)); expect_identical(key[!grepl("^[0-9]{4}$", year)], character(0))
  cited <- list(c("Soderbery", 2018), c("Soderbery", 2024), c("Feenstra", 1994), c("Broda", 2006), c("Fuller", 1977), c("Boehm", 2023), c("Rauch", 1999), c("Gaulier", 2010), c("Guimbard", 2022), c("impex-machina", 2026)); for (k in cited) expect_true(any(grepl(k[1L], who, fixed = TRUE) & year == k[2L]), info = paste(k, collapse = " "))
  t <- paste(vapply(c("docs/methodology/estimator.md", "paper/README.md", "paper/exhibits.md", "docs/own_data.md"), .pa_flat, ""), collapse = " "); m <- unique(unlist(regmatches(t, gregexpr("[A-Z][a-z]+(-[A-Z][a-z]+)?( \\(|'s \\()(19|20)[0-9]{2}\\)", t)))); expect_gt(length(m), 5L)
  for (x in m) { y <- regmatches(x, regexpr("(19|20)[0-9]{2}", x)); s <- sub("('s)? \\(.*$", "", x); if (s %in% c("Orefice", "Nayar", "Zignago", "Weinstein", "Soderbery", "Feenstra", "Fuller", "Rauch")) expect_true(any(grepl(s, who, fixed = TRUE) & year == y), info = x) }
})

test_that("the card has the releases of the current numbers, docs/releases.md the older ones, and the version cited is the manifest's", {
  root <- .pa_root(); tag <- unique(sub("^.*/resolve/([^/]+)/.*$", "\\1", utils::read.csv(file.path(root, "data", "manifest.csv"), stringsAsFactors = FALSE)$hf_url)); expect_length(tag, 1L)
  of <- function(L, re) regmatches(L, regexpr(re, L)); card <- .pa_rd("docs", "hf_dataset_card.md"); old <- .pa_rd("docs", "releases.md"); a <- of(grep("^> \\*\\*v[0-9]+[.][0-9]+[.][0-9]+ \\(", card, value = TRUE), "v[0-9]+[.][0-9]+[.][0-9]+")
  full <- grep(", in full[.][*][*]", old); expect_length(full, length(a) - 1L); b <- of(grep("^> \\*\\*v[0-9]+[.][0-9]+[.][0-9]+ \\(", old[-full], value = TRUE), "v[0-9]+[.][0-9]+[.][0-9]+")          # patch 0210: two of the card's entries are short, and in full there
  expect_identical(a[1L], tag); expect_gte(length(a), 2L); expect_gt(length(b), 15L); expect_length(intersect(a, b), 0L); v <- numeric_version(sub("^v", "", c(a, b))); expect_true(all(v[-1L] < v[-length(v)])); expect_lt(length(card), 600L)
  expect_match(paste(card, collapse = "\n"), "(https://github.com/impex-machina/trade-elasticities/blob/main/docs/releases.md)", fixed = TRUE)
  v <- sprintf("version = {%s}", tag); .pa_has(.pa_flat("docs", "hf_dataset_card.md"), v, sprintf("The release (`%s`)", tag)); .pa_has(.pa_flat("paper", "README.md"), sprintf("release %s) for", tag)); expect_identical(sum(gsub("\\s+", " ", trimws(.pa_rd("paper", "references.bib"))) == paste0(v, ",")), 1L)          # the data; the code's: test-publication-0210.R
})
