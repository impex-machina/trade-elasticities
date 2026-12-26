# Release gate (0180_2pct): baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds -> way_a.rds

Stage 1 `baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds`; rules: edge fallback, pole fallback (c = 1). Generated 2026-12-25 04:59 EST.

## Rows and schema

- old: 153,701 rows (152,867 published), 28 columns; new: 153,701 rows (152,867 published), 29 columns; published change +0.00%.

## Sigma (the update, patch 0152-0155)

- update pass 1: 4,046 cells profiled, 3,402 updated, 2 at the floor, 642 at the cap; level sigma 3.6223; one sigma per good, n / (n + 5.3) of its own (25 goods; 10th, 50th and 90th percentile 3.00 / 3.55 / 4.32).
- published rows by source: updated_product 152,867.
- published rows by Stage-1 source: estimated 97,031, fallback_no_estimate 12,198, fallback_sigma_edge  5,630, fallback_sigma_pole 38,008.
- old table: fallback sigma 3.6223 on 100.0% of published rows.

## Headline (published rows)

| | old | new |
|---|---|---|
| gamma median | 0.6140 | 0.6140 |
| opt_tariff median | 0.6266 | 0.6273 |
| sigma median | 3.6223 | 3.5540 |
| optimizer non-converged (directly estimated rows) | 0.00% | 0.00% |
| optimizer non-converged cells | 0 | 0 |
| imputed reference rows (all-Tier-3 cells; share of tier < 3 rows) | 1.01% | 1.01% |
| Tier 3 | 45.6% | 45.6% |
| sigma_robust TRUE | 0.0% | 0.0% |

## |ln gamma_new - ln gamma_old| on shared directly estimated rows, by sigma source

| source | rows | p50 | p90 | p99 | below 1e-2 |
|---|---|---|---|---|---|
| updated_product | 82,369 | 0.00e+00 | 0.000 | 0.000 | 100.0% |

## Result

**PASS**
