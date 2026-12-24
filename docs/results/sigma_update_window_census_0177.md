# The sigma update across windows (patch 0153)

Early `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds`, late `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds`; cells updated in both windows 2098; global medians 3.748 / 4.175.

| window | cells | updated | Stage-1 estimated | at floor | at cap |
|---|---|---|---|---|---|
| early | 4455 | 2649 | 2207 | 1 | 718 |
| late | 4654 | 3090 | 2399 | 0 | 774 |

| predictor | cells | median abs cross-window diff of ln(sigma - 1) | r |
|---|---|---|---|
| updated (cell) | 2098 | 0.676 | 0.124 |
| global median (window) | 2098 | 0.491 | -- |
| stage1 (cell) | 794 | 0.891 | 0.069 |
| updated (cell), same cells | 794 | 0.652 | 0.156 |
| global median (window), same cells | 794 | 0.462 | -- |

**Reading:** beats the Stage-1 sigma but not the global median (or r lower): does not advance under the rule

Shrinkage block (two-fold, both directions pooled; b = reliability ratio):

| predictor | mode | cells | b | median abs out-of-sample diff | r |
|---|---|---|---|---|---|
| updated sigma | level (b = 0) | 2098 | 0.000 | 0.510 | -- |
| updated sigma | cell (b = 1) | 2098 | 1.000 | 0.676 | 0.123 |
| updated sigma | shrunk (b fitted) | 2098 | 0.125 | 0.510 | 0.102 |
| Stage-1 sigma | level (b = 0) | 794 | 0.000 | 0.689 | -- |
| Stage-1 sigma | cell (b = 1) | 794 | 1.000 | 0.894 | 0.068 |
| Stage-1 sigma | shrunk (b fitted) | 794 | 0.069 | 0.695 | 0.045 |
| updated sigma, same cells | level (b = 0) | 794 | 0.000 | 0.486 | -- |
| updated sigma, same cells | cell (b = 1) | 794 | 1.000 | 0.647 | 0.154 |
| updated sigma, same cells | shrunk (b fitted) | 794 | 0.157 | 0.479 | 0.147 |

**Reading (shrinkage rule):** does not advance: shrunk updated 0.510 vs level 0.510 (all common cells); shrunk updated 0.479 vs shrunk Stage-1 0.695 (Stage-1 common cells)

Robustness of the shrinkage gain (updated sigma, all common cells): gain over the level predictor -0.0015 in median |diff|; goods bootstrap (25 goods, both directions of a cell kept together) 95% CI [-0.0089, 0.0106], 64.0% of draws <= 0; the bootstrap over cell-directions used through patch 0162, which treats the two directions of a cell and the cells of a good as independent, [-0.0111, 0.0080]; shrunk sigma closer in 52.6% of cell-directions; over 10 fold seeds b 0.123-0.126, gain -0.0029-0.0020 (negative in 6 of 10). **Not robust** (read on the goods interval since patch 0163).

Reliability by cell size (patch 0165; terciles of the smaller of a cell's two J):

| tercile | cells | J | b |
|---|---|---|---|
| 1 | 735 | 1-8 | 0.076 |
| 2 | 703 | 9-20 | 0.145 |
| 3 | 660 | 21-97 | 0.157 |

Gain of tercile-specific b over one b in median |diff|: 0.0036, goods bootstrap (25 goods) 95% CI [-0.0094, 0.0189], 28.1% of draws <= 0. **Reading (rule fixed in patch 0165): one b stays.**
