# The sticky gamma_V lookup: the 2% rehearsal (patch 0172)

Current-rule runs `..\te_p0169`, sticky continuations `..\te_p0172`; rev 89be9b3, 2026-12-22 01:34:09 EST. Rule: `docs/next_session_queue.md` (d) and the header of `analysis/refresh_sticky_census.R`, fixed before the numbers.

Each sticky run continues its current-rule run from refresh 2 (the two share refreshes 1-2) with the sticky lookup from refresh 3: a row of the previous refresh's lookup that the table before the refresh no longer gives -- its cell did not converge, or it crossed the gamma trim -- keeps its value instead of falling back to the Stage-2a regional median.

## Summary

| run | current: refreshes | met | sticky: refreshes | met | rows kept at the last | product medians, max abs d ln: gamma / opt_tariff | same products |
|---|---|---|---|---|---|---|---|
| odd | 8 | no | 6 | yes | 120 | 0.006 / 0.008 | yes |
| even | 8 | no | 8 | no | 75 | 0.000 / 0.003 | yes |
| early | 8 | no | 4 | yes | 172 | 0.001 / 0.006 | yes |
| late | 8 | yes | 5 | yes | 210 | 0.001 / 0.010 | yes |

**Reading: ADOPT.** MET in 3 of 4 runs, SAME PRODUCTS in 4 of 4 (ADOPT needs MET in at least 3 of the 4 and SAME PRODUCTS, every product's median gamma and median opt_tariff within 2%, in all 4).

## odd

Sticky from refresh 3; stop rule 1% of rows and of cells, cap 8.

| refresh | current: rows moved > 1% | cells | sticky: on | rows moved > 1% | cells | rows kept |
|---|---|---|---|---|---|---|
| 1 | 17.4% | 38.1% | no | 17.4% | 38.1% |   0 |
| 2 | 4.1% | 8.9% | no | 4.1% | 8.9% |   0 |
| 3 | 2.0% | 4.9% | yes | 1.9% | 4.7% | 169 |
| 4 | 1.6% | 4.0% | yes | 1.0% | 2.3% | 118 |
| 5 | 1.1% | 2.6% | yes | 0.7% | 1.7% |  76 |
| 6 | 1.2% | 3.0% | yes | 0.5% | 0.8% | 120 |
| 7 | 1.0% | 2.4% | -- | -- | -- | -- |
| 8 | 0.8% | 2.1% | -- | -- | -- | -- |

Product table (25 products, 0 in only one table): median gamma moved by at most 0.006 (median 0.000), median opt_tariff by at most 0.008 (median 0.000); the largest move is in 5303. For scale, the current run's own last refresh moved them by at most 0.009 and 0.011. Between the two final tables 0.7% of 90,279 directly estimated rows and 1.9% of 4,158 cells' opt_tariff differ by more than 1%.

## even

Sticky from refresh 3; stop rule 1% of rows and of cells, cap 8.

| refresh | current: rows moved > 1% | cells | sticky: on | rows moved > 1% | cells | rows kept |
|---|---|---|---|---|---|---|
| 1 | 17.8% | 40.1% | no | 17.8% | 40.1% |   0 |
| 2 | 4.7% | 10.2% | no | 4.7% | 10.2% |   0 |
| 3 | 2.0% | 5.3% | yes | 1.9% | 5.0% | 171 |
| 4 | 1.1% | 3.1% | yes | 1.1% | 2.9% | 178 |
| 5 | 0.9% | 2.7% | yes | 0.7% | 2.2% | 169 |
| 6 | 0.6% | 1.6% | yes | 0.5% | 1.5% | 118 |
| 7 | 0.6% | 1.8% | yes | 0.4% | 1.2% |  91 |
| 8 | 0.4% | 1.2% | yes | 0.4% | 1.0% |  75 |

Product table (25 products, 0 in only one table): median gamma moved by at most 0.000 (median 0.000), median opt_tariff by at most 0.003 (median 0.000); the largest move is in 2201. For scale, the current run's own last refresh moved them by at most 0.004 and 0.009. Between the two final tables 0.2% of 92,165 directly estimated rows and 0.5% of 4,177 cells' opt_tariff differ by more than 1%.

## early

Sticky from refresh 3; stop rule 1% of rows and of cells, cap 8.

| refresh | current: rows moved > 1% | cells | sticky: on | rows moved > 1% | cells | rows kept |
|---|---|---|---|---|---|---|
| 1 | 12.8% | 25.9% | no | 12.8% | 25.9% |   0 |
| 2 | 2.4% | 4.8% | no | 2.4% | 4.8% |   0 |
| 3 | 1.7% | 3.8% | yes | 1.2% | 2.5% |  85 |
| 4 | 0.5% | 1.1% | yes | 0.4% | 1.0% | 172 |
| 5 | 1.0% | 2.6% | -- | -- | -- | -- |
| 6 | 0.6% | 1.9% | -- | -- | -- | -- |
| 7 | 0.6% | 1.8% | -- | -- | -- | -- |
| 8 | 0.6% | 2.1% | -- | -- | -- | -- |

Product table (25 products, 0 in only one table): median gamma moved by at most 0.001 (median 0.000), median opt_tariff by at most 0.006 (median 0.000); the largest move is in 2901. For scale, the current run's own last refresh moved them by at most 0.001 and 0.028. Between the two final tables 0.5% of 73,402 directly estimated rows and 1.1% of 3,916 cells' opt_tariff differ by more than 1%.

## late

Sticky from refresh 3; stop rule 1% of rows and of cells, cap 8.

| refresh | current: rows moved > 1% | cells | sticky: on | rows moved > 1% | cells | rows kept |
|---|---|---|---|---|---|---|
| 1 | 12.0% | 29.2% | no | 12.0% | 29.2% |   0 |
| 2 | 3.2% | 6.7% | no | 3.2% | 6.7% |   0 |
| 3 | 1.2% | 3.0% | yes | 1.1% | 2.7% |  56 |
| 4 | 1.0% | 2.3% | yes | 0.6% | 1.2% | 135 |
| 5 | 0.7% | 1.9% | yes | 0.3% | 0.6% | 210 |
| 6 | 0.7% | 1.8% | -- | -- | -- | -- |
| 7 | 0.5% | 1.6% | -- | -- | -- | -- |
| 8 | 0.5% | 0.9% | -- | -- | -- | -- |

Product table (25 products, 0 in only one table): median gamma moved by at most 0.001 (median 0.000), median opt_tariff by at most 0.010 (median 0.000); the largest move is in 8433. For scale, the current run's own last refresh moved them by at most 0.003 and 0.010. Between the two final tables 0.4% of 97,642 directly estimated rows and 0.7% of 4,258 cells' opt_tariff differ by more than 1%.
