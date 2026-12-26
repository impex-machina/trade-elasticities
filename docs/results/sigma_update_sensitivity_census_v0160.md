# The sigma update: profile method, gamma_V refresh, unit-value threshold (patch 0165)

Run `..\te_release\v0.16.0rc1`; rev 048147e, 2026-12-26 14:16:54 EST. Rules: the header of `analysis/sigma_update_sensitivity_census.R`, fixed before the numbers.

## 1. Closed-form profile against the grid

Not measured (the run was not made with `--stage2-sigma-profile both`).

## 2. The gamma_V refreshes after the update

Refresh 1: 3,580,503 directly estimated rows: |d ln gamma| p50 1.86e-03, p90 5.73e-02, p99 5.17e-01; moved by more than 1%: 27.9% of rows; opt_tariff moved by more than 1% in 53.7% of 187,082 cells.

**Reading (the first refresh): ADOPT.**

The run made 7 refreshes; each step against the table before it:

| refresh | rows | p50 | p90 | p99 | rows moved > 1% | cells | opt_tariff moved > 1% |
|---|---|---|---|---|---|---|---|
| 1 | 3,580,503 | 1.86e-03 | 5.73e-02 | 5.17e-01 | 27.9% | 187,082 | 53.7% |
| 2 | 3,583,243 | 1.13e-04 | 6.38e-03 | 1.17e-01 | 7.6% | 187,097 | 15.5% |
| 3 | 3,583,483 | 1.34e-05 | 1.23e-03 | 3.79e-02 | 2.8% | 187,098 | 6.1% |
| 4 | 3,583,753 | 2.79e-06 | 3.48e-04 | 1.46e-02 | 1.3% | 187,097 | 2.8% |
| 5 | 3,583,728 | 6.41e-07 | 1.12e-04 | 6.90e-03 | 0.8% | 187,097 | 1.7% |
| 6 | 3,583,778 | 1.91e-07 | 4.61e-05 | 3.63e-03 | 0.5% | 187,097 | 1.1% |
| 7 | 3,583,833 | 5.67e-08 | 1.99e-05 | 1.92e-03 | 0.3% | 187,097 | 0.8% |

**Reading (the stop rule of patch 0169): MET at refresh 7.** The refreshes stop at the first that moves fewer than 1% of rows and of cells' opt_tariff by more than 1%, at most 12; the last refresh's table ships either way.

Refreshes 3 to 7 ran with the sticky lookup (`--stage2-gamma-v-refresh-sticky`; patch 0172): a row of the previous refresh's lookup that the table before the refresh no longer gave kept its value instead of falling back to the Stage-2a regional median; the last refresh kept 1,099 such rows (docs/results/refresh_tail_census.md).

## 3. The unit-value threshold, gammas held

Not measured (the run was not made with `--stage2-sigma-update-trim-grid`).

## 4. The final table by trim reason

| trim_reason | rows |
|---|---|
| published | 6,855,804 |
| gamma_lo |    18,102 |
| gamma_hi |    18,102 |
