# The sigma update: profile method, gamma_V refresh, unit-value threshold (patch 0165)

Run `..\te_p0181\full`; rev 048147e, 2026-12-26 13:27:55 EST. Rules: the header of `analysis/sigma_update_sensitivity_census.R`, fixed before the numbers.

## 1. Closed-form profile against the grid

Not measured (the run was not made with `--stage2-sigma-profile both`).

## 2. The gamma_V refreshes after the update

Refresh 1: 82,303 directly estimated rows: |d ln gamma| p50 1.29e-03, p90 3.57e-02, p99 3.53e-01; moved by more than 1%: 22.3% of rows; opt_tariff moved by more than 1% in 46.6% of 4,042 cells.

**Reading (the first refresh): ADOPT.**

The run made 6 refreshes; each step against the table before it:

| refresh | rows | p50 | p90 | p99 | rows moved > 1% | cells | opt_tariff moved > 1% |
|---|---|---|---|---|---|---|---|
| 1 | 82,303 | 1.29e-03 | 3.57e-02 | 3.53e-01 | 22.3% | 4,042 | 46.6% |
| 2 | 82,357 | 5.64e-05 | 3.08e-03 | 7.07e-02 | 4.8% | 4,042 | 10.1% |
| 3 | 82,360 | 5.51e-06 | 4.94e-04 | 1.85e-02 | 1.5% | 4,042 | 3.3% |
| 4 | 82,365 | 8.12e-07 | 1.14e-04 | 6.35e-03 | 0.7% | 4,042 | 1.6% |
| 5 | 82,365 | 1.86e-07 | 3.83e-05 | 2.77e-03 | 0.4% | 4,042 | 1.0% |
| 6 | 82,365 | 4.29e-08 | 1.49e-05 | 1.34e-03 | 0.3% | 4,042 | 0.6% |

**Reading (the stop rule of patch 0169): MET at refresh 6.** The refreshes stop at the first that moves fewer than 1% of rows and of cells' opt_tariff by more than 1%, at most 12; the last refresh's table ships either way.

Refreshes 3 to 6 ran with the sticky lookup (`--stage2-gamma-v-refresh-sticky`; patch 0172): a row of the previous refresh's lookup that the table before the refresh no longer gave kept its value instead of falling back to the Stage-2a regional median; the last refresh kept 16 such rows (docs/results/refresh_tail_census.md).

## 3. The unit-value threshold, gammas held

Reference: the run's own threshold (|d ln p| < 2). Cells 'ok' at both thresholds are compared on ln(sigma - 1).

| threshold | cells | ok | median sigma (ok) | level ln(sigma - 1) | vs reference: cells | median abs diff | Spearman | moved > 10% |
|---|---|---|---|---|---|---|---|---|
| 1.5 | 3914 | 3172 | 4.414 | 1.228 | 3034 | 0.160 | 0.712 | 61.6% |
| 2 | 4046 | 3461 | 4.063 | 1.119 | -- | -- | -- | -- |
| 3 | 4142 | 3297 | 4.056 | 1.117 | 3073 | 0.174 | 0.695 | 62.4% |
| off | 4203 | 3132 | 3.928 | 1.074 | 2864 | 0.276 | 0.556 | 72.4% |

**Reading: THRESHOLD-DEPENDENT.** Between 1.5 and 3: level gap 0.111, Spearman 0.551 on 2795 cells.

## 4. The final table by trim reason

| trim_reason | rows |
|---|---|
| published | 152,867 |
| gamma_lo |     417 |
| gamma_hi |     417 |
