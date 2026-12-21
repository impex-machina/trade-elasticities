# The sigma update: profile method, gamma_V refresh, unit-value threshold (patch 0165)

Run `..\te_release\v0.14.0rc1`; rev e9166ca, 2026-12-21 15:21:59 EST. Rules: the header of `analysis/sigma_update_sensitivity_census.R`, fixed before the numbers.

## 1. Closed-form profile against the grid

Not measured (the run was not made with `--stage2-sigma-profile both`).

## 2. The gamma_V refreshes after the update

Refresh 1: 4,991,241 directly estimated rows: |d ln gamma| p50 6.68e-04, p90 2.57e-02, p99 2.88e-01; moved by more than 1%: 17.9% of rows; opt_tariff moved by more than 1% in 40.3% of 211,104 cells.

**Reading (the first refresh): ADOPT.**

The run made 8 refreshes; each step against the table before it:

| refresh | rows | p50 | p90 | p99 | rows moved > 1% | cells | opt_tariff moved > 1% |
|---|---|---|---|---|---|---|---|
| 1 | 4,991,241 | 6.68e-04 | 2.57e-02 | 2.88e-01 | 17.9% | 211,104 | 40.3% |
| 2 | 4,992,802 | 8.55e-05 | 4.13e-03 | 8.75e-02 | 5.8% | 211,113 | 13.7% |
| 3 | 4,993,135 | 3.28e-05 | 1.48e-03 | 4.59e-02 | 3.1% | 211,114 | 7.4% |
| 4 | 4,992,870 | 1.88e-05 | 8.79e-04 | 3.11e-02 | 2.2% | 211,112 | 5.5% |
| 5 | 4,993,326 | 1.27e-05 | 6.65e-04 | 2.43e-02 | 1.8% | 211,113 | 4.5% |
| 6 | 4,993,455 | 9.50e-06 | 5.62e-04 | 2.09e-02 | 1.6% | 211,113 | 4.1% |
| 7 | 4,993,624 | 7.84e-06 | 5.22e-04 | 1.99e-02 | 1.6% | 211,112 | 3.8% |
| 8 | 4,994,870 | 6.72e-06 | 4.91e-04 | 1.86e-02 | 1.5% | 211,113 | 3.8% |

**Reading (the stop rule of patch 0169): NOT MET (8 refreshes).** The refreshes stop at the first that moves fewer than 1% of rows and of cells' opt_tariff by more than 1%, at most 8; the last refresh's table ships either way.

## 3. The unit-value threshold, gammas held

Not measured (the run was not made with `--stage2-sigma-update-trim-grid`).

## 4. The final table by trim reason

| trim_reason | rows |
|---|---|
| published | 6,841,382 |
| gamma_hi |    25,313 |
| gamma_lo |    25,313 |
