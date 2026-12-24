# Published gammas beside a sigma from moments without one-off error, at known truth (patch 0177)

23 worlds of `validation/known_truth_uv_noise.R` and `validation/known_truth_product_ranking.R`; rev 38cb657, 2026-12-24 02:14:21 EST. The three tables, the metrics and the rules: the header of `validation/known_truth_sigma_track.R`.

**CONFIRMED** on the 10 worlds the rule is read on. T1: its sigma error is below the published one's in 10. T2: its opt_tariff error less the published one's is -0.010 on average and -0.000 at worst. T3: its products' r of opt_tariff less the published one's is +0.000 on average.

On the 3 worlds with BACI's kind of error, which suggested it, means of published, flag and track: sigma error 0.64, 0.22 and 0.22; cells' opt_tariff error 0.606, 0.562 and 0.595; products' r of opt_tariff 0.71, 0.58 and 0.72; its level +0.48, +0.18 and +0.46.

p, f and t: published, flag and track. Errors are median absolute ones, in logs. Products only where they differ by design.

| seed | error | sigma - 1: p | f | t | cells' opt_tariff: p | f | t | products' r of opt_tariff: p | f | t | its level: p | t |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 20261018 | BACI's kind | 0.59 | 0.22 | 0.22 | 0.64 | 0.56 | 0.62 | 0.65 | 0.55 | 0.66 | +0.59 | +0.58 |
| 20261019 | BACI's kind | 0.60 | 0.22 | 0.22 | 0.61 | 0.58 | 0.61 | 0.76 | 0.60 | 0.77 | +0.41 | +0.40 |
| 20261020 | BACI's kind | 0.72 | 0.22 | 0.22 | 0.57 | 0.55 | 0.55 | 0.73 | 0.61 | 0.73 | +0.44 | +0.42 |
| 20261016 | normal, 0.1 x scale 3 | 0.43 | 0.18 | 0.18 | 0.81 | 0.62 | 0.81 | 0.61 | 0.56 | 0.64 | +0.73 | +0.72 |
| 20261016 | normal, 0.2 x scale 3 | 1.12 | 0.18 | 0.18 | 1.03 | 0.74 | 0.99 | 0.52 | 0.52 | 0.53 | +1.04 | +0.94 |
| 20261017 | normal, 0.1 x scale 3 | 0.41 | 0.21 | 0.21 | 0.58 | 0.54 | 0.57 | 0.66 | 0.66 | 0.66 | +0.40 | +0.40 |
| 20261017 | normal, 0.2 x scale 3 | 1.08 | 0.24 | 0.24 | 0.95 | 0.67 | 0.91 | 0.82 | 0.59 | 0.83 | +0.86 | +0.77 |
| 20261016 | normal, 0.1 x scale 1 | 0.28 | 0.23 | 0.23 | 0.83 | 0.82 | 0.83 | -- | -- | -- | -- | -- |
| 20261016 | normal, 0.2 x scale 1 | 0.85 | 0.23 | 0.23 | 1.47 | 1.35 | 1.47 | -- | -- | -- | -- | -- |
| 20261016 | normal, 0.1 x scale 3 | 0.34 | 0.20 | 0.20 | 0.77 | 0.55 | 0.76 | -- | -- | -- | -- | -- |
| 20261016 | normal, 0.2 x scale 3 | 0.83 | 0.22 | 0.22 | 1.24 | 1.04 | 1.22 | -- | -- | -- | -- | -- |
| 20261016 | normal, 0.1 x scale 3, gaps | 0.34 | 0.21 | 0.21 | 0.92 | 0.60 | 0.92 | -- | -- | -- | -- | -- |
| 20261017 | normal, 0.1 x scale 1 | 0.33 | 0.23 | 0.22 | 0.87 | 0.86 | 0.87 | -- | -- | -- | -- | -- |
| 20261017 | normal, 0.2 x scale 1 | 0.80 | 0.23 | 0.23 | 1.35 | 1.09 | 1.35 | -- | -- | -- | -- | -- |
| 20261017 | normal, 0.1 x scale 3 | 0.27 | 0.21 | 0.21 | 0.71 | 0.54 | 0.69 | -- | -- | -- | -- | -- |
| 20261017 | normal, 0.2 x scale 3 | 0.80 | 0.21 | 0.21 | 1.10 | 0.64 | 1.06 | -- | -- | -- | -- | -- |
| 20261017 | normal, 0.1 x scale 3, gaps | 0.29 | 0.18 | 0.18 | 0.68 | 0.43 | 0.67 | -- | -- | -- | -- | -- |
| 20261016 | none | 0.19 | 0.21 | 0.21 | 0.43 | 0.37 | 0.43 | 0.95 | 0.94 | 0.95 | +0.28 | +0.28 |
| 20261017 | none | 0.19 | 0.19 | 0.19 | 0.37 | 0.39 | 0.37 | 0.90 | 0.91 | 0.90 | +0.15 | +0.15 |
| 20261016 | none | 0.17 | 0.21 | 0.21 | 0.39 | 0.38 | 0.39 | -- | -- | -- | -- | -- |
| 20261016 | none | 0.17 | 0.19 | 0.19 | 0.42 | 0.41 | 0.42 | -- | -- | -- | -- | -- |
| 20261017 | none | 0.20 | 0.18 | 0.17 | 0.55 | 0.54 | 0.55 | -- | -- | -- | -- | -- |
| 20261017 | none | 0.18 | 0.17 | 0.17 | 0.56 | 0.44 | 0.56 | -- | -- | -- | -- | -- |

## One pass instead of three

**One pass is enough.** The run that gives the sigma, from the published Stage 1, with one Stage-2b pass, against the three passes of the flag's run:

| seed | level, one pass | three passes | error of the shrunk sigma, one pass | three passes |
|---|---|---|---|---|
| 20261018 | 0.620 | 0.617 | 0.222 | 0.221 |
| 20261019 | 0.620 | 0.619 | 0.218 | 0.218 |
| 20261020 | 0.611 | 0.613 | 0.219 | 0.219 |

The track repairs sigma and leaves the rest where it was: the published gammas keep what error does to them, and so does the level of opt_tariff. Using the new moments for the gammas too lowers the cells' opt_tariff error further and, where products differ, ranks them worse.
