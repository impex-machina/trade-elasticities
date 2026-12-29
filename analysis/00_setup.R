#' analysis/00_setup.R
#'
#' Shared setup for the analysis layer. Sourced into the GLOBAL environment
#' by master.R before any pillar script runs, so the objects and helpers it
#' defines are visible to 01_*.R through 07_*.R.
#'
#' Responsibilities:
#'   - load the published Stage 1 / Stage 2 outputs from data/derived/
#'   - load the published validation CSVs (pillars 2/3/4)
#'   - define a shared ggplot2 theme and the figure/table writers
#'
#' Depends on: R/dependencies.R (sourced by master.R), R/load_outputs.R
#'
#' NB: assumes data/derived/ is already populated (master.R calls
#' verify_manifest_complete() before sourcing this). Run
#' scripts/download_outputs.R first if needed.

library(ggplot2)

# --- shared paths ----------------------------------------------------------
DERIVED      <- "data/derived"
DERIVED_S1   <- file.path(DERIVED, "stage1")
DERIVED_S2A  <- file.path(DERIVED, "stage2a")
DERIVED_S2B  <- file.path(DERIVED, "stage2b")
DERIVED_VAL  <- file.path(DERIVED, "validation")

# OUTPUT_DIR is set by master.R; fall back if 00_setup.R is sourced directly.
if (!exists("OUTPUT_DIR")) OUTPUT_DIR <- "analysis/figures"

# --- shared theme ----------------------------------------------------------
theme_paper <- function(base_size = 11) {
  theme_minimal(base_size = base_size) +
    theme(
      panel.grid.minor = element_blank(),
      plot.title       = element_text(face = "bold"),
      legend.position  = "bottom"
    )
}
theme_set(theme_paper())

# --- figure / table writers ------------------------------------------------
# Every pillar script writes figures and tables through these so paths and
# formats stay consistent and master's run log can find them.
save_figure <- function(plot, name, width = 6.5, height = 4.5) {
  path <- file.path(OUTPUT_DIR, paste0(name, ".pdf"))
  ggplot2::ggsave(path, plot, width = width, height = height)
  invisible(path)
}
save_table <- function(x, name) {
  path <- file.path(OUTPUT_DIR, "tables", paste0(name, ".csv"))
  data.table::fwrite(x, path)
  invisible(path)
}

# --- load published outputs ------------------------------------------------
# Pillar 1 (empirical core). Loaded once; pillar-1 scripts read these objects.
stage1 <- readRDS(file.path(
  DERIVED_S1, "baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds"))
# (patch 0196) since v0.17.0 the country table is published in two files, the main table and its supply side; here they are one again
source(file.path("R", "country_table.R"))
stage2b <- read_country_table(file.path(
  DERIVED_S2B, "baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds"))

# (patch 0093) a table produced under --stage2-trim-action flag carries its
# trimmed rows with trim_reason set; every pillar reads the published rows
# (trim_reason NA), as the pipeline's own statistics do. The flagged rows
# are kept aside in stage2b_flagged for a diagnostic that wants them.
stage2b_flagged <- if ("trim_reason" %in% names(stage2b)) stage2b[!is.na(trim_reason)] else stage2b[0L]
if ("trim_reason" %in% names(stage2b)) stage2b <- stage2b[is.na(trim_reason)]

message("00_setup.R: loaded stage1 (", nrow(stage1), " rows) and ",
        "stage2b (", nrow(stage2b), " published rows; ", nrow(stage2b_flagged), " flagged trimmed rows kept aside)")

# --- emit summaries for README build artifact ------------------------------
# Architecture: README.md is a generated build artifact. Numbers flow through
# results/*.json (this script) -> build_readme.R (TODO) -> README.md, with a
# CI diff-check between the regeneration and the committed README as the
# lock that prevents prose drifting from data. Full design doc will live at
# docs/methodology/build_readme.md once build_readme.R lands.
#
# Conventions enforced here:
#   - numbers stored at FULL PRECISION (digits = NA); formatting at render
#   - counts emitted as raw numerator/denominator pairs (not pre-divided
#     rates) so denominators are explicit in the JSON and CI can detect
#     drift in either independently
#
# Stock-Yogo: stockyogo_pass is a per-cell logical in stage1 (TRUE = passes
# weak-IV screen, FALSE = fails, NA = not evaluated). The headline fail rate
# (sy_fails / sy_evaluated) excludes NA-status cells from the denominator.
# v0.4.0 adds the G&S-protocol counterparts (sy_pass_gs25 / sargan_passes /
# gs_both_passes, each with an *_evaluated denominator), same convention.

if (!dir.exists("results")) dir.create("results", recursive = TRUE)

emit_json <- function(obj, name) {
  path <- file.path("results", paste0(name, ".json"))
  jsonlite::write_json(obj, path,
                       auto_unbox = TRUE, pretty = TRUE, digits = NA)
  invisible(path)
}

stage1_summary <- list(
  # (patch 0109) the Stage-1 sigma cap the table was estimated under (the
  # value on its sigma_capped cells; 10 through v0.8.3, 50 since v0.9.0), so
  # the README can compare Pillar 2's capture cap with the shipped one.
  sigma_cap    = if ("sigma_capped" %in% names(stage1) && any(stage1$sigma_capped %in% TRUE))
                   round(max(stage1$sigma[stage1$sigma_capped %in% TRUE], na.rm = TRUE)) else NA_real_,
  n_cells      = nrow(stage1),
  n_products   = data.table::uniqueN(stage1$good),
  n_importers  = data.table::uniqueN(stage1$importer),
  sy_fails     = sum(!stage1$stockyogo_pass, na.rm = TRUE),
  sy_evaluated = sum(!is.na(stage1$stockyogo_pass)),
  # G&S (2024) protocol columns (v0.4.0+): SY pass at the 0.25
  # maximal-size rule of thumb, Sargan pass (conventional p > 0.2), and
  # the joint pass-both flag.
  sy_pass_gs25      = sum(stage1$stockyogo_pass_gs25, na.rm = TRUE),
  sy_gs25_evaluated = sum(!is.na(stage1$stockyogo_pass_gs25)),
  sargan_passes     = sum(stage1$sargan_pass, na.rm = TRUE),
  sargan_evaluated  = sum(!is.na(stage1$sargan_pass)),
  gs_both_passes    = sum(stage1$gs_pass_both, na.rm = TRUE),
  gs_both_evaluated = sum(!is.na(stage1$gs_pass_both))
)

# adjust x final_source cross-tab is the routing-structure source of truth.
# Empirical finding: adjust == 0 <-> final_source == "hliml" (zero leakage);
# adjust in {1, 4, 5} <-> final_source == "step2_weighted"; NA on both sides
# is the pre-HLIML-discard universe (cells dropped before estimation by
# thin-panel / prep-thin / fail_too_few_exporters / all_inversions_failed
# gates).
#
# Code-to-label mapping (from R/liml_estimator.R lines 1041-1094, the
# feasibility-adjustment block):
#   adjust == 0: HLIML admissible (sigma > 1, omega > 0, both under caps)
#   adjust == 1: HLIML failed, Step 2 sigma admissible
#   adjust == 2: HLIML failed, Step 2 omega admissible but sigma not
#                (unreachable, like 3 -- patch 0062: a capped Step-2 sigma is
#                overwritten to 4, an NA sigma implies an NA omega; always 0)
#   adjust == 3: omega defensively floored to 0.0001 when < 0
#                (zero cells in current data; comment says "shouldn't reach")
#   adjust == 4: Step 2 sigma exceeded sigma_start_cap, clamped to cap
#   adjust == 5: Step 2 omega exceeded omega_start_cap, clamped to cap
#   adjust == 6: boundary HLIML on the omega floor   (v0.6.0, patch 0031;
#   adjust == 7: boundary HLIML at the sigma cap       final_source ==
#   adjust == 8: boundary HLIML at the omega cap       "hliml_boundary";
#                routed only where the closed form AND Step 2 both failed)
#
# Codes 4 and 5 are SUB-CASES of Step 2 fallback (cells that fell to Step 2
# and then produced a value clamped at a cap, not an estimate). The README
# currently presents Step 2 and clamping as parallel categories ("majority
# Step 2, small share clamped"); the data is hierarchical. routing_summary
# below emits the labeled aggregates so prose can be made precise.
xt <- function(adjust_val, fs_val) {
  adjust_match <- if (is.na(adjust_val)) is.na(stage1$adjust)
                  else !is.na(stage1$adjust) & stage1$adjust == adjust_val
  fs_match     <- if (is.na(fs_val))     is.na(stage1$final_source)
                  else !is.na(stage1$final_source) & stage1$final_source == fs_val
  sum(adjust_match & fs_match)
}
stage1_summary$adjust_x_final_source <- list(
  code_0           = list(hliml = xt(0,  "hliml"),
                          step2_weighted = xt(0,  "step2_weighted"),
                          pre_discard    = xt(0,  NA)),
  code_1           = list(hliml = xt(1,  "hliml"),
                          step2_weighted = xt(1,  "step2_weighted"),
                          pre_discard    = xt(1,  NA)),
  code_4           = list(hliml = xt(4,  "hliml"),
                          step2_weighted = xt(4,  "step2_weighted"),
                          pre_discard    = xt(4,  NA)),
  code_5           = list(hliml = xt(5,  "hliml"),
                          step2_weighted = xt(5,  "step2_weighted"),
                          pre_discard    = xt(5,  NA)),
  code_6_8_boundary = list(hliml_boundary = sum(!is.na(stage1$adjust) & stage1$adjust %in% c(6L, 7L, 8L) &
                                                 !is.na(stage1$final_source) & stage1$final_source == "hliml_boundary"),
                           other          = sum(!is.na(stage1$adjust) & stage1$adjust %in% c(6L, 7L, 8L) &
                                                 !(!is.na(stage1$final_source) & stage1$final_source == "hliml_boundary"))),
  code_pre_discard = list(hliml = xt(NA, "hliml"),
                          step2_weighted = xt(NA, "step2_weighted"),
                          pre_discard    = xt(NA, NA))
)
rm(xt)

# routing_summary: labeled aggregates over the adjust codes. The ten
# primary fields are mutually exclusive and sum to nrow(stage1); step2_total
# and clamped_total are derived aggregates over subsets of those primaries.
# Field semantics are pinned in the comment block above; here we just count.
stage1_summary$routing_summary <- list(
  hliml_interior        = sum(stage1$adjust == 0L, na.rm = TRUE),
  step2_clean           = sum(stage1$adjust == 1L, na.rm = TRUE),
  step2_omega_only      = sum(stage1$adjust == 2L, na.rm = TRUE),   # always 0: code 2 is unreachable (patch 0062)
  omega_negative_floor  = sum(stage1$adjust == 3L, na.rm = TRUE),   # always 0: code 3 is unreachable (ledger A8)
  clamped_at_sigma_cap  = sum(stage1$adjust == 4L, na.rm = TRUE),
  clamped_at_omega_cap  = sum(stage1$adjust == 5L, na.rm = TRUE),
  boundary_omega_floor  = sum(stage1$adjust == 6L, na.rm = TRUE),   # v0.6.0 (patch 0031)
  boundary_sigma_cap    = sum(stage1$adjust == 7L, na.rm = TRUE),
  boundary_omega_cap    = sum(stage1$adjust == 8L, na.rm = TRUE),
  boundary_total        = sum(stage1$adjust %in% c(6L, 7L, 8L), na.rm = TRUE),
  pre_discard           = sum(is.na(stage1$adjust)),
  # Derived aggregates (sums over subsets of the seven primaries above):
  step2_total           = sum(stage1$adjust %in% c(1L, 2L, 3L, 4L, 5L), na.rm = TRUE),
  clamped_total         = sum(stage1$adjust %in% c(4L, 5L), na.rm = TRUE)
)
# Reconciliation: the ten primary (mutually-exclusive) categories must
# sum to nrow(stage1). Loud-fails if a future estimator run adds a new
# adjust code not covered here.
stopifnot(
  with(stage1_summary$routing_summary,
       hliml_interior + step2_clean + step2_omega_only +
       omega_negative_floor + clamped_at_sigma_cap + clamped_at_omega_cap +
       boundary_omega_floor + boundary_sigma_cap + boundary_omega_cap +
       pre_discard) == nrow(stage1)
)

# B3 / flooring transparency: share of cells whose export-supply parameter
# omega was clamped to its lower admissibility floor (1e-4) rather than
# estimated at an interior point. invert_structural() floors omega *before* the
# feasibility-adjustment block assigns `adjust`, so floored cells read as
# adjust 0/1 and are invisible in routing_summary above; counting omega at the
# floor is the only way to size it from the current output. (The forthcoming
# omega_floored column makes this directly filterable once the estimator is
# re-run.) Backs the root-README flooring bullet's quantified omega-floor share.
stage1_summary$omega_floor <- list(
  n_floor     = sum(stage1$omega <= 1e-4, na.rm = TRUE),
  denominator = nrow(stage1),
  # patch 0047: split the floor by provenance. Under the v0.7.0 default
  # (negative-omega = reject) essentially the whole floor is the constrained
  # omega_floor EDGE (adjust 6, the genuine omega -> 0 end); under the v0.6.1
  # rule ~80% of it was beyond-omega=Inf points clamped to the wrong end.
  n_floor_boundary_edge = sum(stage1$omega <= 1e-4 & stage1$adjust == 6L, na.rm = TRUE),
  n_floor_other         = sum(stage1$omega <= 1e-4 & !(stage1$adjust %in% 6L), na.rm = TRUE)
)

# negative_omega (patch 0047 / v0.7.0): the rule the run used and the three
# populations it creates. Columns are absent from pre-0046 tables; every count
# degrades to the v0.6.1 reading (rule "floor", corner 0) rather than failing.
has_col <- function(nm) nm %in% names(stage1)
neg_rule <- if (has_col("hliml_negative_omega")) {
  r <- unique(stats::na.omit(stage1$hliml_negative_omega)); if (length(r) == 1L) r else paste(r, collapse = "+")
} else "floor"
# edge_se (patch 0051): the SE rule the run used for boundary optima and its
# outcome; absent on tables shipped before v0.7.1 -> "none".
edge_rule <- if (has_col("edge_se_method")) {
  r <- unique(stats::na.omit(stage1$edge_se_method)); if (length(r) == 1L) r else paste(r, collapse = "+")
} else "none"
bd_ok <- stage1$status == "ok" & stage1$final_source == "hliml_boundary"
stage1_summary$edge_se <- list(
  method = edge_rule,
  n_boundary = sum(bd_ok),
  # any edge SE: sigma on the omega edges, omega on the sigma_cap edge
  # (patch 0055: the previous sigma_se-only count left out the 7,026
  # sigma-cap cells whose free coordinate is omega)
  n_boundary_with_se = sum(bd_ok & (is.finite(stage1$sigma_se) | is.finite(stage1$omega_se))),
  n_boundary_with_sigma_se = sum(bd_ok & is.finite(stage1$sigma_se)),
  n_boundary_status_fail = if (has_col("edge_se_status"))
    sum(bd_ok & !is.na(stage1$edge_se_status) & stage1$edge_se_status != "ok") else 0L,
  share_ok_with_sigma_se = mean(is.finite(stage1$sigma_se[stage1$status == "ok"]))
)

# step2_vce (patch 0064): the sandwich behind the Step-2 SEs (patch 0061) and
# the relative-SE footing of the three branches. Absent on tables shipped
# before v0.7.3 -> "legacy" (the OLS meat those tables carry).
step2_rule <- if (has_col("step2_vce_method")) {
  r <- unique(stats::na.omit(stage1$step2_vce_method)); if (length(r) == 1L) r else paste(r, collapse = "+")
} else "legacy"
.ok1 <- stage1$status == "ok"
.rel_se <- function(route) {
  sel <- .ok1 & stage1$final_source %in% route & is.finite(stage1$sigma_se) & is.finite(stage1$sigma) & stage1$sigma > 0
  if (!any(sel)) return(NA_real_)
  stats::median(stage1$sigma_se[sel] / stage1$sigma[sel])
}
stage1_summary$step2_vce <- list(
  method = step2_rule,
  n_step2 = sum(.ok1 & stage1$final_source %in% "step2_weighted"),
  n_step2_with_sigma_se = sum(.ok1 & stage1$final_source %in% "step2_weighted" & is.finite(stage1$sigma_se)),
  rel_se_median_step2    = .rel_se("step2_weighted"),
  rel_se_median_hliml    = .rel_se("hliml"),
  rel_se_median_boundary = .rel_se("hliml_boundary")
)
rm(.ok1, .rel_se)

stage1_summary$negative_omega <- list(
  rule = neg_rule,
  # closed-form points that were beyond omega = +Inf yet shipped as INTERIOR
  # HLIML with a floored omega (the v0.6.1 defect; 36,914 there, 0 under reject)
  n_cf_beyond_inf_interior = if (has_col("hliml_cf_inversion"))
    sum(stage1$status == "ok" & stage1$final_source == "hliml" &
        stage1$hliml_cf_inversion %in% "constraint_violated") else NA_integer_,
  # Step-2 sigma with no admissible omega and no usable edge
  n_sigma_without_omega = sum(stage1$status == "ok" & stage1$final_source == "step2_weighted" &
                              is.na(stage1$omega)),
  # floor-edge optima reached from a beyond-Inf point (the opposite corner)
  # the column exists from patch 0047; on a table estimated before it the
  # flag reconstructs exactly from its provenance definition (same rule as
  # scripts/patch_stage1_boundary_corner.R and the estimator)
  n_boundary_corner = if (has_col("boundary_corner")) sum(stage1$boundary_corner %in% TRUE)
    else if (has_col("hliml_boundary_edge") && has_col("hliml_cf_inversion"))
      sum(stage1$final_source %in% "hliml_boundary" & stage1$hliml_boundary_edge %in% "omega_floor" &
          stage1$hliml_cf_inversion %in% "constraint_violated")
    else 0L,
  denominator = nrow(stage1)
)

# status breakdown: five headline categories with prose stakes, plus two
# grouped tails (prep_thin_total, thin_panel_total) covering the long tail
# of pre-HLIML discards. The methodology doc can recover finer granularity
# from the rds; the README never references individual thin_panel codes.
stage1_summary$status_breakdown <- list(
  ok                                        = sum(stage1$status == "ok"),
  all_inversions_failed                     = sum(stage1$status == "all_inversions_failed"),
  fail_too_few_exporters                    = sum(stage1$status == "fail_too_few_exporters"),
  step1_fail_singular_QWW                   = sum(stage1$status == "step1_fail_singular_QWW"),
  step2_fail_singular_QWW_fellback_to_step1 = sum(stage1$status == "step2_fail_singular_QWW_fellback_to_step1"),
  prep_thin_total                           = sum(startsWith(stage1$status, "prep_thin_n")),
  thin_panel_total                          = sum(startsWith(stage1$status, "thin_panel_"))
)
# Reconciliation check (script-side, not asserted): the seven counts above
# must sum to nrow(stage1). Failing this would mean the status column gained
# a category not covered here.
stopifnot(sum(unlist(stage1_summary$status_breakdown)) == nrow(stage1))

# provenance_rates: the specific rates the README quotes (or alludes to),
# each as numerator/denominator so the template can render either as
# percentage or as raw fraction, and CI can detect drift in either.
# Derivations:
#   interior_full_universe        = adjust==0 cells / nrow(stage1)
#                                 = final_source=="hliml" / nrow(stage1)  [equivalent per B3]
#   interior_conditional_on_ok    = same numerator / status=="ok" cells
#   step2_full_universe           = adjust in {1,4,5} / nrow(stage1)
#                                 = final_source=="step2_weighted" / nrow(stage1)
n_interior <- sum(stage1$adjust == 0, na.rm = TRUE)
n_step2    <- sum(stage1$adjust %in% c(1L, 4L, 5L), na.rm = TRUE)
n_status_ok <- stage1_summary$status_breakdown$ok
stage1_summary$provenance_rates <- list(
  interior_full_universe     = list(numerator = n_interior, denominator = nrow(stage1)),
  interior_conditional_on_ok = list(numerator = n_interior, denominator = n_status_ok),
  step2_full_universe        = list(numerator = n_step2,    denominator = nrow(stage1))
)
rm(n_interior, n_step2, n_status_ok)

stage2b_dt <- stage2b[!is.na(sigma) & !is.na(gamma)]
stage2b_summary <- list(
  n_cells      = nrow(stage2b_dt),
  n_trim_flagged = nrow(stage2b_flagged),   # patch 0093
  n_importers  = data.table::uniqueN(stage2b_dt$importer),
  n_exporters  = data.table::uniqueN(stage2b_dt$exporter),
  # (patch 0188) the sigmas the table holds: one per product since v0.16.0, one per importer x product before
  n_sigma      = if (stage2b_dt[, uniqueN(sigma), by = good][, all(V1 == 1L)]) uniqueN(stage2b_dt$good) else nrow(unique(stage2b_dt[, .(importer, good)])),
  sigma_median = median(stage2b_dt$sigma),
  sigma_q25    = as.numeric(quantile(stage2b_dt$sigma, 0.25)),
  sigma_q75    = as.numeric(quantile(stage2b_dt$sigma, 0.75)),
  gamma_median = median(stage2b_dt$gamma),
  gamma_q25    = as.numeric(quantile(stage2b_dt$gamma, 0.25)),
  gamma_q75    = as.numeric(quantile(stage2b_dt$gamma, 0.75))
)

# --- Hardened limitation figures -------------------------------------------
# Back specific numbers in the README's `sigma` column note and the
# "Known limitations" bullets. All computed from the published Stage 2b
# table so the prose stays locked to the data via build_readme.R's req().
#
# (a) sigma provenance. Stage 2b assigns each cell either a cell-specific
# sigma from the Stage 1 lookup, or — where Stage 1 produced no admissible
# sigma — the GLOBAL-MEDIAN fallback broadcast as a single constant
# (run_estimation.R: median of sigma over sigma>1 & convergence==0). The
# sigma cap (10) is the other constant. Neither is flagged in the Stage 2b
# schema, so we identify them as the two value spikes: the cap is exactly 10;
# the fallback is the most-common NON-cap sigma (one value shared across a
# large block of cells, where genuine cell-specific estimates do not repeat).
# (patch 0090) The cap is read from the Stage-1 table -- the largest sigma on a
# sigma_capped cell (10 through v0.8.3, 50 since v0.9.0) -- not from the
# Stage-2b table: under --stage2-sigma-edge fallback (v0.9.0) no published
# sigma sits at the cap, so max(stage2b_dt$sigma) was just the largest
# estimated sigma and n_cap counted that one cell's rows. n_cap now counts the
# rows at the cap (within the 1e-3 flag tolerance of boundary_flags()), which
# is 0 under the edge rule and the cap spike through v0.8.3.
sigma_cap_value <- if ("sigma_capped" %in% names(stage1) && any(stage1$sigma_capped %in% TRUE))
  max(stage1$sigma[stage1$sigma_capped %in% TRUE], na.rm = TRUE) else max(stage2b_dt$sigma, na.rm = TRUE)
.sig_spikes <- stage2b_dt[sigma < sigma_cap_value - 1e-3, .N, by = sigma][order(-N)]
sigma_fallback_value <- .sig_spikes$sigma[1]
# (patch 0182) With one sigma per product (v0.16.0 on) the most common value is the product with the most rows. The one
# level is then the sigma the passes ran at, the same on every row, in sigma_used_for_gamma (patch 0188; sigma_gamma in v0.16.0).
.sg_col <- intersect(c("sigma_used_for_gamma", "sigma_gamma"), names(stage2b_dt))
if (length(.sg_col) && "sigma_source" %in% names(stage2b_dt) && any(stage2b_dt$sigma_source %in% "updated_product") &&
    data.table::uniqueN(stage2b_dt[[.sg_col[1L]]]) == 1L) sigma_fallback_value <- stage2b_dt[[.sg_col[1L]]][1]
stopifnot(sigma_fallback_value > 1, sigma_fallback_value < sigma_cap_value)
# (patch 0121) n_fallback from the sigma_source column where the table has it
# (v0.10.1+): the value spike also counts the rows of an ESTIMATED cell whose
# sigma equals the fallback, which happens whenever the clean set has an odd
# number of cells (the fallback is their median, i.e. one cell's own sigma) --
# on the synthetic end-to-end run 134 rows against 121 true fallback rows. On
# the shipped v0.11.0 table the two counts agree (2,785,416; even clean set).
.n_fb <- if ("sigma_source" %in% names(stage2b_dt) && !anyNA(stage2b_dt$sigma_source))
  sum(stage2b_dt$sigma_source != "estimated") - sum(startsWith(stage2b_dt$sigma_source, "updated_")) else sum(stage2b_dt$sigma == sigma_fallback_value)   # patch 0152/0155: an updated_* row (--stage2-sigma-update) is not a fallback
stage2b_summary$sigma_provenance <- list(
  fallback_value = sigma_fallback_value,
  n_fallback     = .n_fb,
  n_cap          = sum(stage2b_dt$sigma >= sigma_cap_value - 1e-3),   # patch 0090
  denominator    = nrow(stage2b_dt)
)
rm(.sig_spikes, sigma_cap_value, sigma_fallback_value, .n_fb)

# (patch 0158) the sigma update (patches 0152-0155; the default since v0.12.0):
# the published-row census by sigma_source, and the update's parameters from
# the run's _sigma_update_passes.csv when the release carries it beside the
# table under data/derived/stage2b/ (NA otherwise; the README helpers print
# "n/a" for a table that predates the update).
.su_src <- if ("sigma_source" %in% names(stage2b_dt)) stage2b_dt$sigma_source else rep("estimated", nrow(stage2b_dt))
.su_log <- file.path(DERIVED_S2B, "baci_hs92_v202601_elast_country_hs4_sigma_update_passes.csv")
.su <- if (file.exists(.su_log)) { u <- data.table::fread(.su_log); as.list(u[which.max(u$update_pass), ]) } else list()
.by_product <- any(c("sigma_used_for_gamma", "sigma_gamma") %in% names(stage2b_dt)) && any(.su_src %in% "updated_product")   # patch 0182
.tk_f <- file.path(DERIVED_S2B, "baci_hs92_v202601_elast_country_hs4_sigma_track.csv")        # the step that set the products' sigma
.tk <- if (.by_product && file.exists(.tk_f)) { u <- data.table::fread(.tk_f); as.list(u[nrow(u), ]) } else list()
if (.by_product && !length(.tk)) stop("the table carries one sigma per product: put the run's _sigma_track.csv beside it under data/derived/stage2b/")
.g <- function(k) { v <- .su[[k]]; if (is.null(v) || length(v) != 1L || !is.finite(suppressWarnings(as.numeric(v)))) NA_real_ else as.numeric(v) }
.gs <- function(k) { v <- .su[[k]]; if (is.null(v) || length(v) != 1L || is.na(v)) NA_character_ else as.character(v) }   # patch 0168
stage2b_summary$sigma_update <- list(
  present        = any(startsWith(.su_src, "updated_")),
  n_shrunk       = sum(.su_src == "updated_import_shrunk"),
  n_unshrunk     = sum(.su_src == "updated_import"),
  n_level        = sum(.su_src == "updated_level"),
  n_product      = sum(.su_src == "updated_product"),   # patch 0179: one sigma per good
  n_stage1       = sum(.su_src == "estimated"),
  n_fallback     = sum(startsWith(.su_src, "fallback_")),
  denominator    = nrow(stage2b_dt),
  cells_profiled = .g("cells_profiled"), cells_updated = .g("cells_updated"),
  at_floor = .g("at_floor"), at_cap = .g("at_cap"), level_sigma = .g("level_sigma"),
  shrink_b_half = .g("shrink_b_half"), shrink_b_full = .g("shrink_b_full"),
  # (patch 0168) the rules the final pass ran under (pass-log columns of patches 0161 and 0167; NA in
  # a log that predates them): the scope, the Stage-2a priors' median before and after the 2a2b
  # re-run, the unprofiled-cell rule and how many cells it set to the level, the sigma tail of the trim
  scope = .gs("scope"), prior_median_before = .g("prior_median_before"), prior_median_after = .g("prior_median_after"),
  stage2a_rows = .g("stage2a_rows"), unprofiled = .gs("unprofiled"), cells_unprofiled_level = .g("cells_unprofiled_level"),
  trim_sigma_tail = .gs("trim_sigma_tail"),
  # (patch 0179) what the solved sigmas were pulled toward (NA in a log that predates it: one per cell)
  target = .gs("sigma_target"), product_k = .g("sigma_product_k"), products_own = .g("products_own"),
  product_sigma_p10 = .g("product_sigma_p10"), product_sigma_p50 = .g("product_sigma_p50"), product_sigma_p90 = .g("product_sigma_p90"),
  # (patch 0182) how the moments were built and how many passes came before the update
  moment_window = .g("moment_window"), gamma_v_passes = .g("gamma_v_passes")
)
# (patch 0182) the finished table's sigma where it is not the passes' own: one per product, from the run's _sigma_track.csv
.t <- function(k) { v <- suppressWarnings(as.numeric(.tk[[k]])); if (length(v) != 1L || !is.finite(v)) NA_real_ else v }
stage2b_summary$sigma_update$publish <- if (.by_product) "product" else "passes"
if (.by_product) for (.k in c(product_k = "sigma_product_k", products_own = "products_own", product_weight_p50 = "product_weight_p50",
                              product_sigma_p10 = "product_sigma_p10", product_sigma_p50 = "product_sigma_p50", product_sigma_p90 = "product_sigma_p90"))
  stage2b_summary$sigma_update[[sub("^sigma_product_k$", "product_k", .k)]] <- .t(.k)
rm(.su_src, .su_log, .su, .g, .gs, .tk_f, .tk, .t, .by_product); if (exists(".k")) rm(.k)

# (patch 0168) the gamma_V refreshes after the update (patch 0165; one by default in patch 0167, two
# in 0168, until a stop rule since 0169) and the published gamma's own distance from its gamma_V fixed point: the run's
# _gamma_v_refresh.csv, which the release carries beside the table since v0.13.0 (no steps
# otherwise), and gamma_v_resid over the published rows -- since v0.13.0 the last refresh's step,
# through v0.12.1 pass 3 against pass 2 at the Stage-1 sigma.
.gr_log <- file.path(DERIVED_S2B, "baci_hs92_v202601_elast_country_hs4_gamma_v_refresh.csv")
.gr <- if (file.exists(.gr_log)) data.table::fread(.gr_log) else data.table::data.table()
if (nrow(.gr) && "refresh" %in% names(.gr)) data.table::setorderv(.gr, "refresh")   # patch 0169: in refresh order
.gr_num <- function(z, k) { v <- if (k %in% names(z)) suppressWarnings(as.numeric(z[[k]])) else NA_real_; if (length(v) != 1L || !is.finite(v)) NA_real_ else v }
.gr_steps <- lapply(seq_len(nrow(.gr)), function(i) {
  z <- .gr[i]
  list(refresh = .gr_num(z, "refresh"), rows = .gr_num(z, "rows"), abs_dlng_p50 = .gr_num(z, "abs_dlng_p50"),
       abs_dlng_p90 = .gr_num(z, "abs_dlng_p90"), abs_dlng_p99 = .gr_num(z, "abs_dlng_p99"),
       share_rows_gt_1pct = .gr_num(z, "share_rows_gt_1pct"), cells = .gr_num(z, "cells"),
       share_cells_tariff_gt_1pct = .gr_num(z, "share_cells_tariff_gt_1pct"))
})
.gvr <- if ("gamma_v_resid" %in% names(stage2b_dt)) stage2b_dt$gamma_v_resid else numeric(0)
.gvr <- .gvr[is.finite(.gvr)]
.gq <- function(p) if (length(.gvr)) unname(stats::quantile(.gvr, p)) else NA_real_
stage2b_summary$gamma_v_refresh <- list(
  present = length(.gr_steps) > 0L, n_refresh = length(.gr_steps), steps = .gr_steps,
  resid = list(n_filled = length(.gvr), denominator = nrow(stage2b_dt), p50 = .gq(0.5), p90 = .gq(0.9), p99 = .gq(0.99),
               max = if (length(.gvr)) max(.gvr) else NA_real_, share_lt_1e2 = if (length(.gvr)) mean(.gvr < 1e-2) else NA_real_)
)
# (patch 0169) the stop rule the refreshes ran under -- the log's until / cap / rule_met columns since
# patch 0169 (absent before): the tolerance, the cap, and whether the last refresh met the rule
if (nrow(.gr) && all(c("until", "cap", "rule_met") %in% names(.gr))) {
  .gl <- .gr[nrow(.gr)]
  stage2b_summary$gamma_v_refresh$rule <- list(until = .gr_num(.gl, "until"), cap = .gr_num(.gl, "cap"),
                                               met = isTRUE(as.logical(.gl$rule_met)))
  rm(.gl)
}
# (patch 0170) damping: the log's damp column (absent before patch 0170 = undamped). Recorded only when
# some refresh was damped: the weight, the first damped refresh, and how many were damped
if (nrow(.gr) && "damp" %in% names(.gr)) {
  .gd <- suppressWarnings(as.numeric(.gr$damp))
  if (any(is.finite(.gd) & .gd < 1)) {
    .gi <- which(is.finite(.gd) & .gd < 1)
    stage2b_summary$gamma_v_refresh$damping <- list(weight = .gd[.gi[1L]], from = .gr_num(.gr[.gi[1L]], "refresh"), n_damped = length(.gi))
    rm(.gi)
  }
  rm(.gd)
}
# (patch 0172) the sticky lookup: the log's sticky / carried_rows columns (absent before patch 0172 = never
# sticky). Recorded only when some refresh ran sticky: the first, how many, and the rows the last one kept
if (nrow(.gr) && "sticky" %in% names(.gr)) {
  .gs <- as.logical(.gr$sticky)
  if (any(.gs %in% TRUE)) {
    .gi <- which(.gs %in% TRUE)
    stage2b_summary$gamma_v_refresh$sticky <- list(from = .gr_num(.gr[.gi[1L]], "refresh"), n_sticky = length(.gi),
                                                    carried_last = if ("carried_rows" %in% names(.gr)) .gr_num(.gr[nrow(.gr)], "carried_rows") else NA_real_)
    rm(.gi)
  }
  rm(.gs)
}
rm(.gr_log, .gr, .gr_num, .gr_steps, .gvr, .gq)

# (patch 0182) the rows that are the product's prior rather than an estimate, by number and by trade: under the annual x
# three-year moments an exporter needs four years in a row, so there are more of them, and most trade little
.imp <- !is_estimated_row(stage2b_dt$tier, stage2b_dt$convergence)
.tt <- if ("total_trade" %in% names(stage2b_dt)) stage2b_dt$total_trade else stage2b_dt$avg_trade
stage2b_summary$imputed <- list(n_rows = sum(.imp), denominator = length(.imp), trade_share = sum(.tt[.imp], na.rm = TRUE) / sum(.tt, na.rm = TRUE))
rm(.imp, .tt)
# (patch 0182) the two optimal tariffs over cells
if ("opt_tariff_total" %in% names(stage2b_dt)) {
  .tc <- unique(stage2b_dt[is.finite(opt_tariff) & is.finite(opt_tariff_total), .(importer, good, opt_tariff, opt_tariff_total)])
  stage2b_summary$tariff_cells <- list(cells = nrow(.tc), median = median(.tc$opt_tariff), median_total = median(.tc$opt_tariff_total))
  rm(.tc)
}

# (b) published-gamma floor. Stage 2b floors gamma at 0 for both the J
# exporters and the reference exporter (estimate_cell_fixed_sigma.R:
# gamma_j_hat <- pmax(d_hat[2:(J+1)], 0); gamma_k_hat <- max(d_hat[1], 0)),
# so all published gamma >= 0 and the floor is gamma == 0. This is the
# published-side counterpart to the Stage 1 omega flooring; Stage 2 shrinkage
# toward good-level priors lifts most floored mass, so this share is much
# smaller than the Stage 1 omega-floor share documented in
# docs/methodology/stage1_README.md.
stage2b_summary$gamma_floor <- list(
  n_floor     = sum(stage2b_dt$gamma <= 0),
  denominator = nrow(stage2b_dt)
)

# (c) gamma_se status composition. gamma_se is conditional on the fixed sigma.
# Status default is "ok" (a clean, usable SE); it is overridden to
# "boundary"/"plateau" for extreme estimates, set to "non_converged" when the
# fit did not converge, and "tier3_prior" for Tier 3 cells assigned the
# good-level prior outright (no cell-specific SE). "other" groups every
# non-ok, non-tier3 state (boundary/plateau/non_converged, plus any rows whose
# gamma_se_status was left NA). Backs the "large share of rows carry no
# usable cell-specific SE" claim.
.ses <- stage2b_dt$gamma_se_status
stage2b_summary$se_status <- list(
  ok          = sum(.ses == "ok", na.rm = TRUE),
  tier3_prior = sum(.ses == "tier3_prior", na.rm = TRUE),
  # "other" = everything not ok and not tier3. %in% maps NA to FALSE, so rows
  # with an unrecorded (NA) gamma_se_status are counted here too; the three
  # buckets stay a clean partition of all rows.
  other       = sum(!(.ses %in% c("ok", "tier3_prior"))),
  total       = length(.ses)
)
stopifnot(with(stage2b_summary$se_status, ok + tier3_prior + other == total))
rm(.ses)

# Sigma-robustness screen (gamma_se_total / sigma_robust columns, present once
# Stage 1 sigma uncertainty is propagated into the gamma SEs). TRUE/FALSE are the
# estimated cells the screen passed/failed; NA are Tier-3 imputed cells with no
# per-cell sigma to screen. n_estimated = robust + not_robust backs the
# "of estimated cells" framing. Requires the patched Stage-2b output.
.sr <- stage2b_dt$sigma_robust
stage2b_summary$sigma_robust <- list(
  robust      = sum(.sr, na.rm = TRUE),
  not_robust  = sum(!.sr, na.rm = TRUE),
  tier3_na    = sum(is.na(.sr)),
  n_estimated = sum(!is.na(.sr)),
  total       = length(.sr)
)
stopifnot(with(stage2b_summary$sigma_robust,
               robust + not_robust + tier3_na == total))
rm(.sr)

# Implied export-supply elasticity 1/gamma; its median backs the gamma-row
# worked-example figure. gamma is the INVERSE export-supply elasticity
# (Soderbery's gamma — the parameter het_obj_fixed_sigma optimizes, lower-
# bounded near 0 by the optimizer and unbounded above), so the elasticity
# is its reciprocal. The previous formula (1 - gamma)/gamma assumed the
# bounded omega/(1+omega) transform, which is Stage 1's gamma_common, not
# the published Stage 2b column; it understated the median elasticity by
# exactly 1. Rows with gamma floored to 0 are excluded by is.finite.
.elast <- 1 / stage2b_dt$gamma
stage2b_summary$elast_median <- median(.elast[is.finite(.elast)], na.rm = TRUE)
rm(.elast)

rm(stage2b_dt)

# Derived: stage1 has one more importer than stage2b. Backs the README claim
# "one importer present at Stage 1 has no country-pair gamma at Stage 2b
# after the minimum-destinations filter." If this drifts to 0 or >1, the
# README prose has to change shape, not just substitute a number — the
# template will branch on this value.
stage2b_summary$n_importers_asymmetry_vs_stage1 <-
  stage1_summary$n_importers - stage2b_summary$n_importers

# --- Pillar 2: synthetic recovery (validate_liml.R Tier 1) ----------------
# Reads two committed CSVs in docs/methodology/. Field names mirror CSV
# column names exactly so the chain "validate_liml.R -> CSV -> JSON ->
# template" has no rename steps. Full tables are emitted for CI-locking;
# templates will normally reference the _summary blocks.
#
# Tier 1a: 4x3 grid of (sigma_true, omega_true) -> recovery diagnostics
#   columns: sigma_true, omega_true, success_rate, sigma_med, sigma_bias,
#            omega_med, omega_bias, sigma_cov, omega_cov, med_fstat
# Tier 1b: sample-size sweep -> bias and success rate as n grows
#   columns: J, T, n_obs, sigma_bias, omega_bias, success_rate
#
# Selection-bias caveat (from memory): tier1b success_rate falls as n grows
# (smaller-n runs that converge are the "easy" cells; harder cells reach
# convergence only with more data, dragging the converged subsample's
# success rate downward). The endpoints expose this in the _summary block.

PILLAR2_TIER1A_CSV <- "docs/methodology/liml_validation_tier1a.csv"
PILLAR2_TIER1B_CSV <- "docs/methodology/liml_validation_tier1b.csv"

tier1a <- data.table::fread(PILLAR2_TIER1A_CSV)
tier1b <- data.table::fread(PILLAR2_TIER1B_CSV)

# Reconciliation: tier1a is a 4x3 grid (12 rows), tier1b is a sample-size
# sweep (9 rows per the captured methodology). Hard-fail on row-count drift
# so a future re-run that changes the experimental design surfaces here.
stopifnot(nrow(tier1a) == 12L)
stopifnot(nrow(tier1b) == 9L)

# Order tier1b by n_obs so first/last are smallest/largest sample size
data.table::setorder(tier1b, n_obs)

pillar2_summary <- list(
  # (patch 0109) the capture's sigma cap; absent on captures through v0.10.1
  # (library default 10), which build_readme.R reads as 10.
  sigma_cap = if ("sigma_cap" %in% names(tier1a)) unique(tier1a$sigma_cap)[1] else NULL,
  tier1a = lapply(seq_len(nrow(tier1a)), function(i) as.list(tier1a[i])),
  tier1a_summary = list(
    min_success_rate    = min(tier1a$success_rate),
    median_success_rate = median(tier1a$success_rate),
    max_success_rate    = max(tier1a$success_rate),
    min_sigma_cov       = min(tier1a$sigma_cov),
    median_sigma_cov    = median(tier1a$sigma_cov)
  ),
  tier1b = lapply(seq_len(nrow(tier1b)), function(i) as.list(tier1b[i])),
  tier1b_summary = list(
    n_obs_smallest               = tier1b$n_obs[1],
    n_obs_largest                = tier1b$n_obs[nrow(tier1b)],
    success_rate_at_smallest_n   = tier1b$success_rate[1],
    success_rate_at_largest_n    = tier1b$success_rate[nrow(tier1b)]
  )
)
rm(tier1a, tier1b)

# --- Pillar 3: SE calibration (monte_carlo_se.R) --------------------------
# Reads the summary CSV (5 regimes x 4 formulas since patch 0076). The
# production formula is pen_sandwich since v0.7.4 (pen_gn, penalized
# Gauss-Newton, through v0.7.3; see the pen_sandwich block below); the
# calibration claim is its med_ratio band across regimes.
# We emit pen_gn's per-regime ratios + min/max across regimes + worst
# pct_err so templates can express the calibration band claim with a
# concrete number rather than a hardcoded "+/-7%".
#
# CSV columns: regime, formula, n_params, med_ratio, mad_ratio, pct_err
# The per-param CSV (44 rows) is intentionally NOT emitted — methodology
# doc and figure code consume it directly from disk; no plausible README
# prose needs per-parameter granularity.

PILLAR3_SUMMARY_CSV <- "docs/methodology/se_calibration_mc_summary.csv"

se_summary <- data.table::fread(PILLAR3_SUMMARY_CSV)

# Reconciliation: 5 regimes x 4 formulas = 20 rows since patch 0076 (the
# four original regimes plus prod-shrink; pen_sandwich = the shipped form).
# Loud-fail if the experimental design changes.
stopifnot(nrow(se_summary) == 20L)
stopifnot(all(c("unp_gn", "sandwich", "pen_gn", "pen_sandwich") %in% se_summary$formula))

pen_gn <- se_summary[formula == "pen_gn"]
stopifnot(nrow(pen_gn) == 5L)  # one row per regime
pen_sw <- se_summary[formula == "pen_sandwich"]
stopifnot(nrow(pen_sw) == 5L)
prod_sw <- pen_sw[grepl("prod-shrink", regime)]
stopifnot(nrow(prod_sw) == 1L)

pillar3_summary <- list(
  regimes = lapply(seq_len(nrow(se_summary)),
                   function(i) as.list(se_summary[i])),
  pen_gn_summary = list(
    n_regimes               = nrow(pen_gn),
    pen_gn_med_ratio_min    = min(pen_gn$med_ratio),
    pen_gn_med_ratio_max    = max(pen_gn$med_ratio),
    pen_gn_pct_err_min      = min(pen_gn$pct_err),
    pen_gn_pct_err_max      = max(pen_gn$pct_err),
    pen_gn_pct_err_worst_abs = max(abs(pen_gn$pct_err))
  ),
  # patch 0076: the shipped form (sandwich with the ridge in half-objective
  # units) across all regimes, and in the production-shrinkage regime alone
  pen_sandwich_summary = list(
    n_regimes             = nrow(pen_sw),
    med_ratio_min         = min(pen_sw$med_ratio),
    med_ratio_max         = max(pen_sw$med_ratio),
    pct_err_worst_abs     = max(abs(pen_sw$pct_err)),
    prod_med_ratio        = prod_sw$med_ratio,
    prod_pct_err          = prod_sw$pct_err,
    prod_shrink_wt_median = prod_sw$shrink_wt_median,
    grid_shrink_wt_median = median(pen_sw[grepl("lambda=0.1", regime) & !grepl("prod-shrink", regime), shrink_wt_median])
  )
)
# (patch 0113; moved above the clean-up by patch 0115) whether the capture
# concentrated the import-side constant out as the shipped estimator does;
# captures through v0.10.2 carry no such column. Through patch 0114 this line
# sat after the rm() below and stopped master.R on the first capture to have it.
if ("import_constant" %in% names(se_summary)) pillar3_summary$import_constant <- isTRUE(unique(se_summary$import_constant)[1])
rm(se_summary, pen_gn, pen_sw, prod_sw)

# --- Exporter-cluster bootstrap benchmark (patch 0064) ----------------------
# Reads the manifest copy of the branch-tagged per-cell file (patch 0063) and
# emits results/bootstrap_se_summary.json (-> r$bootstrap_se in the README
# build). By-route medians of the bootstrap-dispersion / analytic-SE ratios,
# all-replicate and within-branch, plus the Step-2 split by instrument
# strength. Silent (no JSON, README clause empty) when the file is absent or
# predates the branch tags (the 2026-07-10 file), so old data directories
# still build.
BOOT_CELLS_CSV <- file.path(DERIVED_VAL, "bootstrap_se_cells.csv")
if (file.exists(BOOT_CELLS_CSV)) {
  bc <- data.table::fread(BOOT_CELLS_CSV)
  if (all(c("ratio_mad_same", "ratio_sd_same", "boot_share_same", "final_source", "f_bin", "nexp_bin") %in% names(bc))) {
    .q <- function(x) { x <- x[is.finite(x)]; if (length(x)) stats::median(x) else NA_real_ }
    # 3-exporter cells (nexp_NA: below the first cut break) resample to a
    # handful of distinct panels and F_NA cells barely bootstrap; both are
    # reported but excluded from the by-route and by-F medians
    core <- bc[!(nexp_bin %in% "nexp_NA") & !(f_bin %in% "F_NA")]
    by_route <- function(d) lapply(split(d, d$final_source), function(x) list(
      n_cells = nrow(x),
      share_same_route_median = .q(x$boot_share_same),
      ratio_mad_same_median = .q(x$ratio_mad_same),
      ratio_sd_same_median  = .q(x$ratio_sd_same),
      ratio_mad_median      = .q(x$ratio_mad),
      ratio_sd_median       = .q(x$ratio_sd)))
    s2 <- core[final_source %in% "step2_weighted"]
    B_hat <- as.integer(round(stats::median(bc$boot_n_ok / bc$boot_yield, na.rm = TRUE)))
    bootstrap_se_summary <- list(
      harness = "exporter-cluster, branch-tagged (patch 0063)",
      n_cells = nrow(bc), n_cells_core = nrow(core), n_excluded_nexp_na = sum(bc$nexp_bin %in% "nexp_NA"),
      n_excluded_f_na = sum(bc$f_bin %in% "F_NA"), B = B_hat,
      baseline_match_rate = mean(abs(bc$sigma_base - bc$sigma_pub) < pmax(1e-6, 1e-6 * abs(bc$sigma_pub)), na.rm = TRUE),
      overall = list(share_same_route_median = .q(core$boot_share_same),
                     ratio_mad_same_median = .q(core$ratio_mad_same), ratio_sd_same_median = .q(core$ratio_sd_same),
                     ratio_mad_median = .q(core$ratio_mad), ratio_sd_median = .q(core$ratio_sd)),
      by_route = by_route(core),
      step2_by_f = lapply(split(s2, s2$f_bin), function(x) list(
        n_cells = nrow(x), ratio_mad_same_median = .q(x$ratio_mad_same), ratio_sd_same_median = .q(x$ratio_sd_same)))
    )
    emit_json(bootstrap_se_summary, "bootstrap_se_summary")
    message("00_setup.R: emitted results/bootstrap_se_summary.json (", nrow(bc), " cells, B = ", B_hat, ")")
    rm(bc, core, s2, by_route, B_hat, .q)
  } else {
    message("00_setup.R: bootstrap_se_cells.csv predates the branch tags (patch 0063); no bootstrap JSON emitted")
    rm(bc)
  }
} else {
  message("00_setup.R: no bootstrap_se_cells.csv in ", DERIVED_VAL, "; no bootstrap JSON emitted")
}

emit_json(stage1_summary,  "stage1_summary")
emit_json(stage2b_summary, "stage2b_summary")
emit_json(pillar2_summary, "pillar2_summary")
emit_json(pillar3_summary, "pillar3_summary")

message("00_setup.R: emitted results/stage1_summary.json (",
        stage1_summary$n_cells, " cells), ",
        "results/stage2b_summary.json (",
        stage2b_summary$n_cells, " cells), ",
        "results/pillar2_summary.json (Tier 1a 4x3 grid + 1b sweep), ",
        "results/pillar3_summary.json (SE calibration, ", length(pillar3_summary$regimes) / 4, " regimes x 4 formulas)")
