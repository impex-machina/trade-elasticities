# Stage-2b shrinkage census (patch 0067 input, F1 of fresh_eyes_review_20260924.md)

Inputs: `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` (6,855,804 rows), `baci_hs92_v202601_elast_regional_hs4_fixed_sigma.rds`. Generated 2026-12-26 14:14:26 EST.

Directly estimated rows (tier 0/1/2, fitted): 3,584,046; goods with a Stage-2b prior: 1240.

## Q1 gamma_shrink_wt and the implied data share d = 1 - s

| quantity | p10 | p25 | p50 | p75 | p90 |
|---|---|---|---|---|---|
| gamma_shrink_wt | 0.448 | 0.744 | 0.932 | 0.990 | 0.999 |
| implied data share | 0.001 | 0.010 | 0.068 | 0.256 | 0.552 |

Mean shrink_wt 0.822; share > 0.9: 0.567, > 0.95: 0.452, > 0.99: 0.248. Implied data share: mean 0.178, trade-weighted 0.262 (trade-weighted 1 - s: 0.262).

By tier:

| tier | n | shrink_wt_median | data_share_median | data_share_trade_weighted |
| --- | --- | --- | --- | --- |
| 0.000 | 176337.000 | 0.644 | 0.356 | 0.318 |
| 1.000 | 3393126.000 | 0.941 | 0.059 | 0.240 |
| 2.000 | 4626.000 | 0.995 | 0.005 | 0.173 |

By within-cell trade rank of the exporter:

| rank_bin | n | shrink_wt_median | data_share_median | data_share_trade_weighted |
| --- | --- | --- | --- | --- |
| 1.000 | 183150.000 | 0.655 | 0.345 | 0.334 |
| 2-3 | 348562.000 | 0.695 | 0.305 | 0.276 |
| 4-10 | 931575.000 | 0.839 | 0.161 | 0.209 |
| >10 | 2110802.000 | 0.976 | 0.024 | 0.136 |

## Q2 Variance decomposition of log gamma (estimated rows)

| sample | n | var(log gamma) | good | importer x good within good | exporter within cell |
|---|---|---|---|---|---|
| unweighted | 3584046 | 0.530 | 0.286 | 0.093 | 0.621 |
| trade-weighted | 3584046 | 0.940 | 0.375 | 0.184 | 0.441 |
| tier 1 only | 3398911 | 0.495 | 0.308 | 0.103 | 0.589 |
| prior (sanity) | 3584046 | 0.187 | 1.000 | 0.000 | 0.000 |

## Q3 Distance from the Stage-2b prior, |log gamma - ln prior|

| quantity | p10 | p25 | p50 | p75 | p90 |
|---|---|---|---|---|---|
| |dev|, all estimated | 0.004 | 0.021 | 0.117 | 0.473 | 1.098 |
| dev signed | -0.863 | -0.261 | -0.026 | 0.012 | 0.305 |
| |dev|, reference rows | 0.077 | 0.224 | 0.568 | 1.112 | 1.693 |

Share within 1%: 0.169, within 5%: 0.366, within 20%: 0.593; trade-weighted mean |dev| 0.521; reference rows within 1%: 0.015 (n = 180156).

| tier | n | abs_dev_median | abs_dev_p90 | share_within_5pct |
| --- | --- | --- | --- | --- |
| 0.000 | 180156.000 | 0.568 | 1.693 | 0.068 |
| 1.000 | 3398911.000 | 0.105 | 1.041 | 0.381 |
| 2.000 | 4979.000 | 0.033 | 0.633 | 0.573 |

## Q4 Within-cell dispersion vs across-good prior dispersion

| quantity | p10 | p25 | p50 | p75 | p90 |
|---|---|---|---|---|---|
| within-cell sd(log gamma), cells with >= 2 estimated exporters | 0.218 | 0.368 | 0.587 | 0.864 | 1.172 |

Across-good sd of ln prior: 0.479; sd of log gamma over all estimated rows: 0.728; median within-cell sd / prior sd: 1.226 (n cells = 185,011).

## Q5 opt_tariff vs prior (cells)

| quantity | p10 | p25 | p50 | p75 | p90 |
|---|---|---|---|---|---|
| |log opt_tariff - ln prior| | 0.045 | 0.126 | 0.318 | 0.667 | 1.117 |

Cells: 187,097; within 5%: 0.111; within 20%: 0.361.

## Q6 |dev| by shrink_wt bin

| s_bin | n | abs_dev_median | abs_dev_p90 | data_share_median |
| --- | --- | --- | --- | --- |
| <0.5 | 421167.000 | 0.730 | 1.773 | 0.706 |
| 0.5-0.9 | 1124781.000 | 0.433 | 1.481 | 0.226 |
| 0.9-0.95 | 411156.000 | 0.153 | 0.642 | 0.072 |
| 0.95-0.99 | 730422.000 | 0.055 | 0.225 | 0.024 |
| >=0.99 | 886563.000 | 0.008 | 0.045 | 0.002 |

