# trade-elasticities

Trade elasticities by HS4 product, importer and exporter, estimated from
CEPII BACI HS92 V202601 trade data (1995–2024),
following Soderbery (2018) with the Grant & Soderbery (2024) HLIML
estimator for Stage 1.

**Status:** Pre-publication. Every number on this page and every data file can be made again:
[`docs/replication.md`](docs/replication.md) says how. That has been done for the estimates of 25 products and for 28 records from BACI behind this page, the documents and the paper's tables. The estimates came out as published and 27 of the records as before; the [list](docs/results/second_run.md) says what moved in the other, and why.

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Data: CC BY 4.0](https://img.shields.io/badge/data-CC%20BY%204.0-lightgrey.svg)](#license)
[![Dataset on Hugging Face](https://img.shields.io/badge/Hugging%20Face-Dataset-yellow)](https://huggingface.co/datasets/impex-machina/trade-elasticities)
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

**The main table has no supply side, because prices do not bear out its level.** Soderbery's (2018) method also gives γ, the inverse of the supply elasticity that an importer faces from an exporter, and an optimal tariff made from it. But when a market buys 1% more from an exporter, by value, because demand there has grown, the exporter's price there rises by 0.01% (95% interval −0.01 to 0.03), not by the 0.42% that the estimated γ imply. (γ itself is per 1% more in quantity and therefore a larger number, 0.78 at the median.) To match, every γ would have to be multiplied by 0.01, or by 0.03 at most. Even a very large buyer can move an exporter's prices only a little: the exporter's price in one market rises by 0.03% (0.02 to 0.04) when its sales to all markets grow by 1% because its other markets have grown. So supply is close to perfectly elastic as far as average prices between two countries show, and the estimated γ and tariffs are far too high. A single supplier is another matter. In US import records the price at a given order size rises when more is bought, and larger orders cost less ([Ganapati and Hottman 2026](https://www2.census.gov/library/working-papers/2026/adrm/ces/CES-WP-26-17.pdf)); in average prices, which are all that BACI has, the two cancel. The estimates of supply are in a file of their own, for comparison with papers that use the method. What is in that file: [The supply file](#the-supply-file).

**σ tells products apart, but its level is too high.** The estimator takes for granted that what gets dearer for good sells less. On BACI that hardly shows, because what gets dearer is often better, more wanted or another mix of goods as well. So σ was measured a second way, on all of BACI and without the estimator: when all other products of an exporter get dearer, how much less does it sell of this one? A third source is changes in tariffs, which make a good dearer without making it better ([Boehm, Levchenko and Pandalai-Nayar 2023](https://doi.org/10.1257/aer.20210225)). For the average product they give (95% intervals in parentheses):

| σ, by the change over | 1 year | 3 years | 5 years | 10 years |
|---|---|---|---|---|
| measured | 1.1 (0.2 to 1.9) | 1.9 (1.0 to 2.9) | 2.4 (1.3 to 3.6) | 3.0 (1.7 to 4.3) |
| measured, each exporter's own trend taken out | 1.4 (0.5 to 2.3) | 1.7 (0.6 to 2.7) | 1.8 (0.7 to 2.9) | 1.7 (1.1 to 2.2) |
| changes in tariffs | 0.8 (0.5 to 1.0) | 1.0 (0.7 to 1.3) | 1.2 (0.9 to 1.6) | 2.1 (1.5 to 2.7) |
| published, average over products | 3.6 | 3.6 | 3.6 | 3.6 |

By a rule fixed beforehand BACI alone puts the published level too high over three years and leaves ten years open, because its two readings part. The tariffs' number lies between those two, and well below the published level. The differences between products are borne out: over three years the third with the highest published σ lies 1.2 (0.6 to 1.8) above the third with the lowest, against 1.3 as published. So use σ and `demand_elasticity` to compare products, as a loose guide and not as a ranking. Where the level counts, lower σ by the table's gap for your horizon: by 1.6 to 2.6 for three years, by about 1.5 for ten (gaps of the unrounded numbers). Do not go below 1. On simulated data that move as BACI's do, lowering every σ by the same amount to the level of ten years takes 27% to 40% off a product's mean error, and giving every product that level takes off 18% to 37% (`docs/results/known_truth_long_run.md`). `demand_elasticity` follows from σ by the formula in the table above.

**Who faces what.** Demand is the importer's own behavior: the exporter faces it,
the importer does not. Supply is the exporter's own behavior: the importer faces
it, the exporter does not.

- *Demand* is made of σ and a market share, so it changes when the share does.
  For a product from all its exporters together, an importer's demand has an
  elasticity of 1. That is an assumption, not an estimate: the model fixes what
  the importer spends on each imported product.
- *Supply* is what can give an importer market power. Where it is not perfectly
  elastic, buying less brings the price down, and that is what an optimal tariff is
  built on. Average prices show little of it: they hardly move with what one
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
  this exporter's price rises when the importer buys 1% more from it, in quantity (for
  1% more in value the price rises by γ / (1 + γ) percent). That is a response of the
  price, not of the quantity, and it runs the other way: a large γ means that supply
  hardly responds.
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

- **Stage 1** — Heteroskedastic LIML estimation of a first σ for each importer and
  HS4 product (a *cell*, or market), following Grant & Soderbery (2024). It is not the
  published one (last item).
- **Stage 2a** — γ by region with σ fixed, pulled lightly (λ = 0.0085) toward one value
  per product, the *prior*, built from the first stage's supply parameter ω.
- **Stage 2b** — γ by country with σ fixed, pulled (a ridge in logs, λ = 0.017) toward a
  prior per product built from the Stage 2a estimates, and sandwich standard errors.
- **σ, solved again** — Stage 1's σ rests on the assumption that all exporters
  of a cell share one γ. After a first pass of Stage 2b, σ is solved again for every cell from
  the import block of the Stage-2 objective at the estimated γ, and Stages 2a and 2b run once
  more at the median of these σ, one number for every cell (3.538). Stage 2b then repeats, each
  time with an exporter's γ at its reference destination (γ_V) taken from the pass before, until a pass moves fewer than 1% of
  directly estimated rows and of cells' `opt_tariff` by more than 1% (seven passes in this release). In the finished
  table every product carries one σ, the same for all importers: the median over its cells'
  solutions, pulled toward the common number where they are few.

Since v0.16.0 the second moments behind Stage 2 and the new σ are products of an
annual change and the three-year change around it. BACI's quantities behave as if
they carried one-off errors, and the square of an annual change counts such an
error twice; these products are free of it
([`docs/methodology/stage2_country.md`](docs/methodology/stage2_country.md),
"Noise in unit values").

Outputs cover 1,240 HS4 products across 233 importers and 233 exporters,
6,892,008 (importer, exporter, HS4) rows in all. Each has a γ in the supply file. Of the
6,855,804 that are not flagged there as extreme,
3,584,046 are estimated cell by cell
(51.5% of those rows with a clean standard error) and
3,271,758 set to their product's prior, with no standard error (pairs with too few years to estimate, `tier` 3, and the reference exporter of a cell that has no others). Stage 1 attempts σ estimation on 280,649 (importer, HS4)
cells across 234 importers, returning an estimate for
182,912 of them (one importer present at Stage 1 has no country-pair γ at Stage 2b after the minimum-destinations filter).

Checked against known truth (`validation/known_truth_release.R`): on synthetic panels built to the estimator's own assumptions, with one-off errors in the quantities as BACI's show them, the published σ, median γ and median `opt_tariff` of a product correlate with the true ones at 0.87, 0.56 and 0.77; between the importers of a product γ and `opt_tariff` do so at 0.33 and 0.24, and between the exporters of a cell γ at 0.09. Where prices and sales move as BACI's do, σ is recovered less well. On the supply side read products, not pairs; see Known limitations.

How the estimation works from start to end, with every equation and setting:
[`docs/methodology/estimator.md`](docs/methodology/estimator.md). What a paper can say with
these estimates and the measurements beside them, its tables and figures, and what a journal
asks for: [`paper/README.md`](paper/README.md).

## Citation

If you use these elasticities in your work, please cite the dataset, with the
release you used,

> impex-machina (2026). *Trade Elasticities (BACI HS92 V202601)*, v0.17.0
> [Data set]. Hugging Face.
> https://huggingface.co/datasets/impex-machina/trade-elasticities

the papers whose method it is (Soderbery 2018, Grant and Soderbery 2024; see
[References](#references)) and the source of the data:

> Gaulier, Guillaume and Soledad Zignago (2010), "BACI: International
> Trade Database at the Product-Level. The 1994–2007 Version." CEPII
> Working Paper, N°2010-23.

If you use the code, a measurement, a table or a figure, please cite this repository as well
([`CITATION.cff`](CITATION.cff)):

> impex-machina (2027). *trade-elasticities*, v0.17.2 [Computer software].
> GitHub. https://github.com/impex-machina/trade-elasticities

Data and code are numbered apart. v0.17.0 is the current release of the estimates;
v0.17.2 is that of the code and documents, with the replication guide, the codebook, the
measurements, and the tables and figures made from those estimates.

## What you can do with this repo

| If you want to ... | Do this | Wall time |
|---|---|---|
| Use the elasticities | [A worked example](#a-worked-example); in a paper: [`paper/README.md`](paper/README.md), section 6 | minutes |
| Know what the estimation does | [`docs/methodology/estimator.md`](docs/methodology/estimator.md): every step, equation and setting | — |
| Write or check a paper on it | [`paper/README.md`](paper/README.md): what the evidence supports, tables, figures, bibliography; `Rscript paper/exhibits.R` makes them | seconds |
| Make a number of this page or a data file again | [`docs/replication.md`](docs/replication.md): the script, the command, what it needs | seconds to hours |
| Make the published estimates of some products again on a PC | `Rscript scripts/check_products.R --data <dir> --out <dir>`: 25 products, from BACI's yearly files, set beside the published ones | 40 minutes with 10 cores |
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
nrow(x)              # 6892008, and every row can be used
head(x[, c("importer", "exporter", "good", "substitution_elasticity",
           "demand_elasticity", "import_share", "total_trade")], 5)
```

Its columns, in short. The [codebook](docs/codebook.md) says more about each, and has every
column of every other published file:

| Column | Meaning |
|---|---|
| `importer`, `exporter` | Country codes of BACI. |
| `good` | HS4 product, **as text with its leading zero** (`"0302"`, not `302`). |
| `substitution_elasticity` | **σ, how readily buyers switch between the exporters of the product.** One number per product. **Its level is too high** (first section). |
| `demand_elasticity` | **The demand elasticity this exporter faces in this market**, σ − (σ − 1) × `import_share`: by how many percent the importer buys less from it when its price rises by 1%. **Its level is too high** (first section). |
| `import_share` | The exporter's share of the importer's imports of the product, 1995–2024 together. |
| `avg_trade`, `total_trade` | The pair's mean and total trade over the years that the estimation uses, which are not all in which it traded. |
| `sigma` | The model's σ, the same number as `substitution_elasticity`. **Its level is too high** (first section). |
| `sigma_source` | Where the row's σ comes from. |
| `sigma_update` | The σ solved for this market alone; the product's is made from its markets'. By itself it does not come back in other years. |
| `sigma_stage1`, `sigma_source_stage1` | The σ that the estimation started from in this market, and where that came from. |

Values are in thousands of current US dollars, as in BACI. The countries' names are in
`country_codes_V202601.csv`, which comes with BACI. Not all of its codes are ISO's: the United States
is 842.

A reader reproducing the headline numbers should find a median σ of 3.45 over the
1,240 products.

### The product-level table

`data/derived/product/baci_hs92_v202601_elast_hs4_product_summary.csv` has one row per HS4 product (1,240): its σ, how many importers it rests on, and counts. It has no demand elasticity, because that depends on the exporter's share of the market. The product is the level the estimates support (Known limitations). Read `good` as character. Neither this table nor the main one carries intervals for σ.

**There is no table by HS6 line.** Whether the lines of a heading differ in σ was tested on all of BACI, by what happens to sales over three years when all of an exporter's products get dearer. The third of the lines that lie highest in their heading by a σ of their own comes out only 0.10 (95% interval 0.02 to 0.19) above the lowest third, and 0.07 (−0.01 to 0.15) with the exporters' own averages taken out. By the rule fixed beforehand that does not settle it. Between products the same measure shows 0.70 (0.38 to 1.02), so little would be gained by going further down (`docs/results/sigma_line_census_v0170.md`; record §15).

### The supply file

`stage2b/…_supply_for_comparison.rds` holds what Soderbery's method gives on the supply side: γ, its
inverse, their standard errors and the optimal tariffs made from them, in the same rows as the main
table and under the same three keys. **It is for comparison with papers that use the method. Do not
take supply elasticities, market power or tariffs from it**: prices put the level of γ far lower
(Known limitations). Through v0.16.1 these columns were in the main table; every value here is the one that v0.16.1 had there.

Leave out the rows with a `trim_reason` before any statistic. `read_country_table()` puts the two
files together again, with the columns of earlier releases:

```r
source("R/country_table.R")
both <- read_country_table("data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds")
both <- both[is.na(both$trim_reason), ]     # 6855804 rows
```

The product table has a supply file, too, `product/…_product_supply_for_comparison.csv`. The columns
of both are in the [codebook](docs/codebook.md#the-supply-file).

### Parquet copies

Every table also ships as Parquet beside its `.rds` or `.csv` file, with the same columns and values
(`scripts/export_parquet.R` checks them against each other). In Python:

```python
import pandas as pd
base = "hf://datasets/impex-machina/trade-elasticities@v0.17.0/"
products = pd.read_parquet(base + "product/baci_hs92_v202601_elast_hs4_product_summary.parquet")
cars = pd.read_parquet(base + "stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.parquet",
                       filters=[("good", "==", "8703")])
```

The same paths work in DuckDB (`SELECT * FROM 'hf://datasets/impex-machina/trade-elasticities@v0.17.0/…'`), Polars and R's arrow or nanoparquet packages.

## Repository structure

```
trade-elasticities/
├── R/                 # estimation library (HLIML, Stage 2 solvers, SEs, CLI)
├── scripts/           # entry points: run_estimation.R, make_data_files.R, download_outputs.R, build_readme.R
├── analysis/          # the measurements: each script writes one record; check_elasticities.R for any table
├── validation/        # simulations with a known truth, and the Monte Carlo of the standard errors
├── paper/             # tables and figures for a paper, what they support, bibliography
├── tests/             # testthat suite
├── data/
│   ├── raw/           # BACI input (gitignored; not redistributed)
│   ├── derived/       # published outputs (downloaded from HF; gitignored)
│   └── manifest.csv   # the 24 published data files, with SHA-256 checksums
├── docs/
│   ├── codebook.md            # GENERATED: every column of every published file
│   ├── methodology/           # estimator.md, the method from start to end, and the notes behind it
│   ├── replication.md         # how to make every number and every data file again
│   ├── own_data.md            # the method on other data
│   ├── measurement_log.md     # every measurement, with the rule fixed before its numbers
│   ├── ai_use.md              # what an AI model did here, how it was checked, and the wording for a paper
│   ├── known_limitations_record.md  # GENERATED: the long form of the limitations below
│   ├── results/               # the records, for reading
│   └── releases.md            # earlier releases, notes and corrections
├── results/           # the records (JSON), from which README and codebook take their numbers
├── renv.lock          # pinned package versions
├── CITATION.cff       # how to cite code and dataset
├── README.template.md # README source; do not edit README.md directly
└── README.md          # GENERATED from README.template.md + results/*.json
```

`scripts/`, `analysis/`, `validation/`, `docs/results/` and `docs/methodology/` have a README each
that says what every file in them is for.

Results and notes written before 2026-12-30 quote commit hashes from before the
history was rewritten; [`docs/commit_map.md`](docs/commit_map.md) says why and
translates them.

## Methodology

[`docs/methodology/estimator.md`](docs/methodology/estimator.md) describes the estimator from
start to end: data, equations, weights, the order of the steps, every setting, and where it
departs from the two papers. [`docs/methodology/README.md`](docs/methodology/README.md) lists the
notes behind it and the simulations.

The equations are checked against the model's supply and demand curves, Eqs. (5)–(6) and
(8)–(9) of Soderbery (2018), by `validation/stage2_structural_dgp.R`. All tests passed on 2026-10-13 (commit `1e5d5ac`, seed 20260717): the import and the export side, Eqs. (10) and (11), the latter with [the signs that Eqs. (8) and (9) give](docs/methodology/eq11_sign_correction.md). On export values, the form used since v0.11.0, the export side holds (its residual at the truth is at most 0.4% of the outcome); in shares, the form of the printed Eq. (8), it misses by up to 10.0% when γ_I ≠ γ_V.

## Replication setup

This section is for readers re-running the **full pipeline from raw BACI
data**. For everything else the [Quick start](#quick-start) is enough.

<details>
<summary><b>System requirements</b></summary>

- **R** 4.5 or newer (used here: R 4.6.0 on Windows, R 4.5.3 on Linux). Package versions are pinned in `renv.lock`, together with the dated
  CRAN snapshots they come from; `renv::restore()` reproduces them.
- **A C++ toolchain** is required to build `Rcpp` and a few other packages
  from source if no binary is available: Rtools on Windows, `build-essential`
  on Debian/Ubuntu, Xcode command-line tools on macOS.
- **Linux system libraries.** On a fresh Ubuntu, `renv::restore()` may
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

BACI raw data is **not** redistributed here or on Hugging Face. Download
BACI HS92 V202601 from [CEPII](https://www.cepii.fr/CEPII/en/bdd_modele/bdd_modele_item.asp?id=37)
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
(elasticity estimates and validation CSVs) are hosted on Hugging Face and
listed, with SHA-256 checksums, in [`data/manifest.csv`](data/manifest.csv);
`scripts/download_outputs.R` fetches and verifies them. Each release stays on
the hub under a tag of its name, with the files and columns it had;
`Rscript scripts/download_outputs.R --release v0.10.2 --dir ../te_v0.10.2`
fetches an earlier one into a folder of its own. BACI raw *inputs*
are not redistributed (see [Getting BACI](#replication-setup)).

## Known limitations

In short form. The long form, with every measurement that bears on each point, is generated from the same `results/*.json`: [`docs/known_limitations_record.md`](docs/known_limitations_record.md). What each release changed is in [`docs/releases.md`](docs/releases.md) and, for the latest, on the [dataset card](docs/hf_dataset_card.md).

- **The level of γ is far too high, so the main table has no supply side.** When a market buys 1% more from an exporter, by value, because demand there has grown, the price there rises by 0.010% (95% interval −0.009 to 0.030) over three years, not by the 0.42% that the estimated γ imply. Over one year and five, in both halves of the period and for importers of any size the gap is as wide. To match, every γ would have to be multiplied by 0.01 (0 to 0.032). The estimation cannot tell: where true supply is nearly flat it returns a median γ of 0.52 all the same. The supply files are for comparison: do not use their levels. An exporter's total sales move its prices little, too: by 0.028% (0.017 to 0.039) for each 1%. What raises all exporters' prices at once would not show, nor would costs that rise in one market where larger orders cost less (`docs/results/price_response_census_v0161.md`, `docs/results/exporter_supply_census_v0161.md`; record §14).
- **The level of σ is too high.** σ rests on prices and sales mirroring each other, and on BACI their lasting changes hardly correlate (−0.03 at the median product). Measured without the estimator (first section) it is lower over three years in every sample. That rests on supply as flat as prices show: at the steepest slope BACI has shown its two readings would be 6.2 and 2.1. If all that an exporter sells gets better, both come out too low. Changes in tariffs give less still at first, and 2.1 (1.5 to 2.7) after ten years ([Boehm, Levchenko and Pandalai-Nayar 2023](https://doi.org/10.1257/aer.20210225)). Differences in tariffs between countries give far more, 6.6 to 10.7 by class of product ([Fontagné, Guimbard and Orefice 2022](https://doi.org/10.1016/j.jinteco.2022.103593)), but they also hold what else two countries have in common. No better order is at hand: the products' own σ go with the published one at 0.41 and with v0.15.0's at 0.39 (`docs/results/sigma_exporter_prices_census_v0170.md`, `docs/results/sigma_order_own.md`; record §15).
- **What the published numbers support.** On synthetic panels built to the estimator's own assumptions, with one-off errors in the quantities as BACI's show them (3 panels, 36 products, 45 importers), the published σ, median γ and median `opt_tariff` of a product correlate with the true ones at 0.87, 0.56 and 0.77; between the importers of a product γ and `opt_tariff` do so at 0.33 and 0.24, and between the exporters of a cell γ at 0.09 (`docs/results/known_truth_release.md`). Where supply is nearly flat, as prices suggest for BACI, the products' three are 0.97, 0.26 and 0.38 (`docs/results/known_truth_flat_supply.md`). Where prices and sales hardly correlate, as on BACI, σ's is −0.24 to 0.76 (`docs/results/known_truth_sigma_level.md`). The panels are far smaller than BACI, so the figures are not its own. Prices bear out part of the products' order by γ: it goes with their own price response at a rank correlation of 0.39 (95% interval 0.33 to 0.45). The result is σ by product, for comparing products. In the supply file the order of products is a weak guide, and differences between exporters are none (record §1 and §4).
- **σ is one number per product.** What a single cell adds to its product's σ does not carry over from one period to the other, so none is published; importers may differ, but these data do not show how. `demand_elasticity` adds market shares to it, nothing else. The products' order comes back in other years and with other importers (codebook, `sigma`), but it goes only weakly with outside measures of how easily buyers switch between origins: at 0.08 (95% interval 0.02 to 0.14) with CEPII's tariff-based elasticities and at 0.28 (0.22 to 0.33) with Rauch's classes, against 0.25 and 0.37 for v0.15.0's products, which hardly differed in σ (`docs/results/sigma_order_census.md`). Some of the spread need not be σ: simulated products that share one σ but differ in how volatile their demand and supply are spread by 0.16 in ln(σ − 1), BACI's by 0.26 (`docs/results/known_truth_shock_variances.md`). Read a product's σ as a loose guide to substitution, not as a ranking. σ is solved once, at the γ of the first pass. Solved again at the final γ the common σ would be 4.06 instead of 3.62 on the 2% subsample, further from what trade shows, and at known truth the first solution is the closer one (`docs/results/known_truth_sigma_second_update.md`). (Record §13.)
- **σ at Stage 1: small-sample bias, weak instruments, the σ = 1 pole.** On simulated markets (`docs/methodology/liml_validation.md`) the estimator returns an estimate in 80.0%–100.0% of replications (a yield, not a recovery rate) and, conditional on success, the median σ bias runs from -38.0% to 30.4%, so no upward bias of the Feenstra–Broda–Weinstein kind should be assumed. 93.7% of cells fail the Stock–Yogo 10% maximal-size screen and 38.5% pass Grant–Soderbery's 25% rule; per-cell flags ship in the Stage-1 table. Since v0.12.0 the Stage-1 σ is not the published one; it starts Stage 2 (`sigma_stage1` in the main table). The Step-2 route overstates σ at known truth; it stays because the alternative predicts the other period's σ worse (record §1, §6 and the Step-2 route bullet after §4).
- **Where Stage 1's σ comes from.** Of the 280,649 markets 28.9% have the estimate of the third round (HLIML), 16.1% that of the second (Step 2, Fuller's LIML), because the third round's lies outside what the model allows, 20.1% the best point on the edge of that region, and 34.8% none (too few years or exporters, or no admissible solution). In 2.1% σ or ω sits at the upper limit of the second round's search and is not an estimate. `final_source` and the flags in the Stage-1 table say which is which (record §6).
- **Supply-side boundaries: two ends of the ω axis.** A point whose ρ exceeds (σ−1)/σ has no positive ω (it is the continuation past ω = +∞); since v0.7.0 such points are inadmissible and take the constrained boundary optimum, mostly at the ω cap. The ω floor holds 5.5% of cells (15,490 floor-edge optima, `adjust` 6, `omega_floored`); 13,069 cells report a Step-2 σ with ω undetermined and 2,462 floor-edge optima were reached from a beyond-∞ point (`boundary_corner`; filter them for supply-side uses). Where ω is floored, γ and `opt_tariff` collapse toward zero — an identification artifact, not an interior estimate (record §8).
- **Standard errors are conditional on σ.** `gamma_se` holds σ at the common level the γ's are estimated at (`sigma_used_for_gamma`). 51.5% of rows carry a clean cell-specific SE, 47.7% are their product's prior with none (`tier` 3, and reference rows of cells with nothing else to estimate) and 0.8% are extremes or non-converged fits. No SE includes the uncertainty about σ (`gamma_se_total` is empty), and none says that the level is off (first point): read `gamma_se` as a lower bound, often as large as the estimate (record §9).
- **γ within a cell is a λ-dependent presentation.** The log-ridge (λ = 0.017) keeps the median row at a data share of 0.068 (trade-weighted 0.262); the within-cell spread of γ scales with λ while its ordering does not, and at known truth that ordering does not follow the true one. The pattern of exporters within a cell reproduces weakly within a period and not between periods (r = 0.19 between odd and even years, 0.03 between 1995–2009 and 2010–2024, 2% subsample) (record §3 and §4).
- **Specification choices, each measured and kept** by a rule fixed before the numbers: Eq. (11)'s export side on log export values, not the printed shares; the Broda–Weinstein row weights as implemented, not fn. 14 as printed; the reference-exporter and σ-pole rules; the Step-2 route over the boundary search; σ solved again in Stage 2; and, since v0.16.0, the annual × three-year moments with a ridge weight to match, one σ per product and the search in ln γ. Not adopted: a precision-scaled ridge, damped refreshes, σ by cell (record §2 to §5 and §13).
- **Data and sample.** BACI reconciles the importer's and exporter's reports into one FOB flow, so both sets of moments share one unit value and identification rests on the difference between import and export shares alone. A share of its quantities is imputed and unflagged. HS4 unit values are weight-based composites of HS6 lines and move with product mix. They are shipped prices while demand responds to delivered ones, so changes in tariffs and freight sit in the demand residual, a source of bias where trade policy responds to exporters' supply shocks. The panel is longer than Soderbery's. The estimator counts as well: on 140 markets HLIML's σ and that of Feenstra's GMM agreed poorly in level and rank (record §7, §10 and §11).

## License

- **Code:** [MIT](LICENSE). One part of it, `R/liml_estimator.R`, is a port to R of the Stata and Mata
  programs in Grant and Soderbery's replication package ([Soderbery 2024, Mendeley
  Data](https://doi.org/10.17632/3ffp863bs8.1)), which are under
  [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). What was changed is listed in
  [`docs/methodology/stata_port_deviations.md`](docs/methodology/stata_port_deviations.md).
- **Estimates:** [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). They are made from BACI,
  which CEPII publishes under the
  [Etalab Open Licence 2.0](https://spdx.org/licenses/etalab-2.0.html).

## Use of AI

Most of the code and of the documentation was written with the help of Claude, an AI model made by
Anthropic. The author chose the question, the data and the method, decided on every change and answers
for the results. [`docs/ai_use.md`](docs/ai_use.md) says what the model did and how its work was
checked, and has the wording that journals ask for.

## Acknowledgments

We thank Matthew Grant and Anson Soderbery for publishing the programs behind their paper, and CEPII
for BACI. Any errors are our own. If you find one, or have a question, please
[open an issue](https://github.com/impex-machina/trade-elasticities/issues).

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
