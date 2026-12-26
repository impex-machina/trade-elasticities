# Sigma solved once or twice, at known truth (patch 0182)

3 panels of `validation/known_truth_release.R` with BACI's kind of error; rev ea4e7ac, 2026-12-26 16:18:44 EST. The arms, the definitions and the rule: the header of `validation/known_truth_sigma_second_update.R`.

**A second update: HARMFUL.** The level of ln(sigma - 1) is off by +0.04 when sigma is solved once and by +0.14 when it is solved again at the final gammas; the error grows in 3 of 3 panels. Sigma stays solved once.

On BACI's 2% subsample the first solution is 3.62 and the one at the final gammas 4.06, +0.16 in ln(sigma - 1); on these panels the step is +0.10.

Means over the panels:

| solution of sigma | level | its error in ln(sigma - 1) | products: r with the truth | their median error | cells at the cap |
|---|---|---|---|---|---|
| Stage 1's | 2.15 | -0.46 | -- | 0.48 | 0% |
| solved once, as released | 2.88 | +0.04 | 0.87 | 0.10 | 10% |
| again at the final gammas | 3.08 | +0.14 | 0.82 | 0.14 | 9% |
| u2's second | 3.08 | +0.14 | 0.85 | 0.13 | 9% |
| again at u2's final gammas | 3.13 | +0.16 | 0.81 | 0.15 | 9% |

The finished tables, means over the panels:

| sigma | products: r of sigma | of gamma | of opt_tariff | their opt_tariff's level | importers within a product: r of opt_tariff | sigma's error, cells | opt_tariff's |
|---|---|---|---|---|---|---|---|
| solved once, as released | 0.87 | 0.56 | 0.76 | +38% | 0.24 | 0.25 | 0.52 |
| solved twice | 0.85 | 0.55 | 0.75 | +39% | 0.25 | 0.27 | 0.53 |

Panel by panel:

| seed, solution of sigma | level | its error in ln(sigma - 1) | products: r with the truth | their median error | cells at the cap |
|---|---|---|---|---|---|
| 20261021, Stage 1's | 2.07 | -0.52 | -- | 0.60 | 0% |
| 20261021, solved once, as released | 2.83 | +0.01 | 0.86 | 0.14 | 10% |
| 20261021, again at the final gammas | 3.05 | +0.12 | 0.85 | 0.14 | 10% |
| 20261021, u2's second | 3.07 | +0.14 | 0.88 | 0.15 | 9% |
| 20261021, again at u2's final gammas | 3.13 | +0.16 | 0.84 | 0.15 | 9% |
| 20261022, Stage 1's | 2.14 | -0.44 | 0.56 | 0.42 | 0% |
| 20261022, solved once, as released | 2.84 | +0.04 | 0.87 | 0.08 | 9% |
| 20261022, again at the final gammas | 3.04 | +0.14 | 0.82 | 0.16 | 8% |
| 20261022, u2's second | 3.02 | +0.13 | 0.86 | 0.15 | 8% |
| 20261022, again at u2's final gammas | 3.09 | +0.16 | 0.84 | 0.18 | 8% |
| 20261023, Stage 1's | 2.22 | -0.42 | 0.20 | 0.41 | 0% |
| 20261023, solved once, as released | 2.97 | +0.06 | 0.87 | 0.09 | 10% |
| 20261023, again at the final gammas | 3.14 | +0.14 | 0.80 | 0.11 | 9% |
| 20261023, u2's second | 3.16 | +0.15 | 0.82 | 0.11 | 9% |
| 20261023, again at u2's final gammas | 3.17 | +0.16 | 0.76 | 0.13 | 9% |
