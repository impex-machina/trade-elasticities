# trade-elasticities

Trade elasticities by HS4 product, importer and exporter, estimated from
CEPII BACI HS92 V202601 trade data (1995–2024),
following Soderbery (2018) with the Grant & Soderbery (2024) HLIML
estimator for Stage 1.

**Status:** Pre-publication. Outputs reproducible from this repo.

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Data: CC BY 4.0](https://img.shields.io/badge/data-CC%20BY%204.0-lightgrey.svg)](#license)
[![Dataset on HuggingFace](https://img.shields.io/badge/HuggingFace-Dataset-yellow)](https://huggingface.co/datasets/impex-machina/trade-elasticities)
[![Build](https://github.com/impex-machina/trade-elasticities/actions/workflows/test.yml/badge.svg)](https://github.com/impex-machina/trade-elasticities/actions)

## What each number is, and what it varies by

The main table has one row per importer, exporter and product, but not every
number in it differs from row to row. Its first columns are the pair, the product
and these four:

| Measure | Column | One value per | What it says |
|---|---|---|---|
| **Substitution elasticity**, σ | `substitution_elasticity` | **product** | How readily buyers switch between the exporters of a product when their prices change. The same number for every importer and every exporter. Often called the import-demand elasticity, but it is not what a single exporter faces: that is the next row. |
| **Demand elasticity an exporter faces** | `demand_elasticity` | **importer × exporter × product** | By how many percent the importer buys less from this exporter when its price rises by 1%. It is σ − (σ − 1) × `import_share`, the exporter's share of the importer's imports of the product. Within a product it differs **only because the shares do**: nothing on the demand side is estimated for a pair. |
| **Supply elasticity an importer faces**, 1/γ | `supply_elasticity` | **importer × exporter × product** | By how many percent this exporter ships more to the importer when the price it gets rises by 1%. Papers mostly report the inverse export supply elasticity instead: that is `gamma`. Estimated for the pair on {{format_pct(req(r$stage2b$se_status, "total") - req(r$stage2b$se_status, "tier3_prior"), req(r$stage2b$se_status, "total"))}} of rows, most of them pulled strongly toward the product's value; the other {{format_pct(req(r$stage2b$se_status, "tier3_prior"), req(r$stage2b$se_status, "total"))}}, with {{format_prop_pct(as.numeric(req(req(r$stage2b, "imputed"), "trade_share")))}} of trade, carry the product's value itself. |
| **Optimal tariff** | `opt_tariff` | **importer × product** | What σ and the γ of the importer's exporters imply together. |

**Who faces what.** Demand is the importer's own behavior: the exporter faces it,
the importer does not. Supply is the exporter's own behavior: the importer faces
it, the exporter does not.

- *Demand* is made of σ and a market share, so it changes when the share does.
  For a product from all its exporters together, an importer's demand has an
  elasticity of 1. That is an assumption, not an estimate: the model fixes what
  the importer spends on each imported product.
- *Supply* is made of γ alone: one number for the whole period, whatever the
  market share. The less elastic it is, the more market power the importer has:
  buying less brings the price down, which is what the optimal tariff is built on.
  For a product from all its exporters together, what an importer faces is in
  `opt_tariff`, an average of their γ: 1 / `opt_tariff` can be read as that supply
  elasticity. Here too there is an assumption: every pair has a supply curve of
  its own, so what an exporter ships to one importer does not depend on what it
  ships to the others.

For a tariff the two assumptions mean this. Buyers who switch to other exporters
(trade diversion) are in the model, through σ. Buyers who switch to home
production, and exports redirected to third markets (trade deflection), are not.

**How the columns are named.** The names keep the measures apart:

- A name that ends in `_elasticity` is a result, and all three are read alike: by
  how many percent a quantity changes when a price changes by 1%, as a positive
  number.
- `sigma` and `gamma` are the model's parameters, kept for its equations and for
  code written for earlier releases. `sigma` is the substitution elasticity.
  `gamma` is the *inverse* supply elasticity: by how many percent this exporter's
  price rises when the importer buys 1% more from it. That is a response of the
  price, not of the quantity, and it runs the other way: a large γ means that
  supply hardly responds.
- A name that begins with `sigma_` or `gamma_` is an ingredient or a diagnostic of
  those two, never another elasticity to use.
- A table without an `_elasticity` column (Stages 1 and 2a) holds ingredients only.
  Its `sigma`, one per importer and product in the Stage-1 file, is where the
  estimation starts, not a result.

For one importer and one exporter use `demand_elasticity` and
`supply_elasticity`. Read a difference in demand between two exporters of a
product as a difference in market share, and do not read a difference in supply
between them as information about those exporters: the estimates support
comparisons between products ([Known limitations](#known-limitations)).
Soderbery (2018) has one σ per importer and product; here it is one per product,
because what a single importer adds to it does not come back in other years. The
formulas are in
[`docs/methodology/stage2_country.md`](docs/methodology/stage2_country.md),
"The elasticities by pair".

## Overview

This repository contains the production code behind these numbers. It implements
a three-stage pipeline on BACI trade data:

- **Stage 1** — Heteroskedastic LIML estimation of a first σ per (importer, HS4),
  following Grant & Soderbery (2024). It is not the published one (last item).
- **Stage 2a** — Regional γ with fixed σ and light shrinkage (λ = 0.0085) toward
  good-level priors built from the Stage-1 ω.
- **Stage 2b** — Country-level γ with fixed σ, a log-ridge pull (λ = 0.017) toward
  good-level priors built from the Stage 2a estimates, and sandwich standard
  errors.
- **σ, solved again** — {{overview_sigma_text(r$stage2b)}}

Since v0.16.0 the second moments behind Stage 2 and the new σ are products of an
annual change and the three-year change around it. BACI's quantities behave as if
they carried one-off errors, and the square of an annual change counts such an
error twice; these products are free of it
([`docs/methodology/stage2_country.md`](docs/methodology/stage2_country.md),
"Noise in unit values").

Outputs cover {{format_int(req(r$stage1, "n_products"))}} HS4 products across {{req(r$stage2b, "n_importers")}} importers and {{req(r$stage2b, "n_exporters")}} exporters,
producing {{format_int(req(r$stage2b, "n_cells"))}} (importer, exporter, HS4) rows of γ:
{{format_int(req(r$stage2b$se_status, "total") - req(r$stage2b$se_status, "tier3_prior"))}} estimated cell by cell
({{format_pct(req(r$stage2b$se_status, "ok"), req(r$stage2b$se_status, "total"))}} of all rows with a clean standard error) and
{{format_int(req(r$stage2b$se_status, "tier3_prior"))}} set to the good-level prior, with no standard error (Tier 3, and the reference row of a cell whose other exporters are all Tier 3). Stage 1 attempts σ estimation on {{format_int(req(r$stage1, "n_cells"))}} (importer, HS4)
cells across {{req(r$stage1, "n_importers")}} importers, returning an estimate for
{{format_int(req(r$stage1$status_breakdown, "ok"))}} of them{{asymmetry_phrase(req(r$stage2b, "n_importers_asymmetry_vs_stage1"))}}.{{release_truth_overview(KTR)}}

The accompanying paper is in preparation; this repo will be the reference
replication artifact when it is submitted.

## Citation

If you use these elasticities or this code in your work, please cite:

> [Paper citation placeholder — to be updated upon submission]
> Trade elasticities (BACI HS92 V202601, HS4) [Dataset, 2026].
> https://huggingface.co/datasets/impex-machina/trade-elasticities

and the underlying source data:

> Gaulier, Guillaume and Soledad Zignago (2010), "BACI: International
> Trade Database at the Product-Level. The 1994–2007 Version." CEPII
> Working Paper, N°2010-23.

## What you can do with this repo

| If you want to ... | Do this | Wall time |
|---|---|---|
| Read the methodology and analytic choices | [`docs/methodology/README.md`](docs/methodology/README.md) | — |
| Reproduce paper figures and tables from published outputs | `Rscript scripts/download_outputs.R` → `Rscript analysis/master.R` | ~30 min |
| Re-run the validation pillars (synthetic recovery, SE Monte Carlo) | `Rscript analysis/master.R --rerun-pillars` | ~1 hour |
| Re-run the full estimation pipeline from BACI raw → outputs | Download BACI from CEPII, then `Rscript scripts/run_estimation.R --data <dir>` | r7a.16xlarge, 1 to 1½ hours |

## Quick start (figure reproducer)

The fastest path: clone, restore the environment, download published
outputs, make figures. Expect ~30 minutes wall time, most of it the
output download.

```bash
# 1. Clone the repo
git clone https://github.com/impex-machina/trade-elasticities.git
cd trade-elasticities

# 2. Restore the R environment (installs all pinned packages from renv.lock)
R --no-save -e "renv::restore()"

# 3. Download published outputs from HuggingFace into data/derived/
Rscript scripts/download_outputs.R

# 4. Reproduce the paper figures and tables
Rscript analysis/master.R
```

Outputs are written to `analysis/figures/*.pdf` and
`analysis/figures/tables/*.csv`, with a run log at
`analysis/figures/run_log.txt`.

If `renv::restore()` fails (most often on Linux for want of a system
library, or anywhere for want of a C++ toolchain), see
[Replication setup](#replication-setup) below.

## A worked example

The core output is the Stage 2b country-level table. Each row is one
importer, exporter and HS4 product, with the product's substitution elasticity,
the demand elasticity the exporter faces there, the supply elasticity the importer
faces from it, and what they were made from (defined above and below). To load it
and read the first rows:

```r
s2b <- readRDS("data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds")
nrow(s2b)            # {{req(r$stage2b, "n_cells") + req(r$stage2b, "n_trim_flagged")}}: published rows + rows the tail trim flagged
s2b <- s2b[is.na(s2b$trim_reason), ]   # keep the published rows (`trim_reason` below)
nrow(s2b)            # {{req(r$stage2b, "n_cells")}}
head(s2b[, c("importer", "exporter", "good", "substitution_elasticity",
             "demand_elasticity", "supply_elasticity", "opt_tariff", "tier")], 5)
```

Columns:

| Column | Meaning |
|---|---|
| `importer`, `exporter` | Numeric country codes (BACI/COMTRADE convention). |
| `good` | **HS4 product code, stored as a character string with leading zeros** (e.g. `"0302"`, not `302`). Read it as character; coercing to integer drops the leading zero and silently mismatches chapters 01–09. |
| `substitution_elasticity` | Since v0.16.1. **The substitution elasticity between the exporters of the product**, one number per product: the model's σ under a name that says what it is. The same value as `sigma`, where its estimation is described. |
| `demand_elasticity` | {{demand_row_text(ELC)}} |
| `supply_elasticity` | {{supply_row_text(ELC)}} |
| `import_share` | Since v0.16.1. The exporter's share of the importer's imports of the product: its value in BACI summed over 1995–2024, over that of all exporters (flows with a recorded quantity, the data the estimation starts from). Exporters without a row in this table count in the total. For the elasticity in a single year put that year's share into the formula of `demand_elasticity`. |
| `sigma` | {{sigma_row_text(r$stage2b, SPC, KTR, CEPII, UVT)}} |
| `gamma` | **Inverse export-supply elasticity** for the (importer, exporter, product) cell — the headline estimate, Soderbery's γ: by how many percent the exporter's price rises when the importer buys 1% more from it. Lower-bounded near 0 by the optimizer and **unbounded above**; the most extreme 0.5% at each end are flagged in `trim_reason` and belong to no statistic in this README. γ is the *inverse* of an elasticity: the supply elasticity is 1 / γ, in `supply_elasticity` (median ≈ {{format_num(req(r$stage2b, "elast_median"))}}). Small γ means near-perfectly-elastic supply; large γ means strong importer market power. Most rows are shrunk toward a good-level prior — median `gamma_shrink_wt` {{format_num(req(SHRINK$data$q1$shrink_wt, "p50"))}}, trade-weighted data share {{format_num(req(SHRINK$data$q1, "implied_data_share_trade_weighted"))}}{{stale_note(SHRINK)}}; see Known limitations. |
| `gamma_se` | Sampling standard error of the shrinkage estimator for `gamma` (sandwich form `s² A⁻¹ J'WJ A⁻¹`, `A = J'WJ + λ/γ²`), with σ held at `sigma_used_for_gamma`. Read it together with `gamma_shrink_wt`: near 1, the estimate is mostly the good-level prior and a small `gamma_se` reflects that stability, not information about γ. |
| `gamma_shrink_wt` | The ridge's share of the curvature at the optimum: 0 = the row's γ rests on the data alone, 1 = on the good-level prior alone. `NA` where `gamma_se_status` is `tier3_prior`, `non_converged` or `insufficient_df`; a row at one of γ's extremes (`boundary`, `plateau`) has a weight although it has no standard error.{{shrink_wt_text(TRIMC)}} |
| `gamma_se_status` | `"ok"` when the SE is usable. Otherwise `tier3_prior` (the row is the good-level prior; no SE), `non_converged` (the cell's optimizer did not converge; no SE), `boundary` (γ < 0.01) or `plateau` (γ > 5) — no SE is computed at either extreme —, or `insufficient_df`, `singular`, `negative_diag` or `not_computed` (the variance could not be formed). |
| `gamma_se_total`, `sigma_robust`, `sigma_se`, `dgamma_dsigma` | The standard error with Stage 1's uncertainty about σ passed through, `sqrt(gamma_se² + (∂γ/∂σ · sigma_se)²)`, its two ingredients, and the flag that says whether it can be used. {{sigma_se_columns_text(r$stage2b)}} |
| `gamma_exposure` | Number of moment rows that involve the row's γ: for a non-reference exporter `1` (its import row, Eq. (10)) or `2` (its import row and its export row, Eq. (11)); for the reference exporter the number of import rows in the cell (one per other estimated exporter), plus one where it has an export row of its own. Tier-2 rows carry `1`; a Tier-1 row with `1` is one whose export moment could not be built and is identified from the import side like a Tier-2 row; `NA` on the rows set to the prior and where the optimizer did not converge. |
| `ref_exporter` | Reference exporter used in the supply system. |
| `tier` | Estimator-provenance tier of the row's exporter: `0` the cell's reference exporter, `1` dense (import + export moments; at least 3 usable changes in common with the reference exporter in this market and at least 2 other destinations for the good), `2` moderate (import moments only, shrunk; at least 3 such changes), `3` sparse (fewer; assigned the good-level prior; `convergence` = -1). Since v0.16.0 a change is usable where both exporters traded in the four consecutive years around it. {{imputed_sentence(r$stage2b)}} In a cell where every non-reference exporter is Tier 3 the reference row is imputed too and also carries `convergence` = -1. |
| `convergence`, `obj_value` | Optimizer convergence code and objective value. |
| `opt_tariff`, `opt_tariff_all` | Implied optimal tariff derived from (σ, γ): Soderbery's heterogeneous-exporter optimal-tariff statistic, a trade-weighted aggregate of γ across the cell's exporters (weights ∝ trade / (1 + γσ), trade being the pair's mean annual customs value over its years in the estimation panel, so a sporadic exporter weighs as much as a persistent one with the same annual value), **constant within an (importer, product) cell**, at the published σ and over the published rows. `opt_tariff` aggregates directly estimated exporters (tiers 0-2) only; `opt_tariff_all` includes Tier-3 imputations. Downstream of the estimates — treat as derived, not primary — and collapsing toward zero where supply identification floors ω (see Known limitations). |
| `opt_tariff_total` | The same statistic with each exporter weighted by `total_trade` instead of its mean annual value, so an exporter that traded heavily for a few years weighs less than one that traded steadily for decades -- the average import share over the period, with the years an exporter is absent counted as zero.{{tariff_total_sentence(r$stage2b)}} Constant within a cell, over the same directly estimated rows as `opt_tariff`, and `NA` where it is. |
| `avg_trade`, `total_trade` | The pair's mean and total customs value over its observations in the Stage-2 estimation panel (the weights of `opt_tariff` and `opt_tariff_total`). That panel is the differenced one: a pair's observation is a year whose previous calendar year it also traded, so the first year of each consecutive run is not counted, and the years the \|Δ ln p\| ≥ 2 unit-value trim removed are not either -- a pair that trades every year of 1995–2024 contributes 29 values, not 30, and `total_trade` is not the pair's total trade over the period. Their ratio is the pair's number of panel observations. |
| `gamma_v_resid` | {{gamma_v_resid_text(r$stage2b, SUSC_FULL, SETTLE)}} |
| `trim_reason` | `NA` on every published row. The rows the Stage-2 tail trim took out stay in the table with their reason here: `gamma_lo` and `gamma_hi` (the lowest and highest 0.5% of γ) and `na_sigma_or_gamma`; every statistic in this README, the summary and the product table reads the published rows only — **filter `is.na(trim_reason)` before use**.{{trim_cells_text(TRIMC)}} |
| `sigma_source` | Where the row's `sigma` comes from. {{sigma_source_text(r$stage2b)}} |
| `sigma_used_for_gamma` | Since v0.16.0, there under the name `sigma_gamma`. The σ the row's γ was estimated at: the common level, {{su_num(r$stage2b, "level_sigma")}}, on every row. `gamma` and `gamma_se` go with this σ, `sigma` and the tariffs with the product's.{{gamma_level_text(r$stage2b)}} Estimating γ at the products' own σ would carry their noise into it: at known truth the products then rank worse (`docs/results/known_truth_sigma_target.md`). |
| `sigma_update` | The σ solved for the row's own cell: the minimiser of the import-block objective over σ at the estimated γ, before it is pooled over the product's importers. `NA` where the minimum lies at the cap or the floor and where the cell has no estimated exporter to solve it from. A single cell's value does not carry over from one period to another (the `sigma` row); it is here to rebuild the product's σ, or another average, from. Constant within an `importer × good` cell. |
| `sigma_stage1` | The σ the cell carried into the update: its Stage-1 σ, or the median of the usable Stage-1 estimates (≈ 2.47) where Stage 1 gave none. Constant within an `importer × good` cell. |
| `sigma_source_stage1` | Where `sigma_stage1` comes from: `estimated`, or `fallback_no_estimate`, `fallback_sigma_edge`, `fallback_sigma_pole` (no converged Stage-1 σ > 1, a Stage-1 σ on an edge of the (σ, ω) box, or within one standard error of the pole at σ = 1). |

A reader reproducing the headline numbers should find a median σ of {{format_num(req(r$stage2b, "sigma_median"))}} over the rows, on
the canonical {{format_int(req(r$stage1, "n_products"))}}-product universe. `analysis/master.R` prints it
as it runs (`analysis/01_pillar1_empirical_overview.R`).{{product_table_text(PS, PW, SPC, r$stage2b)}}

### Parquet copies (since v0.11.2)

Every main table also ships as Parquet beside its `.rds` file -- `stage2b/…_fixed_sigma.parquet`, `stage1/…_feenstra_sigma.parquet`, `stage2a/…_regional_hs4_fixed_sigma.parquet` and `product/…_product_summary.parquet` -- written from the published files by `scripts/export_parquet.R` and checked value for value against them. `good` is a string there (HS4 with its leading zero). In Python:

```python
import pandas as pd
base = "hf://datasets/impex-machina/trade-elasticities@{{release_tag}}/"
products = pd.read_parquet(base + "product/baci_hs92_v202601_elast_hs4_product_summary.parquet")
cars = pd.read_parquet(base + "stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.parquet",
                       filters=[("good", "==", "8703")])
```

The same paths work in DuckDB (`SELECT * FROM 'hf://datasets/impex-machina/trade-elasticities@{{release_tag}}/…'`), Polars and R's arrow or nanoparquet packages. The `.rds` files stay the canonical copies; the Hugging Face dataset viewer opens on the product-level table.

## Repository structure

```
trade-elasticities/
├── R/                 # estimation library (HLIML, Stage 2 solvers, SEs, CLI)
├── scripts/           # entry points: run_estimation.R, download_outputs.R, build_readme.R, refresh_table_censuses.R
├── analysis/          # master.R + 7 numbered pillar scripts (figures/tables)
├── validation/        # synthetic-recovery and SE Monte Carlo harnesses
├── tests/             # testthat suite
├── data/
│   ├── raw/           # BACI input (gitignored; not redistributed)
│   ├── derived/       # published outputs (downloaded from HF; gitignored)
│   └── manifest.csv   # the {{manifest_n_files}} published data files, with SHA-256 checksums
├── docs/methodology/  # methodology write-up + three-pillar evidence base
├── inst/              # one-off verification scripts, kept for the record
├── results/           # generated summary JSONs feeding the README build
├── renv.lock          # pinned package versions
├── README.template.md # README source; do not edit README.md directly
└── README.md          # GENERATED from README.template.md + results/*.json
```

Results and notes written before patch 0185 quote commit hashes from before the
history was rewritten; [`docs/commit_map.md`](docs/commit_map.md) says why and
translates them.

## Methodology

For the full methodology and the three-pillar evidence base, see
[`docs/methodology/README.md`](docs/methodology/README.md), which indexes:

- **Pillar 1** — BACI HS4 empirical core (Stage 1 / 2a / 2b production).
- **Pillar 2** — Synthetic recovery validation (Tier 1 of `validate_liml.R`).
- **Pillar 3** — SE calibration Monte Carlo.
- **Stage-2 structural-DGP harness** (`validation/stage2_structural_dgp.R`)
  — the moment-identity check that guards the Eq. (10)/(11) coefficients
  against the paper's reduced-form supply and demand curves, Eqs. (5)–(6)
  and (8)–(9): {{dgp_harness_line(r$stage2_dgp)}}

The `analysis/` scripts regenerate every paper figure and table from the
published outputs; pass `--rerun-pillars` to regenerate the validation
inputs from the harnesses in `validation/` rather than reading the
published CSVs.

## Replication setup

This section is for readers re-running the **full pipeline from raw BACI
data**. Skip it if you only want to reproduce figures from published
outputs (use the [Quick start](#quick-start-figure-reproducer)).

<details>
<summary><b>System requirements</b></summary>

- **R** 4.5 or newer (tested on R 4.6.0 local, R 4.5.3 on the production
  AMI). Package versions are pinned in `renv.lock`, together with the dated
  CRAN snapshots they come from; `renv::restore()` reproduces them.
- **A C++ toolchain** is required to build `Rcpp` and a few other packages
  from source if no binary is available: Rtools on Windows, `build-essential`
  on Debian/Ubuntu, Xcode command-line tools on macOS.
- **Linux system libraries.** On a fresh Ubuntu box, `renv::restore()` may
  need development headers for packages that compile from source. If a
  package fails to build, install the matching `-dev` package and retry
  (commonly `libssl-dev`, `libxml2-dev`, `libcurl4-openssl-dev`).
</details>

<details>
<summary><b>Hardware (full pipeline)</b></summary>

Stage 1 is memory-bound. The production run uses an AWS `r7a.16xlarge`
(512 GB RAM): the master process holds a ~30 GB working copy of the trade
data and then forks across worker cores, so a 128 GB instance is not
sufficient. Stages 2a/2b are lighter. The figure-reproducer path
(`download_outputs.R` → `master.R`) runs comfortably on a laptop; only a
from-raw re-estimation needs the large instance.
</details>

<details>
<summary><b>Getting BACI</b></summary>

BACI raw data is **not** redistributed here or on HuggingFace. Download
BACI HS92 V202601 from [CEPII](http://www.cepii.fr/CEPII/en/bdd_modele/bdd_modele_item.asp?id=37)
and point the runner at it:

```bash
Rscript scripts/run_estimation.R --data /path/to/BACI_HS92_V202601 --agg-level hs4
```

> **Source identifier.** Output filenames embed a source tag parsed from
> the *path* of the input directory (e.g. `BACI_HS92_V202601`). If the
> input path does not contain this token, outputs are silently named with
> a generic `baci` prefix. See `docs/parse_baci_source_note.md`.
</details>

## Data sources and provenance

This pipeline consumes CEPII BACI HS92 V202601. The published *outputs*
(elasticity estimates and validation CSVs) are hosted on HuggingFace and
listed, with SHA-256 checksums, in [`data/manifest.csv`](data/manifest.csv);
`scripts/download_outputs.R` fetches and verifies them. Each release stays on
the hub at its data revision (the dataset card lists them) under a tag of the
release's name; to fetch an earlier one, pass that release's manifest and tag:
`git show v0.10.2:data/manifest.csv > m.csv`, then
`Rscript scripts/download_outputs.R --manifest m.csv --revision v0.10.2 --force`
(the script's header has the Windows variant). BACI raw *inputs*
are not redistributed (see [Getting BACI](#replication-setup)).

## Known limitations

In short form. The long form — every measurement that bears on each point and the release in which each rule changed — is generated from the same `results/*.json` into [`docs/known_limitations_record.md`](docs/known_limitations_record.md), so its numbers are as current as these; the release-by-release history is the dataset card's changelog ([`docs/hf_dataset_card.md`](docs/hf_dataset_card.md)).

- **What the published numbers support.**{{release_truth_support(KTR)}} Read the product-level table and the structural ratios as the result; read the bilateral table's exporter-level γ as a shrinkage-smoothed presentation, not as exporter-level supply information (record §1 and §4).
- **σ is one number per product.** What a single cell adds to its product's σ does not carry over from one period to the other, so none is published; importers may differ, but these data do not show how. `demand_elasticity` adds market shares to it, nothing else. {{sigma_outside_text(CEPII, SORD, SSHK)}}{{second_update_sentence(KTU)}} The σ of a product rests on the cells whose solution lies inside the search range; {{cells_at_cap_phrase(r$stage2b)}} (record §13).
- **σ at Stage 1: small-sample bias, weak instruments, the σ = 1 pole.** On the Pillar-2 grid{{pillar2_cap_note(r$pillar2, r$stage1)}} the estimator returns an estimate in {{format_prop_pct(req(r$pillar2$tier1a_summary, "min_success_rate"))}}–{{format_prop_pct(req(r$pillar2$tier1a_summary, "max_success_rate"))}} of replications (a yield, not a recovery rate) and, conditional on success, the median σ bias runs from {{format_prop_pct(min(sapply(r$pillar2$tier1a, function(x) x$sigma_bias)))}} to {{format_prop_pct(max(sapply(r$pillar2$tier1a, function(x) x$sigma_bias)))}}, so no upward bias of the Feenstra–Broda–Weinstein kind should be assumed. {{format_pct(req(r$stage1, "sy_fails"), req(r$stage1, "sy_evaluated"))}} of cells fail the Stock–Yogo 10% maximal-size screen and {{format_pct(req(r$stage1, "sy_pass_gs25"), req(r$stage1, "sy_gs25_evaluated"))}} pass Grant–Soderbery's 25% rule; per-cell flags ship in the Stage-1 table. Since v0.12.0 the Stage-1 σ is not the published one: it starts Stage 2, whose first pass takes the median of the usable estimates for a cell without one, on an edge of the box or within one standard error of the pole. The Step-2 route overstates σ at known truth; it stays because the alternative predicts the other period's σ worse (record §1, §6 and the Step-2 route bullet after §4).
- **Estimator-provenance composition.** {{provenance_lead(r$stage1)}}{{boundary_phrase(r$stage1$routing_summary, req(r$stage1, "n_cells"), r$stage1$edge_se)}}. Conditional on `status == "ok"` the interior rate is {{format_pct(req(r$stage1$provenance_rates$interior_conditional_on_ok, "numerator"), req(r$stage1$provenance_rates$interior_conditional_on_ok, "denominator"))}}. Headline σ medians are reported on the canonical {{format_int(req(r$stage1, "n_products"))}}-product universe (record §6).
- **Supply-side boundaries: two ends of the ω axis.** A point whose ρ exceeds (σ−1)/σ has no positive ω (it is the continuation past ω = +∞); since v0.7.0 such points are inadmissible and take the constrained boundary optimum, mostly at the ω cap. The ω floor holds {{format_pct(req(r$stage1$omega_floor, "n_floor"), req(r$stage1$omega_floor, "denominator"))}} of cells ({{format_int(req(r$stage1$omega_floor, "n_floor_boundary_edge"))}} floor-edge optima, `adjust` 6, `omega_floored`); {{format_int(req(r$stage1$negative_omega, "n_sigma_without_omega"))}} cells report a Step-2 σ with ω undetermined and {{format_int(req(r$stage1$negative_omega, "n_boundary_corner"))}} floor-edge optima were reached from a beyond-∞ point (`boundary_corner`; filter them for supply-side uses). Where ω is floored, γ and `opt_tariff` collapse toward zero — an identification artifact, not an interior estimate (record §8).
- **Standard errors are conditional on σ.** `gamma_se` holds σ at the common level the γ's are estimated at (`sigma_used_for_gamma`). {{format_pct(req(r$stage2b$se_status, "ok"), req(r$stage2b$se_status, "total"))}} of rows carry a clean cell-specific SE, {{format_pct(req(r$stage2b$se_status, "tier3_prior"), req(r$stage2b$se_status, "total"))}} are the good-level prior with none (Tier 3, and reference rows of cells with nothing else to estimate) and {{format_pct(req(r$stage2b$se_status, "other"), req(r$stage2b$se_status, "total"))}} are extremes or non-converged fits. No SE includes the uncertainty about σ (the `gamma_se_total` row), on which the level of γ depends (the `sigma_used_for_gamma` row): read `gamma_se` as a lower bound, often as large as the estimate. Step-2 `sigma_se` is a composition-conditional lower bound; the exporter-cluster bootstrap is the check (record §9).
- **γ within a cell is a λ-dependent presentation.** The log-ridge (λ = 0.017) keeps the median row at a data share of {{format_num(req(SHRINK$data$q1$implied_data_share, "p50"))}} (trade-weighted {{format_num(req(SHRINK$data$q1, "implied_data_share_trade_weighted"))}}){{stale_note(SHRINK)}}; the within-cell spread of γ scales with λ while its ordering does not, and at known truth that ordering does not follow the true one. {{within_short(r[["stage2_reliability_v0160_cfg"]])}}; a recent-window estimate was measured and not published (record §3 and §4).
- **Specification choices, each measured and kept.** Eq. (11)'s export side on log export values rather than the printed shares; the Broda–Weinstein row weights as implemented rather than fn. 14 as printed; the reference-exporter rule; the σ-pole rule in the first pass; the Step-2 route over the boundary search; σ solved again in Stage 2 and Stage 2a re-run at it; since v0.16.0 the annual × three-year moments, the ridge weight that keeps the ridge's share under them, one σ per product, and the search in ln γ. Tested and not adopted: a precision-scaled ridge, damped refreshes, σ by cell. Each has its rule fixed before the numbers (record §2 to §5 and §13).
- **Data and sample.** BACI reconciles the importer's and exporter's reports into one FOB flow, so both sets of moments share one unit value and identification rests on the difference between import and export shares alone; a share of BACI quantities is imputed and unflagged; HS4 unit values are weight-based composites of the constituent HS6 lines and move with product mix; BACI values are FOB, so unit values are shipped prices while demand responds to delivered prices: bilateral changes in tariffs and freight sit in the demand residual, a source of bias where trade policy responds to exporters' supply shocks; the published σ is identified on the Stage-2 panel, which drops differenced observations with |Δ ln p| ≥ 2: {{uv_threshold_text(UVT)}}; the panel is longer than Soderbery's; and on the Tier-4 comparison the HLIML σ agrees poorly with the legacy Feenstra-GMM σ in level and rank, so comparisons with GMM- or Broda–Weinstein-style estimates must account for the estimator, not only the sample and period (record §7, §10 and §11).

## License

- **Code:** [MIT](LICENSE)
- **Data:** [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

## Acknowledgments

The Stage 1 estimator is a port of the Grant & Soderbery (2024) HLIML
method; we thank the authors for their published replication materials.
Trade data is from the CEPII BACI database. Any errors are our own.

## References

- Feenstra, R.C. (1994). New product varieties and the measurement of
  international prices. *American Economic Review*, 84(1), 157–177.
- Soderbery, A. (2018). Trade elasticities, heterogeneity, and optimal
  tariffs. *Journal of International Economics*, 114, 44–62.
  [doi:10.1016/j.jinteco.2018.04.008](https://doi.org/10.1016/j.jinteco.2018.04.008)
- Grant, M. & Soderbery, A. (2024). Heteroskedastic supply and demand
  estimation: analysis and testing. *Journal of International Economics*,
  150, 103817.
  [doi:10.1016/j.jinteco.2023.103817](https://doi.org/10.1016/j.jinteco.2023.103817)
- Gaulier, G. & Zignago, S. (2010). BACI: International Trade Database at
  the Product-Level. CEPII Working Paper N°2010-23.
- CEPII BACI World Trade Database, HS92 V202601.

The PDFs of Soderbery (2018) and of Grant and Soderbery (2024) are not
redistributed here;
[`docs/methodology/reference_papers.md`](docs/methodology/reference_papers.md)
says which versions the code is checked against.
