# The records on BACI, made a second time

Written by `scripts/second_run.R`; its header has the steps.

From 2026-12-31 to 2027-01-01, 28 records were made again on the author's PC (R 4.6.0 on Windows), from BACI's yearly files and the published files of release v0.17.0, and set beside the records of commit `e1d5991`. **27 of them came out as committed; the table says what moved in the other, and why.**

| Made again | Result |
|---|---|
| published rows of 25 products, from BACI's yearly files | as published: 25 products, 862,533 values in 9 columns of the four tables; 98.66% within 0.1%, all but a few within 1% |
| `price_response_census_v0161` | 22 of 6,988 values moved by more than 0.1%. All of them are in its part on single products. The committed record had been made before its script left products with fewer than ten importers out there; the one made now has taken its place. What the documents and tables quote from that part stays the same at the digits given |
| `exporter_supply_census_v0161` | all 5,313 values agree |
| `sigma_exporter_prices_census_v0170` | all 15,140 values agree |
| `sigma_line_census_v0170` | all 25,175 values agree |
| `demand_by_year` | all 469 values agree |
| `elasticities_census_v0170` | all 79 values agree |
| `tail_trim_census_v0170` | all 36 values agree |
| `stage2_shrinkage_census_v0170` | all 162 values agree |
| `stage2b_convergence_census_v0170` | all 31 values agree |
| `sigma_fallback_hierarchy_census_v0170` | all 51 values agree |
| `pole_na_se_census_v0170` | all 28 values agree |
| `stage2a_handoff_census_v0170` | all 19 values agree |
| `stage1_summary` | all 76 values agree |
| `stage2b_summary` | all 137 values agree |
| `pillar2_summary` | all 277 values agree |
| `pillar3_summary` | all 195 values agree |
| `bootstrap_se_summary` | all 39 values agree |
| `sigma_update_sensitivity_census_v0160` | all 89 values agree |
| `optimal_tariff_at_prices_v0170` | all 35 values agree |
| `sigma_order_own` | all 25 values agree |
| `sigma_order_census` | all 90 values agree |
| `product_window_census` | all 25 values agree, within 1% |
| `product_summary_census` | all 50 values agree, within 1% |
| `stage2_reliability_v0160_cfg` | all 17 values agree, within 1% |
| `sigma_product_census_0180` | all 167 values agree, within 1% |
| `sigma_update_sensitivity_census_0181` | all 131 values agree, within 1% |
| `sigma_window_census_v0110` | all 32 values agree, within 1% |
| `sigma_eb_period_census_v0110` | all 34 values agree, within 1% |

A value counts as moved if it is more than 0.1% away, or more than 1% in the records that rest on runs of the estimation. Dates, paths and times are left out. The products are in [`products_again.md`](products_again.md).

| Step | Date | Minutes | Commit of the code |
|---|---|---:|---|
| the published rows of 25 products, from BACI's yearly files | 2026-12-31 | 39 | `ffbfbc1` |
| whether prices answer to demand | 2026-12-31 | 20 | `ffbfbc1` |
| whether exporters have one supply curve | 2026-12-31 | 14 | `ffbfbc1` |
| sigma from exporters' prices | 2026-12-31 | 9 | `ffbfbc1` |
| sigma by HS6 line | 2026-12-31 | 7 | `ffbfbc1` |
| elasticities by year | 2026-12-31 | 4 | `ffbfbc1` |
| percentiles, tails and shrinkage of the published tables | 2026-12-31 | 4 | `ffbfbc1` |
| the summaries that README and exhibits quote | 2026-12-31 | 1 | `ffbfbc1` |
| the last passes of the published run | 2027-01-01 | below 1 | `e1d5991` |
| optimal tariffs at the supply that prices show | 2026-12-31 | below 1 | `ffbfbc1` |
| which order of the products goes with trade | 2026-12-31 | below 1 | `ffbfbc1` |
| the order of the products beside CEPII's and Rauch's | 2026-12-31 | below 1 | `ae38e32` |
| seven runs on 2% of the products | 2026-12-31 | 96 | `ae38e32` |
