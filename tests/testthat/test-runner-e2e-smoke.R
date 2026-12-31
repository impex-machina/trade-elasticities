# ============================================================================
# test-runner-e2e-smoke.R  (patch 0121, fresh-eyes audit #8)
#
# Until this file, no test EXECUTED scripts/run_estimation.R, analysis/00_setup.R
# or scripts/build_readme.R end to end on pipeline output: the runner tests read
# its text. The runner-level defects of the last releases were all found on the
# box or in the release train -- v0.11.0's sigma_source column lost to a
# data.table shallow copy (patch 0114), 00_setup.R's Pillar-3 line after its
# rm() (patch 0115) -- where each costs a session. This test runs the whole
# chain on a small synthetic BACI directory (validation/synthetic_baci.R:
# Soderbery's model with known parameters, BACI's own file layout):
#
#   1. scripts/run_estimation.R --stage all --ncores 1 under the production
#      defaults (Stage 1, Stage 2a, a Stage-2b pass, the sigma update, the
#      refreshes, the products' sigma);
#   2. analysis/master.R on its outputs, in a scratch copy of the analysis
#      layer (it writes results/*.json and the paper's tables relative to its
#      working directory, so it must not run in the repo);
#   3. scripts/build_readme.R on the JSONs that run wrote.
#
# Assertions are structural (schema, labels, files, exit codes), not numeric,
# so platform differences in the optimizer cannot flake them. ~1-2 min on one
# core. Set TE_SKIP_E2E=1 to skip (e.g. while iterating on unrelated tests).
# ============================================================================

.e2e_root <- function() normalizePath(file.path(locate_source_dir(), ".."), winslash = "/")

.e2e_run <- function(args, wd = NULL, env = character()) {
  rs <- file.path(R.home("bin"), "Rscript")
  if (!is.null(wd)) { old <- setwd(wd); on.exit(setwd(old), add = TRUE) }
  if (length(env)) {
    nm <- sub("=.*$", "", env); val <- sub("^[^=]*=", "", env)
    prev <- Sys.getenv(nm, unset = NA)
    do.call(Sys.setenv, as.list(stats::setNames(val, nm)))
    on.exit(for (i in seq_along(nm)) if (is.na(prev[i])) Sys.unsetenv(nm[i]) else do.call(Sys.setenv, as.list(stats::setNames(prev[i], nm[i]))), add = TRUE)
  }
  out <- suppressWarnings(system2(rs, args, stdout = TRUE, stderr = TRUE))
  list(out = out, status = if (is.null(attr(out, "status"))) 0L else attr(out, "status"))
}

test_that("runner -> analysis layer -> README build run end to end on synthetic BACI (production defaults)", {
  skip_if(nzchar(Sys.getenv("TE_SKIP_E2E")), "TE_SKIP_E2E is set")
  for (p in c("data.table", "optparse", "ggplot2", "jsonlite", "glue", "openssl", "Rcpp")) skip_if_not_installed(p)
  root <- .e2e_root()
  td <- normalizePath(tempfile("te_e2e_"), winslash = "/", mustWork = FALSE); dir.create(td)
  on.exit(unlink(td, recursive = TRUE), add = TRUE)

  # --- synthetic BACI directory with known parameters ------------------------
  sb <- new.env(); sys.source(file.path(root, "validation", "synthetic_baci.R"), envir = sb)
  baci <- file.path(td, "BACI_HS92_V202601")
  truth <- sb$make_synthetic_baci_dir(baci, n_goods = 3L,
                                      countries = c(842L, 276L, 392L, 156L, 251L, 826L, 124L, 410L, 528L, 724L),
                                      years = 1995:2014, seed = 20261015L)
  expect_equal(length(list.files(baci, pattern = "^BACI_HS92_Y\\d{4}_V202601\\.csv$")), 20L)
  expect_gt(nrow(truth$gamma), 50L)

  # --- 1. the runner, production defaults ------------------------------------
  out <- file.path(td, "out"); dir.create(out)
  run <- .e2e_run(c(shQuote(file.path(root, "scripts", "run_estimation.R")), "--data", shQuote(baci),
                    "--out-dir", shQuote(out), "--ncores", "1"), wd = td)
  expect_equal(run$status, 0L, info = paste(utils::tail(run$out, 40), collapse = "\n"))
  log <- paste(run$out, collapse = "\n")
  # the header echoes the shipped configuration (v0.11.0 defaults)
  expect_match(log, "Export moment:    value | Stage-2a handoff rows: published", fixed = TRUE)
  expect_match(log, "passes: 1", fixed = TRUE)                                                       # patch 0182
  expect_match(log, "Moment window:    Stage 1 1 | Stage 2 and the sigma update 3", fixed = TRUE)
  expect_match(log, "target: one sigma for every cell; published: one per good, weight n / (n + 5.3) against the level", fixed = TRUE)
  expect_match(log, "sigma pole: fallback (c = 1 SE)", fixed = TRUE)
  expect_match(log, "THREE-STAGE ESTIMATION COMPLETE", fixed = TRUE)

  pre <- file.path(out, "baci_hs92_v202601_elast")
  f <- list(s1 = paste0(pre, "_country_hs4_feenstra_sigma.rds"), s1rich = paste0(pre, "_country_hs4_feenstra_sigma_liml.rds"),
            s2a = paste0(pre, "_regional_hs4_fixed_sigma.rds"), s2b = paste0(pre, "_country_hs4_fixed_sigma.rds"),
            s2b_sum = paste0(pre, "_country_hs4_summary.rds"), s2b_txt = paste0(pre, "_country_hs4_summary.txt"),
            level = paste0(pre, "_country_hs4_fixed_sigma_level.rds"), track = paste0(pre, "_country_hs4_sigma_track.csv"),    # patch 0181: the step that sets the products' sigma
            by_product = paste0(pre, "_country_hs4_sigma_by_product.csv"))
  for (nm in names(f)) expect_true(file.exists(f[[nm]]), info = nm)
  expect_false(any(file.exists(paste0(pre, c("_country_hs4_fs_checkpoint.rds", "_regional_hs4_fs_checkpoint.rds")))))
  # patch 0111: no run record lands in the working directory
  expect_length(list.files(td, pattern = "^baci_.*_(stage2_|fs_checkpoint)"), 0L)

  # (patch 0163) the summary's CONFIGURATION block reports what the final Stage-2b pass ran under -- the level
  # sigma as the sigma_V default, the median good-level prior as the gamma_V default and gamma start -- not
  # build_config()'s placeholders (sigma_V=2.880, gamma_V=0.690 in every summary through v0.12.0)
  stxt <- paste(readLines(f$s2b_txt, warn = FALSE), collapse = "\n")
  ulog <- data.table::fread(paste0(pre, "_country_hs4_sigma_update_passes.csv"))
  expect_false(grepl("sigma_V=2.880, gamma_V=0.690", stxt, fixed = TRUE))
  pmed <- if ("prior_median_after" %in% names(ulog) && is.finite(ulog$prior_median_after[1L])) ulog$prior_median_after[1L] else ulog$prior_median_before[1L]   # 2a2b (default since 0167): the rebuilt priors
  expect_match(stxt, sprintf("Structural defaults:  sigma_V=%.3f, gamma_V=%.3f", ulog$level_sigma[1L], pmed), fixed = TRUE)
  expect_match(stxt, sprintf("Starting value:       gamma=%.3f", pmed), fixed = TRUE)
  sprov <- readRDS(f$s2b_sum)$provenance
  expect_equal(sprov$sigma_V_default, ulog$level_sigma[1L], tolerance = 1e-9)
  expect_equal(sprov$gamma_V_default, pmed, tolerance = 1e-9)
  rtxt2 <- paste(readLines(paste0(pre, "_regional_hs4_summary.txt"), warn = FALSE), collapse = "\n")
  expect_match(rtxt2, "Structural defaults:  sigma_V=", fixed = TRUE)
  expect_false(grepl("not recorded", rtxt2, fixed = TRUE))          # Stage 2a was estimated in this run
  expect_false(grepl("sigma_V=2.880, gamma_V=0.690", rtxt2, fixed = TRUE))

  s2b <- data.table::as.data.table(readRDS(f$s2b))
  expect_setequal(names(s2b), c("importer", "exporter", "good", "sigma", "gamma", "gamma_se", "gamma_se_total",
                                "sigma_robust", "sigma_se", "dgamma_dsigma", "gamma_se_status", "gamma_exposure",
                                "gamma_shrink_wt", "ref_exporter", "opt_tariff", "opt_tariff_all", "convergence",
                                "obj_value", "tier", "avg_trade", "gamma_v_resid", "trim_reason", "sigma_source",
                                "sigma_source_stage1", "sigma_update", "sigma_stage1",   # patch 0152/0154: the sigma update is the default since patch 0155
                                "total_trade", "opt_tariff_total",   # patch 0139
                                "sigma_used_for_gamma",   # patch 0181
                                "substitution_elasticity", "demand_elasticity", "supply_elasticity", "import_share"))   # patch 0188
  expect_identical(names(s2b)[1:8], c("importer", "exporter", "good", "substitution_elasticity", "demand_elasticity", "supply_elasticity", "opt_tariff", "import_share"))
  # (patch 0188) the elasticity of demand each exporter faces, at the published sigma and the exporter's share of the importer's imports
  rcf <- data.table::as.data.table(readRDS(paste0(pre, "_country_hs4_raw_cache.rds"))); one <- s2b[c(1L, nrow(s2b))]; expect_false(anyNA(s2b$import_share))
  for (i in 1:2) { m <- rcf[as.integer(importer) == as.integer(one$importer[i]) & as.integer(good) == as.integer(one$good[i])]; expect_equal(one$import_share[i], sum(m$cusval[as.integer(m$exporter) == as.integer(one$exporter[i])]) / sum(m$cusval)) }
  expect_identical(s2b$substitution_elasticity, s2b$sigma); expect_equal(s2b$supply_elasticity, 1 / s2b$gamma); expect_equal(s2b$demand_elasticity, s2b$sigma - (s2b$sigma - 1) * s2b$import_share); expect_true(all(s2b[, sum(import_share), by = .(importer, good)]$V1 <= 1 + 1e-9))
  expect_match(log, "elasticities, medians over rows: substitution (sigma) ", fixed = TRUE); expect_match(log, "; 0 rows without an import share", fixed = TRUE)
  for (x in c(sprintf("  Values of sigma:      %d (one per product, the same for every importer and exporter)", data.table::uniqueN(s2b$good)), "what an exporter faces: sigma - (sigma - 1) x import_share", "what an importer faces: 1 / gamma", "Sigma is one number per product: an importer's sigma columns describe the")) expect_match(stxt, x, fixed = TRUE)
  expect_false(grepl("Unique sigma", stxt, fixed = TRUE)); expect_equal(readRDS(f$s2b_sum)$global$elasticities$demand_elasticity$median, median(s2b[is.na(trim_reason)]$demand_elasticity))
  pub <- s2b[is.na(trim_reason)]
  # (patch 0139) the estimator writes total_trade and opt_tariff_total natively
  expect_true(all(c("total_trade", "opt_tariff_total") %in% names(s2b)))
  ug <- new.env(); sys.source(file.path(root, "R", "utils_general.R"), envir = ug)
  est_rows <- ug$is_estimated_row(pub$tier, pub$convergence)
  c1 <- pub[est_rows][, .N, by = .(importer, good)][N >= 2L][1L]
  if (nrow(c1) && !is.na(c1$N)) {
    cc <- pub[importer == c1$importer & good == c1$good]
    e1 <- ug$is_estimated_row(cc$tier, cc$convergence)
    expect_equal(cc$opt_tariff_total[1L], ug$optimal_tariff(cc$gamma[e1], cc$sigma[e1][1L], cc$total_trade[e1]))
  }
  expect_gt(nrow(pub), 100L)
  # patch 0114: sigma_source reaches the saved table, on every row
  expect_false(anyNA(s2b$sigma_source))
  expect_true(all(s2b$sigma_source %in% c("estimated", "fallback_no_estimate", "fallback_sigma_edge", "fallback_sigma_pole",
                                          "updated_import", "updated_import_shrunk", "updated_level", "updated_product")))   # patch 0152/0154/0155/0179
  expect_true(all(s2b$sigma_source_stage1 %in% c("estimated", "fallback_no_estimate", "fallback_sigma_edge", "fallback_sigma_pole")))
  # (patch 0182) the default: one sigma per product, the same for all its importers, beside the one sigma the gammas are estimated at
  expect_true(all(s2b$sigma_source %in% c("updated_product", "updated_level"))); expect_gt(sum(s2b$sigma_source == "updated_product"), 0L)
  expect_true(all(s2b[, data.table::uniqueN(sigma), by = good]$V1 == 1L)); expect_identical(data.table::uniqueN(s2b$sigma_used_for_gamma), 1L); expect_equal(s2b$sigma_used_for_gamma[1L], ulog$level_sigma[1L])
  # every fallback row carries the one fallback sigma
  # under the shrunk update (patch 0154/0155) the one shared value is the level: fallback_* and updated_level rows carry it
  lvl <- pub[startsWith(sigma_source, "fallback_") | sigma_source == "updated_level", sigma]
  expect_equal(data.table::uniqueN(lvl), min(1L, length(lvl)))
  expect_true(all(is.na(s2b$trim_reason) | s2b$trim_reason %in% c("sigma_lo", "sigma_hi", "gamma_lo", "gamma_hi", "na_sigma_or_gamma")))
  expect_true(any(is.finite(pub$gamma_v_resid)))
  expect_true(all(pub[tier == 3L, convergence] == -1L))

  # (patch 0206) docs/own_data.md, section 4: a run's table beside the prices of its own raw cache. Three products settle nothing, so only that it runs and what it writes
  ck <- .e2e_run(c("analysis/check_elasticities.R", "--elasticities", shQuote(f$s2b), "--raw", shQuote(paste0(pre, "_country_hs4_raw_cache.rds")), "--out", shQuote(file.path(td, "check")), "--min-other-flows", "5"), wd = root)
  expect_equal(ck$status, 0L, info = paste(utils::tail(ck$out, 20), collapse = "\n")); cj <- jsonlite::fromJSON(file.path(td, "check", "check.json")); expect_identical(cj$meta$goods, 3L); expect_true(is.character(cj$supply$says) && !is.null(cj$sigma$says))
  expect_match(readLines(file.path(td, "check", "check.md"), encoding = "UTF-8")[1L], "Do prices and sales bear out these elasticities?", fixed = TRUE)

  # --- 2. the analysis layer on those outputs ---------------------------------
  work <- file.path(td, "repo"); dir.create(work)
  for (d in c("analysis", "R", "results")) {
    dir.create(file.path(work, d))
    file.copy(list.files(file.path(root, d), full.names = TRUE), file.path(work, d), recursive = TRUE)
  }
  file.copy(file.path(root, c("README.template.md", "CITATION.cff")), work)                      # patch 0210: the citation names the code's release
  dir.create(file.path(work, "docs", "methodology"), recursive = TRUE)   # 00_setup.R reads the Pillar-2/3 CSVs here
  file.copy(file.path(root, "docs", c("known_limitations_record.template.md", "codebook.template.md")), file.path(work, "docs"))   # patches 0143 and 0210: the other templates
  file.copy(list.files(file.path(root, "docs", "methodology"), pattern = "\\.csv$", full.names = TRUE),
            file.path(work, "docs", "methodology"))
  dir.create(file.path(work, "data"))
  file.copy(file.path(root, "data", "manifest.csv"), file.path(work, "data"))            # build_readme.R counts it
  dir.create(file.path(work, "paper")); file.copy(file.path(root, "paper", "exhibits.R"), file.path(work, "paper"))                         # patch 0206: master.R makes the exhibits
  dir.create(file.path(work, "docs", "results")); file.copy(file.path(root, "docs", "results", "release_preview_v0160.csv"), file.path(work, "docs", "results"))
  dv <- file.path(work, "data", "derived")
  for (s in c("stage1", "stage2a", "stage2b", "validation")) dir.create(file.path(dv, s), recursive = TRUE)
  file.copy(f$s1, file.path(dv, "stage1")); file.copy(f$s2a, file.path(dv, "stage2a"))
  file.copy(c(f$s2b_sum, f$s2b_txt), file.path(dv, "stage2b"))
  # (patch 0196) the run's table as a release publishes it since v0.17.0: the main table and its supply file, made by the release's own tool
  pub_path <- file.path("data", "derived", "stage2b", basename(f$s2b))
  sp <- .e2e_run(c(shQuote(file.path(root, "scripts", "split_supply_side.R")), "--in", shQuote(f$s2b), "--out", pub_path), wd = work)
  expect_equal(sp$status, 0L, info = paste(utils::tail(sp$out, 20), collapse = "\n"))
  ct <- new.env(); sys.source(file.path(root, "R", "country_table.R"), envir = ct); expect_identical(names(readRDS(file.path(work, pub_path))), ct$MAIN_COLUMNS)
  expect_equal(as.data.frame(ct$read_country_table(file.path(work, pub_path)))[names(s2b)], as.data.frame(s2b), ignore_attr = TRUE)
  file.copy(file.path(dirname(f$s2b), "baci_hs92_v202601_elast_country_hs4_sigma_update_passes.csv"), file.path(dv, "stage2b"))   # patch 0158: the update's pass log travels with the release
  file.copy(file.path(dirname(f$s2b), "baci_hs92_v202601_elast_country_hs4_gamma_v_refresh.csv"), file.path(dv, "stage2b"))      # patch 0168: so does the refresh log
  file.copy(c(f$track, f$by_product), file.path(dv, "stage2b"))                                                                      # patch 0182: and the products' sigma
  # (patch 0211) a run on some of the products, given what Stage 2 takes over all of them, returns the estimates of the run on all
  pubd <- file.path(td, "published"); for (s in c("stage1", "stage2a", "stage2b")) dir.create(file.path(pubd, s), recursive = TRUE); file.copy(f$s1, file.path(pubd, "stage1")); file.copy(list.files(file.path(dv, "stage2b"), full.names = TRUE), file.path(pubd, "stage2b"))
  file.copy(paste0(pre, "_regional_hs4_fixed_sigma_sigmaupd1.rds"), file.path(pubd, "stage2a", basename(f$s2a)))                      # the table that is published: Stage 2a at the solved sigma
  cp <- .e2e_run(c("scripts/check_products.R", "--data", shQuote(baci), "--out", shQuote(file.path(td, "again")), "--raw", shQuote(paste0(pre, "_country_hs4_raw_cache.rds")), "--published", shQuote(pubd), "--product-sample", "0.67", "--ncores", "1",
                   "--json", shQuote(file.path(td, "again.json")), "--md", shQuote(file.path(td, "again.md"))), wd = root)
  expect_equal(cp$status, 0L, info = paste(utils::tail(cp$out, 30), collapse = "\n")); ag <- jsonlite::fromJSON(file.path(td, "again.json"), simplifyVector = FALSE); expect_length(ag$products, 2L); expect_identical(ag$says, "AS PUBLISHED")
  for (k in names(ag$tables)) for (cl in ag$tables[[k]]$columns) { expect_gt(cl$values, 0L); expect_equal(cl$within_1pct, 1, info = paste(k, cl$column)) }
  meth <- file.path(root, "docs", "methodology")
  file.copy(file.path(meth, c("liml_validation_tier1a.csv", "liml_validation_tier1b.csv",
                              "se_calibration_mc_summary.csv", "se_calibration_mc_per_param.csv",
                              "bootstrap_se_summary.csv", "bootstrap_se_cells.csv")), file.path(dv, "validation"))
  # (patch 0130) since v0.11.1 the manifest also lists the product-level table;
  # build it from this run's Stage-2b table with the release's own tool, so the
  # table builder runs end to end too (0129's smoke run stopped at master.R's
  # completeness check because the scratch tree lacked it)
  man <- data.table::fread(file.path(work, "data", "manifest.csv"))
  prod_path <- grep("^data/derived/product/.*_product_summary\\.csv$", man$local_path, value = TRUE)   # (0138) the CSV; v0.11.2 added a Parquet twin; (0196) v0.17.0 its supply file
  if (length(prod_path)) {
    pr <- .e2e_run(c(shQuote(file.path(root, "analysis", "product_summary.R")), "--stage2b", pub_path,
                     "--table", prod_path, "--json", file.path(td, "ps.json"), "--md", file.path(td, "ps.md")), wd = work)
    expect_equal(pr$status, 0L, info = paste(utils::tail(pr$out, 20), collapse = "\n"))
    ptab <- data.table::fread(file.path(work, prod_path), colClasses = list(character = "good"))
    expect_identical(nrow(ptab), data.table::uniqueN(pub$good)); expect_false(any(grepl("gamma|supply|tariff", names(ptab)))); expect_equal(sum(ptab$n_rows), nrow(s2b))   # patch 0196
    psup <- data.table::fread(file.path(work, sub("_summary[.]csv$", "_supply_for_comparison.csv", prod_path)), colClasses = list(character = "good")); expect_identical(psup$good, ptab$good); expect_true("gamma_median" %in% names(psup))
    # (patch 0182) the product's sigma, the importers behind it and the weight of their value, from the run's own file
    bp <- data.table::fread(f$by_product, colClasses = list(character = "good")); i <- match(as.integer(ptab$good), as.integer(bp$good))
    expect_equal(ptab$sigma_median, bp$sigma[i]); expect_equal(ptab$sigma_cells, bp$n[i]); expect_equal(ptab$sigma_weight, bp$n[i] / (bp$n[i] + 5.3)); expect_false("share_cells_own_sigma" %in% names(ptab))
  }
  # (patch 0138) since v0.11.2 the manifest also lists Parquet copies: write them
  # with the release's own tool (which checks each copy against its source)
  # where nanoparquet is installed (renv.lock pins it since 2026-10-25); elsewhere
  # drop those rows from this scratch copy of the manifest, so master.R's
  # completeness check covers the files this run can stage
  pq_rows <- grepl("\\.parquet$", man$local_path)
  if (any(pq_rows)) {
    if (requireNamespace("nanoparquet", quietly = TRUE)) {
      px <- .e2e_run(shQuote(file.path(root, "scripts", "export_parquet.R")), wd = work)
      expect_equal(px$status, 0L, info = paste(utils::tail(px$out, 20), collapse = "\n"))
    } else {
      man <- man[!pq_rows]
      data.table::fwrite(man, file.path(work, "data", "manifest.csv"), quote = TRUE)
    }
  }
  # every file the manifest lists exists in the scratch tree (a new manifest row
  # must be staged here, or master.R stops)
  expect_true(all(file.exists(file.path(work, man$local_path))),
              info = paste(man$local_path[!file.exists(file.path(work, man$local_path))], collapse = ", "))

  # (patch 0204) docs/replication.md, section 2: from the run's folder to the published files in one step, the same files as staged above
  if (requireNamespace("nanoparquet", quietly = TRUE)) {
    mf <- file.path(td, "files"); mk <- .e2e_run(c("scripts/make_data_files.R", "--run", shQuote(out), "--out", shQuote(mf), "--compare", shQuote(file.path(work, "data", "derived"))), wd = root)
    expect_equal(mk$status, 0L, info = paste(utils::tail(mk$out, 20), collapse = "\n"))
    made <- sub("^data/derived/", "", man$local_path); made <- made[!startsWith(made, "validation/")]; expect_identical(made[!file.exists(file.path(mf, made))], character(0))
    said <- grep(" rows in both, ", mk$out, value = TRUE); expect_length(said, 10L); expect_true(all(grepl(", 0 only here, 0 only there; all [0-9]+ columns agree$", said[!grepl("stage2a/", said)])))
  }

  ma <- .e2e_run(file.path("analysis", "master.R"), wd = work)
  expect_equal(ma$status, 0L, info = paste(utils::tail(ma$out, 40), collapse = "\n"))
  s1j  <- jsonlite::fromJSON(file.path(work, "results", "stage1_summary.json"))
  s2bj <- jsonlite::fromJSON(file.path(work, "results", "stage2b_summary.json"))
  expect_equal(s1j$n_cells, nrow(readRDS(f$s1)))
  # (patch 0206) the paper's tables are made from the summaries this run wrote
  tb1 <- readLines(file.path(work, "paper", "exhibits", "table1.csv"), warn = FALSE, encoding = "UTF-8"); expect_true(any(tb1 %in% paste0("Markets,", c("", "\""), format(s1j$n_cells, big.mark = ","), c("", "\"")))); expect_true(file.exists(file.path(work, "paper", "exhibits.md")))
  expect_equal(s2bj$n_cells, nrow(pub))
  # patch 0121: the fallback count is the sigma_source count, not the value spike
  expect_equal(s2bj$sigma_provenance$n_fallback, sum(startsWith(pub$sigma_source, "fallback_")))   # patch 0155: an updated_* row is not a fallback
  expect_true(isTRUE(s2bj$sigma_update$present))                                                    # patch 0158: the update's block of the JSON
  expect_equal(s2bj$sigma_update$n_product, sum(pub$sigma_source == "updated_product")); expect_identical(s2bj$sigma_update$publish, "product"); expect_equal(s2bj$sigma_update$product_k, 5.3)   # patch 0182
  expect_equal(s2bj$sigma_provenance$fallback_value, s2b$sigma_used_for_gamma[1L], tolerance = 1e-9)          # the one level, not the product with the most rows
  expect_equal(s2bj$imputed$n_rows, sum(!est_rows)); expect_equal(s2bj$imputed$trade_share, pub[, sum(total_trade[!est_rows]) / sum(total_trade)], tolerance = 1e-9)
  expect_true(is.finite(s2bj$sigma_update$level_sigma) && s2bj$sigma_update$cells_profiled > 0)
  # (patch 0168) the refreshes and the rules of the final pass reach the summary; (patch 0169) under the stop
  # rule the synthetic world stops after a few, and the rule reaches the summary too
  expect_true(isTRUE(s2bj$gamma_v_refresh$present)); expect_true(s2bj$gamma_v_refresh$n_refresh %in% 1:12)
  expect_equal(s2bj$gamma_v_refresh$rule$until, 0.01); expect_equal(s2bj$gamma_v_refresh$rule$cap, 12); expect_true(isTRUE(s2bj$gamma_v_refresh$rule$met))
  expect_equal(s2bj$gamma_v_refresh$resid$n_filled, sum(is.finite(pub$gamma_v_resid)))
  expect_identical(s2bj$sigma_update$scope, "2a2b"); expect_identical(s2bj$sigma_update$unprofiled, "level")

  # --- 3. the README build on the JSONs that run wrote ------------------------
  # (patch 0182) two records of the release's 2% runs come with the release commit; until then stand-ins let the texts render
  rj <- function(n) file.path(work, "results", n); wj <- function(x, n) if (!file.exists(rj(n))) jsonlite::write_json(x, rj(n), auto_unbox = TRUE, digits = NA)
  wj(list(split = lapply(c("v0160_cfg", "v0160_period"), function(k) list(config = k, r_within = 0.4, rho_rank = 0.4))), "stage2_reliability_v0160_cfg.json")
  wj(list(trim_grid = list(curve = lapply(c("1.5", "2", "3", "off"), function(k) list(threshold = k, median_sigma = 3)))), "sigma_update_sensitivity_census_0181.json")
  psj <- file.path(td, "ps.json"); if (file.exists(psj)) file.copy(psj, rj("product_summary_census.json"), overwrite = TRUE)
  rd <- file.path(td, "README.md"); rec <- file.path(td, "known_limitations_record.md"); cb <- file.path(td, "codebook.md")   # patches 0143 and 0210
  br <- .e2e_run(shQuote(file.path(root, "scripts", "build_readme.R")), wd = work,
                 env = c(paste0("README_BUILD_OUTPUT=", rd), paste0("README_RECORD_BUILD_OUTPUT=", rec), paste0("README_CODEBOOK_BUILD_OUTPUT=", cb)))
  expect_equal(br$status, 0L, info = paste(utils::tail(br$out, 20), collapse = "\n"))
  txt <- paste(readLines(rd, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_match(txt, sprintf("Outputs cover %d HS4 products", data.table::uniqueN(pub$good)), fixed = TRUE)
  expect_false(grepl("{{", txt, fixed = TRUE))
  # (patch 0163) the build stops on a table row GitHub would cut off (status 3); it did not, and the codebook
  # (the README through patch 0209) says the standard-error columns' state from the JSON this run wrote
  ctxt <- paste(readLines(cb, warn = FALSE, encoding = "UTF-8"), collapse = "\n"); expect_false(grepl("{{", ctxt, fixed = TRUE))
  expect_match(ctxt, "**`gamma_exposure`.** Number of moment rows that involve the row's", fixed = TRUE)
  expect_match(ctxt, "So since v0.12.0 the three numbers are `NA` on every row", fixed = TRUE)
  expect_match(ctxt, "elasticity of the product, **the same for every importer** since v0.16.0", fixed = TRUE)   # patch 0182
  expect_match(ctxt, "`updated_product` on every row", fixed = TRUE)
  expect_match(ctxt, "Here the [a-z]+ met that rule")
  rtxt <- paste(readLines(rec, warn = FALSE, encoding = "UTF-8"), collapse = "\n")   # patch 0143: the record renders too
  expect_match(rtxt, "the long-form record", fixed = TRUE)
  expect_match(rtxt, "Since v0.16.0: moments without the one-off error, a ridge to match, and one \u03c3 per product", fixed = TRUE)
  expect_false(grepl("{{", rtxt, fixed = TRUE))
})
