# Annual x three-year moments on BACI, gammas held (patch 0175)

25 goods (`--product-sample 0.02 --product-seed 20260926`), years 1995-2024, published table `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds`; rev 8106f6d, 2026-12-23 08:27:01 EST, 52.1 min. Rules: the header of `analysis/moment_window_census.R`, fixed before the numbers.

## 1. The error in unit values

Annual changes (|d ln p| < 2) net of their importer-good-year mean. Persistence is the second autocorrelation over the first. The value columns are the slopes, on a unit-value change, of the change in trade value the year before and the year after it: 0 for an error in the quantity, (1 - sigma) times the first autocorrelation for a temporary price change.

| pairs | changes | variance | lag 1 | lag 2 | lag 3 | persistence | value, year before | value, year after | error share of the variance, if one-off |
|---|---|---|---|---|---|---|---|---|---|
| all | 1,736,881 | 0.396 | -0.300 | -0.025 | -0.009 | 0.08 | -0.076 | -0.079 | 0.60 |
| smallest third by value |   241,831 | 0.596 | -0.283 | -0.017 | -0.005 | 0.06 | -0.072 | -0.082 | 0.57 |
| middle third |   515,006 | 0.506 | -0.301 | -0.018 | -0.007 | 0.06 | -0.064 | -0.065 | 0.60 |
| largest third |   980,044 | 0.288 | -0.304 | -0.032 | -0.011 | 0.11 | -0.086 | -0.090 | 0.61 |

**Error: ONE-OFF.** First autocorrelation -0.300 (needed: -0.10 or below); persistence 0.08 (0.25 or below); value slopes -0.076 and -0.079 (within 0.251 of 0, half the 0.503 that temporary price changes would give at the published sigma level 2.678).

## 2. sigma at the published gammas (described, not read)

| unit-value threshold | annual: interior cells | median sigma | level ln(sigma - 1) | annual x three-year: interior cells | median sigma | level ln(sigma - 1) |
|---|---|---|---|---|---|---|
| 1.5 | 3,676 | 3.229 | 0.801 | 2,733 | 4.910 | 1.364 |
| 2 | 3,768 | 2.785 | 0.580 | 2,807 | 4.581 | 1.276 |
| 3 | 3,690 | 2.531 | 0.426 | 2,799 | 4.402 | 1.224 |
| off | 3,451 | 2.298 | 0.261 | 2,708 | 4.185 | 1.158 |

At the shipped threshold, on the 2,705 cells interior under both: median sigma 2.756 with annual products and 4.593 with annual x three-year products (level shift 0.716 in ln(sigma - 1), Spearman 0.353). Between 1.5 and 3 the level moves by 0.375 and 0.139.

## 3. Coverage

**Coverage: KEPT.** 78,827 of 109,303 directly estimated rows (72.1%) keep 3 years in which the exporter and its reference both have a three-year change; they carry 99.2% of the directly estimated trade (the rule asks for at least 95%). The others would be imputed.
