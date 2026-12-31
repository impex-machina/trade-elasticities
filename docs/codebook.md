<!-- GENERATED from docs/codebook.template.md and results/*.json by scripts/build_readme.R: edit the template. -->
# Codebook

Every column of every data file, as published on
[Hugging Face](https://huggingface.co/datasets/impex-machina/trade-elasticities) with release
v0.17.0. How each file is made is in [`replication.md`](replication.md), section 2; what its
numbers can be used for, in the [README](../README.md).

**Most uses need one file:** the main table, or the product table where one number per product is
enough. The others hold what these two were made from, and what is there for comparison only.

| File | One row per | Rows | Columns |
|---|---|---|---|
| `stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma` | importer, exporter and product | 6,892,008 | [the main table](#the-main-table) |
| `product/baci_hs92_v202601_elast_hs4_product_summary` | product | 1,240 | [the product table](#the-product-table) |
| `stage2b/baci_hs92_v202601_elast_country_hs4_supply_for_comparison` | importer, exporter and product | 6,892,008 | [the supply file](#the-supply-file) |
| `product/baci_hs92_v202601_elast_hs4_product_supply_for_comparison` | product | 1,240 | [supply by product](#supply-by-product) |
| `stage1/baci_hs92_v202601_elast_country_hs4_feenstra_sigma` | importer and product | 280,649 | [Stage 1](#stage-1) |
| `stage2a/baci_hs92_v202601_elast_regional_hs4_fixed_sigma` | importing region, exporting region and product | 428,035 | [Stage 2a](#stage-2a) |
| `stage2b/…_summary` and four logs | | | [records of the run](#records-of-the-run) |
| six files in `validation/` | | | [validation](#validation) |

The six tables come twice, with the same columns and values: as `.rds` for R (the two by product as
`.csv`), and as `.parquet`.

## In all files

- **Product.** `good` is a four-digit heading (HS4) of the Harmonized System of 1992, stored as text
  with its leading zero: `"0302"`, not `302`. Read it as text; as a number it no longer matches
  chapters 01 to 09.
- **Country.** `importer` and `exporter` are the numeric codes of BACI, stored as text. Most are those
  of ISO 3166. Among the exceptions the United States is 842, France 251, India 699, Switzerland 757
  and Norway 579, and Taiwan is in 490 (*Other Asia, not elsewhere specified*). The names are in
  `country_codes_V202601.csv`, which comes with BACI. **In the Stage 1 file `importer` is a number:**
  turn it into text before joining. In the Stage 2a file both are [regions](#stage-2a).
- **Value** is in thousands of current US dollars, free on board, as in BACI.
- **Market** means one importer's imports of one product. Code and older notes say *cell*.
- **Missing** is `NA` in the `.rds` files, empty in the `.csv` files and null in Parquet.
- **σ** (`sigma`) is the elasticity of substitution between the exporters of a product. **γ**
  (`gamma`) is the inverse of an exporter's supply elasticity in a market: by how many percent its
  price rises when the importer buys 1% more from it. That is 1% more in quantity; for 1% more by
  value the price rises by γ / (1 + γ) percent. **ω** (`omega`) is what γ is called in Stage 1, where
  all exporters of a market share one.
- **Log** means the natural logarithm, Δ a change from one year to the next.

## The main table

`stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma`

| Column | Type | Meaning |
|---|---|---|
| `importer`, `exporter` | text | Country codes of BACI. |
| `good` | text | HS4 product, **as text with its leading zero** (`"0302"`, not `302`). |
| `substitution_elasticity` | number | **σ, how readily buyers switch between the exporters of the product.** One number per product. **Its level is too high** (README, first section). |
| `demand_elasticity` | number | **The demand elasticity this exporter faces in this market**, σ − (σ − 1) × `import_share`: by how many percent the importer buys less from it when its price rises by 1%. **Its level is too high** (README, first section). |
| `import_share` | 0 to 1 | The exporter's share of the importer's imports of the product, 1995–2024 together. |
| `avg_trade`, `total_trade` | 1,000 US dollars | The pair's mean and total trade over the years that the estimation uses, which are not all in which it traded. |
| `sigma` | number | The model's σ, the same number as `substitution_elasticity`. **Its level is too high** (README, first section). |
| `sigma_source` | text | Where the row's σ comes from. |
| `sigma_update` | number | The σ solved for this market alone; the product's is made from its markets'. By itself it does not come back in other years. |
| `sigma_stage1`, `sigma_source_stage1` | number, text | The σ that the estimation started from in this market, and where that came from. |

**`substitution_elasticity`** is the model's σ under a name that says what it is, the same value as `sigma`, where its estimation is described. **Its level is too high** (README, first section).

**`demand_elasticity`.** Since v0.16.1. **The demand elasticity the row's exporter faces** in the row's market: by how many percent the importer buys less from it when its price rises by 1%, the other exporters' prices and the importer's spending on imports of the product given. It is `sigma - (sigma - 1) * import_share`: close to σ for a small supplier, close to 1 for one that supplies nearly everything. Nothing in it is estimated for the pair: within a product the rows differ only because the shares do, so a difference between two exporters is a difference in market share. At the median row it is 0.12% below σ; weighted by trade its median is 3.18 against 3.68 for σ, because most trade comes from large suppliers (`docs/results/elasticities_census_v0170.md`). It has no standard error, because the published σ has none. **Its level is too high** (README, first section).

**`import_share`.** The exporter's share of the importer's imports of the product: its value in BACI summed over 1995–2024, over that of all exporters (flows with a recorded quantity, the data the estimation starts from). Exporters without a row in this table count in the total. For the elasticity in a single year put that year's share into the formula of `demand_elasticity`; `scripts/demand_by_year.R` does so for every pair and year.

**`avg_trade`, `total_trade`.** The pair's mean and total customs value over its observations in the Stage-2 estimation panel (in the supply file, the weights of `opt_tariff` and `opt_tariff_total`). That panel is the differenced one: a pair's observation is a year whose previous calendar year it also traded, so the first year of each consecutive run is not counted, and the years the |Δ ln p| ≥ 2 unit-value trim removed are not either: a pair that trades every year of 1995–2024 contributes 29 values, not 30, and `total_trade` is not the pair's total trade over the period. Their ratio is the pair's number of panel observations.

**`sigma`.** Import-demand (substitution) elasticity of the product, **the same for every importer** since v0.16.0 (through v0.15.0 each importer × product cell had its own, shrunk toward one number) and, as in the model, for every exporter: the model's σ, also in `substitution_elasticity`. Each cell's σ is solved from the import block (Eq. (10)) of the Stage-2 objective at the estimated γ (`sigma_update`); the product's is the median of its n solutions in ln(σ − 1), moved toward the common level 3.538 by the weight K / (n + K) with K = 5.3, which leaves the median product 96% of its own value. Across products σ runs from 2.85 at the 10th percentile to 3.45 at the median and 4.55 at the 90th. One value per product is what reproduces: solved separately on 1995–2009 and on 2010–2024 the products' σ correlate at 0.93 (95% interval 0.82 to 0.97, 25 products), and between two halves of the importers at 0.82, while what a cell adds to its product does not carry over to the other period (`docs/results/sigma_product_census_0180.md`). At known truth, with errors of BACI's kind, the products' σ correlates with the true one at 0.87 and is off by 0.10 in ln(σ − 1) at the median product (`docs/results/known_truth_release.md`); where prices and sales move as BACI's do, it is −0.24 to 0.76 and 0.27 to 0.63 (`docs/results/known_truth_sigma_level.md`). **Its level is too high** (README, first section). The level also depends on the unit-value rule of the panel it is solved on, which drops changes with \|Δ ln p\| ≥ 2: with γ held at its final values the common σ is 3.93 with no such rule, 4.06 with a threshold of 3, 4.06 with 2 and 4.41 with 1.5 (2% subsample, `docs/results/sigma_update_sensitivity_census_0181.md`; solved at the first pass's γ with 2, as released, it is 3.62 there). It goes only weakly with outside measures of how easily buyers switch between origins: a loose guide to substitution, not a ranking (README, *Known limitations*).

**`sigma_source`.** `updated_product` on every row: the product's own σ (see `sigma`). A product without a solved cell would carry the common level and read `updated_level`; this release has none.

**`sigma_update`.** The σ solved for the row's own cell: the minimizer of the import-block objective over σ at the estimated γ, before it is pooled over the product's importers. `NA` where the minimum lies at the cap or the floor and where the cell has no estimated exporter to solve it from. A single cell's value does not carry over from one period to another (see `sigma`); it is here to rebuild the product's σ, or another average, from.

**`sigma_stage1`.** The σ the cell carried into the update: its Stage-1 σ, or the median of the usable Stage-1 estimates (2.47) where Stage 1 gave none.

**`sigma_source_stage1`.** Where `sigma_stage1` comes from: `estimated`, or `fallback_no_estimate`, `fallback_sigma_edge`, `fallback_sigma_pole` (no converged Stage-1 σ > 1, a Stage-1 σ on an edge of the (σ, ω) box, or within one standard error of the pole at σ = 1).

## The product table

`product/baci_hs92_v202601_elast_hs4_product_summary`

| Column | Type | Meaning |
|---|---|---|
| `good` | text | The product. |
| `substitution_elasticity`, `sigma_median` | number | σ of the product, the same number under two names. **Its level is too high** (README, first section). |
| `sigma_cells` | whole number | Importers whose own σ it is made from. |
| `sigma_weight` | 0 to 1 | The weight of their median; the rest is the common level. |
| `n_cells`, `n_rows` | whole number | Importers and rows of the product in the main table. |
| `trade` | 1,000 US dollars | `avg_trade`, summed over these rows. |

Built from the main table by `analysis/product_summary.R`. It has no demand elasticity, because that
depends on the exporter's share of the market.

## The supply file

`stage2b/baci_hs92_v202601_elast_country_hs4_supply_for_comparison`

What Soderbery's method gives on the supply side: the same rows as the main table in the same order,
under the same three keys. **It is for comparison with papers that use the method. Do not take supply
elasticities, market power or tariffs from it**: prices put the level of γ far lower
([README](../README.md#known-limitations), *Known limitations*). Through v0.16.1 these columns were in the main table; every value here is the one that v0.16.1 had there.
Leave out the rows with a `trim_reason` before any statistic.

| Column | Type | Meaning |
|---|---|---|
| `importer`, `exporter`, `good` | text | The keys, as in the main table. |
| `supply_elasticity` | number | 1 / γ: by how many percent the exporter ships more to this importer when its price rises by 1%. **Far too low: do not use it.** |
| `gamma` | number | γ, the inverse of that: by how many percent the exporter's price rises when the importer buys 1% more from it, in quantity. **Far too high: do not use it.** |
| `gamma_se` | number | Standard error of `gamma`, σ being given. |
| `gamma_se_status` | text | `ok`, or why there is no standard error. |
| `gamma_shrink_wt` | 0 to 1 | How much of the estimate is the product's prior: 0, the data alone; 1, the prior alone. |
| `tier` | 0 to 3 | What the row's γ rests on. 0: the market's reference exporter. 1: import and export side. 2: import side only. 3: nothing of its own; it is the prior. |
| `opt_tariff` | share of the price | The importer's optimal tariff on the product by Soderbery's formula (0.6 is 60%), from the exporters with an estimate of their own. One number per market. **Far too high: do not use it.** |
| `opt_tariff_all` | share of the price | The same with the exporters of tier 3. |
| `opt_tariff_total` | share of the price | The same as `opt_tariff`, exporters weighted by all their trade and not by its yearly mean. |
| `trim_reason` | text | Missing where the row's γ counts; `gamma_lo` and `gamma_hi` mark the lowest and highest 0.5%. **Leave marked rows out.** |
| `sigma_used_for_gamma` | number | The σ at which γ was estimated, the same on every row. |
| `ref_exporter` | text | The market's reference exporter, with which the others are compared. |
| `gamma_exposure` | whole number | Number of equations that contain the row's γ. |
| `convergence` | whole number | 0: the search converged. −1: set to the prior. Other numbers: it did not converge. |
| `obj_value` | number | The objective at the solution. One number per market. |
| `gamma_v_resid` | number | How far γ moved in the last pass, in logs. |
| `gamma_se_total`, `sigma_se`, `dgamma_dsigma` | number | Empty in this release. |
| `sigma_robust` | true/false | Never true in this release. |

**`supply_elasticity`.** Since v0.16.1. **The supply elasticity the row's importer faces** from the row's exporter: by how many percent the exporter ships more to it when its price rises by 1%, the exporter's costs given. It is `1 / gamma`, whatever the exporter's market share and whatever it ships to other importers. Its median over the rows is 1.29, from 0.68 at the 10th percentile to 2.64 at the 90th. It holds what `gamma` holds: the pair's estimate, mostly pulled toward the product's value, or that value itself (`tier` 3), and no guide to how one exporter of a product differs from another (README, *Known limitations*). Use medians: an average depends on whether this or `gamma` is averaged (the mean of this column over the rows is 1.63, 1 / the mean of `gamma` 1.09). `gamma_se` is the standard error of `gamma`; for an interval here, invert the ends of that one. **Its level is far too low: do not use it** (README, *Known limitations*).

**`gamma`.** **Inverse export-supply elasticity** for the (importer, exporter, product) cell, Soderbery's γ. Lower-bounded near 0 by the optimizer and **unbounded above**; the most extreme 0.5% at each end are flagged in `trim_reason` and belong to no statistic in README and records. The supply elasticity is 1 / γ, in `supply_elasticity` (median ≈ 1.290). Small γ means near-perfectly-elastic supply; large γ means strong importer market power. Most rows are shrunk toward a good-level prior — median `gamma_shrink_wt` 0.932, trade-weighted data share 0.262. **Its level is far too high: do not use it** (README, *Known limitations*).

**`gamma_se`.** Sampling standard error of the shrinkage estimator for `gamma` (sandwich form `s² A⁻¹ J'WJ A⁻¹`, `A = J'WJ + λ/γ²`), with σ held at `sigma_used_for_gamma`. Read it together with `gamma_shrink_wt`: near 1, the estimate is mostly the good-level prior and a small `gamma_se` reflects that stability, not information about γ.

**`gamma_se_status`.** `"ok"` when the SE is usable. Otherwise `tier3_prior` (the row is the good-level prior; no SE), `non_converged` (the cell's optimizer did not converge; no SE), `boundary` (γ < 0.01) or `plateau` (γ > 5) — no SE is computed at either extreme —, or `insufficient_df`, `singular`, `negative_diag` or `not_computed` (the variance could not be formed).

**`gamma_shrink_wt`.** The ridge's share of the curvature at the optimum: 0 = the row's γ rests on the data alone, 1 = on the good-level prior alone. `NA` where `gamma_se_status` is `tier3_prior`, `non_converged` or `insufficient_df`; a row at one of γ's extremes (`boundary`, `plateau`) has a weight although it has no standard error. It is measured at the estimate: where the data are flat there, it is near 1 even if they pull γ away from the prior. That is rare on published rows: of those with a weight of 0.9 or more, half lie within 2.7% of the prior and 2.4% are more than a factor of two away. Among the rows the tail trim took out (`trim_reason`) it is common.

**`tier`.** Estimator-provenance tier of the row's exporter: `0` the cell's reference exporter, `1` dense (import + export moments; at least 3 usable changes in common with the reference exporter in this market and at least 2 other destinations for the good), `2` moderate (import moments only, shrunk; at least 3 such changes), `3` sparse (fewer; assigned the good-level prior; `convergence` = -1). Since v0.16.0 a change is usable where both exporters traded in the four consecutive years around it. The rows set to the prior are 47.7% of those without a `trim_reason` and have 1.1% of their trade. In a cell where every non-reference exporter is Tier 3 the reference row is imputed too and also carries `convergence` = -1.

**`opt_tariff`, `opt_tariff_all`.** Implied optimal tariff derived from (σ, γ): Soderbery's heterogeneous-exporter optimal-tariff statistic, a trade-weighted aggregate of γ across the cell's exporters (weights ∝ trade / (1 + γσ), trade being the pair's mean annual customs value over its years in the estimation panel, so a sporadic exporter weighs as much as a persistent one with the same annual value), **constant within an (importer, product) cell**, at the published σ and over the published rows. `opt_tariff` aggregates directly estimated exporters (tiers 0-2) only; `opt_tariff_all` includes Tier-3 imputations. Downstream of the estimates — treat as derived, not primary — and collapsing toward zero where supply identification floors ω. **Its level is far too high: do not use it** (README, *Known limitations*).

**`opt_tariff_total`.** The same statistic with each exporter weighted by `total_trade` instead of its mean annual value, so an exporter that traded heavily for a few years weighs less than one that traded steadily for decades -- the average import share over the period, with the years an exporter is absent counted as zero. Over cells its median is 0.627, against 0.606 for `opt_tariff`: long-standing exporters tend to supply less elastically than brief ones. Constant within a cell, over the same directly estimated rows as `opt_tariff`, and `NA` where it is.

**`trim_reason`.** `NA` where the row's γ counts. The lowest and the highest 0.5% of γ are flagged here (`gamma_lo`, `gamma_hi`; `na_sigma_or_gamma` where there is none): **filter `is.na(trim_reason)` before use**. Every statistic of γ and the tariffs in README, summary and product table leaves them out. The rows without a flag are the "published rows" of README and records. The flag is about γ alone, so the same rows of the main table are as good as any other. The rule looks at γ alone, not at trade. It reaches 15.4% of the cells with an estimate, takes out the largest supplier in 4.5% and moves `opt_tariff` by more than 10% in 11.4%; the median over all cells is 0.606 with it and 0.603 without (`docs/results/tail_trim_census_v0170.md`). The tariff columns of a flagged row hold its cell's value from before the trim, up to 490, where the published ones end at 11.8.

**`sigma_used_for_gamma`.** Since v0.16.0, there under the name `sigma_gamma`. The σ the row's γ was estimated at: the common level, 3.538, on every row. `gamma` and `gamma_se` go with this σ, `sigma` and the tariffs with the product's. The level of γ depends on it, and neither `gamma_se` nor the published γ shows how much. An exporter's prices and values tie γ and σ together without fixing either: behind the median γ, 0.775, stands a price that rises by 0.21% when demand rises by 1%, γ / (1 + σγ), and the same rise would mean a γ of 0.43 at σ = 2.5 and of 1.21 at σ = 4. At another σ the published γ's would move far less than that, because the ridge keeps them near their product's prior. So `gamma_se` says too little about the level of `gamma` (record §9); what prices say about it is in Known limitations. Estimating γ at the products' own σ would carry their noise into it: at known truth the products then rank worse (`docs/results/known_truth_sigma_target.md`).

**`gamma_exposure`.** Number of moment rows that involve the row's γ: for a non-reference exporter `1` (its import row, Eq. (10)) or `2` (its import row and its export row, Eq. (11)); for the reference exporter the number of import rows in the cell (one per other estimated exporter), plus one where it has an export row of its own. Tier-2 rows carry `1`; a Tier-1 row with `1` is one whose export moment could not be built and is identified from the import side like a Tier-2 row; `NA` on the rows set to the prior and where the optimizer did not converge.

**`gamma_v_resid`.** How far the row's γ moved in the last pass of Stage 2b, \|ln γ − ln γ_prev\|. Each pass reads γ_V, the exporter's γ at its reference destination, from the table before it, and they run until one moves fewer than 1% of directly estimated rows and the `opt_tariff` of fewer than 1% of cells by more than 1%, at most twelve times; from the third on, a row that drops out of that lookup keeps its last value. Here the seventh met that rule: 27.9, 7.6, 2.8, 1.3, 0.8, 0.5 and 0.3% of rows and 53.7, 15.5, 6.1, 2.8, 1.7, 1.1 and 0.8% of cells moved by more than 1%, pass by pass (`docs/results/sigma_update_sensitivity_census_v0160.md`). The column is filled on the 3,583,833 directly estimated, converged, published rows: median 5.7e-08, 99th percentile 0.0019, below 0.01 on 99.7%. A large value marks a row that was still moving.

**`gamma_se_total`, `sigma_robust`, `sigma_se`, `dgamma_dsigma`.** The standard error with Stage 1's uncertainty about σ passed through, `sqrt(gamma_se² + (∂γ/∂σ · sigma_se)²)`, its two ingredients, and the flag that says whether it can be used. They need a standard error of σ, which Stage 1 gives and Stage 2's own solution does not. So since v0.12.0 the three numbers are `NA` on every row, and `sigma_robust` is `FALSE` on the estimated cells and `NA` on those imputed throughout. `gamma_se` is the standard error to read.

## Supply by product

`product/baci_hs92_v202601_elast_hs4_product_supply_for_comparison`

| Column | Type | Meaning |
|---|---|---|
| `good` | text | The product. |
| `gamma_median` | number | Median γ over the rows with an estimate of their own. **Far too high: do not use it.** |
| `supply_elasticity_median` | number | 1 / `gamma_median`. **Far too low: do not use it.** |
| `opt_tariff_median`, `opt_tariff_total_median` | share of the price | Medians of `opt_tariff` and `opt_tariff_total` over the product's markets. **Far too high: do not use them.** |
| `n_rows_estimated` | whole number | Rows behind `gamma_median`. |

Made like the product table, from the supply file's rows without a `trim_reason`. Estimated independently on 1995–2009 and on 2010–2024 (each period's own Stages 1, 2a and 2b, the same 25 products) product medians correlate at 0.60 for γ and 0.50 for `opt_tariff`, and the products' σ at 0.93: "reproduces" by a rule fixed before the numbers (`docs/results/product_window_census.md`). Between those periods a product's median γ differs by a median of 27% (98% at the 90th percentile) and its median `opt_tariff` by 17% (62%). Part of that is change over time, but it is the scale of uncertainty to read the values with: the ranking of products is better supported than the levels, and those are far too high (README, *Known limitations*). There are no intervals: resampling a product's importers would leave its prior, the main source of uncertainty, untouched and give far too narrow ones.

## Stage 1

`stage1/baci_hs92_v202601_elast_country_hs4_feenstra_sigma`

A first σ for every market, from the import side alone and on the assumption that all its exporters
share one supply elasticity ([`methodology/estimator.md`](methodology/estimator.md), section 4;
[`methodology/stage1_liml.md`](methodology/stage1_liml.md)). **It starts the estimation and is not a
result:** the published σ is the main table's. Of the 280,649 markets
182,912 have an estimate (`status` is `ok`); on the
others the columns below are missing, but for the keys, `status` and what is said here.

**The estimate**

| Column | Type | Meaning |
|---|---|---|
| `importer` | whole number | The importer. A number here, text in the other files. |
| `good` | text | The product. |
| `sigma` | number | σ of the market, above 1 and at most 50, the cap of the search. |
| `omega` | number | ω, the inverse supply elasticity all exporters of the market share, from 0.0001 to 10. Missing where only σ could be found. |
| `gamma` | number | `omega` again, under the name that Stage 2 reads. |
| `rho` | number | ω (σ − 1) / (1 + σω), between 0 and 1: Feenstra's ρ. |
| `gamma_common` | number | ω / (1 + ω). |
| `sigma_se`, `omega_se`, `rho_se` | number | Standard errors, robust to heteroskedasticity. On an edge of the admissible region only the coordinate that is free there has one, and none is given for a value at its cap. |
| `status` | text | `ok`, or why there is no estimate. `thin_panel_eE_tT`: only E exporters or T years of records, where 2 and 3 are needed. `prep_thin_nN`: only N usable changes, where 5 are needed. `fail_too_few_exporters`: fewer than 3 exporters with usable changes. `step1_fail_singular_QWW`, `step2_fail_singular_QWW_fellback_to_step1`: the equations cannot be solved. `all_inversions_failed`: no round and no edge gives an admissible σ. |
| `convergence` | whole number | 0 where `status` is `ok`, −99 elsewhere. |
| `n_obs` | whole number | Usable yearly changes of all exporters but the reference. For a thin panel, its yearly records. |
| `n_exporters` | whole number | Exporters with usable changes, the reference exporter not counted. For a thin panel, all exporters. |

**Where it comes from**

| Column | Type | Meaning |
|---|---|---|
| `final_source` | text | The round that gave the estimate: `hliml` (the third, heteroskedastic LIML, inside the admissible region), `step2_weighted` (the second, weighted Fuller LIML), `hliml_boundary` (the best point on the edge of the region). |
| `adjust` | whole number | The same with more detail. 0: third round. 1: second round. 4 and 5: second round, with σ or with ω alone at its cap. 6, 7 and 8: edge, with ω at its floor, σ at its cap, ω at its cap. 0 to 5 are Grant and Soderbery's codes; 2 and 3 do not occur. |
| `sigma_capped`, `omega_capped`, `omega_floored` | true/false | σ is at its cap of 50, ω at its cap of 10, ω at its floor of 0.0001: a limit of the search, not an estimate. |
| `hliml_boundary_edge` | text | For an estimate on the edge, which one: `omega_floor`, `omega_cap` or `sigma_cap`. |
| `boundary_corner` | true/false | The estimate is at ω's floor although the data point beyond ω = ∞, the other end. σ is near 1 on such markets. Leave them out where the supply side matters. |
| `edge_se_status` | text | For an estimate on the edge, `ok` or why it has no standard error. |

**Tests**

| Column | Type | Meaning |
|---|---|---|
| `fstat_kp` | number | Strength of the instruments in the second round: the smallest eigenvalue of Cragg and Donald. (The name is from an earlier version; it is not the statistic of Kleibergen and Paap.) |
| `stockyogo_cv`, `stockyogo_pass` | number, true/false | Critical value of Stock and Yogo (2005) for LIML with two endogenous regressors, 10% maximal size, at the number of instruments; and whether `fstat_kp` exceeds it. |
| `stockyogo_cv_gs25`, `stockyogo_pass_gs25` | number, true/false | The same at 25%, the rule of Grant and Soderbery (2024), looked up at the number of exporters as they do. |
| `jstat`, `jstat_pval`, `sargan_pass` | number, number, true/false | Sargan's test of the second round's overidentifying restrictions, its p-value, and whether that is above 0.2. The p-value is missing with three exporters, where nothing is left to test. |
| `jstat_h`, `jstat_h_pval_gs`, `sargan_pass_gs` | number, number, true/false | The test that Grant and Soderbery (2024) use, on the residuals of the third round and with their degrees of freedom. Only where that round gave the estimate. |
| `gs_pass_both` | true/false | Passes both of their tests, `stockyogo_pass_gs25` and `sargan_pass_gs`. |
| `fstat_het` | number | Their F statistic adjusted for heteroskedasticity. It leaves out each observation's own term, so it can be negative, and there is no table of critical values for it. |
| `lambda_min`, `kappa` | number | LIML's smallest eigenvalue in the second round, and Fuller's k made from it. |

**The single rounds**, whichever was used in the end

| Column | Type | Meaning |
|---|---|---|
| `sigma_step2`, `omega_step2` | number | Second round, before any cap. Values above 1,000 are set to 1,000. |
| `rho_step2` | number | Second round. |
| `step2_inversion_status` | text | Whether its coefficients can be turned into σ and ω: `ok`; `eta1_nonpositive`, beyond ω = 0; `constraint_violated`, beyond ω = ∞; `omega_div_zero`, σ without an ω. |
| `sigma_hliml_cf`, `omega_hliml_cf`, `rho_hliml_cf` | number | Third round, before it is asked whether the point is admissible; the same limit of 1,000. |
| `hliml_cf_status` | text | `ok` where the third round has a solution. |
| `hliml_cf_inversion` | text | As `step2_inversion_status`, for the third round. |
| `hliml_cf_admissible` | true/false | Whether the point is admissible: 1 < σ < 50 and 0 < ω < 10. |
| `hliml_Q_cf` | number | The third round's objective there. The smaller, the better. |
| `sigma_hliml`, `omega_hliml`, `rho_hliml`, `hliml_Q` | number | The same four numbers where the point is admissible, missing elsewhere. |
| `hliml_status` | text | `ok` where it is admissible, `cf_inadmissible` where it is not. |
| `sigma_hliml_bd`, `omega_hliml_bd`, `hliml_Q_bd` | number | The best point on the edge and the objective there, where the third round's point is not admissible. |
| `hliml_bd_edge` | text | Which edge: `omega_floor`, `omega_cap`, `sigma_cap` or `sigma_floor`. |
| `hliml_bd_usable` | true/false | Whether that point may serve as an estimate. Not where σ is 1. |

**Settings**, the same on every market that reached the estimation

| Column | Type | Meaning |
|---|---|---|
| `hliml_method` | text | `closed`: the third round is solved by an eigenvector, not by a search. |
| `hliml_cf_admissibility` | text | `legacy`: no further condition on that point. |
| `hliml_negative_omega` | text | `reject`: a point beyond ω = ∞ is not admissible ([why](methodology/beyond_infinity_correction.md)). |
| `edge_se_method`, `step2_vce_method` | text | `hncs` and `kclass`: how the standard errors on the edge and of the second round are worked out ([`methodology/v071_edge_se.md`](methodology/v071_edge_se.md), [`methodology/stage1_liml.md`](methodology/stage1_liml.md)). |
| `stage1_uv_trim` | number | Missing: no change in unit values is left out for its size ([why](methodology/sample_rule_decision.md)). |

## Stage 2a

`stage2a/baci_hs92_v202601_elast_regional_hs4_fixed_sigma`

γ between regions, from which Stage 2b takes the priors for its products. It is an ingredient, not a
result. The columns are those of the [supply file](#the-supply-file), without `supply_elasticity` and
`sigma_used_for_gamma` and with `sigma`, `avg_trade` and `total_trade` as in the
[main table](#the-main-table). Three things differ:

- `importer`, `exporter` and `ref_exporter` are regions, as in Soderbery (2018): thirteen countries by
  themselves (`AUS`, `BRA`, `CAN`, `CHN` with Hong Kong and Macao, `DEU`, `FRA`, `GBR`, `IND`, `ITA`,
  `JPN`, `MEX`, `RUS`, `USA`) and the rest of Africa (`AFR`), Asia (`ASA`), the Caribbean (`CAR`),
  Northern and Western Europe (`NWU`), Oceania (`OCE`), Central and South America (`SAM`) and
  Southern and Eastern Europe (`SEU`). `R/region_map.R` has the countries of each; the few it does not know are
  `OTHER`.
- `sigma` is the common level, 3.538, on every row.
- `gamma_v_resid` is empty.

## Records of the run

What the estimation wrote down on its way, in `stage2b/`. Nothing in them is needed to use the tables.
A *pass* is one estimation of all markets.

**`…_summary.txt`, `…_summary.rds`.** Medians, quartiles and counts of the run's table, to read and as
an R list. Where they speak of γ or tariffs, rows with a `trim_reason` are left out.

**`…_gamma_v_refresh.csv`.** One row per pass of the loop that lets each exporter's γ in its reference
market (γ_V) settle.

| Column | Meaning |
|---|---|
| `refresh` | Number of the pass. |
| `usable_rows` | Rows of the table before it that gave a γ_V. |
| `tier1_rows`, `tier1_abs_dlng_p90` | Rows of tier 1 estimated before and after, and the 90th percentile of how far their γ moved, in logs. |
| `rows`, `abs_dlng_p50`, `abs_dlng_p90`, `abs_dlng_p99`, `abs_dlng_max` | The same for all rows with an estimate of their own: how many, and the 50th, 90th and 99th percentile and the maximum. |
| `share_rows_gt_1pct` | Share of them that moved by more than 1%. |
| `cells`, `share_cells_tariff_gt_1pct`, `tariff_abs_dln_p50` | Markets, the share whose `opt_tariff` moved by more than 1%, and the median move in logs. |
| `until`, `cap`, `rule_met` | The rule: stop when both shares are below `until`, after `cap` passes at the latest; and whether this pass met it. |
| `damp` | 1: each pass takes the γ_V of the one before as they are. |
| `lookup_ln_mean` | Mean of ln γ_V, a check value. |
| `sticky`, `carried_rows` | Whether a γ_V that drops out keeps its last value, and how many did. |

**`…_sigma_update_passes.csv`** and **`…_sigma_track.csv`.** One row each: how σ was solved again after
the first pass, and the step at the end that gives every product its own.

| Column | Meaning |
|---|---|
| `update_pass` | 1: σ is solved once. |
| `cells_profiled`, `cells_updated`, `at_floor`, `at_cap` | Markets in which a σ was looked for, found, and found at the floor or the cap of the search. |
| `sigma_median_before`, `sigma_median_after` | Median of their σ before (Stage 1's) and after. |
| `level_sigma` | The common level: the median over all markets with a solution. |
| `sigma_target` | What σ the passes ran at, or the step set: `level`, one number for all; `product`, one per product. |
| `sigma_product_k`, `products_own`, `product_weight_p50` | K in the weight n / (n + K) of a product's own value, the products that have one, and the median weight. |
| `product_sigma_p10`, `product_sigma_p50`, `product_sigma_p90` | Percentiles of the products' σ. |
| `sigma_median_shrunk`, `shrink_b_half`, `shrink_b_full` | For pulling a market's own σ toward the level. The last two are empty, because no market keeps its own. |
| `unprofiled`, `cells_unprofiled_level` | What a market without a solution gets (`level`), and how many; empty where all get the level anyway. |
| `moment_window` | 3: the moments are products of a yearly change and the change over the three years around it. |
| `gamma_v_passes` | Passes before σ was solved again. |
| `scope`, `stage2a_rows` | `2a2b`: Stage 2a was estimated again as well, and gave that many rows. |
| `prior_median_before`, `prior_median_after` | Median prior of γ over the products, before and after that. |
| `trim_sigma_tail` | Whether extreme σ are flagged. |
| `tier1_rows`, `abs_dlng_p50`, `abs_dlng_p90`, `abs_dlng_max` | How far γ moved from the first pass to the next, as in the file above, for tier 1. |
| `track`, `gammas` | In the second file: that it is the step at the end, and the table it was made on. |

**`…_sigma_by_product.csv`.** One row per product: `good`; `n`, the markets with a solution; `own`, the
median of their σ (in ln(σ − 1)); `weight`, n / (n + K); and `sigma`, the published value, which is `own`
moved toward the common level by that weight.

## Validation

What the estimator returns where the truth is known, and how its standard errors compare with
resampling. How they are read: Tables A5 and A6 of
[`../paper/exhibits.md`](../paper/exhibits.md) and
[`methodology/stage1_liml.md`](methodology/stage1_liml.md).

**`liml_validation_tier1a.csv`.** Stage 1 on simulated markets of 25 exporters and 30 years, 200 for each
pair of true values.

| Column | Meaning |
|---|---|
| `sigma_true`, `omega_true` | The truth. |
| `success_rate` | Share of the markets with an estimate. |
| `sigma_med`, `omega_med` | Median estimate. |
| `sigma_bias`, `omega_bias` | Its distance from the truth, as a share of the truth. |
| `sigma_cov`, `omega_cov` | Share of the 95% intervals that hold the truth. |
| `med_fstat` | Median `fstat_kp`. |
| `n_hliml`, `n_step2`, `n_boundary` | Markets by the round that gave the estimate. |
| `sigma_cov_hliml`, `sigma_cov_step2`, `sigma_cov_boundary` | `sigma_cov` by round. |
| `sigma_cap` | The cap of σ in the search. |

**`liml_validation_tier1b.csv`.** The same for growing panels at σ = 3 and ω = 1: `J` exporters, `T`
years, `n_obs` changes, then `sigma_bias`, `omega_bias`, `success_rate` and `sigma_cap` as above.

**`se_calibration_mc_summary.csv`.** The standard error of γ against its actual spread over simulated
draws, for four formulas in five settings.

| Column | Meaning |
|---|---|
| `regime` | Error variances equal or not, and the weight λ of the prior. |
| `formula` | The formula of the standard error. The release uses `pen_sandwich`. |
| `n_params` | Parameters compared. |
| `med_ratio`, `mad_ratio` | Median over them of the formula's standard error divided by the actual spread, and how much it varies between them. |
| `pct_err` | `med_ratio` less 1, in percent. |
| `shrink_wt_median` | Median `gamma_shrink_wt` of the setting. |
| `x_scale` | Factor on the size of the price and share changes. |
| `import_constant` | Whether the import side has a constant, as in the release. |

**`se_calibration_mc_per_param.csv`.** The same for each parameter (`param`): its actual spread `emp_sd`
and the standard error of each formula divided by it, `ratio_unp_gn`, `ratio_sandwich`, `ratio_pen_gn` and
`ratio_pen_sandwich`.

**`bootstrap_se_cells.csv`.** 750 markets of BACI, drawn by size and strength of the instruments; in each,
Stage 1 on 399 samples of its exporters, drawn with replacement.

| Column | Meaning |
|---|---|
| `importer`, `good` | The market. |
| `nexp_bin`, `f_bin`, `final_source` | Its group: exporters, `fstat_kp`, and the round that gave the published estimate. |
| `n_exporters`, `fstat_kp` | As in the Stage 1 file. |
| `sigma_pub`, `sigma_se_pub` | The published Stage 1 σ and its standard error. |
| `sigma_base`, `base_source` | σ and round when estimated here on all exporters: a check. |
| `boot_n_ok`, `boot_yield` | Samples with an estimate, and their share. |
| `boot_med`, `boot_sd`, `boot_mad_sd` | Median of σ over them, standard deviation, and a standard deviation from the median absolute deviation, on which single extreme samples have no hold. |
| `boot_share_hliml`, `boot_share_step2`, `boot_share_boundary`, `boot_share_same` | Share of them by round, and share with the same round as the published estimate. |
| `boot_n_same`, `boot_med_same`, `boot_sd_same`, `boot_mad_sd_same`, `boot_med_se_same` | The same for those with the published round, and the median of their own standard errors. |
| `ratio_sd`, `ratio_mad`, `ratio_sd_same`, `ratio_mad_same`, `ratio_se_same` | Each of the spreads, and that median, divided by the published standard error. |

**`bootstrap_se_summary.csv`.** By group (`stratum`) and over all (`OVERALL`): markets (`n_cells`), those
with a ratio (`n_ratio`, `n_ratio_same`), and medians and quartiles of the columns above (`med_yield`;
`ratio_p25`, `ratio_med`, `ratio_p75` of `ratio_sd`; `ratio_mad_med`; `same_route_med` of
`boot_share_same`; `ratio_same_med`, `ratio_same_mad_med`, `ratio_se_same_med`).
`share_within_25pct` and `share_same_within_25pct`: share of the markets whose ratio lies within 25% of 1.
