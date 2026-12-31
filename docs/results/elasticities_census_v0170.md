# The elasticities of the published table (v0170)

Table `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` (sha256 1964130d7385...; rev 032d76a, 2026-12-31 14:40:26 EST). Definitions: the header of `analysis/elasticities_census.R`.

- 6,892,008 rows, 1,240 products, 232,246 markets (importer x product). `sigma` takes more than one value in 0 products. The three elasticities rebuilt from `sigma`, `gamma` and `import_share`: largest difference 1.1e-16.
- The supply side is in the supply file (`..._supply_for_comparison`, for comparison only: the level of `gamma` is far too high). Its lines below leave out the 36,204 rows whose `gamma` the trim flagged (`trim_reason`); on the demand side every row counts.

| over the rows, percentile | 10 | 25 | 50 | 75 | 90 | 50, weighted by trade |
|---|---|---|---|---|---|---|
| `substitution_elasticity`, between a product's exporters | 2.91 | 3.15 | 3.46 | 3.90 | 4.43 | 3.68 |
| `demand_elasticity`, what an exporter faces | 2.81 | 3.09 | 3.40 | 3.83 | 4.36 | 3.18 |
| `import_share`, the exporter's share of the market | 0.0015% | 0.0161% | 0.17% | 1.4% | 7.1% | 14.2% |
| `supply_elasticity`, what an importer faces | 0.68 | 0.90 | 1.29 | 1.85 | 2.64 | 1.31 |
| `gamma`, its inverse | 0.38 | 0.54 | 0.78 | 1.11 | 1.48 | 0.76 |

- Demand: at the median row the exporter supplies 0.17% of the importer's imports of the product and faces an elasticity 0.12% below the product's substitution elasticity; at the 90th percentile 7.1% and 5.1%. The median unit of trade comes from an exporter with 14.2% of the market, whose elasticity is 10.5% below it.
- 77.4% of the variance of its logarithm over the rows lies between products, where sigma differs, and 22.6% within them, where only the shares do.
- In 82,908 rows (1.2%, with 12.7% of trade) one exporter supplies half of the market or more; the median elasticity it faces is 1.80.
- Supply: over the directly estimated rows the median is 1.35. The mean over the rows is 1.63, and 1 divided by the mean of `gamma` is 1.09: an average depends on which of the two is averaged, a median does not.
- The table's rows cover 99.1% of a market's imports at the median and 55.5% at the 5th percentile; the rest comes from exporters without a row.
- Which column takes one value per what, read off the table: product: `substitution_elasticity`, `sigma`; importer x product: `opt_tariff`, `ref_exporter`, `obj_value`, `opt_tariff_all`, `opt_tariff_total`, `sigma_source_stage1`, `sigma_update`, `sigma_stage1`; importer x exporter x product: `demand_elasticity`, `supply_elasticity`, `import_share`, `avg_trade`, `total_trade`, `gamma`, `gamma_se`, `gamma_se_status`, `gamma_exposure`, `gamma_shrink_wt`, `convergence`, `tier`, `gamma_v_resid`; the whole table: `sigma_robust`, `sigma_source`, `sigma_used_for_gamma`; no value: `gamma_se_total`, `sigma_se`, `dgamma_dsigma`, `trim_reason`.
