# Release gate (v0160): baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds -> baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds

Stage 1 `baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds`; rules: edge fallback, pole fallback (c = 1). Generated 2026-12-26 14:10 EST.

## Rows and schema

- old: 6,892,008 rows (6,841,382 published), 28 columns; new: 6,892,008 rows (6,855,804 published), 29 columns; published change +0.21%.

## Sigma (the update, patch 0152-0155)

- update pass 1: 187,310 cells profiled, 151,135 updated, 64 at the floor, 36111 at the cap; level sigma 3.5375; one sigma per good, n / (n + 5.3) of its own (1,240 goods; 10th, 50th and 90th percentile 2.85 / 3.45 / 4.55).
- published rows by source: updated_product 6,855,804.
- published rows by Stage-1 source: estimated 4,073,698, fallback_no_estimate   733,297, fallback_sigma_edge   298,971, fallback_sigma_pole 1,749,838.
- old table: fallback sigma 2.6779 on 3.1% of published rows.

## Headline (published rows)

| | old | new |
|---|---|---|
| gamma median | 0.8262 | 0.7754 |
| opt_tariff median | 0.8985 | 0.6953 |
| sigma median | 2.6635 | 3.4642 |
| optimizer non-converged (directly estimated rows) | 0.18% | 0.00% |
| optimizer non-converged cells | 659 | 23 |
| imputed reference rows (all-Tier-3 cells; share of tier < 3 rows) | 0.42% | 1.24% |
| Tier 3 | 26.4% | 47.1% |
| sigma_robust TRUE | 0.0% | 0.0% |

## |ln gamma_new - ln gamma_old| on shared directly estimated rows, by sigma source

| source | rows | p50 | p90 | p99 | below 1e-2 |
|---|---|---|---|---|---|
| updated_product | 3,551,142 | 1.55e-01 | 1.088 | 2.691 | 9.2% |

## Result

**PASS**
