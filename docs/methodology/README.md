# trade-elasticities/docs/methodology/

This directory holds the methodology and parity-verification documentation
for the refactored heterogeneous trade elasticities pipeline. It has two
layers: **methodology** documents describing what each stage of the
pipeline does and why, and **evidence** documents proving the pipeline
behaves as advertised on synthetic and real BACI data.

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
   bootstrap (`bootstrap_se_summary.csv`, dated `bootstrap_se_cells_*.csv`)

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
They were re-homed from the pre-refactor working directory during the
2026-05 refactor, with path references updated for the new repository
layout.

| File | Coverage |
|------|----------|
| `stage1_liml.md` | Stage 1 (Grant-Soderbery 2024 HLIML): estimator, F-stat diagnostics, Stock-Yogo screening, status flags |
| `stage2_country.md` | Stage 2b (country γ with fixed σ + shrinkage): output schema, σ provenance, SE status breakdown, downstream filtering policy; the elasticities by pair; the level of γ, a supply curve per exporter, tried in its place, and why the main table has had no supply side since v0.17.0 |
| `stage2_derivation.md` | Symbolic derivation of the residual Jacobian and Gauss-Newton variance formula used for γ standard errors |
| `sigma_gamma_ridge.md` | σ–γ identification ridge diagnostic: IPW-weighted analysis on the LIML-only subsample |

## Evidence / parity verification layer

These documents capture the 2026-05-19/20 sprint that established
empirical and synthetic validity of the refactored pipeline against the
legacy run and against ground truth.

| File | Pillar | Coverage |
|------|--------|----------|
| `stage1_README.md` | 1 | Stage 1 production output schema, S3 location, downstream consumption |
| `liml_validation.md` | 2 | Tier 1 (synthetic σ/ω recovery on the parameter grid) and Tier 2 (closed-form sanity checks) results |

## Companion data files

Per-document supporting CSVs and console captures live alongside the
markdown:

- `liml_validation_tier1a.csv`, `liml_validation_tier1b.csv`,
  `liml_validation_console.txt` — Tier 1+2 detail
- `se_calibration_mc_summary.csv`, `se_calibration_mc_per_param.csv`,
  `se_calibration_mc_run.log` — SE Monte Carlo detail (the run log is
  large and lives locally only; CSVs cover all reported numbers)

The non-PDF artifacts mirror to S3 at
`s3://trade-elast-baci-hs92-v202601-hs4/refactored_run_20260519/validation/`
(see "Validation harness inventory" below).

## Reading order for a new reader

1. `stage1_liml.md` and `stage2_country.md` for what the pipeline does
2. `stage2_derivation.md` for the SE formula's mathematical basis
3. `stage1_README.md` for the production output schema (pillar 1)
4. `liml_validation.md` for synthetic validation (pillar 2)
5. `sigma_gamma_ridge.md` for the identification-ridge diagnostic
6. "Validation harness inventory" (below) for the scripts that produce
   the evidence docs and the S3 mirror spec

The SE calibration (pillar 3) is summarized in the
`se_calibration_mc_summary.csv` companion file and in the "Validation
harness inventory" section below; the underlying script is
`validation/monte_carlo_se.R`. The run-to-run record of the pipeline's
releases is the `vXXX_vYYY_compare_runs.md` series in this directory; the
dataset card (`docs/hf_dataset_card.md`) is the release history.

## Validation harness inventory

The pillar-2 and -3 evidence documents are produced by capture
scripts in `validation/`. Re-running these populates
`data/derived/validation/`, which the analysis layer (see the repo-root
README's analysis section) consumes.

| Evidence document | Produced by | Wall time | Compute |
|---|---|---|---|
| `liml_validation.md` (+ `liml_validation_*.csv`, `liml_validation_console.txt`) | `validation/capture_liml_validation.R` | ~3 min | local |
| `se_calibration_mc_summary.csv` (+ `se_calibration_mc_per_param.csv`) | `validation/monte_carlo_se.R` | ~10 min | local |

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
- `known_truth_sigma_pooled.R` (patch 0201) — σ solved once per product or HS6
  line, from the moments of all its markets added up, beside the released settings,
  on panels that move as BACI does and on one that keeps the estimator's
  assumptions; and whether it can be seen that the HS6 lines of a heading differ in
  σ. On BACI: `../../analysis/sigma_line_census.R` (`../next_session_queue.md`, (l)).
- `../../scripts/demand_by_year.R` (patch 0201) — `demand_elasticity` with each year's
  own import share, one file a year, beside the main table; nothing is estimated
  (`../next_session_queue.md`, (m)).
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

The historical patch script `patch_tier1_tier2_verdicts.R` (applied the
2026-05-20 verdict edits to `validate_liml.R`) is retained locally for
provenance, not for re-application; the current `validate_liml.R` is the
post-patch version.

### S3 mirror

The non-PDF evidence artifacts and the harness scripts are mirrored for
archival at
`s3://trade-elast-baci-hs92-v202601-hs4/refactored_run_20260519/validation/`.
The local canonical copies live in this repository (`docs/methodology/`
for the evidence docs, `validation/` for the scripts). The S3 mirror is
for archival only: the bucket is private. It also holds the PDFs of the two
reference papers ([`reference_papers.md`](reference_papers.md)). Pillar 1
(BACI HS4 empirical core) is not a standalone file in the mirror; its
production output lives at
`refactored_run_20260519/stage1/baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds`
and is summarized inline in `stage1_README.md`.

### Running the suite

All scripts assume the working directory is the repo root. The harness
requires `R/liml_estimator.R` and `R/feen94_het_baci.R` plus `data.table`.
Typical laptop wall times: Tier 1+2 ~3 min, the standard-error Monte Carlo ~10 min.

## Provenance and updates

Methodology-layer documents were re-homed from the pre-refactor working
directory during the 2026-05 refactor sprint (2026-05-14/15).
Evidence/parity-layer documents were authored during the 2026-05-19/20
parity-verification sprint. This index was created during the 2026-05-20
N+3 archival session to make the directory navigable as a unit.

The evidence documents in this directory (`stage1_README.md`,
`liml_validation.md`) are the
canonical record of the validation campaigns that backed the paper's
methodology. Their content is frozen at paper submission; we treat them
as primary evidence, not living documentation.

Post-submission updates (e.g., responses to reviewer comments, additional
robustness checks) are added under `docs/methodology/supplementary/`
rather than by editing the frozen documents.

*Last updated: 2026-12-26 (patch 0184): the PDFs of the two reference papers
moved from the repository to the private S3 bucket (`reference_papers.md`).
Earlier — 2026-10-15 (patch 0116): Pillar 3 described as the shipped
sandwich form across five regimes (it still read "penalized Gauss-Newton …
four regimes"), the Stage-1 bootstrap benchmark and five methodology
documents added to the index. Earlier — 2026-09-21 (patch 0053): headline numbers removed from this
file in favour of the data-driven README; the v0.6.x–v0.7.x estimator
changes (closed-form HLIML, boundary routing, negative-ω rejection, edge
SEs) are documented in `stage1_liml.md`, `stata_port_deviations.md`
(A5–A8) and the `v0xx_v0yy` comparison docs in this directory. Earlier —
2026-05-26: Pillar 4 (HLIML-vs-Feenstra-GMM, Tier 4) cut from scope per
slim-down Decision 1 (research goal is comparison against Soderbery's
published dataset, not estimator self-comparison); the Tier-4 capture and
adjust scripts removed and the evidence base reduced to three pillars. The
`tier4_comp*.csv` / `tier4_console.txt` files still under `docs/results/`
are retained as frozen artefacts of that cut analysis and are not part of
the evidence base. Stage 2a/2b parity reports (stage2a_parity.md, stage2b_parity.md) also removed: refactor verification was internal-only, structural-parity finding retained inline in refactor_history.md; two inaccurate "SE calibration in stage2b_parity" references corrected to point at se_calibration_mc_summary.csv. Earlier — 2026-05-22 (N+8): evidence docs renamed
to canonical undated names; Grant & Soderbery (2024) PDF moved to
`inst/`; `validation_README.md` absorbed here; frozen-at-submission
stipulation added.*