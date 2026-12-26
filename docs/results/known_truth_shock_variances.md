# Products that differ in how volatile their shocks are, at known truth (patch 0182)

6 panels; rev ea4e7ac, 2026-12-26 16:18:45 EST. The panels, the settings and the rule: the header of `validation/known_truth_shock_variances.R`.

**PARTLY.** Where products share one sigma and differ in their shocks, their solved ln(sigma - 1) spreads by 0.16 (0.08 to 0.13 where they differ in neither). Where sigma differs as well (true spread 0.32) the products' solved sigma goes with the true one at 0.77 under v0.16.0's settings and at 0.56 under v0.15.0's.

**Error in proportion to volatility: does not explain the outside measures.** v0.15.0's order of products then goes with the true one at 0.66 (rank), v0.16.0's at 0.75.

| panels | seed | settings | level's error in ln(sigma - 1) | cells at the cap | spread of the products' solved | true spread | r with the truth | rank r | r with demand less supply volatility |
|---|---|---|---|---|---|---|---|---|---|
| one sigma for all products | 20261021 | v0.16.0 | +0.04 | 13% | 0.16 | 0.06 | -- | -- | 0.61 |
| one sigma for all products | 20261022 | v0.16.0 | +0.05 | 9% | 0.15 | 0.06 | -- | -- | 0.40 |
| sigma differs by product | 20261021 | v0.16.0 | +0.04 | 12% | 0.23 | 0.35 | 0.84 | 0.73 | 0.38 |
| sigma differs by product | 20261021 | v0.15.0 | -0.52 | 2% | 0.34 | 0.35 | 0.54 | 0.54 | -0.21 |
| sigma differs by product | 20261022 | v0.16.0 | +0.03 | 10% | 0.24 | 0.29 | 0.71 | 0.61 | 0.27 |
| sigma differs by product | 20261022 | v0.15.0 | -0.50 | 2% | 0.29 | 0.29 | 0.58 | 0.49 | 0.20 |
| the same, error in proportion to volatility | 20261021 | v0.16.0 | -0.00 | 13% | 0.22 | 0.35 | 0.78 | 0.76 | 0.30 |
| the same, error in proportion to volatility | 20261021 | v0.15.0 | -0.61 | 3% | 0.25 | 0.35 | 0.71 | 0.71 | -0.06 |
| the same, error in proportion to volatility | 20261022 | v0.16.0 | -0.00 | 10% | 0.24 | 0.29 | 0.71 | 0.74 | 0.25 |
| the same, error in proportion to volatility | 20261022 | v0.15.0 | -0.58 | 3% | 0.27 | 0.29 | 0.66 | 0.60 | 0.23 |
