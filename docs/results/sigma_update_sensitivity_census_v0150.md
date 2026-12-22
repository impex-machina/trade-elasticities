# The sigma update: profile method, gamma_V refresh, unit-value threshold (patch 0165)

Run `..\te_release\v0.15.0rc1`; rev 1f9881e, 2026-12-22 16:19:01 EST. Rules: the header of `analysis/sigma_update_sensitivity_census.R`, fixed before the numbers.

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
| 3 | 4,993,221 | 3.22e-05 | 1.40e-03 | 4.04e-02 | 2.9% | 211,114 | 6.9% |
| 4 | 4,993,117 | 1.78e-05 | 7.77e-04 | 2.27e-02 | 1.9% | 211,113 | 4.4% |
| 5 | 4,994,117 | 1.14e-05 | 5.45e-04 | 1.42e-02 | 1.3% | 211,114 | 2.8% |
| 6 | 4,993,845 | 7.99e-06 | 4.49e-04 | 1.10e-02 | 1.1% | 211,114 | 2.2% |
| 7 | 4,994,114 | 6.06e-06 | 3.96e-04 | 8.85e-03 | 0.9% | 211,114 | 1.7% |
| 8 | 4,995,296 | 4.90e-06 | 3.68e-04 | 7.94e-03 | 0.8% | 211,114 | 1.5% |

**Reading (the stop rule of patch 0169): NOT MET (8 refreshes).** The refreshes stop at the first that moves fewer than 1% of rows and of cells' opt_tariff by more than 1%, at most 8; the last refresh's table ships either way.

Refreshes 3 to 8 ran with the sticky lookup (`--stage2-gamma-v-refresh-sticky`; patch 0172): a row of the previous refresh's lookup that the table before the refresh no longer gave kept its value instead of falling back to the Stage-2a regional median; the last refresh kept 11,165 such rows (docs/results/refresh_tail_census.md).

## 3. The unit-value threshold, gammas held

Not measured (the run was not made with `--stage2-sigma-update-trim-grid`).

## 4. The final table by trim reason

| trim_reason | rows |
|---|---|
| published | 6,841,382 |
| gamma_hi |    25,313 |
| gamma_lo |    25,313 |
