---
license: cc-by-4.0
language:
  - en
tags:
  - economics
  - international-trade
  - trade-elasticities
  - tariffs
  - baci
pretty_name: "Trade Elasticities (BACI HS92 V202601)"
configs:
  - config_name: product_summary
    data_files: "product/baci_hs92_v202601_elast_hs4_product_summary.parquet"
    default: true
  - config_name: stage2b_country
    data_files: "stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.parquet"
  - config_name: stage1_country
    data_files: "stage1/baci_hs92_v202601_elast_country_hs4_feenstra_sigma.parquet"
  - config_name: stage2a_regional
    data_files: "stage2a/baci_hs92_v202601_elast_regional_hs4_fixed_sigma.parquet"
  - config_name: stage2b_supply_for_comparison
    data_files: "stage2b/baci_hs92_v202601_elast_country_hs4_supply_for_comparison.parquet"
  - config_name: product_supply_for_comparison
    data_files: "product/baci_hs92_v202601_elast_hs4_product_supply_for_comparison.parquet"
---

<!--
  AUTHORITATIVE SOURCE (post-v0.4.1 audit): this repo copy is the source
  of truth for the HuggingFace dataset card. Edit it in the release
  commit; scripts/hf_tag_release.py --card pushes it to the hub. Do not
  draft changelog entries hub-side: hub-only edits are what let this file
  fall four releases behind the live card (v0.2.0 -> v0.4.1 changelogs
  existed only on the hub until this note).
  Order (patch 0206): what the numbers are, the columns, the files, loading;
  use in a paper, license, citation; then the releases whose numbers are the
  current ones, newest first. Older releases, notes and corrections: docs/releases.md.
-->

# Trade Elasticities -- BACI HS92 V202601

Trade elasticities by HS4 product, importer and exporter, estimated from
CEPII BACI bilateral trade data (1995–2024), following Soderbery (2018) and
Grant & Soderbery (2024).

This dataset holds the **published outputs** of the estimation pipeline.
The code that produces them, full methodology, and replication
instructions live in the GitHub repository:

**https://github.com/impex-machina/trade-elasticities**

| There | |
|---|---|
| [`docs/methodology/estimator.md`](https://github.com/impex-machina/trade-elasticities/blob/main/docs/methodology/estimator.md) | the estimation from start to end: every step, equation and setting |
| [`paper/`](https://github.com/impex-machina/trade-elasticities/tree/main/paper) | tables and figures for a paper, what they support, and what a journal asks for |
| [`docs/replication.md`](https://github.com/impex-machina/trade-elasticities/blob/main/docs/replication.md) | how each file and each measurement is made again: the script, the command, what it needs and how long it takes |
| [`docs/own_data.md`](https://github.com/impex-machina/trade-elasticities/blob/main/docs/own_data.md) | the method on other trade data, and a check of any table of elasticities against prices |

## What each number is, and what it varies by

The main table (`stage2b_country`) has one row per importer, exporter and
product, but not every number in it differs from row to row. Its first columns
are the pair, the product and these three:

| Measure | Column | One value per | What it says |
|---|---|---|---|
| **Substitution elasticity**, σ | `substitution_elasticity` | **product** | How readily buyers switch between the exporters of a product when their prices change. The same number for every importer and every exporter. Often called the import-demand elasticity, but it is not what a single exporter faces: that is the next row. |
| **Demand elasticity an exporter faces** | `demand_elasticity` | **importer × exporter × product** | By how many percent the importer buys less from this exporter when its price rises by 1%. It is σ − (σ − 1) × `import_share`, the exporter's share of the importer's imports of the product. Within a product it differs **only because the shares do**: nothing on the demand side is estimated for a pair. |
| **Import share** | `import_share` | **importer × exporter × product** | The exporter's share of the importer's imports of the product, 1995–2024 taken together. It is the only thing that makes `demand_elasticity` differ between the exporters of a product. |

**The main table has no supply side, because prices do not bear out its level.** Soderbery's (2018) method also gives γ, the inverse of the supply elasticity that an importer faces from an exporter, and an optimal tariff made from it. But when a market buys 1% more from an exporter because demand there has grown, the exporter's price there rises by 0.01% (95% interval −0.01 to 0.03), not by the 0.42% that the estimated γ imply. To match, every γ would have to be multiplied by 0.01, or by 0.03 at most. Even a very large buyer can move an exporter's prices only a little: the exporter's price in one market rises by 0.03% (0.02 to 0.04) when it sells 1% more in all because its other markets have grown. So supply is close to perfectly elastic as far as average prices between two countries show, and the estimated γ and tariffs are far too high. A single supplier is another matter. In US import records the price at a given order size rises when more is bought, and larger orders cost less ([Ganapati and Hottman 2026](https://www2.census.gov/library/working-papers/2026/adrm/ces/CES-WP-26-17.pdf)); in average prices, which are all that BACI has, the two cancel. The estimates of supply are in a file of their own, for comparison with papers that use the method. What is in that file is below ("The columns of the supply file").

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
between two exporters of a product as a difference in market share. Soderbery (2018)
has one σ per importer and product; here it is one per product, because what a
single importer adds to it does not come back in other years. The `_elasticity`
columns are new in v0.16.1; for an earlier release compute them from `sigma`,
`gamma` and BACI.

**What the estimates support.** σ by product, for comparing products: what trade
shows on BACI bears out the differences between them, not the level (above). On
synthetic data with known elasticities and with errors like BACI's, a product's
σ correlates with the true one at 0.87, but only at −0.24 to 0.76 where prices
and sales hardly go together, as on BACI. On the supply side a product's median
γ and median `opt_tariff` correlate with the truth at 0.56 and 0.77, and at 0.26
and 0.38 where supply is nearly flat: the order of products is a weak guide
there. Between the importers of a product γ and `opt_tariff` correlate with the
truth at 0.33 and 0.24, and between the exporters of a market γ at 0.09: do not
read a single exporter's γ as information about that exporter. The repository's
README has the limitations in full.

## The columns of the main table

Every column of `stage2b_country`, with the level at which it varies. It has 6,892,008
rows, and all of them can be used. The README of the repository has the long
definitions.

| Column | One value per | Meaning |
|---|---|---|
| `importer`, `exporter` | row (key) | Numeric country codes, as in BACI. |
| `good` | row (key) | HS4 product code, text with leading zeros (`0302`). |
| `substitution_elasticity` | product | The substitution elasticity between the exporters of the product. **Its level is too high** (above). |
| `demand_elasticity` | importer × exporter × product | The demand elasticity the exporter faces in this market, `sigma - (sigma - 1) * import_share`. No standard error. **Its level is too high** (above). |
| `import_share` | importer × exporter × product | The exporter's share of the importer's imports of the product, value summed over 1995–2024. |
| `avg_trade`, `total_trade` | importer × exporter × product | The pair's mean and total trade over the years the estimation uses, in thousand US dollars. |
| `sigma` | product | The model's σ: the same number as `substitution_elasticity`. |
| `sigma_source` | product | Where `sigma` comes from; `updated_product` is the product's own. |
| `sigma_update` | importer × product | An ingredient: the σ solved for this importer alone, before pooling. It does not come back in other years: use it to build another average, not as a result. |
| `sigma_stage1`, `sigma_source_stage1` | importer × product | An ingredient: the first-stage σ the estimation started from, and where it came from. |

## The columns of the supply file

`stage2b_supply_for_comparison` has the same rows in the same order, under the same
keys: `importer`, `exporter` and `good`. **It is for comparison with papers that use
Soderbery's (2018) method. Do not take supply elasticities, market power or tariffs
from it**: prices put the level of γ far lower. Through v0.16.1 these columns were in
the main table. 36,204 rows are flagged in `trim_reason`; leave them out of any
statistic of γ or the tariffs.

| Column | One value per | Meaning |
|---|---|---|
| `supply_elasticity` | importer × exporter × product | The supply elasticity the importer faces from this exporter, `1 / gamma`. **Its level is far too low: do not use it.** Use medians, not means, over rows. |
| `gamma` | importer × exporter × product | The model's γ, the *inverse* supply elasticity (1 / `supply_elasticity`): by how many percent this exporter's price rises when the importer buys 1% more from it. The larger, the less supply responds. **Its level is far too high: do not use it.** |
| `gamma_se` | importer × exporter × product | The standard error of `gamma` (not of `supply_elasticity`), with σ held fixed; missing where `gamma` is the product's value or an extreme. |
| `gamma_se_status` | importer × exporter × product | `ok`, or why there is no standard error. |
| `gamma_shrink_wt` | importer × exporter × product | How much of `gamma` rests on the product's value: 0 none, 1 all; missing where `gamma` is that value, where the estimation did not converge and where it had too few moment rows for a variance. |
| `tier` | importer × exporter × product | How `gamma` was obtained: 0 the market's reference exporter, 1 and 2 estimated, 3 set to the product's value. |
| `opt_tariff` | importer × product | The optimal tariff σ and γ imply, over directly estimated exporters. **Its level is far too high: do not use it.** |
| `opt_tariff_all`, `opt_tariff_total` | importer × product | The same with the rows set to the product's value included, and with exporters weighted by `total_trade`. |
| `trim_reason` | importer × exporter × product | Missing where the row's γ counts; `gamma_lo` and `gamma_hi` mark the lowest and highest 0.5% of γ. **Keep the rows where it is missing.** It is about γ alone: the same rows of the main table are as good as any other. |
| `sigma_used_for_gamma` | the whole table | An ingredient: the one σ at which every γ was estimated (called `sigma_gamma` in v0.16.0). |
| `ref_exporter` | importer × product | The exporter the others are compared with in the estimation. |
| `gamma_exposure` | importer × exporter × product | Number of moment rows that involve this γ. |
| `convergence` | importer × exporter × product | 0 converged, -1 a row set to the product's value, anything else not converged. |
| `obj_value` | importer × product | The minimum of the estimation's objective; missing on rows set to the product's value. |
| `gamma_v_resid` | importer × exporter × product | How far the last pass of the estimation moved this γ. |
| `gamma_se_total`, `sigma_se`, `dgamma_dsigma`, `sigma_robust` | no value | A standard error that includes the uncertainty about σ, its parts and its flag. Since v0.12.0 there is none: the first three are missing throughout and the flag is never `TRUE`. |

**Two other tables have a `sigma` column, and it is not the main table's.** In
`stage1_country` it is the first-stage estimate for each importer and product:
where the estimation starts, not a result. So is `omega` there: a first-stage
inverse supply elasticity. In `stage2a_regional` `sigma` is the one value at
which the γ were estimated (`sigma_used_for_gamma` above), and `gamma` is by
region.

The product table (`product_summary`) has one row per product:
`substitution_elasticity` (the product's σ, also in `sigma_median`), `sigma_cells`
and `sigma_weight` (how many importers the σ rests on, and how much of it is their
own), and `n_cells` (its importers), `n_rows` and `trade`, over every row of the main
table. It has no demand elasticity, because that depends on the exporter's share of
the market. `product_supply_for_comparison` has its supply side: `gamma_median` (the
median γ over directly estimated rows, `n_rows_estimated` of them),
`supply_elasticity_median` (1 divided by it), `opt_tariff_median` and
`opt_tariff_total_median` (over its markets). Their levels are as far off as in the
country file.

## What's here

The authoritative index, with SHA-256 checksums, is `data/manifest.csv` in the
GitHub repo.

| Path | Description |
|---|---|
| `stage1/baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds` | Stage 1 sigma estimates (HLIML primary, Step 2 fallback) |
| `stage2a/baci_hs92_v202601_elast_regional_hs4_fixed_sigma.rds` | Stage 2a regional gamma with fixed sigma (since v0.16.0 at the common level of the re-solved sigma) |
| `stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` | The main table: by importer, exporter and product, the product's substitution elasticity, the demand elasticity the exporter faces and its import share, with sigma and what it was made from (without the supply side since v0.17.0) |
| `stage2b/..._supply_for_comparison.rds` | The supply side by Soderbery's method, for comparison only: gamma, its SE and shrinkage, 1/gamma, the optimal tariffs (since v0.17.0; in the main table before) |
| `stage2b/..._summary.rds` / `.txt` | Summary statistics of the main table and of the run (binary + human-readable) |
| `stage2b/..._sigma_update_passes.csv` | The sigma update's pass log: cells profiled / updated / at the floor / at the cap, the level, B and b_full, the rules the pass ran under (since v0.12.0) |
| `stage2b/..._gamma_v_refresh.csv` | The gamma_V refreshes after the update: each refresh's step in gamma and opt_tariff (since v0.13.0) |
| `stage2b/..._sigma_by_product.csv` | Per product: cells solved, the median of their own sigma, the weight n / (n + K), the published sigma (since v0.16.0) |
| `stage2b/..._sigma_track.csv` | The step that set one sigma per product: the common level, K, the products with a value of their own (since v0.16.0) |
| `product/baci_hs92_v202601_elast_hs4_product_summary.csv` | Product-level (HS4) companion table: substitution elasticity and counts per product (since v0.11.1; without the supply side since v0.17.0) |
| `product/..._product_supply_for_comparison.csv` | Its supply side, for comparison only: median gamma, supply elasticity and optimal tariffs per product (since v0.17.0) |
| `stage1/`, `stage2a/`, `stage2b/`, `product/` `….parquet` | Parquet copies of the six tables above, checked value for value against them (since v0.11.2; the `.rds` / `.csv` are canonical) |
| `validation/liml_validation_tier1a.csv` | Synthetic recovery: Tier 1a sigma grid |
| `validation/liml_validation_tier1b.csv` | Synthetic recovery: Tier 1b sample-size convergence |
| `validation/se_calibration_mc_summary.csv` | SE calibration Monte Carlo (5 regimes x 4 formulas) |
| `validation/se_calibration_mc_per_param.csv` | Per-parameter calibration detail |
| `validation/bootstrap_se_summary.csv` | Exporter-cluster bootstrap of the Stage-1 standard errors: ratio-by-stratum summary (run of 2026-10-10; the Stage-1 table has not changed since) |
| `validation/bootstrap_se_cells.csv` | The same bootstrap: per-cell detail (750 cells) |

The viewer and `datasets.load_dataset()` read the six Parquet tables. The
six files under `validation/` are read directly, for example with
`pandas.read_csv("hf://datasets/impex-machina/trade-elasticities/validation/bootstrap_se_summary.csv")`.
Until 2026-12-26 this card listed them as configurations too; those did not
load, because `datasets` reads every configuration of a repository in one
format, here Parquet.

There is no table by HS6 line. Whether the lines of a heading differ in σ was tested on all of
BACI, and by the rule fixed beforehand that does not settle it (`docs/results/sigma_line_census_v0170.md`).

## Loading the outputs in R

The recommended path is to clone the GitHub repo and use the bundled
loader, which reads the manifest and verifies checksums:

```r
# from the repo root, after renv::restore()
source("R/load_outputs.R")
load_outputs()                       # downloads all manifested files to data/derived/
x <- readRDS("data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds")
head(x)
```

To pull a single file directly from this dataset without the repo:

```r
url <- paste0("https://huggingface.co/datasets/impex-machina/",
              "trade-elasticities/resolve/main/",
              "stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds")
tmp <- tempfile(fileext = ".rds")
download.file(url, tmp, mode = "wb")
x <- readRDS(tmp)
head(x)
```

`main` is the latest release: use that one. The earlier releases stay here under
their versions (v0.3.0 on) so that results made with them can be reproduced; their
numbers are superseded (see "If you used an earlier release"). To read one, put its tag
in place of `main` (`resolve/v0.10.2/`) or pass `revision = "v0.10.2"` to
`huggingface_hub`'s `hf_hub_download()` or `datasets.load_dataset()`.

The validation CSVs' `good` column is an HS4 code with leading zeros (`0102`). The
dataset viewer and `datasets` infer it as an integer (`102`), so read it as a
string: `data.table::fread(path, colClasses = list(character = "good"))` in R,
`pandas.read_csv(path, dtype={"good": str})` in Python.

## Raw BACI data is NOT here

The raw CEPII BACI HS92 V202601 trade data is **not** redistributed in
this dataset (it is CEPII's to distribute, and it is large). Download it
directly from CEPII:

**https://www.cepii.fr/CEPII/en/bdd_modele/bdd_modele_item.asp?id=37**

Put its folder, named `BACI_HS92_V202601`, beside your clone of the repo, as
`docs/replication.md` has it, and pass its path to the pipeline (`--data`).

## Using the data in a paper

- **Which number.** `substitution_elasticity` for how readily buyers switch between the exporters of a
  product, `demand_elasticity` for what one exporter faces in one market. Nothing in the supply files
  measures supply, market power or optimal tariffs.
- **For what.** To order products or sort them into groups. Where the level matters, take 1.5 off every σ
  for the ten years after a change, 1.6 to 2.6 for three, not going below 1, and show the result both ways.
- **What not to read into it.** A difference between two importers or two exporters of a product is a
  difference in market share, not in taste.
- **What to state.** The release (`v0.17.0`), that σ is one number per HS4 product, and that its level is
  too high by outside measures.

[`paper/README.md`](https://github.com/impex-machina/trade-elasticities/blob/main/paper/README.md) in the
repository has a paragraph ready to be adapted, the exhibits and the bibliography.

## License

Data in this dataset: **CC BY 4.0**. The pipeline code (in the GitHub
repo) is licensed separately under **MIT**.

## Citation

If you use these data, please cite the dataset, with the release you used (there is
no DOI yet):

> impex-machina (2026). *Trade Elasticities (BACI HS92 V202601)*, v0.17.0 [Data set].
> Hugging Face. https://huggingface.co/datasets/impex-machina/trade-elasticities

```bibtex
@misc{impexmachina_data,
  author       = {{impex-machina}},
  title        = {Trade Elasticities ({BACI} {HS92} {V202601})},
  year         = {2026},
  version      = {v0.17.0},
  howpublished = {Data set, Hugging Face},
  url          = {https://huggingface.co/datasets/impex-machina/trade-elasticities}
}
```

and the sources it is built on:

- Soderbery, A. (2018). Trade elasticities, heterogeneity, and optimal
  tariffs. *Journal of International Economics*, 114, 44-62.
  https://doi.org/10.1016/j.jinteco.2018.04.008
- Grant, M. & Soderbery, A. (2024). Heteroskedastic supply and demand
  estimation: Analysis and testing. *Journal of International
  Economics*, 150, 103817. https://doi.org/10.1016/j.jinteco.2023.103817
- Gaulier, G. & Zignago, S. (2010). BACI: International Trade Database at the
  Product-Level. The 1994-2007 Version. CEPII Working Paper 2010-23. (The data:
  BACI, HS92, release 202601.)

## If you used an earlier release

| Releases | Against the current numbers |
|---|---|
| v0.16.0, v0.16.1 | the same estimates. v0.16.1 has the supply side in the main table; v0.16.0 has no `_elasticity` columns |
| v0.12.0 to v0.15.0 | other σ, one per importer and product and pulled toward a single number: the median product has 2.7 instead of 3.5, because one-off errors in BACI's quantities pulled σ down. Optimal tariffs higher |
| v0.3.0 to v0.11.4 | σ from the first stage alone, one per importer and product; γ and tariffs from other settings, some with errors that a later release corrected |

Do not mix releases within one analysis. What each release changed, and what was corrected afterwards, is in
the repository's [`docs/releases.md`](https://github.com/impex-machina/trade-elasticities/blob/main/docs/releases.md).

## Releases

The records and settings that an entry names are those of that release. They are in the
repository under its tag; later versions may no longer have them.

> **v0.17.0 (2026-12-29).** The supply side leaves the main table. No re-estimation; no elasticity changes. *Why.*
> Prices put the level of γ far below the estimates, for a pair (first section above) and for all that an
> exporter sells, so the supply elasticities and optimal tariffs that the table offered could not be used at face
> value. *What.* `gamma`, `supply_elasticity`, `opt_tariff` and the 17 other columns that belong to them are in
> `stage2b/…_supply_for_comparison`, for comparison with papers that use Soderbery's (2018) method: the same 6,892,008
> rows in the same order, under the same keys. The main table keeps its path, the elasticities `substitution_elasticity`
> and `demand_elasticity`, `import_share`, the two trade columns, and `sigma` with what it was made from. Together the two
> files are v0.16.1's table, value for value (`scripts/split_supply_side.R` writes nothing otherwise). *Every row of the
> main table can be used.* `trim_reason` marks extreme γ, so it is in the supply file; the 36,204 rows it marks have
> demand elasticities as good as any other. *The product table* is split the same way
> (`product/…_product_supply_for_comparison`), and its `n_cells`, `n_rows` and `trade` now count every row of the main
> table. *What breaks.* Code that reads a supply column or `trim_reason` from the main table or the product table: read the
> supply file as well, or stay on v0.16.1. In R, `read_country_table()` (`R/country_table.R` in the repository) puts the two
> country files together. The summary files (`…_summary.txt` / `.rds`) are the earlier ones with a note on the supply
> side; Stages 1 and 2a and the validation files are those of v0.16.1.
> Data revision: `f5d16c2c11ee8df73a6aef2e21a33c35564e7ea6`. **v0.16.1 remains available pinned at revision `cdbb3f3ba50c7490e53759a3b42f602e0b375eef`.**
>
> **v0.16.1 (2026-12-27).** No re-estimation; no existing number changes. The elasticities get plain names, first
> in the Stage-2b table after the pair and the product. `substitution_elasticity` is σ, one per product.
> `demand_elasticity` is what an exporter faces in a market, `sigma - (sigma - 1) * import_share`: the model's own
> demand equation at the exporter's share of the importer's imports of the product over 1995–2024 (Soderbery
> 2018, Eqs. (1) and (2)); nothing is estimated for it, and within a product it differs only because the shares
> do. `supply_elasticity` is what an importer faces from an exporter, `1 / gamma`. The table had one σ per
> product and an inverse, γ, and left it to the reader what a pair faces. `import_share` is new too. The product
> table gains `substitution_elasticity` and `supply_elasticity_median`. `sigma_gamma`, a name one day old that reads
> like a mixture of the two parameters, is now `sigma_used_for_gamma`. `sigma`, `gamma` and every other column
> keep their names and values; the columns of both tables are in a new order. This card and the README now open
> with what each number varies by and how the names work, and this card lists every column. Added by
> `scripts/add_elasticities.R` (patch 0188; `docs/methodology/stage2_country.md`, "The elasticities by pair"), which
> writes nothing unless every pair is found in the trade data, the shares of each market add up to 1 and every
> other column is unchanged; the estimator writes them itself from now on. The Parquet copies follow, and so do
> the two summary files (`…_summary.txt` / `.rds`): v0.16.0's gave the number of importer × product cells as the
> number of "unique sigma" (232,240; σ has 1,240 values, one per product). The other files are those of v0.16.0.
> How the elasticities behave in the table: `docs/results/elasticities_census_v0161.md`.
> Data revision: `cdbb3f3ba50c7490e53759a3b42f602e0b375eef`. **v0.16.0 remains available pinned at revision
> `0486ccd87c49c9bc27b2448e1e14ab265396430d`.**
>
> **v0.16.0 (2026-12-26).** Stage 2 estimated again on the v0.15.0 Stage-1 table, from moments that carry
> no one-off error in the quantities, with one σ per product. (1) *Why.* BACI's quantities behave as if
> they carried errors that last one year (`docs/releases.md`, "Corrections (2026-12-23)"). Through v0.15.0 the second
> moments behind σ and γ were products of annual changes, in which such an error is squared; that pulled
> the published σ down and `opt_tariff` up. Since v0.16.0 every second moment of Stage 2 is an annual
> change times the three-year change around it, which share no error (`--stage2-moment-window 3`; the
> repo's `docs/methodology/stage2_country.md`, "Noise in unit values"). On known-truth panels with such
> errors the products' σ now correlates with the true one at 0.87 (v0.15.0's settings: 0.66), their median
> γ at 0.56 (0.59) and their median `opt_tariff` at 0.77 (0.74); the median product's `opt_tariff` is 39%
> too high instead of 114% (`docs/results/known_truth_release.md`). (2) *One σ per product.* `sigma` is
> the same for every importer of a product: the median of its importers' own solutions (`sigma_update`),
> pulled toward the common level where they are few, with weight 5.3 / (n + 5.3). A product's σ comes back
> in other years and with other importers; what an importer adds to it does not
> (`docs/results/sigma_product_census_0180.md`). Every γ was estimated at the common level, 3.538, which
> the new column `sigma_gamma` holds. σ is solved once, at the γ of the first pass: solved again at the
> final γ its common level would be 4.06 instead of 3.62 on the 2% sample, and at known truth the first
> solution is the closer one (`docs/results/known_truth_sigma_second_update.md`), so its level is
> uncertain. The products' order goes only weakly with outside measures of substitution, at 0.08 with
> CEPII's tariff-based elasticities and at 0.28 with Rauch's classes (v0.15.0's products, which hardly
> differed: 0.25 and 0.37; `docs/results/sigma_order_census.md`): read a product's σ as a loose guide, not
> as a ranking. `sigma_source` reads `updated_product`. Two files are new: `_sigma_by_product.csv` (each
> product's own σ, its weight and the published one) and `_sigma_track.csv` (the record of that step); in
> the product table `sigma_cells` and `sigma_weight` replace `share_cells_own_sigma`. (3) *The ridge* is
> 0.017 (0.0085 in Stage 2a) instead of 0.1 and 0.05, which leaves the median row about the ridge share it
> had, because the new moments weigh less; and the optimizer searches in ln γ with the exact gradient,
> which finds lower objectives in large cells (`docs/results/stage2_search_census.md`). (4) *The refreshes
> of γ_V*: seven refreshes, the seventh of which met the stop rule: they moved 27.9, 7.6, 2.8, 1.3, 0.77,
> 0.51 and 0.35% of directly estimated rows by more than 1%, and the `opt_tariff` of 53.7, 15.5, 6.1, 2.8,
> 1.7, 1.1 and 0.81% of cells. (5) *The price.* A usable change now needs four consecutive years of the
> exporter and its reference: 47.1% of rows are Tier 3, set to the product's prior (v0.15.0: 26.4%), with
> 0.9% of trade (0.2%). Numbers (v0.15.0 → v0.16.0): published rows 6,841,382 → 6,855,804; the median
> product's σ 2.68 → 3.45 (10th to 90th percentile 2.85 to 4.55); its γ 0.95 times v0.15.0's and its
> `opt_tariff` 0.82 times, with rank correlations of 0.97 and 0.96; over rows the median γ 0.8262 →
> 0.7754, `opt_tariff` 0.8985 → 0.6953 and σ 2.6635 → 3.4642. Product medians estimated on 1995–2009 and
> on 2010–2024 (2% sample) correlate at 0.60 for γ and 0.50 for `opt_tariff` (reproduces;
> `docs/results/product_window_census.md`). Release gate PASS (`docs/results/gate_v0160.md`); the run is
> `rc/v0.16.0rc1/out_U/` on S3 (about 50 minutes on the box). `--defaults-of v0.15.0` gives the earlier
> settings. Data revision: `0486ccd87c49c9bc27b2448e1e14ab265396430d`. **v0.15.0 remains available pinned at revision
> `f6989f1d15442b957a3d28e371854cf935dc6e08`.**
