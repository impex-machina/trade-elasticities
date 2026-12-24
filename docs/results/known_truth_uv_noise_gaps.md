# One-off error in quantities, and annual x three-year moments (patch 0175)

Synthetic BACI worlds with a known truth (`validation/synthetic_baci.R`, 12 goods, 15 countries, 1995-2024); seeds 20261016, 20261017; the s.d. of the log error in each line's quantity is the noise level times the shock scale; rev fb29300, 2026-12-23 13:30:58 EST.

Arms: `shipped` is the published configuration; `window` adds `--stage2-moment-window 3`. Every entry is a bias with the median absolute error in parentheses, in logs, against the true value.

## Rows without four years in a row

The smallest 33% of every cell's exporters trade in spells of two or three years (`--gap-share 0.33`), so the window has no moment for them and imputes them. Rule: the script's header, fixed before these runs.

**`window` PASSES.** G1: on the rows that lose their own estimate the median error of ln gamma changes by +0.025 on average (at most +0.05). G2: sigma and opt_tariff errors lower in every world: yes. G3: on the rows that keep theirs it changes by -0.090 (at most +0.05).

| seed | rows the shipped arm estimates | imputed by the window | their error: shipped, window | their within-cell r with the truth, shipped (none once imputed) | rows that keep their estimate | their error: shipped, window | their within-cell r: shipped, window |
|---|---|---|---|---|---|---|---|
| 20261016 | 1,874 | 509 (27.2%) | 0.72, 0.71 | 0.16 | 1,356 | 0.83, 0.70 | 0.09, 0.16 |
| 20261017 | 1,859 | 499 (26.8%) | 0.58, 0.64 | 0.19 | 1,348 | 0.58, 0.53 | 0.05, 0.12 |

## Medians over seeds

| shock scale | noise | arm | sigma - 1 | sigma update, before shrinkage | gamma | opt_tariff | within-cell r of ln gamma |
|---|---|---|---|---|---|---|---|
| 3 | 0.1 | shipped | -0.31 (0.32) | -0.26 (0.32) | +0.30 (0.69) | +0.79 (0.80) | 0.03 |
| 3 | 0.1 | window | +0.10 (0.20) | +0.08 (0.28) | +0.17 (0.62) | +0.42 (0.51) | 0.13 |

## Every world

Lag-1 autocorrelation: of the annual changes of HS4 unit values in the world's own data, net of their importer-good-year mean (`unit_value_error()`, `analysis/moment_window_census.R`).

| seed | shock scale | noise | lag-1 autocorrelation | arm | sigma - 1 | gamma | opt_tariff | median sigma | median gamma (true) | rows estimated |
|---|---|---|---|---|---|---|---|---|---|---|
| 20261016 | 3 | 0.1 | -0.25 | shipped | -0.33 (0.34) | +0.42 (0.79) | +0.92 (0.92) | 2.27 | 1.07 (0.70) | 1,874 |
| 20261016 | 3 | 0.1 | -0.25 | window | +0.14 (0.21) | +0.27 (0.70) | +0.48 (0.60) | 3.00 | 0.84 (0.62) | 1,369 |
| 20261017 | 3 | 0.1 | -0.25 | shipped | -0.28 (0.29) | +0.18 (0.58) | +0.67 (0.68) | 2.38 | 0.82 (0.70) | 1,859 |
| 20261017 | 3 | 0.1 | -0.25 | window | +0.06 (0.18) | +0.06 (0.53) | +0.35 (0.43) | 2.96 | 0.67 (0.64) | 1,366 |

These worlds satisfy the model's assumptions apart from the error, which is independent across lines and years; BACI's may last longer or be larger for some pairs.
