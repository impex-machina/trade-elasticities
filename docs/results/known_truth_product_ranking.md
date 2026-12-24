# Ranking products at known truth, with error of BACI's kind (patch 0176)

Synthetic BACI worlds (`validation/synthetic_baci.R`, seeds 20261018, 20261019, 20261020, 36 goods, 45 importers per good, 10 to 11 exporters per cell, shock scale 3, 1995-2024); rev fb29300, 2026-12-23 15:59:37 EST. The worlds, the error, the arms and the reading: the header of `validation/known_truth_product_ranking.R`.

## The reading

On seeds 20261019 and 20261020, which had not been run when it was fixed:

- `window` against `shipped`: **HURTS.** Change in r: gamma -0.157 [-0.213, -0.110], opt_tariff -0.142 [-0.194, -0.093].
- `window_both` against `shipped`: **NO CLEAR DIFFERENCE.** Change in r: gamma -0.029 [-0.247, +0.171], opt_tariff -0.095 [-0.260, +0.061].
- `window_both` against `window`: **NO CLEAR DIFFERENCE.** Change in r: gamma +0.128 [-0.105, +0.340], opt_tariff +0.047 [-0.127, +0.219].

On seed 20261018, seen when it was fixed (described, not read):

- `window` against `shipped`: **HURTS.** Change in r: gamma -0.073 [-0.117, -0.039], opt_tariff -0.098 [-0.163, -0.051].
- `window_both` against `shipped`: **NO CLEAR DIFFERENCE.** Change in r: gamma +0.130 [-0.142, +0.439], opt_tariff +0.087 [-0.134, +0.343].
- `window_both` against `window`: **NO CLEAR DIFFERENCE.** Change in r: gamma +0.203 [-0.082, +0.539], opt_tariff +0.185 [-0.063, +0.483].

## Every world

Correlations are across goods, between a product's published median and the median of its true values, in logs; `level` is the median log ratio of the two. sigma - 1 and the cells' opt_tariff: median absolute error, in logs.

| seed | error | arm | gamma: r | rank r | level | opt_tariff: r | rank r | level | sigma - 1 | median sigma (true) | cells' opt_tariff | rows estimated |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 20261018 | none | shipped | 0.95 | 0.95 | +0.02 | 0.94 | 0.95 | +0.22 | 0.22 | 3.03 (2.77) | 0.35 | 16,890 |
| 20261018 | BACI's kind | shipped | 0.53 | 0.45 | +0.40 | 0.65 | 0.58 | +0.59 | 0.59 | 2.00 (2.77) | 0.64 | 16,846 |
| 20261018 | BACI's kind | window | 0.46 | 0.39 | +0.29 | 0.55 | 0.44 | +0.35 | 0.22 | 2.85 (2.77) | 0.56 | 16,861 |
| 20261018 | BACI's kind | window_both | 0.66 | 0.67 | +0.19 | 0.74 | 0.77 | +0.29 | 0.24 | 3.01 (2.77) | 0.45 | 16,857 |
| 20261019 | BACI's kind | shipped | 0.50 | 0.51 | +0.17 | 0.76 | 0.74 | +0.41 | 0.60 | 1.99 (2.79) | 0.61 | 16,935 |
| 20261019 | BACI's kind | window | 0.29 | 0.31 | +0.01 | 0.60 | 0.58 | +0.13 | 0.22 | 2.86 (2.79) | 0.58 | 16,932 |
| 20261019 | BACI's kind | window_both | 0.63 | 0.56 | -0.14 | 0.75 | 0.70 | +0.04 | 0.23 | 2.96 (2.79) | 0.47 | 16,930 |
| 20261020 | BACI's kind | shipped | 0.61 | 0.67 | +0.18 | 0.73 | 0.78 | +0.44 | 0.72 | 1.90 (2.82) | 0.57 | 16,752 |
| 20261020 | BACI's kind | window | 0.50 | 0.47 | -0.02 | 0.61 | 0.65 | +0.05 | 0.22 | 2.85 (2.82) | 0.55 | 16,736 |
| 20261020 | BACI's kind | window_both | 0.42 | 0.40 | -0.04 | 0.55 | 0.61 | +0.11 | 0.23 | 2.97 (2.82) | 0.57 | 16,721 |

The Stage-1 prior each arm starts from:

| seed | error | arm | prior's r with the true median gamma | root of its reliability between halves of the importers | level | cells per good that supply it | fallback sigma |
|---|---|---|---|---|---|---|---|
| 20261018 | none | shipped | 0.95 | 0.95 | -0.02 | 31.0 | 3.00 |
| 20261018 | BACI's kind | shipped | 0.43 | 0.69 | +0.31 | 10.0 | 2.06 |
| 20261018 | BACI's kind | window | 0.43 | 0.69 | +0.31 | 10.0 | 2.06 |
| 20261018 | BACI's kind | window_both | 0.65 | 0.52 | +0.21 | 13.0 | 2.72 |
| 20261019 | BACI's kind | shipped | 0.21 | 0.00 | +0.02 | 12.0 | 2.01 |
| 20261019 | BACI's kind | window | 0.21 | 0.00 | +0.02 | 12.0 | 2.01 |
| 20261019 | BACI's kind | window_both | 0.60 | 0.50 | -0.14 | 12.5 | 2.57 |
| 20261020 | BACI's kind | shipped | 0.47 | 0.50 | -0.04 |  9.5 | 1.96 |
| 20261020 | BACI's kind | window | 0.47 | 0.50 | -0.04 |  9.5 | 1.96 |
| 20261020 | BACI's kind | window_both | 0.38 | 0.46 | -0.04 |  9.0 | 2.58 |

These worlds satisfy the model apart from the error, and have fewer importers per product and fewer exporters per cell than BACI.
