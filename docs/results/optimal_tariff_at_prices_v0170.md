# The optimal tariffs at the supply that prices show (v0170)

Table `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` (sha256 1964130d7385...; rev 0395bcb, 2026-12-30 23:16:30 EST); factors from `results/price_response_census_v0161.json`. Definitions: the header of `analysis/optimal_tariff_at_prices.R`.

Soderbery's optimal tariff of 187,097 markets (importer x product), with every gamma multiplied by one number. The factor 1 gives the table's own `opt_tariff` (largest difference 8.9e-16).

| gamma | times | 10th percentile | median market | 90th percentile | markets above 1% | above 5% | above 10% |
|---|---|---|---|---|---|---|---|
| as estimated | 1.000 | 26.2% | 60.6% | 138.7% | 100% | 100% | 99% |
| at the most that prices allow | 0.032 | 1.0% | 2.5% | 6.8% | 91% | 18% | 4% |
| at what prices show | 0.010 | 0.3% | 0.8% | 2.3% | 39% | 1% | 0% |
