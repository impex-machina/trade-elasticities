#' R/parse_cli.R
#'
#' CLI argument parsing for the three-stage estimation pipeline. Returns a
#' named list of options that build_config() consumes. Exposes only the
#' run-to-run values a user varies; methodological knobs stay versioned in
#' source. Uses optparse (declared in R/dependencies.R).
#'
#' Exported functions:
#'   parse_cli(args)                  — parse command-line args into an options list
#'   expand_release_defaults(args)    — --defaults-of: an earlier release's defaults, put first (patch 0182)
#'   validate_cli_opts(opts, parser)  — validate parsed options
#'
#' Depends on: optparse (via dependencies.R)


#' Parse command-line arguments for the estimation pipeline.
#'
#' @param args Character vector of arguments. Defaults to
#'   `commandArgs(trailingOnly = TRUE)`, which is what you want when called
#'   from a real `Rscript` invocation. Pass an explicit vector in tests.
#' @return A named list of options. Components:
#'   \describe{
#'     \item{data}{Path to BACI directory (required).}
#'     \item{out_dir}{Output directory (default ".").}
#'     \item{agg_level}{One of "hs4" or "hs6".}
#'     \item{minyear}{Earliest year of data to include.}
#'     \item{maxyear}{Latest year (NULL means use all data).}
#'     \item{ncores}{Number of worker cores.}
#'     \item{shrinkage_lambda}{Penalty weight on the ln(gamma) shrinkage
#'       term at Stages 2a and 2b.}
#'     \item{stage}{One of "all", "1", "2a", "2b".}
#'   }
#' @export
parse_cli <- function(args = commandArgs(trailingOnly = TRUE)) {

  if (!requireNamespace("optparse", quietly = TRUE)) {
    stop("Package 'optparse' is required. Install with: ",
         "install.packages('optparse')")
  }

  args <- expand_release_defaults(args)   # patch 0182
  default_ncores <- max(1L, parallel::detectCores() - 2L)

  option_list <- list(
    optparse::make_option(
      c("-d", "--data"),
      type = "character", default = NULL,
      help = paste("Path to BACI data directory (required).",
                   "Must be a directory containing BACI_HS*_Y####_V*.csv files."),
      metavar = "DIR"
    ),
    optparse::make_option(
      c("-o", "--out-dir"),
      type = "character", default = ".",
      help = "Output directory for .rds, .csv, and summary files. Default: %default",
      metavar = "DIR"
    ),
    optparse::make_option(
      c("--agg-level"),
      type = "character", default = "hs4",
      help = "Product aggregation level: 'hs4' or 'hs6'. Default: %default",
      metavar = "LEVEL"
    ),
    optparse::make_option(
      c("--minyear"),
      type = "integer", default = 1995L,
      help = "Earliest year of BACI data to include. Default: %default",
      metavar = "YEAR"
    ),
    optparse::make_option(
      c("--maxyear"),
      type = "integer", default = NA_integer_,
      help = paste("Latest year of BACI data to include.",
                   "Default: use all available data."),
      metavar = "YEAR"
    ),
    optparse::make_option(
      c("-n", "--ncores"),
      type = "integer", default = default_ncores,
      help = paste("Number of worker cores. Default:",
                   "detectCores() - 2 (= %default on this machine)"),
      metavar = "N"
    ),
    optparse::make_option(
      c("--shrinkage-lambda"),
      type = "double", default = 0.017,
      help = paste("Shrinkage penalty weight on ln(gamma) at Stage 2b (Stage 2a has --stage2a-lambda).",
                   "Higher = stronger pull toward prior. 0.1 in every release through v0.15.0; since v0.16.0",
                   "(patch 0182) 0.017, which keeps the ridge's share of a row's curvature where 0.1 had it:",
                   "the annual x three-year products weigh less than the annual squares, and sigma is higher",
                   "(docs/methodology/stage2_country.md). Default: %default"),
      metavar = "LAMBDA"
    ),
    optparse::make_option(c("--stage2a-lambda"), type = "double", default = 0.0085, metavar = "LAMBDA",
      help = "The same weight at Stage 2a (patch 0177): 0.05 in every release through v0.15.0, half of --shrinkage-lambda then and since. Default: %default"),
    optparse::make_option(
      c("--bw-lag"),
      type = "character", default = "calendar",
      help = paste("BW weight lag policy: 'legacy' (previous retained row",
                   "via positional shift; reproduces published v0.4.x",
                   "output bit-for-bit), 'calendar' (previous calendar",
                   "year from the cell panel, per Soderbery p. 50 fn 14;",
                   "the default since v0.5.0) or 'raw' (the previous",
                   "calendar year's value taken from the pre-differencing",
                   "panel by prepare_data(), so the first differenced",
                   "observation of a run carries its lag too; patch 0091,",
                   "experiment flag). Default: %default"),
      metavar = "MODE"
    ),
    optparse::make_option(
      c("--stage2-trim-action"),
      type = "character", default = "flag",
      help = paste("What happens to a row the Stage-2 tail trim removes:",
                   "'flag' (v0.10.0 default, patch 0101: the row stays with",
                   "trim_reason set; cell statistics, the summary, the gamma_V",
                   "pass lookup and the analysis scripts read the published",
                   "rows, trim_reason NA) or 'drop' (the row leaves the table;",
                   "<prefix>_stage2_trimmed.csv/.rds is its record; every",
                   "release through v0.9.1). The trim_reason column is in the",
                   "schema under both. Patch 0093. Default: %default"),
      metavar = "ACTION"
    ),
    optparse::make_option(
      c("--stage2a-gamma-v-default"),
      type = "character", default = "priors",
      help = paste("Rows behind Stage 2a's default gamma_V (Eq. (11) reference",
                   "destinations without a lookup) and its gamma start:",
                   "'priors' (v0.10.0 default, patch 0101: the median over the",
                   "rows the good-level priors use -- unfloored, uncapped, no",
                   "sigma-edge or sigma-pole cells) or 'clean' (the median",
                   "omega over the whole clean Stage-1 set, floored / capped",
                   "cells included; every release through v0.9.1).",
                   "Default: %default"),
      metavar = "ROWS"
    ),
    optparse::make_option(
      c("--exporter-weight"),
      type = "character", default = "trade_value",
      help = paste("Across-exporter weight on the time-averaged moment rows:",
                   "'trade_value' (sum of the exporter's customs value in",
                   "the focal market, scaled by min(T, 10)/10; every release),",
                   "'uniform', or 'bw_sum' (the sum of the exporter's",
                   "Broda-Weinstein row weights, T^(3/2) sum_t (1/x_t +",
                   "1/x_{t-1})^(-1/2), the cross-variety weight fn. 14 implies;",
                   "patch 0091, experiment flag). Default: %default"),
      metavar = "MODE"
    ),
    optparse::make_option(
      c("--stage1-hliml"),
      type = "character", default = "closed",
      help = paste("Stage 1 HLIML estimator: 'closed' (HLIM eigenvector closed",
                   "form, O(n); inadmissible cells fall through the Step-2",
                   "cascade and, failing that, to a flagged boundary optimum --",
                   "v0.6.0 default), 'bfgs' (wall-penalized BFGS; reproduces",
                   "v0.5.x output bit-for-bit), or 'both' (route as bfgs, also",
                   "report the closed form in *_cf columns -- census mode).",
                   "Default: %default"),
      metavar = "METHOD"
    ),
    optparse::make_option(
      c("--stage1-cf-admissibility"),
      type = "character", default = "legacy",
      help = paste("Closed-form HLIML admissibility rule (only with",
                   "--stage1-hliml closed/both): 'legacy' (a point whose",
                   "inversion clamped a negative omega up to the 1e-4 floor",
                   "is accepted as an interior HLIML estimate -- reproduces",
                   "v0.6.x bit-for-bit) or 'strict' (such points are",
                   "inadmissible and take the Step-2 -> boundary cascade;",
                   "see hliml_closed_form()). Default: %default"),
      metavar = "RULE"
    ),
    optparse::make_option(
      c("--stage1-negative-omega"),
      type = "character", default = "reject",
      help = paste("Treatment of a NEGATIVE algebraic omega in the Feenstra",
                   "inversion (rho beyond (sigma-1)/sigma: the continuation of",
                   "the admissible interval past omega = +Inf): 'reject' (v0.7.0",
                   "default: omega = NA at every inversion; the closed form is",
                   "inadmissible, Step 2 carries no omega, and the boundary",
                   "search takes the cell) or 'floor' (clamp to 1e-4 as",
                   "GS_Estimation.do does -- reproduces v0.6.1 bit-for-bit).",
                   "Default: %default"),
      metavar = "RULE"
    ),
    optparse::make_option(
      c("--stage1-edge-se"),
      type = "character", default = "hncs",
      help = paste("Standard errors for constrained boundary (edge) optima:",
                   "'hncs' (v0.7.1 default: the HNCS sandwich projected onto",
                   "the edge tangent; the pinned coordinate stays NA) or",
                   "'none' (v0.7.0: boundary cells ship without SEs). Point",
                   "estimates and routing are identical either way.",
                   "Default: %default"),
      metavar = "RULE"
    ),
    optparse::make_option(
      c("--stage1-step2-vce"),
      type = "character", default = "kclass",
      help = paste("Sandwich behind the Step-2 (weighted Fuller LIML) standard",
                   "errors: 'kclass' (v0.7.3 default: the k-class meat",
                   "X_k'diag(u^2)X_k implied by the estimating equations) or",
                   "'legacy' (OLS meat X'diag(u^2)X; reproduces every release",
                   "through v0.7.2 bit-for-bit). Changes only the SEs of",
                   "step2_weighted cells; points, routing and HLIML/boundary",
                   "SEs are identical. Default: %default"),
      metavar = "RULE"
    ),
    optparse::make_option(
      c("--stage1-uv-trim"),
      type = "double", default = NA_real_,
      help = paste("Apply Stage 2's unit-value trim inside Stage 1: drop",
                   "differenced observations with |d ln p| >= THRESH before",
                   "the reference-exporter join (Stage 2 uses 2.0). Off by",
                   "default (v0.7.x behaviour). Default: off"),
      metavar = "THRESH"
    ),
    optparse::make_option(
      c("--stage1-sigma-cap"),
      type = "double", default = 50,
      help = paste("Stage-1 sigma cap (estimate_cell_liml's sigma_start_cap):",
                   "closed-form HLIML admissibility, the sigma edge of the",
                   "boundary box and the Step-2 clamp. 50 since v0.9.0 (patch",
                   "0086); 10 reproduces every release through v0.8.3. Default: %default"),
      metavar = "CAP"
    ),
    optparse::make_option(
      c("--stage1-capped-omega"),
      type = "character", default = "drop",
      help = paste("Whether a sigma-capped Stage-1 cell's omega enters the",
                   "Stage-2a good-level priors: 'keep' (through v0.8.3) or",
                   "'drop' (patch 0084). Default: %default"),
      metavar = "RULE"
    ),
    optparse::make_option(
      c("--stage2-sigma-fallback-pin"),
      type = "double", default = NA_real_,
      help = paste("Pin the Stage-2 fallback sigma (the clean-cell median)",
                   "to this value, for experiments that change the clean-cell",
                   "population (patch 0084). Default: computed"),
      metavar = "SIGMA"
    ),
    optparse::make_option(
      c("--stage2-gradient"),
      type = "character", default = "log",
      help = paste("Stage 2 L-BFGS-B gradient: 'log' (patch 0180, the default",
                   "since patch 0182: the exact gradient, and the search in",
                   "ln gamma, where all exporters have the same scale),",
                   "'numeric' (optim's finite differences; every release",
                   "through v0.15.0) or 'analytic' (exact gradient from the",
                   "Rcpp Jacobian). At v0.15.0's ridge 'numeric' and 'log'",
                   "agree. Under today's weaker one 'numeric' stops short of",
                   "the optimum in large cells and takes some 100 times as",
                   "long there (docs/methodology/stage2_country.md, \"The",
                   "search in ln gamma\"). Default: %default"),
      metavar = "MODE"
    ),
    optparse::make_option(
      c("--stage2-ridge-domain"),
      type = "character", default = "all",
      help = paste("Domain of the Stage-2 log-ridge penalty: 'legacy' (penalize",
                   "only gamma coordinates above 1e-5 -- the band down to the",
                   "1e-6 optimizer bound is penalty-free; reproduces every",
                   "release through v0.7.3 bit-for-bit) or 'all' (penalize every",
                   "coordinate; v0.7.4 default -- closes the hole that parked",
                   "16.6% of directly estimated rows at the 1e-6 floor). Default: %default"),
      metavar = "MODE"
    ),
    optparse::make_option(
      c("--stage2-se"),
      type = "character", default = "sandwich",
      help = paste("Stage-2 gamma variance formula: 'legacy' (s^2 (J'WJ +",
                   "2 lambda/gamma^2)^-1; every release through v0.7.3),",
                   "'posterior' (s^2 (J'WJ + lambda/gamma^2)^-1, consistent",
                   "half-objective curvature) or 'sandwich' (s^2 A^-1 J'WJ A^-1,",
                   "A = J'WJ + lambda/gamma^2: the sampling variance of the",
                   "penalized estimator). Also sets the ridge curvature used by",
                   "dgamma_dsigma. Points and routing are identical. Default: %default"),
      metavar = "FORM"
    ),
    optparse::make_option(c("--stage2-prior"), type = "character", default = "log", metavar = "FORM",
      help = paste("Stage-2 shrinkage prior form (patches 0071/0074): 'log' (ridge on ln gamma; shipped),",
                   "'level' (lambda ((gamma - g)/g)^2), 'share' (lambda (s(gamma) - s(g))^2, s(x) = x/(1+x))",
                   "or 'shiftlog' (lambda (ln(gamma + eps) - ln(g + eps))^2, finite curvature at 0). Default: %default")),
    optparse::make_option(c("--stage2-prior-eps"), type = "double", default = 0.01, metavar = "EPS",
      help = "Shift of the 'shiftlog' prior (patch 0074). Default: %default"),
    optparse::make_option(c("--t-parity"), type = "character", default = "all", metavar = "MODE",
      help = paste("Keep 'odd' or 'even' differenced observations (by t) after prepare_data, for same-period",
                   "split-half experiments (patch 0074); 'all' keeps every observation. 'block-a' / 'block-b'",
                   "(patch 0133) keep alternate four-year blocks of levels and drop the differences that straddle",
                   "two blocks, so no year's level -- and no level measurement error -- enters both halves.",
                   "Default: %default")),
    optparse::make_option(c("--stage2-maxit"), type = "integer", default = 5000L, metavar = "N",
      help = "L-BFGS-B iteration cap for the Stage-2 cell fit (Nelder-Mead fallback gets 2N); 500 reproduces v0.8.0 and earlier. Default: %default"),
    optparse::make_option(c("--stage2-fallback"), type = "character", default = "best", metavar = "RULE",
      help = "Stage-2 Nelder-Mead fallback rule when L-BFGS-B does not converge: 'best' (v0.8.3 default, patch 0080: keep the lower objective of the two) or 'legacy' (the NM result replaces the L-BFGS-B result whatever its objective; reproduces every release through v0.8.2). Either way <prefix>_stage2_fallbacks.csv records both outcomes per cell (patch 0077). Default: %default"),
    optparse::make_option(c("--stage2-gamma-v-source"), type = "character", default = "regional", metavar = "SRC",
      help = "Where Eq. (11)'s reference-destination gamma_V comes from at Stage 2b: 'regional' (the Stage-2a regional median; every release through v0.8.3) or 'table' (exporter-specific gamma_jV from the Stage-2b table given by --stage2-gamma-v-table, regional median where absent; patch 0085). Default: %default"),
    optparse::make_option(c("--stage2-gamma-v-table"), type = "character", default = "", metavar = "PATH",
      help = "A previous Stage-2b country table (.rds) for --stage2-gamma-v-source table (patch 0085)."),
    optparse::make_option(c("--stage2-export-period-count"), type = "character", default = "panel", metavar = "MODE",
      help = "The Broda-Weinstein T of an export-side row: 'rows' (post-filter row count; every release through v0.8.3) or 'panel' (the pair's period_count, the import side's definition; patch 0085). Default: %default"),
    optparse::make_option(c("--stage2-gamma-v-passes"), type = "integer", default = 1L, metavar = "N",
      help = "Stage-2b passes before the sigma update: pass 1 uses --stage2-gamma-v-source, each further pass takes gamma_jV from the previous pass's own table (patch 0086). 1 through v0.8.3 and since v0.16.0 (patch 0182): the refreshes after the sigma update iterate gamma_V to its stop rule, and at known truth sigma solved after one pass is the same as after three; 3 in between. Default: %default"),
    optparse::make_option(c("--stage2-sigma-update"), type = "character", default = "import", metavar = "MODE", dest = "stage2_sigma_update_mode",
      help = "Stage-2b sigma update after the gamma_V passes (patch 0152; the default since patch 0155, measured in docs/results/known_truth_eq11.md sections 8-9 and docs/results/stage2_reliability_ship.md): 'off' (every release through v0.11.4) or 'import' (re-solve sigma per cell from the Eq. (10) block at the final pass's gamma-hats -- every cell with import rows, fallback cells included; a profile at the floor or the cap is a failed update and the cell keeps its sigma and label -- then run Stage 2b once more at the updated sigma and sigma_V; updated rows carry sigma_source 'updated_import', sigma_se NA, sigma_robust FALSE; known truth: docs/results/known_truth_eq11.md, arm S). Default: %default"),
    optparse::make_option(c("--stage2-sigma-update-passes"), type = "integer", default = 1L, metavar = "N",
      help = "Update passes under --stage2-sigma-update import: each pass profiles sigma at the previous pass's gamma-hats and runs Stage 2b once more (patch 0152). Default: %default"),
    optparse::make_option(c("--stage2-sigma-shrink"), type = "double", default = 0.146, metavar = "B", dest = "stage2_sigma_shrink_b",
      help = "Shrink the updated sigma toward the full-panel level before the final Stage-2b run (patch 0154; the default since patch 0155; 0 turns the shrinkage off; ignored when --stage2-sigma-update is off). B is the half-window reliability ratio of the updated sigma from analysis/sigma_update_window_census.R (the two 2%% window runs of the release: 0.146 on BACI V202601, seed 20260926, docs/results/sigma_update_window_census.md); the runner applies Spearman-Brown, b_full = 2B / (1 + B), and publishes sigma = 1 + exp(L + b_full * (ln(sigma_update - 1) - L)) with L the median of ln(sigma_update - 1) over the updated cells; cells with no updated sigma (profile at the cap or the floor, no import rows) take the level 1 + exp(L), which also becomes the fallback. Rows carry sigma_source 'updated_import_shrunk' / 'updated_level', sigma_update (unshrunk) and sigma_stage1. Used under --stage2-sigma-target cell only, which was every release through v0.15.0. Default: %default"),
    optparse::make_option(c("--stage2-sigma-target"), type = "character", default = NULL, metavar = "WHAT", dest = "stage2_sigma_target",
      help = "Patch 0179: what a run does with the sigmas the update solves. 'cell': one per importer x good, shrunk toward the common level by --stage2-sigma-shrink (every release through v0.15.0). 'level': one number, the common level, for every cell (--stage2-sigma-shrink 0 is not that: it turns the shrinkage off and publishes each cell's raw sigma). 'product': one per good, the median over its solved cells pulled toward the level by --stage2-sigma-product-k. Under 'level' and 'product' every cell of the panel takes that sigma, fallback cells included, and --stage2-sigma-shrink is not used. For a table with one sigma per product, run with 'level' and set them at the end (--stage2-sigma-publish product): at known truth its products rank better than those of a run under 'product' (validation/known_truth_sigma_target.R). Default: 'level' (since patch 0182); 'cell' with --stage2-sigma-update off"),
    optparse::make_option(c("--stage2-sigma-publish"), type = "character", default = NULL, metavar = "WHAT", dest = "stage2_sigma_publish",
      help = "Patch 0181: the sigma of the finished table. 'passes': the one the last pass was estimated at (every release through v0.15.0). 'product', with --stage2-sigma-target level: after the last pass every cell takes one sigma per product, the same for all importers, from the run's own profile and --stage2-sigma-product-k, and the optimal tariffs are computed at it; no gamma changes. sigma_used_for_gamma then holds the sigma the gammas were estimated at, the table before the step stays as <prefix>_fixed_sigma_level.rds, and <prefix>_sigma_track.csv is its record (the --update-log of analysis/gate_release.R). The same as scripts/apply_sigma_track.R --target product on the run. Default: 'product' with --stage2-sigma-target level (since patch 0182), otherwise 'passes'"),
    optparse::make_option(c("--stage2-sigma-product-k"), type = "double", default = NULL, metavar = "K", dest = "stage2_sigma_product_k",
      help = "Patch 0179, with --stage2-sigma-target product or (patch 0181) --stage2-sigma-publish product: the number of solved importers at which a product's own sigma and the common level count alike; the product's weight is n / (n + K). From analysis/sigma_product_census.R on the two window runs. Default: 5.3 where it is read (docs/results/sigma_product_census_0180.md: BACI V202601, seed 20260926)"),
    optparse::make_option(c("--stage2-tier1-min-dests"), type = "character", default = "2", metavar = "N", dest = "min_dests_spec",
      help = "Minimum number of other destinations an exporter needs to be Tier 1 (its own export row enters Eq. (11); below it the exporter is import-only, Tier 2). 2 is the shipped rule; 'Inf' makes every exporter but the reference import-only -- the hybrid arm D of docs/results/known_truth_eq11.md (patch 0159). Default: %default"),
    optparse::make_option(c("--stage2-sigma-update-scope"), type = "character", default = "2a2b", metavar = "SCOPE",
      help = "Reach of the sigma update: '2b' (Stage 2b only; the Stage-2a priors stay on the Stage-1 omega; v0.12.0-v0.12.1) or '2a2b' (the default since patch 0167; a release publishes the re-run Stage 2a, _regional_hs4_fixed_sigma_sigmaupd<u>.rds, as its Stage-2a table; patch 0161: between the profile and the final pass, Stage 2a is re-estimated at the region medians of the updated sigma and the good-level priors and regional gamma_V medians are rebuilt from it; the Stage-1-sigma Stage 2a stays in the run as _regional_hs4_fixed_sigma.rds, its records rotate to _pass<u>; arm Q of docs/results/known_truth_eq11.md section 13). Default: %default"),
    optparse::make_option(c("--stage2-sigma-profile"), type = "character", default = "closed", metavar = "METHOD",
      help = "How the sigma update solves each cell's profile (patch 0165; default 'closed' since patch 0167, adopted by docs/results/sigma_update_sensitivity_census.md): 'grid' (a 240-point log grid and optimize(); every release through v0.12.1), 'closed' (the closed form -- at fixed gammas the import residual is linear in 1/(sigma - 1), so the profile is a one-regressor weighted least squares; a cell whose objective fails the form's structure check falls back to the grid) or 'both' (the closed form published; the grid's sigma and status kept beside it in _sigma_update_pass<u>.csv as sigma_grid / status_grid for analysis/sigma_update_sensitivity_census.R). Default: %default"),
    optparse::make_option(c("--stage2-gamma-v-refresh"), type = "integer", default = 12L, metavar = "N",
      help = "Under --stage2-sigma-update import: at most N more Stage-2b passes after the update pass(es), each with the exporter gamma_V lookup rebuilt from the table before it, stopping at the first that meets --stage2-gamma-v-refresh-until (patch 0165; exactly N, default 1, in patch 0167 and 2 in patch 0168 -- on the full data of v0.13.0 the first refresh moved 17.9% of directly estimated rows by more than 1% and the second 5.8%, docs/results/sigma_update_sensitivity_census_v0130.md; since patch 0169 a cap of 8 under the stop rule, since patch 0182 of 12). gamma_v_resid is the last refresh's step. Through v0.12.1 the final pass reused the lookup of the last gamma_V pass, built at the Stage-1 sigma. The table before each refresh is kept as _fixed_sigma_prerefresh<r>.rds and the steps go to _gamma_v_refresh.csv, written after every refresh. Default: %default"),
    optparse::make_option(c("--stage2-gamma-v-refresh-until"), type = "double", default = 0.01, metavar = "TOL", dest = "stage2_refresh_until",   # not stage2_gamma_v_refresh_until: a key extending another is read wrongly by `$` (test-config-partial-match.R)
      help = "The refreshes' stop rule (patch 0169, fixed before the v0.14.0 run in docs/measurement_log.md): stop after the first refresh that moves fewer than TOL of the directly estimated, converged, published rows by more than 1% in gamma AND the opt_tariff of fewer than TOL of cells by more than 1%; at the cap (--stage2-gamma-v-refresh) the last refresh's table ships either way and the log says the rule was not met. 0 = no rule: exactly --stage2-gamma-v-refresh refreshes (patches 0165-0168; `--stage2-gamma-v-refresh 2 --stage2-gamma-v-refresh-until 0` is the v0.13.0 configuration). Default: %default"),
    optparse::make_option(c("--stage2-gamma-v-refresh-damp"), type = "double", default = 1, metavar = "A", dest = "stage2_damp_weight",   # dest: see --stage2-gamma-v-refresh-until
      help = "Damping of the gamma_V refreshes (patch 0170): from refresh --stage2-gamma-v-refresh-damp-from on, the exporter gamma_V lookup a refresh runs with is, row by row and in logs, (1 - A) times the previous refresh's lookup plus A times the lookup from the table before it. A fixed point of the refreshes is unchanged; only the path to it is. On the 2% runs of patch 0169 the late refreshes oscillated (most rows still moving reversed direction each refresh) and the stop rule was not met within 8 refreshes in 3 of 4 runs; damping is the standard cure for an oscillating fixed-point iteration. 1 = undamped (every release through v0.13.0). The adoption rule for 0.5 is fixed in docs/measurement_log.md before its numbers. Default: %default"),
    optparse::make_option(c("--stage2-gamma-v-refresh-damp-from"), type = "integer", default = 3L, metavar = "S", dest = "stage2_damp_from",
      help = "The first refresh damped under --stage2-gamma-v-refresh-damp (patch 0170; at least 2: the first refresh has no previous refresh lookup). The default leaves the first two refreshes -- which move gamma most and, on the 2% runs, did not oscillate -- undamped, so a run damped from refresh 3 continues v0.13.0's two refreshes. Default: %default"),
    optparse::make_option(c("--stage2-gamma-v-refresh-sticky"), action = "store_true", default = TRUE, dest = "stage2_sticky_lookup",   # dest: not a prefix of stage2_sticky_from (test-config-partial-match.R)
      help = "The sticky exporter gamma_V lookup (patch 0172; the default since patch 0173): from refresh --stage2-gamma-v-refresh-sticky-from on, a row of the previous refresh's lookup that the table before the refresh no longer gives -- its cell did not converge this time, or it crossed the 0.5%% gamma trim -- keeps the value it had instead of falling back to the Stage-2a regional median; a row new to the lookup enters as before. On the v0.14.0 run about 17,000 lookup rows switched in or out at the eighth refresh and about half switched straight back (docs/results/refresh_tail_census.md); each switch moves every row that borrows from that row, and damping does not smooth it. Adopted under the rule in docs/measurement_log.md (d): on the 2%% rehearsal the refreshes met the stop rule in 3 of 4 runs and no product median moved by more than 1%% (docs/results/refresh_sticky_census.md). Given explicitly it changes nothing; --stage2-gamma-v-refresh-no-sticky restores the rule of every release through v0.14.0. Default: on"),
    optparse::make_option(c("--stage2-gamma-v-refresh-no-sticky"), action = "store_true", default = FALSE, dest = "stage2_sticky_off",   # its own dest (patch 0173b): two switches sharing a dest resolve in definition order under optparse 1.7 but in command-line order from 1.8
      help = "The lookup of every release through v0.14.0 (patch 0173): a row that leaves the exporter gamma_V lookup falls back to the Stage-2a regional median, as before the sticky lookup became the default. Use it to reproduce or to continue a run made before patch 0173 past its second refresh; given with --stage2-gamma-v-refresh-sticky, it wins, in either order"),
    optparse::make_option(c("--stage2-gamma-v-refresh-sticky-from"), type = "integer", default = 3L, metavar = "S", dest = "stage2_sticky_from",
      help = "The first refresh with the sticky lookup (patch 0172; at least 2: the first refresh has no previous refresh lookup). The default leaves refreshes 1-2 as they ran, so a run can continue an earlier run's records through refresh 2 -- v0.13.0's, as v0.14.0 did. Default: %default"),
    optparse::make_option(c("--stage2-sigma-update-trim-grid"), type = "character", default = NULL, metavar = "T1,T2,...",
      help = "Diagnostic under --stage2-sigma-update import (patch 0165): after the final pass, re-profile sigma at the final gammas on the country panel prepared with each unit-value threshold T (differenced observations with |d ln p| >= T dropped; 'off' = none) and write _sigma_update_trimgrid.csv. Nothing published changes. Default: off"),
    optparse::make_option(c("--stage2-trim-sigma-tail"), type = "character", default = "auto", metavar = "RULE",
      help = "The Stage-2 trim's sigma tail (low tail only since v0.9.0; patch 0167): 'auto' (the default: trimmed while sigma is the Stage-1 sigma, not once it is the shrunk sigma update -- the shrunk sigma lies in [1.54, 4.96] by construction, so the tail the trim exists for, sigma near the 1/(sigma - 1) pole, is empty and the cut removed ordinary cells: 278 rows on the 2% subsample), 'on' (every pass; v0.10.0-v0.12.1) or 'off' (never; the gamma tails stay). Default: %default"),
    optparse::make_option(c("--stage2-sigma-update-unprofiled"), type = "character", default = "level", metavar = "RULE",
      help = "Under --stage2-sigma-update import with shrinkage: the sigma of a cell that has a Stage-1 estimate but is not profiled (no fitted exporter, so every row is imputed): 'level' (the default since patch 0167: the level sigma, labelled updated_level, like every other cell without an update) or 'stage1' (its Stage-1 sigma; v0.12.0-v0.12.1, 4,646 rows). Default: %default"),
    optparse::make_option(c("--stage2b-resume-from"), type = "character", default = NULL, metavar = "PATH",
      help = "Under --stage2-sigma-update import (patch 0167): skip Stage 2b's gamma_V passes and resume from PATH, the gamma_V-final table of an earlier run with the same Stage 1, Stage 2a and Stage-2b flags (its _fixed_sigma_pass<K>.rds, K = --stage2-gamma-v-passes). The table is checked against this run's panel and sigma lookup before it is used; the sigma update and everything after it run as usual. Default: off"),
    optparse::make_option(c("--stage2b-refresh-from"), type = "character", default = NULL, metavar = "DIR",
      help = "With --stage2b-resume-from (patch 0169): continue the gamma_V refreshes of an earlier run with the same Stage 1, Stage 2a and Stage-2b flags, whose --out-dir is DIR, instead of re-running them. The update pass's state is rebuilt from the resume table -- the sigma profile, the shrinkage and, under 2a2b, the Stage-2a re-run, each checked against DIR's records -- its update-pass table and its refreshes 1..K are taken from DIR (checked: the sigma of every row, the logged steps, this run's Stage-1 and Stage-2a tables identical to DIR's), and the refreshes continue from K + 1 under this run's rule and cap; the refresh log carries all of them. DIR may hold a finished run or one stopped during a refresh (its _gamma_v_refresh.csv then has the refreshes that finished). Default: off"),
    optparse::make_option(c("--stage2-sigma-edge"), type = "character", default = "fallback", metavar = "RULE",
      help = "Stage-1 cells whose published sigma is a box edge (sigma_capped): 'fallback' (v0.9.0 default, patch 0087: treat as no estimate -- fallback sigma, sigma_robust FALSE, no sigma_V, out of the priors) or 'publish' (keep sigma = cap in Stage 2; every release through v0.8.3). Default: %default"),
    optparse::make_option(c("--stage2-export-total"), type = "character", default = "quantity", metavar = "TOTAL",
      help = "Exporter total exports V_j in the export-side shares of Eq. (11): 'quantity' (sum of the flows with an observed quantity; every release) or 'all' (all value, including flows without a quantity, from --export-totals-path; patch 0107, experiment flag). The import-side total cancels in Eq. (10) and is unchanged. Default: %default"),
    optparse::make_option(c("--stage2-export-moment"), type = "character", default = "value", metavar = "FORM",
      help = "Data in Eq. (11)'s export 'share' terms: 'share' (exporter j's share of its total exports, as Soderbery's Eq. (8) is printed; every release through v0.10.2) or 'value' (log export value; patch 0110: Eq. (8) holds exactly on values, while on shares it omits (rho_I - rho_V) * dln V_j, V_j the exporter's total sales; Eq. (9) is the same on either). Under 'value' the exporter total enters nothing and --stage2-export-total is moot. Default: value (patch 0113, the v0.11.0 default; 'share' reproduces v0.10.x)"),
    optparse::make_option(c("--stage2a-handoff-rows"), type = "character", default = "published", metavar = "ROWS",
      help = "Stage-2a rows that feed Stage 2b's good-level priors, regional gamma_V and starting values: 'all' (every row of the Stage-2a table, including the rows the tail trim flagged under --stage2-trim-action flag; every release through v0.10.2) or 'published' (trim_reason NA only; patch 0110). Identical under --stage2-trim-action drop. Default: published (patch 0113, the v0.11.0 default; 'all' reproduces v0.10.x)"),
    optparse::make_option(c("--export-totals-path"), type = "character", default = NULL, metavar = "PATH",
      help = "Export-totals table from scripts/build_export_totals.R, read under --stage2-export-total all. Default: <out-dir>/<prefix>_export_totals.rds beside the raw cache."),
    optparse::make_option(c("--stage2-reference-rule"), type = "character", default = "periods_value", metavar = "RULE",
      help = "How Stage 2 picks a cell's reference exporter: 'periods_value' (most periods, then largest total value; every release), 'periods_stable' (most periods, then the least variance of the price difference -- the reference's noise enters every exporter's differenced moments) or 'value' (largest total value). Patch 0105, experiment flag. Default: %default"),
    optparse::make_option(c("--stage2-ridge-scale"), type = "character", default = "none", metavar = "SCALE",
      help = "Patch 0132 experiment flag, tested and not adopted (patch 0136: on real data it made the published cell-level opt_tariff and row-level gamma less reproducible; docs/methodology/stage2_country.md). 'none' (every release): the Stage-2b log ridge weighs lambda against the raw data term, so its pull scales with the fourth power of a cell's price volatility. 'cell': each cell's data term is divided by its own noise variance (2 * ybar^2 / tbar) and lambda becomes the prior precision 1 / --stage2-ridge-tau2 of ln gamma around the product prior. Stage 2a is unchanged. Default: %default"),
    optparse::make_option(c("--stage2-ridge-tau2"), type = "double", default = NA, metavar = "TAU2",
      help = "Prior variance of ln gamma around the product prior under --stage2-ridge-scale cell (required there, > 0). Default: unset"),
    optparse::make_option(c("--stage1-reference-rule"), type = "character", default = "levels", metavar = "RULE",
      help = "Patch 0132 experiment flag, closed (the period-split census found no gain: docs/results/reference_rule_census.md). How Stage 1 picks a cell's reference exporter: 'levels' (every release: most years in levels, ties by total value) or 'stable' (among exporters within two years of the most, the fewest |d ln p| >= 2 years, then the most years, then value -- a reference's unit-value jump enters every observation of its cell). Default: %default"),
    optparse::make_option(c("--stage2-moment-window"), type = "integer", default = 3L, metavar = "N",
      help = "The changes behind every second moment of Eqs. (10) and (11) -- Stages 2a and 2b and the sigma update (patch 0175). 1 (every release through v0.15.0): products of two annual changes. 3 (the default since patch 0182): an annual change times the three-year change around it, symmetrised. One-off error in a quantity enters the square of an annual unit-value change twice, which pulls sigma - 1 down; it has no expected term in the annual x three-year product. An exporter needs four consecutive years to have one. docs/methodology/stage2_country.md, 'Noise in unit values'. Default: %default"),
    optparse::make_option(c("--stage2-sigma-only"), action = "store_true", default = FALSE,
      help = "Patch 0177: stop once the sigma update has solved and shrunk each cell's sigma (<prefix>_sigma_update_pass1.csv). The pass at the updated sigma and the gamma_V refreshes are not run and no table is written. For a run whose moments are chosen for sigma (--stage2-moment-window 3; one pass, --stage2-gamma-v-passes 1, gives the same sigma as three): scripts/apply_sigma_track.R sets its sigma beside another run's gammas"),
    optparse::make_option(c("--stage1-moment-window"), type = "integer", default = 1L, metavar = "N",
      help = "Patch 0175 experiment flag: the same choice for Stage 1's regression (1 = every release, 3 = annual x three-year products). Independent of --stage2-moment-window; a loaded Stage-1 table keeps the moments it was built with. Default: %default"),
    optparse::make_option(c("--stage2-sigma-pole-rule"), type = "character", default = "fallback", metavar = "RULE",
      help = "Stage-1 cells whose sigma is within --stage2-sigma-pole-se standard errors of the pole (sigma - 1 < c * sigma_se): 'fallback' (v0.10.0 default, patch 0101: treat as no estimate, as --stage2-sigma-edge fallback does at the cap; measured on the 2% subsample grid, r_within 0.333 -> 0.365 at c = 1) or 'none' (every release through v0.9.1). Default: %default"),
    optparse::make_option(c("--stage2-sigma-pole-se"), type = "double", default = 1, metavar = "C",
      help = "Threshold c, in SE units, for --stage2-sigma-pole-rule (v0.10.0 default 1; 2.5 coincides with the sigma_robust pole test). Default: %default"),
    optparse::make_option(c("--stage2-trim"), type = "character", default = "v2", metavar = "MODE",
      help = "Stage-2 tail-trim semantics: 'legacy' (sigma bounds as row quantiles although sigma is cell-level; Stage-2a plateau replacement on; every release through v0.8.3) or 'v2' (sigma bounds over cells, plateau replacement off; patch 0083). Both record the removed rows in <prefix>_stage2_trimmed.csv. Default: %default"),
    optparse::make_option(c("--stage2b-prior-source"), type = "character", default = "estimated", metavar = "ROWS",
      help = "Stage-2a rows behind the Stage-2b good-level prior and gamma_V medians: 'estimated' (v0.8.3 default, patch 0080: directly estimated rows only) or 'all' (every row with gamma > 0, incl. Stage-2a's own Tier-3 imputations; reproduces every release through v0.8.2). Default: %default"),
    optparse::make_option(c("--stage2-ref-export-moment"), type = "character", default = "on", metavar = "MODE",
      help = "'on' (v0.8.0 default) adds the reference exporter's own Eq. (11) export row mapped to gamma_k; 'off' reproduces v0.7.x. Default: %default"),
    optparse::make_option(c("--stage2-import-constant"), type = "character", default = "on", metavar = "MODE",
      help = "'on' (v0.8.0 default) concentrates an importer-exporter constant out of the import block (Soderbery fn. 14); 'off' reproduces v0.7.x. Default: %default"),
    optparse::make_option(c("--product-sample"), type = "double", default = 1, metavar = "FRAC",
      help = "Keep a deterministic fraction of HS4 goods from the raw cache before prepare_data (exact for Stage 2; patch 0071). Default: %default"),
    optparse::make_option(c("--product-seed"), type = "integer", default = 20260926L, metavar = "N",
      help = "Seed for --product-sample. Default: %default"),
    optparse::make_option(c("--pooled-from"), type = "character", default = NULL, metavar = "DIR",
      help = "For a run on some of the products (--product-sample; patch 0211): what Stage 2 takes over all products comes from DIR, the stage2b folder of a run on all of them such as the published data/derived/stage2b, and not from the run's own products: Stage 2b's default gamma_V before and after the sigma update, the level of sigma, and the bounds beyond which the tails of gamma are cut (Stage 2a's from ../stage2a). The estimates are then those of the run on all products (scripts/check_products.R). Default: the run's own products"),
    optparse::make_option(c("--defaults-of"), type = "character", default = NULL, metavar = "RELEASE",
      help = "Patch 0182: start from the defaults of an earlier release; any other flag given beside it still counts. 'v0.15.0': annual moments (--stage2-moment-window 1), ridge 0.1 and 0.05, the numeric search, three gamma_V passes, at most 8 refreshes, and one sigma per importer x good, shrunk toward the level. Default: this version's"),
    optparse::make_option(
      c("--stage"),
      type = "character", default = "all",
      help = paste("Which stage(s) to run: 'all', '1', '2a', '2b'.",
                   "'all' runs whatever isn't already cached on disk;",
                   "specific stages require upstream outputs to exist.",
                   "Default: %default"),
      metavar = "STAGE"
    )
  )

  parser <- optparse::OptionParser(
    usage = "%prog [options] --data DIR",
    option_list = option_list,
    description = paste(
      "Three-stage estimation pipeline for Soderbery (2018) heterogeneous",
      "trade elasticities. The defaults are the settings of the current release;",
      "docs/methodology/estimator.md describes the method and every one of them."
    )
  )

  # parse_args() will call quit() on --help or on parse failure when
  # positional_arguments = FALSE and convert_hyphens_to_underscores = TRUE.
  opts <- optparse::parse_args(
    parser, args = args,
    convert_hyphens_to_underscores = TRUE
  )

  # (patch 0182) the defaults of the sigma options depend on one another: one sigma for every cell in the passes and one
  # per product in the finished table, unless the update is off or the run stops at sigma. Set before the checks, so
  # a K that nothing reads is still refused.
  if (is.null(opts$stage2_sigma_target)) opts$stage2_sigma_target <- if (identical(opts$stage2_sigma_update_mode, "import")) "level" else "cell"
  if (is.null(opts$stage2_sigma_publish)) opts$stage2_sigma_publish <- if (identical(opts$stage2_sigma_target, "level") && !isTRUE(opts$stage2_sigma_only)) "product" else "passes"
  if (is.null(opts$stage2_sigma_product_k) && "product" %in% c(opts$stage2_sigma_target, opts$stage2_sigma_publish)) opts$stage2_sigma_product_k <- SIGMA_PRODUCT_K

  validate_cli_opts(opts, parser)

  # (patch 0173b) --stage2-gamma-v-refresh-no-sticky wins over --stage2-gamma-v-refresh-sticky in either order. It has
  # its own dest because two switches sharing one resolve in definition order under optparse 1.7 but in command-line
  # order from optparse 1.8; every reader takes stage2_sticky_lookup.
  if (isTRUE(opts$stage2_sticky_off)) opts$stage2_sticky_lookup <- FALSE

  # (patch 0159) --stage2-tier1-min-dests: the spec string becomes the integer the config carries ('Inf' = every
  # exporter but the reference import-only); validated above
  .t1 <- if (is.null(opts[["min_dests_spec"]])) "2" else as.character(opts[["min_dests_spec"]])
  opts$stage2_tier1_min_dests <- if (tolower(.t1) %in% c("inf", "infinite")) .Machine$integer.max else as.integer(.t1)

  opts
}


#' (patch 0182) Solved importers at which a product's own sigma and the common level count alike, from the two 2% windows
#' of v0.16.0 (docs/results/sigma_product_census_0180.md).
SIGMA_PRODUCT_K <- 5.3

#' (patch 0182) The defaults of an earlier release, as flags: what differs from today's.
RELEASE_DEFAULTS <- list("v0.15.0" = c("--stage2-moment-window", "1", "--shrinkage-lambda", "0.1", "--stage2a-lambda", "0.05",
                                       "--stage2-gradient", "numeric", "--stage2-gamma-v-passes", "3", "--stage2-gamma-v-refresh", "8",
                                       "--stage2-sigma-target", "cell", "--stage2-sigma-publish", "passes"))

#' (patch 0182) `--defaults-of v0.15.0` puts that release's flags first on the command line; of a flag given twice the last
#' one counts, so everything else on the line wins over them.
#' @keywords internal
expand_release_defaults <- function(args) {
  args <- unlist(lapply(args, function(a) if (startsWith(a, "--defaults-of=")) c("--defaults-of", sub("^--defaults-of=", "", a)) else a), use.names = FALSE)
  i <- which(args == "--defaults-of")
  if (!length(i)) return(args)
  v <- if (length(i) == 1L && i < length(args)) args[i + 1L] else ""
  if (!v %in% names(RELEASE_DEFAULTS)) stop(sprintf("--defaults-of takes one release: %s", paste(names(RELEASE_DEFAULTS), collapse = ", ")), call. = FALSE)
  c(RELEASE_DEFAULTS[[v]], args)
}


#' Validate parsed CLI options. Stops with a clear error on invalid input.
#'
#' Runs *before* any data is loaded so the user gets immediate feedback
#' on typos, missing required args, and out-of-range values — instead of
#' a cryptic downstream failure 30 minutes into a Stage 1 run.
#'
#' @keywords internal
validate_cli_opts <- function(opts, parser = NULL) {

  fail <- function(msg) {
    # (patch 0125) the full option list helps a person at the command line; under
    # testthat it only buried the suite's log (every validation test printed
    # it), so it is left out when TESTTHAT is set.
    if (!is.null(parser) && !identical(Sys.getenv("TESTTHAT"), "true")) optparse::print_help(parser)
    stop(msg, call. = FALSE)
  }

  # --- Required ---
  if (is.null(opts$data) || !nzchar(opts$data)) {
    fail("--data is required. Specify the BACI data directory.")
  }
  if (!dir.exists(opts$data)) {
    fail(sprintf("--data='%s' is not a directory (or does not exist).",
                 opts$data))
  }

  # --- Output dir (create if missing) ---
  if (!nzchar(opts$out_dir)) {
    fail("--out-dir cannot be empty.")
  }
  if (!dir.exists(opts$out_dir)) {
    created <- dir.create(opts$out_dir, recursive = TRUE,
                          showWarnings = FALSE)
    if (!created && !dir.exists(opts$out_dir)) {
      fail(sprintf("--out-dir='%s' does not exist and could not be created.",
                   opts$out_dir))
    }
  }

  # --- Enumerated values ---
  if (!opts$agg_level %in% c("hs4", "hs6")) {
    fail(sprintf("--agg-level must be 'hs4' or 'hs6', got: '%s'",
                 opts$agg_level))
  }
  if (!opts[["stage"]] %in% c("all", "1", "2a", "2b")) {
    fail(sprintf("--stage must be one of 'all', '1', '2a', '2b', got: '%s'",
                 opts[["stage"]]))
  }
  if (!opts$bw_lag %in% c("legacy", "calendar", "raw")) {
    fail(sprintf("--bw-lag must be 'legacy', 'calendar' or 'raw', got: '%s'",
                 opts$bw_lag))
  }
  if (!opts$stage2_trim_action %in% c("drop", "flag")) {   # patch 0093
    fail(sprintf("--stage2-trim-action must be 'drop' or 'flag', got: '%s'", opts$stage2_trim_action))
  }
  if (!opts$stage2a_gamma_v_default %in% c("clean", "priors")) {   # patch 0092
    fail(sprintf("--stage2a-gamma-v-default must be 'clean' or 'priors', got: '%s'",
                 opts$stage2a_gamma_v_default))
  }
  if (!opts$exporter_weight %in% c("trade_value", "uniform", "bw_sum")) {   # patch 0091
    fail(sprintf("--exporter-weight must be 'trade_value', 'uniform' or 'bw_sum', got: '%s'",
                 opts$exporter_weight))
  }
  if (!opts$stage2_gradient %in% c("numeric", "analytic", "log")) {
    fail(sprintf("--stage2-gradient must be 'numeric', 'analytic' or 'log', got: '%s'",
                 opts$stage2_gradient))
  }
  if (!opts$stage2_se %in% c("legacy", "posterior", "sandwich")) {
    fail(sprintf("--stage2-se must be 'legacy', 'posterior' or 'sandwich', got: '%s'",
                 opts$stage2_se))
  }
  if (!opts[["stage2_prior"]] %in% c("log", "level", "share", "shiftlog")) fail(sprintf("--stage2-prior must be 'log', 'level', 'share' or 'shiftlog', got: '%s'", opts[["stage2_prior"]]))
  if (!is.numeric(opts$stage2_prior_eps) || opts$stage2_prior_eps <= 0) fail("--stage2-prior-eps must be positive")
  if (!opts$t_parity %in% c("all", "odd", "even", "block-a", "block-b"))
    fail(sprintf("--t-parity must be 'all', 'odd', 'even', 'block-a' or 'block-b', got: '%s'", opts$t_parity))
  if (!is.numeric(opts$stage2_maxit) || opts$stage2_maxit < 1) fail("--stage2-maxit must be a positive integer")
  if (!opts$stage2_ref_export_moment %in% c("off", "on")) fail(sprintf("--stage2-ref-export-moment must be 'off' or 'on', got: '%s'", opts$stage2_ref_export_moment))
  if (!opts$stage2_import_constant %in% c("off", "on")) fail(sprintf("--stage2-import-constant must be 'off' or 'on', got: '%s'", opts$stage2_import_constant))
  if (!opts$stage2_fallback %in% c("legacy", "best")) fail(sprintf("--stage2-fallback must be 'legacy' or 'best', got: '%s'", opts$stage2_fallback))   # patch 0077
  if (!opts$stage2b_prior_source %in% c("all", "estimated")) fail(sprintf("--stage2b-prior-source must be 'all' or 'estimated', got: '%s'", opts$stage2b_prior_source))   # patch 0079
  if (!opts[["stage2_trim"]] %in% c("legacy", "v2")) fail(sprintf("--stage2-trim must be 'legacy' or 'v2', got: '%s'", opts[["stage2_trim"]]))   # patch 0083
  if (!opts$stage2_gamma_v_source %in% c("regional", "table")) fail(sprintf("--stage2-gamma-v-source must be 'regional' or 'table', got: '%s'", opts$stage2_gamma_v_source))   # patch 0085
  if (identical(opts$stage2_gamma_v_source, "table") && !(nzchar(opts$stage2_gamma_v_table) && file.exists(opts$stage2_gamma_v_table))) fail(sprintf("--stage2-gamma-v-source table needs --stage2-gamma-v-table pointing at an existing .rds, got: '%s'", opts$stage2_gamma_v_table))   # patch 0085
  if (!opts$stage2_export_period_count %in% c("rows", "panel")) fail(sprintf("--stage2-export-period-count must be 'rows' or 'panel', got: '%s'", opts$stage2_export_period_count))   # patch 0085
  if (is.na(opts$stage2_gamma_v_passes) || opts$stage2_gamma_v_passes < 1L) fail(sprintf("--stage2-gamma-v-passes must be an integer >= 1, got: '%s'", opts$stage2_gamma_v_passes))   # patch 0086
  # patch 0152 (the three sigma-update flags; absent == default, since tests build partial opts and parse_cli.R is sourced alone)
  .su_mode <- if (is.null(opts$stage2_sigma_update_mode)) "off" else opts$stage2_sigma_update_mode
  .su_passes <- if (is.null(opts$stage2_sigma_update_passes)) 1L else opts$stage2_sigma_update_passes
  .su_scope <- if (is.null(opts$stage2_sigma_update_scope)) "2a2b" else opts$stage2_sigma_update_scope   # patch 0167: absent == 2a2b
  if (!.su_mode %in% c("off", "import")) fail(sprintf("--stage2-sigma-update must be 'off' or 'import', got: '%s'", .su_mode))
  if (is.na(.su_passes) || .su_passes < 1L) fail(sprintf("--stage2-sigma-update-passes must be an integer >= 1, got: '%s'", .su_passes))
  if (isTRUE(opts$stage2_sigma_only) && (.su_mode != "import" || !is.null(opts$stage2b_refresh_from)))   # patch 0177
    fail("--stage2-sigma-only stops at the sigma update: it needs --stage2-sigma-update import and cannot continue another run's refreshes")
  .su_b <- if (is.null(opts$stage2_sigma_shrink_b)) NA_real_ else opts$stage2_sigma_shrink_b
  if (!is.na(.su_b) && (!is.finite(.su_b) || .su_b < 0 || .su_b >= 1)) fail(sprintf("--stage2-sigma-shrink must be in [0, 1) (0 = off), got: '%s'", .su_b))   # patch 0154/0155
  .stg <- if (is.null(opts$stage2_sigma_target)) "cell" else opts$stage2_sigma_target   # patch 0179: absent == cell, every release
  if (length(.stg) != 1L || !.stg %in% c("cell", "level", "product")) fail(sprintf("--stage2-sigma-target must be 'cell', 'level' or 'product', got: '%s'", .stg))
  if (.stg != "cell" && .su_mode != "import") fail("--stage2-sigma-target level and product read the sigma update: they need --stage2-sigma-update import")
  if (.stg == "product" && (is.null(opts$stage2_sigma_product_k) || !is.finite(opts$stage2_sigma_product_k) || opts$stage2_sigma_product_k < 0))
    fail("--stage2-sigma-target product needs --stage2-sigma-product-k, a number >= 0 (analysis/sigma_product_census.R)")
  .spb <- if (is.null(opts$stage2_sigma_publish)) "passes" else opts$stage2_sigma_publish   # patch 0181: absent == passes, every release
  if (length(.spb) != 1L || !.spb %in% c("passes", "product")) fail(sprintf("--stage2-sigma-publish must be 'passes' or 'product', got: '%s'", .spb))
  if (.spb == "product" && (.stg != "level" || isTRUE(opts$stage2_sigma_only))) fail("--stage2-sigma-publish product sets the products' sigma in the finished table of a run at one sigma: it needs --stage2-sigma-target level and no --stage2-sigma-only")
  if (.spb == "product" && (is.null(opts$stage2_sigma_product_k) || !is.finite(opts$stage2_sigma_product_k) || opts$stage2_sigma_product_k < 0))
    fail("--stage2-sigma-publish product needs --stage2-sigma-product-k, a number >= 0 (analysis/sigma_product_census.R)")
  if (.stg != "product" && .spb != "product" && !is.null(opts$stage2_sigma_product_k)) fail("--stage2-sigma-product-k is read with --stage2-sigma-target product or --stage2-sigma-publish product only")
  .t1 <- if (is.null(opts[["min_dests_spec"]])) "2" else as.character(opts[["min_dests_spec"]])   # patch 0159
  if (!tolower(.t1) %in% c("inf", "infinite")) { .t1n <- suppressWarnings(as.integer(.t1)); if (is.na(.t1n) || .t1n < 1L) fail(sprintf("--stage2-tier1-min-dests must be an integer >= 1 or 'Inf', got: '%s'", .t1)) }
  if (!.su_scope %in% c("2b", "2a2b")) fail(sprintf("--stage2-sigma-update-scope must be '2b' or '2a2b', got: '%s'", .su_scope))   # patch 0161
  # patch 0165 (absent == default, as above)
  .sp <- if (is.null(opts$stage2_sigma_profile)) "closed" else opts$stage2_sigma_profile   # patch 0167: absent == closed
  if (!.sp %in% c("grid", "closed", "both")) fail(sprintf("--stage2-sigma-profile must be 'grid', 'closed' or 'both', got: '%s'", .sp))
  .gvr <- if (is.null(opts$stage2_gamma_v_refresh)) 8L else opts$stage2_gamma_v_refresh   # patch 0169: absent == 8, the cap under the stop rule (2 in 0168, 1 in 0167)
  if (is.na(.gvr) || .gvr < 0L) fail(sprintf("--stage2-gamma-v-refresh must be an integer >= 0, got: '%s'", .gvr))
  .gvu <- if (is.null(opts$stage2_refresh_until)) 0.01 else opts$stage2_refresh_until   # patch 0169: absent == 0.01
  if (length(.gvu) != 1L || is.na(.gvu) || !is.finite(.gvu) || .gvu < 0 || .gvu >= 1)
    fail(sprintf("--stage2-gamma-v-refresh-until must be in [0, 1) (0 = no stop rule), got: '%s'", .gvu))
  .gvd <- if (is.null(opts$stage2_damp_weight)) 1 else opts$stage2_damp_weight   # patch 0170: absent == 1, undamped
  if (length(.gvd) != 1L || is.na(.gvd) || !is.finite(.gvd) || .gvd <= 0 || .gvd > 1)
    fail(sprintf("--stage2-gamma-v-refresh-damp must be in (0, 1] (1 = undamped), got: '%s'", .gvd))
  .gvs <- if (is.null(opts$stage2_damp_from)) 3L else opts$stage2_damp_from
  if (length(.gvs) != 1L || is.na(.gvs) || .gvs < 2L)
    fail(sprintf("--stage2-gamma-v-refresh-damp-from must be an integer >= 2 (the first refresh has no previous refresh lookup), got: '%s'", .gvs))
  .gst <- if (is.null(opts$stage2_sticky_lookup)) TRUE else opts$stage2_sticky_lookup    # patch 0173: absent == on (the default)
  .gso <- if (is.null(opts$stage2_sticky_off)) FALSE else opts$stage2_sticky_off         # patch 0173b: --stage2-gamma-v-refresh-no-sticky, absent == not given
  for (.gsw in list(.gst, .gso))
    if (!is.logical(.gsw) || length(.gsw) != 1L || is.na(.gsw)) fail(sprintf("--stage2-gamma-v-refresh-sticky / --stage2-gamma-v-refresh-no-sticky are switches, got: '%s'", format(.gsw)))
  .gsf <- if (is.null(opts$stage2_sticky_from)) 3L else opts$stage2_sticky_from
  if (length(.gsf) != 1L || is.na(.gsf) || .gsf < 2L)
    fail(sprintf("--stage2-gamma-v-refresh-sticky-from must be an integer >= 2 (the first refresh has no previous refresh lookup), got: '%s'", .gsf))
  # patch 0167 (absent == default)
  .tst <- if (is.null(opts$stage2_trim_sigma_tail)) "auto" else opts$stage2_trim_sigma_tail
  if (!.tst %in% c("auto", "on", "off")) fail(sprintf("--stage2-trim-sigma-tail must be 'auto', 'on' or 'off', got: '%s'", .tst))
  .sun <- if (is.null(opts$stage2_sigma_update_unprofiled)) "level" else opts$stage2_sigma_update_unprofiled
  if (!.sun %in% c("level", "stage1")) fail(sprintf("--stage2-sigma-update-unprofiled must be 'level' or 'stage1', got: '%s'", .sun))
  if (!is.null(opts$stage2b_resume_from)) {
    if (!identical(opts$stage2_sigma_update_mode, "import")) fail("--stage2b-resume-from resumes at the sigma update: it needs --stage2-sigma-update import")
    if (!file.exists(opts$stage2b_resume_from)) fail(sprintf("--stage2b-resume-from: file not found: %s", opts$stage2b_resume_from))
  }
  if (!is.null(opts$stage2b_refresh_from)) {   # patch 0169
    if (is.null(opts$stage2b_resume_from)) fail("--stage2b-refresh-from continues an earlier run's gamma_V refreshes: it needs --stage2b-resume-from (the gamma_V-final table that run started its update from)")
    if (!dir.exists(opts$stage2b_refresh_from)) fail(sprintf("--stage2b-refresh-from: not a directory: %s", opts$stage2b_refresh_from))
    if (!is.null(opts$out_dir) && dir.exists(opts$out_dir) &&
        identical(normalizePath(opts$stage2b_refresh_from, winslash = "/"), normalizePath(opts$out_dir, winslash = "/")))
      fail("--stage2b-refresh-from must name the earlier run's folder, not this run's --out-dir (this run writes the tables it reads from there)")
    if (.gvr < 1L) fail("--stage2b-refresh-from: --stage2-gamma-v-refresh must allow at least one refresh")
    if (!identical(as.integer(.su_passes), 1L)) fail("--stage2b-refresh-from continues a run with one sigma-update pass (--stage2-sigma-update-passes 1)")
  }
  if (!is.null(opts$stage2_sigma_update_trim_grid)) {
    .tg <- parse_trim_grid(opts$stage2_sigma_update_trim_grid)
    if (is.null(.tg)) fail(sprintf("--stage2-sigma-update-trim-grid must be a comma-separated list of positive thresholds or 'off', got: '%s'", opts$stage2_sigma_update_trim_grid))
  }
  if (!opts$stage2_sigma_edge %in% c("publish", "fallback")) fail(sprintf("--stage2-sigma-edge must be 'publish' or 'fallback', got: '%s'", opts$stage2_sigma_edge))   # patch 0086
  if (!opts$stage2_export_moment %in% c("share", "value")) fail(sprintf("--stage2-export-moment must be 'share' or 'value', got: '%s'", opts$stage2_export_moment))   # patch 0110
  if (!opts$stage2a_handoff_rows %in% c("all", "published")) fail(sprintf("--stage2a-handoff-rows must be 'all' or 'published', got: '%s'", opts$stage2a_handoff_rows))   # patch 0110
  if (!opts$stage2_export_total %in% c("quantity", "all")) fail(sprintf("--stage2-export-total must be 'quantity' or 'all', got: '%s'", opts$stage2_export_total))   # patch 0107
  if (!opts$stage2_reference_rule %in% c("periods_value", "periods_stable", "value")) fail(sprintf("--stage2-reference-rule must be 'periods_value', 'periods_stable' or 'value', got: '%s'", opts$stage2_reference_rule))   # patch 0105
  if (!opts$stage2_sigma_pole_rule %in% c("none", "fallback")) fail(sprintf("--stage2-sigma-pole-rule must be 'none' or 'fallback', got: '%s'", opts$stage2_sigma_pole_rule))   # patch 0099
  if (!is.finite(opts$stage2_sigma_pole_se) || opts$stage2_sigma_pole_se <= 0) fail(sprintf("--stage2-sigma-pole-se must be a positive number, got: %s", opts$stage2_sigma_pole_se))
  if (!(is.finite(opts$stage1_sigma_cap) && opts$stage1_sigma_cap > 1)) fail(sprintf("--stage1-sigma-cap must be a number > 1, got: '%s'", opts$stage1_sigma_cap))   # patch 0084
  if (!opts$stage1_capped_omega %in% c("keep", "drop")) fail(sprintf("--stage1-capped-omega must be 'keep' or 'drop', got: '%s'", opts$stage1_capped_omega))   # patch 0084
  if (!is.na(opts$stage2_sigma_fallback_pin) && !(is.finite(opts$stage2_sigma_fallback_pin) && opts$stage2_sigma_fallback_pin > 1)) fail(sprintf("--stage2-sigma-fallback-pin must be a number > 1 or omitted, got: '%s'", opts$stage2_sigma_fallback_pin))   # patch 0084
  if (!is.numeric(opts$product_sample) || opts$product_sample <= 0 || opts$product_sample > 1) fail("--product-sample must be in (0, 1]")
  if (!is.null(opts$pooled_from) && !dir.exists(opts$pooled_from)) fail(sprintf("--pooled-from: no folder %s", opts$pooled_from))   # patch 0211
  if (!opts$stage2_ridge_domain %in% c("legacy", "all")) {
    fail(sprintf("--stage2-ridge-domain must be 'legacy' or 'all', got: '%s'",
                 opts$stage2_ridge_domain))
  }
  if (!opts$stage1_hliml %in% c("bfgs", "closed", "both")) {
    fail(sprintf("--stage1-hliml must be 'bfgs', 'closed' or 'both', got: '%s'",
                 opts$stage1_hliml))
  }
  # (patch 0132) the two experiment flags
  if (!is.null(opts$stage1_reference_rule) && !opts$stage1_reference_rule %in% c("levels", "stable"))
    fail(sprintf("--stage1-reference-rule must be 'levels' or 'stable', got: '%s'", opts$stage1_reference_rule))
  if (!is.null(opts$stage2_ridge_scale) && !opts$stage2_ridge_scale %in% c("none", "cell"))
    fail(sprintf("--stage2-ridge-scale must be 'none' or 'cell', got: '%s'", opts$stage2_ridge_scale))
  if (identical(opts$stage2_ridge_scale, "cell") &&
      !(!is.null(opts$stage2_ridge_tau2) && is.finite(opts$stage2_ridge_tau2) && opts$stage2_ridge_tau2 > 0))
    fail("--stage2-ridge-scale cell needs --stage2-ridge-tau2 > 0")
  # (patch 0175)
  for (.mw in c("stage1", "stage2")) {
    .v <- opts[[paste0(.mw, "_moment_window")]]
    if (!is.null(.v) && !(length(.v) == 1L && .v %in% c(1L, 3L))) fail(sprintf("--%s-moment-window must be 1 or 3, got: '%s'", .mw, .v))
  }
  if (!is.na(opts$stage1_uv_trim) && !(is.finite(opts$stage1_uv_trim) && opts$stage1_uv_trim > 0)) {
    fail(sprintf("--stage1-uv-trim must be a positive number or omitted, got: '%s'", opts$stage1_uv_trim))
  }
  if (!opts$stage1_edge_se %in% c("none", "hncs")) {
    fail(sprintf("--stage1-edge-se must be 'none' or 'hncs', got: '%s'", opts$stage1_edge_se))
  }
  if (!opts$stage1_step2_vce %in% c("legacy", "kclass")) {
    fail(sprintf("--stage1-step2-vce must be 'legacy' or 'kclass', got: '%s'", opts$stage1_step2_vce))
  }
  if (!opts$stage1_negative_omega %in% c("floor", "reject")) {
    fail(sprintf("--stage1-negative-omega must be 'floor' or 'reject', got: '%s'",
                 opts$stage1_negative_omega))
  }
  if (!opts$stage1_cf_admissibility %in% c("legacy", "strict")) {
    fail(sprintf("--stage1-cf-admissibility must be 'legacy' or 'strict', got: '%s'",
                 opts$stage1_cf_admissibility))
  }

  # --- Year range ---
  if (!is.numeric(opts$minyear) || opts$minyear < 1900L ||
      opts$minyear > 2100L) {
    fail(sprintf("--minyear must be a reasonable year, got: %s",
                 as.character(opts$minyear)))
  }
  # NA = unset = use all data; only validate when actually provided
  if (!is.na(opts$maxyear)) {
    if (opts$maxyear < opts$minyear) {
      fail(sprintf("--maxyear (%d) must be >= --minyear (%d).",
                   opts$maxyear, opts$minyear))
    }
  }

  # --- Numeric ranges ---
  if (opts$ncores < 1L) {
    fail(sprintf("--ncores must be >= 1, got: %d", opts$ncores))
  }
  if (opts$shrinkage_lambda < 0) {
    fail(sprintf("--shrinkage-lambda must be >= 0, got: %g",
                 opts$shrinkage_lambda))
  }
  .l2a <- if (is.null(opts$stage2a_lambda)) 0.05 else opts$stage2a_lambda   # patch 0177
  if (length(.l2a) != 1L || !is.finite(.l2a) || .l2a < 0) fail(sprintf("--stage2a-lambda must be a number >= 0, got: '%s'", .l2a))

  invisible(TRUE)
}


#' (patch 0165) --stage2-sigma-update-trim-grid "1.5,3,off" -> c(1.5, 3, NA): NA is no unit-value trim
#' (prepare_data()'s own reading of an NA threshold). NULL when any entry is neither a positive number nor
#' 'off' / 'none' / 'inf'.
parse_trim_grid <- function(spec) {
  if (is.null(spec) || !nzchar(trimws(spec))) return(NULL)
  parts <- trimws(strsplit(as.character(spec), ",", fixed = TRUE)[[1L]])
  vals <- vapply(parts, function(p) {
    if (tolower(p) %in% c("off", "none", "inf", "infinite")) return(NA_real_)
    v <- suppressWarnings(as.numeric(p)); if (is.na(v) || !is.finite(v) || v <= 0) -1 else v
  }, numeric(1), USE.NAMES = FALSE)
  if (!length(vals) || any(!is.na(vals) & vals < 0)) return(NULL)
  vals
}
