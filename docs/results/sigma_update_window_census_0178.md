# The sigma update across windows (patch 0153)

Early `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds`, late `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds`; cells updated in both windows 2143; global medians 3.665 / 3.997.

| window | cells | updated | Stage-1 estimated | at floor | at cap |
|---|---|---|---|---|---|
| early | 4455 | 2673 | 2207 | 0 | 695 |
| late | 4654 | 3124 | 2399 | 1 | 739 |

| predictor | cells | median abs cross-window diff of ln(sigma - 1) | r |
|---|---|---|---|
| updated (cell) | 2143 | 0.678 | 0.118 |
| global median (window) | 2143 | 0.483 | -- |
| stage1 (cell) | 808 | 0.901 | 0.068 |
| updated (cell), same cells | 808 | 0.655 | 0.134 |
| global median (window), same cells | 808 | 0.461 | -- |

**Reading:** beats the Stage-1 sigma but not the global median (or r lower): does not advance under the rule

Shrinkage block (two-fold, both directions pooled; b = reliability ratio):

| predictor | mode | cells | b | median abs out-of-sample diff | r |
|---|---|---|---|---|---|
| updated sigma | level (b = 0) | 2143 | 0.000 | 0.517 | -- |
| updated sigma | cell (b = 1) | 2143 | 1.000 | 0.661 | 0.118 |
| updated sigma | shrunk (b fitted) | 2143 | 0.118 | 0.505 | 0.110 |
| Stage-1 sigma | level (b = 0) | 808 | 0.000 | 0.694 | -- |
| Stage-1 sigma | cell (b = 1) | 808 | 1.000 | 0.899 | 0.067 |
| Stage-1 sigma | shrunk (b fitted) | 808 | 0.068 | 0.697 | 0.055 |
| updated sigma, same cells | level (b = 0) | 808 | 0.000 | 0.482 | -- |
| updated sigma, same cells | cell (b = 1) | 808 | 1.000 | 0.642 | 0.133 |
| updated sigma, same cells | shrunk (b fitted) | 808 | 0.136 | 0.468 | 0.096 |

**Reading (shrinkage rule):** ADVANCES: the shrunk updated sigma (b = 0.12) beats the level predictor (0.505 vs 0.517) and the shrunk Stage-1 sigma (0.468 vs 0.697)

Robustness of the shrinkage gain (updated sigma, all common cells): gain over the level predictor 0.0091 in median |diff|; goods bootstrap (25 goods, both directions of a cell kept together) 95% CI [-0.0026, 0.0181], 6.6% of draws <= 0; the bootstrap over cell-directions used through patch 0162, which treats the two directions of a cell and the cells of a good as independent, [-0.0008, 0.0177]; shrunk sigma closer in 53.2% of cell-directions; over 10 fold seeds b 0.116-0.120, gain 0.0053-0.0140 (negative in 0 of 10). **Not robust** (read on the goods interval since patch 0163).

Reliability by cell size (patch 0165; terciles of the smaller of a cell's two J):

| tercile | cells | J | b |
|---|---|---|---|
| 1 | 751 | 1-8 | 0.077 |
| 2 | 719 | 9-20 | 0.113 |
| 3 | 673 | 21-97 | 0.172 |

Gain of tercile-specific b over one b in median |diff|: -0.0003, goods bootstrap (25 goods) 95% CI [-0.0119, 0.0155], 45.5% of draws <= 0. **Reading (rule fixed in patch 0165): one b stays.**
