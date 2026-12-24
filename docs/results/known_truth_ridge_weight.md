# Moments without one-off error and a weaker ridge, at known truth (patch 0177)

23 worlds of `validation/known_truth_product_ranking.R` and `validation/known_truth_uv_noise.R`; rev 2c95a14, 2026-12-24 13:29:30 EST. The arms, the metrics and the rules: the header of `validation/known_truth_ridge_weight.R`.

**Rule 1: PASSES** on the 3 worlds with BACI's kind of error. A1: its sigma error is above the flag's by +0.000 at most. A2: its products' level of opt_tariff is nearer the truth than the published one's in 3, +0.14 on average. A3: its cells' opt_tariff error is lower than the published one's in 3. A4: its products' r less the published one's is -0.005 for gamma and +0.036 for opt_tariff on average.

**Rule 2: CONFIRMED** on the 10 other worlds. L1: its sigma error is below the published one's in 10. L2: its cells' opt_tariff error less the published one's is -0.235 on average and -0.005 at worst. L3: less the flag's it is -0.034 on average.

On the 3 worlds with BACI's kind of error, means of published, flag and ridge: sigma error 0.64, 0.22 and 0.22; cells' opt_tariff error 0.61, 0.56 and 0.55; products' r of gamma 0.55, 0.42 and 0.54, of opt_tariff 0.71, 0.58 and 0.75; the level of opt_tariff +0.48, +0.18 and +0.14; the median row's ridge weight (`gamma_shrink_wt`) 0.91, 0.96 and 0.89.

p, f and r: published, flag, and flag with the weaker ridge. Errors are median absolute ones, in logs. Products only where they differ by design.

| seed | error | sigma - 1: p | f | r | cells' opt_tariff: p | f | r | products' r of gamma: p | f | r | of opt_tariff: p | f | r | its level: p | f | r |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 20261018 | BACI's kind | 0.59 | 0.22 | 0.22 | 0.64 | 0.56 | 0.54 | 0.53 | 0.46 | 0.54 | 0.65 | 0.55 | 0.68 | +0.59 | +0.35 | +0.26 |
| 20261019 | BACI's kind | 0.60 | 0.22 | 0.22 | 0.61 | 0.58 | 0.55 | 0.50 | 0.29 | 0.50 | 0.76 | 0.60 | 0.82 | +0.41 | +0.13 | +0.11 |
| 20261020 | BACI's kind | 0.72 | 0.22 | 0.22 | 0.57 | 0.55 | 0.55 | 0.61 | 0.50 | 0.59 | 0.73 | 0.61 | 0.75 | +0.44 | +0.05 | +0.05 |
| 20261016 | normal, 0.1 x scale 3 | 0.43 | 0.18 | 0.18 | 0.81 | 0.62 | 0.59 | 0.50 | 0.42 | 0.55 | 0.61 | 0.56 | 0.66 | +0.73 | +0.43 | +0.40 |
| 20261016 | normal, 0.2 x scale 3 | 1.12 | 0.18 | 0.20 | 1.03 | 0.74 | 0.69 | 0.54 | 0.46 | 0.61 | 0.52 | 0.52 | 0.58 | +1.04 | +0.52 | +0.29 |
| 20261017 | normal, 0.1 x scale 3 | 0.41 | 0.21 | 0.21 | 0.58 | 0.54 | 0.52 | 0.56 | 0.51 | 0.58 | 0.66 | 0.66 | 0.75 | +0.40 | +0.12 | +0.12 |
| 20261017 | normal, 0.2 x scale 3 | 1.08 | 0.24 | 0.29 | 0.95 | 0.67 | 0.57 | 0.64 | 0.44 | 0.55 | 0.82 | 0.59 | 0.73 | +0.86 | +0.50 | +0.18 |
| 20261016 | normal, 0.1 x scale 1 | 0.28 | 0.23 | 0.23 | 0.83 | 0.82 | 0.82 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261016 | normal, 0.2 x scale 1 | 0.85 | 0.23 | 0.23 | 1.47 | 1.35 | 1.28 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261016 | normal, 0.1 x scale 3 | 0.34 | 0.20 | 0.20 | 0.77 | 0.55 | 0.51 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261016 | normal, 0.2 x scale 3 | 0.83 | 0.22 | 0.23 | 1.24 | 1.04 | 0.75 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261016 | normal, 0.1 x scale 3, gaps | 0.34 | 0.21 | 0.19 | 0.92 | 0.60 | 0.56 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261017 | normal, 0.1 x scale 1 | 0.33 | 0.23 | 0.22 | 0.87 | 0.86 | 0.84 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261017 | normal, 0.2 x scale 1 | 0.80 | 0.23 | 0.23 | 1.35 | 1.09 | 1.14 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261017 | normal, 0.1 x scale 3 | 0.27 | 0.21 | 0.18 | 0.71 | 0.54 | 0.57 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261017 | normal, 0.2 x scale 3 | 0.80 | 0.21 | 0.20 | 1.10 | 0.64 | 0.65 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261017 | normal, 0.1 x scale 3, gaps | 0.29 | 0.18 | 0.18 | 0.68 | 0.43 | 0.45 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261016 | none | 0.19 | 0.21 | 0.20 | 0.43 | 0.37 | 0.40 | 0.95 | 0.94 | 0.96 | 0.95 | 0.94 | 0.96 | +0.28 | +0.24 | +0.22 |
| 20261017 | none | 0.19 | 0.19 | 0.21 | 0.37 | 0.39 | 0.40 | 0.93 | 0.92 | 0.93 | 0.90 | 0.91 | 0.95 | +0.15 | +0.09 | -0.00 |
| 20261016 | none | 0.17 | 0.21 | 0.21 | 0.39 | 0.38 | 0.38 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261016 | none | 0.17 | 0.19 | 0.18 | 0.42 | 0.41 | 0.46 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261017 | none | 0.20 | 0.18 | 0.18 | 0.55 | 0.54 | 0.54 | -- | -- | -- | -- | -- | -- | -- | -- | -- |
| 20261017 | none | 0.18 | 0.17 | 0.18 | 0.56 | 0.44 | 0.40 | -- | -- | -- | -- | -- | -- | -- | -- | -- |

## The ridge alone, and a ridge weaker still

Described, not read by a rule:

| seed | arm | sigma - 1 | cells' opt_tariff | products' r of gamma | of opt_tariff | its level | median ridge weight |
|---|---|---|---|---|---|---|---|
| 20261018 | published | 0.59 | 0.64 | 0.53 | 0.65 | +0.59 | 0.91 |
| 20261018 | published moments, both weights x 0.3 | 0.58 | 0.76 | 0.71 | 0.85 | +0.73 | 0.80 |
| 20261018 | flag, weights as published | 0.22 | 0.56 | 0.46 | 0.55 | +0.35 | 0.96 |
| 20261018 | flag, both weights x 0.3 | 0.22 | 0.54 | 0.54 | 0.68 | +0.26 | 0.89 |
| 20261018 | flag, both weights x 0.1 | 0.23 | 0.61 | 0.68 | 0.81 | +0.03 | 0.77 |

## With a prior as good as BACI's

**Rule 3: ROBUST** on 3 worlds. The weaker ridge's products' r less the flag's is +0.028 for gamma and +0.039 for opt_tariff on average, less the published one's -0.018 and +0.004.

| seed | arm | prior's r with the truth | sigma - 1 | cells' opt_tariff | products' r of gamma | of opt_tariff | level of gamma | of opt_tariff | median ridge weight |
|---|---|---|---|---|---|---|---|---|---|
| 20261018 | published | 0.86 | 0.54 | 0.53 | 0.89 | 0.93 | +0.22 | +0.47 | 0.91 |
| 20261018 | flag | 0.86 | 0.24 | 0.34 | 0.87 | 0.91 | +0.01 | +0.14 | 0.96 |
| 20261018 | ridge70 | 0.86 | 0.24 | 0.37 | 0.87 | 0.93 | +0.01 | +0.11 | 0.95 |
| 20261018 | ridge | 0.86 | 0.24 | 0.43 | 0.89 | 0.95 | -0.01 | +0.05 | 0.89 |
| 20261019 | published | 0.76 | 0.55 | 0.55 | 0.85 | 0.90 | +0.17 | +0.48 | 0.91 |
| 20261019 | flag | 0.76 | 0.22 | 0.45 | 0.77 | 0.84 | +0.04 | +0.19 | 0.96 |
| 20261019 | ridge70 | 0.76 | 0.22 | 0.45 | 0.78 | 0.86 | +0.04 | +0.15 | 0.95 |
| 20261019 | ridge | 0.76 | 0.23 | 0.50 | 0.81 | 0.89 | +0.02 | +0.11 | 0.89 |
| 20261020 | published | 0.86 | 0.67 | 0.47 | 0.90 | 0.93 | +0.07 | +0.31 | 0.92 |
| 20261020 | flag | 0.86 | 0.22 | 0.42 | 0.86 | 0.90 | -0.15 | -0.05 | 0.97 |
| 20261020 | ridge70 | 0.86 | 0.22 | 0.42 | 0.87 | 0.91 | -0.14 | -0.04 | 0.96 |
| 20261020 | ridge | 0.86 | 0.22 | 0.48 | 0.89 | 0.92 | -0.14 | -0.03 | 0.91 |

**Rule 4: LOSES RANKING** on 3 worlds: at the balance BACI's 2% run has (`ridge70`, both weights x 0.70), products' r less the published one's is -0.040 for gamma and -0.021 for opt_tariff on average.

Rule 3 reads products. In single cells the error of opt_tariff is 0.47 for the weaker ridge, 0.41 at BACI's balance, 0.40 for the flag at the published weights and 0.52 as published, on average.

These worlds satisfy the model apart from the error, and have fewer importers per product and fewer exporters per cell than BACI.
