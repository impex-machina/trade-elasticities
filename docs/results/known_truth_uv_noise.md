# One-off error in quantities, and annual x three-year moments (patch 0175)

Synthetic BACI worlds with a known truth (`validation/synthetic_baci.R`, 12 goods, 15 countries, 1995-2024); seeds 20261016, 20261017; the s.d. of the log error in each line's quantity is the noise level times the shock scale; rev 8106f6d, 2026-12-23 02:14:25 EST.

Arms: `shipped` is the published configuration; `window` adds `--stage2-moment-window 3`. Every entry is a bias with the median absolute error in parentheses, in logs, against the true value.

## The rule

Fixed in the script's header before these worlds were run.

- **`window` PASSES.** K1 holds: sigma error below the shipped arm's in 8 of 8 noisy worlds (needed: 7). K2 holds: opt_tariff error changes by -0.177 on average over them, -0.008 at worst (needed: -0.05 or less, +0.10 at most). K3 holds: over the 4 worlds without noise the sigma error changes by +0.007 and the opt_tariff error by -0.037 (needed: +0.05 at most).

## Medians over seeds

| shock scale | noise | arm | sigma - 1 | sigma update, before shrinkage | gamma | opt_tariff | within-cell r of ln gamma |
|---|---|---|---|---|---|---|---|
| 1 | 0.0 | shipped | +0.12 (0.18) | +0.08 (0.13) | -0.04 (0.50) | +0.41 (0.47) | 0.10 |
| 1 | 0.0 | window | +0.14 (0.19) | +0.11 (0.20) | -0.04 (0.50) | +0.41 (0.46) | 0.10 |
| 1 | 0.1 | shipped | -0.28 (0.30) | -0.25 (0.28) | +0.31 (0.66) | +0.81 (0.85) | 0.09 |
| 1 | 0.1 | window | +0.18 (0.23) | +0.13 (0.25) | +0.30 (0.67) | +0.81 (0.84) | 0.12 |
| 1 | 0.2 | shipped | -0.83 (0.83) | -0.80 (0.80) | +0.74 (1.04) | +1.34 (1.41) | 0.07 |
| 1 | 0.2 | window | +0.12 (0.23) | +0.10 (0.35) | +0.38 (0.98) | +0.98 (1.22) | 0.08 |
| 3 | 0.0 | shipped | +0.12 (0.18) | +0.10 (0.16) | +0.09 (0.52) | +0.47 (0.49) | 0.07 |
| 3 | 0.0 | window | +0.11 (0.18) | +0.06 (0.20) | -0.02 (0.52) | +0.34 (0.42) | 0.13 |
| 3 | 0.1 | shipped | -0.29 (0.31) | -0.27 (0.31) | +0.29 (0.68) | +0.72 (0.74) | 0.03 |
| 3 | 0.1 | window | +0.10 (0.20) | +0.09 (0.27) | +0.04 (0.66) | +0.37 (0.54) | 0.12 |
| 3 | 0.2 | shipped | -0.81 (0.81) | -0.83 (0.83) | +0.72 (1.12) | +1.12 (1.17) | 0.06 |
| 3 | 0.2 | window | -0.06 (0.22) | -0.08 (0.40) | +0.15 (0.99) | +0.40 (0.85) | 0.12 |

## Every world

Lag-1 autocorrelation: of the annual changes of HS4 unit values in the world's own data, net of their importer-good-year mean (`unit_value_error()`, `analysis/moment_window_census.R`).

| seed | shock scale | noise | lag-1 autocorrelation | arm | sigma - 1 | gamma | opt_tariff | median sigma | median gamma (true) | rows estimated |
|---|---|---|---|---|---|---|---|---|---|---|
| 20261016 | 1 | 0.0 | -0.01 | shipped | +0.10 (0.17) | -0.16 (0.50) | +0.28 (0.39) | 2.96 | 0.61 (0.70) | 1,877 |
| 20261016 | 1 | 0.0 | -0.01 | window | +0.16 (0.21) | -0.16 (0.49) | +0.27 (0.38) | 3.12 | 0.59 (0.70) | 1,876 |
| 20261017 | 1 | 0.0 | -0.02 | shipped | +0.14 (0.20) | +0.09 (0.51) | +0.54 (0.55) | 3.09 | 0.72 (0.70) | 1,860 |
| 20261017 | 1 | 0.0 | -0.02 | window | +0.12 (0.18) | +0.09 (0.51) | +0.54 (0.54) | 3.09 | 0.72 (0.70) | 1,860 |
| 20261016 | 1 | 0.1 | -0.25 | shipped | -0.25 (0.28) | +0.38 (0.69) | +0.83 (0.83) | 2.40 | 1.05 (0.70) | 1,877 |
| 20261016 | 1 | 0.1 | -0.25 | window | +0.21 (0.23) | +0.37 (0.69) | +0.82 (0.82) | 3.15 | 1.08 (0.70) | 1,876 |
| 20261017 | 1 | 0.1 | -0.27 | shipped | -0.32 (0.33) | +0.24 (0.64) | +0.80 (0.87) | 2.31 | 0.98 (0.70) | 1,860 |
| 20261017 | 1 | 0.1 | -0.27 | window | +0.16 (0.23) | +0.23 (0.64) | +0.79 (0.86) | 3.14 | 0.97 (0.70) | 1,860 |
| 20261016 | 1 | 0.2 | -0.40 | shipped | -0.85 (0.85) | +0.76 (1.06) | +1.34 (1.47) | 1.78 | 1.67 (0.70) | 1,887 |
| 20261016 | 1 | 0.2 | -0.40 | window | +0.14 (0.23) | +0.52 (1.06) | +1.18 (1.35) | 3.02 | 1.52 (0.70) | 1,876 |
| 20261017 | 1 | 0.2 | -0.41 | shipped | -0.80 (0.80) | +0.72 (1.01) | +1.35 (1.35) | 1.78 | 1.69 (0.70) | 1,861 |
| 20261017 | 1 | 0.2 | -0.41 | window | +0.10 (0.23) | +0.24 (0.90) | +0.77 (1.09) | 3.04 | 0.84 (0.70) | 1,863 |
| 20261016 | 3 | 0.0 | 0.00 | shipped | +0.10 (0.17) | +0.03 (0.52) | +0.38 (0.42) | 2.98 | 0.71 (0.70) | 1,877 |
| 20261016 | 3 | 0.0 | 0.00 | window | +0.15 (0.19) | -0.09 (0.53) | +0.27 (0.41) | 3.08 | 0.65 (0.70) | 1,874 |
| 20261017 | 3 | 0.0 | 0.00 | shipped | +0.15 (0.18) | +0.16 (0.52) | +0.56 (0.56) | 3.12 | 0.78 (0.70) | 1,860 |
| 20261017 | 3 | 0.0 | 0.00 | window | +0.07 (0.17) | +0.05 (0.50) | +0.40 (0.44) | 3.00 | 0.73 (0.70) | 1,859 |
| 20261016 | 3 | 0.1 | -0.26 | shipped | -0.33 (0.34) | +0.31 (0.69) | +0.77 (0.77) | 2.30 | 0.94 (0.70) | 1,877 |
| 20261016 | 3 | 0.1 | -0.26 | window | +0.13 (0.20) | +0.07 (0.64) | +0.38 (0.55) | 2.97 | 0.69 (0.70) | 1,874 |
| 20261017 | 3 | 0.1 | -0.25 | shipped | -0.25 (0.27) | +0.27 (0.68) | +0.67 (0.71) | 2.43 | 0.88 (0.70) | 1,860 |
| 20261017 | 3 | 0.1 | -0.25 | window | +0.07 (0.21) | +0.02 (0.67) | +0.36 (0.54) | 3.00 | 0.76 (0.70) | 1,859 |
| 20261016 | 3 | 0.2 | -0.35 | shipped | -0.83 (0.83) | +0.72 (1.34) | +1.14 (1.24) | 1.77 | 1.45 (0.70) | 1,878 |
| 20261016 | 3 | 0.2 | -0.35 | window | -0.11 (0.22) | -0.03 (1.24) | +0.25 (1.06) | 2.61 | 0.69 (0.70) | 1,874 |
| 20261017 | 3 | 0.2 | -0.34 | shipped | -0.80 (0.80) | +0.73 (0.89) | +1.10 (1.10) | 1.82 | 1.48 (0.70) | 1,860 |
| 20261017 | 3 | 0.2 | -0.34 | window | -0.01 (0.21) | +0.34 (0.74) | +0.54 (0.64) | 2.83 | 0.95 (0.70) | 1,858 |

These worlds satisfy the model's assumptions apart from the error, which is independent across lines and years; BACI's may last longer or be larger for some pairs.
