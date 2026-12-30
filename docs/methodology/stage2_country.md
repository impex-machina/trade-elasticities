# Stage 2 — Country gamma with fixed σ and shrinkage

> **Note:** Originally written as `stage2_liml_202605/README.md` in the
> pre-refactor working directory. Reflects the May 2026 production run.
> The `data/legacy/...` paths below are the historical record of the
> legacy run; that tree is **not** part of this repository. It is
> preserved at the projects-tree `_archive/` and on S3
> (`s3://trade-elast-baci-hs92-v202601-hs4/legacy_pipeline_archive_pre_hs6_padding_fix/`).
>
> **Which numbers are current (patch 0092, 2026-10-10).** The sections
> "Output schema", "SE status table breakdown", "Exposure quantiles",
> "Headline numbers", "Sigma provenance breakdown" and "Reproducibility" below
> describe the May-2026 legacy run (8.13M rows, 20 columns, 60.7% `ok`,
> fallback σ 2.91) and are kept as its record. The shipped table's numbers
> are the README's, regenerated from `results/*.json` at every release; the
> schema is the README's column tables (33 columns since v0.16.1, in two files
> since v0.17.0), and which number varies by product, by importer and by exporter
> is the table the README opens with. The dated
> sections from "## Log-ridge domain" onward are the methodology record of
> the releases from v0.7.4 on. From patch 0109 a census the README quotes is
> checked against the shipped table's sha256 (`pick_census()` in
> `scripts/build_readme.R`): one computed on an earlier table is printed with
> its vintage rather than as the shipped table's.
> The reproducibility section at the end documents the *legacy* workflow
> as a historical record; the equivalent CLI-driven workflow will be
> documented once parity is verified. See the Provenance section of
> `README.md`.

Stage 2 output: Soderbery (2018) three-stage fixed-sigma + shrinkage
estimator. Sigma input from Stage 1 LIML (see `stage1_liml.md`).

Produced: 2026-05-12 (initial Stage 2a + 2b run), 2026-05-13 (provenance
tagging + inspection), 2026-05-14 (Stage 2b re-run with γ standard errors
via penalized Gauss-Newton; SE-enabled heterogeneity report). See
`refactor_history.md` for the code inventory.

## Files

All filenames below are relative to `data/legacy/stage2_liml_202605/`
in the archived legacy tree (see top note).

### Country-level (Stage 2b — the main deliverable)

| File | Description |
|------|-------------|
| `baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds` | Translated LIML output (LIML rows + `gamma_common` renamed to `gamma`, `status == "ok"` mapped to `convergence == 0L`). This is the actual file Stage 2 consumed. |
| `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` | **Primary analytical output.** 8.13M cell-exporter rows with γ point estimates, standard errors, status flags, and identification exposure. 15-column schema (see below). |
| `baci_hs92_v202601_elast_country_hs4_fixed_sigma.csv` | CSV mirror of the above |
| `baci_hs92_v202601_elast_country_hs4_fixed_sigma_tagged.rds` | Superset with `sigma_provenance` column (`LIML` vs `fallback_median`). Use this for analyses combining γ-SE-based filtering with σ-source filtering. |
| `baci_hs92_v202601_elast_country_hs4_fixed_sigma_tagged.csv` | CSV mirror |
| `baci_hs92_v202601_elast_country_hs4_summary.rds` | Per-product summary table |
| `baci_hs92_v202601_elast_country_hs4_summary.txt` | Human-readable summary report |

### Regional (Stage 2a)

| File | Description |
|------|-------------|
| `baci_hs92_v202601_elast_regional_hs4_fixed_sigma.rds` | Stage 2a regional gamma estimates. 442,525 rows. Sigma column = regional median of country-level LIML sigma (not directly comparable to country file's sigma). |
| `baci_hs92_v202601_elast_regional_hs4_fixed_sigma.csv` | CSV mirror |
| `baci_hs92_v202601_elast_regional_hs4_summary.rds` | Per-product summary |
| `baci_hs92_v202601_elast_regional_hs4_summary.txt` | Human-readable summary |

### Analysis outputs (2026-05-14 SE-enabled heterogeneity report)

The full heterogeneity report and its supporting CSVs/figures (the
2026-05-14 legacy run) are retained in the project's local archive and are
not part of the published repository. The headline findings are summarized
below.

| File | Description |
|------|-------------|
| `heterogeneity_sensitivity_grid.csv` | 18-row table: ratios under each (CV, mode) combination, both sides |
| `heterogeneity_hs_section_se_strict.csv` | R1 by HS section in the SE-strict CV<0.5 sample |
| `matched_hs4_cv_{strict,medium,loose}.csv` | Per-HS4 matched comparison vs Soderbery at each CV |
| `figures/` | Three plots referenced by the report (γ density, σ-γ joint, R1 by HS section). Not migrated into the new repo; available in the legacy snapshot. |

The σ-γ ridge follow-up analysis is at
`docs/methodology/sigma_gamma_ridge.md`.

### Logs (in `data/legacy/stage2_liml_202605/` if present in the snapshot)

| File | Description |
|------|-------------|
| `stage2_full.log` | Original Stage 2a + 2b runner log (2026-05-12) |
| `stage2b_full.log` | Re-run log with SE methodology (2026-05-14) |
| `inspection_country.log` | Output of `inspect_country.R` against the tagged file |

## Output schema (country-level, 15 columns)

> *May-2026 legacy run; the current numbers are in the README (see the note at the top of this file).*

| Column | Type | Description |
|--------|------|-------------|
| `importer` | character | ISO numeric importer code |
| `exporter` | character | ISO numeric exporter code |
| `good` | character | HS4 product code |
| `sigma` | numeric | Elasticity of substitution. From Stage 1 LIML or global median fallback |
| `gamma` | numeric | Inverse export supply elasticity |
| `gamma_se` | numeric | Penalized Gauss-Newton standard error on γ. NA if not estimable (see status column) |
| `gamma_se_status` | character | SE quality flag: `ok`, `boundary`, `plateau`, `non_converged`, `singular`, `tier3_prior`, `insufficient_df`, or NA for legacy all-tier3 cells |
| `gamma_exposure` | integer | Count of residual rows contributing to γ identification. Low values (≤2) indicate weak identification |
| `gamma_shrink_wt` | numeric | Effective-shrinkage diagnostic: share of curvature at the optimum contributed by the log-ridge prior (0 = pure data, 1 = pure prior). NA for Tier-3 rows, non-converged cells and cells with too few moment rows for a variance (`insufficient_df`); a `boundary` or `plateau` row has a weight and no SE. *Added in v0.4.0; absent in earlier outputs.* |
| `ref_exporter` | character | Reference exporter chosen for this (importer, good) cell |
| `convergence` | integer | optim() convergence code. 0 = converged, -1 = prior-assigned (Tier 3), other = non-convergence |
| `obj_value` | numeric | Final SSR at optimizer convergence |
| `tier` | integer | 0 = reference, 1 = full identification, 2 = import-side only, 3 = prior-assigned |
| `avg_trade` | numeric | Average bilateral trade value at the cell (for trade-weighted aggregations) |
| `opt_tariff` | numeric | Optimal-tariff at the cell, computed from Tier 0/1/2 exporters only |
| `opt_tariff_all` | numeric | Optimal-tariff at the cell, computed from all exporters including Tier 3 imputations |

## Standard errors methodology

γ standard errors use **penalized Gauss-Newton**:

```
V(γ̂) = σ̂² · (J'WJ + 2λ · diag(1/γ̂²))⁻¹
```

where J is the residual Jacobian at the optimum (analytic, computed by
`src/het_obj_fixed_sigma_jacobian_rcpp.cpp`), W is the diagonal weight
matrix, σ̂² = SSR/df, and λ is the shrinkage parameter from Stage 2b
config (0.1 by default).

Three methodology notes worth flagging:

1. **Don't use `optim()$hessian` directly for NLS SE.** It returns the full
   Hessian of the SSR, which includes residual×second-derivative terms.
   For strongly nonlinear models like Soderbery's, this overestimates the
   variance by ~50%. We use the Gauss-Newton matrix J'WJ instead, computed
   from the analytic Jacobian.

2. **Sandwich-robust SE is wrong for this NLS structure.** Despite being
   the "robust" textbook choice, Monte Carlo testing shows the sandwich
   formula systematically underestimates true variance by ~30% in this
   setting (residual-Jacobian correlation at the NLS optimum violates
   the i.i.d. assumption behind sandwich derivation). Gauss-Newton is the
   correct formula here.

3. **Under shrinkage, the prior Hessian must be included.** Standard
   Gauss-Newton overstates SE by ~30% in shrinkage regime; adding
   `2λ · diag(1/γ̂²)` to J'WJ brings calibration within 5% of empirical
   variability.

4. **The reference exporter's γ_k is identified only through the export
   side of the other exporters (patch 0062, 2026-09-22 fresh-eyes
   review).** The import side supplies one time-averaged Eq. (10) moment
   per non-reference exporter, each involving only (γ_j, γ_k): J
   equations in J + 1 unknowns. The reference exporter has no Eq. (11)
   row of its own (`build_export_moments()` runs over the Tier-1
   non-reference exporters), so γ_k is pinned by the over-identification
   the Tier-1 export rows add: each such row identifies its own γ_j
   directly, and the corresponding import-side equation then identifies
   γ_k. In a cell with no Tier-1 exporter the system is short by one
   equation and only the log-ridge prior (λ) identifies γ_k; at the
   production tier mix (about 70% of rows Tier 1) this is rare, and
   `gamma_exposure` / `gamma_shrink_wt` on the `tier == 0` row show it
   cell by cell.

The full derivation is at `stage2_derivation.md`. The SE calibration was
verified by Monte Carlo; the original `monte_carlo_se*.R` scripts were lost
during the refactor and are not recoverable. A single reconstructed harness,
`monte_carlo_se.R`, lives in `validation/`, and its summary output is
`se_calibration_mc_summary.csv`.

### Variance formula (patches 0069/0070; v0.7.4 default `sandwich`)

`J'WJ` is the Gauss–Newton Hessian of the *half* objective (SSR/2 + (λ/2)Σ(ln γ − ln g)²), whose ridge curvature at the prior is λ/γ². The formula shipped through v0.7.3, `s²(J'WJ + 2λ/γ²)⁻¹`, added the ridge in full-objective units to a data term in half-objective units. Writing x = J'WJ/P with P = λ/γ², the sampling variance of the penalized estimator is `s² A⁻¹ J'WJ A⁻¹` with A = J'WJ + P (→ 0 as the prior dominates, → `s²(J'WJ)⁻¹` as the data dominate), and the legacy formula's ratio to it is 1 + 1/(x² + 2x): ≈ 1 for x ≥ 3, 1.33 at x = 1, 13 at x = 0.04. The Pillar-3 Monte Carlo sits at x ≈ 2 (its unpenalized-GN overshoot of 48% and penalized-GN 8% both follow from that x), where legacy is within 6% of the sampling SD; the shipped table's median `gamma_shrink_wt` of 0.98 (v0.7.3) corresponded to x ≈ 0.04.

`--stage2-se {sandwich|posterior|legacy}` (config `stage2_se`, checkpoint-stamped) selects: `sandwich` (v0.7.4 default, and the rule for an absent key) = the sampling variance above; `posterior` = `s²(J'WJ + λ/γ²)⁻¹`, a posterior-style variance under the ridge read as a prior — not shipped, because λ is a tuning constant rather than a calibrated prior precision, so the number has no definition of its own; `legacy` = the v0.7.3 reproducer. The same ridge curvature (λ/γ² except under legacy) enters `compute_dgamma_dsigma()`, so `dgamma_dsigma`, `gamma_se_total` and the `sigma_robust` screen move with the form (at production shrinkage the legacy derivative is ≈ 0.4× the exact implicit-function derivative, the λ/γ² one ≈ 0.8–0.9×; the remainder is the Gauss–Newton approximation). `gamma_shrink_wt` is P/(J'WJ + P) with the P of the chosen form: the implied data share is 1 − s under sandwich/posterior and 2(1−s)/(2−s) under legacy (`analysis/stage2_shrinkage_census.R --shrink-wt-def`).

**v0.7.4-rc A/B (points bit-identical across the three passes, `gate_points.txt`).** Median `gamma_se` legacy 0.547 / posterior 0.736 / sandwich 0.165 on a median γ of 0.658; `gamma_se_total` 0.484 → 0.127 (sandwich); `sigma_robust` TRUE 23.9% → 23.3%. Reading rule for consumers: when `gamma_shrink_wt` is near 1 the estimate is mostly the good-level prior, and a small `gamma_se` reflects the stability of that shrunk estimate, not information about γ — read the two columns together. Calibration: on the structural DGP at production shrinkage the sandwich SE is 1.1–2.5× the empirical sampling SD at T ≤ 50 (conservative) against 5–20× for legacy (`audit_experiments2.R`, Experiment D); Pillar 3 captures the shipped form since patch 0076 (`pen_sandwich` in `se_calibration_mc_summary.csv`, five regimes: the original 2×2 grid, whose λ = 0.1 cells sit at `gamma_shrink_wt` ≈ 0.26, plus a *prod-shrink* regime with the design scaled so that `gamma_shrink_wt` ≈ 0.90, the shipped table's median). The shipped SE's median ratio to the empirical sampling SD is 0.98–1.03 across the five regimes and 1.03 in the production-shrinkage regime, where the legacy formula gives 2.19, the White sandwich 8.0 and the unpenalized GN 9.3 — the legacy factor being √(1 + 1/(x² + 2x)) = 2.24 at x = J'WJ/P = 0.12, as derived above. Numbers in `results/pillar3_summary.json`. Stage 2a's SE columns in v0.7.4 are legacy-form (the regional pass ran before the SE decision; nothing downstream consumes them — priors and lookups use the regional points) and are re-run under the default at the next box session.

## SE status table breakdown

> *May-2026 legacy run; the current numbers are in the README (see the note at the top of this file).*

| Status | Count | Share | Interpretation |
|--------|-------|-------|-----------------|
| `ok` | 4,932,371 | 60.70% | Finite SE, calibrated. Safe for inference |
| `tier3_prior` | 2,088,554 | 25.70% | Tier 3 row; γ assigned from prior, no SE |
| `boundary` | 561,812 | 6.91% | γ < 0.01 (at lower bound); SE undefined |
| `non_converged` | 300,914 | 3.70% | optim convergence != 0 |
| `plateau` | 93,485 | 1.15% | γ > 5; SE undefined |
| NA | 67,826 | 0.83% | Legacy all-tier3 early-return cells (tier 0 ref + tier 3 prior-assigned) |
| `singular` | 51,600 | 0.63% | J'WJ + λH_prior numerically singular |
| `insufficient_df` | 29,836 | 0.37% | Fewer observations than parameters |

The 60.7% with `ok` SE is the strongest subset for SE-based downstream
filtering (CV cuts, confidence intervals).

## Exposure quantiles

| 0% | 25% | 50% | 75% | 100% |
|----|-----|-----|-----|------|
|  1 |  2  |  2  |  2  | 211  |

Median exposure of 2 reflects HS4 thinness: most (importer, exporter, HS4)
cells have only a few residual rows after period_count filtering. Cells with
exposure ≤2 have SEs that correctly reflect weak identification.

## Headline numbers

> *May-2026 legacy run; the current numbers are in the README (see the note at the top of this file).*

- 1,240 HS4 products × 233 importers × 233 exporters covered
- Stage 2b country output: 8,126,398 cell-exporter rows
  - Tier 1 (full identification): 70.6%
  - Tier 3 (prior-assigned): 26.3%
  - Tier 0 (reference exporter): 3.0%
  - Tier 2 (import-side only): 0.2%
- True convergence rate (among Tier 0/1/2 only): 94.63%
- γ SE coverage (status == `ok`): 60.7%

## Sigma provenance breakdown

> *May-2026 legacy run; the current numbers are in the README (see the note at the top of this file).*

| Provenance | Rows | Share |
|------------|------|-------|
| `LIML` (cell-specific from Stage 1) | 5,775,087 | 71.07% |
| `fallback_median` (global median 2.911845) | 2,351,311 | 28.93% |

Cross-checked: 0 mismatches in 1,000-row spot-check between Stage 2 sigma
and Stage 1 LIML sigma for `LIML`-tagged rows. All `fallback_median` rows
have sigma exactly 2.911845.

Fallback is concentrated in:
- Tier 1 rows: 27% of Tier 1 rows have fallback sigma. **These rows had
  gamma genuinely optimized against the wrong sigma.** Their gamma
  estimates are biased to the extent the true cell sigma deviates from
  the global median 2.911845.
- Tier 3 rows: 33% of Tier 3 rows have fallback. Less consequential
  since Tier 3 gamma is prior-assigned, not optimized.
- Concentrated in agricultural HS4 codes (0901 coffee, 0402 milk/cream,
  0804 dates/figs, 0902 tea, etc.) — products with seasonality and
  unit-value heterogeneity that defeat LIML identification.

## σ-γ ridge diagnostic

A standard concern with Feenstra-style estimators is the σ-γ identification ridge: when σ and γ are estimated jointly, the objective surface has a near-flat ridge along which different (σ, γ) combinations fit the data nearly equally well. Soderbery's three-stage approach is designed to break this by estimating σ first via LIML, then conditioning on σ to estimate γ.

Empirical check: Spearman ρ between σ and γ in the SE-strict (CV<0.5) sample, under three filtering regimes:

| Sample | ρ(σ, γ) | Interpretation |
|--------|---------|-----------------|
| Full SE-strict (incl. fallback) | −0.232 | Apparent correlation driven by σ-fallback stripe |
| LIML-only, unweighted | −0.092 | Ridge effectively broken |
| LIML-only, IPW-weighted | −0.099 | Same conclusion after correcting for LIML selection bias |

The full-sample ρ = −0.23 is an artifact: the global-median sigma fallback (2.911845) creates a vertical stripe in the joint distribution, and cells in that stripe have slightly elevated γ on average, manufacturing a spurious negative correlation when σ varies.

On the LIML-only subsample (where σ is genuinely cell-specific), ρ collapses to −0.09. Inverse-propensity weighting on (HS section, importer region, log avg_trade) — the observable predictors of LIML success — barely moves the correlation, so the residual −0.10 is not a selection artifact either. It is probably real, mild economic structure (products with higher σ also tending to have slightly lower γ).

See `sigma_gamma_ridge.md` for the full diagnostic.

## Log-ridge domain (patches 0068/0070; v0.7.4 default `all`)

The Stage-2 objective is `sum_rows w_r r_r(gamma)^2 + lambda * sum_i (ln gamma_i - ln g)^2`. Through v0.7.3 the ridge was applied only to coordinates with `gamma_i > 1e-5` while the L-BFGS-B lower bound is `1e-6`, so the band `(1e-6, 1e-5]` was penalty-free and the penalty just above it was `lambda (ln 1e-5 - ln g)^2` — about 11 objective units at `lambda = 0.1` beside a data SSR of order `1e-2 .. 1`. A line search that carried a coordinate below `1e-5` saw the objective fall by that amount and accepted; inside the band the ridge gradient is zero and the data gradient too small to climb out. On the structural DGP the v0.7.3 objective parked 1.5–6% of coordinates there under strong data pull (14–52% of cells with at least one) and an objective penalizing every coordinate never did.

On the shipped v0.7.3 tables (`results/stage2_shrinkage_census.json`, Block A count of 2026-09-25): 828,294 of 4,992,699 directly estimated Stage-2b rows (16.6%) sat at the `1e-6` floor, 13 log units below their prior (tier 0 9.0%, tier 1 16.9%, tier 2 14.3%); 61.7% of cells contained a floor exporter and 8.8% had their *reference* exporter there; those rows were the entire `gamma_se_status = boundary` population (11.3% of all rows); Stage 2a had 14.4% of its estimated rows at the floor and 39 of 1,240 goods a floor prior; the cell-level median `opt_tariff` was 0.526 with floor cells and 0.736 without.

`--stage2-ridge-domain {all|legacy}` (config `stage2_ridge_domain`, checkpoint-stamped): `all` (v0.7.4 default, and the rule for an absent key) penalizes every coordinate with `gamma_i > 0`; `legacy` reproduces every release through v0.7.3. The analytic gradient and the pure-R fallback follow the same switch.

**v0.7.4-rc (S3 `v074rc_run_20260925/`, Stage 1 reused unchanged, sha256-gated).** Under `all`: floor rows 0 in Stage 2a and 2b; priors at the floor 0 of 1,240; the trim's lower gamma band 0.0074 (was 0); rows 6,811,822 (−2,407, all trim membership — tier is identical on every one of the 6,781,459 keys present in both tables); `gamma_se_status` boundary 11.3% → 0.1%, singular 1.5% → 0.0%, ok 54.7% → 63.0%, non_converged 4.4% → 8.9% (the stiff small-gamma region now reaches maxit rather than the hole — a convergence-repair item for v0.8.0); gamma q25 0.384 → 0.458, median 0.650 → 0.665, max 15.98 → 11.59; median 1/gamma 1.538 → 1.503; `opt_tariff` median 0.649 → 0.723 (cells: 0.542 → 0.617); within-pair SD of gamma 0.331 and MAD 0.019 against Soderbery's 0.625 / 0.125; R² of importer×product fixed effects on log gamma 0.400 against his 0.72 (the v0.7.3 value was inflated by the floor mass). `docs/methodology/v073_v074rc_compare_runs.md` is the record.

**What the clean table says about shrinkage (`docs/results/stage2_shrinkage_census_v074rc*.md`).** `var(log gamma)` falls from 25.6 to 0.69 and the nested decomposition is now economics: exporter-within-cell 60% of the variance unweighted, 40% trade-weighted; median within-cell sd of log gamma 0.64 against an across-good sd of the prior of 0.43. The heterogeneity sits where the data curvature is: rank-1 exporters have a median data share of 0.34 (`1 - gamma_shrink_wt` under the sandwich definition), rank > 10 exporters 0.03; the `gamma_shrink_wt >= 0.99` bin (30% of rows) is the prior to within 0.5%. Within-cell heterogeneity is therefore estimated for the large exporters and imputed for the tail — the accurate one-line description of the Stage-2b gamma. The full-universe lambda curve (`docs/results/stage2_lambda_curve_v074rc.md`) shows why lambda stays at 0.1 for now: below 0.01 the median row's distance from the prior barely moves (0.21 → 0.27) while the tails explode (p90 1.8 → 12.5; within-cell sd 1.05 → 5.7), the signature of noise amplification, and a population of ~140k rows heads toward gamma ≈ 0 — exporters whose moments say near-perfectly-elastic supply, which a prior on **log** gamma cannot represent at any lambda. The prior's form, the measurement-error treatment (fn. 14) and the reference-exporter export moment are the v0.8.0 questions, ahead of any lambda change.

## v0.8.0: the prior's form, λ, the two omitted moments, and the reliability of within-cell heterogeneity (patches 0071–0073)

Patch 0071 added the experiment infrastructure behind flags: `--stage2-prior {log|level|share}` (level = λ((γ−g)/g)², share = λ(s(γ)−s(g))² with s = γ/(1+γ); both finite at γ = 0), `--stage2-ref-export-moment` (the reference exporter's own Eq. (11) row, Soderbery's Exports(s_ikg), mapped to γ_k), `--stage2-import-constant` (Soderbery fn. 14's importer–exporter constant, concentrated out of the import block as a weighted within-transformation; one df), `--stage2-maxit`, and `--product-sample` (a deterministic subset of goods applied to the raw cache before `prepare_data()`, exact for Stage 2). Patch 0072 fixed `prepare_data()` applying `--minyear/--maxyear` only on the fresh-load path — on a cached run the window was printed in the header and ignored, which voided the grid's first split-half pass. Patch 0073 sets the v0.8.0 defaults.

**The design grid** (`docs/results/stage2_reliability_{log,level,share}.md`; 2% product subsample, 25 goods, 152k rows / 113k directly estimated rows, one Stage-2a pass per prior form): every prior form × λ ∈ {0.1, 0.01, 0.001} × moments off/on on the full panel, and the halves 1995–2009 / 2010–2024 for the decision configurations. Full-panel results:

| prior, λ | non-converged | γ ≤ 10⁻⁴ | γ ≥ 10 | `shrink_wt` p50 | within-cell sd | \|dev\| p50 / p90 | `opt_tariff` p50 |
|---|---|---|---|---|---|---|---|
| log 0.1, moments on (**shipped**) | 7.6% | 0 | 0 | 0.936 | 0.56 | 0.08 / 1.02 | 0.597 |
| log 0.1, moments off (v0.7.4) | 7.8% | 0 | 0 | 0.941 | 0.60 | 0.08 / 1.10 | 0.571 |
| log 0.01 / 0.001 | 22–23% / 47–48% | 0 | 1–2% | 0.77 / 0.33–0.41 | 1.0 / 1.4 | 0.21 / 1.7–2.2 | 0.57 / 0.51 |
| level 0.1 (base / moments) | 0.5% / 0.7% | 7.4% / 6.2% | 0 | 0.92 | 2.5 / 2.2 | 0.11 / 2.3–1.9 | 0.454 / 0.490 |
| level 0.01 / 0.001 | 1.1–1.4% / 3–4% | 11–12% / 15–16% | 0 / 0.4% | 0.59–0.64 / 0.16–0.20 | 4.0–4.3 / 4.9–5.0 | 0.43 / 12.9 ; 0.82–0.85 / 13 | 0.45–0.49 / 0.47–0.52 |
| share 0.1 / 0.01 / 0.001 | 36% / 48–50% / 48–50% | 5–6% / 6–7% / 7–8% | 3–4% / 5–7% / 7–9% | 0.44–0.49 / 0.02–0.04 / ≤0.005 | 2.8–3.0 / 3.6–4.1 / 4.3–5.0 | 0.22 / 2.9–3.9 ; 0.23–0.24 / 6–9 ; 0.25–0.28 / 9–11 | 0.51–0.56 |

**Split-half reliability** (within-cell-demeaned log γ, keys directly estimated in both halves, cells with ≥ 2 such keys; `analysis/stage2_reliability.R`):

| configuration | keys | cells | Pearson r_within | rank ρ | r (raw log γ) |
|---|---|---|---|---|---|
| log 0.1, moments on | 61,300 | 3,540 | 0.091 | 0.110 | 0.297 |
| level 0.1, base | 61,500 | 3,540 | 0.058 | 0.178 | 0.189 |
| level 0.1, moments on | 61,600 | 3,540 | 0.060 | 0.192 | 0.176 |
| level 0.01, moments on | 61,500 | 3,530 | 0.063 | 0.146 | 0.129 |

**Reading.** The exporter-specific component of γ — an exporter's deviation from its cell mean — is reproduced across the two halves of the panel at r ≈ 0.06–0.09 (rank 0.11–0.19), for every prior form and λ; Spearman–Brown puts full-panel reliability at ~0.2–0.3 at best. The halves confound sampling noise with structural change between 1995–2009 and 2010–2024, so these are lower bounds, but nothing in the grid shows a signal that a looser prior releases: loosening λ raises within-cell dispersion without raising reliability (the noise-amplification signature of the v0.7.4 λ curve), and the `level` form's γ ≈ 0 population is not more reproducible than the log form's tilt. The informative content of the Stage-2b γ is at the good and cell level; the ranking of exporters within a cell is mostly not. That is the statement the paper should make, and the README's Known-limitations bullet makes it.

**Decisions (patch 0073).** The prior stays `log` at λ = 0.1: `level` removes the non-convergence (0.5% vs 7.6%) but does so by sending 6–7% of rows to γ ≈ 0 with no gain in reliability, a 20% lower median `opt_tariff` and an unbounded 1/γ on those rows — assigning perfectly elastic supply to specific exporters that the data do not reproduce; `share` is bounded on both sides, so its upper tail runs away (3–9% of rows at γ ≥ 10) and half its cells hit `maxit`. Both moments go on as defaults: no cost anywhere, slightly less noise, `opt_tariff` +4–5% from the reference-exporter row, and two of Soderbery's specification terms restored. Ridge domain `all` and the sandwich SE stay. The 7–8% `non_converged` share under the log form is a stiffness artefact of the 1/γ ridge gradient and remains open (`--stage2-maxit` untested; a shifted-log prior, ln(γ + ε), is the candidate structural fix). A parity split of the differenced observations (odd/even t, same period, no drift) is the follow-up experiment that separates noise from structural change in the reliability number.

### v0.8.1: same-period reliability, and the convergence cap (patches 0074–0075)

The calendar split above confounds sampling noise with structural change between 1995–2009 and 2010–2024. Patch 0074 added `--t-parity odd|even`, which keeps one parity of the differenced observations after `prepare_data()` — two halves from the same period — and a shifted-log prior (`shiftlog`, λ(ln(γ+ε) − ln(g+ε))²) as a candidate fix for non-convergence. Results on the same 2% subsample (`docs/results/stage2_reliability_parity.md`):

| configuration | keys | Pearson r_within | rank ρ | r (raw log γ) | non-converged (full panel) |
|---|---|---|---|---|---|
| shipped (log 0.1, moments on) | 85,200 | **0.298** | 0.321 | 0.461 | 7.6% (maxit 500) |
| shipped, maxit 2000 / 5000 | — | — | — | — | 2.7% / 1.5% |
| log 0.01 | 85,200 | 0.247 | 0.270 | 0.365 | 22% |
| shiftlog ε 0.01 / 0.05 | 85,900 | 0.250 / 0.236 | 0.337 / 0.346 | 0.409 / 0.366 | 7.8% / 6.4% |
| level 0.1 | 85,700 | 0.209 | 0.352 | 0.310 | 0.7% |

**Reading.** Within a period the exporter-specific component of γ reproduces at r ≈ 0.30 (rank 0.32); Spearman–Brown to the full panel gives ≈ 0.46 / 0.49. So about half of the within-cell heterogeneity is signal, and the calendar split's 0.09 was mostly drift: exporter-specific γ is moderately identified as a period average and moves across periods. Loosening the prior still adds noise rather than signal (log 0.01: 0.25 / 0.27); the level and shifted priors trade Pearson for rank because of their near-zero populations; the shipped configuration stays. The non-convergence was mostly the iteration cap, not the prior's curvature at zero: the shifted prior barely moves it (7.8% / 6.4%), while `maxit` 2000 and 5000 take it to 2.7% and 1.5%, the freed cells moving a little further from the prior (`|dev|` p90 1.02 → 1.19, `opt_tariff` 0.597 → 0.603). The log ridge's curvature, 2λ/γ², spans three orders of magnitude across the coordinates of one cell, so L-BFGS-B is slow rather than stuck; a log-space reparameterisation (θ = ln γ, constant ridge curvature 2λ) is the structural alternative if the remaining 1.5% ever matters.

**Decision (patch 0075).** `--stage2-maxit` default 5000 (500 reproduces v0.8.0 and earlier); prior, λ, moments, ridge domain and SE form unchanged. The README's Known-limitations bullet quotes the same-period numbers as the reliability of the shipped γ and the calendar split as the drift contrast.

### Optimizer fallback: which point a non-converged cell publishes (patch 0077)

When L-BFGS-B returns a non-zero convergence code (almost always the
iteration cap), `estimate_importer_product_fixed_sigma()` re-runs the cell
with Nelder–Mead. Through v0.8.2 the NM result then *replaced* the L-BFGS-B
result unconditionally. NM restarts from `d_start` (the prior-scale start,
not the L-BFGS-B point) with `2 × maxit` function evaluations in J + 1
dimensions, so on a cell that exhausted 5,000 L-BFGS-B iterations it returns
a point with a higher objective than the one it discards — on a structural
synthetic cell with J = 80 it has not left the starting point after its
budget — and its own convergence code labels the row: 1 (`non_converged`,
no SE) at its cap, or 0 (`ok`, SE computed at the NM point) when the
simplex collapsed. Nothing in the shipped table records which optimizer
produced a row.

`--stage2-fallback {best|legacy}` (config `stage2_fallback`,
checkpoint-stamped): `best` (default from v0.8.3, patch 0080, and the rule
for an absent key) keeps whichever of the two results has the lower
objective (ties → L-BFGS-B), so a fallback can only improve on the L-BFGS-B
point; `legacy` reproduces every release through v0.8.2. Under either rule
the run writes
`<prefix>_stage2_fallbacks.csv` (beside the checkpoint file) with one row
per fallback cell — `lbfgsb_value`, `lbfgsb_convergence`, `nm_value`,
`nm_convergence`, `chosen`, `rule` — and prints the counts, so a single
Stage-2b pass (a `--product-sample 0.02` pass suffices) is the census of how
many shipped rows carry an NM point and by how much its objective exceeds
the discarded one. `analysis/stage2_fallback_census.R` summarises such a
table (`results/stage2_fallback_census.json`, read by the README's clause,
and `docs/results/stage2_fallback_census.md`).

**Census (2026-09-29, 2% product subsample, `te_grid\fallback_legacy`,
`docs/results/stage2_fallback_subsample_census.md`).** 138 of the fitted
cells reached the 5,000-iteration cap and ran the restart; legacy published
the restart on all 138, and on 123 of them (89%) its objective was higher
than the L-BFGS-B point it replaced — the restart starts from the prior and
its 10,000 evaluations in J + 1 dimensions do not reach the point 5,000
L-BFGS-B iterations reached. Scaled to the universe that is roughly 6,800
cells. The decision (patch 0080) is `best` as the v0.8.3 default: it never
publishes a worse point than legacy, and where the restart had "converged"
(simplex collapse, code 0) while the L-BFGS-B point was better, the row
publishes that point with its own code and reads `non_converged` where
v0.8.2 read `ok` at a stalled point — a truthful relabelling, sized by the
universe census from the v0.8.3 rc pass. `tests/testthat/
test-stage2-fallback.R` locks both rules on the e2e fixture. The
homogeneous (single-γ) estimator in
`estimate_cell_homogeneous.R` has the same fallback shape; it is not on the
production path and is left as is.

### Which Stage-2a rows the Stage-2b priors are medians over (patch 0079)

`country_priors` (the good-level `ln_gamma_prior` that the Stage-2b
log-ridge pulls toward) and `gam_V_regional` (the reference-destination
γ_V lookup of Eq. (11)) are medians over the Stage-2a table. Through v0.8.2
the runner took them over every Stage-2a row with a positive γ — including
the Tier-3 rows Stage 2a itself imputed at the Stage-1 good-level prior and
the all-Tier-3 early-return reference rows (`convergence` −1) — so where
those rows were numerous the country prior was partly the Stage-1 prior
echoed back through Stage 2a, and γ_V likewise. `is_estimated_row()`, the
patch-0066 predicate the trim and `opt_tariff` already apply, was not
applied here.

`--stage2b-prior-source {estimated|all}` (config `stage2b_prior_source`,
checkpoint-stamped): `estimated` (default from v0.8.3, patch 0080, and the
rule for an absent key) restricts both medians to directly estimated
Stage-2a rows (`stage2b_priors_from_regional()` in
`R/iteration_helpers.R`); `all` reproduces the runner through v0.8.2. A
good with no estimated Stage-2a row then has no prior (the cell falls to
the existing no-prior path) instead of silently inheriting the imputed
value. Starting values (`init_from_regional`) are unchanged by the rule.
`analysis/stage2a_prior_rows_census.R` measures the shift on a shipped
Stage-2a table without re-estimating anything.

**Census (2026-09-29, the shipped v0.8.2 Stage-2a table,
`docs/results/stage2a_prior_rows_census.md`).** 422,418 rows with γ > 0, of
which 28,750 (6.8%) are imputed (28,478 Tier 3 plus 272 early-return
reference rows), spread across every good. The good-level prior barely
moves — median γ 0.647 → 0.644, |Δ ln prior| 0.3% at the median and 3% at
p90, 78 goods above 5% and 19 above 20%, signed shift symmetric — but the
γ_V lookup does: |Δ ln γ_V| exceeds 5% on 18.4% of the 25,212 (region, good)
cells and 20% on 7.2%; 280 cells have no estimated row and fall to
`gamma_V_default`. At γ_V ≈ 0.64 a 20% shift moves the Eq. (11)
pass-through γ_V/(1 + γ_V) from about 0.39 to 0.44, roughly 10% on the
export-row coefficients of a Tier-1 exporter whose reference destination
sits in one of those cells. The decision (patch 0080) is `estimated` as the
v0.8.3 default. Because patch 0077's fallback rule applies to Stage 2a
cells as well, v0.8.3 is a Stage 2a + 2b release with Stage 1 reused.

### opt_tariff over the published rows (patch 0081)

The cell estimator computes `opt_tariff` and `opt_tariff_all` from all of
a cell's rows, before `estimate_all_fixed_sigma()`'s 0.5%-per-tail trim
removes rows, and through v0.8.2 only the Stage-2a cells touched by the
plateau replacement were ever recomputed afterwards (over the trimmed
table). A cell statistic therefore depended on rows the table does not
publish, and the v0.8.3-rc gate found it: with every γ bit-identical, 66
Stage-2a cells differed from v0.8.2 in opt_tariff only, because a hair's
shift in the global trim bounds changed which rows the plateau recompute
saw — DEU × 6216 at 86.9 in v0.8.2 with no published γ above 8.78.
Censused on the shipped v0.8.2 tables (`ot_census.txt` in the rc record):
Stage 2b, 27,797 of 231,386 cells (12.0%) carry a value that differs from
the published-row value, median relative difference 19.5%, p90 162%, and
1,571 cells state a tariff above every γ they publish (impossible for a
trade-weighted mean of published γ); Stage 2a, 1,766 cells (7.0%), 126
impossible. `recompute_opt_tariff()` (`R/utils_general.R`) now runs for
every cell after the trim and again after the Stage-2a plateau
replacement, and `scripts/recompute_opt_tariff.R` applies the same
function to an existing table and prints the census, which is how the
v0.8.3 tables were corrected from the rc run without re-estimation. No
estimate is touched; the cell-level opt_tariff median moves 0.649 → 0.638
on the v0.8.3 Stage-2b table. `tests/testthat/test-opt-tariff-published-rows.R`
locks the definition, the idempotence, and the script.

### Trim semantics and the record of removed rows (patch 0083)

`estimate_all_fixed_sigma()` trims 0.5% per tail on σ and on γ before the
table is written. σ is a cell-level quantity, so a σ trim removes whole
cells, but through v0.8.3 its bounds were row quantiles: how many cells
went was set by a row count, and a hair's shift in the bounds (the v0.8.3
rc moved 68 rows relative to v0.8.2) changed membership silently. The
Stage-2a plateau replacement (γ > 20 → the Stage-1 prior; v0.3.0 B6) ran
after the trim and imputed 983 rows that then read as estimated downstream
— they entered the Stage-2b prior medians under either prior-source rule —
while rows above the γ bound were dropped instead: a row at 25 became the
prior, a row at 40 vanished.

`--stage2-trim {legacy|v2}` (config `stage2_trim`, checkpoint-stamped):
`legacy` reproduces every release through v0.8.3; `v2` (default from
v0.9.0) takes the σ bound as a low-tail quantile over cells (one σ per
(importer, good)), so the cell drop is a deliberate 0.5%-of-cells rule,
has no high σ bound (patch 0089: the high tail is the σ-edge rule's job —
a large uncapped σ is an estimate with a large SE that `sigma_robust`
flags; with the cap at 10 the spike sat above the 99.5th cell percentile
and the high bound never bit, while at cap 50 with the edge cells gone it
deleted the top 0.5% of cells, σ > 37, the very cells the cap was raised
for), and retires the plateau replacement (the log ridge bounds γ and the
γ tail trim handles the extremes). The γ trim is a row quantile under
both. Under
**both** modes the rows the trim removes are recorded — `run_meta$trimmed_rows`
and `<prefix>_stage2_trimmed.csv` beside the fallback table, with the
bound each row violated — so the removal is no longer silent and a release
can census it. Membership is the only difference between the modes: rows
present under both carry identical values. The flag-instead-of-delete
design (a `trimmed` column carried through the analysis layer) is the v0.9
schema item. `tests/testthat/test-stage2-trim.R` locks the record, the
legacy arithmetic, and the v2 semantics on the e2e fixture.

### Exporter-specific γ_V for Eq. (11), and the export-side period count (patch 0085)

Eq. (11)'s reference-destination supply parameter is exporter j's own γ at
V; through v0.8.3 the pipeline used the (region(V), good) median from Stage
2a as a proxy (and a single global default at Stage 2a). The structural
DGP harness passes the true γ_V, so it cannot see the proxy.
`--stage2-gamma-v-source table` with `--stage2-gamma-v-table PATH` takes
γ_jV from a previous Stage-2b country table (a run's own: the published main
table has no γ since v0.17.0) where (V, j, good) is a
directly estimated, converged row, and falls back to the regional median
(then the default) where it is absent; the run meta and the log report how
many export rows resolved each way. `regional` (default) reproduces every
release through v0.8.3. The table is subset to the product and keyed on
(importer, exporter) once per product, so each lookup is a binary search.
Because the exporter-specific value comes from a previous pass, the system
is solved by iteration; `analysis/gamma_v_fixed_point.R` measures the step
between consecutive passes on the Tier-1 rows the iteration touches and,
with three passes, the contraction ratio — a ratio well below 1 says one
exporter-specific pass is enough for the published table, near 1 says the
proxy should stay. Rows outside Tier 1 move only through the joint fit of
their cell.

`--stage2-export-period-count panel` makes the Broda–Weinstein T of an
export-side row the pair's `period_count` (counted before the differencing
filters), the definition the import side already uses; `rows` (default,
through v0.8.3) is the post-filter row count, so the T^{3/2} factor was
computed on two definitions. Both are default-off experiment flags for the
v0.9 session. `tests/testthat/test-stage2-gamma-v.R`: an exporter table
equal to the regional values reproduces the regional run bit for bit; a
different table changes only cells with export rows; the census script
recovers a known contraction ratio.

The same patch hardens the library's reads of `cfg$stage2_prior` to exact
matching (`cfg[["stage2_prior"]]`): R's `$` partial-matches list names, so
on a hand-built config that omits `stage2_prior` but carries
`stage2_prior_eps` (patch 0074) the old read returned the ε value and the
prior-form `switch()` then selected nothing. `build_config()` always sets
both keys, so no CLI run was affected; harnesses and tests that rely on
absent-key defaults were one edit away from it. New config keys should not
extend an existing key's name.

## Headline findings vs Soderbery (2018)

From the 2026-05-14 SE-enabled heterogeneity report (retained in the local
archive):

**Distribution.** σ medians match closely (2.91 ours vs 2.87 Soderbery;
R2 = 1/(σ-1) = 0.523 vs Soderbery's published 0.532). γ medians differ:
0.22–0.28 ours under SE-strict filtering, vs 0.42 Soderbery — a stable
~0.10 R1 gap that does not close under stricter filtering.

**Matched-cell rank correlation** (Spearman ρ at HS4 level, symmetric
SE filtering on both sides):

| CV | Matched HS4 | ρ(γ) | ρ(σ) | ρ(R1) |
|----|-------------|------|------|-------|
| 0.25 | 1,076 | 0.307 | 0.180 | 0.307 |
| 0.50 | 1,119 | 0.400 | 0.126 | 0.401 |
| 1.00 | 1,129 | 0.394 | 0.042 | 0.394 |

Pre-SE versions showed ρ(γ) around 0.16–0.21 — the SE-based filtering
roughly doubles the agreement once weakly-identified cells are excluded
on both sides. ρ(σ) remains weak: σ-level matches Soderbery but the
**ranking** of HS4 codes by σ doesn't, possibly due to the period
extension (1995–2024 vs 1994–2008).

**HS section structure.** R1 ranges from 0.13 (Plastics & rubber) to
0.43 (Works of art) across HS sections, with most sections at 0.15–0.20.
Economic ordering is sensible (differentiated manufactures lower γ;
homogeneous agriculture/raw materials higher) — but uniformly shifted
~0.10 below Soderbery's section-level estimates.

The R1 gap is most plausibly explained by sample-period differences
(post-2008 trade reshufflings absent from Soderbery's sample) and/or
methodological differences (LIML-σ + shrinkage-γ pipeline vs Soderbery's
joint estimator).

## Downstream filtering policy

> **(patch 0163) This section predates v0.4.0 and is kept as history; do not
> apply it to a published table.** Its row counts (8.13M rows) and the
> `sigma_provenance` column describe the May 2026 tables, and tier 4 does not do
> what it says: `gamma_exposure` counts the moment rows that involve a row's γ —
> 1 or 2 for every non-reference exporter, the cell's import rows plus its own
> export row for the reference exporter — so `gamma_exposure >= 5` keeps only the
> reference-exporter rows of cells with at least four other estimated exporters and
> drops every other row. The README's column table is the reference for filters
> on the published table (`trim_reason`, `tier`, `gamma_se_status`,
> `gamma_shrink_wt`).

With `gamma_se` and `gamma_se_status` available, four filtering tiers
work well:

1. **Raw.** No filters. All 8.13M rows. Use for descriptive scope.
2. **SE-strict.** `gamma_se_status == "ok"` AND `gamma_se/gamma < 0.5`.
   ~721K rows. Cleanest subset for confidence intervals and CV-based
   downstream comparisons.
3. **LIML-only.** Add `sigma_provenance == "LIML"`. ~501K rows. Cleanest
   subset for σ-γ joint analysis, but **note selection bias**: LIML
   succeeds preferentially on high-σ cells (median σ shifts from 2.9 to 5.3).
4. **Identification-strict.** Add `gamma_exposure >= 5`. Drops cells where
   prior carries identification rather than data.

## Reproducibility (legacy workflow, 2026-05)

> **Local replication is possible without AWS.** The commands below
> describe the EC2/S3 workflow as it was actually run in May 2026; the
> refactored pipeline runs on any local machine via
> `scripts/run_estimation.R`. See the "Replication setup" section in
> the root `README.md` for the local workflow.
>
> **Note:** This section documents the workflow as it was actually run
> in May 2026 — EC2 + S3 + a handful of separate scripts. The refactored
> CLI in `scripts/run_estimation.R` consolidates Stages 1, 2a, and 2b
> into a single command, but numerical parity between the new CLI and
> the legacy outputs in `data/legacy/` has not been verified. The legacy
> workflow below is the authoritative reproducibility recipe until
> parity is established.

To recreate from scratch:

1. Set up EC2 (c7a.16xlarge, 62 cores).
2. `aws s3 cp s3://.../source/ . --recursive`
3. `aws s3 cp s3://.../stage1_liml_202605/baci_..._feenstra_sigma_liml.rds .`
4. `aws s3 cp s3://.../BACI_HS92_V202601/ BACI_HS92_V202601/ --recursive`
5. `Rscript translate_liml_to_feenstra_schema.R <liml.rds> baci_..._feenstra_sigma.rds`
6. `Rscript run_est_baci_hs92_v202601_hs4.R` (~60 min)
7. `Rscript tag_sigma_provenance.R <liml.rds> <fixed_sigma.rds> <tagged.rds>`
8. `Rscript inspect_country.R 2>&1 | tee inspection_country.log`
9. `Rscript heterogeneity_full.R` (analysis only; uses tagged file as input)
10. Upload all outputs to this prefix.

Stage 1 wall-clock not included (skipped because Stage 1 output already
exists).

### v0.9.0 defaults, the native γ_V iteration, and the σ-edge rule (patch 0086)

From the v0.9 rc attribution ladder (S3 `v090rc_run_20261004/`, runs A–E;
`docs/methodology/v083_v090rcA_compare_runs.md` and the `v090rc*_compare_runs.md`
pairs): the cap is the only change that moves headline numbers (γ median
0.656 → 0.646, opt_tariff 0.751 → 0.736, `non_converged` +0.7 pt, SE
coverage −1.1 pt, SE median 0.198 → 0.230 as larger σ flattens the γ
objective), and every row moves by about 2% at the median through the
priors and σ_V, the cells whose own σ changed barely more; the trim moves
nothing at the headline (−7,705 rows); the exporter-specific γ_V moves the
tail, not the middle (Tier-1 |Δ ln γ| p50 0.2%, p90 9%, p99 92%) and is the
one change that improves the status table; the T rule is small; a third
γ_V pass contracts at 0.13 at the median but about 0.5 at p99, so a
1%-of-rows tail does not settle.

Defaults from v0.9.0: `--stage2-trim v2`, `--stage2-export-period-count
panel`, `--stage2-gamma-v-passes 3`; `legacy`, `rows`, `1` reproduce
v0.8.3 (together with cap 10 and `--stage1-capped-omega keep`). The γ_V
iteration is native: pass 1 uses `--stage2-gamma-v-source` (regional median
by default), each further pass takes γ_jV from the previous pass's own
table under the same flags; the pass tables (`_fixed_sigma_pass<k>.rds`),
every pass's fallback and trimmed tables (`_pass<k>.csv`) and the step log
(`_gamma_v_passes.csv`: Tier-1 |Δ ln γ| p50/p90/p99 per step) are written
beside the final table, so the published table reproduces from one command
and each step is on record. The run with three passes is the shipped one;
the fixed-point residual it leaves in the tail is a stated limitation.

`--stage2-sigma-edge {fallback|publish}` (default `fallback` from v0.9.0,
patch 0087; `publish` reproduces every release through v0.8.3): a Stage-1
cell whose published σ is a box edge (`sigma_capped`) has no σ estimate;
under `fallback` it leaves the clean set, so Stage 2 gives it the fallback
σ like any cell without an estimate, `sigma_robust` is FALSE on it, it
carries no σ_V and its ω is out of the priors (`apply_sigma_edge_rule()` in
`R/iteration_helpers.R`). The rule was decided on principle rather than by
A/B — it is the treatment the pipeline already gives a cell with no Stage-1
estimate, an ω at its cap, and a capped σ's SE — and verified post hoc in
the v0.9.0 run's gate against the rc chain (13,810 cells at cap 50). `tests/testthat/test-v090-defaults.R` locks the
defaults, the reproducers, and both helpers.

### v0.9.1: the edge cells' Stage-1 SE leaked into the σ-propagation (patch 0090)

The σ-edge rule drops a cell from the clean set, so Stage 2b gives it the
fallback σ — but through v0.9.0 `run_estimation.R` built the two lookups the
σ-propagation step reads, `sigma_se_lookup` and `sigma_adjust_lookup`, from
the **full** Stage-1 table rather than from the clean set. On the 13,810
edge cells `estimate_importer_product_fixed_sigma()` therefore ran
`compute_dgamma_dsigma()` and `assess_sigma_robust()` with the fallback σ
(2.306) beside the Stage-1 SE of the discarded σ = 50 point. On the Step-2
clamp cells (adjust 4) and the σ-cap-edge boundary cells that SE is NA and
the screen fails as documented; on the ω-edge corner cells — boundary optima
on the ω floor or cap whose free σ landed within 1e-3 of the cap, flagged
`sigma_capped` by value, adjust 6/8 — the HNCS edge SE for σ is finite, so
`sigma_se` and `dgamma_dsigma` were published for an estimate the row does
not carry, and `sigma_robust` could have passed had that SE been small. The
2026-10-10 fresh-eyes review reproduced the code path on the synthetic
fixture (a dropped cell with a planted SE of 0.3 and adjust 6 published σ
2.306, `sigma_se` 0.3, `sigma_robust` TRUE and a finite `gamma_se_total` on
every estimated row). On the shipped v0.9.0 table the census of the
correction (2026-10-11, `docs/results/sigma_edge_se_correction_v091.txt`) is:
13,804 of the 13,810 edge cells present, 300,515 rows, all at σ = 2.30595;
`sigma_se` finite on 81,401 of them → 0, `dgamma_dsigma` finite on 80,521 →
0, `gamma_se_total` finite on 0, `sigma_robust` TRUE on 0 — the pole test
(σ − 2.5·SE > 1 with σ = 2.306 needs SE < 0.52) rejected every corner cell,
so the v0.9.0 sentence "sigma_robust FALSE on the 13,810 edge cells" held
in fact, by the test's outcome rather than by construction, and the
table-level `sigma_robust` share (24.4%) is unchanged. The published error
was two columns on 1.2% of rows.

Patch 0090 does three things. `stage2b_sigma_lookups()`
(`R/iteration_helpers.R`) builds the σ, σ_se, adjust and σ_V lookups from the
one clean table, so a cell outside it has no row in any of them; the cell
estimator additionally blanks the SE and adjust code whenever the cell's σ
is the fallback, so a hand-built config cannot leak either (a fallback σ has
no Stage-1 SE of its own — the same treatment every other fallback cell
already received). `apply_sigma_edge_se_rule()` and
`scripts/apply_sigma_edge_se_rule.R` apply the rule to an existing table:
for the cells whose Stage-1 row is `status == "ok"` with `sigma_capped`
TRUE, `sigma_se`, `dgamma_dsigma` and `gamma_se_total` are set to NA and
`sigma_robust` to FALSE on the rows that carry a flag (Tier-3 rows keep NA).
γ, `gamma_se` and every other column are untouched because the optimizer
never read the SE, so the corrected table is what a re-run under the patch
publishes — which is how the v0.9.1 table is produced from the shipped
v0.9.0 table without a box session, as the v0.8.3 `opt_tariff` correction
was. Bit-preserving everywhere else: a cell that is not a fallback cell
reads its SE and adjust code exactly as before. `tests/testthat/
test-sigma-edge-se.R` locks the estimator, the lookup builder and the
script (35 assertions). The census of the correction on the shipped table
is the v0.9.1 card entry.

### The fn-14 weights: the lag the first differenced observation never had, and the inert T^{3/2} (patch 0091, experiment flags)

Two findings of the 2026-10-10 fresh-eyes review about `bw_weight()`,
$T^{3/2}(1/x_t + 1/x_{t-1})^{-1/2}$, with the two default-off flags that let
them be measured on the 2% subsample before any default moves.

**The lag.** Under `--bw-lag calendar` (the default since v0.5.0) the lag
$x_{t-1}$ is looked up on the cell panel *after* `prepare_data()` has
dropped each panel's leading observation, so the first differenced
observation of every run (the pair's second year) finds no $t-1$ row and
takes `bw_weight()`'s NA → 1 fallback: on the synthetic fixture a weight of
1 beside 12–95 for its neighbours (a 0.1–1% share of the exporter's mean),
and on BACI values in thousands of dollars the typical neighbour weight is
$T^{3/2}\sqrt{x/2}$, i.e. tens to thousands. The observation is effectively
deleted although $x_{t-1}$ is in the raw data — it is the value the
difference itself was taken against — which contradicts the calendar mode's
own premise that the lag is data rather than a retained-row construct, and
costs one of the (at least) three differenced observations a Tier-1 exporter
needs. `--bw-lag raw` reads a `cusval_lag` column that `prepare_data()` now
attaches from the pre-differencing panel (the previous calendar year's value,
NA across a gap), on both the import and the export side; `legacy` and
`calendar` recompute their own lag on the cell panel and overwrite the
column, so every shipped release is unchanged by its presence
(`tests/testthat/test-bw-lag-raw.R` locks the bit-identity).

**The T^{3/2} factor.** Each exporter's moment row is the within-exporter
`weighted.mean` of its observations, and `period_count` is constant within
an exporter, so the $T^{3/2}$ factor cancels exactly inside the mean. Its
only effect in every release has been through the NA → 1 row: a larger $T$
makes that one row relatively lighter. In particular the v0.9.0 "export-side
Broda–Weinstein $T$ = panel length" rule (patch 0085) could only ever change
the relative weight of that artefact row, which is why the C→D rung of the
attribution ladder was "small". The weight fn. 14 implies *across* exporters
— in Feenstra's 2SLS-with-exporter-dummies ⇔ WLS-on-exporter-averages
equivalence, exporter $j$'s averaged row is weighted by the sum of its row
weights, $T^{3/2}\sum_t(1/x_t + 1/x_{t-1})^{-1/2} \approx T^{5/2}\sqrt{x/2}$
— does not reach the objective at all: the across-exporter weight is
`exporter_weight = "trade_value"` (the exporter's customs value in the focal
market, scaled by $\min(T, 10)/10$, normalized to sum to $J$), a deliberate
and documented departure rather than fn. 14 itself. `--exporter-weight
bw_sum` supplies the fn-14 cross-variety weight (the sum of the exporter's
row weights, normalized to sum to $J$ so that $\lambda$ keeps its meaning
against the data block); `uniform` and `trade_value` are unchanged.

Both flags are experiment flags: the defaults stay `calendar` and
`trade_value`, the checkpoint stamp sees both, and the 2% subsample passes
(`--bw-lag raw`; `--exporter-weight bw_sum`; both) with
`analysis/compare_runs.R` and the parity-reliability script are the
measurement before any default moves. A move of either default is a
methodology release with a Stage-2a + 2b box session. The measurement was
taken on 2026-10-11 and closed both flags; the next section is its record.

### The fn-14 flags, measured: the 2% subsample A/B of 2026-10-11 — closed, no session

Design, fixed before the numbers were seen. D1: four single-pass Stage-2b
runs on the 2% product subsample (`--product-sample 0.02 --product-seed
20260926 --stage2-gamma-v-passes 1`, v0.9.1 Stage-1 and Stage-2a tables) —
`base`, `raw` (`--bw-lag raw`), `bwsum` (`--exporter-weight bw_sum`),
`both` — and the per-row step of each rung against base,
$|\ln\gamma_{\text{rung}} - \ln\gamma_{\text{base}}|$ on shared Tier-1
converged rows (`gamma_v_step()`); a rung with p50 below 1e-3 and p90 below
0.05 would have been inside the γ_V iteration's own residual (p50 4e-4,
p90 0.027) and closed on magnitude alone. D2, for every rung that cleared
D1: odd/even parity passes of base and the rung, and the split-half
reliability of the within-cell-demeaned log γ
(`analysis/stage2_reliability.R`); ship only if $r_{\text{within}}$ improves
on base by at least 0.03 with the rank correlation not lower, reject at
$\Delta r \le 0$. Artefacts: `docs/results/v091_subsample_step_census.txt`,
`docs/methodology/v091_v091_{raw,bwsum,both}_subsample_compare.md`,
`docs/results/stage2_reliability_v091_subsample.md`,
`results/stage2_reliability_v091_subsample.json`; the pass tables are under
`te_grid/v091_*`.

D1 — every rung cleared the magnitude screen by a wide margin (base: 151,779
rows, γ median 0.5437, `opt_tariff` median 0.653; the γ median is pinned by
the Tier-3 mass points and is uninformative here):

| rung | shared Tier-1 rows | step p50 | p90 | p99 | max | below 1e-2 | `opt_tariff` median |
|---|---|---|---|---|---|---|---|
| `raw` | 103,193 | 2.31e-02 | 0.350 | 1.607 | 7.39 | 38.4% | 0.657 |
| `bwsum` | 103,171 | 4.90e-02 | 0.381 | 1.157 | 6.34 | 25.2% | 0.665 |
| `both` | 102,701 | 8.21e-02 | 0.583 | 1.890 | 7.43 | 18.6% | 0.666 |

D2 — all three rungs lower reproducibility; none meets the rule, all three
are rejected:

| config | n_keys | n_cells | $r_{\text{within}}$ | rank ρ | $r_{\text{raw}}$ | sd within (A / B) | non-converged | shrink wt | within-cell sd (full) |
|---|---|---|---|---|---|---|---|---|---|
| `base` | 85,300 | 4,030 | **0.333** | 0.343 | 0.473 | 0.826 / 0.838 | 2.3% | 0.915 | 0.655 |
| `raw` | 85,300 | 4,030 | 0.303 | 0.320 | 0.450 | 0.721 / 0.726 | 1.9% | 0.912 | 0.623 |
| `bwsum` | 85,400 | 4,040 | 0.314 | 0.338 | 0.416 | 1.15 / 1.16 | 2.0% | 0.864 | 0.682 |
| `both` | 85,300 | 4,030 | 0.307 | 0.319 | 0.439 | 0.836 / 0.848 | 2.3% | 0.838 | 0.675 |

Reading. `raw` restores the pair's entry-year observation at full weight;
the result is tighter within-cell dispersion (0.72 vs 0.83) but less of it
reproduces across halves (Δr = −0.030, exactly the resolution of the test,
on the wrong side). The economic reading is that the first year a pair
trades is the noisiest observation in its run — a partial year, small
volumes, a unit value that is not yet the steady-state one — and the
calendar mode's accidental ~zero weight on it has been acting as an
entry-year filter; the accident is kept because it is measured to help, and
it is now documented as a rule of the estimator rather than as fn. 14.
`bwsum` puts the fn-14 cross-variety weight on large, persistent exporters:
within-cell dispersion widens by 40%, the shrinkage weight falls (0.915 →
0.864: the data block gets heavier against the fixed λ), and reproducibility
falls (Δr = −0.019, rank ρ unchanged) — the heavier rows are not the more
reproducible ones. `both` compounds the two (Δr = −0.026). `opt_tariff`
moves by +0.6% / +1.8% / +2.0% at the median under the three rungs; the
direction is not evidence either way. Outcome: the shipped weighting
(`calendar`, `trade_value`) stays, no v0.10.0 session is warranted by these
flags, and both remain available for anyone who wants the fn-14 literal.
`--stage2a-gamma-v-default priors` (patch 0092) is unmeasured by this A/B
and rides whatever Stage-2a session comes next, with an expected effect at
the level of a median over 180k cells.


### Run hygiene, the Stage-2a default γ_V, and the hub upload guard (patch 0092)

Three independent items from the 2026-10-10 review, none of which changes a
published number.

**Empty runs leave no files behind.** Both estimators return early with "No
estimates" when every cell fails; through v0.9.0 that return came before the
end-of-run cleanup, so the `_checkpoint.rds` / `_fs_checkpoint.rds` written
during the run survived and the next run under a different config hit the
resume guard ("written under a different estimation config; refusing to
resume"), and a stale `_stage2_fallbacks.csv` / `_stage2_trimmed.csv` from an
earlier run could pass for the empty run's record. `.remove_stale_run_files()`
runs on both early returns. (Met in the sandbox while testing `--bw-lag raw`
on a panel without the prepared column.)

**`--stage2a-gamma-v-default {clean|priors}`** (default `clean`, every
release). Stage 2a's default γ_V for Eq. (11) reference destinations without
a lookup, and its γ start, are the median ω over the whole clean Stage-1
set — floored (1e-4), capped and, since v0.9.0, σ-edge cells included —
while the good-level priors built two lines earlier exclude exactly those
rows (`feenstra_gamma_clean`). `priors` takes the median over the priors'
rows instead, so the two Stage-2a defaults share one population. The median
is robust and the effect is expected to be small; it is a Stage-2a
methodology change all the same, so it ships default-off for the next
Stage-2a session rather than as a data patch.

**`scripts/hf_upload_release.py` refuses a second upload for a released
entry.** Gate 0 reads the card's topmost changelog entry; if its `Data
revision:` already carries a 40-hex oid, `--execute` aborts unless `--force`
is passed, so an upload cannot run before the next entry has been added to
the card (the v0.9.0 sequencing incident: the release commit landed after
the card commit). A `<fill>` placeholder or a missing line counts as "not
yet released". The dry run prints the top entry and its state either way.

Also: `run_estimation.R`'s end-of-run manifest check reads
`<repo>/data/manifest.csv` rather than a CWD-relative path.


### Two schema columns without a box: `gamma_v_resid` and `trim_reason` (patch 0093)

Both columns are deterministic functions of artefacts every run already
produces, so they are added to an existing table locally and the pipeline
fills them natively from the next run on; the two routes give the same
table (`tests/testthat/test-0093-schema.R`).

**`gamma_v_resid`** is $|\ln \gamma - \ln \gamma_{\text{prev}}|$ between the
final native γ_V pass and the one before it — the per-row form of the
pass-step census above (`gamma_v_step()` reports its quantiles over Tier-1
rows). `attach_gamma_v_resid()` fills it on rows that are directly estimated,
converged and published in both passes and leaves NA on Tier-3 rows (their γ
is the prior and would show a misleading 0), on non-converged rows (a
fallback point) and on rows the previous pass does not carry. The runner
applies it after its last pass and prints the census;
`scripts/add_gamma_v_resid.R` applies it to an existing final table and its
`_fixed_sigma_pass<K−1>.rds`. The v0.9.0 iteration's tail is not at a fixed
point after three passes (p99 of the Tier-1 step 0.40), and this column is
how a consumer sees which rows are settled.

**`trim_reason`** and `--stage2-trim-action {drop|flag}` (default `drop`,
every release through v0.9.1). The trim's record now carries the full row
(`_stage2_trimmed.csv`, and a bit-exact `.rds` twin) rather than the seven
columns of patch 0083, so a drop-mode table and its record reconstruct the
flag-mode table exactly (`add_trim_flags()`, `scripts/add_trim_flags.R`; a
pre-0093 seven-column record is accepted and its rows then carry NA in the
unrecorded columns — the v0.9.0 record is of that kind). Under `flag` the
trimmed rows stay with their reason and every consumer reads the published
rows through `is_published_row()`: the cell statistics (the trim and the
`opt_tariff` recompute run before the rows are re-appended, so a flagged
row's cell-level columns are its pre-trim values), the run summary, the
γ_V pass lookup and `gamma_v_step()`, and `analysis/00_setup.R`, which
keeps the flagged rows aside as `stage2b_flagged`. The checkpoint is
pre-trim, so a resume is valid across the two actions and the stamp does not
include it. v0.9.1 ships the column NA throughout (drop semantics kept, so a
v0.9.0→v0.9.1 diff is the edge-cell correction plus two columns); the
default moves to `flag` with the next full Stage-2b run if the A/B says so.

### The pre-trim γ blow-up diagnostic (patch 0097)

`analysis/trim_diagnostic.R` characterises the rows the tail trim removes,
from a run's trim record (`<prefix>_stage2_trimmed.rds`/`.csv`; full rows
since patch 0093, the seven-column record of earlier runs is accepted with
fewer sections), the published table and the Stage-1 table. Five sections:
composition (reason × tier, reason × convergence, cells, goods); the σ
behind the γ tails — Eq. (10)'s coefficients carry $1/(\sigma-1)$, so a γ
that explodes may be a σ near the pole: level, provenance (HLIML interior /
Step 2 / boundary / fallback) and SE of the trimmed rows' cells against the
published rows'; concentration — whether the tail rows sit in a few cells
whose σ is the problem (half or more of a cell's estimated rows trimmed) or
are single exporters in ordinary cells; distance from the good-level prior
(recovered from the Tier-3 rows, whose γ is exp(prior)) and, on a full-row
record, trade size, shrinkage weight and exposure; and the within-good
alternative — what a 0.5%-per-tail rule taken within each good would remove
on the pre-trim union, against the global rule's removals and their overlap.
Nothing in it changes a published number; it is the evidence for keeping,
tightening or re-scoping the trim (`--stage2-trim-action flag` keeps the
rows either way). Results land in `docs/results/trim_diagnostic_<label>.md`
and `results/trim_diagnostic_<label>.json`; `tests/testthat/
test-trim-diagnostic.R` locks the counts.


### The pre-trim γ blow-up, measured: the 2% subsample (2026-10-11) — the tails are σ-pole cells

`analysis/trim_diagnostic.R` on the D1 base run (`te_grid/v091_base`, full-row
record; `docs/results/trim_diagnostic_v091_subsample_base.md`,
`results/trim_diagnostic_v091_subsample_base.json`): 1,922 trimmed rows from
601 cells and all 25 goods — `sigma_lo` 935 (224 of them Tier 3; the only
reason with non-converged rows, 224), `gamma_hi` 554, `gamma_lo` 433 — against
112,645 published directly estimated rows.

**The σ behind the γ tails** (cell-level, Stage 1 joined):

| rows | n | σ median | σ p10 | σ < 1.5 | σ < 2 | σ SE median | SE > σ − 1 |
|---|---|---|---|---|---|---|---|
| `gamma_hi` | 554 | 1.289 | 1.067 | 66.8% | 81.2% | 0.293 | 48.9% |
| `gamma_lo` | 433 | 1.060 | 1.016 | 93.1% | 97.7% | 0.232 | 86.4% |
| all γ tails | 987 | 1.168 | 1.021 | 78.3% | 88.4% | 0.270 | 65.3% |
| published (directly estimated) | 112,645 | 2.306 | 1.238 | 20.4% | 37.2% | 0.559 | 24.7% |

Provenance: the tail cells are *more* interior-HLIML than the published rows
(`gamma_hi` 60.8%, `gamma_lo` 66.1%, published 42.1%) and no more fallback
(8.5% / 1.4% vs 10.6%) — ordinary ok estimates whose σ is at the pole. Eq.
(10)'s coefficients carry $1/(\sigma-1)$; as σ → 1⁺ the import block's
curvature in γ collapses and the optimizer sends individual exporters' γ to
either end.

**Concentration.** 578 cells; median one tail row per cell (max 18); 41.6% of
tail rows sit in cells with three or more, but only 14 cells (4.6% of tail
rows) lose half or more of their estimated rows. It is single exporters
scattering within pole-σ cells, not cells collapsing whole.

**Distance and trade size.** |ln γ − ln prior| p50 5.23 / p90 6.69 on the
tails (published 0.107 / 1.30): 180× from the prior with `gamma_shrink_wt`
no different from the rest (0.917 vs 0.915 — at the pole the data block
overwhelms λ = 0.1 even where the information is nil). The tails are
*larger* flows (median `avg_trade` 206 vs 54; 2.9% below the published
p10): not a thin-data artefact. `gamma_se_status` on the tails: plateau
52.8%, non_converged 22.9%, boundary 24.0%. `sigma_robust` is FALSE on
89.5% of them — the pole test (σ − 2.5·SE > 1) already rejects almost the
whole population the trim removes.

**The within-good alternative.** On the pre-trim union (113,632 rows) a
0.5%-per-tail rule within each good removes 1,162 rows against the global
rule's 987; 723 by both, 439 only within-good (published today), 264 only
global; 73.3% overlap. The driver is σ, not the good, so a within-good rule
moves 700 rows for no principled gain.

**Reading and outcome.** The 0.5% γ trim is a light-touch σ-pole filter: it
removes the most extreme of the γ's that a σ near 1 produces, and nothing
else of note. It stays as shipped. The consumer guidance is that
`sigma_robust` covers this population more completely than the trim does
(25% of published rows are within one SE of the pole and carry
`sigma_robust` FALSE; the trim touches 0.9%). The methodology question it
opens — a σ-floor edge rule mirroring v0.9.0's cap rule, a σ within $c$·SE
of 1 taking the fallback σ — would move far more rows than the trim and is a
box change, so it is handled like the fn-14 flags: a default-off flag and a
local parity A/B before any session (open; not scheduled). The full-run
record of v0.9.0 is the seven-column kind on S3
(`v090rel_run_20261010`); the subsample finding is large enough (σ median
1.17 vs 2.31) that it is not expected to differ.

### The σ-pole rule: `--stage2-sigma-pole-rule {none|fallback}` (patch 0099, experiment flag)

The other end of the σ axis gets the cap rule's treatment, default-off. A
Stage-1 cell whose σ is within $c$ standard errors of the pole,
$\sigma - 1 < c \cdot \text{SE}(\sigma)$, leaves the clean set under
`fallback` (`--stage2-sigma-pole-se c`, default 1): Stage 2 gives it the
fallback σ, it supplies no σ_V and its ω leaves the priors, exactly as a
cap-edge cell does since v0.9.0. A cell with no finite σ SE cannot be
assessed and is kept. `none` is the identity and every release reproduces.
The motivation is the measurement of patch 0098: the γ tails the trim
removes are σ-pole cells, and Eq. (10)'s $1/(\sigma-1)$ coefficients make
the γ of such a cell uninformative whatever the optimizer returns. The rule
is not a trim: it changes the σ the cell's γ is estimated at, so it moves
every exporter in the cell and, through the σ_V lookup and the priors,
cells elsewhere — on the 2% subsample about a quarter of published rows sit
in cells within one SE of the pole, so at $c = 1$ it is a large change and a
box change.

Measurement before any default moves, as for the fn-14 flags: single-pass
subsample runs at $c = 1$ and $c = 0.5$ against the existing `v091_base`,
the step census (expected large by construction), and the split-half parity
reliability against the existing `v091_base_odd/even`; the rule ships only
if $r_{\text{within}}$ improves on base by at least 0.03 with the rank
correlation not lower. If it ships, the session is Stage 2a + 2b (the
priors and the regional σ medians move too) and can carry
`--stage2a-gamma-v-default priors` and `--stage2-trim-action flag`.
`tests/testthat/test-sigma-pole-rule.R` locks the identity, the drop set
and the plumbing.


### The σ-pole rule, measured: the 2% subsample grid of 2026-10-11 — c = 1 ships as v0.10.0's default

Five single-pass runs (`base` = v0.9.1 defaults; the rule at c = 0.5, 1, 2,
2.5) on the 2% product subsample, each with its odd/even parity halves, the
split-half reliability harness (`docs/results/stage2_reliability_v091_pole.md`,
`results/stage2_reliability_v091_pole.json`) and a decomposition of
$r_{\text{within}}$ by whether the rule moved the cell
(`docs/results/v091_pole_reliability_decomposition.txt`; it replicates the
harness totals). The step census against base
(`docs/results/v091_pole_step_census.txt`) cleared the magnitude screen by
construction (c = 1: p50 1.6e-03, p90 0.39, p99 2.45).

| c | cells moved (of the full clean set) | fallback σ → share of rows at it | $r_{\text{within}}$ (Δ vs base) | rank ρ | $r_{\text{raw}}$ | within-cell sd | non-converged | shrink wt | `opt_tariff` median |
|---|---|---|---|---|---|---|---|---|---|
| base | — | 2.306 → 11.8% | 0.333 | 0.343 | 0.473 | 0.826 | 2.3% | 0.915 | 0.653 |
| 0.5 | 28,737 | 2.405 → 24.9% | 0.355 (+0.022) | 0.355 | 0.497 | 0.672 | 0.8% | 0.926 | 0.654 |
| **1** | **55,396** | **2.473 → 36.8%** | **0.365 (+0.032)** | 0.364 | 0.507 | 0.621 | 0.6% | 0.934 | 0.662 |
| 2 | 94,769 | 2.585 → 56.8% | 0.368 (+0.035) | 0.366 | 0.520 | 0.554 | 0.2% | 0.944 | 0.664 |
| 2.5 | 108,457 | 2.628 → 64.7% | 0.372 (+0.039) | 0.370 | 0.527 | 0.532 | 0.3% | 0.947 | 0.664 |

Decomposition (split-half keys; the rule's own c defines "moved"):

| c | moved: keys / cells / r / sd | unmoved: keys / cells / r / sd |
|---|---|---|
| base (c = 1 classes) | 20,208 / 1,133 / 0.305 / 1.092 | 65,066 / 2,900 / 0.352 / 0.724 |
| 0.5 | 11,359 / 643 / 0.376 / 0.638 | 73,774 / 3,386 / 0.352 / 0.677 |
| 1 | 21,342 / 1,158 / 0.378 / 0.619 | 63,782 / 2,862 / 0.361 / 0.622 |
| 2 | 38,687 / 1,966 / 0.381 / 0.565 | 46,355 / 2,048 / 0.357 / 0.544 |
| 2.5 | 45,673 / 2,254 / 0.384 / 0.546 | 39,489 / 1,761 / 0.357 / 0.515 |

**Reading.** This is the identification signature at every c, not the
shrinkage one: under base the pole cells reproduce worse than the rest
(0.305 vs 0.352) with far wider dispersion (sd 1.09 vs 0.72); once estimated
at a σ away from the pole they reproduce at or above the unmoved cells
(0.376–0.384) at an equal sd. The caveat on record: the unmoved cells also
tighten (sd 0.724 → 0.622 at c = 1, r +0.009) through the priors (the moved
cells' ω leave them), the σ_V lookup and the shifted fallback value; small,
and not where the gain lives. With c the gain flattens while the cost does
not: from c = 1 to c = 2.5 is +0.007 in r for moving another 28 points of
rows onto one global σ (65% of the table), with the within-cell sd still
falling — homogenization rather than identification at that end. The
pre-registered selection rule ("the largest c within 0.005 of the best with
the identification signature") would have picked c = 2.5; it did not weigh
what c does to the σ column, which is a product decision, and it was set
aside for that reason. **Decision (2026-10-11): c = 1.** It takes 82% of
the available reproducibility gain, the non-converged share to 0.6%, the
γ ≤ 0.01 and γ ≥ 10 populations to zero, keeps a cell σ on 63% of rows, and
has the plain statement that a σ within one standard error of 1 is not an
estimate. c = 2.5 remains the "coincides with the `sigma_robust` pole test"
alternative, available by flag.

**What ships (v0.10.0, one Stage 2a + 2b×3 session, Stage 1 untouched):**
`--stage2-sigma-pole-rule fallback --stage2-sigma-pole-se 1` as the default,
with `--stage2a-gamma-v-default priors` and `--stage2-trim-action flag`
flipped in the same patch (0101), every flag reversible to the v0.9.1
configuration. The subsample grid above is the attribution record; there
is no full-sample ladder.


### v0.10.0, the full run: attribution of the level shift and the shipped configuration's reproducibility (patch 0102)

One box session on 2026-10-12 (`r7a.16xlarge`, S3 `v0100rel_run_20261012/`):
the v0.9.x Stage-1 table loaded (sha256 908c8f53…), Stage 2a re-estimated,
three Stage-2b γ_V passes, all v0.10.0 defaults (`out_H/`, ~1 h 55 of
estimation). The run dropped 13,810 σ-edge and 55,396 σ-pole cells (113,706
clean of 280,649; fallback σ 2.473), published 6,801,807 rows with 90,201
flagged trimmed rows beside them, and filled `gamma_v_resid` on 4,911,380
rows (p50 2.3e-04, p90 0.014, p99 0.245). The γ_V iteration settles faster
with the pole cells out: pass 2→3 Tier-1 step p99 0.23 and 88% of rows below
1e-2, against 0.40 and 83% in v0.9.0 — the pole cells were feeding unstable
γ_V's into Eq. (11).

**The level shift and its attribution.** The headline γ median moved 0.644 →
0.806 and `opt_tariff` 0.733 → 0.869, far more than the subsample grid
suggested, because that grid held Stage 2a at the v0.9.x table. Two
single-pass Stage-2b runs on the box (`out_H1/`, `out_H2/`) split it:

| configuration | γ median | `opt_tariff` median | Nelder–Mead fallback cells |
|---|---|---|---|
| v0.9.1 (no rule, v0.9.x Stage 2a) | 0.644 | 0.733 | — |
| H1: rule in 2b, v0.9.x Stage 2a | 0.662 | 0.766 | 2,940 |
| H2: rule off in 2b, new Stage 2a | 0.777 | 0.828 | 8,056 |
| v0.10.0 (rule in 2b, new Stage 2a; pass 1) | 0.806 | 0.869 | 2,963 |

The rule's own cells account for about a seventh of the shift; the
re-estimated Stage 2a for the rest. Stage 2a moves because its regional σ's
no longer include pole-σ cells (regional 1/(σ−1) 0.766 → 0.679), while the
regional composite γ/((1+γ)(σ−1)) stays put (0.293 → 0.290): the import
moments pin the composite, so a higher σ is carried by a higher γ, and the
regional γ's are both the Stage-2b priors (good-level prior median 0.635 →
0.758, per-good |Δ ln| p50 0.17) and the Eq. (11) γ_V's. Row by row on the
4.74M directly estimated rows shared by both tables (convergence 0):

| Stage-1 class | share | σ moved | γ median | composite median | \|Δ ln γ\| p50 | \|Δ ln composite\| p50 |
|---|---|---|---|---|---|---|
| `no_estimate` | 10% | fallback 2.306 → 2.473 | 0.742 → 0.921 | 0.326 → 0.325 | 0.182 | 0.065 |
| `sigma_edge` | 4% | fallback 2.306 → 2.473 | 0.688 → 0.844 | 0.312 → 0.311 | 0.178 | 0.066 |
| `sigma_pole` | 24% | ~1 → 2.473 | 0.583 → 0.809 | 0.385 → 0.304 | 0.361 | 1.161 |
| `other` | 62% | no | 0.633 → 0.766 | 0.223 → 0.246 | 0.153 | 0.088 |

On the fallback classes the composite is unchanged and γ absorbs the higher
σ — the trade-off exactly. On the pole cells the composite moves because their
old σ was not an estimate (that is the rule). On `other` cells σ is unchanged
and γ rises through the priors and γ_V's of the re-estimated Stage 2a; those
were biased low by pole-σ regional cells (a σ near 1 forces a small γ through
the composite). Optimizer non-convergence among directly estimated rows is
0.42% in both releases; the v0.10.0 gate's first FAIL ("non-converged share
rose", 26.73% → 26.75%) counted the Tier-3 rows, whose convergence is −1 by
construction, and was a defect of the gate, fixed here.

**Reproducibility of the shipped configuration.** The subsample grid was re-run
locally with the new Stage-2a table (`te_grid/v0100_cfg*`;
`docs/results/stage2_reliability_v0100_cfg.md`,
`docs/results/v0100_cfg_reliability_decomposition.txt`): $r_{\text{within}}$
0.369 (base 0.333, rule with the v0.9.x Stage 2a 0.365), rank ρ 0.368,
$r_{\text{raw}}$ 0.543 (0.473 / 0.507); moved cells 0.379 at sd 0.638,
unmoved cells 0.366 at sd 0.639 (base unmoved 0.352). The Stage-2a channel
adds no noise — the levels across halves agree better under the new priors.
The pre-registered ship rule (r ≥ 0.365, rank not lower, unmoved ≥ 0.352) is
met on all three counts. **Decision: v0.10.0 ships as run.**

Also in patch 0102, so the first table with flagged rows is read correctly
everywhere: `recompute_opt_tariff()` recomputes over published rows only and
leaves the flagged rows' cell values untouched; `compare_runs.R`,
`stage2_reliability.R`, `gamma_v_fixed_point.R`, the shrinkage / EB-λ / λ /
prior-rows censuses and the sensitivity sweep read published rows; the run's
console summary counts published rows (it printed 6,892,008 estimates where
6,801,807 were published); `tests/testthat/test-flag-readers-0102.R` locks the
recompute and the gate metric.


### `sigma_source`, and exact reads of prefix config keys (patch 0103)

**`sigma_source`.** Since v0.10.0, 41% of published rows carry the single
fallback σ — cells with no usable Stage-1 estimate, cells on the (σ, ω) box
edge, and cells within one SE of the pole — and a consumer could tell them
from estimates only by matching the value. `stage2_sigma_clean()` is now the
one code path for the clean set (the runner used the same three steps inline:
converged σ > 1, the edge rule, the pole rule) and returns each cell's
provenance; the runner attaches `sigma_source` before saving the Stage-2b
table, and `scripts/add_sigma_source.R` attaches it to an existing table,
verifying that every `estimated` row carries its cell's Stage-1 σ and every
fallback row the fallback σ before writing (a rule set that does not reproduce
the table's σ column is refused). v0.10.1 is the v0.10.0 table plus this
column, produced that way without re-estimation.

**Exact reads of prefix keys.** R's `$` partial-matches list names, so on a
list without `stage2_trim`, `cfg$stage2_trim` returns `cfg$stage2_trim_action`
(patch 0101 found it when the synthetic fixture gained the longer key).
`tests/testthat/test-config-partial-match.R` now fails on any `cfg$` /
`opts$` / `config$` read of a key that is a strict prefix of another config
key; it found four more, all converted to `[[ ]]`: `opts$stage` (prefix of
the `stage1_*` / `stage2_*` options), `opts$stage2_prior` (prefix of
`stage2_prior_*`), a remaining `opts$stage2_trim`, and `cfg$exporter` — the
exporter column name, which on a hand-built config without it would have
returned `exporter_weight` ("trade_value"). Production configs always carry
every key, so no published number was affected. Also: the run log's "Stage
2a starting values / plateau fallback" line drops the retired plateau wording.


### Box tooling and the generic release gate (patch 0104)

`scripts/box/setup.sh` (placement: credentials, packages, the raw cache from
S3 with a size check, the released tables hash-verified, Stage 1 placed so the
run loads it) and `scripts/box/preflight.sh` (the gate in front of every
launch: refuses outside tmux, checks the role, packages, cache and the Stage-1
hash, and prints the expected durations) replace the pasted blocks of earlier
runbooks; `docs/box_session_template.md` is the session shape they fit.
`analysis/gate_release.R` replaces the version-specific `gate_v0100.R` (kept
for the record): beyond schema, row-count and optimizer-convergence checks, it
reconstructs every row's σ from the Stage-1 table through
`stage2_sigma_clean()` and fails if any row carries a σ the rules do not
imply, if a fallback row claims `sigma_robust`, or if `sigma_source` disagrees
with the reconstruction. `tests/testthat/test-gate-release.R` locks the PASS
path and the H3 / H4 / H5 failures.


### Two measurements for the paper: the reference exporter and λ (patch 0105, design fixed before the numbers)

**The reference exporter.** Every cell's moments are differenced against one
reference exporter, chosen as the exporter with the most periods and then the
largest total value (`choose_reference()`). Its noise enters every other
exporter's differenced moments. `--stage2-reference-rule` (default
`periods_value`, every release reproduces bit for bit) adds `periods_stable`
(most periods, then the least variance of Δln p) and `value` (largest total
value, periods ignored). The rule acts in Stage 2a as well as 2b — the
regional cells run the same cell estimator — so the measurement re-estimates
Stage 2a on the subsample for every configuration, including a re-run of the
default; the 2026-10-12 attribution showed what holding Stage 2a fixed misses.

**λ.** The Stage-2b ridge weight is fixed at 0.1 (Stage 2a's at 0.05); the EB
census found its level unidentified by the data. `--shrinkage-lambda` acts in
Stage 2b only, so the λ rungs (0.03, 0.3) reuse the v0.10.0 Stage-2a table and
compare against the existing `v0100_cfg` halves (λ = 0.1, same table).

**Design.** The 2% product subsample (seed 20260926), single γ_V pass, trim
action `drop` for comparability with the earlier grids, odd/even parity
halves, `analysis/stage2_reliability.R` on the within-cell-demeaned log γ.
Ship rule for either flag: $r_{\text{within}}$ at least 0.03 above its base
with the rank correlation not lower; for λ additionally the within-cell sd
may not fall by more than 25% (a gain bought by shrinkage alone is not
identification). If neither alternative λ clears, the paper's stance is that
λ = 0.1 is a regularizer whose level the data do not pin and whose
neighbours do not improve reproducibility; if neither reference rule clears,
the reference note documents the current rule with the measured
alternatives. A rule that clears waits for one batched session (v0.11.0)
with any other cleared item, re-measured as shipped.
`tests/testthat/test-reference-rule.R` locks the rules and the bit-identity
of the default.


### The reference exporter and λ, measured: the 2% subsample of 2026-10-12 — both closed, no session (patch 0106)

Ten half-runs on the design patch 0105 fixed (2% product subsample, seed
20260926, single γ_V pass, trim action `drop`, odd/even halves;
`docs/results/stage2_reliability_m_reference.md`,
`docs/results/stage2_reliability_m_lambda.md` and their JSON). Split-half
reliability of the within-cell-demeaned log γ:

| configuration | keys | cells | $r_{\text{within}}$ | rank ρ | $r_{\text{raw}}$ | within-cell sd (A / B) |
|---|---|---|---|---|---|---|
| reference `periods_value` (base; Stage 2a re-estimated on the subsample) | 85,100 | 4,020 | 0.368 | 0.368 | 0.542 | 0.638 / 0.644 |
| reference `periods_stable` | 85,100 | 4,020 | 0.367 | 0.369 | 0.546 | 0.617 / 0.626 |
| reference `value` | 83,100 | 3,880 | 0.367 | 0.369 | 0.538 | 0.642 / 0.649 |
| λ = 0.1 (base, `v0100_cfg`; v0.10.0 Stage 2a) | 85,100 | 4,020 | 0.369 | 0.368 | 0.543 | 0.639 / 0.644 |
| λ = 0.03 | 85,100 | 4,010 | 0.362 | 0.360 | 0.484 | 0.882 / 0.892 |
| λ = 0.3 | 85,100 | 4,030 | 0.368 | 0.375 | 0.621 | 0.456 / 0.457 |

**Reference exporter.** All three rules reproduce within 0.001 of each other;
none approaches the +0.03 bar. The `value` rule also loses ~140 cells (a
large but short-panelled reference cannot difference the rest of the cell).
The re-run base (0.368, Stage 2a re-estimated on the subsample) reproduces
`v0100_cfg` (0.369, full-sample Stage 2a), which confirms that the λ rungs
could reuse the shipped Stage-2a table. **Stance for the paper:** the
reference exporter is the exporter with the most periods, then the largest
total value; the choice is immaterial for what the estimates reproduce —
the most-stable-price and largest-value alternatives give the same
reliability.

**λ.** The reproducible part of the within-cell heterogeneity is flat across
a tenfold range of λ (0.362 / 0.369 / 0.368; neither alternative within 0.03
of clearing, and λ = 0.3 breaches the 25% sd guard at −29%). What λ governs
is how much dispersion is shown — within-cell sd 0.88 / 0.64 / 0.46 — and
$r_{\text{raw}}$ rises with λ (0.484 / 0.543 / 0.621) because shrinking both
halves toward a common prior makes their levels agree mechanically, not
because the data say more. **Stance for the paper:** λ = 0.1 is a regularizer
whose level the data do not pin (as the EB census found) and whose
neighbours do not improve reproducibility; the within-cell ordering of
exporters is robust to it, the magnitude of within-cell dispersion is
conditional on it. The README states this for consumers.

**Outcome.** Both flags stay default-off; no v0.11.0 session is warranted by
them. The export-share denominator remains the one unmeasured item (it needs
a cache rebuild from the BACI CSVs).


### The precision-scaled ridge and its empirical-Bayes τ² (patches 0132–0135)

The shipped log ridge weighs λ against each cell's raw data term, which is
measured in squared log price and share changes, so the pull toward the
product prior scales with roughly the fourth power of the cell's price
volatility rather than with how informative its data are.
`--stage2-ridge-scale cell` (patch 0132) divides every row weight of a cell by
the noise variance of a time-averaged squared shock, 2·ȳ²/t̄, and replaces λ
by 1/τ², the prior precision of ln γ around the product prior; Stage 2a keeps
the shipped ridge. τ² is set by empirical Bayes (patch 0133,
`analysis/ridge_tau2_eb.R`): Stage 2b is estimated on two halves of the years
at a weak prior, and the covariance of the two halves' deviations from the
prior, divided by the products of the rows' data shares, estimates the
variance of the recoverable signal (2.5% trim of runaway rows). The halves are
alternate four-year blocks (`--t-parity block-a / block-b`): under odd and
even years every interior level year enters both halves, and with it a unit
value's level measurement error.

Measured: at known truth the scaled ridge recovers importer differences within
a product far better than the shipped one and keeps the product-level signal
(reading R5, `docs/results/known_truth_ridge.md`); the τ² estimator lands in
the useful range in every world, overstating the true variance by a median of
about a fifth (R6, `docs/results/known_truth_eb.md`). On the 2% subsample τ² =
0.89 and the adoption reading is "adopt-candidate"
(`docs/results/ridge_tau2_check.md`): importer differences within a product
reproduce across the halves at 0.292 against 0.266 under the shipped ridge.
The cell-level tariff check of patch 0135 (`docs/results/ridge_tariff_check.md`)
read **"do not release"**: cell-level ln `opt_tariff` reproduces at 0.344
against 0.391 shipped, and row-level ln γ at 0.240 against 0.337. At τ² = 0.89
the looser shrinkage admits more noise than signal in the published columns.
**The experiment is closed (patch 0136)**: the shipped ridge stays, and
`--stage2-ridge-scale` / `--stage2-ridge-tau2` remain in the code, off by
default. Not pursued: a fixed τ² = 0.1 (the balanced arm at known truth) would
have been a second attempt after the pre-registered plan failed.
Two caveats travel with it: τ² comes from the subsample's 25 products and is
applied to all of them, and patch 0134 found that the option had never reached
Windows PSOCK workers before then (`.ridge_cell_scale` was missing from
`stage2_worker_fns`), so only single-core runs and the 0134 re-runs measured it.

### Reference exporters in the two stages (patch 0125)

Both stages difference every exporter against a reference exporter chosen by
the same rule -- the most periods, ties by total value -- but each counts on
its own sample. Stage 1 (`prepare_cell_moments()`) counts years in levels on
the untrimmed panel; Stage 2 (`choose_reference()`, `--stage2-reference-rule
periods_value`) counts the differenced years it keeps after the
|Δ ln p| ≥ 2 trim. The two references coincide where an exporter trades every
year without large unit-value jumps, and can differ where gaps or jumps change
the count.

Nothing requires them to coincide. In population each stage's estimates are
the same for any reference (the reference-differenced moments hold for every
choice of k), and Stage 2 takes Stage 1's σ as a number, not its reference.
What the reference changes is finite-sample: an exporter's observation in year
t needs the reference's difference in t, so each year the reference lacks one
is lost for the whole cell, and the reference's own shocks enter every
observation of the cell. Stage 2's sensitivity to its own rule was measured on
the 2% subsample (patch 0106, above): r_within 0.368 / 0.367 / 0.367 under
periods_value / periods_stable / value. Aligning Stage 2 to Stage 1's reference
would cost a Stage-2 session for a change with no population consequence and no
measured effect; aligning Stage 1 to Stage 2's would re-estimate every σ.
Neither is planned.

The open question is Stage 1's counting basis: years in levels, not the
differenced years its moments use. `analysis/reference_exporter_census.R`
measures on the raw cache and the shipped tables, without estimation: how often
the two references differ; the Stage-1 observations the level count loses
against the best of a cell's five longest differenced series (the one sharing
the most years with the other exporters); and how often the Stage-1 reference's
own series carries |Δ ln p| ≥ 2 years, which Stage 1 keeps by the 2026-09-22
sample decision (`docs/methodology/sample_rule_decision.md`). Its reading is
fixed before it is run: a local Stage-1 A/B of a rule that keeps more
observations is worth running if the current rule loses at least 5% of a
cell's usable observations in at least 10% of cells; otherwise the rule stays.

**Measured (2026-10-15, `docs/results/reference_exporter_census.md`; the full
raw cache, 113.8 million rows, 1995–2024): closed, both rules stay.** The two
references differ in 17.7% of the 181,779 cells with a Stage-1 estimate and
published Stage-2 rows (the census's copy of the Stage-2 rule reproduces the
published `ref_exporter` in 100.0% of 231,136 cells). Stage 1 uses 72,087,352
observations; the best of each cell's five longest differenced series would
give 72,182,375 (+0.13%), the counting-basis alternative 72,122,810 (+0.05%),
and a reference present in every year 72,642,607 (+0.77%). The current rule
loses at least 5% of a cell's observations in 4.3% of cells (median 0.0%, p99
23.1%), under the 10% bar. Informational: the Stage-1 reference's own series
has at least one |Δ ln p| ≥ 2 year in 36.6% of cells, and such years enter a
median 8.5% of those cells' Stage-1 observations (p90 28.6%). The 2026-09-22
sample decision keeps them; a reference rule that avoids them, without
trimming any observation, would be a separate measurement.

### The export-share denominator: `--stage2-export-total {quantity|all}` (patch 0107, design fixed before the numbers)

**The issue.** BACI carries some flows with a value but no quantity. They
cannot enter a unit value, so dropping them from the price moments is right;
but the raw cache drops them at the HS6 line *before* any total is formed, so
the share denominators exclude them too — and a value-only HS6 line inside
an HS4 flow is dropped from that flow's own value as well. On the import side
(Eq. (10), and all of Stage 1) shares enter only as differences against the
reference exporter in the same importer-year, so the importer total cancels
exactly. On the export side, exporter j's share of its own total exports
$s^J_{ij} = x_{ij}/V_j$ enters Eq. (11) separately for destination $i$ and
for the reference destination $v$, with coefficients built from $\gamma_I$
and $\gamma_V$. With measured $V_j(1 - m_{jt})$, where $m_{jt}$ is the value
share of j's exports lacking a quantity, the mismeasurement contributes a
term proportional to $(\gamma_I - \gamma_V)\,\Delta\ln(1 - m_{jt})$: it
cancels only where $\gamma_I = \gamma_V$, i.e. it sits in exactly the
variation that identifies exporter-specific γ. Expected small on average
(value-only flows are a small share of value, only the *change* in the
excluded share enters, scaled by the γ gap); the risk is concentrated —
reporting changes produce spikes in $\Delta\ln(1-m)$ for particular
exporter-years.

**The fix, default-off.** `scripts/build_export_totals.R` reads the BACI year
files one at a time with the cache's rules except the quantity filter and
writes, per (year, good, exporter), the value of all flows (`value_all`) and
of the flows with a quantity (`value_qobs`), plus the census of value-only
flows (`docs/results/export_totals_census.md`). Under
`--stage2-export-total all`, `prepare_data()` replaces the exporter total with
`value_all` (mapped to regions for Stage 2a) after checking that `value_qobs`
reproduces the panel's own exporter totals to 1e-9 — a table built with other
rules, or missing a panel cell, is refused. Numerators, unit values and the
import side are untouched; `quantity` (default) reproduces every release bit
for bit.

**Measurement and decision rule (fixed now).** Two half-runs on the 2%
product subsample (seed 20260926; `--stage all` with the v0.10.x Stage 1
loaded, so Stage 2a is re-estimated under the option; single γ_V pass; trim
action `drop`) against the existing `m_ref_base` halves — the shipped
configuration estimated the same way — with the split-half harness and the
step census on the odd halves. Decision:
- $\Delta r_{\text{within}} \ge +0.03$ with rank ρ not lower: default flip
  at the next batched session;
- $-0.01 < \Delta r_{\text{within}} < +0.03$: the corrected denominator is
  the model's definition and costs nothing to carry; it becomes the default
  at the next Stage-2 session that happens for another reason, with no
  session for it alone;
- $\Delta r_{\text{within}} \le -0.01$: keep `quantity` and record the census.
The census is recorded whichever way it goes. `tests/testthat/
test-export-totals.R` locks the table, the replacement, the refusals, the
regional mapping and the bit-identity of the default.


### The export-share denominator, measured (patch 0108) — negligible; queued as the next session's default

**The census** (`scripts/build_export_totals.R` over the 30 BACI year files,
2026-10-13; `docs/results/export_totals_census.md`,
`results/export_totals_census.json`; the 4,976,887-row table is on S3 under
`cache/`). Value without a quantity is 1.33% of all value — 5–7% in
1995–1999, then 0.7–1.5% from 2000, when BACI's quantity coverage improves.
28.5% of exporter-good-year cells carry some value-only flow (holding 68.3% of
value); 77,523 cells have no flow with a quantity and are absent from the
panel. Across panel cells $m = 1 - \text{value}_{qobs}/\text{value}_{all}$
has p50 0, p90 0.0031, p99 0.61. Between consecutive years of the same
exporter and good (4,234,489 pairs) $|\Delta\ln(1-m)|$ has p50 0, p90 0.016,
p99 1.31 (max 15.5), exceeding 0.10 in 5.2% of pairs; value-weighted p50
5.7e-06, p90 0.0036, p99 0.24. Small on average, with a real tail and a
1999→2000 break that shifts many exporters' measured totals in the same year.

**The A/B** (patch 0107's design; `m_exptot_odd/even` against
`m_ref_base_odd/even`; `docs/results/stage2_reliability_m_exptot.md`,
`docs/results/export_total_step_census.txt`):

| configuration | keys | cells | $r_{\text{within}}$ | rank ρ | $r_{\text{raw}}$ | within-cell sd (A / B) |
|---|---|---|---|---|---|---|
| `quantity` (base) | 85,100 | 4,020 | 0.368 | 0.368 | 0.542 | 0.638 / 0.644 |
| `all` | 85,100 | 4,020 | 0.367 | 0.368 | 0.542 | 0.638 / 0.643 |

Step on the odd halves, 83,652 shared Tier-1 rows: $|\Delta\ln\gamma|$ p50
2.6e-04, p90 0.0034, p99 0.061 (max 3.0), 95.4% below 1e-2 — the scale of the
γ_V iteration's own pass-to-pass residual; γ and `opt_tariff` medians
unchanged. The census tail does not reach the estimates: the error enters
Eq. (11) scaled by $\gamma_I - \gamma_V$, is averaged within exporter over
periods, and sits mostly in thin cells that carry little trade weight.

**Decision**, by the rule fixed in patch 0107: $\Delta r_{\text{within}} =
-0.001$ falls in $(-0.01, +0.03)$, so the all-value totals — the model's own
definition, costless to carry — become the default at the next Stage-2
session that happens for another reason; there is no session for this
alone. v0.11.0 overtook it: with the export moment on values (next section) the
exporter total enters nothing.

### The export moment on values: `--stage2-export-moment {share|value}` (patch 0110, design fixed before the numbers)

**The issue.** Soderbery's Eq. (8) writes the export supply curve with prices
on export shares, $D^v\ln p_{ij} = \rho_I\,\Delta\ln s^J_{ij} - \rho_V\,\Delta\ln s^J_{vj} + \delta$.
His own Eq. (7) gives $\ln p_{ij} = \eta_{ij}/(1+\gamma_{ij}) + \rho_{ij}\ln s^J_{ij} + \rho_{ij}\ln V_j$,
so the reference-differenced curve carries $(\rho_I - \rho_V)\,\Delta\ln V_j$, with
$V_j$ the exporter's total sales. Eq. (8) leaves that term in the error, where
it is correlated with the Eq. (9) demand residual through $V_j$ whenever
$\gamma_I \neq \gamma_V$ -- the variation the model exists to estimate. The
import side has no such term: Eq. (6) is written shares-on-prices and the
importer total cancels. Patch 0107's denominator finding was the
measurement-error face of the same term. Tests A-E of the structural-DGP
harness draw data from Eqs. (8)-(9) themselves and could not see it.

**The fix, default-off.** With $R = p\,x$ the supply curve is exact on log
values, $\ln p = \eta/(1+\gamma) + \rho\ln R$, so Eq. (8) holds with
$\Delta\ln R$ in place of $\Delta\ln s^J$; Eq. (9) is a difference across
destinations and is unchanged. The nine-term Eq. (11), its coefficients, the
C++ objective, the Jacobian and the SEs are untouched: under `value`,
`prepare_data()` puts log export value where the export share was. The
exporter total then enters nothing, so `--stage2-export-total` is moot under
`value`. `share` (default) reproduces every release bit for bit.

**Evidence before the flag (sandbox, 2026-10-13).** Harness Test F (the export
side simulated from the primitives): at the truth the share form misses by up
to about a tenth of the outcome when $\gamma_I \neq \gamma_V$, the value form
stays at noise. In a cell simulation from the primitives (one importer, 16
exporters each selling to six destinations, every γ estimated jointly with σ
at the truth; 300 cells at T = 30 with λ = 0.1 and 50 at T = 3,000 without the
ridge), median log bias / median |log error| / median within-cell rank
correlation with the truth:

| export side | baseline, T = 3,000 | baseline, T = 30, λ = 0.1 (rank) | stress, T = 3,000 | stress, T = 30, λ = 0.1 (rank) |
|---|---|---|---|---|
| shares (shipped) | −0.052 / 0.115 / 0.943 | 0.318 | −0.131 / 0.207 / 0.928 | 0.325 |
| values (`value`) | −0.006 / 0.101 / 0.959 | 0.328 | −0.032 / 0.133 / 0.965 | 0.350 |
| total differenced out (not implemented) | −0.009 / 0.114 / 0.941 | 0.285 | −0.037 / 0.157 / 0.951 | 0.244 |

The stress design has concentrated export shares and heterogeneity sd 1.0.
The value form removes the population bias and ranks at least as well at the
pipeline's operating point; differencing the total out instead is unbiased but
discards share variation and ranks worse at T = 30. The simulation omits the
BW weights, unit-value measurement error and the import constant, and gives
γ_V at the truth, so the magnitude on BACI is the A/B's question.

**Measurement and decision rule (fixed now).** As patch 0107: two `--stage all`
half-runs on the 2% product subsample (seed 20260926; the v0.10.x Stage 1
loaded, so Stage 2a is re-estimated under the option; single γ_V pass; trim
action `drop`) as `m_expval_odd/even` against the existing `m_ref_base`
halves, with the split-half harness and the step census on the odd halves.
Decision:
- $\Delta r_{\text{within}} \ge +0.03$ with rank ρ not lower: default flip at
  the next batched session;
- $-0.01 < \Delta r_{\text{within}} < +0.03$: `value` is the model's own form
  and costs nothing to carry; it becomes the default at the next Stage-2
  session held for another reason, and replaces the queued
  `--stage2-export-total all` flip, which is moot under `value`;
- $\Delta r_{\text{within}} \le -0.01$: keep `share`, record the result, and
  state the misspecification in the paper.


### Stage-2a rows handed to Stage 2b: `--stage2a-handoff-rows {all|published}` (patch 0110)

**The bug.** Since v0.10.0 (`--stage2-trim-action flag`) the Stage-2a table
keeps the rows its tail trim flagged. `run_estimation.R` builds Stage 2b's
good-level priors and regional γ_V (`stage2b_priors_from_regional()`) and the
starting values (`init_from_regional()`) from that table, and
`is_estimated_row()` does not read `trim_reason`, so the flagged tails entered
all three; only the γ_V pass lookups and the console summary filtered
(patches 0093/0102). The flag action was meant to change what the table
shows, not what Stage 2b estimates. Medians bound the effect -- each one-sided
flagged row moves a median by one order statistic -- but it also confounds the
v0.10.0 attribution: run H2's "new Stage 2a" changed the pole rule, the γ_V
default and this at once.

**The fix.** `stage2a_handoff_rows()` (`R/iteration_helpers.R`): `published`
hands over the `trim_reason`-NA rows only; `all` (default) reproduces every
release; the two coincide under `drop`. `analysis/handoff_rows_census.R`
recomputes the priors and regional γ_V both ways from the shipped Stage-2a
table (`results/stage2a_handoff_census.json`).

**Decision.** A correctness fix, not a methodology choice: `published` becomes
the default at the next Stage-2 session whatever the census shows; the census
is recorded with it.


### The export moment on values, measured (patch 0112)

Run 2026-10-13 on the local machine with patch 0107's design as fixed in patch
0110: two `--stage all` half-runs on the 2% product subsample (seed 20260926;
the v0.10.x Stage 1 loaded, Stage 2a re-estimated under the option; single γ_V
pass; trim action `drop`) under `--stage2-export-moment value`, scored together
with the existing `m_ref_base` halves in one call of
`analysis/stage2_reliability.R` (priors from the base run's Stage-2a table;
`docs/results/stage2_reliability_m_expval.md`):

| config | keys | cells | r_within | rank ρ | r_raw | sd_within (odd / even) |
|---|---|---|---|---|---|---|
| `m_ref_base` (export shares, shipped) | 8.51e4 | 4.02e3 | 0.368 | 0.368 | 0.542 | 0.638 / 0.644 |
| `m_expval` (export values) | 8.51e4 | 4.02e3 | 0.360 | 0.362 | 0.537 | 0.633 / 0.637 |

Step census, odd halves, shares → values (`gamma_v_step()` over 83,687
published keys): |Δ ln γ| p50 0.0056, p90 0.071, p99 0.64, max 5.68; 61.2% of
keys move by less than 0.01.

**Decision.** $\Delta r_{\text{within}} = -0.008$ -- between −0.009 and −0.007
whatever the rounding -- inside $-0.01 < \Delta < +0.03$: the value form, the
moment the model implies, becomes the default at the next Stage-2 session held
for another reason and replaces the queued `--stage2-export-total all` (the
exporter total enters nothing under `value`). It costs a hair of split-half
reproducibility, as the cell simulation from the primitives suggested at
fifteen periods per half, and it moves γ twenty times more than the
denominator did (step p50 0.0056 against 2.6e-4): the misspecification is real
in the data, small at the median, and up to a factor of $e^{0.64} \approx 1.9$
at the 99th percentile. Both half-runs wrote their records under `--out-dir`
(patch 0111) and none into the working directory.


### The Stage-2a handoff and the v0.10.2 censuses, measured (patch 0112)

**Handoff census** (`analysis/handoff_rows_census.R` on the shipped Stage-2a
table; `results/stage2a_handoff_census.json`): 5,798 flagged rows (γ high
1,834, γ low 1,873, σ low 2,091); 399,154 rows behind the priors under `all`
against 393,486 published. Leaving the flagged rows out moves the good-level
prior of 757 of 1,240 goods (|Δ ln| p50 1.2e-4, p90 0.0093, p99 0.112, max
0.447) and the regional γ_V of 2,499 of 25,064 region × good cells (p99 0.398,
max 5.41); 135 cells have a regional γ_V only because of flagged rows. The
decision stands: `published` at the next Stage-2 session. The README states it
under Known limitations. (Patch 0144) The census above is of the v0.10.2
Stage-2a table; `scripts/refresh_table_censuses.R` re-ran it on the shipped
v0.11.3 table: `docs/results/stage2a_handoff_census_v0113.md`.

**Optimizer fallbacks of the v0.10.0 run** (`out_H`, pass 3;
`docs/results/stage2_fallback_census_v0101.md`): 2,730 cells reached the
L-BFGS-B cap (7,710 at v0.9.0); the Nelder-Mead restart was worse than the
discarded point on 79.4% of them (86% at v0.9.0) and reported convergence on
1,794. The drop is the pole rule's: the σ-near-1 cells, whose objective is
badly scaled, now take the fallback σ.

**Shrinkage of the v0.10.1 table** (`docs/results/stage2_shrinkage_census_v0101.md`):
median data share 0.083 (0.105 at v0.9.0), trade-weighted 0.227 (0.274), a
cell's largest exporter 0.378 against 0.033 below tenth (0.420 / 0.043).
Shrinkage strengthened because the pole rule moved σ away from 1, where the
$1/(\sigma - 1)$ coefficients had inflated the data curvature. The first v0.10.2
README quoted this census under `--shrink-wt-def legacy` -- the script's default
until now, the data share $2(1-s)/(2-s)$ of the pre-v0.7.4 SE form --
(0.153 / 0.304 / 0.548 / 0.064), corrected in `b98134f`. From patch 0112 `half`
is the default and `scripts/build_readme.R` refuses a shrinkage census computed
under any other definition.


### The v0.11.0 run (patch 0114)

**Before the box** (2026-10-13, local; the 2% product subsample, seed 20260926,
single γ_V pass, trim action `flag` so the handoff change is exercised;
`docs/results/stage2_reliability_v0110_cfg.md`):

| config | keys | cells | r_within | rank ρ | r_raw | sd_within (A / B) |
|---|---|---|---|---|---|---|
| `v0100_flag` (v0.10.x defaults) | 8.51e4 | 4.02e3 | 0.368 | 0.368 | 0.542 | 0.639 / 0.644 |
| `v0110_cfg` (v0.11.0 defaults) | 8.51e4 | 4.02e3 | 0.360 | 0.362 | 0.537 | 0.633 / 0.637 |
| `v0110_period` (1995–2009 vs 2010–2024) | 6.11e4 | 3.53e3 | 0.099 | 0.108 | 0.352 | 0.603 / 0.561 |

Rule fixed in patch 0113: $\Delta r_{\text{within}} = -0.0077$, rank $-0.0062$,
both above $-0.02$ -- proceed. The new defaults reproduce the value-only A/B to
the third decimal, so the handoff change adds nothing measurable on the
subsample, where the regional trim flags only a few dozen rows; the
cross-period reliability under the new configuration (0.099) matches the v0.8.0
grid's 0.091.

**The box** (2026-10-14, `r7a.16xlarge`, 62 cores; clone `07681c8`, tree
`38d3fefa`; header `Export moment: value | Stage-2a handoff rows: published`;
S3 `v0110rel_run_20261014/out_I/`). Stage 1 loaded, not re-estimated (113,706
clean cells, σ median 2.473; 13,810 edge and 55,396 pole cells to the
fallback). Stage 2a 3.8 min, 422,212 published rows beside 5,823 flagged, γ
median 0.781; Stage 2b's priors from its 393,461 published directly estimated
rows. Stage 2b's three γ_V passes 39.9, 35.4 and 36.1 min; the step against the
previous pass p50 / p90 / p99 = 0.0015 / 0.065 / 0.63 (pass 2) and
2.1e-4 / 0.0125 / 0.22 (pass 3); `gamma_v_resid` filled on 4,920,407 rows;
2,370 cells reached the Nelder-Mead restart in pass 3. Final table 6,892,008
rows (6,801,742 published, 90,266 flagged); Tier 0 / 1 / 2 / 3 = 3.3 / 70.1 /
0.2 / 26.4%; `sigma_source` on published rows: estimated 4,016,326,
fallback_no_estimate 734,198, fallback_sigma_edge 299,320,
fallback_sigma_pole 1,751,898.

**The release gate** (v0.11.0 against the v0.10.2 table): PASS. Published rows
6,801,807 → 6,801,742; median γ 0.8064 → 0.8044; median `opt_tariff`
0.8687 → 0.8523; σ median 2.4728, fallback share 41.0%, non-converged 0.42%,
Tier 3 26.4% and `sigma_robust` TRUE 24.2% unchanged. |Δ ln γ| on shared
directly estimated rows, by σ source:

| σ source | rows | p50 | p90 | p99 | below 1e-2 |
|---|---|---|---|---|---|
| estimated | 2,943,963 | 6.98e-3 | 0.108 | 0.884 | 56.6% |
| fallback_no_estimate | 484,837 | 1.02e-2 | 0.128 | 0.978 | 49.7% |
| fallback_sigma_edge | 203,190 | 1.03e-2 | 0.134 | 1.059 | 49.4% |
| fallback_sigma_pole | 1,275,909 | 7.89e-3 | 0.106 | 0.843 | 54.6% |

The tail is wider than the subsample's single-pass step for the export moment
alone (p99 0.64): the full run adds the handoff change -- which moved 757 of
1,240 goods' priors, up to 0.447 in logs -- and three γ_V passes.

**Two latent bugs, both met on first real use.**
- `scripts/box/setup.sh` and `preflight.sh` (patch 0104) read the manifest sha
  with `awk -F'","' '{print $3}'`, which never matched `data/manifest.csv`
  (its size column is unquoted, so field 3 ran to the end of the row). The
  session's `setup.sh` failed its Stage-1 check after placing the table; both
  scripts were patched in place on the box (`grep -o '[0-9a-f]\{64\}'`) and the
  table verified before the launch. Patch 0114 makes the same change in the
  repo; `tests/testthat/test-box-scripts.R` checks both scripts and that every
  manifest row carries exactly one 64-hex string, its sha256.
- The runner's `sigma_source` (patch 0103) used `:=` inside
  `attach_sigma_source()` on a table whose over-allocation the γ_V passes had
  lost, so the column landed on a copy local to the function (the run's
  data.table "shallow copy" warning) and the saved table had 22 columns; the
  counts it printed were right. The release train adds the column with
  `scripts/add_sigma_source.R` -- the same code path, which verifies that
  estimated rows carry their cell's Stage-1 σ and fallback rows the fallback --
  gated on the counts above. Patch 0114: the function returns the labelled
  table, the runner `setDT()`s and assigns it back, and a test reproduces the
  lost over-allocation.

**The Eq. (8) correction, for the paper and for the note to Soderbery.** The
printed Eq. (8) (prices on export shares) omits $(\rho_I - \rho_V)\,\Delta\ln V_j$,
which inverting his Eq. (7) leaves. His footnote 8 (p. 48) defers how the
equations are built and the errors defined to an online Appendix A, which is in
neither copy of the article at hand; his §3.3 (p. 52) describes the export-side
error as "structurally the reference difference of first-differenced export
supply shocks for the same exporter" -- a pure supply-shock error, which is what
the value form delivers and the share form does not. His footnote 11 notes that
both sets of shares can be built from one reported flow "using the totality of
world trade", which is BACI's case.

### Audit #7: what the release gates called non-convergence, and three measurements fixed before their numbers (patches 0116, 0117)

**The gates' non-convergence (patch 0116).** The cell estimator writes optim()'s
own code on every row of a fit that did not converge (1 at the 5,000-iteration
cap; 10, 51, 52) and -1 only on imputed rows: Tier-3 rows, and the reference row
of a cell whose other exporters are all Tier 3. `analysis/gate_v0100.R` (patch
0102) and `analysis/gate_release.R` (patch 0104) counted -1 among tier < 3 rows as
optimizer non-convergence, which is the share of those imputed reference rows:
the "0.42% in both releases" of the v0.10.0 record above and of the v0.11.0 run is
that share (with the shipped 1,819,483 `tier3_prior` rows it implies Tier 3 at
26.44%, the card's 26.4%), and the gates' H3 could not fail on a real rise in
non-convergence. `stage2_convergence_census()` (`R/utils_general.R`) is now the
one definition; the gates report the two shares apart, and
`analysis/stage2b_convergence_census.R` records the optimizer's figure for the
shipped table. The v0.11.0 fallback census implies 1,928 cells published a point
that is not a converged optimum (1,868 L-BFGS-B points at the cap, 60 Nelder–Mead
restarts without convergence); the census gives their row share.

**Why the next three measurements are not split-half reliability.** Every
decision since v0.8.0 was taken on the split-half reproducibility of the
within-cell γ on the 2% subsample. The halves share the full-panel σ (Stage 1),
the Stage-2a priors and the γ_V lookups. A rule that replaces a noisy shared σ by
one constant raises the agreement of the halves whether or not it brings σ closer
to the truth: on the σ-pole grid above, r_within rose monotonically with the share
of rows at the fallback (0.333 → 0.355 → 0.365 → 0.368 → 0.372 as that share went
11.8% → 64.7%) while the within-cell sd fell (0.826 → 0.532). The metric measures
stability; questions about σ need truth or out-of-sample prediction. And the
subsample is 25 goods, with no interval on the differences (c = 1 cleared its
+0.03 bar by 0.002). Patch 0117 adds:

1. **The σ-pole rule at known truth** (`validation/pole_rule_accuracy.R`). Pillar
   2's simulator (J = 25, T = 30) at σ ∈ {1.2, 1.5, 2, 3, 5, 8} × ω ∈ {0.3, 1, 3},
   200 cells per point, the shipped Stage-1 estimator at cap 50. The cells of a
   grid point share one σ — they are one good's cells. Policies for the σ Stage 2
   uses: P0 the truth; P1 no pole rule (the estimate if usable, else the global
   fallback 2.4728); P2 the shipped rule; P3 the rule with a good-level fallback
   (the median kept estimate of the point). Consequence: in this homogeneous model
   the optimal tariff is ω; ω*(σ) fits the cell's population moments at the σ used
   (exactly the true ω at the true σ), so a policy's tariff error is the
   compensating ω a wrong σ forces. No Stage-2 shrinkage: in the pipeline the
   prior absorbs part of a cell's response and moves through Stage 2a instead.
   **Reading rules** (fixed in this patch; a 40-replicate debugging trial of the
   harness was seen before they were written):
   - R1, low σ: at σ ∈ {1.2, 1.5}, if P2's median tariff error exceeds P1's by more
     than 0.02 log points at either, the global fallback makes genuinely low-σ
     cells worse than their noisy estimate.
   - R2, collateral drops: if the rule drops more than 10% of usable fits at any
     σ ≥ 3, it acts on large standard errors rather than proximity to the pole,
     and replaces σ's above the fallback by a value below them.
   - R3, net: if the mean over σ values of P2's per-σ median tariff error is not
     at least 0.01 below P1's, the rule has no accuracy case in this model and its
     measured benefit is stability alone.
   - R4, M2 preview: if P3 is at least 0.01 below min(P1, P2) at four or more of
     the six σ values and never more than 0.01 above, a good-level fallback
     dominates in this model; the census below decides whether the data's
     within-good dispersion leaves room for it.
2. **Intervals for the subsample decisions** (`analysis/stage2_reliability.R
   --boot-goods B --base CONFIG`): a bootstrap over the 25 goods, from the
   existing half-run tables, no re-estimation. Reading: a past decision whose
   difference interval covers 0 is recorded as within the subsample's noise; no
   default changes on that alone.
3. **A hierarchical σ fallback, sized** (`analysis/sigma_fallback_hierarchy_census.R`,
   the shipped tables, seconds): the share of the variance of ln(σ − 1) across
   clean cells the good and region × good explain; a leave-one-out prediction of
   each estimated cell's σ from the global median against the ladder region ×
   good → good → global (a level used with ≥ 3 other clean cells); and how far
   the ladder would move the fallback cells. **Reading rule:** if the ladder's
   leave-one-out error is at least 20% below the global median's **and** at least
   25% of fallback rows would move their (σ − 1) by more than 25%, the ladder goes
   to a 2% subsample Stage-2 pass (local) before any session; otherwise the global
   fallback stays and the census is recorded.

### Audit #7 measurements, recorded (patch 0118)

Run on the shipped v0.11.0 tables (Stage 2b sha256 `88bc67f5…`) by patch 0116/0117's
runbook, 2026-10-14/15; readings under the rules fixed in patch 0117.

**Optimizer convergence** (`docs/results/stage2b_convergence_census_v0110.md`). Of
4,982,259 directly estimated rows, 35,825 (0.72%) carry a non-zero optimizer code, in
1,775 of 210,098 fitted cells; `gamma_se_status == "non_converged"` equals the code
count. The codes are 52 on 33,428 rows (93%) and 1 on 2,397 (7%): the restart runs
for every L-BFGS-B fit that did not converge (`result_lb$convergence != 0`), and on
this table the binding cause is a failed L-BFGS-B line search, not the 5,000-iteration
cap. The README since v0.8.3, the fallback census's wording and the card said "reached
the cap"; patch 0118 corrects all three, and `analysis/stage2_fallback_census.R` now
tabulates the codes. The v0.11.0 fallback census implied 1,928 non-converged cells
(1,868 L-BFGS-B points + 60 restarts that did not converge); the census finds 1,775
among published rows, and the 0118 version also counts cells whose non-converged rows
the tail trim flagged. Imputed reference rows: 20,895, 0.42% of tier < 3 rows — the
gates' former figure; Tier 3 26.44%. The 1/γ² stiffness of the log ridge (curvature
spanning orders of magnitude within a cell) is the likely source of the line-search
failures; a log-space parameterisation (θ = ln γ, constant ridge curvature 2λ) is the
structural fix if 0.72% ever matters.

**Clean-set cells the pole rule cannot assess** (A3;
`docs/results/pole_na_se_census_v0110.md`). 413 cells, all constrained boundary optima
(ω cap 270, ω floor 143) whose projected edge SE failed (negative variance 374,
singular curvature 39; 22 `boundary_corner`). Their σ: median 2.36, p10 1.01; 70
below 1.2, 125 below 1.5. With their route's median relative SE the rule would drop
72. They carry 2,855 published rows (0.04%), `sigma_robust` FALSE on all. Recorded;
no rule change on its own.

**The σ-pole rule at known truth** (M1; `docs/results/pole_rule_accuracy.md`;
reproduced on the author's machine to the printed digit). Median tariff error, no rule /
shipped rule / good-level fallback: σ 1.2 0.034 / 0.059 / 0.035; 1.5 0.034 / 0.041 /
0.018; 2 0.038 / 0.030 / 0.009; 3 0.070 / 0.054 / 0.048; 5 0.343 / 0.402 / 0.184;
8 1.916 / 2.284 / 1.067. Rule drops among usable fits: 59.9 / 41.3 / 31.9 / 24.0 /
21.7 / 27.5%. Readings: **R1 triggered** (σ 1.2: +0.025 > 0.02 — the global fallback
makes genuinely low-σ cells worse than their estimate); **R2 triggered** (21.7–27.5%
of usable fits dropped at σ ≥ 3, 53–64% where ω = 3 — the rule acts on large standard
errors, not proximity to 1); **R3: no accuracy case** (mean of the per-σ medians 0.478
with the rule, 0.406 without; also without σ = 8, 0.117 vs 0.104, and without σ ≥ 5,
0.046 vs 0.044); **R4: a good-level fallback dominates in the model** (≥ 0.01 better
at 1.5, 2, 5, 8; never ≥ 0.01 worse). The magnitudes at σ ≥ 5 partly reflect how
weakly ω is identified there (at σ = 8, ω = 0.3, understating σ by 9% moves ω* from
0.30 to 0.05; the floor 1e-4 scales the worst errors). Decision: the rule stays — its
measured benefit is stability, which R3 records as its only benefit — because neither
alternative dominates (no rule is better at σ = 1.2, 5, 8 and worse at 2, 3) and the
good-level fallback fails in the data (below).

**A product-level σ fallback, sized** (M2;
`docs/results/sigma_fallback_hierarchy_census_v0110.md`). Over 113,706 clean cells
the good explains 5.7% of the variance of ln(σ − 1) and region × good 23.3% in
sample; good-level medians run p10 2.01 to p90 3.12 around the global 2.47. Leave one
out, the median error predicting an estimated cell's σ is 0.693 from the global
median, 0.674 from its good's median and 0.699 from the ladder region × good → good →
global: the in-sample region × good share is mostly the fit of small groups (a handful
of cells each) to noise. The ladder would move (σ − 1) by more than 25% on 56% of the
fallback rows (1,551,063 of 2,785,416). **Reading rule: not met** (the ladder's error
is not 20% below the global median's) — **the global fallback stays.** The M1 model's
good-level advantage rests on every cell of a good sharing one σ, which the data do
not show. Consequence, for the README and the paper: on the 41% of rows that take the
fallback, σ carries no cell or product information, so their γ and `opt_tariff` are
conditional on an assumed σ (v0.10.0 showed how far `opt_tariff` moves with it).

**Intervals for the subsample decisions** (`analysis/stage2_reliability.R
--boot-goods`): the half-run manifests are re-scored by patch 0118's runbook into
`docs/results/stage2_reliability_goodsboot_*.md`; read under 0117's rule (an interval
covering 0 records the decision as within the subsample's noise; no default changes
on that alone).

**Hub tags.** 19 releases (v0.3.0–v0.11.0) are tagged on the dataset repository; each
resolves to its card revision (checked with `dataset_info(revision=tag).sha`). The
refs listing reports an annotated tag's own object (v0.11.0: `2dc57000…`), not the
commit, so verify tags by resolution (box template updated).

### Intervals for the subsample decisions, measured; a recent-window estimate (M3), designed (patch 0119)

**The goods bootstrap** (`analysis/stage2_reliability.R --boot-goods 2000`, run by patch
0118's runbook on the existing half-run tables; 2,000 draws over the 25 goods,
differences from each grid's base on the same draws; 95% percentile intervals;
`docs/results/stage2_reliability_goodsboot_*.md`):

| decision | Δ r_within | interval | reading (patch 0117's rule) |
|---|---|---|---|
| σ-pole rule c = 0.5 / 1 / 2 / 2.5 vs v0.9.1 | +0.022 / +0.032 / +0.035 / +0.040 | lower ends +0.003 / +0.009 / +0.011 / +0.015 | the gain is not noise; it rises with c, as the shared-σ smoothing predicts; the +0.03 bar lies inside c = 1's interval (+0.009 to +0.057), so "cleared the bar" was a point-estimate statement |
| v0.10.0 as shipped vs v0.9.1 | +0.036 | +0.014 to +0.062 | real |
| fn-14 `--bw-lag raw` / `--exporter-weight bw_sum` / both | −0.030 / −0.019 / −0.026 | all below 0 | the shipped weighting is well supported |
| λ = 0.03 / 0.3 vs 0.1 | −0.007 / −0.002 | 0.03 below 0; 0.3 covers 0 | λ = 0.1 supported; 0.3 indistinguishable |
| reference rules `periods_stable` / `value` | −0.001 / −0.000 | cover 0 | within noise, as decided |
| export-share denominator `all` | −0.000 | covers 0 | within noise (superseded) |
| export moment on values (v0.11.0) | −0.008 | −0.014 to −0.001 | a small real cost in reproducibility, accepted on correctness (harness Test F); v0.11.0 as shipped vs v0.10.x shows the same −0.008 |
| calendar split 1995–2009 / 2010–2024 | r = 0.099 | 0.081 to 0.115 | the cross-period reproducibility is low and precisely measured |

No default changes. For rules acting through σ the intervals measure goods-sampling
variation only: a real gain in reproducibility is still not evidence of accuracy
(the σ-pole rule's accuracy reading is patch 0118's record).

**A year-window gap (A14).** Patch 0072 made `--minyear` / `--maxyear` apply to the
cached panel inside `prepare_data()`, i.e. for Stage 2; Stage 1 receives the raw
cache directly and honoured `--minyear` (through `run_stage1_liml()`'s `min_year`)
but never `--maxyear`, so a 1995–2009 run estimated σ on data through the cache's
last year. From this patch `year_window()` (`R/utils_general.R`) applies the window
to Stage 1's input too; a no-op for the production window.

**M3, a recent-window estimate: two measurements before any session**, both local,
both read under rules fixed here:

1. **Does γ drift by more than half-panel noise?** (`analysis/window_drift_census.R`,
   seconds.) The v0.11.0 pre-session artifacts hold four 2% subsample Stage-2b runs
   under the shipped configuration with full-panel σ and Stage-2a priors — the hybrid
   design: parity halves (odd / even years, noise only) and period halves (1995–2009
   / 2010–2024, noise plus the true change). With V the robust variance of the
   between-half difference of a quantity, V_parity = 2s² and V_period = D² + 2s²; for
   current use the recent half (error s²) beats the full-panel average (error about
   D²/4 + s²/2) iff D² > 2s², i.e. V_period > 2·V_parity. **Rule**, on the cell's log
   `opt_tariff`: ratio > 2 → a recent-window estimate is better for current use;
   < 1.5 → the full-panel average is as good and M3 stays parked; between → decided
   with step 2. Cell mean log γ and row log γ are reported beside it, with coverage
   and the exporters whose γ moved most.
2. **Is σ stable across periods?** (`analysis/sigma_window_census.R` on two local
   Stage-1 runs of the 2% subsample, 1995–2009 and 2010–2024, `--stage 1
   --product-sample 0.02` with the year window.) On cells clean in both windows
   (independent data), z = (σ_late − σ_early)/√(se_early² + se_late²). **Rule**: the
   share with |z| > 1.96 at standard errors inflated 1.5× (the bootstrap's same-branch
   dispersion ran 0.9–1.7× the analytic SE) ≤ 10% → σ is stable and the hybrid (σ
   from the full panel, γ from the window) is the M3 design; > 25% → σ drifts and a
   full window re-estimation is the coherent design, at the clean-set yield the
   census reports; between → decided with step 1.

**What follows:** step 1 "recent window better" with σ stable → a hybrid session
(Stage 1 loaded; Stage 2a + three 2b passes on 2010–2024; about 2 h on the box,
~$9–10), published as a separate artifact beside the full-panel release; with σ
drifting → a full window re-estimation (Stage 1 + 2a + 2b, about 2¼ h, ~$10) whose
fallback share step 2 sizes; step 1 "full panel as good" → no session, whatever σ
does.

### M3 sized: the full panel stays; cell-level σ is weakly reproducible across periods (patch 0120)

Run by patch 0119's runbook on 2026-10-14, locally (the two Stage-1 window runs of the
2% subsample took 6 min each at `--ncores 1`); readings under the rules fixed in
patch 0119.

**Step 1 — does γ drift by more than half-panel noise?**
(`docs/results/window_drift_census_v0110.md`; the v0.11.0 pre-session half-runs, with
full-panel σ and Stage-2a priors.) Robust SD of the between-half difference, parity /
period: cell log `opt_tariff` 0.416 / 0.496 (variance ratio 1.42), cell mean log γ
0.188 / 0.214 (1.29), row log γ 0.303 / 0.322 (1.13). **Reading: below 1.5 on every
quantity — the full-panel average is as good for current use.** On cell log
`opt_tariff` the drift variance is 0.073 against a half-panel noise variance of 0.087,
so the full-panel average's error variance for 2010–2024 conditions (about D²/4 + s²/2 =
0.062) is about 29% below a 2010–2024 estimate's (s² = 0.087). The recent half has more
directly estimated rows (97,430 against 73,148) and less Tier 3 (25.8% against 29.3%).
Among the ten exporters with the most directly estimated rows in both periods
(Germany, China, the United States, France, Italy, the UK, the Netherlands, Belgium,
Spain, India) the median change in log γ lies within ±0.02, except China (+0.06, with
the widest upper quartile, +0.73): no systematic shift in supply elasticities.

**Step 2 — is σ stable across periods?** (`docs/results/sigma_window_census_v0110.md`.)
Clean-set yields 40.3% (1995–2009), 43.2% (2010–2024), 44.8% (full panel); 866 of the
2,562 full-panel clean cells lack a clean 2010–2024 σ. On the 1,282 cells clean in both
windows (independent data) |z| > 1.96 on 29.9% at the published SEs and 16.7% at 1.5×
— **reading: between** (≤ 10% stable, > 25% drifting). The rank correlation of ln(σ − 1)
between the windows is 0.05; the median change is 0.97 in ln(σ − 1) (σ − 1 differs by a
factor of 2.6 at the median), more than a factor of 2 in 63% of cells, with no shift in
level (median signed change 0.001). Full panel against 2010–2024 (dependent data): ρ
0.55, 8.1%.

**Decision.** Under patch 0119's rule step 1 alone decides: **no recent-window estimate;
M3 is closed**, the full-panel release remaining the description of current conditions.
The two censuses stay for a BACI vintage with more recent years.

**What step 2 adds beyond M3.** Read with M2 (the good explains 5.7% of the cross-cell
variance of ln(σ − 1), and a good-level fallback predicts held-out estimates no better
than the global median), the window comparison says that how σ varies across importers
within a product is barely pinned down: two 15-year panels rank the same cells almost
independently, and their standard errors are as wide as their disagreement. If σ does
not move between the periods, the half-panel reliability of cell-level σ is about 0.05,
and about 0.10 on the full panel by Spearman–Brown; if it moves, the reliability is
higher but the full-panel σ averages over a moving target. Either way the cross-cell
variation of the shipped σ is mostly noise around a level the data do identify (the
clean-set median is 2.48 on the full panel and 2.54 on 2010–2024). The README's σ
bullet now says so. The natural response — shrinking each cell's ln(σ − 1) toward the
global level by its standard error (empirical Bayes), of which the pole rule is a hard
cutoff — would change every row's σ, so it needs its own measurement (the two window
tables allow an out-of-sample check: predict 2010–2024 σ from 1995–2009 σ raw, shrunk
and at the global median) and a session; not queued.

## The σ update (patch 0152, `--stage2-sigma-update`; the default since patch 0155)

Stage 1 estimates σ under homogeneous supply (γ_j = γ_k); Stage 2b relaxes that restriction conditional on the restricted σ. At known truth the Stage-1 σ is biased upward in proportion to the within-cell γ heterogeneity (median ln((σ̂−1)/(σ−1)) −0.02 at within_sd 0, +0.12 at 0.7, +0.15 at 1.2), and re-solving σ per cell from the Eq. (10) block of the Stage-2 objective at the Stage-2b γ̂ removes a third of the error but little of the bias (median ln((σ̂−1)/(σ−1)) +0.097 → +0.085 at within_sd 0.7; the same profile at the true γ reads +0.024, so most of what remains is the ridge-shrunk γ̂, not the moment — and neither loosening the ridge for the profile nor iterating the update moves it, §14 of the note), while the Eq. (11) block does not identify σ even with every parameter at the truth — `docs/results/known_truth_eq11.md`, sections 1–2 and 7 (arm S: σ median |log error| 0.188 → 0.133 in all nine worlds, tariff and γ readings unchanged within ±0.01).

`--stage2-sigma-update import` runs, after the γ_V passes: a profile of the import-block objective over σ for every cell with import rows (fallback cells included; 240-point log grid from 1.02 to `--stage1-sigma-cap`, then `optimize()` in the bracket; λ = 0, which does not move the argmin), at the final pass's γ̂ (`R/sigma_update.R`, through `estimate_importer_product_fixed_sigma(return_moments = TRUE)`); then Stage 2b once more with `sigma_lookup` and `sigma_V_lookup` rebuilt from the updated cells. A profile minimum at the floor or at the cap is a failed update: the cell keeps its σ and its label. Cells without import rows (every exporter Tier 3) never enter, so the fallback mechanism, value and labels are untouched for them. Updated rows carry `sigma_source = "updated_import"`, the Stage-1 label in `sigma_source_stage1`, `sigma_se` NA, `sigma_robust` FALSE and `gamma_se_total` NA (the profile has no Stage-1-style SE). `--stage2-sigma-update-passes N` repeats the profile at the previous pass's γ̂ (one more Stage-2b run per pass). `--stage2-sigma-update-scope 2b` is the measured version (the Stage-2a priors stay on the Stage-1 ω); `2a2b` — regional σ, Stage 2a and the priors re-run on the updated σ, the consistent block-coordinate step — is reserved and unmeasured.

Records: `_fixed_sigma_pass<K>.rds` (the γ_V final table, K = `--stage2-gamma-v-passes`), `_sigma_update_pass<u>.csv` (per cell: σ before, σ after, status, J, n_tier1), `_sigma_update_passes.csv` (per pass), the fallback/trim CSVs rotated as passes K+u. Not measured on the 2% subsample yet; the pre-registered reading for adoption is σ split-half reliability with no loss on the within-cell γ.

### The shrunk σ (patch 0154, `--stage2-sigma-shrink B`; the default, B = 0.146, since patch 0155)

Measured first (`docs/results/known_truth_eq11.md` sections 8–9, `docs/results/sigma_update_window_census.md`): on two independent 15-year windows of the 2% subsample, the published Stage-1 σ has no cross-period reproducibility (median |Δ ln(σ−1)| 0.965, r 0.04 on 1,189 cells), the updated σ halves that error (0.481, r 0.11) but still predicts the other window worse than the window's global level (0.378), and the updated σ shrunk toward the level by its own reliability ratio beats the level out of sample (0.365 vs 0.376; bootstrap CI on the gain [0.004, 0.016], positive under all fold seeds). `--stage2-sigma-shrink B` (with `--stage2-sigma-update import`) applies that: B is the half-window reliability from the census, b_full = 2B/(1+B) by Spearman–Brown (0.255 for B = 0.146), and the published σ on updated cells is 1 + exp(L + b_full (ln(σ_update − 1) − L)) with L the median of ln(σ_update − 1) over the updated cells of the full panel, set in the lookups before the final Stage-2b run so the γ's condition on the published σ; cells with no updated σ take the level, which is also the fallback and the σ_V default. `sigma_update` (unshrunk) and `sigma_stage1` stay beside `sigma`; `sigma_source` reads `updated_import_shrunk` / `updated_level`; the update's NA/FALSE SE fields apply. At known truth on a world where the cell signal is strong (reliability 0.74) the Spearman–Brown factor over-shrinks slightly (0.61) and the shrunk σ trails the unshrunk one by 0.017 in median |log error|; the factor is the data's own reliability, measured per release by the two window runs, which therefore become part of any release that touches σ. Measured as it will ship on the 2% full panel (`docs/results/ship_config_census.md`, `docs/results/stage2_reliability_ship.md`: within-cell γ reliability 0.357 → 0.380, bootstrap interval on the gain [0.007, 0.040]) and shipped as the default in patch 0155; the profile runs in parallel over goods; the two 2% window runs that set B are part of every release that touches σ.

#### The `2a2b` scope (patch 0161, `--stage2-sigma-update-scope 2a2b`; the default since patch 0167, `2b` before)

Between the profile and the final Stage-2b pass, Stage 2a is re-estimated at the region medians of the updated σ and the good-level priors and regional γ_V medians are rebuilt from it, so the priors Stage 2b shrinks toward condition on the σ it conditions on; the Stage-1-σ Stage 2a keeps its table, its records rotate to `_pass<u>`, and the re-run is saved as `_regional_hs4_fixed_sigma_sigmaupd<u>.rds`. At known truth (arm Q, `docs/results/known_truth_eq11.md` §13) it equals the `2b` scope wherever σ has no importer-level structure and is materially better where it has; on BACI's 2% subsample it is inert (priors 0.609 → 0.610, Δr_within −0.0006), so it ships with the next re-estimation rather than on its own.

#### v0.13.0: the configuration as it ships, read on the full data (patches 0165–0168)

The measurements of 2026-11-11 on the 2% subsample (`docs/results/sigma_update_sensitivity_census.md`, `docs/results/sigma_update_window_census.md`; rules fixed before the numbers) set the defaults of patch 0167, and the v0.13.0 run applied them to the full panel, resumed from the v0.12.0 run's γ_V-final table (`--stage2b-resume-from`, which checks the table against the run's panel and Stage-1 σ): the profile in closed form (`R/sigma_update.R`, `.sigma_profile_closed()`: at fixed γ the import residual is a − θb with θ = 1/(σ − 1), so θ̂ = Σwab / Σwb², a minimum beyond the floor or the cap a failed update, and the grid search the fallback where the objective is not of that form — 2.5 minutes for 211,313 cells against the grid's 20.6); the update pass's exporter γ_V lookup rebuilt from the γ_V-final table; the 2a2b scope above (the Stage-2a re-run at the region medians of the updated σ is the published Stage-2a table since v0.13.0; median prior γ 0.753 → 0.770); the level for the 1,545 unprofiled cells that had a Stage-1 σ; no σ tail in the trim once σ is the shrunk update; and γ_V refreshes after the update pass (`--stage2-gamma-v-refresh N`, each a Stage-2b pass with the exporter γ_V lookup rebuilt from the table before it). The full-data diagnostics (`docs/results/sigma_update_sensitivity_census_v0130.md`): the first refresh moved 17.9% of directly estimated rows by more than 1% in γ and the `opt_tariff` of 40.3% of cells, the second 5.8% and 13.7% — by the rule fixed in patch 0167 (one refresh ships only if the second moves fewer than 1% of rows and of cells by more than 1%) two ship, and patch 0168 makes two the default. Each refresh moved about a third as much as the one before (p99 of |Δ ln γ| 0.288 → 0.088); `gamma_v_resid` is the second refresh's step. The update's threshold curve on the full panel, γ held at its final values, matches the subsample's: median updated σ 3.250 / 2.735 / 2.479 / 2.289 at |Δ ln p| < 1.5 / 2 / 3 / untrimmed (3.215 / 2.748 / 2.499 / 2.286 on the subsample), the level ln(σ − 1) 0.419 apart between 1.5 and 3 and a Spearman correlation of 0.58 across the 184,712 cells at both (0.39 and 0.59 on the subsample). Release gate: `docs/results/gate_v0130.md`.

#### The γ_V refreshes to a stated tolerance (patch 0169; for v0.14.0)

Two refreshes leave the published γ short of its γ_V fixed point (the second still moved 5.8% of rows by more than 1%), so since patch 0169 the refreshes run until one moves fewer than 1% of the directly estimated, converged, published rows by more than 1% in γ and the `opt_tariff` of fewer than 1% of cells by more than 1% (`--stage2-gamma-v-refresh-until 0.01`), at most eight (`--stage2-gamma-v-refresh 8`; `--stage2-gamma-v-refresh-until 0` restores a fixed number, so `--stage2-gamma-v-refresh 2 --stage2-gamma-v-refresh-until 0` is the v0.13.0 configuration). The rule was fixed before the run (`docs/next_session_queue.md`); at the cap the last refresh's table ships and the record says the rule was not met. The refresh log `_gamma_v_refresh.csv` gains the rule each step ran under (`until`, `cap`) and whether the step meets it (`rule_met`), and it is written after every refresh. `--stage2b-refresh-from DIR` continues an earlier run's refreshes instead of re-running them: with `--stage2b-resume-from` the γ_V-final table that run started from, the runner rebuilds the update pass's state (the σ profile, the shrinkage, the Stage-2a re-run), stops unless each matches the earlier run's record (`_sigma_update_pass1.csv`, `_regional_hs4_fixed_sigma_sigmaupd1.rds`, `_sigma_update_passes.csv`), unless its Stage-1 and Stage-2a tables are the same files, and unless every row of the earlier run's update-pass table and of its table after the last finished refresh carries the σ this run's lookups give its cell and that refresh's logged step is the step between its tables; then it takes those tables over and refreshes from there under this run's rule. On the synthetic world a continued run reproduces the uninterrupted one exactly, from a finished run or from one stopped during a refresh (`tests/testthat/test-refresh-rule-0169.R`). A refresh of the full panel is about 35 minutes on the box; continuing the v0.13.0 run saves its update pass and two refreshes (about 1 h 45).

#### Damping the refreshes (patch 0170)

On the 2% runs of patch 0169 the refreshes did not meet the stop rule within eight in three of four runs, and the reason was visible row by row: from the third refresh on, most rows that moved by more than 1% in two consecutive refreshes reversed direction each time (68–98% by run), so the refreshes oscillate around the fixed point and the oscillation dies out slowly. In the linear picture a refresh maps an error e in ln γ to about λe, and for these rows λ is negative: their move over two refreshes was 0.2–0.9 of their move over one (a pure two-cycle gives 0, a drift 2), which puts λ between about −0.85 and −0.5 by run; `docs/results/refresh_damp_census.md` records both measures per refresh. Damping (relaxation) is the standard cure for such an iteration: from refresh S on (`--stage2-gamma-v-refresh-damp-from`, default 3), the exporter γ_V lookup a refresh runs with is, row by row and in logs, Z_r = (1 − A)·Z_{r−1} + A·L(x_{r−1}), where L(x_{r−1}) is the lookup the undamped rule builds from the table before the refresh and A = `--stage2-gamma-v-refresh-damp` (1 = undamped, the default in patch 0170). A fixed point of the undamped refreshes is a fixed point of the damped ones; only the path changes. The oscillating error then scales by (1 − A) + Aλ per refresh — between about 0.08 and 0.25 at A = 0.5 for λ between −0.85 and −0.5, against 0.5–0.85 undamped — while a non-oscillating error with 0 < λ < 1 is slowed (to 1 − A(1 − λ)); the 2% runs showed the oscillating kind. The lookup keeps the rows of L(x_{r−1}) (the undamped rule's population); a row new to it takes its undamped value. The refresh log gains `damp` (the weight the refresh ran with) and `lookup_ln_mean` (the mean ln γ of its lookup, which a continuation checks a rebuilt lookup against); `--stage2b-refresh-from` replays a damped history from the tables before refreshes S − 1 to K and refuses an earlier run damped differently from this run's flags. Refreshes 1 and 2 stay undamped by default, so a damped run can continue v0.13.0's two refreshes. Whether 0.5 from refresh 3 is adopted for v0.14.0 is decided by the rule fixed in `docs/next_session_queue.md` (c) before its numbers, on the four 2% runs continued from their own refresh 2 (`analysis/refresh_damp_census.R`, record `docs/results/refresh_damp_census.md`).

#### The refreshes on the full data (v0.14.0; patch 0171)

The v0.14.0 box session continued the v0.13.0 run from its second refresh under the stop rule (at most eight). Refreshes 3–8 moved 3.1, 2.2, 1.8, 1.6, 1.6 and 1.5% of the directly estimated rows by more than 1% and the `opt_tariff` of 7.4, 5.5, 4.5, 4.1, 3.8 and 3.8% of cells: the step stopped shrinking around the sixth refresh, well above the rule's 1%, so the eighth's table ships with the rule not met. Damping, which would have shortened an oscillation's path to the fixed point, was not adopted (the rehearsal above). `analysis/refresh_settling_census.R` reads the tables before refreshes 5–8 and the final table and asks what the rows still moving do (`docs/results/refresh_settling_census_v0140.md`). Of the 70,075 rows the eighth refresh moved by more than 1%, 91% are Tier 1, spread over 1,138 of the 1,240 goods; the median move was 2.8% and a tenth moved by about 25% or more. Of the rows that moved by more than 1% in both of the last two refreshes, 87% reversed direction, so this is not a slow drift. But only 34% of the eighth's movers were back within 1% of their value two refreshes earlier, and over 40% of each refresh's movers had not moved in the refresh before, so it is not a two-value cycle either: a changing set of rows jumps back and forth without converging. For these rows the published γ is where the eighth refresh left it, not a γ_V fixed point; `gamma_v_resid` (the last refresh's step) above 0.01 marks them, and the README and the record (§12) say so. Why the jumps happen — for example a row's estimation switching between nearby solutions as its exporter γ_V lookup moves — is not established; it is the queue's open item, measured in the next section (patch 0172).

#### What keeps the tail moving, and the sticky lookup (patch 0172)

A Tier-1 row's Eq. (11) export moment, and the cell's reference exporter's, takes γ_V from the lookup built from the table before the refresh: the γ of the same exporter and good at the exporter's largest destination other than the row's importer, where that row is directly estimated, converged and inside the 0.5%-per-tail γ trim (`refresh_gv_lookup()`), and the Stage-2a regional median for that destination and good where it is not. So between two refreshes an input changes either smoothly — the reference row stayed in the lookup and its γ moved — or by a switch: the reference row entered or left the lookup and the input jumped between its γ and the regional median. `analysis/refresh_tail_census.R` rebuilds the lookups the last two refreshes ran with, checks them against the refresh log (rows and mean ln γ; the damping replayed) and sorts the rows the last refresh moved by more than 1% by what changed among their cell's inputs (`docs/results/refresh_tail_census.md`). On the v0.14.0 run, about 17,100 lookup rows switched between the seventh and eighth refreshes — 92% because their cell converged in one refresh and not the other, the rest across the γ trim — and about half switched straight back; the next refresh would have seen about 16,100. The optimizer-fallback records show the same churn: of about 1,530 cells that fell back to Nelder–Mead in refresh 7 or 8, 1,356 did so in only one. A row whose own input switched moved by more than 1% in 46% of cases, against 0.2% for rows whose cell's inputs all moved by less than 0.1%; cells reached by a switch hold 40% of the eighth refresh's movers, and cells whose inputs moved smoothly by more than 1% hold 48%. For the typical row the refresh map contracts strongly (a row moves about 4% as much as its input), and the movers on the smooth side are the weakly identified rows (Tier-1 relative SE 0.81 against 0.21). The switches do not die out with more refreshes, which is consistent with the steps' levelling off near 1.5%. Damping cannot remove them: a row entering or leaving the lookup is not averaged. Measured as the distance from a fixed point — the lookup a refresh ran with against the lookup its own table gives, which is zero at a fixed point whether or not the iteration is damped — the damped endpoints of patch 0170 were no closer than the undamped refresh-8 tables (0.83–0.97% of lookup values off by more than 1%, against 0.41–0.85%): damping met the stop rule by halving each step.

The sticky lookup (`--stage2-gamma-v-refresh-sticky`, from refresh `--stage2-gamma-v-refresh-sticky-from`, default 3; the default since patch 0173, `--stage2-gamma-v-refresh-no-sticky` restores the rule through v0.14.0) removes the switches: a row of the previous refresh's lookup that the table before the refresh no longer gives keeps the value it had (`refresh_sticky_lookup()`), so the lookup holds only values taken while the row was converged and inside the trim, and a row new to the lookup enters as before. With damping as well, damping applies to the rows in both lookups first. The refresh log gains `sticky` and `carried_rows` (the rows the lookup kept), its `usable_rows` and `lookup_ln_mean` count them, and `--stage2b-refresh-from` replays a sticky history from its tables (`refresh_replay_lookup()`, shared with damping) and refuses an earlier run whose lookup rule differs from this run's flags. Refreshes 1 and 2 stay as they ran by default, so a sticky run can continue an earlier run's records through refresh 2. Whether it is adopted is decided by the rule fixed in `docs/next_session_queue.md` (d) before its numbers, on the four 2% runs continued from their own refresh 2 (`analysis/refresh_sticky_census.R`, record `docs/results/refresh_sticky_census.md`). It read ADOPT (patch 0173): the sticky continuations met the stop rule in three of the four runs (at the fourth, fifth and sixth refresh; the fourth run's cells stayed at 1.03% through the eighth), against one of four under the current rule; no product median moved by more than 1% against the current rule's final table; the switches fell to a handful of rows entering the lookup for the first time, and what still moves is smooth (0.32-0.49% of rows at the last refresh, `docs/results/refresh_tail_census_sticky.md`). The full data has more cells moving than any 2% run (3.8% at v0.14.0's eighth refresh), so whether it meets the rule there is for its next run to show.

On the full data (v0.15.0, patch 0174) it did not meet the rule either, but it halved the tail: continuing v0.13.0's records from refresh 2 with the sticky lookup, refreshes 3–8 moved 2.9, 1.9, 1.3, 1.1, 0.9 and 0.8% of directly estimated rows and 6.9, 4.4, 2.8, 2.2, 1.7 and 1.5% of cells by more than 1% (v0.14.0: 3.1 … 1.5% and 7.4 … 3.8%), the rows falling under 1% from the seventh refresh and the cells not; the lookups kept 9,081–12,124 rows per refresh. The switches are gone on the full data too — 81 lookup rows switched at the last refresh against 17,102, and 0.2% of the eighth refresh's movers sit in switch-hit cells against 39.9% (`docs/results/refresh_tail_census_v0150.md`, SMOOTH) — so what still moves is the smooth part, and it keeps reversing: of the 37,470 rows the eighth refresh moved by more than 1%, 87% of those that moved in both of the last two refreshes reversed direction and 46% were back within 1% of their value two refreshes earlier (`docs/results/refresh_settling_census_v0150.md`, UNSETTLED). By the rule set out before the run (`docs/next_session_queue.md`), refresh 8's table ships, and the README and the record say the rule was not met.

## Noise in unit values (patch 0175; `--stage2-moment-window 3`, the default since v0.16.0, and `--stage1-moment-window`, off)

**The problem.** Every moment of Eqs. (10) and (11), and of Stage 1's regression, is an average of products of two annual changes. A unit value is a value over a quantity, so an error in one year's quantity, e_t in logs, is in that year's unit value, and e_t − e_{t−1} in its annual change. In the square of a price change that error does not average out: it adds 2 Var(e), which the model reads as price variation that trade did not respond to, and σ − 1 comes out too low. Error with the same variance for every exporter of a cell is absorbed by the constant that Stage 1 and the γ step carry; the σ update has no constant (with one it overshoots: +0.17 to +0.26 in ln(σ − 1) on one known-truth world, with or without noise).

**A product without it.** The three-year change around the same year, y_{t+1} − y_{t−2}, holds e_{t+1} − e_{t−2} and shares no term with e_t − e_{t−1}. An annual change times a three-year change therefore has no error term in expectation if the error lasts one year; an error with persistence ρ leaves a share ρ of its effect. The rest of the estimator is unchanged: supply and demand residuals are linear in the differenced series and uncorrelated at every lead and lag, so the residuals of an annual and of a three-year change satisfy the same moment condition with the same coefficients. The products are symmetrised, (aB + Ab)/2 with capitals for the three-year changes, because Stage 1's cross term and Eq. (11)'s columns merge the two orders of a cross product into one coefficient. For a variance this is the first-order correction of realised variance for independent noise (Zhou 1996, *Journal of Business & Economic Statistics* 14; Hansen and Lunde 2006, *JBES* 24). `tests/testthat/test-moment-window-0175.R` checks the algebra: in a panel whose demand residuals are zero, both equations hold exactly for every γ under either product. The reference exporter, the weights and the tiers are the shipped ones.

**What it costs.** A year needs four consecutive years of the exporter and of its reference, and neighbouring products overlap: without noise the long-run variance of a moment's error is three times the annual product's. With error in the data the comparison turns, because the annual product's own sampling error grows with the error's fourth moment: at BACI's first autocorrelation the two are about equal for a normal error of one size, and the annual × three-year product's is the smaller for an error that is large in some years (next paragraphs). An exporter with fewer than three such years is imputed, as one with too few years is; it does not leave the table. On BACI's 2% subsample 72.1% of the directly estimated rows, with 99.2% of their trade, keep three (`docs/results/moment_window_census.md`). For the others the known-truth worlds say the loss is small, because their own estimates were poor: where the smallest third of every cell's exporters trade in spells of two or three years (patch 0176, `--gap-share 0.33`; `docs/results/known_truth_uv_noise_gaps.md`), imputing those rows raises the median error of their ln γ from 0.65 to 0.67 and gives up a within-cell correlation with the truth of 0.17, while on the rows that keep their estimate the error falls from 0.70 to 0.61.

**BACI's error lasts one year.** `analysis/moment_window_census.R` reads three traces of it, net of importer-good-year means. On a public extract of BACI (`richmondkorsah/africa-trade-baci` on Hugging Face, its years recovered from the order of its rows: every exporter to 55 African importers, a fifth of the HS4 goods (259), 1995–2024, 2.04 million annual changes with |Δ ln p| < 2; read 2026-12-23, after the census's rule was written) the autocorrelations of unit-value changes are −0.293, −0.012 and −0.004 at lags 1 to 3: what one-off error on top of lasting price changes leaves, and if all of it is error, 59% of the variance of an annual change. A temporary price change would reverse too, but it moves trade: the changes in value the year before and the year after would both have a slope of about +0.49 on it at the published σ, and they have −0.085 and −0.096. Flows above $1 million a year look the same (−0.327, −0.028, 0.000; −0.110, −0.113). The slopes can reject the error explanation but not prove it, since temporary supply and demand shocks could offset each other. The same census on the 2% subsample, with every importer (25 goods, 1.74 million changes; `docs/results/moment_window_census.md`), is the reading that counts, and it is the same: −0.300, −0.025 and −0.009, value slopes of −0.076 and −0.079 against +0.50 for prices, and first autocorrelations of −0.283, −0.301 and −0.304 for the smallest, middle and largest third of the pairs by value. At the published γ the median σ is 2.76 with annual products and 4.59 with annual × three-year products.

**It is large in some years and small in the others** (patch 0176). A normal error of one size would leave the picture nearly the same at unit-value trims of 2, 3 and none. On the public extract (the same goods, 2.59 million annual changes net of importer-good-year means, read 2026-12-23) it changes with it:

| trim, absolute Δ ln p below | changes kept | variance | first autocorrelation | variance + 2 × first autocovariance | mean annual × three-year product |
|---|---|---|---|---|---|
| 1 | 68% | 0.171 | −0.202 | 0.109 | 0.071 |
| 1.5 | 80% | 0.338 | −0.250 | 0.185 | 0.117 |
| 2 (shipped) | 87% | 0.528 | −0.289 | 0.251 | 0.152 |
| 3 | 94% | 0.903 | −0.346 | 0.336 | 0.188 |
| none (Stage 1) | 100% | 1.756 | −0.445 | 0.350 | 0.155 |

A mixture, in which a third of the pair-years carry an error 14 times the size of the others', reproduces the first three columns, and it predicts the last one, to which it was not fitted: 0.086, 0.126, 0.155, 0.193 and 0.181. Three things follow. (1) Where nothing is trimmed, as in Stage 1, about nine tenths of the variance of annual changes is error. (2) An error that stands alone cancels in its own pair, e_t in year t against −e_t in year t + 1. With the error of `known_truth_product_ranking.R` (15% of the years at 8 times the size), a true variance of 0.10 and the shipped trim, a pair's mean annual × three-year product over 29 years is 0.105 with a standard deviation of 0.083, its mean annual product 0.28 with one of 0.122: closer to the truth, though noisier relative to its own mean. (3) Under a trim the first autocovariance no longer measures the error: in the mixture the variance of lasting changes at the shipped trim is 0.140, which the products recover (0.155) and the variance plus twice the autocovariance does not (0.239). Taking the error out of annual products by one share per product, −2 r₁, which would cost no row, was built and dropped for this reason: on BACI it would leave a good part of the error in. The extract covers importers in Africa only (`analysis/moment_window_census.R --by-trim` writes this table for any sample of BACI); on the 2% subsample, with every importer, σ falls as the trim is loosened, which is what this error does to it (`docs/results/sigma_update_sensitivity_census.md`).

**Known truth: the products pass.** `validation/known_truth_uv_noise.R` adds one-off error to the synthetic worlds and runs the pipeline with and without `--stage2-moment-window 3`, on the same Stage-1 table. Its rule was written, with one seed seen, before the two seeds it is read on were run. The s.d. of the error is 0.1 or 0.2 of the shock scale, which gives unit-value changes a first autocorrelation of −0.25 to −0.27 or −0.34 to −0.41; BACI's −0.29 lies between the two, nearer the first. Biases in logs against the truth, median absolute error in parentheses, medians over the two seeds (`docs/results/known_truth_uv_noise.md`):

| shock scale | noise | σ − 1, shipped | σ − 1, flag | `opt_tariff`, shipped | `opt_tariff`, flag |
|---|---|---|---|---|---|
| 1 | 0 | +0.12 (0.18) | +0.14 (0.19) | +0.41 (0.47) | +0.41 (0.46) |
| 1 | 0.1 | −0.28 (0.30) | +0.18 (0.23) | +0.81 (0.85) | +0.81 (0.84) |
| 1 | 0.2 | −0.83 (0.83) | +0.12 (0.23) | +1.34 (1.41) | +0.98 (1.22) |
| 3 | 0 | +0.12 (0.18) | +0.11 (0.18) | +0.47 (0.49) | +0.34 (0.42) |
| 3 | 0.1 | −0.29 (0.31) | +0.10 (0.20) | +0.72 (0.74) | +0.37 (0.54) |
| 3 | 0.2 | −0.81 (0.81) | −0.06 (0.22) | +1.12 (1.17) | +0.40 (0.85) |

With error in the data the shipped median σ − 1 comes out 22–57% too low, and the flag's between 11% too low and 23% too high. In all eight noisy worlds both σ and `opt_tariff` are nearer the truth under the flag, `opt_tariff` by 0.18 on average (0.01–0.46), more in the volatile worlds, where the data rather than the prior set γ. Without error nothing is lost. What the flag does not repair: `opt_tariff` stays above the truth in every world (by 0.25 to 1.18, against 0.28 to 1.35 as shipped), and the ranking of γ within a cell stays weak (r 0.07–0.14).

**Products: the flag repairs the level, not the ranking.** Error in the quantities also blurs the ranking of products, which the product table reports. With a normal error of one size, 12 goods and 15 importers, the between-good correlation with the truth falls from 0.94 to 0.53–0.59 for the median γ and from 0.93 to 0.63–0.69 for `opt_tariff`, and no better under the flag (`docs/results/known_truth_uv_noise_good_importer.md`). `validation/known_truth_product_ranking.R` (patch 0176) repeats this with error of BACI's kind, 36 goods and 45 importers; the size of the error is set so that, with γ at the truth, σ moves over the unit-value trims and between the two kinds of product about as it does on BACI. Means over three seeds (without error, one; levels are median log ratios to the truth, errors median absolute ones; `docs/results/known_truth_product_ranking.md`):

| | r of the Stage-1 prior | r of γ | r of `opt_tariff` | level of γ | level of `opt_tariff` | error of σ − 1 | error of cells' `opt_tariff` |
|---|---|---|---|---|---|---|---|
| no error, as published | 0.95 | 0.95 | 0.94 | +0.02 | +0.22 | 0.22 | 0.35 |
| error, as published | 0.37 | 0.55 | 0.71 | +0.25 | +0.48 | 0.64 | 0.61 |
| error, flag in Stage 2 | 0.37 | 0.42 | 0.58 | +0.09 | +0.18 | 0.22 | 0.56 |
| error, flag in both stages | 0.54 | 0.57 | 0.68 | +0.00 | +0.14 | 0.23 | 0.50 |

The levels are repaired in every world, by the flag in Stage 2 alone and in both stages: the error of σ − 1 falls to about a third, and products' `opt_tariff` from 1.6 times the truth to 1.2, where the same medians are without any error (1.2). A single cell's `opt_tariff` comes closer to the truth too, by 12, 6 and 3% over the seeds with the flag in Stage 2 alone and by 30, 23 and 0% with it in both stages.

The ranking is not repaired. By the rule in the script's header, read on the two seeds that had not been run when it was fixed, the flag in Stage 2 alone hurts it (change in r: γ −0.16 [−0.21, −0.11], `opt_tariff` −0.14 [−0.19, −0.09]; the first seed agrees), and in both stages it makes no clear difference (γ −0.03 [−0.25, +0.17], `opt_tariff` −0.10 [−0.26, +0.06]). On the first seed both stages had looked like a gain (+0.13 and +0.09); the other two did not bear it out.

Two things pull against each other. Stage 1's prior is the number a product's γ are shrunk toward, with a ridge weight above 0.9 at the median row, and Stage 1 squares annual changes without a trim, so a few large errors decide many of its cells: the prior's correlation with the truth is 0.95 without error and 0.37 with it, and the flag in Stage 1 raises it to 0.54 on average (0.65, 0.60 and 0.38 over the seeds, against 0.43, 0.21 and 0.47). But Stage 2's annual products rank products well for what they are. The error's share of the variance differs little between products (on the public extract the log of what it leaves has a standard deviation of 0.17 across them, the published ln γ one of 0.48), so it raises them about alike: a wrong level, a good order. Annual × three-year products have the level right and are noisier relative to it (the standard deviation of a pair's mean is about 0.8 of the mean, against 0.4), and the higher σ they give lets the ridge pull harder at the same λ (median ridge weight 0.96 against 0.91; without error 0.97; "The ridge at a repaired σ", below). A prototype that keeps annual products in Stage 2 under the flag in Stage 1, as they are or scaled by each product's lasting share, ranks products no better than the flag in both stages (same three worlds, Stage 2a only: mean r 0.56, 0.57 and 0.56); it is not in the repo. The product-level reading of `validation/known_truth_stage2.R` ("recovered", at correlations near 0.9) is a reading for data without error.

These worlds are much smaller than BACI, and the correlations are not BACI's. How noisy the prior is can be read without the truth: its values from two random halves of the importers are two independent estimates, and the root of the whole prior's reliability is its correlation with its noise-free value. In these worlds that root averages 0.40 as published and 0.49 with the flag in Stage 1, against correlations with the truth of 0.37 and 0.54; world by world, with 36 products, it is a rough guide. On BACI the published Stage 1 of v0.15.0 gives 0.59 between the halves over 1,213 products (61 cells per product supply the prior, against about 10 here), so a reliability of 0.74 and a root of 0.86: about a quarter of the published prior's variance across products is noise. `analysis/stage1_prior_census.R` asks whether the flag lowers it there.

**BACI re-estimated with the flag in Stage 2** (2026-12-23; the 2% subsample, 25 goods, the published Stage 1, two γ_V refreshes; `docs/results/ship_config_census_0175.md`). Against the published table, with the same comparison (`analysis/ship_config_census.R`) on the three known-truth worlds with error of BACI's kind beside it:

| published → flag in Stage 2 | BACI | known-truth worlds |
|---|---|---|
| median σ | 2.68 → 4.01 | 1.90–2.00 → 2.85–2.86 (truth 2.77–2.82) |
| ln(σ − 1), median change of a cell | +0.59 | +0.62 to +0.72 |
| rows that take the level σ (`updated_level`) | 1.6% → 13.0% | 1.7–5.6% → 12.7–19.9% |
| γ, median change of a row in absolute value | 0.03 | 0.23–0.25 |
| a product's median γ, median change | −1% | −12 to −16% |
| a product's median `opt_tariff`, median change | −8% | −24 to −26% |
| products' ranks against the published ones (Spearman), γ and `opt_tariff` | 0.99 and 0.93 | 0.94–0.99 and 0.94–0.97 |
| imputed rows | 25.5% → 45.6% | (no gaps in these worlds) |

Ranks this close to the published ones are no evidence that the ranking is as good. In the known-truth worlds they are as close, and the products' r with the truth falls by 0.07 to 0.21 all the same.

σ answers as it does in the worlds where the published σ − 1 is 43–50% too low and the flag brings it within 5%. The README's reading of the published level, 5–9% too high, came from worlds without error and does not carry over: on BACI the published σ is more likely too low than too high. γ answers much less than in those worlds. On BACI it stays where Stage 1's prior puts it, and this run changed nothing in Stage 1; so what taking the error out does to γ, to `opt_tariff` and to the ranking of products there is mostly decided in Stage 1. The price is coverage: the exporters without four years in a row become imputed.

**Stage 1 has its own flag.** `--stage1-moment-window 3` builds Stage 1's regression from the same products. Its σ is only the update's starting point, but its ω sets the good-level prior, and with it the level of γ wherever the ridge dominates. With a normal error of one size it did not help (seed 20261015, six worlds; the `window_s1` arm of `validation/known_truth_uv_noise.R`): the opt_tariff error was 0.46, 0.58, 1.08 and 1.13 at shock scale 1 (noise 0 to 0.3) and 0.34 and 0.53 at scale 3 (noise 0 and 0.1) with the products in Stage 2 only, and 0.69, 0.98, 1.36, 1.38, 0.45 and 0.51 with them in Stage 1 too. Stage 1's constant absorbs an error of the same variance for every exporter, and what is left is the products' sampling cost. With error of BACI's kind, large in some years, the cells' `opt_tariff` is closer to the truth with it than with the flag in Stage 2 alone in two worlds of three, and on average it wins back what Stage 2 alone loses of the ranking (above). Which case BACI is, BACI says (`analysis/stage1_prior_census.R`, 2026-12-24; `docs/results/stage1_prior_census.md`): over 355 products, a 30% sample, the prior's reliability falls from 0.74 to 0.50 with the flag in Stage 1 (−0.24 [−0.33, −0.16]). By the rule fixed before the run it falls back, and the flag stays out of Stage 1. BACI has 61 cells behind a product's prior where those worlds have about 10, so more of the error's noise averages out in the published prior, and the products' sampling cost is what the flag adds. A unit-value trim in Stage 1 at Stage 2's own threshold (`--stage1-uv-trim 2`) was tried on the three worlds only: the prior's r with the truth is 0.57, 0.37 and 0.41 against 0.43, 0.21 and 0.47 as published, its level +0.20, +0.23 and −0.01 against +0.31, +0.02 and −0.04. That is better in two worlds of three on the ranking and no better on the level, and it was not taken to BACI.

**Before any release.** (1) The shrinkage weight 0.146 was measured on annual products and has to be measured again. (2) A higher σ on BACI need not be error removed: if trade adjusts to a price over two years, a three-year change picks up part of the second year. Slow adjustment would give the change in value the year after a unit-value change a negative slope on it, and the change the year before none; on BACI the two slopes are equal (−0.079 and −0.076), so the census shows no sign of it. (3) The unit-value trim (|Δ ln p| < 2) selects on the variable that carries the error, and in a synthetic world with heavy-tailed one-off error σ still moved with the threshold under the new products (by 0.16 in ln(σ − 1) between 1.5 and 3, against 0.18), highest at the tightest trim; so a threshold curve is no test of them. (4) λ was chosen at the published σ, and at a repaired one the same λ pulls harder; at known truth products rank as well as in the published table once it comes down with σ ("The ridge at a repaired σ", below). (5) Under the flag a kept difference reads its neighbours' years, so the `--t-parity` halves share data; reliability has to be read between two year windows. And reproducibility is not the test of the flag: the variance of the error reproduces between periods as well, so estimates that carry it can reproduce better and be further from the truth.

## Sigma on its own track (patch 0177, `--stage2-sigma-only`)

One-off error in the quantities does most of its harm to σ, and σ can be repaired without touching the γ's. A run with `--stage2-moment-window 3 --stage2-sigma-only`, from the published Stage 1, solves each cell's σ from annual × three-year products at γ's estimated on the same products, shrinks it, and stops. `scripts/apply_sigma_track.R` sets that σ every other column stays. No release sets a σ beside older γ's: v0.16.0 estimates the γ's again ("The defaults since v0.16.0", below). `sigma`, `sigma_update`, `sigma_source` and the optimal tariffs change; a new column, `sigma_used_for_gamma`, keeps the σ each row's γ was estimated at; every other column stays. No release has it yet.

At known truth, means over the three worlds with error of BACI's kind (`docs/results/known_truth_sigma_track.md`; errors are median absolute ones, in logs):

| | published | flag in all of Stage 2 | σ on its own track |
|---|---|---|---|
| error of σ − 1 | 0.64 | 0.22 | 0.22 |
| error of cells' `opt_tariff` | 0.61 | 0.56 | 0.60 |
| products' r of γ with the truth | 0.55 | 0.42 | 0.55 |
| products' r of `opt_tariff` with the truth | 0.71 | 0.58 | 0.72 |
| products' level of `opt_tariff` | +0.48 | +0.18 | +0.46 |

No number is worse than the published table's in any of these worlds. The track was picked on them, so it was read again, by a rule fixed first, on ten other worlds: its σ error is below the published one's in 10 of 10 and its `opt_tariff` error above it in none (mean difference −0.010). What it does not repair is the level of `opt_tariff`. The flag in all of Stage 2 does. At the published ridge weights it pays with a worse ranking of products (the next section takes that up), and with any it pays with the thin exporters' own estimates.

**Why σ and γ come from different moments.** The published σ and γ's share the error: it raises the squares, σ − 1 comes out low, and the γ's fit those squares at that σ. Repairing one of the two inside the published run makes things worse, on the first of the three worlds:

- σ solved from the new moments at the published γ's overshoots: a median of 3.20 against 2.77 true (2.85 on its own track), because those γ's carry the error. BACI shows the same gap, 4.59 at the published γ's (`docs/results/moment_window_census.md`) against 4.01 re-estimated, a factor of 1.19 in σ − 1 in both.
- γ re-estimated on annual products at that σ moves further from the truth: products' r of `opt_tariff` 0.53 against 0.65 as published, level +0.62 against +0.59.
- γ on annual products with the squared price changes scaled to each product's lasting share, beside σ from the new moments: r 0.48, level +0.45; with both ridge weights cut to 0.3 of their size, 0.58 and +0.48.

These were prototypes and are not in the code. Anyone who needs a σ and γ's from one set of moments has `sigma_used_for_gamma`.

**One pass is enough.** The profile needs γ's, not γ's at their γ_V fixed point. From the published Stage 1, Stage 2a and a single Stage-2b pass on the new products give the level of the three-pass run within 0.003 in ln(σ − 1) in each of the three worlds, and the shrunk σ's error within 0.001. So the full-data run is Stage 2a, one Stage-2b pass and the profile.

**Before a release.** Measured on two year windows, a cell's new σ gets no weight of its own ("One σ, one per product, or one per cell?", below), so the track sets one σ, or one per product, beside the published γ's; and the README has to say that a row's γ was estimated at `sigma_used_for_gamma`, not at `sigma`.

## The ridge at a repaired σ (patch 0177, `--stage2a-lambda`)

The flag in all of Stage 2 ranks products worse (above). The new moments are not the reason; the ridge is. Stage 2 pulls each ln γ toward its product's prior with a fixed weight λ, and how hard that pulls depends on σ: the residual of Eq. (10) responds to ln γ by γ/(1 + γ)² times Δs²/(σ − 1) + Δs Δp (and the like in the reference exporter's shocks), which gets smaller as σ rises. In the three worlds with error of BACI's kind the median row's ridge weight (`gamma_shrink_wt`) is the same under both kinds of moments as long as σ is Stage 1's (0.90–0.93 and 0.89–0.92). At the updated σ it stays there in the published run (0.90–0.92) and goes to 0.96–0.97 in the flag's, where the median σ has gone from 2.0 to 2.85. Over rows the odds of that weight rise with about the 1.5th power of σ − 1. So repairing σ and leaving λ alone more than doubles the ridge's pull, toward a prior that is itself noisy.

`--shrinkage-lambda 0.03 --stage2a-lambda 0.015` takes both of Stage 2's weights (0.1 in Stage 2b; 0.05 in Stage 2a, fixed in the runner until this patch) to 0.3 of what they are. Means over the three worlds (`docs/results/known_truth_ridge_weight.md`):

| | published | flag | flag, weaker ridge |
|---|---|---|---|
| error of σ − 1 | 0.64 | 0.22 | 0.22 |
| error of cells' `opt_tariff` | 0.61 | 0.56 | 0.55 |
| products' r of γ with the truth | 0.55 | 0.42 | 0.54 |
| products' r of `opt_tariff` with the truth | 0.71 | 0.58 | 0.75 |
| products' level of `opt_tariff` | +0.48 | +0.18 | +0.14 |
| median ridge weight | 0.91 | 0.96 | 0.89 |

The weaker ridge was picked on the first of these worlds, among several variants. It was then read by a rule fixed first on the other two (all three together: **PASSES**), and by another on ten other worlds, where it is **CONFIRMED**: its σ error is below the published one's in 10 of 10, and its `opt_tariff` error is 0.24 lower on average and higher in none (0.03 lower than the flag's at the published weights). Without error it costs nothing: over the six worlds that have none, the `opt_tariff` error is 0.43 against 0.45 as published and the σ error 0.19 against 0.18.

**How good is the prior?** Toward a poor prior any weaker ridge ranks products better. In the first world the published moments with both weights at 0.3 give products' r of γ 0.71 against 0.53 as published, with a worse level of `opt_tariff` (+0.73 against +0.59); the flag with both at a tenth gives 0.68, and a larger error of single cells (0.61 against 0.54). The prior of these worlds is poor, r 0.37 with the truth. BACI's is better: 61 cells a product, and a root reliability of 0.86. So the three arms were run once more with a prior as good as that (r 0.82, root reliability 0.85; Stage 1 of 40% of the importers taken from the same world without error):

| prior as good as BACI's | published | flag | flag, weaker ridge |
|---|---|---|---|
| error of σ − 1 | 0.59 | 0.23 | 0.23 |
| error of cells' `opt_tariff` | 0.52 | 0.40 | 0.47 |
| products' r of γ with the truth | 0.88 | 0.83 | 0.86 |
| products' r of `opt_tariff` with the truth | 0.92 | 0.88 | 0.92 |
| products' level of `opt_tariff` | +0.42 | +0.09 | +0.04 |
| median ridge weight | 0.92 | 0.96 | 0.90 |

By the rule fixed first (products' r on average below neither the flag's nor the published one's by more than 0.03) the weaker ridge is **ROBUST**: against the published table −0.018 for γ and +0.004 for `opt_tariff`, while the flag at the published weights loses 0.046 and 0.035. With a good prior it has a price, though. For single cells the published weights would be better (an `opt_tariff` error of 0.40 against 0.47; as published 0.52). The weaker ridge is the choice that keeps the published ranking with either prior and still brings σ, single cells and the level of `opt_tariff` closer to the truth, not the best one for every purpose.

**On BACI the ridge pulls harder than this** (corrected in patch 0178). On the 2% sample (25 products; `docs/results/ship_config_census_0175.md`, `docs/results/ship_config_census_0177.md`) the median ridge weight is 0.948 as published, 0.991 with the flag and 0.970 with the flag and the weaker ridge. The flag multiplies the odds of the weight by 6, and the rise in σ − 1 from 1.68 to 3.01 accounts for about 2.4 of it ((3.01/1.68)^1.5). On BACI the new moments also make the data's part of the objective smaller, which they do not in the simulated worlds. So the weaker ridge does not go past the published balance, as this section said in patch 0177; it leaves the odds at 1.8 times the published ones, and 0.17 λ, not 0.42 λ, would restore them.

In the simulated worlds that balance is both weights at 0.70 of theirs. With a prior as good as BACI's (three worlds, one γ_V pass):

| | published | flag | flag at BACI's balance | flag, weaker ridge |
|---|---|---|---|---|
| error of σ − 1 | 0.59 | 0.23 | 0.23 | 0.23 |
| error of cells' `opt_tariff` | 0.52 | 0.40 | 0.41 | 0.47 |
| products' r of γ with the truth | 0.88 | 0.83 | 0.84 | 0.86 |
| products' r of `opt_tariff` with the truth | 0.92 | 0.88 | 0.90 | 0.92 |
| products' level of `opt_tariff` | +0.42 | +0.09 | +0.07 | +0.04 |
| median ridge weight | 0.92 | 0.96 | 0.95 | 0.90 |

By the rule fixed before these runs (products' r on average not below the published one's by more than 0.03) BACI's configuration **loses some of the ranking**: −0.040 for γ, −0.021 for `opt_tariff`. Single cells gain by it (0.41 against 0.47 with the weaker ridge). With the ranking of products first, a full-data run takes both weights to 0.17 of the published ones, `--shrinkage-lambda 0.017 --stage2a-lambda 0.0085`, once the 2% sample has been through the same check with them (`docs/next_session_queue.md`, (e), step 11).

**It has** (patch 0180; 25 products of the 2% sample; `docs/results/ship_config_census_0178.md`, `docs/results/product_window_census_0178.md`). The median ridge weight is 0.947 against 0.948 as published. Product medians of 1995–2009 and of 2010–2024 correlate at 0.61 for γ and 0.53 for `opt_tariff` (Spearman; 0.63 and 0.73 as published, 0.60 and 0.57 with the weights at 0.3), so the configuration **REPRODUCES** and can go to a full-data session. Against the published table on the same products the median σ goes from 2.68 to 3.60 and the median cell's `opt_tariff` from 0.700 to 0.568. The products keep their order (Spearman 0.965 for γ and 0.910 for `opt_tariff`), and 45.6% of the rows are imputed instead of 25.5%.

## One σ, one per product, or one per cell? (patch 0178)

Under the new moments a cell's own σ predicts the same cell in the other period no better than one number does. Over the 2,098 cells solved in both 1995–2009 and 2010–2024 the median error of ln(σ − 1) is 0.510 with the shrunk value and 0.510 with one number (`docs/results/sigma_update_window_census_0177.md`); on products of annual changes the shrunk value was better by 0.011 over 3,390 cells. By the rule fixed before the runs no cell then keeps a σ of its own. (In the runner that is not `--stage2-sigma-shrink 0`, which turns the shrinkage off and leaves every cell its raw σ.)

Between one number for all and one per cell there is one per product, which no census had asked about. With products of annual changes it could not have been read: that update invents product differences. In the worlds with error of BACI's kind, whose products do not differ in σ, the products' solved medians are off by 0.29–0.34 in ln(σ − 1) (standard deviation over products; sampling gives 0.10–0.12), and the error goes with the product's γ, r −0.85 to −0.92. With annual × three-year products it is 0.10–0.12 and, with the weaker ridge, 0.11–0.13, no more than sampling gives (`docs/results/known_truth_sigma_by_product.md`). So under the new moments a product's σ can be asked for. `analysis/sigma_product_census.R` does it on the two windows' runs: do product medians agree between the periods, and does a product's σ in one predict its σ in the other better than one number? Its header holds the rule (`docs/next_session_queue.md`, (e), step 10).

**On BACI σ goes by product** (patch 0179; `docs/results/sigma_product_census.md`; 25 products of the 2% sample). Product medians of ln(σ − 1) agree between the two periods at 0.89 [0.74, 0.95] (Spearman), and at 0.79 when the periods share no importer. A product's σ in one period predicts its median in the other with a mean error of 0.123, one number with 0.235: a gain of 0.111 [0.054, 0.179]. A cell's own deviation from its product adds nothing on top (gain −0.0065 [−0.0132, 0.0021]). On v0.15.0's windows the products agree at 0.77 [0.49, 0.93] and the gain is 0.061 [0.019, 0.108], but there part of the difference would be the error's.

The products' σ run from 2.5 (watch cases, 9111) to 5.5 (bananas, 0803). They do not split into standardised and differentiated goods: acyclic hydrocarbons (2901) stand at 3.1, stoves (7321) at 4.4. What is shown is that a product's estimate comes back in other years and with other importers, and that one-off quantity error does not make it. Any other property of a product that bends its estimate alike in both periods would come back too (`docs/next_session_queue.md`, (e), step 13).

### One σ per product: the options (patch 0179)

`--stage2-sigma-target product` gives every cell of a product one σ, 1 + exp(L + w (m − L)), with m the median of ln(σ − 1) over the product's n solved cells, L the median over all solved cells and w = n / (n + K). A product without a solved cell takes the level, 1 + exp(L). `--stage2-sigma-target level` gives that level to every cell. In both, every cell of the panel takes its value, fallback cells included, `--stage2-sigma-shrink` is not read, and the passes after the update run at it. The default, `cell`, is every release's rule.

`scripts/apply_sigma_track.R --target product` sets the same σ in a finished table and recomputes the optimal tariffs: beside another run's γ, or beside the run's own. Rows are labelled `updated_product` (or `updated_level`), `sigma_update` keeps what the cell's own update solved, `sigma_used_for_gamma` holds the σ the γ was estimated at. Either way a log holds the target, K and the products' σ, and `analysis/gate_release.R` rebuilds the column from it.

K is the number of solved cells at which a product's own σ and the level count alike (`--stage2-sigma-product-k`, `--product-k`; no default). `analysis/sigma_product_census.R` works it out from the two windows: the part of the medians' variance that does not carry over against the part that does. On BACI it is 18 for a window and 9.2 for the full period, which holds twice the years. A product with 150 solved cells then takes 0.94 of its own σ, one with 10 takes 0.52. (With the ridge at the published balance, `docs/results/sigma_product_census_0178.md`, product medians agree at 0.93 [0.81, 0.97], a product's σ gains 0.134 [0.077, 0.199] over one number, and K is 10.5 for a window and 5.3 for the full period.)

At known truth (`validation/known_truth_sigma_target.R`; three worlds with error of BACI's kind whose products differ in σ, standard deviation 0.3 on ln(σ − 1), and in γ; one γ_V pass, both ridge weights at the published balance of these worlds, K = 9; means):

| | published | new moments, one number | new moments, one per product throughout | new moments, one number, one per product at the end | published γ, one per product at the end |
|---|---|---|---|---|---|
| error of σ − 1, cells | 0.52 | 0.30 | 0.25 | 0.25 | 0.25 |
| r of products' σ with the truth | 0.66 | -- | 0.87 | 0.87 | 0.87 |
| error of cells' `opt_tariff` | 0.72 | 0.52 | 0.53 | 0.52 | 0.70 |
| products' r of γ with the truth | 0.59 | 0.57 | 0.55 | 0.57 | 0.59 |
| products' r of `opt_tariff` with the truth | 0.74 | 0.78 | 0.76 | 0.78 | 0.75 |
| products' level of `opt_tariff` | +0.76 | +0.33 | +0.33 | +0.33 | +0.74 |

By the rule fixed before any run with the option, one σ per product throughout is **SUPPORTED**. Against one number its σ error is lower in all three worlds, by 0.06 on average; its products' σ correlates with the true medians at 0.87; the error of cells' `opt_tariff` differs by +0.008, the products' r by −0.019 for γ and −0.025 for `opt_tariff` (the bar is −0.03). Where products do not differ in σ (three worlds, profiles only) it costs 0.005. K matters little: between 0 and 20 the σ error stays within 0.006 of K = 9's.

The loss of ranking is inside the rule but it is real: −0.019 [−0.037, −0.004] for γ and −0.025 [−0.041, −0.008] for `opt_tariff` (goods resampled), and there in each world. A product's σ carries error of its own, solved from the moments its γ's are estimated from, and γ's estimated at it take that error up. **Estimated at one number, with the products' σ set in the finished table, nothing is lost**: σ is the same, γ is the one number's, and the products' r of `opt_tariff` is 0.004 [0.001, 0.009] above the one number's. That arm was added after the rule had been read; its σ and its γ are those of the other two by construction. A release therefore runs with `--stage2-sigma-target level` and takes the products' σ at the end, in seconds.

Set beside the published γ's instead, the same σ leaves what quantity error does to them: a cells' `opt_tariff` error of 0.70 against 0.52 with the new moments, and a products' level of +0.74 against +0.33. The products' r is 0.034 [−0.002, 0.068] higher for `opt_tariff` with the new moments and 0.017 [−0.011, 0.046] lower for γ. The Stage-1 prior of these worlds is poorer than BACI's; with one as good, the new moments gain less in single cells ("The ridge at a repaired σ").

**Cells at the cap** (patch 0181; `docs/results/known_truth_sigma_target.md`). A cell whose profile has no minimum below the cap of 50 is left out of the level and of its product's median: 10% of the cells in these worlds, 16% on BACI. That looks like a pull toward a low σ, but at known truth it is the better choice. Counted as the highest values instead, those cells raise the products' median error from 0.102 to 0.124 and lower their r with the true medians from 0.87 to 0.69, and the level is 0.12 too high in ln(σ − 1), not 0.04. On panels whose prices and sales move as BACI's do it is another matter (patch 0201; `docs/results/known_truth_sigma_pooled.md`). There a fifth of a product's cells are at the cap as well, the more the lower its true σ (rank correlation −0.53 to −0.78), and the median of the others follows the true one at 0.29 to 0.48 only.

**On BACI** (2% sample, patch 0179's trial of a release run; `docs/results/release_preview_2pct.md`, `docs/results/gate_0179_2pct.md`). The release gate passes, and the refreshes meet the stop rule at the sixth. The median product's σ is 3.53 (from 2.45 to 4.99) where the published table has 2.68. With every γ estimated again its `opt_tariff` is 0.84 of the published one and its γ 0.97, and the products keep their order (Spearman 0.93 and 0.97). With the published γ's beside the new σ `opt_tariff` is 0.99 of the published one.

**A run can do it by itself** (patch 0181). `--stage2-sigma-target level --stage2-sigma-publish product --stage2-sigma-product-k K` estimates every γ at one number and then sets one σ per product in the finished table, as `scripts/apply_sigma_track.R --target product` does to a run without the option. `sigma_used_for_gamma` holds the σ the γ's were estimated at, `<prefix>_fixed_sigma_level.rds` keeps the table as the passes left it, and `<prefix>_sigma_track.csv` is the record that the release gate reads.

## The search in ln gamma (patch 0180, `--stage2-gradient log`)

Every release looks for a cell's γ's with L-BFGS-B in γ and a gradient from finite differences (`--stage2-gradient numeric`). The exporters of one cell can have γ's from 0.01 to 20, and the ridge's curvature in γ goes with 1/γ², so their scales differ by a factor of a million. Under the published ridge the search finds the optimum all the same. Under a weaker one it stops short in large cells, most often for the smallest and the largest γ's. Mostly it then reports success (code 0); in the rest it gives up (code 52), and a slow Nelder–Mead follows. `--stage2-gradient log` searches the same objective, from the same start and with the same bound (γ ≥ 1e−6), in ln γ and with the exact gradient that the standard errors already use (patch 0028). In ln γ the ridge is a parabola and all exporters have about the same scale.

One Stage-2b pass on identical inputs at known truth, `log` against `numeric` (`docs/results/known_truth_stage2_search.md`; higher and lower: by more than 1e−4 of its value):

| settings | cells | objective higher | lower | not converged | γ moves by more than 1%, rows |
|---|---|---|---|---|---|
| published, about 10 exporters a cell | 1,618 | 0.1% | 0.6% | 4 → 0 | 1.3% |
| published, about 40 | 135 | 0.0% | 5.2% | 2 → 0 | 5.0% |
| new moments, weaker ridge, about 10 | 1,618 | 0.1% | 3.1% | 14 → 0 | 4.4% |
| new moments, weaker ridge, about 40 | 135 | 0.0% | 19.3% | 6 → 0 | 17.3% |
| new moments, the ridge for BACI (0.017), about 40 | 135 | 0.0% | 36.3% | 11 → 0 | 30.0% |

By the rule fixed before any run with it (the header of `analysis/stage2_search_census.R`) the search in ln γ is **AS GOOD OR BETTER**. Whole runs in three worlds show **NO LOSS** against the truth: the error of cells' `opt_tariff` differs by −0.002 and that of γ by −0.001, the products' r by +0.001 for γ and +0.001 for `opt_tariff`. In a world with about 40 exporters a cell the two errors are 0.48 and 0.55 against 0.47 and 0.55. So there is no gain in accuracy either: where the old search stops early, the data say little about γ. What changes is that the published γ's are an optimum of the stated objective, not the place where a search gave up, and that finding them takes far less time. The 135 large cells take 0.9 s instead of 119 s with the ridge for BACI and 0.4 s instead of 17 s with the published one; cells of about 150 exporters, put together from them, 0.1 s or less instead of about 7 s.

**An optimum, not always the lowest.** The objective can have more than one minimum. The search starts once, with all γ's of a market at one value, and keeps the first minimum it reaches. In the fresh-eyes audit of 2026-12-28 every market of two synthetic panels was solved again from 40 other starting points, in an independent implementation. In one panel none of the 160 markets had a lower minimum. In the other, thinned to gaps, short spells and small markets, 3 of 218 had one: the published objective lay 3, 5 and 19% above it, and the γ that differed most did so by a factor of 3 to 17. BACI's markets have not been tested this way, and the pipeline does not look for a lower minimum.

The table's passes run at Stage 1's σ, where the old search has the hardest time. At a σ of 2.7 and the published ridge, as in the passes that make the published table, 0.2% of the rows move by more than 1% in cells of about 10 exporters and 0.9% in cells of about 40 (cells solved outside the pipeline). The published γ's are hardly touched.

v0.6.0 tried the same gradient with the search still in γ (`analytic`) and kept `numeric` (`v060_stage2_gradient_ab.md`): the search ran into the iteration cap, and the Nelder–Mead restart then lost its point. The trouble was the scale, not the gradient. The default stayed `numeric` through v0.15.0, because a pass with `log` does not reproduce a published table to the last digit. With the weaker ridge of v0.16.0 it is `log`.

**On BACI** (patch 0181; 2% sample; `docs/results/stage2_search_census.md`, `docs/results/product_window_census_0180.md`, `docs/results/ship_config_census_0180.md`). On one pass from identical inputs the objective is higher in 0.30% of 4,046 cells and lower in 5.4%, and the 55 cells without convergence become none: **AS GOOD OR BETTER** by the same rule. γ moves by more than 1% in 6.1% of the rows. The product medians of the two periods correlate at 0.61 for γ and 0.54 for `opt_tariff`, against 0.61 and 0.53 with the old search. A whole release run gives the same table by either search: γ moves by more than 1% in 1.3% of the rows and `opt_tariff` in 1.1% of the cells. A pass takes 3.9 minutes on the author's machine instead of 17.5.

### The export moments of a product at once (patch 0180)

Most of the rest of a pass went into the export moments. `build_export_moments()` reads one exporter's flows for one importer at a time, in some ten small joins and about 25 ms a row. But a row needs one of only two reference destinations of its exporter: the largest, or the second largest where the importer is itself the largest. So `export_moment_table()` takes the rows of a whole product from one join, some 130 times faster. They are the same to the last bit (`tests/testthat/test-stage2-speed-0180.R`), so there is no option to choose. On Windows the workers of each pass now load what the session has compiled instead of compiling it again.

Together with the search, a short run of the worlds above (one γ_V pass, the σ update and the pass after it) takes 1.35 CPU minutes instead of 15.1 where cells are large, and a pass over the usual cells about 2 instead of 5.6.

### Products dealt by size (patch 0181)

Products differ in size by orders of magnitude, and they went to the workers in fixed groups: a pass waited for the unluckiest worker. Now they are dealt largest first, to whichever worker has the least to do (`deal_products()`; on Windows the next product goes to the first free worker). A worker on Windows also no longer receives the whole panel with its products, and a pass with `log` runs in one batch and writes no checkpoint: on the full data that file took minutes to write, while every core waited. The tables are the same to the last bit (`tests/testthat/test-stage2-deal-0181.R`).

## The defaults since v0.16.0 (patch 0182)

v0.16.0 is way (a) of step 12 (`docs/next_session_queue.md`, (e)): all of Stage 2 on moments that carry no one-off error, and one σ per product. Its parts need each other, so they changed together:

| option | through v0.15.0 | since v0.16.0 | why |
|---|---|---|---|
| `--stage2-moment-window` | 1 | 3 | one-off error in the quantities pulls σ down ("Noise in unit values") |
| `--shrinkage-lambda`, `--stage2a-lambda` | 0.1, 0.05 | 0.017, 0.0085 | under the new moments the same weights would pull the γ's harder toward the prior; these keep the ridge's share on BACI at the published 0.95 ("The ridge at a repaired σ") |
| `--stage2-gradient` | `numeric` | `log` | under the weaker ridge the old search stops short of the optimum in large cells ("The search in ln gamma") |
| `--stage2-sigma-target` | `cell` | `level` | the passes run at one σ, so that no product's σ carries error into its γ's |
| `--stage2-sigma-publish`, `--stage2-sigma-product-k` | `passes` | `product`, 5.3 | a product's σ comes back in other years, a cell's own does not ("One σ, one per product, or one per cell?") |
| `--stage2-gamma-v-passes` | 3 | 1 | before the update, one pass gives the same σ ("One pass is enough") |
| `--stage2-gamma-v-refresh` | 8 | 12 | a cap; the stop rule is patch 0169's, and a refresh now takes minutes |

Stage 1 is unchanged. Its σ is only where the passes start; its ω is the prior the γ's are shrunk toward, and with the new moments in Stage 1 that prior would be less reliable on BACI, 0.50 instead of 0.74 (`docs/results/stage1_prior_census.md`).

`--defaults-of v0.15.0` puts the values of the middle column back; an option given beside it wins. Every harness and test that measures the older configuration passes it. The log's header names the release a run takes its defaults from. As before, a configuration object without one of these keys means the rule of the releases that did not have it.

**At known truth, from end to end** (`validation/known_truth_release.R`, `docs/results/known_truth_release.md`). The configuration runs as a release does, on the 3 panels of "One σ per product: the options", with error of BACI's kind and without it. The ridge weights are 0.04 and 0.02, which leave the ridge its published share on these panels, as 0.017 and 0.0085 do on BACI. Correlations (r) are of logs, errors median absolute differences in logs; means over the panels:

| | v0.16.0, with error | v0.15.0, with error | v0.16.0, without |
|---|---|---|---|
| products' r of σ | 0.87 | 0.66 | 0.89 |
| products' r of γ | 0.56 | 0.59 | 0.92 |
| products' r of `opt_tariff` | 0.77 | 0.74 | 0.92 |
| products' level of `opt_tariff` | +39% | +114% | +16% |
| importers within a product, r of γ | 0.33 | 0.31 | 0.34 |
| importers within a product, r of `opt_tariff` | 0.24 | 0.15 | 0.23 |
| exporters within a cell, r of γ | 0.09 | 0.06 | 0.08 |
| error of σ − 1, cells | 0.25 | 0.52 | 0.28 |
| error of cells' `opt_tariff` | 0.52 | 0.72 | 0.44 |
| median ridge weight | 0.89 | 0.91 | 0.92 |

The v0.15.0 column has its moments and ridge, without its refreshes. The new settings' refreshes met their stop rule on three of the six panels, after six to ten, and ran to the cap of twelve on the rest.

**σ is solved once.** The update takes the γ of the first pass. Those were estimated at Stage 1's σ, which is too low under one-off errors. Solving σ again at the final γ raises its common level from 3.62 to 4.06 on the 2% subsample. At known truth, with errors of BACI's kind, the first solution is the closer one: its level is off by +0.04 in ln(σ − 1), the second one's by +0.14, and the products' σ is closer to the true one too (`validation/known_truth_sigma_second_update.R`, `docs/results/known_truth_sigma_second_update.md`; rule fixed before the runs: HARMFUL). A joint solution would end higher still, so one update is a choice about the level, supported there and not proven on BACI.

**What the products' σ measures.** Their order comes back in other years and with other importers. With outside measures of substitution it goes only weakly: 0.08 [0.02, 0.14] with CEPII's tariff-based elasticities and 0.28 [0.22, 0.33] with the share of a product's lines that Rauch classes as exchange-traded or reference-priced, against 0.25 [0.20, 0.31] and 0.37 [0.32, 0.41] for v0.15.0's products, whose σ hardly differed. Part of the gap is one-year error in unit values, which is not equally large in all products (`docs/results/sigma_order_census.md`: MIXED). At known truth the new order is the better one in every panel, but products that share one σ and differ in the volatility of their shocks spread by 0.16 in ln(σ − 1), against 0.26 on BACI (`docs/results/known_truth_shock_variances.md`: PARTLY). So a product's σ is published as a loose guide to substitution, not as a ranking of products by it.

**On the full data** (`docs/results/gate_v0160.md`, `docs/results/release_preview_v0160.md`, `docs/results/sigma_update_sensitivity_census_v0160.md`). Seven refreshes, the seventh of which met the stop rule; they moved 27.9, 7.6, 2.8, 1.3, 0.77, 0.51 and 0.35% of the rows by more than 1% and the `opt_tariff` of 53.7, 15.5, 6.1, 2.8, 1.7, 1.1 and 0.81% of the cells. 151,135 of 187,310 cells have a solution between the bounds, 36,111 end at the cap; the common level is 3.538, and the products' σ run from 2.85 at the 10th percentile to 4.55 at the 90th. The median product's σ goes from 2.68 to 3.45, its `opt_tariff` is 0.82 of v0.15.0's and its γ 0.95, and the products keep their order (Spearman 0.96 and 0.97). A Stage-2b pass takes 3 minutes on 62 cores instead of 37 to 42.

## The elasticities by pair (patch 0188, since v0.16.1)

The model's two parameters do not say by themselves what an importer and an exporter face. σ is one number per product. γ is an inverse: the larger it is, the less supply responds. The table therefore starts with three elasticities under plain names, all read the same way: by how many percent a quantity changes when a price changes by 1%, as a positive number.

| column | what it is | from | one value per |
|---|---|---|---|
| `substitution_elasticity` | between the exporters of a product | σ | product |
| `demand_elasticity` | what exporter V faces in importer I's market | σ − (σ − 1) s_V | importer × exporter × product |
| `supply_elasticity` | what importer I faces from exporter V | 1 / γ | importer × exporter × product |

**Two files since v0.17.0** (patch 0196). The first two are in the main table, `<prefix>_fixed_sigma`. The third is in the supply file, `<prefix>_supply_for_comparison`, with γ, the optimal tariffs and what belongs to them, because prices put its level far lower than the estimates ("The level of γ, seen from outside", below). Both files have the same rows in the same order. A run still writes one table: `scripts/split_supply_side.R` makes the two out of it and checks that together they are that table, value for value, and `read_country_table()` (`R/country_table.R`), through which the analysis scripts read, puts them together again. The rows that the tail trim flags (`trim_reason`) are flagged for their γ alone, so the label is in the supply file, and every row of the main table counts. Through v0.16.1 the rule to leave them out held for the demand side as well, where it took out the largest supplier in 4.5% of the markets with an estimate.

Demand is the importer's own behavior: the exporter faces it, the importer does not. Supply is the exporter's own behavior: the importer faces it, the exporter does not. (Section 3 of the paper says that an exporter "faces the same demand and supply elasticities in market I"; there it means that the two parameters of a market are the same from either side.)

**Demand** (Soderbery 2018, Eqs. (1) and (2)). Importer I spends a fixed amount E on its imports of the product and spreads it over the exporters V with one elasticity of substitution σ. V's price p_V, its quantity x_V, its taste parameter b_V and the price index P then satisfy

    x_V = E b_V p_V^(−σ) P^(σ − 1),   P^(1 − σ) = Σ_k b_k p_k^(1 − σ).

V's own price is part of the index: d ln P / d ln p_V = s_V, V's share of E. With the other exporters' prices given,

    − d ln x_V / d ln p_V = σ − (σ − 1) s_V.

An exporter with hardly any of the market faces σ: buyers can turn to all the others. One that supplies nearly everything faces 1: its buyers have nobody to turn to, and what they spend is given.

**Supply** (Eq. (3)). V ships x_V to I at the price p_V = exp(η_V) x_V^γ, so d ln x_V / d ln p_V = 1 / γ. γ itself is the inverse: by how many percent V's price rises when I buys 1% more from it, which is the importer's market power over V. The column holds what γ holds and no more: on about half of the rows an estimate for the pair, mostly pulled toward the product's value, on the others that value. Differences between the exporters of a market do not follow the true ones at known truth, in γ or in its inverse. What the importer faces from all its exporters together is in `opt_tariff`, an average of their γ with weights trade / (1 + γσ), so 1 / `opt_tariff` can be read as the supply elasticity of its imports of the product as a whole.

Medians carry over from γ to its inverse, averages do not: the mean of 1 / γ lies above 1 divided by the mean of γ. `gamma_se` belongs to γ; an interval for the supply elasticity comes from inverting the ends of γ's.

**What varies.** σ differs between products only. Between two importers or two exporters of a product `demand_elasticity` differs through the shares and through nothing else: the model has no demand parameter for a pair, and none is estimated. (The paper has one σ per importer and product; "One σ, one per product, or one per cell?" above says why this dataset has one per product.) The parameter of a pair is γ.

**What the demand elasticity holds fixed.** The other exporters' prices and E. The model's importer spends a given share of its budget on the imports of each product, whatever they cost, so its demand for the product from all exporters together has an elasticity of 1: an assumption, not an estimate. If that spending fell when the imports get dearer, because buyers turn to home production or to other products, a large supplier would face a higher elasticity than the formula says, and a lower one if it rose; BACI has no domestic sales to measure this with. For a small supplier, the usual case, it does not matter: its price hardly moves P.

**What the supply elasticity holds fixed.** V's costs, η_V. What V ships to other importers does not enter at all: Eq. (3) gives every pair a supply curve of its own. That is an assumption, the supply side's counterpart of the fixed spending. Prices show little slope of that kind, and little for all that V sells ("The level of γ, seen from outside" and "One supply curve per exporter", below). With a curve per pair a tariff in one market sends none of V's goods to another. Where such redirection (trade deflection) matters, an analysis has to add it. V's supply to all its importers together would be the average of its 1 / γ, weighted by what it ships to each; the table does not report it. Nor does the supply elasticity depend on V's market share or on the year: γ is one number for 1995–2024, while the demand elasticity moves with the share.

**The share**, `import_share`. V's value in BACI summed over 1995–2024 over that of all exporters, from the flows the estimation starts from (value and quantity both recorded). For a run on part of the period (`--minyear`, `--maxyear`) it is that period's, also where the run starts from a longer run's raw cache (patch 0189; patch 0188 took the shares over all of the cache). It is not `total_trade` over its sum in the cell: that column counts the years of the estimation panel, which leaves out the first year of every run of trade, and the cell lists only the exporters that got a row. BACI's values are free on board, while the model's share is of what buyers pay, freight and duty included; where these differ much between exporters, so do the two shares. The share of one year, or one after a policy change, goes into the same formula.

**The names.** A name that ends in `_elasticity` is a result. `sigma` and `gamma` are the model's parameters, kept for its equations and for code written for earlier releases. A name that begins with `sigma_` or `gamma_` is an ingredient or a diagnostic. v0.16.0 called the common σ of the γ passes `sigma_gamma`, which reads like a mixture of the two; it is `sigma_used_for_gamma` since v0.16.1.

**In the code.** `R/country_table.R` says which column is in which file. `import_shares()` and `attach_elasticities()` in `R/utils_general.R`. `scripts/run_estimation.R` adds the columns to its table; `apply_sigma_track()`, which sets the products' σ at the end of a run or in a finished table, recomputes them; `scripts/add_elasticities.R` added them to v0.16.0's table, which was not estimated again; it takes the years from the summary of the table's run. `analysis/elasticities_census.R` records on each release how the three behave in the table and at which level each of its columns varies (`docs/results/elasticities_census_v0161.md` is the first).

## γ from one regression: a trial, not adopted (patch 0190, `R/direct_supply.R`)

Nothing in the pipeline calls this. It did better than the released configuration where the truth is known, but not on BACI (below), so by the rules in `docs/next_session_queue.md`, (f), which were written before the numbers they read, γ stays as it is.

**The equation.** With R the trade value, Eqs. (2) and (3) give for the annual changes of exporter V in market (I, g)

    D_V = Δ ln R_V + (σ − 1) Δ ln p_V = (what the market has in common) + Δ ln b_V,
    Δ ln p_V = β_V D_V + Δ η_V / (1 + σ γ_V),   β_V = γ_V / (1 + σ γ_V).

D is what the market would buy from V at an unchanged price, and it is observed once σ is given. Less the market-year's mean, D̃ holds V's own demand shock and nothing of its costs. The assumption every version of this estimator makes, that a pair's demand and cost shocks are unrelated, then says E[D̃ (Δ ln p − β D)] = 0: one regression per pair with one unknown, no reference exporter, no export side, no starting value. The products are of annual with three-year changes, as in Stages 2a and 2b, so a one-off error in a quantity drops out. The mean of a market-year gives more weight to exporters whose demand is calm.

**Averaging.** One pair's regression says little. Its ln γ is taken to lie around its market's, the market's around its product's and the product's around an overall level, each with a spread estimated from the data (empirical Bayes, on a grid because β is not linear in ln γ). A pair with fewer than six usable years takes its market's value. This takes the place of the ridge, of Stage 1's prior and of the γ_V borrowed from other markets.

**The level** is set apart from the order: one factor on all gammas, so that the median product has the γ of a plain regression pooled over its pairs. The averaging alone puts the level too high (by half and more at known truth), because the prices of steep-supply pairs are predicted better and count for more.

**What it cannot do.** σ has to be given, and the level of γ hangs on it: σ is in D and again in the step from β to γ. On a synthetic panel (seed 20261021) σ − 1 30% lower makes the gammas a quarter as high, 40% higher four times as high. Products keep their order at rank correlations of 0.98 and 0.90, a product's importers at 0.89 and 0.83. The published γ moves far less with σ, not because it is better known but because the ridge holds it at a prior (README, `sigma_used_for_gamma`).

**An outside check.** Something that comes back in other years can still be wrong, if the error comes back too. `analysis/direct_supply_trial.R` therefore reads tables of γ against variation that neither estimate uses. If the other exporters' sales in market I grow faster than in V's other markets, V faces more demand in I, for reasons that are not V's cost (V's costs that year are taken out by exporter × product × year effects). The rise in V's price over the rise in V's sales is then γ / (1 + γ): an instrumental-variable slope that needs no σ, and that one-off error in V's quantity does not bias. For a product there are observations enough for a slope of its own. For one market it is far too noisy; there, what is read is by how much the slope rises with a table's ln γ. A table that orders importers at random has no such gain, and of two tables the one nearer to the true order has the larger one. A table must not be read against prices of its own years, where its errors meet themselves; at known truth that raised the direct estimate's gain by a quarter. The check takes for granted that a growing market does not pay higher prices for another reason, such as a turn to better varieties.

**At known truth** (`validation/known_truth_direct_supply.R`, `docs/results/known_truth_direct_supply.md`; three seeds that had not been run when the rule was fixed). Both columns of a pair have the same rows, the same σ and the same trade weights. On the harder panels market-wide demand moves, half of the variance of an exporter's cost shocks is common to its destinations, and demand and cost shocks are correlated at 0.2.

| | released, assumptions hold | direct | released, harder panels | direct |
|---|---|---|---|---|
| products' r of γ | 0.41 | 0.89 | 0.48 | 0.93 |
| products' r of `opt_tariff` | 0.68 | 0.89 | 0.72 | 0.92 |
| products' level of `opt_tariff` | +38% | +44% | +59% | +33% |
| importers within a product, r of γ | 0.35 | 0.50 | 0.39 | 0.53 |
| importers within a product, r of `opt_tariff` | 0.26 | 0.48 | 0.25 | 0.51 |
| exporters within a cell, r of γ | 0.09 | 0.13 | 0.08 | 0.14 |
| error of cells' `opt_tariff` | 0.55 | 0.49 | 0.60 | 0.45 |

The order of products, importers and exporters is nearer to the truth throughout. The level is not: the products' `opt_tariff` lies between 5% and 76% too high from panel to panel. σ is one reason: on the two panels where σ − 1 came out 12% and 14% too high, γ came out about half too high. These panels have 45 importers and a poorer Stage-1 prior than BACI's, which costs the released configuration and not the direct estimate, so the distance between the two on BACI can be smaller. The outside check sees the difference between the two tables' orders of products, but not of importers. A product's own slope on market-wide demand, which needs no σ, correlates with the true γ / (1 + γ) at 0.90 and lies 8 to 11% below it on the three harder panels.

**On BACI** (`docs/results/direct_supply_trial.md`; 2026-12-28). The direct estimate's order of products comes back better between 1995–2009 and 2010–2024 than the published one, at 0.71 against 0.60 for γ and 0.72 against 0.50 for `opt_tariff`. But it does not go with the products' own price response: 0.10 [−0.02, 0.23] over a fifth of the products. For the published γ it is 0.13 [0.00, 0.24]. So the trial ends here. For a product's importers and a cell's exporters the check sees the published order and hardly the direct one, but at known truth it could not tell which of two orders of importers was better, so that decides nothing.

## The level of γ, seen from outside (patches 0191 to 0193)

**In short.** Supply to a single market is close to flat, and the published γ are far too high. When an exporter sells 1% more in a market because demand there has grown, its price there rises by 0.010% (95% interval −0.009 to 0.030); the published γ imply 0.42%. Nor do its prices rise much with what it sells to all of them: by 0.028% (0.017 to 0.039) for each 1%, compared with the other sellers in the same market (next section). What this means for σ is in "The level of σ, seen from outside". How this was found:

The outside check of the last section also gives a level, and it is far from the published one. On Soderbery's supply curve, when a market spends 1% more on an exporter's goods because demand there has grown, their price rises by γ / (1 + γ) percent. At the published γ that is 0.42% at the median product. What prices did:

| flows | change over | price response to 1% more spending (standard error) |
|---|---|---|
| all importers, HS92, 1995–2024: median of 201 products | 1 year | 0.04 |
| imports of the United States and China, HS07, 2009–2023, all products together | 1 year | −0.018 (0.051) |
| | 3 years | 0.005 (0.022) |
| | 5 years | −0.022 (0.015) |
| the same with importer × year effects | 1 year | −0.054 (0.043) |
| | 3 years | −0.025 (0.026) |
| | 5 years | −0.038 (0.011) |
| within HS6 lines, every second HS4 heading | 3 years | 0.020 (0.030) |
| exports of the United States and China to their 30 largest other markets | 1 year | 0.037 (0.025) |
| | 3 years | 0.067 (0.016) |
| to the next 70 | 1 year | 0.006 (0.018) |
| | 3 years | 0.009 (0.015) |
| to the rest | 1 year | −0.031 (0.047) |
| | 3 years | −0.040 (0.031) |

The first row is from `docs/results/direct_supply_trial.md` and has no standard error. The others were read on 2026-12-28 from a public extract of BACI (`ngc443538/BACI_HS07_Y2009_Y2023_CHN_USA_iso3` on Hugging Face), as the same slope with the same limits (unit-value changes below 2 in logs, exporters below 20% of a market). Their standard errors allow for what a whole year shares: the slope moves from year to year by up to twice what this table's first version (patch 0191) allowed for, whose errors were clustered by product. For exports, the other country's sales in the same market stand in for demand there, and no limit is set on the share. These were quick queries, not a script of this repository.

So small markets are not the reason, nor the time prices may need, nor the mixing of HS6 lines in one HS4 unit value. Nor are weights that BACI fills in from standard unit values: products recorded in kilograms (HS 01–40 and 72–83) respond no more than the others, 0.04 at the median of 85 and of 116 products in the first row, and in the public extract only 4% of China's import flows and 7% of the United States' have the same unit value, to within 0.05%, as another exporter's of that product in that year. The result agrees with what the US tariffs of 2018 showed: the before-duty prices of the goods they hit did not fall, as if supply were flat (Fajgelbaum, Goldberg, Kennedy and Khandelwal, "The Return to Protectionism", *Quarterly Journal of Economics* 135(1), 2020; NBER working paper 25638).

**What it leaves out.** An exporter's price in a market is compared with its prices elsewhere in the same year. Soderbery's curve belongs to one pair, so for γ this is the right comparison. A rise in all of an exporter's markets at once, as when a very large buyer bids up its costs, would not show. Nor would a rise that is hidden because a growing market turns to cheaper varieties within an HS6 line.

**The published level is no evidence against flat supply.** The released configuration does not see flat supply as flat. On a synthetic panel with a true median γ of 0.04 (patch 0190's harder kind, seed 20261021, all γ scaled down) it gives 0.43 at the median product when demand and cost shocks are unrelated, and 0.53 when they correlate at 0.4. Errors in the quantities are one reason: without them it gives 0.19. The prior is another: it comes from Stage 2a, which starts from Stage 1's noisy ω, it stands at 0.47 there, and most rows lean on it. The direct estimate avoids both and gives 0.11 (at the true σ), but 0.66 with the correlated shocks: varieties that are better, cost more and are wanted more look to it like steep supply. All of this stays below what the two give on BACI (0.74 and 1.09), so it does not show that supply is flat, only that neither estimate would tell. The outside check does tell: it reads 0.05 to 0.06 on these panels, where the true response is 0.04. The panel can be made with `validation/synthetic_baci.R` (`gamma_level = 0.042`).

**Measuring it** (patch 0192, `analysis/price_response_census.R`). All products, with standard errors, over 1, 3 and 5 years, in two readings. (a) A pair's own market: the slope above, with importer × year effects as well. (b) An exporter's markets together: its average price of a product against its total sales of it, compared with the product's other exporters in the same year, by how much its markets have grown. (a) is Soderbery's γ / (1 + γ). (b) also sees a supply curve that belongs to the exporter and not to the pair, on which more demand in one market raises the price in all. Beside each stands what the published γ would give in the same regression on the same rows, and for (a) over 3 years the factor by which all published γ would have to be multiplied to give what prices show.

Where the truth is known (`validation/known_truth_price_response.R`, `docs/results/known_truth_price_response.md`; three seeds that had not been used to choose the measure; demand and cost shocks correlated at 0.4 throughout), over 3 years:

| supply | (a) | truth | (b) | truth | the rule's verdict on a table that claims a median γ of 0.7 |
|---|---|---|---|---|---|
| flat, median γ 0.042 | 0.07 | 0.05 | 0.03 | 0.07 | TOO HIGH, FLAT AS WELL |
| one curve per exporter, 0.7 | 0.08 | 0 | 0.36 | 0.42 | TOO HIGH, SLOPES UP |
| middling, 0.25 | 0.22 | 0.20 | 0.21 | 0.25 | UNCLEAR, SLOPES UP |
| steep, 0.7 | 0.38 | 0.37 | 0.45 | 0.48 | IN LINE, SLOPES UP |

(a) errs upward, by up to 0.08, because an exporter's cost in a market moves the others' sales there. So it can make flat supply look a little steep, and not the other way round. The rule was fixed in `docs/next_session_queue.md`, (g), before any of it was run on BACI.

**What BACI says** (2026-12-28; `docs/results/price_response_census_v0161.md`; all 1,240 products, 1995–2024). Percent by which prices rise with 1% more sales, 95% intervals:

| | over 1 year | over 3 years | over 5 years | the published γ imply |
|---|---|---|---|---|
| (a) a pair's own market | 0.027 (0.011 to 0.044) | 0.010 (−0.009 to 0.030) | 0.005 (−0.012 to 0.023) | 0.41, 0.42, 0.42 |
| (b) an exporter's markets together | 0.132 (0.098 to 0.166) | 0.135 (0.104 to 0.166) | 0.119 (0.080 to 0.158) | 0.60, 0.64, 0.65 |

(a) reads **TOO HIGH**: in every reading the upper end lies below half of what the published γ imply. The highest is that of importers outside the 100 largest, 0.036% (0.012 to 0.060) against 0.43%. To give what prices show over three years every γ would have to be multiplied by 0.01 (0 to 0.032).

(b) reads **UNCLEAR**: above zero in every reading, but 21% of what the published γ would imply for an exporter's total sales, where the rule asked for a quarter to call it a slope and for an upper end below a quarter to call it flat.

Taken together this looked like one supply curve per exporter, in what it sells to all its markets. More demand in one market then raises its price a little everywhere, which a comparison between its markets cannot show and (b) does. Soderbery's model has a curve per pair instead, and under it a price would rise where demand has grown. Read as such a curve, 0.135% is an inverse elasticity of 0.156 (0.116 to 0.199). But (b) rises with either kind of curve, and with anything else that makes an exporter dearer while its markets grow. So patch 0194 measured such a curve by itself, and it is nearly flat: "One supply curve per exporter", below.

**What it means for the columns.** At 0.01 times the published γ the median γ is 0.0078 in place of 0.775, the median `supply_elasticity` about 130 in place of 1.29 and the median `opt_tariff` 0.8% in place of 61%; at the upper end of the interval they are 0.025, 40 and 2.5%. The tariffs were computed on the published table with

```sql
SELECT median(tariff) FROM (
  SELECT sum(avg_trade * k * gamma / (1 + k * gamma * sigma)) / sum(avg_trade / (1 + k * gamma * sigma)) AS tariff
  FROM 'hf://datasets/impex-machina/trade-elasticities@v0.16.1/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.parquet'
  WHERE trim_reason IS NULL AND tier < 3 AND convergence <> -1 GROUP BY importer, good)     -- k: the factor; 1 gives the published median
```

**σ comes out right on these panels, but they do not settle it for BACI** (`validation/known_truth_flat_supply.R`, `docs/results/known_truth_flat_supply.md`). On panels with nearly flat supply, whose γ the released configuration puts at 0.52 in place of 0.04, the products' σ correlates with the true one at 0.97 and is off by 0.12 in ln(σ − 1) at the median product (two panels not read when the rule was fixed; shocks correlated at 0.4). Patch 0193 took that as a sign that the published σ can be used. But on these panels a pair's prices and sales mirror each other, which on BACI they hardly do ("The level of σ, seen from outside", below). The products' order by γ and by `opt_tariff` suffers as well: over three panels they correlate with the truth at 0.26 and 0.38, against 0.56 and 0.77 where supply is steep.

**What the release does with it.** Since v0.17.0 the main table and the product table have no supply side. γ, `supply_elasticity` and the tariffs are in files of their own, for comparison with papers that use the method, with the values they had: their levels should not be used. The other way that was left, every γ times 0.01, would have kept the table's shape, but the factor's interval runs from 0 to 0.032, so the numbers would have looked more exact than they are (`docs/next_session_queue.md`, (i)).

## One supply curve per exporter (patches 0194 and 0195, `R/exporter_supply.R`)

**In short.** In place of a supply curve for every pair, each exporter has one for a product, in what it sells of it to all markets. What an importer faces then follows from its share of the exporter's sales, just as the demand an exporter faces follows from its share of the market. Where the truth is known, the slope of such a curve can be measured, and the tariffs built on it follow the true ones, which the published tariffs do not. On BACI that curve is nearly flat: when an exporter sells 1% more in all because its other markets have grown, its price in a market rises by 0.028% (0.017 to 0.039). No importer's optimal tariff would exceed about 3% then ("On BACI", at the end). So this way is closed. Nothing in the pipeline calls it, no published number rests on it, and the section stays as a record.

**Why.** Prices contradict a curve per pair at the published level, and what they did show looked like a curve that belongs to the exporter (the last section). Under it a small importer has no market power whatever γ says, since the exporter can sell elsewhere, and a tariff sends goods to other markets.

**The curve.** Eq. (3), p_V = exp(η_V) x_V^γ in each market, gives way to

    p_V = exp(η_V) X_V^h,   X_V = Σ_I x_IV,

with x_IV what importer I buys from V. h is the curve's inverse elasticity: by how many percent V's price rises, in all its markets alike, when it sells 1% more in all. X_V counts exports only, so h is that of V's exports and includes what V's own buyers would give up at a higher price. Demand stays as it is: one σ between the exporters of a product, and a given spending in every market. Costs that a market has for itself, such as freight, change nothing below as long as they stay the same.

**What an importer faces from one exporter.** Let I buy 1% more from V, the other exporters' prices given. V's sales rise by I's share of them, s_IV = x_IV / X_V, and its price by h times that. At the higher price its other markets buy less, each by its own demand elasticity e_JV = σ − (σ − 1) w_JV, with w_JV V's share of market J ("The elasticities by pair", above), which takes some of the rise back. Together

    γ_IV = h s_IV / (1 + h Σ_(J≠I) s_JV e_JV).

A buyer that hardly counts among V's customers faces a given price, the only buyer faces h. `supply_elasticity` would be 1 / γ_IV. Nothing on the supply side is estimated for a pair: between the exporters of a market it differs because the shares do.

**The optimal tariff.** I sets one rate t on a product, whoever sells it. For another unit its buyers pay (1 + t) p_V, which is what it is worth to them, and foreigners get p_V. A small change of the rate changes what the goods are worth less what foreigners get for them by t Σ_V p_V dx_IV − Σ_V x_IV dp_V, which is 0 at the best rate:

    t_I = Σ_V x_IV dp_V / Σ_V p_V dx_IV.

The changes are all those that the tariff sets off. In logs, for 1% more on I's side,

    d ln p_V = h_V Σ_J s_JV d ln x_JV,   d ln x_JV = −σ d ln p_V + (σ − 1) Σ_K w_JK d ln p_K   (less 1 where J = I),

which is one linear system per product with one right-hand side per importer:

    (1 + h_V σ) d ln p_V − h_V (σ − 1) Σ_K [Σ_J s_JV w_JK] d ln p_K = −h_V s_IV.

It holds what an average of the γ_IV would leave out. The goods that I no longer buys go to other markets (trade deflection), where they press on the prices of the other exporters; and the tariff presses on the prices of all exporters at once, while γ_IV takes the others' as given. 1 / t_I is the elasticity of supply that I faces from all its exporters together. An importer that buys all there is has t = h, and none has a rate above the steepest h among its exporters.

The tests work every price anew for one rate after another and find the best at the same number. The formula holds at the trade under that tariff. At the trade without it, which is what the data have, it lies 0 to 4% above the best rate in made-up worlds of 8 importers and 10 exporters with an h of about 0.16, and up to 10% above it with 0.5. The average that the published `opt_tariff` is, taken over the γ_IV, would lie up to 16% and 30% below. What it does not know is what the published one does not know either: home production, spending that changes with the price, other countries' answers.

**Measuring h** (`analysis/exporter_supply_census.R`). The value sold is p_V X_V, so along the curve the price moves by h / (1 + h) for each 1% of it. The change over 1, 3 or 5 years in V's unit value in ONE market I is set against the change in its sales of the product to all markets. The instrument is the growth of its OTHER markets: what V would sell outside I if it had kept pace with what each of them buys from everybody. V is compared with the other sellers of the product in I in the same year (importer × product × year effects), and what moves all of V's prices that year is taken out (exporter × year effects). With a curve per pair the slope is 0, whatever the γ. That is what sets it apart from (b) of the last section, which rises with either kind of curve.

The instrument must not move with V's own costs, and the growth of a market can: buyers who cannot do without a product spend more on it when it gets dearer. Then V's costs move its markets' growth as well as its price, and the slope is wrong by a lot, in either direction (the table below). So it is read three times: by the growth of all of V's other markets; by that of the ones of which V has less than 10%, if they make up 80% of its sales; and by the growth of all else that V's other markets import, which no price of this product moves. Each is less open to V's costs than the one before, and less precise. The level is the first reading's unless the next one's interval leaves it out, and all three have to be above 0 for the rule to speak of one curve.

Two more things are read. Neighbors may share both markets and costs, so V is also compared with sellers of its own continent only. And the formula needs a large buyer to count by its share, so the slope is also read by the growth of V's largest other market alone, and by that of all the rest. Prices of flows below $100 thousand are not read: BACI rounds quantities to a kilogram, and the unit value of a few kilograms moves with the sales it is divided by.

**At known truth** (`validation/known_truth_exporter_supply.R`, `docs/results/known_truth_exporter_supply.md`; three seeds that had not been used to choose the measure, 108 products in all; the rules were fixed before they were run). Percent by which an exporter's price in one market rises when it sells 1% more in all, over 3 years, with 95% intervals:

| supply | by all other markets | by those of which it has less than 10% | by all else they import | the truth | the rule for BACI says |
|---|---|---|---|---|---|
| one curve per exporter, median h 0.16 | 0.132 [0.104, 0.161] | 0.145 [0.079, 0.211] | 0.146 [0.106, 0.186] | 0.149 | ONE CURVE |
| the same, 0.7 | 0.385 [0.347, 0.422] | 0.352 [0.268, 0.435] | 0.404 [0.355, 0.452] | 0.394 | ONE CURVE |
| 0.16, spending rises with the price | 0.376 [0.339, 0.413] | 0.172 [0.141, 0.204] | 0.149 [0.106, 0.192] | 0.165 | ONE CURVE |
| 0.16, spending falls with the price | −0.140 [−0.175, −0.106] | −0.407 [−1.152, 0.338] | 0.139 [0.083, 0.194] | 0.148 | UNCLEAR |
| a curve per pair, median γ 0.042 | −0.014 [−0.034, 0.006] | 0.008 [−0.040, 0.056] | 0.000 [−0.038, 0.038] | 0 | NO SHARED CURVE |
| the same, 0.7 | −0.002 [−0.024, 0.020] | 0.007 [−0.039, 0.053] | 0.007 [−0.032, 0.046] | 0 | NO SHARED CURVE |
| 0.7, spending rises with the price | 0.132 [0.109, 0.155] | 0.015 [−0.001, 0.031] | −0.003 [−0.035, 0.028] | 0 | NO SHARED CURVE |

"Rises" and "falls" are for panels where a market spends 0.5% more, or less, on a product when its price index there rises by 1%. There the first reading is wrong, and the rule takes the level from another: 0.172 (for 0.165) from the second where spending rises with the price, 0.139 (for 0.148) from the third where it falls, and 0.015 (for 0) from the second where every pair has a curve of its own and spending rises. In no kind is the level off by more than 0.017.

On the first kind the pipeline was run as a release is, and the supply side was built from its σ, the panel's trade and one number for h, the level just measured. Means over three runs of 36 products and 45 importers; errors are median absolute differences in logs:

| | the truth | as released, a γ per pair | one curve per exporter |
|---|---|---|---|
| `opt_tariff`, median | 1.3% | 43.8% | 1.4% |
| its error at the median market | | 3.55 | 0.36 |
| too high by | | 3.55 | 0.10 |
| its order between the importers of a product, r | | 0.02 | 0.99 |
| its order between products, r | | 0.10 | 0.35 |
| what a pair's importer faces, order over all pairs, r | | −0.22 | 0.98 |

So where exporters have such curves, the published supply side is wrong in its level and in its order. One number for h, σ and trade shares get the order of a product's importers right, and the level comes out 11% too high at the median market. What one number cannot do is tell products apart whose curves differ. σ holds up (r = 0.97, an error of 0.12 in ln(σ − 1)), although the pipeline takes every pair to have a curve of its own.

**On BACI** (2026-12-29; `docs/results/exporter_supply_census_v0161.md`; all 1,240 products, 1995–2024). The rule reads **NO SHARED CURVE**. Percent by which an exporter's price in one market rises when it sells 1% more in all, with 95% intervals, over 3 years unless said otherwise:

| read by | price response |
|---|---|
| the growth of all other markets (the level) | 0.028 (0.017 to 0.039) |
| the same, over 1 year | 0.024 (0.015 to 0.033) |
| the same, over 5 years | 0.024 (0.013 to 0.035) |
| the growth of those of which the exporter has less than 10% | 0.019 (0.002 to 0.036) |
| the growth of all else that the other markets import | 0.029 (−0.023 to 0.081) |
| all other markets, against sellers of the same continent only | 0.022 (0.009 to 0.035) |
| the largest other market alone | 0.020 (0.008 to 0.032) |
| all the rest | 0.040 (0.027 to 0.053) |
| all other markets: agriculture and food (HS 01–24) | 0.068 (0.053 to 0.083) |
| minerals and fuels (25–27) | 0.037 (0.001 to 0.073) |
| chemicals and plastics (28–40) | 0.051 (0.030 to 0.072) |
| leather, wood, paper, textiles, footwear (41–67) | 0.000 (−0.015 to 0.016) |
| stone, glass, metals (68–83) | 0.025 (0.010 to 0.040) |
| machinery, vehicles, instruments, other (84–97) | 0.014 (0.001 to 0.027) |
| exporters with less than 1% of the world's exports of the product | 0.018 (0.005 to 0.031) |
| with 1% to 10% | 0.044 (0.033 to 0.056) |
| with 10% or more | 0.054 (0.035 to 0.073) |

The level's upper end lies below 0.05, the line that the rule drew. The slope is small rather than absent: most readings lie above 0, the groups of products differ, and food stands at the top of them in both halves of the years. But the reading that is least open to an exporter's own prices, by all else that the markets import, cannot tell it from 0.

As a curve the level is an h of 0.029 (0.017 to 0.040), and food's is 0.073 (0.056 to 0.090). Since no importer has a rate above h, one number for all products would allow optimal tariffs of up to 3%, and food's up to 7%, to a buyer of all there is. Buyers with ordinary shares would have a small part of that.

Two more findings speak against building on it. The formula needs a buyer to count by its share of the exporter's sales. But growth of the largest other market moves an exporter's price by less than the same growth in its sales to the rest: the difference is −0.020 (−0.032 to −0.008), and it is large buyers whose tariffs would matter. And single products cannot be told apart: their slopes in one half of the years say next to nothing about those in the other (rank correlation 0.07, −0.04 to 0.17).

**Why (b) of the last section read 0.135.** It sets an exporter's average price against those of exporters that sell in other markets. Here the sellers of one market are compared, so what moves all prices there drops out. Where exporters have a shared curve both find it (0.36 for 0.42, and 0.38 for 0.39, at known truth), so most of what (b) shows on BACI is something else. One candidate is the mix of HS6 lines in a product. When one line gets dearer, the markets that buy it spend more on the product, and the exporters that sell it become dearer in all of them. (a) cannot show that, since it compares an exporter's markets with one another, and the measure of this section shows less of it, since the sellers in a market tend to sell the same lines. This has not been measured.

**What none of these readings shows** is a rise in the prices of all exporters of a product at once, as when the whole world buys more of it and what they all need becomes scarce. Each compares exporters, or an exporter's markets, with one another. The published γ would not show it either, since the estimator, too, works on differences from a reference exporter and a reference importer.

So this way is closed, and since v0.17.0 the main table has no supply side ("The elasticities by pair", above).

## The level of σ, seen from outside (patch 0197)

**In short.** The estimator needs what gets dearer to sell less, and on BACI that hardly shows. On panels made that way the released settings say little about the true σ. `analysis/sigma_exporter_prices_census.R` therefore measures it without the estimator, from what an exporter sells of one product when all its others get dearer. On BACI the average product's σ is 1.9 (1.0 to 2.9) over three years by that measure, against 3.6 as published: by the rule the published level is TOO HIGH. Over ten years it is UNCLEAR, because two readings part: 3.0 (1.7 to 4.3), and 1.7 (1.1 to 2.2) with each exporter's own trend taken out. The products' order by σ is BORNE OUT.

**Why the earlier test does not apply.** Patch 0193 ran the release on panels with nearly flat supply, found the products' σ at 0.97 with the true one, and concluded that σ can be used although γ cannot. Given γ, the import block picks the σ at which three numbers of an exporter in a market fit together: the variance of its price, that of its sales, and their covariance. With demand and cost shocks unrelated and γ near 0, the covariance is −(σ − 1) times the variance of price, and σ can be read off. On those panels it can. On BACI it cannot:

| the median product | variance of price | covariance | variance of sales | correlation |
|---|---|---|---|---|
| BACI, all importers | 0.063 | −0.006 | 0.507 | −0.03 |
| BACI, imports of the United States | 0.066 | −0.005 | 0.469 | −0.03 |
| BACI, imports of China | 0.072 | 0.000 | 0.617 | 0.01 |
| the public extract, United States | 0.098 | 0.006 | 0.424 | 0.03 |
| the public extract, China | 0.111 | 0.014 | 0.552 | 0.06 |
| patch 0193's panels (seed 20261021) | 0.301 | −0.443 | 1.383 | −0.69 |
| the panels below, low σ | 0.106 | 0.014 | 0.470 | 0.06 |
| middle | 0.106 | −0.007 | 0.409 | −0.03 |
| high | 0.105 | −0.007 | 0.618 | −0.03 |

These are products of an annual change and the three-year change around it, so that one-off errors in the quantities do not count, net of the market's mean, for changes below 2 in logs. The first three rows are the full data (`docs/results/sigma_exporter_prices_census_v0170.md`, last section). The next two are from a public extract, which the panels below were made to resemble before the full data had been read (`ngc443538/BACI_HS07_Y2009_Y2023_CHN_USA_iso3` on Hugging Face, HS 2007, 2009–2023; quick queries, not a script of this repository). A covariance near 0 with σ above 1 means that what gets dearer is at the same time more wanted: it got better, or the mix of goods under the code changed. The import block rules that out and finds a σ all the same, because a γ above 0 makes room for it: prices that rise with demand can hide a demand curve that slopes down. With a covariance of 0, and one γ for all exporters, its answer would be

    σ − 1 = γ / (1 + γ) × (variance of sales / variance of price).

So the level of the published σ comes from how much sales move compared with prices, and from the level of γ, which prices contradict. On the panels below the released σ − 1 is 0.26 to 0.41 times that ratio, at every level of the true one. On BACI the ratio is 8.1, and the published σ − 1 of the median product is 0.30 times it. A better γ would not help: at a γ of 0 the block would put σ at 1.10 on BACI, and at about 1 on the panels.

**What the release returns there** (`validation/known_truth_sigma_level.R`, `docs/results/known_truth_sigma_level.md`; 36 products, 45 importers and a median γ of 0.018 in each panel; medians over products):

| panel | true σ | released σ | r with the truth over products | error in ln(σ − 1) |
|---|---|---|---|---|
| low, 20261037 | 1.64 | 2.14 | −0.24 | 0.61 |
| low, 20261038 | 1.60 | 2.17 | 0.08 | 0.63 |
| middle, 20261041 | 2.92 | 2.51 | 0.76 | 0.30 |
| middle, 20261042 | 2.71 | 2.47 | 0.53 | 0.27 |
| high, 20261045 | 3.72 | 3.04 | 0.51 | 0.33 |
| high, 20261046 | 3.67 | 2.93 | 0.51 | 0.39 |

**Another way to see σ.** Suppose that all of exporter V's costs rise, as when its wages or its currency do. That changes neither the quality nor the mix of one product, so what V then sells less of it is an answer to the price: in the model r = (1 − σ) p, with r and p the changes over L years in ln value and ln unit value, less their mean over the sellers of the product in the same market. V's costs are in no trade data, but they show in what happens to all its other goods. So z_V is V's average price change over its flows of products from other HS chapters, and

    z = z_V − 0.028 r_V,   1 − σ = Σ z r / Σ z p,

summed over flows of 100 thousand dollars or more. Two things would spoil it otherwise:

- *Demand.* When all that V makes is more wanted, its prices rise a little and its sales a lot, which would read as sales that rise with the price. How much prices rise is known: by 0.028% for 1% more sales (last section). So V's average sales change over the same flows, r_V, times 0.028, comes out of its average price change. This matters although the slope is small, because an exporter's sales move about three times as much as its prices. With nothing taken out σ would come out 0.60 to 0.77 lower at known truth.
- *Errors that all of V's records share in a year.* They move p and not r and pull σ towards 1. So z_V runs over one year more at either end of the change (`around` in the tables). Over the same years (`same`) the measure is more precise and too low; that serves for comparing products, since they share the fault.

With each exporter's own average change taken out as well (`net`), exporters that grow for thirty years and get cheaper as they do count only by how their growth varies. Two standard errors are worked out and the wider interval counts: one leaves out an exporter at a time, the euro area as one; the other goes by year. The intervals include the error of the 0.028.

**At known truth** (four unseen seeds of a kind read as one panel of 144 products and 180 exporters; the panel's own supply slope is taken out; 95% intervals):

| kind | years | the truth | around | around, net | same |
|---|---|---|---|---|---|
| low | 1 | 1.73 | 1.86 [1.34, 2.37] | 1.95 [1.38, 2.52] | 1.23 [1.11, 1.35] |
| low | 3 | 1.73 | 1.77 [1.28, 2.27] | 1.93 [1.38, 2.48] | 1.45 [1.22, 1.68] |
| low | 5 | 1.72 | 1.67 [0.98, 2.37] | 1.91 [1.22, 2.61] | 1.53 [1.18, 1.88] |
| low | 10 | 1.74 | 1.71 [0.70, 2.72] | 2.06 [0.95, 3.18] | 1.57 [0.77, 2.37] |
| middle | 1 | 3.00 | 3.23 [2.45, 4.02] | 3.27 [2.34, 4.21] | 1.90 [1.75, 2.06] |
| middle | 3 | 2.94 | 2.91 [2.31, 3.52] | 2.87 [2.23, 3.50] | 2.38 [2.09, 2.67] |
| middle | 5 | 2.96 | 3.00 [2.30, 3.70] | 2.90 [2.14, 3.66] | 2.53 [2.12, 2.94] |
| middle | 10 | 2.98 | 2.93 [2.02, 3.84] | 2.64 [1.69, 3.58] | 2.77 [2.12, 3.42] |
| high | 1 | 4.01 | 5.80 [3.56, 8.04] | 5.59 [3.33, 7.85] | 2.30 [2.15, 2.46] |
| high | 3 | 4.16 | 5.57 [4.10, 7.05] | 5.10 [3.44, 6.76] | 3.60 [3.11, 4.08] |
| high | 5 | 4.18 | 5.23 [3.91, 6.54] | 4.50 [3.24, 5.75] | 4.00 [3.40, 4.61] |
| high | 10 | 4.25 | 6.26 [4.13, 8.38] | 5.03 [3.56, 6.50] | 5.07 [3.88, 6.27] |

Read by the rule for BACI, the true level is never called too high or too low, over 3 years or over 10. A σ − 1 of twice the true one is found too high over 3 years for the middle and the high kinds. The third of the products with the highest σ lies above the third with the lowest, by an interval above 0, for the low and the middle kinds; dealt-out σ never do. Single products can be read where their prices follow the exporter's closely enough, 39, 40 and 25 of 144; their order goes with the true one at 0.33, 0.65 and 0.68.

**What it cannot tell.** If all that V sells gets better, or if its exports are recorded another way for years, its average price rises without its costs, and σ comes out too low. The slope of 0.028 was measured product by product; if demand for all of V's goods raises its wages, the right slope is steeper and σ higher. For that the script also reads σ at 0.135, the steepest slope that BACI has shown, and works out the slope at which the published σ would be right. An exporter's price level in dollars, which would be free of the first two faults, was tried on the extract and is too weak: a tenth to a fifth of it reaches export prices.

**On BACI** (`docs/results/sigma_exporter_prices_census_v0170.md`; 113.8 million flows, 234 countries, 1,240 products, 1995–2024). The rule was fixed in `docs/next_session_queue.md`, (j), before any number for all importers had been seen. 95% intervals, and the published σ averaged over the same rows:

| change over | around | around, net | same | published |
|---|---|---|---|---|
| 1 year | 1.07 [0.21, 1.94] | 1.35 [0.46, 2.25] | 0.68 [0.29, 1.06] | 3.61 |
| 3 years | 1.94 [0.96, 2.92] | 1.67 [0.59, 2.75] | 1.32 [0.75, 1.90] | 3.58 |
| 5 years | 2.45 [1.34, 3.55] | 1.78 [0.69, 2.87] | 1.74 [1.07, 2.42] | 3.58 |
| 10 years | 3.03 [1.71, 4.34] | 1.66 [1.12, 2.19] | 2.50 [1.53, 3.47] | 3.58 |

Over three years both intervals of `around` end below the published level: TOO HIGH. Over ten years the first one holds it and the second does not: UNCLEAR. The estimator's own moments are changes over one and three years, so it is the first two rows that the published σ has to be held against.

- *The supply slope.* `around` depends on it, because some exporters grow far faster than others for decades, and it is their growth times the slope that is taken out. Over three years it would be 0.90 with nothing taken out and 6.21 at 0.135, the steepest slope that BACI has shown; the published σ would be right at 0.071, 2.5 times the measured slope. `net` hardly depends on it, at 1.55 and 2.11, and lies below the published level at all of these slopes.
- *Ten years.* The data hold only two changes over ten years that do not overlap, so the intervals there are, if anything, too narrow. With each exporter's own trend taken out σ stays near 1.7 from three years on; with the trends in it rises to 3.0. If exporters gain markets over decades because they get cheaper, the trends belong in, and the first reading is right. If they gain them for other reasons, such as new varieties, and their prices only happen to rise less than others' meanwhile, the second one is. The data do not say which.
- *Samples.* Over three years the interval of `around` ends below the published level in both halves of the years (1.96 [0.55, 3.37] and 1.76 [0.03, 3.49]). `same` comes out too low, at known truth by 0.3 to 0.6, but it is precise enough for smaller samples: 1.15 to 1.54 for importers of three sizes and 1.06 to 1.59 for six groups of products. Every upper end lies 1.3 or more below the published level.

**The products on BACI**, cut into thirds by their published σ, over three years:

| products | published | around | around, net | same |
|---|---|---|---|---|
| the third with the lowest published σ | 2.99 | 1.43 [0.37, 2.50] | 1.27 [0.07, 2.47] | 1.03 [0.41, 1.64] |
| the middle third | 3.46 | 1.83 [0.88, 2.78] | 1.50 [0.49, 2.52] | 1.23 [0.67, 1.79] |
| the third with the highest | 4.34 | 2.60 [1.60, 3.59] | 2.29 [1.18, 3.40] | 1.73 [1.14, 2.32] |
| highest less lowest | 1.35 | 1.16 [0.57, 1.76] | 1.02 [0.33, 1.71] | 0.70 [0.38, 1.02] |

The order is BORNE OUT. The gap that the rule reads, the last number of the table, is above 0 in both halves of the years as well (0.43 and 0.96), though in the first half its interval reaches 0. By `around` the differences have about the size that is published, too: what is off is the level, by 1.6, 1.6 and 1.7 in the three thirds. That is why the README says by how much to lower σ, and does not give a factor, which would have to be 0.22 on σ − 1 in the lowest third and 0.48 in the highest.

A product's own σ can be read for 838 of 1,240. They go with the published ones at a rank correlation of 0.41 (0.35 to 0.47). About half of their spread is noise, so the true order would reach about 0.69. v0.15.0's order, which goes more closely with CEPII's elasticities, reaches 0.39 here, so it is no better (`analysis/sigma_order_own.R`, `docs/results/sigma_order_own.md`). Between the two halves of the years the products' own σ come back at 0.29, too weakly to be published in place of the estimator's.

**Other sources** do not settle the level. Changes in tariffs move trade by about 0.8% for 1% after a year and by about 2% after seven to ten ([Boehm, Levchenko and Pandalai-Nayar 2023](https://doi.org/10.1257/aer.20210225)). That is trade valued without the tariff, so with flat supply it is σ itself, and close to what is measured here. Differences in tariffs between countries give far more ([Fontagné, Guimbard and Orefice 2022](https://doi.org/10.1016/j.jinteco.2022.103593)): by class of product a median of 5.6 to 9.7 for σ − 1 (`docs/results/sigma_order_census.md`).

**What follows.** README and card give the measured level beside the published one. No σ at the measured level is released: by the rule that would take a clear reading over ten years as well, and over three the interval, 1.0 to 2.9, is wide for a column that would look exact.
