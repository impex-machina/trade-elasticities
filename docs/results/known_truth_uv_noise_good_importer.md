# One-off error in quantities, and annual x three-year moments (patch 0175)

Synthetic BACI worlds with a known truth (`validation/synthetic_baci.R`, 12 goods, 15 countries, 1995-2024); seeds 20261016, 20261017; the s.d. of the log error in each line's quantity is the noise level times the shock scale; rev 8106f6d, 2026-12-23 03:03:45 EST.

Arms: `shipped` is the published configuration; `window` adds `--stage2-moment-window 3`. Every entry is a bias with the median absolute error in parentheses, in logs, against the true value.

In these worlds ln gamma differs between goods and between importers (`--structure good_importer`); there is no rule for them. The last two columns are correlations across the 12 goods with the true good-level values: of the log median gamma and of the mean ln opt_tariff.

## Medians over seeds

| shock scale | noise | arm | sigma - 1 | sigma update, before shrinkage | gamma | opt_tariff | within-cell r of ln gamma | between-good r, gamma | between-good r, opt_tariff |
|---|---|---|---|---|---|---|---|---|---|
| 3 | 0.0 | shipped | +0.12 (0.19) | +0.10 (0.20) | +0.03 (0.44) | +0.20 (0.40) | 0.06 | 0.94 | 0.93 |
| 3 | 0.0 | window | +0.15 (0.20) | +0.09 (0.27) | -0.04 (0.44) | +0.10 (0.38) | 0.08 | 0.93 | 0.93 |
| 3 | 0.1 | shipped | -0.42 (0.42) | -0.40 (0.43) | +0.31 (0.68) | +0.57 (0.69) | 0.03 | 0.53 | 0.63 |
| 3 | 0.1 | window | +0.10 (0.19) | +0.07 (0.32) | +0.07 (0.65) | +0.24 (0.58) | 0.05 | 0.47 | 0.59 |
| 3 | 0.2 | shipped | -1.10 (1.10) | -1.05 (1.06) | +0.80 (0.98) | +0.95 (0.99) | 0.06 | 0.59 | 0.69 |
| 3 | 0.2 | window | -0.11 (0.21) | -0.12 (0.49) | +0.31 (0.81) | +0.29 (0.70) | 0.04 | 0.44 | 0.57 |

## Every world

Lag-1 autocorrelation: of the annual changes of HS4 unit values in the world's own data, net of their importer-good-year mean (`unit_value_error()`, `analysis/moment_window_census.R`).

| seed | shock scale | noise | lag-1 autocorrelation | arm | sigma - 1 | gamma | opt_tariff | median sigma | median gamma (true) | rows estimated |
|---|---|---|---|---|---|---|---|---|---|---|
| 20261016 | 3 | 0.0 | 0.00 | shipped | +0.10 (0.19) | +0.11 (0.44) | +0.30 (0.43) | 3.01 | 1.09 (0.86) | 1,877 |
| 20261016 | 3 | 0.0 | 0.00 | window | +0.15 (0.21) | +0.05 (0.42) | +0.22 (0.37) | 3.07 | 1.03 (0.86) | 1,876 |
| 20261017 | 3 | 0.0 | -0.00 | shipped | +0.14 (0.19) | -0.05 (0.44) | +0.11 (0.37) | 3.09 | 0.79 (0.88) | 1,859 |
| 20261017 | 3 | 0.0 | -0.00 | window | +0.16 (0.19) | -0.13 (0.46) | -0.02 (0.39) | 3.20 | 0.75 (0.88) | 1,859 |
| 20261016 | 3 | 0.1 | -0.26 | shipped | -0.43 (0.43) | +0.45 (0.71) | +0.76 (0.81) | 2.20 | 1.25 (0.86) | 1,877 |
| 20261016 | 3 | 0.1 | -0.26 | window | +0.10 (0.18) | +0.20 (0.66) | +0.34 (0.62) | 2.97 | 0.96 (0.86) | 1,876 |
| 20261017 | 3 | 0.1 | -0.27 | shipped | -0.41 (0.41) | +0.18 (0.66) | +0.38 (0.58) | 2.20 | 1.16 (0.88) | 1,859 |
| 20261017 | 3 | 0.1 | -0.27 | window | +0.11 (0.21) | -0.06 (0.64) | +0.15 (0.54) | 3.05 | 0.94 (0.88) | 1,858 |
| 20261016 | 3 | 0.2 | -0.36 | shipped | -1.12 (1.12) | +0.79 (0.96) | +1.03 (1.03) | 1.58 | 2.03 (0.86) | 1,886 |
| 20261016 | 3 | 0.2 | -0.36 | window | -0.08 (0.18) | +0.21 (0.79) | +0.23 (0.73) | 2.66 | 1.02 (0.85) | 1,879 |
| 20261017 | 3 | 0.2 | -0.36 | shipped | -1.08 (1.08) | +0.82 (1.00) | +0.87 (0.95) | 1.62 | 2.60 (0.88) | 1,859 |
| 20261017 | 3 | 0.2 | -0.36 | window | -0.13 (0.24) | +0.41 (0.83) | +0.35 (0.67) | 2.55 | 1.54 (0.88) | 1,858 |

These worlds satisfy the model's assumptions apart from the error, which is independent across lines and years; BACI's may last longer or be larger for some pairs.
