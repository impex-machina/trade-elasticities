# trade-elasticities/docs/methodology/

This directory holds the methodology of the pipeline: documents on what each stage
does and why, and the results of its validation on synthetic data. How each number and
file is made again is in [`../replication.md`](../replication.md).

The combined contents are the paper's evidence base. Three pillars:

1. **BACI HS4 empirical core** — production diagnostics on the 280,649-cell
   HS4 universe. The headline numbers (Stage-1 ok rate, σ and γ medians,
   row counts, SE coverage) are generated from the shipped run by
   `scripts/build_readme.R` into the repository README and change with every
   data release; this file does not restate them. The release history with
   each layer's pins is `docs/hf_dataset_card.md`.
2. **Synthetic recovery** — Tier 1+2 of `validate_liml.R` confirming
   HLIML's behavior on known data-generating processes
3. **SE calibration** — Monte Carlo validation of the Stage-2 `gamma_se`
   formula: since v0.7.4 the sandwich with the ridge in λ/γ² units
   (`pen_sandwich`), against three comparison forms, across five regimes
   (homoskedastic / heteroskedastic × λ, plus a production-shrinkage regime);
   the Stage-1 σ SEs are benchmarked separately by the exporter-cluster
   bootstrap (`bootstrap_se_summary.csv`, `bootstrap_se_cells.csv`)

**Which number varies by what, and what it is called.** The substitution
elasticity (σ) is one number per product; the demand elasticity an exporter faces
and the supply elasticity an importer faces (1/γ) are by importer, exporter and
product, the first through market shares alone. The table and the naming rule are
in the repository README, "What each number is, and what it varies by"; the
formulas in `stage2_country.md`, "The elasticities by pair".

## Methodology layer

- `beyond_infinity_correction.md` — the v0.7.0 correction to the Feenstra
  feasibility block: why a negative algebraic ω is the continuation past
  ω = +∞, how often the inherited clamp mis-assigned it (13.2% of the HS4
  universe), the constrained-optimum replacement, and its consequences for
  σ, ω, γ and inference (v0.7.1 edge SEs). Written as a paper section; the
  ledger entry is A8 in `stata_port_deviations.md`.
- `eq11_sign_correction.md` — why the x5/x6 coefficients of Soderbery's
  Eq. (11) as printed are sign-flipped against his own Eqs. (8)–(9), and the
  harness test that guards the corrected form.
- `sample_rule_decision.md` — the Stage-1 sample rule (the |Δ ln p| trim
  tested inside the Feenstra stage and not shipped): the A/B, the threshold
  curve and the decision.
- `v071_edge_se.md` — standard errors for constrained boundary optima (the
  HNCS sandwich projected onto the edge) and their calibration.
- `stata_port_deviations.md` — the ledger of every deliberate departure from
  the Grant & Soderbery Stata code.
- `validation_section_draft.md` — the draft validation section of the paper.
- `reference_papers.md` — the two papers the pipeline follows: links to the
  published articles, and which copies the notes here cite.

These documents describe the pipeline's structure and the choices in it.

| File | Coverage |
|------|----------|
| `stage1_liml.md` | Stage 1 (Grant-Soderbery 2024 HLIML): estimator, F-stat diagnostics, Stock-Yogo screening, status flags |
| `stage2_country.md` | Stage 2b (country γ with fixed σ + shrinkage): output schema, σ provenance, SE status breakdown, downstream filtering policy; the elasticities by pair; the level of γ, a supply curve per exporter, tried in its place, and why the main table has had no supply side since v0.17.0 |
| `stage2_derivation.md` | Symbolic derivation of the residual Jacobian and Gauss-Newton variance formula used for γ standard errors |

## Evidence

| File | Pillar | Coverage |
|------|--------|----------|
| `liml_validation.md`, `liml_validation_tier1a.csv`, `liml_validation_tier1b.csv`, `liml_validation_console.txt` | 2 | Tier 1 (synthetic σ/ω recovery on the parameter grid) and Tier 2 (closed-form sanity checks) |
| `se_calibration_mc_summary.csv`, `se_calibration_mc_per_param.csv` | 3 | the standard-error Monte Carlo |
| `bootstrap_se_summary.csv`, `bootstrap_se_cells.csv` | 3 | the exporter-cluster bootstrap of Stage 1's standard errors, on BACI |

## Reading order for a new reader

1. `stage1_liml.md` and `stage2_country.md` for what the pipeline does
2. `stage2_derivation.md` for the SE formula's mathematical basis
3. `liml_validation.md` for synthetic validation (pillar 2)
4. "Validation harness inventory" (below) for the scripts behind the evidence

## Validation harness inventory

The pillar-2 and -3 evidence documents are produced by capture
scripts in `validation/`. `Rscript analysis/master.R --rerun-pillars` runs them and puts
their tables into `data/derived/validation/`, which the analysis layer (see the repo-root
README's analysis section) consumes.

| Evidence document | Produced by | Wall time | Compute |
|---|---|---|---|
| `liml_validation.md` (+ `liml_validation_*.csv`, `liml_validation_console.txt`) | `validation/capture_liml_validation.R` | ~3 min | local |
| `se_calibration_mc_summary.csv` (+ `se_calibration_mc_per_param.csv`) | `validation/monte_carlo_se.R` | ~1 min | local |

Supporting scripts in `validation/`:

- `validate_liml.R` — main validation harness (Tiers 1a/1b/1c/2/3),
  including the 2026-05-20 verdict-logic and BACI column-detection patches.
- `synthetic_baci.R` (patch 0121) — a BACI-format directory (one CSV per
  year, HS6 lines) generated from Soderbery's model with known σ and γ, with
  `truth.rds` beside it. `tests/testthat/test-runner-e2e-smoke.R` runs
  `scripts/run_estimation.R`, `analysis/master.R` and `scripts/build_readme.R`
  on a small one; on a larger one the published estimates can be compared
  with the parameters that generated the data. `--uv-noise` (patch 0175) adds
  one-off error to every quantity and leaves the rest of the world unchanged;
  `add_one_off_error()` (patch 0176) copies a finished world with error of
  BACI's kind, large in some years and small in the others.
- `known_truth_stage2.R` (patch 0122) — runs the pipeline on synthetic worlds
  (seeds × shock scales) under five arms — shipped, λ = 0, the true σ at λ
  0.1 and 0, and empirical-Bayes σ (`R/sigma_eb.R`) — and compares the output
  with the truth: within-cell γ, cell-level γ, the import-side composite,
  `opt_tariff` and σ. Its readings R1–R3 are fixed in the script header.
  `--structures good,good_importer` (patch 0123) adds panels whose γ carries
  a good effect, or a good and an importer effect, and reading R4: whether
  the published γ and `opt_tariff` track differences between products, and
  between importers within a product.
  `analysis/sigma_eb_period_census.R` is the real-data counterpart for the
  EB σ: which σ built from 1995–2009 best predicts the 2010–2024 estimate,
  and the reverse.
- `known_truth_routing.R` (patch 0127) — reads the worlds that
  `known_truth_stage2.R` ran and measures Stage-1 σ accuracy by route
  (closed form, boundary search, Step-2 cascade), raw and as published; its
  reading decides whether the parked routing comparison earns a local A/B.
- `known_truth_uv_noise.R` (patch 0175) — the worlds of `synthetic_baci.R` with
  one-off error in quantities: what it does to the published σ, γ and
  `opt_tariff`, and what moments built from an annual change times a three-year
  change (`--stage2-moment-window 3`) do about it. Its rule is fixed in the
  script header; `analysis/moment_window_census.R` asks whether BACI's error is
  of that kind (`stage2_country.md`, "Noise in unit values"). `--gap-share`
  (patch 0176) thins the smallest exporters, to measure what the rows without
  four years in a row lose when they are imputed.
- `known_truth_product_ranking.R` (patch 0176) — do product medians still rank
  products when unit values carry error of BACI's kind, and what does the flag
  do to the ranking, in Stage 2 alone and with `--stage1-moment-window 3`? 36
  goods, 45 importers; the reading is in the script header.
  `analysis/stage1_prior_census.R` is the real-data counterpart for Stage 1:
  how much of its prior for a product is noise, from random halves of the
  importers.
- `known_truth_sigma_track.R` (patch 0177) — the worlds of the two harnesses
  above once more: the published γ beside a σ solved from the new moments
  (`--stage2-sigma-only`, `scripts/apply_sigma_track.R`), against the published
  table and against the new moments in all of Stage 2 (`stage2_country.md`,
  "Sigma on its own track"). Nothing is estimated for it, except the short
  σ run of `--run-sigma`.
- `known_truth_ridge_weight.R` (patch 0177) — the same worlds: the new moments
  in all of Stage 2 with both ridge weights at 0.3 of the published ones
  (`--shrinkage-lambda 0.03 --stage2a-lambda 0.015`), since the ridge pulls
  harder at a repaired σ; and the same with a Stage-1 prior as good as BACI's,
  since patch 0178 also at the balance BACI's 2% run has
  (`stage2_country.md`, "The ridge at a repaired σ").
- `known_truth_sigma_by_product.R` (patch 0178) — the same worlds, whose
  products do not differ in σ: how large the product differences are that the
  σ update finds all the same (`stage2_country.md`, "One σ, one per product, or
  one per cell?"). The question on BACI: `analysis/sigma_product_census.R`.
- `known_truth_sigma_target.R` (patch 0179) — three worlds whose products do
  differ in σ: one number, one per product and one per cell, during the
  estimation and set in the finished table (`stage2_country.md`, "One σ per
  product: the options").
- `known_truth_stage2_search.R` (patch 0180) — Stage 2's search in γ and in
  ln γ: one pass on identical inputs, in cells of about 10 and about 40
  exporters, and whole runs against the truth (`stage2_country.md`, "The search
  in ln gamma"). The same comparison on BACI: `analysis/stage2_search_census.R`.
- `known_truth_release.R` (patch 0182) — v0.16.0's settings from end to end in
  the worlds of `known_truth_sigma_target.R`, with error of BACI's kind and
  without it, beside v0.15.0's: the numbers of the README's *At known truth*
  (`stage2_country.md`, "The defaults since v0.16.0"). The harnesses above it
  run with `--defaults-of v0.15.0`, the configuration they were written for.
- `known_truth_direct_supply.R` (patch 0190) — γ from one regression per pair
  (`R/direct_supply.R`) beside the released configuration, on panels that keep
  the estimator's assumptions and on harder ones (`stage2_country.md`, "γ from one
  regression: a trial, not adopted"). On BACI: `analysis/direct_supply_trial.R`.
- `known_truth_price_response.R` (patch 0192) — does
  `analysis/price_response_census.R` read the level of supply right, on flat,
  middling, steep and shared supply (`stage2_country.md`, "The level of γ, seen from
  outside")?
- `known_truth_flat_supply.R` (patch 0193) — what the released configuration makes
  of nearly flat supply: γ comes out far too high, σ comes out right, on panels
  whose prices and sales mirror each other as BACI's do not.
- `known_truth_exporter_supply.R` (patch 0194) — one supply curve per exporter: can
  `analysis/exporter_supply_census.R` tell it from a curve per pair and measure it,
  and are the tariffs built on it (`R/exporter_supply.R`) right (`stage2_country.md`,
  "One supply curve per exporter")? Yes to all three; but on BACI the curve is nearly
  flat (`../results/exporter_supply_census_v0161.md`).
- `known_truth_sigma_level.R` (patch 0197) — panels whose prices and sales move as
  BACI's do, at three levels of the true σ: what the released settings return, and
  whether `analysis/sigma_exporter_prices_census.R`, which reads σ from what happens
  to all of an exporter's products at once, finds its level and the products' order
  (`stage2_country.md`, "The level of σ, seen from outside"). It does; on BACI the
  published level is too high over three years and the order is borne out
  (`../results/sigma_exporter_prices_census_v0170.md`).
- `../../analysis/sigma_order_own.R` (patch 0198) — the published order of products
  and v0.15.0's, each against the products' own σ from that measurement.
- `known_truth_long_run.R` (patch 0205) — σ lowered to the level that changes in tariffs
  show after ten years, on more panels like those of `known_truth_sigma_level.R`: how much
  nearer to the truth it comes, and whether the differences between products are worth
  keeping. That could not be shown at every level of σ, so there is no table of lowered
  σ (`stage2_country.md`, "The level of σ, seen from outside").
- `known_truth_sigma_pooled.R` (patch 0201) — σ solved once per product or HS6
  line, from the moments of all its markets added up, beside the released settings,
  on panels that move as BACI does and on one that keeps the estimator's
  assumptions; and whether it can be seen that the HS6 lines of a heading differ in
  σ. On BACI: `../../analysis/sigma_line_census.R`, which reads UNCLEAR, so there is no
  table by line (`../results/sigma_line_census_v0170.md`; `../next_session_queue.md`, (l)).
- `../../scripts/demand_by_year.R` (patch 0201) — `demand_elasticity` with each year's
  own import share, one file a year, beside the main table; nothing is estimated, so the
  files are not published (`../results/demand_by_year.md`; `../next_session_queue.md`, (m)).
- `../../analysis/sigma_cepii_check.R` (patch 0181) — products' σ against CEPII's
  tariff-based elasticities: whether what differs between products can be read as
  substitution (`../next_session_queue.md`, (e), step 13).
- `routing_ab.R` (patch 0129) — that A/B, from the tables as they are: every
  cell routed past an inadmissible closed form carries its boundary optimum in
  the `*_hliml_bd` columns, so Step 2's σ and the boundary σ are compared at
  known truth, on the 1995–2009 / 2010–2024 Stage-1 windows, and on the
  shipped Stage 1 (the fallback σ after a switch).

Two experiment flags (patch 0132; defaults are every release's) are measured
locally before any re-estimation: `--stage2-ridge-scale cell` with
`--stage2-ridge-tau2` (Stage 2b's data term in units of its own noise, so the
ridge no longer scales with a cell's price volatility, and λ becomes the prior
precision 1/τ²; reading R5 of `known_truth_stage2.R` on its `ridge_*` arms)
and `--stage1-reference-rule stable` (a reference without unit-value jumps,
within two years of the longest series; `analysis/reference_rule_census.R` on
the 1995–2009 / 2010–2024 Stage-1 windows).

`analysis/ridge_tau2_eb.R` (patch 0133) calibrates τ² for
`--stage2-ridge-scale cell` by empirical Bayes: the covariance of two halves'
deviations from the product prior, corrected for each row's data share,
estimates the variance of the recoverable signal. The halves are alternate
four-year blocks (`--t-parity block-a / block-b`), not odd and even years:
under odd / even every level year -- and its unit-value measurement error --
enters both halves, which the earlier split-half reliability figures share. Reading R6 of
`known_truth_stage2.R` checks the estimator at known truth before it is used on
real data; `--mode check` compares real halves re-estimated at that τ² with
the shipped halves.

`analysis/tariff_weight_census.R` (patch 0138) asks how much a cell's
`opt_tariff` would move if exporters were weighted by their total customs value
over their panel years instead of their mean annual value (`avg_trade`), from
the raw cache and the published table, with the published tariff reproduced
first as a check.

`analysis/product_summary.R` (patch 0127) builds the product-level (HS4)
companion table from the Stage-2b table -- median γ and median `opt_tariff`
per product with intervals from a bootstrap over importers, the product's σ
and the share of its cells with their own σ -- and measures its
reproducibility across products on the 2% subsample's odd/even halves and
period windows before it is published.

### Running the suite

All scripts assume the working directory is the repo root. The harness
requires `R/liml_estimator.R` and `R/feen94_het_baci.R` plus `data.table`.
Typical laptop wall times: Tier 1+2 ~5 min, the standard-error Monte Carlo ~1 min.

## Earlier states of this directory

Comparisons between runs of earlier releases, copies of the validation results by date and
the descriptions of the runs of May 2026 were taken out in patch 0204, with the records that
nothing rests on any more. All of it is in the tag `v0.17.0`:
`git show v0.17.0:docs/methodology/NAME`. Responses to reviewers and further robustness
checks go to `supplementary/`.
