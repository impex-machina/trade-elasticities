# The elasticities of the published table (v0161)

Table `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` (sha256 15a583a8ffd4...; rev 792f5c3, 2026-12-27 17:42:41 EST). Definitions: the header of `analysis/elasticities_census.R`.

- 6,855,804 published rows, 1,240 products, 232,240 markets (importer x product). `sigma` takes more than one value in 0 products. The three elasticities rebuilt from `sigma`, `gamma` and `import_share`: largest difference 1.1e-16.

| | 10th percentile | median | 90th percentile | median, weighted by trade |
|---|---|---|---|---|
| `substitution_elasticity`, between a product's exporters | | 3.46 | | 3.71 |
| `demand_elasticity`, what an exporter faces | 2.82 | 3.40 | 4.36 | 3.20 |
| `supply_elasticity`, what an importer faces | 0.68 | 1.29 | 2.64 | 1.31 |

- Demand: at the median row the exporter supplies 0.17% of the importer's imports of the product and faces an elasticity 0.12% below the product's substitution elasticity; at the 90th percentile 6.9% and 4.9%. The median unit of trade comes from an exporter with 13.9% of the market, whose elasticity is 10.4% below it.
- 77.7% of the variance of its logarithm over the rows lies between products, where sigma differs, and 22.3% within them, where only the shares do.
- In 80,683 rows (1.2%, with 12.6% of trade) one exporter supplies half of the market or more; the median elasticity it faces is 1.80.
- Supply: over the directly estimated rows the median is 1.35. The mean over the rows is 1.63, and 1 divided by the mean of `gamma` is 1.09: an average depends on which of the two is averaged, a median does not.
- The table's rows cover 98.6% of a market's imports at the median and 46.1% at the 5th percentile; the rest comes from exporters without a published row.
- Which column takes one value per what, read off the table: product: `substitution_elasticity`, `sigma`; importer x product: `opt_tariff`, `ref_exporter`, `obj_value`, `opt_tariff_all`, `opt_tariff_total`, `sigma_source_stage1`, `sigma_update`, `sigma_stage1`; importer x exporter x product: `demand_elasticity`, `supply_elasticity`, `import_share`, `avg_trade`, `total_trade`, `gamma`, `gamma_se`, `gamma_se_status`, `gamma_exposure`, `gamma_shrink_wt`, `convergence`, `tier`, `gamma_v_resid`; the whole table: `sigma_robust`, `sigma_source`, `sigma_used_for_gamma`; no value: `gamma_se_total`, `sigma_se`, `dgamma_dsigma`, `trim_reason`.
