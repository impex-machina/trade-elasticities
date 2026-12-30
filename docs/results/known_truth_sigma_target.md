# One sigma, one per product, or one per cell, at known truth (patch 0179)

3 worlds whose products differ in sigma (s.d. 0.3 on ln(sigma - 1)) and in gamma, with error of BACI's kind; rev d9f02d8, 2026-12-25 03:32:07 EST. The arms, the metrics and the rule: the header of `validation/known_truth_sigma_target.R`.

**One sigma per product: SUPPORTED.** Against one number for every cell: T1, its sigma error is lower in 3 of 3 worlds, by 0.057 on average. T2, its products' sigma correlates with the true medians at 0.87. T3, its cells' opt_tariff error differs by +0.008, its products' r of gamma by -0.019 and of opt_tariff by -0.025. T4, where products do not differ in sigma its error is 0.005 higher.

Means over the worlds. Errors are median absolute ones, in logs.

| arm | sigma - 1, cells | r of products' sigma | cells' opt_tariff | products' r of gamma | of opt_tariff | its level | ridge weight |
|---|---|---|---|---|---|---|---|
| published | 0.518 | 0.66 | 0.718 | 0.585 | 0.744 | +0.76 | 0.905 |
| one sigma per cell | 0.274 | 0.77 | 0.527 | 0.555 | 0.772 | +0.33 | 0.897 |
| one number | 0.304 | -- | 0.521 | 0.568 | 0.780 | +0.33 | 0.893 |
| one per product | 0.248 | 0.87 | 0.529 | 0.549 | 0.755 | +0.33 | 0.893 |
| one number, then one per product in the table | 0.247 | 0.87 | 0.522 | 0.568 | 0.784 | +0.33 | 0.893 |
| published gammas, one number | 0.305 | -- | 0.700 | 0.585 | 0.749 | +0.74 | 0.905 |
| published gammas, one per product | 0.247 | 0.87 | 0.700 | 0.585 | 0.750 | +0.74 | 0.905 |

Differences in products' r, means over the worlds with 95% intervals (goods resampled within each):

| arm | less | r of gamma | r of opt_tariff |
|---|---|---|---|
| one per product | one number | -0.019 [-0.037, -0.004] | -0.025 [-0.041, -0.008] |
| one number, then one per product in the table | one number | +0.000 [+0.000, +0.000] | +0.004 [+0.001, +0.009] |
| one number, then one per product in the table | published | -0.017 [-0.046, +0.011] | +0.040 [+0.005, +0.075] |
| one number, then one per product in the table | published gammas, one per product | -0.017 [-0.046, +0.011] | +0.034 [-0.002, +0.068] |

K matters little: over the profiles' cells the sigma error of one per product is 0.245, 0.244, 0.247, 0.253, 0.265 at K = 0, 3, 9, 20, 50 (means over the worlds).

The cells whose profile ends at the cap (10%) are left out of the medians. Counted as the highest values instead, the products' median error is 0.124, not 0.102, their r with the true medians 0.69, not 0.87, and the level is off by +0.12, not +0.04 (means over the worlds; patch 0181).

World by world:

| seed, arm | sigma - 1, cells | r of products' sigma | cells' opt_tariff | products' r of gamma | of opt_tariff | its level | ridge weight |
|---|---|---|---|---|---|---|---|
| 20261021, published | 0.533 | 0.71 | 0.721 | 0.635 | 0.780 | +0.82 | 0.908 |
| 20261021, one sigma per cell | 0.281 | 0.73 | 0.499 | 0.597 | 0.788 | +0.36 | 0.894 |
| 20261021, one number | 0.311 | -- | 0.485 | 0.607 | 0.792 | +0.37 | 0.891 |
| 20261021, one per product | 0.254 | 0.87 | 0.491 | 0.590 | 0.773 | +0.38 | 0.892 |
| 20261021, one number, then one per product in the table | 0.254 | 0.87 | 0.489 | 0.607 | 0.797 | +0.37 | 0.891 |
| 20261021, published gammas, one number | 0.312 | -- | 0.704 | 0.635 | 0.784 | +0.81 | 0.908 |
| 20261021, published gammas, one per product | 0.255 | 0.87 | 0.705 | 0.635 | 0.786 | +0.80 | 0.908 |
| 20261022, published | 0.494 | 0.70 | 0.695 | 0.547 | 0.705 | +0.73 | 0.896 |
| 20261022, one sigma per cell | 0.275 | 0.87 | 0.543 | 0.515 | 0.765 | +0.26 | 0.891 |
| 20261022, one number | 0.303 | -- | 0.541 | 0.535 | 0.770 | +0.29 | 0.885 |
| 20261022, one per product | 0.241 | 0.87 | 0.547 | 0.510 | 0.744 | +0.29 | 0.885 |
| 20261022, one number, then one per product in the table | 0.240 | 0.87 | 0.538 | 0.535 | 0.778 | +0.29 | 0.885 |
| 20261022, published gammas, one number | 0.303 | -- | 0.677 | 0.547 | 0.708 | +0.71 | 0.896 |
| 20261022, published gammas, one per product | 0.240 | 0.87 | 0.675 | 0.547 | 0.710 | +0.71 | 0.896 |
| 20261023, published | 0.528 | 0.57 | 0.738 | 0.574 | 0.746 | +0.73 | 0.911 |
| 20261023, one sigma per cell | 0.266 | 0.72 | 0.538 | 0.553 | 0.763 | +0.35 | 0.906 |
| 20261023, one number | 0.299 | -- | 0.536 | 0.563 | 0.777 | +0.34 | 0.903 |
| 20261023, one per product | 0.247 | 0.86 | 0.548 | 0.548 | 0.748 | +0.33 | 0.903 |
| 20261023, one number, then one per product in the table | 0.247 | 0.86 | 0.540 | 0.563 | 0.778 | +0.33 | 0.903 |
| 20261023, published gammas, one number | 0.299 | -- | 0.719 | 0.574 | 0.754 | +0.71 | 0.911 |
| 20261023, published gammas, one per product | 0.246 | 0.86 | 0.719 | 0.574 | 0.755 | +0.71 | 0.911 |

Worlds whose products do not differ in sigma (error over the profile's cells):

| seed | cells | one number | one per product | s.d. of the products' sigma it finds |
|---|---|---|---|---|
| 20261018 | 1619 | 0.230 | 0.239 | 0.082 |
| 20261019 | 1619 | 0.217 | 0.220 | 0.094 |
| 20261020 | 1620 | 0.225 | 0.228 | 0.127 |

The size of the product differences was set, not estimated: BACI's product medians have a standard deviation of about 0.3 as well (`docs/results/sigma_product_census_0180.md`).
