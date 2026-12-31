# trade-elasticities

Trade elasticities by HS4 product, importer and exporter, estimated from
CEPII BACI HS92 V202601 trade data (1995–2024),
following Soderbery (2018) with the Grant & Soderbery (2024) HLIML
estimator for Stage 1.

**Status:** Pre-publication. Every number on this page and every data file can be made again:
[`docs/replication.md`](docs/replication.md) says how.

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Data: CC BY 4.0](https://img.shields.io/badge/data-CC%20BY%204.0-lightgrey.svg)](#license)
[![Dataset on HuggingFace](https://img.shields.io/badge/HuggingFace-Dataset-yellow)](https://huggingface.co/datasets/impex-machina/trade-elasticities)
[![Build](https://github.com/impex-machina/trade-elasticities/actions/workflows/test.yml/badge.svg)](https://github.com/impex-machina/trade-elasticities/actions)

## What each number is, and what it varies by

The main table has one row per importer, exporter and product, but not every
number in it differs from row to row. Its first columns are the pair, the product
and these three:

| Measure | Column | One value per | What it says |
|---|---|---|---|
| **Substitution elasticity**, σ | `substitution_elasticity` | **product** | How readily buyers switch between the exporters of a product when their prices change. The same number for every importer and every exporter. Often called the import-demand elasticity, but it is not what a single exporter faces: that is the next row. |
| **Demand elasticity an exporter faces** | `demand_elasticity` | **importer × exporter × product** | By how many percent the importer buys less from this exporter when its price rises by 1%. It is σ − (σ − 1) × `import_share`, the exporter's share of the importer's imports of the product. Within a product it differs **only because the shares do**: nothing on the demand side is estimated for a pair. |
| **Import share** | `import_share` | **importer × exporter × product** | The exporter's share of the importer's imports of the product, 1995–2024 taken together. It is the only thing that makes `demand_elasticity` differ between the exporters of a product. |

{{supply_level_text(PRC, EXS)}} What is in that file: [The supply file](#the-supply-file).

{{sigma_level_text(SXP, KLR)}}

**Who faces what.** Demand is the importer's own behavior: the exporter faces it,
the importer does not. Supply is the exporter's own behavior: the importer faces
it, the exporter does not.

- *Demand* is made of σ and a market share, so it changes when the share does.
  For a product from all its exporters together, an importer's demand has an
  elasticity of 1. That is an assumption, not an estimate: the model fixes what
  the importer spends on each imported product.
- *Supply* is what can give an importer market power. Where it is not perfectly
  elastic, buying less brings the price down, and that is what an optimal tariff is
  built on. Prices show little of it: an exporter's prices hardly move with what one
  importer buys, and little with what all buy.

For a tariff this means the following. Buyers who switch to other exporters
(trade diversion) are in the model, through σ. Buyers who switch to home
production, and exports redirected to third markets (trade deflection), are not.

**How the columns are named.** The names keep the measures apart:

- A name that ends in `_elasticity` is a result: by how many percent a quantity
  changes when a price changes by 1%, as a positive number.
- `sigma` is the model's parameter, the same number as `substitution_elasticity`. It
  is kept for the model's equations and for code written for earlier releases.
- A name that begins with `sigma_` is an ingredient or a diagnostic of it, never
  another elasticity to use.
- `gamma`, in the supply file, is the *inverse* supply elasticity: by how many percent
  this exporter's price rises when the importer buys 1% more from it. That is a
  response of the price, not of the quantity, and it runs the other way: a large γ
  means that supply hardly responds.
- A table without an `_elasticity` column (Stages 1 and 2a) holds ingredients only.
  Its `sigma`, one per importer and product in the Stage-1 file, is where the
  estimation starts, not a result.

For one importer and one exporter use `demand_elasticity`, and read a difference
between two exporters of a product as a difference in market share.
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
{{format_int(req(r$stage2b, "n_cells") + req(r$stage2b, "n_trim_flagged"))}} (importer, exporter, HS4) rows in all. Each has a γ in the supply file. Of the
{{format_int(req(r$stage2b, "n_cells"))}} that are not flagged there as extreme,
{{format_int(req(r$stage2b$se_status, "total") - req(r$stage2b$se_status, "tier3_prior"))}} are estimated cell by cell
({{format_pct(req(r$stage2b$se_status, "ok"), req(r$stage2b$se_status, "total"))}} of those rows with a clean standard error) and
{{format_int(req(r$stage2b$se_status, "tier3_prior"))}} set to the good-level prior, with no standard error (Tier 3, and the reference row of a cell whose other exporters are all Tier 3). Stage 1 attempts σ estimation on {{format_int(req(r$stage1, "n_cells"))}} (importer, HS4)
cells across {{req(r$stage1, "n_importers")}} importers, returning an estimate for
{{format_int(req(r$stage1$status_breakdown, "ok"))}} of them{{asymmetry_phrase(req(r$stage2b, "n_importers_asymmetry_vs_stage1"))}}.{{release_truth_overview(KTR, KSL)}}

How the estimation works from start to end, with every equation and setting:
[`docs/methodology/estimator.md`](docs/methodology/estimator.md). What a paper can say with
these estimates and the measurements beside them, its tables and figures, and what a journal
asks for: [`paper/README.md`](paper/README.md).

## Citation

If you use these elasticities in your work, please cite the dataset, with the
release you used:

> impex-machina (2026). *Trade Elasticities (BACI HS92 V202601)*, {{release_tag}}
> [Data set]. Hugging Face.
> https://huggingface.co/datasets/impex-machina/trade-elasticities

if you use the code, this repository ([`CITATION.cff`](CITATION.cff)):

> impex-machina (2026). *trade-elasticities*, {{release_tag}} [Computer software].
> GitHub. https://github.com/impex-machina/trade-elasticities

and in either case the underlying source data:

> Gaulier, Guillaume and Soledad Zignago (2010), "BACI: International
> Trade Database at the Product-Level. The 1994–2007 Version." CEPII
> Working Paper, N°2010-23.

## What you can do with this repo

| If you want to ... | Do this | Wall time |
|---|---|---|
| Use the elasticities | [A worked example](#a-worked-example); in a paper: [`paper/README.md`](paper/README.md), section 6 | minutes |
| Know what the estimation does | [`docs/methodology/estimator.md`](docs/methodology/estimator.md): every step, equation and setting | — |
| Write or check a paper on it | [`paper/README.md`](paper/README.md): what the evidence supports, tables, figures, bibliography; `Rscript paper/exhibits.R` makes them | seconds |
| Make a number of this page or a data file again | [`docs/replication.md`](docs/replication.md): the script, the command, what it needs | seconds to hours |
| Estimate elasticities from other trade data | [`docs/own_data.md`](docs/own_data.md) | minutes to hours |
| Check elasticities from anywhere against prices | [`analysis/check_elasticities.R`](analysis/check_elasticities.R) ([`docs/own_data.md`](docs/own_data.md), section 4) | up to an hour |
| Run the full estimation again | Download BACI from CEPII, then `Rscript scripts/run_estimation.R --data <dir>` | r7a.16xlarge, 1 to 1½ hours |

## Quick start

```bash
# 1. Clone the repo
git clone https://github.com/impex-machina/trade-elasticities.git
cd trade-elasticities

# 2. Restore the R environment (installs all pinned packages from renv.lock)
R --no-save -e "renv::restore()"

# 3. Make the paper's tables and figures from the records in this repository (seconds)
Rscript paper/exhibits.R

# 4. Download the published files from Hugging Face into data/derived/ (0.9 GB), checked against data/manifest.csv
Rscript scripts/download_outputs.R

# 5. Work out from them the summaries that this page and the tables rest on (a few minutes)
Rscript analysis/master.R
```

The tables and figures are on one page, [`paper/exhibits.md`](paper/exhibits.md), and as LaTeX,
CSV, PDF and PNG in `paper/exhibits/`.

If `renv::restore()` fails (most often on Linux for want of a system
library, or anywhere for want of a C++ toolchain), see
[Replication setup](#replication-setup) below.

## A worked example

The core output is the Stage 2b country-level table, the main table. Each row is one
importer, exporter and HS4 product, with the product's substitution elasticity, the
demand elasticity the exporter faces there, and what they were made from (defined
above and below). To load it and read the first rows:

```r
x <- readRDS("data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds")
nrow(x)              # {{req(r$stage2b, "n_cells") + req(r$stage2b, "n_trim_flagged")}}, and every row can be used
head(x[, c("importer", "exporter", "good", "substitution_elasticity",
           "demand_elasticity", "import_share", "total_trade")], 5)
```

Columns:

| Column | Meaning |
|---|---|
| `importer`, `exporter` | Numeric country codes (BACI/COMTRADE convention). |
| `good` | **HS4 product code, stored as a character string with leading zeros** (e.g. `"0302"`, not `302`). Read it as character; coercing to integer drops the leading zero and silently mismatches chapters 01–09. |
| `substitution_elasticity` | Since v0.16.1. **The substitution elasticity between the exporters of the product**, one number per product: the model's σ under a name that says what it is. The same value as `sigma`, where its estimation is described.{{sigma_level_note(SXP)}} |
| `demand_elasticity` | {{demand_row_text(ELC, SXP)}} |
| `import_share` | Since v0.16.1. The exporter's share of the importer's imports of the product: its value in BACI summed over 1995–2024, over that of all exporters (flows with a recorded quantity, the data the estimation starts from). Exporters without a row in this table count in the total. For the elasticity in a single year put that year's share into the formula of `demand_elasticity`; `scripts/demand_by_year.R` does so for every pair and year. |
| `avg_trade`, `total_trade` | The pair's mean and total customs value over its observations in the Stage-2 estimation panel (in the supply file, the weights of `opt_tariff` and `opt_tariff_total`). That panel is the differenced one: a pair's observation is a year whose previous calendar year it also traded, so the first year of each consecutive run is not counted, and the years the \|Δ ln p\| ≥ 2 unit-value trim removed are not either -- a pair that trades every year of 1995–2024 contributes 29 values, not 30, and `total_trade` is not the pair's total trade over the period. Their ratio is the pair's number of panel observations. |
| `sigma` | {{sigma_row_text(r$stage2b, SPC, KTR, CEPII, UVT, KSL, SXP)}} |
| `sigma_source` | Where the row's `sigma` comes from. {{sigma_source_text(r$stage2b)}} |
| `sigma_update` | The σ solved for the row's own cell: the minimiser of the import-block objective over σ at the estimated γ, before it is pooled over the product's importers. `NA` where the minimum lies at the cap or the floor and where the cell has no estimated exporter to solve it from. A single cell's value does not carry over from one period to another (the `sigma` row); it is here to rebuild the product's σ, or another average, from. Constant within an `importer × good` cell. |
| `sigma_stage1` | The σ the cell carried into the update: its Stage-1 σ, or the median of the usable Stage-1 estimates ({{format_num(req(SFH$data$census, "global_fallback"), 2L)}}) where Stage 1 gave none. Constant within an `importer × good` cell. |
| `sigma_source_stage1` | Where `sigma_stage1` comes from: `estimated`, or `fallback_no_estimate`, `fallback_sigma_edge`, `fallback_sigma_pole` (no converged Stage-1 σ > 1, a Stage-1 σ on an edge of the (σ, ω) box, or within one standard error of the pole at σ = 1). |

A reader reproducing the headline numbers should find a median σ of {{su_num(r$stage2b, "product_sigma_p50", 2L)}} over the
{{format_int(req(r$stage1, "n_products"))}} products.{{product_table_text(PS, PW, SPC, r$stage2b)}}{{sigma_line_text(SLC, SXP)}}

### The supply file

`stage2b/…_supply_for_comparison.rds` holds what Soderbery's method gives on the supply side: the same rows as the main table in the same order, under the same three keys. **It is for comparison with papers that use the method. Do not take supply elasticities, market power or tariffs from it**: prices put the level of γ far lower (Known limitations). {{supply_file_origin(SPLIT)}}

Leave out the rows with a `trim_reason` before any statistic. `read_country_table()` puts the two files together again, with the columns of earlier releases:

```r
source("R/country_table.R")
both <- read_country_table("data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds")
both <- both[is.na(both$trim_reason), ]     # {{req(r$stage2b, "n_cells")}} rows
```

| Column | Meaning |
|---|---|
| `supply_elasticity` | {{supply_row_text(ELC)}}{{level_note(PRC, "low")}} |
| `gamma` | **Inverse export-supply elasticity** for the (importer, exporter, product) cell, Soderbery's γ: by how many percent the exporter's price rises when the importer buys 1% more from it. Lower-bounded near 0 by the optimizer and **unbounded above**; the most extreme 0.5% at each end are flagged in `trim_reason` and belong to no statistic in this README. γ is the *inverse* of an elasticity: the supply elasticity is 1 / γ, in `supply_elasticity` (median ≈ {{format_num(req(r$stage2b, "elast_median"))}}). Small γ means near-perfectly-elastic supply; large γ means strong importer market power. Most rows are shrunk toward a good-level prior — median `gamma_shrink_wt` {{format_num(req(SHRINK$data$q1$shrink_wt, "p50"))}}, trade-weighted data share {{format_num(req(SHRINK$data$q1, "implied_data_share_trade_weighted"))}}{{stale_note(SHRINK)}}; see Known limitations.{{level_note(PRC, "high")}} |
| `gamma_se` | Sampling standard error of the shrinkage estimator for `gamma` (sandwich form `s² A⁻¹ J'WJ A⁻¹`, `A = J'WJ + λ/γ²`), with σ held at `sigma_used_for_gamma`. Read it together with `gamma_shrink_wt`: near 1, the estimate is mostly the good-level prior and a small `gamma_se` reflects that stability, not information about γ. |
| `gamma_se_status` | `"ok"` when the SE is usable. Otherwise `tier3_prior` (the row is the good-level prior; no SE), `non_converged` (the cell's optimizer did not converge; no SE), `boundary` (γ < 0.01) or `plateau` (γ > 5) — no SE is computed at either extreme —, or `insufficient_df`, `singular`, `negative_diag` or `not_computed` (the variance could not be formed). |
| `gamma_shrink_wt` | The ridge's share of the curvature at the optimum: 0 = the row's γ rests on the data alone, 1 = on the good-level prior alone. `NA` where `gamma_se_status` is `tier3_prior`, `non_converged` or `insufficient_df`; a row at one of γ's extremes (`boundary`, `plateau`) has a weight although it has no standard error.{{shrink_wt_text(TRIMC)}} |
| `tier` | Estimator-provenance tier of the row's exporter: `0` the cell's reference exporter, `1` dense (import + export moments; at least 3 usable changes in common with the reference exporter in this market and at least 2 other destinations for the good), `2` moderate (import moments only, shrunk; at least 3 such changes), `3` sparse (fewer; assigned the good-level prior; `convergence` = -1). Since v0.16.0 a change is usable where both exporters traded in the four consecutive years around it. {{imputed_sentence(r$stage2b)}} In a cell where every non-reference exporter is Tier 3 the reference row is imputed too and also carries `convergence` = -1. |
| `opt_tariff`, `opt_tariff_all` | Implied optimal tariff derived from (σ, γ): Soderbery's heterogeneous-exporter optimal-tariff statistic, a trade-weighted aggregate of γ across the cell's exporters (weights ∝ trade / (1 + γσ), trade being the pair's mean annual customs value over its years in the estimation panel, so a sporadic exporter weighs as much as a persistent one with the same annual value), **constant within an (importer, product) cell**, at the published σ and over the published rows. `opt_tariff` aggregates directly estimated exporters (tiers 0-2) only; `opt_tariff_all` includes Tier-3 imputations. Downstream of the estimates — treat as derived, not primary — and collapsing toward zero where supply identification floors ω (see Known limitations).{{level_note(PRC, "high")}} |
| `opt_tariff_total` | The same statistic with each exporter weighted by `total_trade` instead of its mean annual value, so an exporter that traded heavily for a few years weighs less than one that traded steadily for decades -- the average import share over the period, with the years an exporter is absent counted as zero.{{tariff_total_sentence(r$stage2b)}} Constant within a cell, over the same directly estimated rows as `opt_tariff`, and `NA` where it is. |
| `trim_reason` | `NA` where the row's γ counts. The lowest and the highest 0.5% of γ are flagged here (`gamma_lo`, `gamma_hi`; `na_sigma_or_gamma` where there is none): **filter `is.na(trim_reason)` before use**. Every statistic of γ and the tariffs in this README, the summary and the product table does. The rows without a flag are the "published rows" of this README and the records. The flag is about γ alone, so the same rows of the main table are as good as any other.{{trim_cells_text(TRIMC)}} |
| `sigma_used_for_gamma` | Since v0.16.0, there under the name `sigma_gamma`. The σ the row's γ was estimated at: the common level, {{su_num(r$stage2b, "level_sigma")}}, on every row. `gamma` and `gamma_se` go with this σ, `sigma` and the tariffs with the product's.{{gamma_level_text(r$stage2b)}} Estimating γ at the products' own σ would carry their noise into it: at known truth the products then rank worse (`docs/results/known_truth_sigma_target.md`). |
| `ref_exporter` | Reference exporter used in the supply system. |
| `gamma_exposure` | Number of moment rows that involve the row's γ: for a non-reference exporter `1` (its import row, Eq. (10)) or `2` (its import row and its export row, Eq. (11)); for the reference exporter the number of import rows in the cell (one per other estimated exporter), plus one where it has an export row of its own. Tier-2 rows carry `1`; a Tier-1 row with `1` is one whose export moment could not be built and is identified from the import side like a Tier-2 row; `NA` on the rows set to the prior and where the optimizer did not converge. |
| `convergence`, `obj_value` | Optimizer convergence code and objective value. |
| `gamma_v_resid` | {{gamma_v_resid_text(r$stage2b, SUSC_FULL, SETTLE)}} |
| `gamma_se_total`, `sigma_robust`, `sigma_se`, `dgamma_dsigma` | The standard error with Stage 1's uncertainty about σ passed through, `sqrt(gamma_se² + (∂γ/∂σ · sigma_se)²)`, its two ingredients, and the flag that says whether it can be used. {{sigma_se_columns_text(r$stage2b)}} |

The product table has a supply file, too: `product/…_product_supply_for_comparison.csv`, one row per product.

### Parquet copies (since v0.11.2)

Every table also ships as Parquet beside its `.rds` or `.csv` file -- `stage2b/…_fixed_sigma.parquet`, `stage1/…_feenstra_sigma.parquet`, `stage2a/…_regional_hs4_fixed_sigma.parquet`, `product/…_product_summary.parquet` and the two `…_supply_for_comparison.parquet` -- written from the published files by `scripts/export_parquet.R` and checked value for value against them. `good` is a string there (HS4 with its leading zero). In Python:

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
├── scripts/           # entry points: run_estimation.R, make_data_files.R, download_outputs.R, build_readme.R
├── analysis/          # the measurements: each script writes one record; check_elasticities.R for any table
├── validation/        # simulations with a known truth, and the Monte Carlo of the standard errors
├── paper/             # tables and figures from the records, what they support, bibliography
├── tests/             # testthat suite
├── data/
│   ├── raw/           # BACI input (gitignored; not redistributed)
│   ├── derived/       # published outputs (downloaded from HF; gitignored)
│   └── manifest.csv   # the {{manifest_n_files}} published data files, with SHA-256 checksums
├── docs/methodology/  # estimator.md, the method from start to end, and the notes behind it
├── docs/own_data.md   # the method on other data
├── docs/replication.md # how to make every number and every data file again
├── docs/releases.md   # earlier releases, notes and corrections
├── results/           # the records (JSON); for reading in docs/results/
├── renv.lock          # pinned package versions
├── CITATION.cff       # how to cite code and dataset
├── README.template.md # README source; do not edit README.md directly
└── README.md          # GENERATED from README.template.md + results/*.json
```

Results and notes written before 2026-12-30 quote commit hashes from before the
history was rewritten; [`docs/commit_map.md`](docs/commit_map.md) says why and
translates them.

## Methodology

[`docs/methodology/estimator.md`](docs/methodology/estimator.md) describes the estimator from
start to end: data, equations, weights, the order of the steps, every setting, and where it
departs from the two papers. [`docs/methodology/README.md`](docs/methodology/README.md) lists the
notes behind it and the simulations.

The equations are checked against the model's supply and demand curves, Eqs. (5)–(6) and
(8)–(9) of Soderbery (2018), by `validation/stage2_structural_dgp.R`: {{dgp_harness_line(r$stage2_dgp)}}

## Replication setup

This section is for readers re-running the **full pipeline from raw BACI
data**. For everything else the [Quick start](#quick-start) is enough.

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
sufficient. Stages 2a/2b are lighter. Everything that starts from the published
files runs on a laptop; only the estimation from BACI needs the large instance.
</details>

<details>
<summary><b>Getting BACI</b></summary>

BACI raw data is **not** redistributed here or on HuggingFace. Download
BACI HS92 V202601 from [CEPII](http://www.cepii.fr/CEPII/en/bdd_modele/bdd_modele_item.asp?id=37)
and point the runner at it:

```bash
Rscript scripts/run_estimation.R --data /path/to/BACI_HS92_V202601 --agg-level hs4
```

The rest of the way, from the run to the published files, is in
[`docs/replication.md`](docs/replication.md), section 2.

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
the hub, with the files and columns it had, at its data revision under a tag of the
release's name;
`Rscript scripts/download_outputs.R --release v0.10.2 --dir ../te_v0.10.2`
fetches an earlier one into a folder of its own. BACI raw *inputs*
are not redistributed (see [Getting BACI](#replication-setup)).

## Known limitations

In short form. The long form, with every measurement that bears on each point, is generated from the same `results/*.json`: [`docs/known_limitations_record.md`](docs/known_limitations_record.md). What each release changed is in [`docs/releases.md`](docs/releases.md) and, for the latest, on the [dataset card](docs/hf_dataset_card.md).

{{supply_level_bullet(PRC, KFLAT, EXS)}}{{sigma_level_bullet(SXP)}}- **What the published numbers support.**{{release_truth_support(KTR, KFLAT, PRC, KSL)}} The result is σ by product, for comparing products. In the supply file the order of products is a weak guide, and differences between exporters are none (record §1 and §4).
- **σ is one number per product.** What a single cell adds to its product's σ does not carry over from one period to the other, so none is published; importers may differ, but these data do not show how. `demand_elasticity` adds market shares to it, nothing else. {{sigma_outside_text(CEPII, SORD, SSHK)}}{{second_update_sentence(KTU)}} (Record §13.)
- **σ at Stage 1: small-sample bias, weak instruments, the σ = 1 pole.** On simulated markets (`docs/methodology/liml_validation.md`){{pillar2_cap_note(r$pillar2, r$stage1)}} the estimator returns an estimate in {{format_prop_pct(req(r$pillar2$tier1a_summary, "min_success_rate"))}}–{{format_prop_pct(req(r$pillar2$tier1a_summary, "max_success_rate"))}} of replications (a yield, not a recovery rate) and, conditional on success, the median σ bias runs from {{format_prop_pct(min(sapply(r$pillar2$tier1a, function(x) x$sigma_bias)))}} to {{format_prop_pct(max(sapply(r$pillar2$tier1a, function(x) x$sigma_bias)))}}, so no upward bias of the Feenstra–Broda–Weinstein kind should be assumed. {{format_pct(req(r$stage1, "sy_fails"), req(r$stage1, "sy_evaluated"))}} of cells fail the Stock–Yogo 10% maximal-size screen and {{format_pct(req(r$stage1, "sy_pass_gs25"), req(r$stage1, "sy_gs25_evaluated"))}} pass Grant–Soderbery's 25% rule; per-cell flags ship in the Stage-1 table. Since v0.12.0 the Stage-1 σ is not the published one; it starts Stage 2 (the `sigma_stage1` row). The Step-2 route overstates σ at known truth; it stays because the alternative predicts the other period's σ worse (record §1, §6 and the Step-2 route bullet after §4).
- **Estimator-provenance composition.** {{provenance_lead(r$stage1)}}{{boundary_phrase(r$stage1$routing_summary, req(r$stage1, "n_cells"), r$stage1$edge_se)}}. Conditional on `status == "ok"` the interior rate is {{format_pct(req(r$stage1$provenance_rates$interior_conditional_on_ok, "numerator"), req(r$stage1$provenance_rates$interior_conditional_on_ok, "denominator"))}}. Headline σ medians are reported on the canonical {{format_int(req(r$stage1, "n_products"))}}-product universe (record §6).
- **Supply-side boundaries: two ends of the ω axis.** A point whose ρ exceeds (σ−1)/σ has no positive ω (it is the continuation past ω = +∞); since v0.7.0 such points are inadmissible and take the constrained boundary optimum, mostly at the ω cap. The ω floor holds {{format_pct(req(r$stage1$omega_floor, "n_floor"), req(r$stage1$omega_floor, "denominator"))}} of cells ({{format_int(req(r$stage1$omega_floor, "n_floor_boundary_edge"))}} floor-edge optima, `adjust` 6, `omega_floored`); {{format_int(req(r$stage1$negative_omega, "n_sigma_without_omega"))}} cells report a Step-2 σ with ω undetermined and {{format_int(req(r$stage1$negative_omega, "n_boundary_corner"))}} floor-edge optima were reached from a beyond-∞ point (`boundary_corner`; filter them for supply-side uses). Where ω is floored, γ and `opt_tariff` collapse toward zero — an identification artifact, not an interior estimate (record §8).
- **Standard errors are conditional on σ.** `gamma_se` holds σ at the common level the γ's are estimated at (`sigma_used_for_gamma`). {{format_pct(req(r$stage2b$se_status, "ok"), req(r$stage2b$se_status, "total"))}} of rows carry a clean cell-specific SE, {{format_pct(req(r$stage2b$se_status, "tier3_prior"), req(r$stage2b$se_status, "total"))}} are the good-level prior with none (Tier 3, and reference rows of cells with nothing else to estimate) and {{format_pct(req(r$stage2b$se_status, "other"), req(r$stage2b$se_status, "total"))}} are extremes or non-converged fits. No SE includes the uncertainty about σ (the `gamma_se_total` row), and none says that the level is off (first point): read `gamma_se` as a lower bound, often as large as the estimate (record §9).
- **γ within a cell is a λ-dependent presentation.** The log-ridge (λ = 0.017) keeps the median row at a data share of {{format_num(req(SHRINK$data$q1$implied_data_share, "p50"))}} (trade-weighted {{format_num(req(SHRINK$data$q1, "implied_data_share_trade_weighted"))}}){{stale_note(SHRINK)}}; the within-cell spread of γ scales with λ while its ordering does not, and at known truth that ordering does not follow the true one. {{within_short(r[["stage2_reliability_v0160_cfg"]])}} (record §3 and §4).
- **Specification choices, each measured and kept** by a rule fixed before the numbers: Eq. (11)'s export side on log export values, not the printed shares; the Broda–Weinstein row weights as implemented, not fn. 14 as printed; the reference-exporter and σ-pole rules; the Step-2 route over the boundary search; σ solved again in Stage 2; and, since v0.16.0, the annual × three-year moments with a ridge weight to match, one σ per product and the search in ln γ. Not adopted: a precision-scaled ridge, damped refreshes, σ by cell (record §2 to §5 and §13).
- **Data and sample.** BACI reconciles the importer's and exporter's reports into one FOB flow, so both sets of moments share one unit value and identification rests on the difference between import and export shares alone. A share of its quantities is imputed and unflagged. HS4 unit values are weight-based composites of HS6 lines and move with product mix. They are shipped prices while demand responds to delivered ones, so changes in tariffs and freight sit in the demand residual, a source of bias where trade policy responds to exporters' supply shocks. The panel is longer than Soderbery's, and the HLIML σ agrees poorly with the legacy Feenstra-GMM σ in level and rank (Tier 4), so comparisons with GMM- or Broda–Weinstein-style estimates must account for the estimator, not only for sample and period (record §7, §10 and §11).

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
