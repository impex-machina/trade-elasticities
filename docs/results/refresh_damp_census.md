# Damping the gamma_V refreshes: the 2% rehearsal (patch 0170)

Undamped runs `..\te_p0169`, damped continuations `..\te_p0170`; rev e9166ca, 2026-12-18 09:03:37 EST. Rules: `docs/next_session_queue.md` (c) and the header of `analysis/refresh_damp_census.R`, fixed before the numbers.

Each damped run continues its undamped run from refresh 2 (the two runs share refreshes 1-2) with the exporter gamma_V lookup damped from refresh 3: moved, in logs, a fraction of the way from the previous refresh's lookup toward the table before it. Damping leaves the fixed point unchanged; the question is whether it reaches the stop rule, and at the same point.

## Summary

| run | undamped refreshes | met | damped refreshes | met | rows off the undamped midpoint > 1% (bar) | cells (bar) | same point |
|---|---|---|---|---|---|---|---|
| odd | 8 | no | 8 | no | 0.9% (0.8%) | 2.4% (2.1%) | no |
| even | 8 | no | 5 | yes | 0.6% (0.4%) | 1.6% (1.2%) | no |
| early | 8 | no | 6 | yes | 1.0% (0.6%) | 2.4% (2.1%) | no |
| late | 8 | yes | 6 | yes | 0.5% (0.5%) | 0.9% (0.9%) | rows only |

**Reading: NOT ADOPTED.** MET in 3 of 4 runs, SAME POINT in 0 of 4 (ADOPT needs MET in at least 3 of the 4 and SAME POINT in all 4).

## odd

Damping weight 0.5 from refresh 3; stop rule 1% of rows and of cells, cap 8.

| refresh | undamped: rows moved > 1% | cells | reversed | 2-step / 1-step | damped: weight | rows moved > 1% | cells | reversed | 2-step / 1-step |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 17.4% | 38.1% | -- | -- | 1 | 17.4% | 38.1% | -- | -- |
| 2 | 4.1% | 8.9% | 81.2% of 3,145 | 1.72 | 1 | 4.1% | 8.9% | 81.2% of 3,145 | 1.72 |
| 3 | 2.0% | 4.9% | 91.4% of 1,483 | 0.62 | 0.5 | 1.3% | 3.6% | 91.9% of   987 | 1.22 |
| 4 | 1.6% | 4.0% | 90.4% of   926 | 0.33 | 0.5 | 0.8% | 2.0% | 61.3% of   532 | 0.48 |
| 5 | 1.1% | 2.6% | 90.0% of   707 | 0.30 | 0.5 | 0.9% | 2.4% | 68.5% of   444 | 0.48 |
| 6 | 1.2% | 3.0% | 88.3% of   648 | 0.08 | 0.5 | 0.6% | 1.5% | 74.7% of   442 | 0.07 |
| 7 | 1.0% | 2.4% | 96.5% of   547 | 0.15 | 0.5 | 0.9% | 2.3% | 72.5% of   432 | 0.41 |
| 8 | 0.8% | 2.1% | 96.2% of   496 | 0.04 | 0.5 | 0.7% | 1.6% | 80.0% of   484 | 0.03 |

Reversed: among the rows that moved by more than 1% in this refresh and the one before, the share whose move changed sign. 2-step / 1-step: the median of their move over the two refreshes divided by the median of their move in this one (0 for a pure two-cycle, 2 for a steady drift).

The damped final table against the undamped run's last two tables, on 90,137 rows and 4,158 cells in all three: off their midpoint by more than 1%, 0.9% of rows (median |d ln gamma| 1.26e-05, p99 8.08e-03) and 2.4% of cells (median |d ln opt_tariff| 1.97e-05); off the undamped final table, 0.8% and 1.9%. Rows only in the damped table: 259; only in both undamped ones: 80.

## even

Damping weight 0.5 from refresh 3; stop rule 1% of rows and of cells, cap 8.

| refresh | undamped: rows moved > 1% | cells | reversed | 2-step / 1-step | damped: weight | rows moved > 1% | cells | reversed | 2-step / 1-step |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 17.8% | 40.1% | -- | -- | 1 | 17.8% | 40.1% | -- | -- |
| 2 | 4.7% | 10.2% | 85.6% of 3,719 | 1.60 | 1 | 4.7% | 10.2% | 85.6% of 3,719 | 1.60 |
| 3 | 2.0% | 5.3% | 93.0% of 1,477 | 0.75 | 0.5 | 1.2% | 3.3% | 92.3% of   942 | 2.07 |
| 4 | 1.1% | 3.1% | 97.2% of   815 | 0.59 | 0.5 | 0.5% | 1.1% | 19.9% of   316 | 3.52 |
| 5 | 0.9% | 2.7% | 94.6% of   579 | 0.47 | 0.5 | 0.3% | 0.9% | 49.4% of   180 | 1.46 |
| 6 | 0.6% | 1.6% | 94.5% of   420 | 0.38 | -- | -- | -- | -- | -- |
| 7 | 0.6% | 1.8% | 93.1% of   319 | 0.37 | -- | -- | -- | -- | -- |
| 8 | 0.4% | 1.2% | 95.6% of   271 | 0.22 | -- | -- | -- | -- | -- |

Reversed: among the rows that moved by more than 1% in this refresh and the one before, the share whose move changed sign. 2-step / 1-step: the median of their move over the two refreshes divided by the median of their move in this one (0 for a pure two-cycle, 2 for a steady drift).

The damped final table against the undamped run's last two tables, on 92,025 rows and 4,177 cells in all three: off their midpoint by more than 1%, 0.6% of rows (median |d ln gamma| 1.93e-05, p99 6.23e-03) and 1.6% of cells (median |d ln opt_tariff| 4.51e-05); off the undamped final table, 0.7% and 1.8%. Rows only in the damped table: 202; only in both undamped ones: 142.

## early

Damping weight 0.5 from refresh 3; stop rule 1% of rows and of cells, cap 8.

| refresh | undamped: rows moved > 1% | cells | reversed | 2-step / 1-step | damped: weight | rows moved > 1% | cells | reversed | 2-step / 1-step |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 12.8% | 25.9% | -- | -- | 1 | 12.8% | 25.9% | -- | -- |
| 2 | 2.4% | 4.8% | 70.4% of 1,442 | 2.12 | 1 | 2.4% | 4.8% | 70.4% of 1,442 | 2.12 |
| 3 | 1.7% | 3.8% | 82.8% of   565 | 1.11 | 0.5 | 1.4% | 3.4% | 88.6% of   455 | 1.45 |
| 4 | 0.5% | 1.1% | 75.8% of   219 | 1.13 | 0.5 | 0.5% | 1.0% | 41.0% of   305 | 1.82 |
| 5 | 1.0% | 2.6% | 86.2% of   167 | 0.39 | 0.5 | 1.0% | 2.6% | 47.9% of   211 | 1.77 |
| 6 | 0.6% | 1.9% | 78.5% of   130 | 0.76 | 0.5 | 0.4% | 1.0% | 69.5% of   174 | 1.31 |
| 7 | 0.6% | 1.8% | 73.4% of   154 | 0.57 | -- | -- | -- | -- | -- |
| 8 | 0.6% | 2.1% | 75.0% of   152 | 0.60 | -- | -- | -- | -- | -- |

Reversed: among the rows that moved by more than 1% in this refresh and the one before, the share whose move changed sign. 2-step / 1-step: the median of their move over the two refreshes divided by the median of their move in this one (0 for a pure two-cycle, 2 for a steady drift).

The damped final table against the undamped run's last two tables, on 73,315 rows and 3,916 cells in all three: off their midpoint by more than 1%, 1.0% of rows (median |d ln gamma| 2.99e-06, p99 9.14e-03) and 2.4% of cells (median |d ln opt_tariff| 8.77e-06); off the undamped final table, 0.8% and 1.7%. Rows only in the damped table: 167; only in both undamped ones: 52.

## late

Damping weight 0.5 from refresh 3; stop rule 1% of rows and of cells, cap 8.

| refresh | undamped: rows moved > 1% | cells | reversed | 2-step / 1-step | damped: weight | rows moved > 1% | cells | reversed | 2-step / 1-step |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 12.0% | 29.2% | -- | -- | 1 | 12.0% | 29.2% | -- | -- |
| 2 | 3.2% | 6.7% | 75.9% of 2,585 | 2.00 | 1 | 3.2% | 6.7% | 75.9% of 2,585 | 2.00 |
| 3 | 1.2% | 3.0% | 84.9% of   830 | 1.15 | 0.5 | 0.9% | 1.9% | 81.6% of   594 | 1.52 |
| 4 | 1.0% | 2.3% | 77.5% of   573 | 0.61 | 0.5 | 0.8% | 2.2% | 49.3% of   418 | 1.38 |
| 5 | 0.7% | 1.9% | 94.1% of   522 | 0.10 | 0.5 | 0.7% | 1.9% | 72.5% of   502 | 0.12 |
| 6 | 0.7% | 1.8% | 93.2% of   400 | 0.56 | 0.5 | 0.5% | 0.9% | 78.9% of   313 | 0.51 |
| 7 | 0.5% | 1.6% | 92.6% of   380 | 0.07 | -- | -- | -- | -- | -- |
| 8 | 0.5% | 0.9% | 67.8% of   298 | 0.48 | -- | -- | -- | -- | -- |

Reversed: among the rows that moved by more than 1% in this refresh and the one before, the share whose move changed sign. 2-step / 1-step: the median of their move over the two refreshes divided by the median of their move in this one (0 for a pure two-cycle, 2 for a steady drift).

The damped final table against the undamped run's last two tables, on 97,705 rows and 4,258 cells in all three: off their midpoint by more than 1%, 0.5% of rows (median |d ln gamma| 1.75e-06, p99 4.42e-03) and 0.9% of cells (median |d ln opt_tariff| 8.98e-06); off the undamped final table, 0.5% and 0.8%. Rows only in the damped table: 146; only in both undamped ones: 68.
