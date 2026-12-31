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

**The main table has no supply side, because prices do not bear out its level.** Soderbery's (2018) method also gives γ, the inverse of the supply elasticity that an importer faces from an exporter, and an optimal tariff made from it. But when a market buys 1% more from an exporter because demand there has grown, the exporter's price there rises by 0.01% (95% interval −0.01 to 0.03), not by the 0.42% that the estimated γ imply. To match, every γ would have to be multiplied by 0.01, or by 0.03 at most. Even a very large buyer can move an exporter's prices only a little: the exporter's price in one market rises by 0.03% (0.02 to 0.04) when it sells 1% more in all because its other markets have grown. So supply is close to perfectly elastic as far as average prices between two countries show, and the estimated γ and tariffs are far too high. A single supplier is another matter. In US import records the price at a given order size rises when more is bought, and larger orders cost less ([Ganapati and Hottman 2026](https://www2.census.gov/library/working-papers/2026/adrm/ces/CES-WP-26-17.pdf)); in average prices, which are all that BACI has, the two cancel. The estimates of supply are in a file of their own, for comparison with papers that use the method. What is in that file: [The supply file](#the-supply-file).

**σ tells products apart, but its level is too high.** The estimator takes for granted that what gets dearer for good sells less. On BACI that hardly shows, because what gets dearer is often better, more wanted or another mix of goods as well. So σ was measured a second way, on all of BACI and without the estimator: when all other products of an exporter get dearer, how much less does it sell of this one? A third source is changes in tariffs, which make a good dearer without making it better ([Boehm, Levchenko and Pandalai-Nayar 2023](https://doi.org/10.1257/aer.20210225)). For the average product they give (95% intervals in parentheses):

| σ, by the change over | 1 year | 3 years | 5 years | 10 years |
|---|---|---|---|---|
| measured | 1.1 (0.2 to 1.9) | 1.9 (1.0 to 2.9) | 2.4 (1.3 to 3.6) | 3.0 (1.7 to 4.3) |
| measured, each exporter's own trend taken out | 1.4 (0.5 to 2.3) | 1.7 (0.6 to 2.7) | 1.8 (0.7 to 2.9) | 1.7 (1.1 to 2.2) |
| changes in tariffs | 0.8 (0.5 to 1.0) | 1.0 (0.7 to 1.3) | 1.2 (0.9 to 1.6) | 2.1 (1.5 to 2.7) |
| published | 3.6 | 3.6 | 3.6 | 3.6 |

By a rule fixed beforehand BACI alone puts the published level too high over three years and leaves ten years open, because its two readings part. The tariffs' number lies between those two, and well below the published level. The differences between products are borne out: over three years the third with the highest published σ lies 1.2 (0.6 to 1.8) above the third with the lowest, against 1.3 as published. So use σ and `demand_elasticity` to compare products, as a loose guide and not as a ranking. Where the level counts, lower σ by the table's gap for your horizon: by 1.6 to 2.6 for three years, by about 1.5 for ten. Do not go below 1. On simulated data that move as BACI's do, lowering every σ by the same amount to the level of ten years takes 27% to 40% off a product's mean error, and giving every product that level takes off 18% to 37% (`docs/results/known_truth_long_run.md`). `demand_elasticity` follows from σ by the formula in the table above.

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
- **σ, solved again** — Stage 1's σ rests on the assumption that all exporters
  of a cell share one γ. After a first pass of Stage 2b, σ is solved again for every cell from
  the import block of the Stage-2 objective at the estimated γ, and Stages 2a and 2b run once
  more at the median of these σ, one number for every cell (3.538). Stage 2b then repeats with
  each exporter's γ_V read from the pass before, until a pass moves fewer than 1% of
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
3,271,758 set to the good-level prior, with no standard error (Tier 3, and the reference row of a cell whose other exporters are all Tier 3). Stage 1 attempts σ estimation on 280,649 (importer, HS4)
cells across 234 importers, returning an estimate for
182,912 of them (one importer present at Stage 1 has no country-pair γ at Stage 2b after the minimum-destinations filter).

Checked against known truth (`validation/known_truth_release.R`): on synthetic panels built to the estimator's own assumptions, with one-off errors in the quantities as BACI's show them, the published σ, median γ and median `opt_tariff` of a product correlate with the true ones at 0.87, 0.56 and 0.77; between the importers of a product γ and `opt_tariff` do so at 0.33 and 0.24, and between the exporters of a cell γ at 0.09. Where prices and sales move as BACI's do, σ is recovered less well. On the supply side read products, not pairs; see Known limitations.

How the estimation works from start to end, with every equation and setting:
[`docs/methodology/estimator.md`](docs/methodology/estimator.md). What a paper can say with
these estimates and the measurements beside them, its tables and figures, and what a journal
asks for: [`paper/README.md`](paper/README.md).

## Citation

If you use these elasticities in your work, please cite the dataset, with the
release you used:

> impex-machina (2026). *Trade Elasticities (BACI HS92 V202601)*, v0.17.0
> [Data set]. Hugging Face.
> https://huggingface.co/datasets/impex-machina/trade-elasticities

if you use the code, this repository ([`CITATION.cff`](CITATION.cff)):

> impex-machina (2026). *trade-elasticities*, v0.17.0 [Computer software].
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
nrow(x)              # 6892008, and every row can be used
head(x[, c("importer", "exporter", "good", "substitution_elasticity",
           "demand_elasticity", "import_share", "total_trade")], 5)
```

Columns:

| Column | Meaning |
|---|---|
| `importer`, `exporter` | Numeric country codes (BACI/COMTRADE convention). |
| `good` | **HS4 product code, stored as a character string with leading zeros** (e.g. `"0302"`, not `302`). Read it as character; coercing to integer drops the leading zero and silently mismatches chapters 01–09. |
| `substitution_elasticity` | Since v0.16.1. **The substitution elasticity between the exporters of the product**, one number per product: the model's σ under a name that says what it is. The same value as `sigma`, where its estimation is described. **Its level is too high** (first section). |
| `demand_elasticity` | Since v0.16.1. **The demand elasticity the row's exporter faces** in the row's market: by how many percent the importer buys less from it when its price rises by 1%, the other exporters' prices and the importer's spending on imports of the product given. It is `sigma - (sigma - 1) * import_share`: close to σ for a small supplier, close to 1 for one that supplies nearly everything. Nothing in it is estimated for the pair: within a product the rows differ only because the shares do, so a difference between two exporters is a difference in market share. At the median row it is 0.12% below σ; weighted by trade its median is 3.18 against 3.68 for σ, because most trade comes from large suppliers (`docs/results/elasticities_census_v0170.md`). It has no standard error, because the published σ has none. **Its level is too high** (first section). |
| `import_share` | Since v0.16.1. The exporter's share of the importer's imports of the product: its value in BACI summed over 1995–2024, over that of all exporters (flows with a recorded quantity, the data the estimation starts from). Exporters without a row in this table count in the total. For the elasticity in a single year put that year's share into the formula of `demand_elasticity`; `scripts/demand_by_year.R` does so for every pair and year. |
| `avg_trade`, `total_trade` | The pair's mean and total customs value over its observations in the Stage-2 estimation panel (in the supply file, the weights of `opt_tariff` and `opt_tariff_total`). That panel is the differenced one: a pair's observation is a year whose previous calendar year it also traded, so the first year of each consecutive run is not counted, and the years the \|Δ ln p\| ≥ 2 unit-value trim removed are not either -- a pair that trades every year of 1995–2024 contributes 29 values, not 30, and `total_trade` is not the pair's total trade over the period. Their ratio is the pair's number of panel observations. |
| `sigma` | Import-demand (substitution) elasticity of the product, **the same for every importer** since v0.16.0 (through v0.15.0 each importer × product cell had its own, shrunk toward one number) and, as in the model, for every exporter: the model's σ, also in `substitution_elasticity`. Each cell's σ is solved from the import block (Eq. (10)) of the Stage-2 objective at the estimated γ (`sigma_update`); the product's is the median of its n solutions in ln(σ − 1), moved toward the common level 3.538 by the weight K / (n + K) with K = 5.3, which leaves the median product 96% of its own value. Across products σ runs from 2.85 at the 10th percentile to 3.45 at the median and 4.55 at the 90th. One value per product is what reproduces: solved separately on 1995–2009 and on 2010–2024 the products' σ correlate at 0.93 (95% interval 0.82 to 0.97, 25 products), and between two halves of the importers at 0.82, while what a cell adds to its product does not carry over to the other period (`docs/results/sigma_product_census_0180.md`). At known truth, with errors of BACI's kind, the products' σ correlates with the true one at 0.87 and is off by 0.10 in ln(σ − 1) at the median product (`docs/results/known_truth_release.md`); where prices and sales move as BACI's do, it is −0.24 to 0.76 and 0.27 to 0.63 (`docs/results/known_truth_sigma_level.md`). **Its level is too high** (first section). The level also depends on the unit-value rule of the panel it is solved on, which drops changes with \|Δ ln p\| ≥ 2: with γ held at its final values the common σ is 3.93 with no such rule, 4.06 with a threshold of 3, 4.06 with 2 and 4.41 with 1.5 (2% subsample, `docs/results/sigma_update_sensitivity_census_0181.md`; solved at the first pass's γ with 2, as released, it is 3.62 there). It goes only weakly with outside measures of how easily buyers switch between origins: a loose guide to substitution, not a ranking (Known limitations). |
| `sigma_source` | Where the row's `sigma` comes from. `updated_product` on every row: the product's own σ (the `sigma` row). A product without a solved cell would carry the common level and read `updated_level`; this release has none. |
| `sigma_update` | The σ solved for the row's own cell: the minimiser of the import-block objective over σ at the estimated γ, before it is pooled over the product's importers. `NA` where the minimum lies at the cap or the floor and where the cell has no estimated exporter to solve it from. A single cell's value does not carry over from one period to another (the `sigma` row); it is here to rebuild the product's σ, or another average, from. Constant within an `importer × good` cell. |
| `sigma_stage1` | The σ the cell carried into the update: its Stage-1 σ, or the median of the usable Stage-1 estimates (2.47) where Stage 1 gave none. Constant within an `importer × good` cell. |
| `sigma_source_stage1` | Where `sigma_stage1` comes from: `estimated`, or `fallback_no_estimate`, `fallback_sigma_edge`, `fallback_sigma_pole` (no converged Stage-1 σ > 1, a Stage-1 σ on an edge of the (σ, ω) box, or within one standard error of the pole at σ = 1). |

A reader reproducing the headline numbers should find a median σ of 3.45 over the
1,240 products.

### The product-level table

`data/derived/product/baci_hs92_v202601_elast_hs4_product_summary.csv` has one row per HS4 product (1,240), built from the main table by `analysis/product_summary.R`: `substitution_elasticity` (the product's σ, also in `sigma_median`), `sigma_cells` and `sigma_weight` (how many importers it rests on, and the weight of their value against the common level), and the counts `n_cells` (importers), `n_rows` and `trade` (the sum of `avg_trade`) over every row of the main table. It has no demand elasticity, because that depends on the exporter's share of the market. The product is the level the estimates support (Known limitations). Read `good` as character.

Its supply side is in `product/…_product_supply_for_comparison.csv`, over the rows without a `trim_reason`: `gamma_median` (the median γ over directly estimated rows, `n_rows_estimated` of them) and `supply_elasticity_median` (1 / that), `opt_tariff_median` and `opt_tariff_total_median` (the medians over the product's cells). Estimated independently on 1995–2009 and on 2010–2024 (each period's own Stages 1, 2a and 2b, the same 25 products) product medians correlate at 0.60 for γ and 0.50 for `opt_tariff`, and the products' σ at 0.93: "reproduces" by the rule fixed in patch 0130 (`docs/results/product_window_census.md`). Between those periods a product's median γ differs by a median of 27% (98% at the 90th percentile) and its median `opt_tariff` by 17% (62%). Part of that is change over time, but it is the scale of uncertainty to read the values with: the ranking of products is better supported than the levels, and those are far too high (Known limitations, also for σ). Neither table carries intervals: for γ, resampling a product's importers would leave its prior, the main source of uncertainty, untouched and give far too narrow ones.

**There is no table by HS6 line.** Whether the lines of a heading differ in σ was tested on all of BACI, by what happens to sales over three years when all of an exporter's products get dearer. The third of the lines that lie highest in their heading by a σ of their own comes out only 0.10 (95% interval 0.02 to 0.19) above the lowest third, and 0.07 (−0.01 to 0.15) with the exporters' own averages taken out. By the rule fixed beforehand that does not settle it. Between products the same measure shows 0.70 (0.38 to 1.02), so little would be gained by going further down (`docs/results/sigma_line_census_v0170.md`; record §15).

### The supply file

`stage2b/…_supply_for_comparison.rds` holds what Soderbery's method gives on the supply side: the same rows as the main table in the same order, under the same three keys. **It is for comparison with papers that use the method. Do not take supply elasticities, market power or tariffs from it**: prices put the level of γ far lower (Known limitations). Through v0.16.1 these columns were in the main table; every value here is the one that v0.16.1 had there.

Leave out the rows with a `trim_reason` before any statistic. `read_country_table()` puts the two files together again, with the columns of earlier releases:

```r
source("R/country_table.R")
both <- read_country_table("data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds")
both <- both[is.na(both$trim_reason), ]     # 6855804 rows
```

| Column | Meaning |
|---|---|
| `supply_elasticity` | Since v0.16.1. **The supply elasticity the row's importer faces** from the row's exporter: by how many percent the exporter ships more to it when its price rises by 1%, the exporter's costs given. It is `1 / gamma`, whatever the exporter's market share and whatever it ships to other importers. Its median over the rows is 1.29, from 0.68 at the 10th percentile to 2.64 at the 90th. It holds what `gamma` holds: the pair's estimate, mostly pulled toward the product's value, or that value itself (`tier` 3), and no guide to how one exporter of a product differs from another (Known limitations). Use medians: an average depends on whether this or `gamma` is averaged (the mean of this column over the rows is 1.63, 1 / the mean of `gamma` 1.09). `gamma_se` is the standard error of `gamma`; for an interval here, invert the ends of that one. **Its level is far too low: do not use it** (Known limitations). |
| `gamma` | **Inverse export-supply elasticity** for the (importer, exporter, product) cell, Soderbery's γ: by how many percent the exporter's price rises when the importer buys 1% more from it. Lower-bounded near 0 by the optimizer and **unbounded above**; the most extreme 0.5% at each end are flagged in `trim_reason` and belong to no statistic in this README. γ is the *inverse* of an elasticity: the supply elasticity is 1 / γ, in `supply_elasticity` (median ≈ 1.290). Small γ means near-perfectly-elastic supply; large γ means strong importer market power. Most rows are shrunk toward a good-level prior — median `gamma_shrink_wt` 0.932, trade-weighted data share 0.262; see Known limitations. **Its level is far too high: do not use it** (Known limitations). |
| `gamma_se` | Sampling standard error of the shrinkage estimator for `gamma` (sandwich form `s² A⁻¹ J'WJ A⁻¹`, `A = J'WJ + λ/γ²`), with σ held at `sigma_used_for_gamma`. Read it together with `gamma_shrink_wt`: near 1, the estimate is mostly the good-level prior and a small `gamma_se` reflects that stability, not information about γ. |
| `gamma_se_status` | `"ok"` when the SE is usable. Otherwise `tier3_prior` (the row is the good-level prior; no SE), `non_converged` (the cell's optimizer did not converge; no SE), `boundary` (γ < 0.01) or `plateau` (γ > 5) — no SE is computed at either extreme —, or `insufficient_df`, `singular`, `negative_diag` or `not_computed` (the variance could not be formed). |
| `gamma_shrink_wt` | The ridge's share of the curvature at the optimum: 0 = the row's γ rests on the data alone, 1 = on the good-level prior alone. `NA` where `gamma_se_status` is `tier3_prior`, `non_converged` or `insufficient_df`; a row at one of γ's extremes (`boundary`, `plateau`) has a weight although it has no standard error. It is measured at the estimate: where the data are flat there, it is near 1 even if they pull γ away from the prior. That is rare on published rows: of those with a weight of 0.9 or more, half lie within 2.7% of the prior and 2.4% are more than a factor of two away. Among the rows the tail trim took out (`trim_reason`) it is common. |
| `tier` | Estimator-provenance tier of the row's exporter: `0` the cell's reference exporter, `1` dense (import + export moments; at least 3 usable changes in common with the reference exporter in this market and at least 2 other destinations for the good), `2` moderate (import moments only, shrunk; at least 3 such changes), `3` sparse (fewer; assigned the good-level prior; `convergence` = -1). Since v0.16.0 a change is usable where both exporters traded in the four consecutive years around it. The rows set to the prior are 47.7% of those without a `trim_reason` and have 1.1% of their trade. In a cell where every non-reference exporter is Tier 3 the reference row is imputed too and also carries `convergence` = -1. |
| `opt_tariff`, `opt_tariff_all` | Implied optimal tariff derived from (σ, γ): Soderbery's heterogeneous-exporter optimal-tariff statistic, a trade-weighted aggregate of γ across the cell's exporters (weights ∝ trade / (1 + γσ), trade being the pair's mean annual customs value over its years in the estimation panel, so a sporadic exporter weighs as much as a persistent one with the same annual value), **constant within an (importer, product) cell**, at the published σ and over the published rows. `opt_tariff` aggregates directly estimated exporters (tiers 0-2) only; `opt_tariff_all` includes Tier-3 imputations. Downstream of the estimates — treat as derived, not primary — and collapsing toward zero where supply identification floors ω (see Known limitations). **Its level is far too high: do not use it** (Known limitations). |
| `opt_tariff_total` | The same statistic with each exporter weighted by `total_trade` instead of its mean annual value, so an exporter that traded heavily for a few years weighs less than one that traded steadily for decades -- the average import share over the period, with the years an exporter is absent counted as zero. Over cells its median is 0.627, against 0.606 for `opt_tariff`: long-standing exporters tend to supply less elastically than brief ones. Constant within a cell, over the same directly estimated rows as `opt_tariff`, and `NA` where it is. |
| `trim_reason` | `NA` where the row's γ counts. The lowest and the highest 0.5% of γ are flagged here (`gamma_lo`, `gamma_hi`; `na_sigma_or_gamma` where there is none): **filter `is.na(trim_reason)` before use**. Every statistic of γ and the tariffs in this README, the summary and the product table does. The rows without a flag are the "published rows" of this README and the records. The flag is about γ alone, so the same rows of the main table are as good as any other. The rule looks at γ alone, not at trade. It reaches 15.4% of the cells with an estimate, takes out the largest supplier in 4.5% and moves `opt_tariff` by more than 10% in 11.4%; the median over all cells is 0.606 with it and 0.603 without (`docs/results/tail_trim_census_v0170.md`). The tariff columns of a flagged row hold its cell's value from before the trim, up to 490, where the published ones end at 11.8. |
| `sigma_used_for_gamma` | Since v0.16.0, there under the name `sigma_gamma`. The σ the row's γ was estimated at: the common level, 3.538, on every row. `gamma` and `gamma_se` go with this σ, `sigma` and the tariffs with the product's. The level of γ depends on it, and neither `gamma_se` nor the published γ shows how much. An exporter's prices and values tie γ and σ together without fixing either: behind the median γ, 0.775, stands a price that rises by 0.21% when demand rises by 1%, γ / (1 + σγ), and the same rise would mean a γ of 0.43 at σ = 2.5 and of 1.21 at σ = 4. At another σ the published γ's would move far less than that, because the ridge keeps them near their product's prior. So `gamma_se` says too little about the level of `gamma` (record §9); what prices say about it is in Known limitations. Estimating γ at the products' own σ would carry their noise into it: at known truth the products then rank worse (`docs/results/known_truth_sigma_target.md`). |
| `ref_exporter` | Reference exporter used in the supply system. |
| `gamma_exposure` | Number of moment rows that involve the row's γ: for a non-reference exporter `1` (its import row, Eq. (10)) or `2` (its import row and its export row, Eq. (11)); for the reference exporter the number of import rows in the cell (one per other estimated exporter), plus one where it has an export row of its own. Tier-2 rows carry `1`; a Tier-1 row with `1` is one whose export moment could not be built and is identified from the import side like a Tier-2 row; `NA` on the rows set to the prior and where the optimizer did not converge. |
| `convergence`, `obj_value` | Optimizer convergence code and objective value. |
| `gamma_v_resid` | How far the row's γ moved in the last pass of Stage 2b, \|ln γ − ln γ_prev\|. Each pass reads γ_V, the exporter's γ at its reference destination, from the table before it, and they run until one moves fewer than 1% of directly estimated rows and the `opt_tariff` of fewer than 1% of cells by more than 1%, at most twelve times; from the third on, a row that drops out of that lookup keeps its last value. Here the seventh met that rule: 27.9, 7.6, 2.8, 1.3, 0.8, 0.5 and 0.3% of rows and 53.7, 15.5, 6.1, 2.8, 1.7, 1.1 and 0.8% of cells moved by more than 1%, pass by pass (`docs/results/sigma_update_sensitivity_census_v0160.md`). The column is filled on the 3,583,833 directly estimated, converged, published rows: median 5.7e-08, 99th percentile 0.0019, below 0.01 on 99.7%. A large value marks a row that was still moving. |
| `gamma_se_total`, `sigma_robust`, `sigma_se`, `dgamma_dsigma` | The standard error with Stage 1's uncertainty about σ passed through, `sqrt(gamma_se² + (∂γ/∂σ · sigma_se)²)`, its two ingredients, and the flag that says whether it can be used. They need a standard error of σ, which Stage 1 gives and Stage 2's own solution does not. So since v0.12.0 the three numbers are `NA` on every row, and `sigma_robust` is `FALSE` on the estimated cells and `NA` on those imputed throughout. `gamma_se` is the standard error to read. |

The product table has a supply file, too: `product/…_product_supply_for_comparison.csv`, one row per product.

### Parquet copies (since v0.11.2)

Every table also ships as Parquet beside its `.rds` or `.csv` file -- `stage2b/…_fixed_sigma.parquet`, `stage1/…_feenstra_sigma.parquet`, `stage2a/…_regional_hs4_fixed_sigma.parquet`, `product/…_product_summary.parquet` and the two `…_supply_for_comparison.parquet` -- written from the published files by `scripts/export_parquet.R` and checked value for value against them. `good` is a string there (HS4 with its leading zero). In Python:

```python
import pandas as pd
base = "hf://datasets/impex-machina/trade-elasticities@v0.17.0/"
products = pd.read_parquet(base + "product/baci_hs92_v202601_elast_hs4_product_summary.parquet")
cars = pd.read_parquet(base + "stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.parquet",
                       filters=[("good", "==", "8703")])
```

The same paths work in DuckDB (`SELECT * FROM 'hf://datasets/impex-machina/trade-elasticities@v0.17.0/…'`), Polars and R's arrow or nanoparquet packages. The `.rds` files stay the canonical copies; the Hugging Face dataset viewer opens on the product-level table.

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
│   └── manifest.csv   # the 24 published data files, with SHA-256 checksums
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
(8)–(9) of Soderbery (2018), by `validation/stage2_structural_dgp.R`: **PASS** at rev `1e5d5ac`, 2026-10-13 (import + export sides, Eqs. (10) and (11) with the G1 sign correction; Test F, the export side against the primitives: exact on export values, the form shipped since v0.11.0 (residual at the truth at most 0.4% of the outcome), while the share form of the printed Eq. (8) misses by up to 10.0% when γ_I ≠ γ_V; seed 20260717). Regenerate with `Rscript validation/stage2_structural_dgp.R`.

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

- **The level of γ is far too high, so the main table has no supply side.** When a market buys 1% more from an exporter because demand there has grown, the price there rises by 0.010% (95% interval −0.009 to 0.030) over three years, not by the 0.42% that the estimated γ imply. Over one year and five, in both halves of the period and for importers of any size the gap is as wide. To match, every γ would have to be multiplied by 0.01 (0 to 0.032). The estimation cannot tell: where true supply is nearly flat it returns a median γ of 0.52 all the same. The supply files are for comparison: do not use their levels. An exporter's total sales move its prices little, too: by 0.028% (0.017 to 0.039) for each 1%. What raises all exporters' prices at once would not show, nor would costs that rise in one market where larger orders cost less (`docs/results/price_response_census_v0161.md`, `docs/results/exporter_supply_census_v0161.md`; record §14).
- **The level of σ is too high.** σ rests on prices and sales mirroring each other, and on BACI their lasting changes hardly correlate (−0.03 at the median product). Measured without the estimator (first section) it is lower over three years in every sample. That rests on supply as flat as prices show: at the steepest slope BACI has shown its two readings would be 6.2 and 2.1. If all that an exporter sells gets better, both come out too low. Changes in tariffs give less still at first, and 2.1 (1.5 to 2.7) after ten years ([Boehm, Levchenko and Pandalai-Nayar 2023](https://doi.org/10.1257/aer.20210225)). Differences in tariffs between countries give far more, 6.6 to 10.7 by class of product ([Fontagné, Guimbard and Orefice 2022](https://doi.org/10.1016/j.jinteco.2022.103593)), but they also hold what else two countries have in common. No better order is at hand: the products' own σ go with the published one at 0.41 and with v0.15.0's at 0.39 (`docs/results/sigma_exporter_prices_census_v0170.md`, `docs/results/sigma_order_own.md`; record §15).
- **What the published numbers support.** On synthetic panels built to the estimator's own assumptions, with one-off errors in the quantities as BACI's show them (3 panels, 36 products, 45 importers), the published σ, median γ and median `opt_tariff` of a product correlate with the true ones at 0.87, 0.56 and 0.77; between the importers of a product γ and `opt_tariff` do so at 0.33 and 0.24, and between the exporters of a cell γ at 0.09 (`docs/results/known_truth_release.md`). Where supply is nearly flat, as prices suggest for BACI, the products' three are 0.97, 0.26 and 0.38 (`docs/results/known_truth_flat_supply.md`). Where prices and sales hardly correlate, as on BACI, σ's is −0.24 to 0.76 (`docs/results/known_truth_sigma_level.md`). The panels are far smaller than BACI, so the figures are not its own. Prices bear out part of the products' order by γ: it goes with their own price response at a rank correlation of 0.39 (95% interval 0.33 to 0.45). The result is σ by product, for comparing products. In the supply file the order of products is a weak guide, and differences between exporters are none (record §1 and §4).
- **σ is one number per product.** What a single cell adds to its product's σ does not carry over from one period to the other, so none is published; importers may differ, but these data do not show how. `demand_elasticity` adds market shares to it, nothing else. The products' order comes back in other years and with other importers (the `sigma` row), but it goes only weakly with outside measures of how easily buyers switch between origins: at 0.08 (95% interval 0.02 to 0.14) with CEPII's tariff-based elasticities and at 0.28 (0.22 to 0.33) with Rauch's classes, against 0.25 and 0.37 for v0.15.0's products, which hardly differed in σ (`docs/results/sigma_order_census.md`). Some of the spread need not be σ: simulated products that share one σ but differ in how volatile their demand and supply are spread by 0.16 in ln(σ − 1), BACI's by 0.26 (`docs/results/known_truth_shock_variances.md`). Read a product's σ as a loose guide to substitution, not as a ranking. σ is solved once, at the γ of the first pass. Solved again at the final γ the common σ would be 4.06 instead of 3.62 on the 2% subsample, further from what trade shows, and at known truth the first solution is the closer one (`docs/results/known_truth_sigma_second_update.md`). (Record §13.)
- **σ at Stage 1: small-sample bias, weak instruments, the σ = 1 pole.** On simulated markets (`docs/methodology/liml_validation.md`) the estimator returns an estimate in 80.0%–100.0% of replications (a yield, not a recovery rate) and, conditional on success, the median σ bias runs from -38.0% to 30.4%, so no upward bias of the Feenstra–Broda–Weinstein kind should be assumed. 93.7% of cells fail the Stock–Yogo 10% maximal-size screen and 38.5% pass Grant–Soderbery's 25% rule; per-cell flags ship in the Stage-1 table. Since v0.12.0 the Stage-1 σ is not the published one; it starts Stage 2 (the `sigma_stage1` row). The Step-2 route overstates σ at known truth; it stays because the alternative predicts the other period's σ worse (record §1, §6 and the Step-2 route bullet after §4).
- **Estimator-provenance composition.** On the full universe, 28.9% of
  (importer, HS4) cells are identified at the HLIML interior and 16.1% (45,305 cells) by the
  Step 2 (Fuller LIML) fallback, of which 2.1% of the full universe (5,802 cells)
  are clamped at the σ/ω caps and report the cap, not an estimate; a further 20.1% (56,461 cells) are constrained boundary HLIML optima -- 15,490 on the ω floor, 6,399 at the σ cap, 34,572 at the ω cap -- routed where the closed-form HLIML point was inadmissible and Step 2 supplied no admissible ω (`final_source == "hliml_boundary"`; SEs from the HNCS sandwich projected onto the edge on 55,947 of them (σ on the ω edges, ω on the σ-cap edge); `edge_se_status` names the 514 where the projected curvature was not usable). Conditional on `status == "ok"` the interior rate is 44.4%. Headline σ medians are reported on the canonical 1,240-product universe (record §6).
- **Supply-side boundaries: two ends of the ω axis.** A point whose ρ exceeds (σ−1)/σ has no positive ω (it is the continuation past ω = +∞); since v0.7.0 such points are inadmissible and take the constrained boundary optimum, mostly at the ω cap. The ω floor holds 5.5% of cells (15,490 floor-edge optima, `adjust` 6, `omega_floored`); 13,069 cells report a Step-2 σ with ω undetermined and 2,462 floor-edge optima were reached from a beyond-∞ point (`boundary_corner`; filter them for supply-side uses). Where ω is floored, γ and `opt_tariff` collapse toward zero — an identification artifact, not an interior estimate (record §8).
- **Standard errors are conditional on σ.** `gamma_se` holds σ at the common level the γ's are estimated at (`sigma_used_for_gamma`). 51.5% of rows carry a clean cell-specific SE, 47.7% are the good-level prior with none (Tier 3, and reference rows of cells with nothing else to estimate) and 0.8% are extremes or non-converged fits. No SE includes the uncertainty about σ (the `gamma_se_total` row), and none says that the level is off (first point): read `gamma_se` as a lower bound, often as large as the estimate (record §9).
- **γ within a cell is a λ-dependent presentation.** The log-ridge (λ = 0.017) keeps the median row at a data share of 0.068 (trade-weighted 0.262); the within-cell spread of γ scales with λ while its ordering does not, and at known truth that ordering does not follow the true one. The pattern of exporters within a cell reproduces weakly within a period and not between periods (r = 0.19 between odd and even years, 0.03 between 1995–2009 and 2010–2024, 2% subsample) (record §3 and §4).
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
