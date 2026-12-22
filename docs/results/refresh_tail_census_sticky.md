# What drives the rows the last gamma_V refreshes still move? (patch 0172)

Repo rev 89be9b3, 2026-12-22 01:34:32 EST. Script header: `analysis/refresh_tail_census.R`. Each row's Eq. (11) export moment takes gamma_V from the lookup built from the table before the refresh -- the gamma of the same exporter and good at its largest other destination, where that row is directly estimated, converged and inside the 0.5% gamma trim, the Stage-2a regional median where it is not -- so an input changes either smoothly or by a switch (the row entering or leaving the lookup).

Reading per run (fixed before the numbers; a description, nothing is decided by it): SWITCHES if at least half of the last refresh's movers sit in cells where an input switched in or out of the lookup; SMOOTH otherwise if at least half sit in cells where an input moved smoothly by more than 1%; AMPLIFIED otherwise if at least half sit in cells whose inputs all moved by at most 1%; MIXED otherwise.

## Summary

| run | refreshes | last refresh: rows moved > 1% | movers in switch-hit cells | smooth | quiet | lookup switches (next refresh) | fixed-point distance: rows > 1% / switched | reading |
|---|---|---|---|---|---|---|---|---|
| te_p0172/odd | 6 (sticky from refresh 3) | 0.49% of 90,300 | 0.0% | 80.1% | 19.9% | 0 (0) | 0.50% / 0 | SMOOTH |
| te_p0172/even | 8 (sticky from refresh 3) | 0.35% of 92,148 | 0.0% | 60.2% | 39.8% | 0 (0) | 0.36% / 0 | SMOOTH |
| te_p0172/early | 4 (sticky from refresh 3) | 0.44% of 73,324 | 15.2% | 57.6% | 27.2% | 6 (0) | 0.52% / 0 | SMOOTH |
| te_p0172/late | 5 (sticky from refresh 3) | 0.32% of 97,588 | 0.0% | 80.3% | 19.7% | 2 (1) | 0.35% / 1 | SMOOTH |

Movers in switch-hit cells: own input switched, or another input in the cell did. Smooth: no switch in the cell and an input moved by more than 1%. Quiet: every input in the cell moved by at most 1%. Fixed-point distance: the lookup the last refresh ran with against the one its own table gives -- for an undamped, unsticky run the last step itself; for a damped run what an undamped next refresh would still change.

## te_p0172/odd

```
== te_p0172/odd: 6 refreshes, sticky from refresh 3; lookups rebuilt from refresh 2 ==
  checks: lookups = the run's (refresh 5 90,511 rows TRUE, ln-mean TRUE; refresh 6 90,511 rows TRUE, ln-mean TRUE); refresh 6's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 5 / before 6 / final): TRUE/TRUE/TRUE
  refresh 6: 90,300 rows, 442 moved > 1% (0.49%; log 0.49%; cells in the log 0.79%); movers by tier: 0 46, 1 395, 2 1; the lookup kept 120 rows from the one before
  inputs between refreshes 5 and 6: 91,862 export rows; 89,048 in the lookup both times, 1.8% of them moved > 1%; 0 rows' input switched
  switches: 0 lookup rows (0 entered, 0 left): none; -- switch back in the final table; the next refresh would see 0
  movers by what changed among their cell's inputs (switches reach 0 rows, 0 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup               0         0    0.0%      --
    another input in the cell switched                    0         0    0.0%      --
    own input moved > 1%                              1,538       207   46.8%   13.5%
    another input in the cell moved > 1%             24,754       147   33.3%    0.6%
    largest input move in the cell 0.1-1%            29,558        62   14.0%    0.2%
    largest input move in the cell < 0.1%            34,450        26    5.9%    0.1%
  the same two tables under lookup rules: the current rule 158 switches reaching 527 rows (31 movers) | trim ignored 160 switches reaching 332 rows (33 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 156 switches reaching 527 rows (31 movers)
  gamma-trim cut (0.5%/tail): low 0.07274 / 0.07261 / 0.07252, high 6.351 / 6.328 / 6.351; rows within 1% of the cut before refresh 6: low 20, high 19
  fixed-point distance (refresh 6's lookup vs the one its table gives): 0.50% of 90,511 rows moved > 1% (p50 9.21e-06, p90 0.00027), 0 switched (0.00%)
  movers: 16.1% in mutual reference pairs (rows: 5.3%); smooth channel (5,274 rows): median |row move / input move| 0.036, 4.0% above 1, 70.0% against the input; Tier-1 relative SE: movers 0.71, others 0.229
  optimizer fallback (pass records 9 and 10; matched to the tables by their trim records: TRUE): 9 cells fell back in refresh 5, 13 in refresh 6; 22 in only one of them, 0 chose differently; those cells hold 12 step rows and 6 movers (1.4% of movers; rate 50.00%, all rows 0.49%)
  reading: SMOOTH  (3 s)
```

## te_p0172/even

```
== te_p0172/even: 8 refreshes, sticky from refresh 3; lookups rebuilt from refresh 2 ==
  checks: lookups = the run's (refresh 7 92,389 rows TRUE, ln-mean TRUE; refresh 8 92,389 rows TRUE, ln-mean TRUE); refresh 8's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 7 / before 8 / final): TRUE/TRUE/TRUE
  refresh 8: 92,148 rows, 327 moved > 1% (0.35%; log 0.35%; cells in the log 1.03%); movers by tier: 0 35, 1 292; the lookup kept 75 rows from the one before
  inputs between refreshes 7 and 8: 93,758 export rows; 90,630 in the lookup both times, 0.9% of them moved > 1%; 0 rows' input switched
  switches: 0 lookup rows (0 entered, 0 left): none; -- switch back in the final table; the next refresh would see 0
  movers by what changed among their cell's inputs (switches reach 0 rows, 0 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup               0         0    0.0%      --
    another input in the cell switched                    0         0    0.0%      --
    own input moved > 1%                                767       136   41.6%   17.7%
    another input in the cell moved > 1%             14,033        61   18.7%    0.4%
    largest input move in the cell 0.1-1%            36,511        55   16.8%    0.2%
    largest input move in the cell < 0.1%            40,837        75   22.9%    0.2%
  the same two tables under lookup rules: the current rule 142 switches reaching 1,680 rows (0 movers) | trim ignored 145 switches reaching 1,095 rows (0 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 139 switches reaching 1,095 rows (0 movers)
  gamma-trim cut (0.5%/tail): low 0.07164 / 0.07152 / 0.07156, high 6.239 / 6.232 / 6.24; rows within 1% of the cut before refresh 8: low 19, high 12
  fixed-point distance (refresh 8's lookup vs the one its table gives): 0.36% of 92,389 rows moved > 1% (p50 7.12e-06, p90 0.000239), 0 switched (0.00%)
  movers: 14.4% in mutual reference pairs (rows: 5.3%); smooth channel (3,853 rows): median |row move / input move| 0.0316, 3.8% above 1, 68.4% against the input; Tier-1 relative SE: movers 0.6, others 0.233
  optimizer fallback (pass records 11 and 12; matched to the tables by their trim records: TRUE): 10 cells fell back in refresh 7, 17 in refresh 8; 23 in only one of them, 0 chose differently; those cells hold 29 step rows and 26 movers (8.0% of movers; rate 89.66%, all rows 0.35%)
  reading: SMOOTH  (4 s)
```

## te_p0172/early

```
== te_p0172/early: 4 refreshes, sticky from refresh 3; lookups rebuilt from refresh 2 ==
  checks: lookups = the run's (refresh 3 73,552 rows TRUE, ln-mean TRUE; refresh 4 73,558 rows TRUE, ln-mean TRUE); refresh 4's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 3 / before 4 / final): TRUE/TRUE/TRUE
  refresh 4: 73,324 rows, 323 moved > 1% (0.44%; log 0.44%; cells in the log 1.00%); movers by tier: 0 32, 1 290, 2 1; the lookup kept 172 rows from the one before
  inputs between refreshes 3 and 4: 74,568 export rows; 72,371 in the lookup both times, 2.4% of them moved > 1%; 30 rows' input switched
  switches: 6 lookup rows (6 entered, 0 left): entered 3 (gamma trim); entered 3 (not converged); 0.0% switch back in the final table; the next refresh would see 0
  movers by what changed among their cell's inputs (switches reach 617 rows, 49 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup              28        19    5.9%   67.9%
    another input in the cell switched                  589        30    9.3%    5.1%
    own input moved > 1%                              1,679       113   35.0%    6.7%
    another input in the cell moved > 1%             23,892        73   22.6%    0.3%
    largest input move in the cell 0.1-1%            33,629        58   18.0%    0.2%
    largest input move in the cell < 0.1%            13,507        30    9.3%    0.2%
  the same two tables under lookup rules: the current rule 241 switches reaching 2,405 rows (49 movers) | trim ignored 244 switches reaching 2,162 rows (16 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 239 switches reaching 2,405 rows (49 movers)
  gamma-trim cut (0.5%/tail): low 0.07603 / 0.07586 / 0.07603, high 7.148 / 7.147 / 7.159; rows within 1% of the cut before refresh 4: low 14, high 23
  fixed-point distance (refresh 4's lookup vs the one its table gives): 0.52% of 73,558 rows moved > 1% (p50 3.38e-06, p90 0.000237), 0 switched (0.00%)
  movers: 16.5% in mutual reference pairs (rows: 6.2%); smooth channel (7,221 rows): median |row move / input move| 0.0164, 1.4% above 1, 68.4% against the input; Tier-1 relative SE: movers 0.792, others 0.201
  optimizer fallback (pass records 7 and 8; matched to the tables by their trim records: TRUE): 15 cells fell back in refresh 3, 13 in refresh 4; 24 in only one of them, 0 chose differently; those cells hold 9 step rows and 6 movers (1.9% of movers; rate 66.67%, all rows 0.44%)
  reading: SMOOTH  (3 s)
```

## te_p0172/late

```
== te_p0172/late: 5 refreshes, sticky from refresh 3; lookups rebuilt from refresh 2 ==
  checks: lookups = the run's (refresh 4 97,945 rows TRUE, ln-mean TRUE; refresh 5 97,947 rows TRUE, ln-mean TRUE); refresh 5's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 4 / before 5 / final): TRUE/TRUE/TRUE
  refresh 5: 97,588 rows, 315 moved > 1% (0.32%; log 0.32%; cells in the log 0.56%); movers by tier: 0 29, 1 283, 2 3; the lookup kept 210 rows from the one before
  inputs between refreshes 4 and 5: 99,070 export rows; 95,825 in the lookup both times, 2.2% of them moved > 1%; 0 rows' input switched
  switches: 2 lookup rows (2 entered, 0 left): entered 2 (gamma trim); 0.0% switch back in the final table; the next refresh would see 1
  movers by what changed among their cell's inputs (switches reach 0 rows, 0 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup               0         0    0.0%      --
    another input in the cell switched                    0         0    0.0%      --
    own input moved > 1%                              2,087       128   40.6%    6.1%
    another input in the cell moved > 1%             31,184       125   39.7%    0.4%
    largest input move in the cell 0.1-1%            37,686        39   12.4%    0.1%
    largest input move in the cell < 0.1%            26,631        23    7.3%    0.1%
  the same two tables under lookup rules: the current rule 323 switches reaching 4,034 rows (28 movers) | trim ignored 329 switches reaching 3,709 rows (12 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 318 switches reaching 4,034 rows (28 movers)
  gamma-trim cut (0.5%/tail): low 0.08631 / 0.08615 / 0.08622, high 7.139 / 7.142 / 7.153; rows within 1% of the cut before refresh 5: low 19, high 16
  fixed-point distance (refresh 5's lookup vs the one its table gives): 0.35% of 97,947 rows moved > 1% (p50 1.02e-06, p90 0.000208), 1 switched (0.00%)
  movers: 21.2% in mutual reference pairs (rows: 5.3%); smooth channel (7,333 rows): median |row move / input move| 0.013, 1.7% above 1, 68.8% against the input; Tier-1 relative SE: movers 0.855, others 0.151
  optimizer fallback (pass records 8 and 9; matched to the tables by their trim records: TRUE): 16 cells fell back in refresh 4, 19 in refresh 5; 27 in only one of them, 0 chose differently; those cells hold 7 step rows and 0 movers (0.0% of movers; rate 0.00%, all rows 0.32%)
  reading: SMOOTH  (3 s)
```
