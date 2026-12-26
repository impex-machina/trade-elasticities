# ============================================================================
# test-moment-window-0175.R  (patch 0175)
#
# --stage2-moment-window 3 / --stage1-moment-window 3: second moments from an
# annual change times the three-year change around it.
#   1. the helpers: the three-year change of a series with gaps and dropped
#      years; the symmetrised product; a one-year spike in a level contributes
#      exactly nothing to any product (its square contributes 2 e^2);
#   2. the algebra: in a panel whose demand residuals are zero, Eqs. (10) and
#      (11) hold exactly for EVERY gamma under both kinds of product, so each
#      of the 6 + 10 columns is mapped to the right pair of changes;
#   3. Stage 1's columns, on both of prepare_cell_moments()'s branches;
#   4. an exporter without a three-year change stays in the table (Tier 3);
#   5. CLI, config, validation, checkpoint stamp; the default panel and moments
#      are the ones every release builds.
# The noise option of validation/synthetic_baci.R and the runner end to end
# are in test-uv-noise-0175.R.
# ============================================================================

.mw_setup <- function() {
  src_dir <- locate_source_dir()
  sink_file <- tempfile(fileext = ".log"); sink(sink_file)
  on.exit({ if (sink.number() > 0L) sink(); unlink(sink_file) }, add = TRUE)
  source(file.path(src_dir, "feen94_het_baci.R"), local = FALSE)
  source(file.path(src_dir, "parse_cli.R"), local = FALSE)
  source(file.path(src_dir, "build_config.R"), local = FALSE)
  invisible(TRUE)
}
.mw_cfg <- function(...) {                                  # annual products unless asked: the window is Stage 2's default since patch 0182
  sink(tempfile()); on.exit(sink(), add = TRUE); a <- c(...); if (!"--stage2-moment-window" %in% a) a <- c("--stage2-moment-window", "1", a)
  cfg <- build_config(parse_cli(c("--data", tempdir(), a))); cfg$use_regions <- FALSE; cfg
}

# A one-good raw panel (year, good, importer, exporter, cusval, quantity) whose demand residuals are
# zero: ln v = k_ij + (1 - sigma_i) ln p for every pair and year, ln p a free random walk.
.mw_exact_panel <- function(seed = 1L, years = 2000:2011) {
  set.seed(seed)
  imp <- c(842L, 276L, 392L, 156L); ex <- c(842L, 276L, 392L, 156L, 251L, 826L)
  sig <- setNames(c(2.2, 3.1, 1.7, 4.0), imp)
  d <- data.table::CJ(importer = imp, exporter = ex)[importer != exporter]
  raw <- d[, { lp <- cumsum(rnorm(length(years), 0, 0.3)); lv <- rnorm(1, 8, 1) + (1 - sig[[as.character(importer)]]) * lp
               .(year = years, good = "8703", cusval = exp(lv), quantity = exp(lv - lp)) }, by = .(importer, exporter)]
  list(raw = raw, sigma = data.table::data.table(importer = names(sig), good = "8703", sigma = unname(sig)))
}

# The three-year change around each annual change of one series, from its annual changes d at years t.
.mw_win <- function(d, t) {
  dt <- data.table::data.table(importer = "1", exporter = "2", good = "0101", t = as.integer(t), lp_dif = d, ls_imp_dif = d, ls_exp_dif = d)
  attach_three_year_changes(dt)$lp_win
}

test_that("attach_three_year_changes() and moment_product()", {
  .mw_setup()
  y <- c(0.3, -0.1, 0.8, 0.2, 0.5, 1.1, 0.9); tt <- 2:7; d <- diff(y)
  expect_equal(.mw_win(d, tt), c(NA, y[4] - y[1], y[5] - y[2], y[6] - y[3], y[7] - y[4], NA))
  expect_equal(which(!is.na(.mw_win(d[-4], tt[-4]))), 2L)              # the change of year 5 dropped: no window that needs it
  expect_equal(which(!is.na(.mw_win(rep(1, 7), c(1:4, 6:8)))), c(2L, 3L, 6L))
  expect_true(all(is.na(.mw_win(c(1, 2), 1:2))))
  # two series side by side do not reach into each other
  two <- data.table::data.table(importer = "1", exporter = rep(c("2", "3"), each = 4L), good = "0101", t = rep(1:4, 2L), lp_dif = 1:8, ls_imp_dif = 1:8, ls_exp_dif = 1:8)
  expect_equal(attach_three_year_changes(two)$ls_exp_win, c(NA, 6, 9, NA, NA, 18, 21, NA))
  expect_identical(moment_product(2, 3), 6)
  expect_equal(moment_product(2, 3, 5, 7), 0.5 * (2 * 7 + 5 * 3))
  expect_equal(moment_product(2, 2, 5, 5), 10)
  # a one-year spike e in a level: 2 e^2 in the squares, nothing in the annual x three-year products
  z <- rep(0, 12); z[6] <- 0.9; dz <- diff(z); wz <- .mw_win(dz, 2:12)
  expect_equal(sum(moment_product(dz, dz)), 2 * 0.9^2)
  expect_true(all(moment_product(dz, dz, wz, wz)[!is.na(wz)] == 0))
})

test_that("prepare_data(): the window columns are the level of t + 1 less the level of t - 2; the panel of annual products has none", {
  .mw_setup(); skip_if_not_installed("optparse")
  p <- .mw_exact_panel(); raw <- p$raw[!(importer == 842L & exporter == 276L & year == 2005L)]      # one gap
  raw[importer == 276L & exporter == 392L & year == 2006L, quantity := quantity * 20]              # one jump, trimmed
  run <- function(cfg) { capture.output(o <- prepare_data(cfg, raw_cache = raw)$dt); o }
  d1 <- run(.mw_cfg()); d3 <- run(.mw_cfg("--stage2-moment-window", "3"))
  expect_identical(setdiff(names(d3), names(d1)), c("lp_win", "ls_imp_win", "ls_exp_win"))
  expect_equal(d3[, names(d1), with = FALSE], d1, ignore_attr = TRUE)
  # by hand, from the levels
  lv <- raw[, .(importer = as.character(importer), exporter = as.character(exporter), t = year - 1994L, lp = log(cusval / quantity))]
  at <- function(shift) lv$lp[match(paste(d3$importer, d3$exporter, d3$t + shift), paste(lv$importer, lv$exporter, lv$t))]
  kept <- paste(d3$importer, d3$exporter, d3$t); nb <- function(s) paste(d3$importer, d3$exporter, d3$t + s) %in% kept
  want <- ifelse(nb(-1L) & nb(1L), at(1L) - at(-2L), NA_real_)
  expect_equal(d3$lp_win, want, tolerance = 1e-10)
  expect_equal(is.na(d3$ls_exp_win), is.na(d3$lp_win)); expect_equal(is.na(d3$ls_imp_win), is.na(d3$lp_win))
  # around the gap (year 2005 of 842/276) and the jump (years 2006 and 2007 of 276/392) there is no window
  expect_true(all(is.na(d3[importer == "842" & exporter == "276" & t %in% (c(2004, 2007) - 1994)]$lp_win)))
  expect_equal(d3[importer == "276" & exporter == "392"]$t + 1994, setdiff(2001:2011, c(2006, 2007)))
  expect_true(all(is.na(d3[importer == "276" & exporter == "392" & t %in% (c(2005, 2008) - 1994)]$lp_win)))
})

test_that("Eqs. (10) and (11) hold for every gamma when the demand residuals are zero, under both products", {
  .mw_setup(); skip_if_not_installed("optparse")
  p <- .mw_exact_panel()
  mom <- list()
  for (mw in c("1", "3")) {
    cfg <- .mw_cfg("--stage2-moment-window", mw); capture.output(dt <- prepare_data(cfg, raw_cache = p$raw)$dt)
    cfg$sigma_lookup <- p$sigma; cfg$sigma_V_lookup <- p$sigma; cfg$sigma_fallback <- 3; cfg$shrinkage_lambda <- 0
    for (I in unique(dt$importer)) {
      m <- estimate_importer_product_fixed_sigma(dt, I, dt, cfg, return_moments = TRUE)
      expect_gt(m$exp_mom$M, 0L)
      ssr <- function(gam, sigma = m$sigma) het_obj_fixed_sigma(gam, sigma = sigma, imp_Y = m$imp_Y, imp_X = m$imp_X,
          exp_Y = m$exp_mom$exp_Y, exp_X = m$exp_mom$exp_X, exp_jmap = m$exp_mom$jmap, exp_sig_V = m$exp_mom$sig_V, exp_gam_V = m$exp_mom$gam_V,
          wt_imp = rep(1, m$J), wt_exp = rep(1, m$exp_mom$M), ln_gamma_prior = NA_real_, shrinkage_lambda = 0, import_constant = FALSE)
      set.seed(3); g1 <- exp(rnorm(m$J + 1L)); g2 <- exp(rnorm(m$J + 1L))
      scale <- sum(m$imp_Y^2) + sum(m$exp_mom$exp_Y^2)
      expect_lt(ssr(g1), 1e-20 * scale); expect_lt(ssr(g2), 1e-20 * scale)
      expect_gt(ssr(g1, sigma = m$sigma + 0.5), 1e-4 * scale)          # and not at another sigma
      mom[[paste(mw, I)]] <- m
    }
  }
  a <- mom[["1 842"]]; b <- mom[["3 842"]]
  expect_identical(a$exporter_order, b$exporter_order); expect_identical(a$ref_exporter, b$ref_exporter)
  expect_gt(max(abs(a$imp_Y / b$imp_Y - 1)), 0.01)                     # different data, the same equations
})

test_that("--stage2-moment-window 1 is the annual products, and so is a config without the key", {
  .mw_setup(); skip_if_not_installed("optparse")
  p <- .mw_exact_panel(); cfg0 <- .mw_cfg("--stage2-moment-window", "1")
  capture.output(dt <- prepare_data(cfg0, raw_cache = p$raw)$dt)
  mom <- function(cfg) { cfg$sigma_lookup <- p$sigma; cfg$sigma_V_lookup <- p$sigma; cfg$sigma_fallback <- 3
                         estimate_importer_product_fixed_sigma(dt, "842", dt, cfg, return_moments = TRUE) }
  absent <- cfg0; absent$stage2_moment_window <- NULL
  expect_identical(mom(cfg0), mom(absent))
  m <- mom(cfg0); k <- m$ref_exporter; j <- m$exporter_order[1]
  a <- dt[importer == "842" & exporter == j]; r <- dt[importer == "842" & exporter == k]; data.table::setkey(a, t); data.table::setkey(r, t)
  expect_equal(a$t, r$t)
  w <- bw_weight(a$cusval, c(NA, a$cusval[-nrow(a)]), a$period_count)
  expect_equal(m$imp_Y[1], weighted.mean((a$lp_dif - r$lp_dif)^2, w), tolerance = 1e-12)
  # without the prepared columns the flag stops rather than falling back to annual products
  expect_error(mom(utils::modifyList(cfg0, list(stage2_moment_window = 3L))), "lp_win")
})

test_that("an exporter or a reference without a three-year change stays in the table, imputed", {
  .mw_setup(); skip_if_not_installed("optparse")
  p <- .mw_exact_panel()
  # 251 ships to 842 in pairs of years only: annual changes, but no four years in a row
  raw <- p$raw[!(importer == 842L & exporter == 251L & year %in% c(2002L, 2005L, 2008L))]
  fit <- function(raw, mw, I = "842") {
    cfg <- .mw_cfg("--stage2-moment-window", mw); capture.output(dt <- prepare_data(cfg, raw_cache = raw)$dt)
    cfg$sigma_lookup <- p$sigma; cfg$sigma_V_lookup <- p$sigma; cfg$sigma_fallback <- 3
    cfg$shrinkage_priors <- data.table::data.table(good = "8703", ln_gamma_prior = log(0.7))
    estimate_importer_product_fixed_sigma(dt, I, dt, cfg)
  }
  e1 <- fit(raw, "1"); e3 <- fit(raw, "3")
  expect_setequal(e3$exporter, e1$exporter)
  expect_equal(e1[exporter == "251"]$tier, 1L); expect_equal(e3[exporter == "251"]$tier, 3L)
  expect_equal(e3[exporter == "251"]$gamma, 0.7); expect_true(all(e3[exporter != "251"]$tier < 3L))
  # no exporter has four years in a row: every row is imputed, none vanishes
  raw0 <- p$raw[!(importer == 842L & year %in% c(2002L, 2005L, 2008L))]
  z1 <- fit(raw0, "1"); z3 <- fit(raw0, "3")
  expect_setequal(z3$exporter, z1$exporter); expect_true(all(z3$gamma == 0.7)); expect_true(all(z3$convergence == -1L))
})

test_that("Stage 1: moment_window = 3 builds the same products on both branches; the default is unchanged", {
  .mw_setup()
  set.seed(5); n_t <- 14L
  cell <- do.call(rbind, lapply(c(100L, 200L, 300L, 400L), function(e) {
    lp <- cumsum(rnorm(n_t, 0, 0.3)); lv <- 6 - e / 200 - 1.4 * lp + cumsum(rnorm(n_t, 0, 0.2))
    data.frame(exporter = e, t = 2000L + seq_len(n_t), value = exp(lv), quantity = exp(lv - lp)) }))
  cell <- cell[!(cell$exporter == 300L & cell$t == 2007L), ]
  m1 <- prepare_cell_moments(cell); expect_identical(m1, prepare_cell_moments(cell, moment_window = 1L))
  expect_false(any(c("lp_win", "h_lp_win") %in% names(m1$moments)))
  m3 <- prepare_cell_moments(cell, moment_window = 3L)
  expect_identical(m3$ref_exporter, m1$ref_exporter); expect_lt(m3$n_obs, m1$n_obs)
  # by hand for one exporter
  tot <- tapply(cell$value, cell$t, sum)
  s <- function(e, v) { x <- cell[cell$exporter == e, ]; y <- if (v == "lp") log(x$value / x$quantity) else log(x$value / tot[as.character(x$t)])
                        d <- unname(c(NA, diff(y))); d[c(NA, diff(x$t)) != 1] <- NA; list(t = x$t, d = d, w = .mw_win(d, x$t)) }
  k <- m3$ref_exporter; j <- 200L; if (k == j) j <- 100L
  ix <- match(s(j, "lp")$t, s(k, "lp")$t)
  dp <- s(j, "lp")$d - s(k, "lp")$d[ix]; wp <- s(j, "lp")$w - s(k, "lp")$w[ix]; ds <- s(j, "ls")$d - s(k, "ls")$d[ix]; ws <- s(j, "ls")$w - s(k, "ls")$w[ix]
  got <- m3$moments[m3$moments$exporter == j, ]; ok <- !is.na(wp) & !is.na(ws)
  expect_equal(got$t, s(j, "lp")$t[ok])
  expect_equal(got$y, (dp * wp)[ok]); expect_equal(got$x1, (ds * ws)[ok]); expect_equal(got$x2, (0.5 * (dp * ws + wp * ds))[ok])
  # the base-R branch
  f <- prepare_cell_moments; environment(f) <- list2env(list(requireNamespace = function(...) FALSE), parent = environment(prepare_cell_moments))
  b3 <- f(cell, moment_window = 3L); o <- function(x) { x <- x[order(x$exporter, x$t), c("exporter", "t", "y", "x1", "x2")]; rownames(x) <- NULL; x }
  expect_equal(o(b3$moments), o(m3$moments), ignore_attr = TRUE); expect_equal(b3$n_obs, m3$n_obs)
  b1 <- f(cell); expect_equal(o(b1$moments), o(m1$moments), ignore_attr = TRUE)
})

test_that("CLI, config, validation and the checkpoint stamp", {
  .mw_setup(); skip_if_not_installed("optparse")
  sink(tempfile()); d <- build_config(parse_cli(c("--data", tempdir()))); sink()
  expect_identical(c(d$stage1_moment_window, d$stage2_moment_window), c(1L, 3L)); expect_true(moment_window_on(d))       # patch 0182: on in Stage 2, off in Stage 1
  cfg <- .mw_cfg(); expect_identical(c(cfg$stage1_moment_window, cfg$stage2_moment_window), c(1L, 1L)); expect_false(moment_window_on(cfg))
  c3 <- .mw_cfg("--stage2-moment-window", "3"); expect_identical(c(c3$stage1_moment_window, c3$stage2_moment_window), c(1L, 3L)); expect_true(moment_window_on(c3))
  s3 <- .mw_cfg("--stage1-moment-window", "3"); expect_identical(c(s3$stage1_moment_window, s3$stage2_moment_window), c(3L, 1L)); expect_false(moment_window_on(s3))
  for (f in c("--stage1-moment-window", "--stage2-moment-window")) for (v in c("2", "5"))
    expect_error(parse_cli(c("--data", tempdir(), f, v)), paste0(f, " must be 1 or 3"), fixed = TRUE)
  for (k in c("stage1_moment_window", "stage2_moment_window")) expect_error(validate_config(utils::modifyList(cfg, setNames(list(2L), k))), paste(k, "must be 1 or 3"), fixed = TRUE)
  dt <- data.table::data.table(good = c("0101", "0102"), x = 1:2)
  absent <- cfg; absent$stage2_moment_window <- NULL
  expect_identical(.fs_cfg_stamp(cfg, dt), .fs_cfg_stamp(absent, dt)); expect_false(identical(.fs_cfg_stamp(cfg, dt), .fs_cfg_stamp(c3, dt)))
  expect_true(all(c("moment_window_on", "moment_product") %in% stage2_worker_fns))
})
