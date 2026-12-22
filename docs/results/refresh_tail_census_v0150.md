# What drives the rows the last gamma_V refreshes still move? (patch 0172)

Repo rev 1f9881e, 2026-12-22 16:29:28 EST. Script header: `analysis/refresh_tail_census.R`. Each row's Eq. (11) export moment takes gamma_V from the lookup built from the table before the refresh -- the gamma of the same exporter and good at its largest other destination, where that row is directly estimated, converged and inside the 0.5% gamma trim, the Stage-2a regional median where it is not -- so an input changes either smoothly or by a switch (the row entering or leaving the lookup).

Reading per run (fixed before the numbers; a description, nothing is decided by it): SWITCHES if at least half of the last refresh's movers sit in cells where an input switched in or out of the lookup; SMOOTH otherwise if at least half sit in cells where an input moved smoothly by more than 1%; AMPLIFIED otherwise if at least half sit in cells whose inputs all moved by at most 1%; MIXED otherwise.

## Summary

| run | refreshes | last refresh: rows moved > 1% | movers in switch-hit cells | smooth | quiet | lookup switches (next refresh) | fixed-point distance: rows > 1% / switched | reading |
|---|---|---|---|---|---|---|---|---|
| te_release/v0.15.0rc1 | 8 (sticky from refresh 3) | 0.84% of 4,995,296 | 0.2% | 71.1% | 28.7% | 81 (35) | 0.87% / 35 | SMOOTH |

Movers in switch-hit cells: own input switched, or another input in the cell did. Smooth: no switch in the cell and an input moved by more than 1%. Quiet: every input in the cell moved by at most 1%. Fixed-point distance: the lookup the last refresh ran with against the one its own table gives -- for an undamped, unsticky run the last step itself; for a damped run what an undamped next refresh would still change.

## te_release/v0.15.0rc1

```
== te_release/v0.15.0rc1: 8 refreshes, sticky from refresh 3; lookups rebuilt from refresh 2 ==
  checks: lookups = the run's (refresh 7 5,013,829 rows TRUE, ln-mean TRUE; refresh 8 5,013,910 rows TRUE, ln-mean TRUE); refresh 8's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 7 / before 8 / final): TRUE/TRUE/TRUE
  refresh 8: 4,995,296 rows, 41,838 moved > 1% (0.84%; log 0.84%; cells in the log 1.45%); movers by tier: 0 3,270, 1 38,457, 2 111; the lookup kept 11,165 rows from the one before
  inputs between refreshes 7 and 8: 5,068,500 export rows; 4,896,868 in the lookup both times, 1.7% of them moved > 1%; 35 rows' input switched
  switches: 81 lookup rows (81 entered, 0 left): entered 80 (gamma trim); entered 1 (not converged); 0.0% switch back in the final table; the next refresh would see 35
  movers by what changed among their cell's inputs (switches reach 731 rows, 85 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup              25        17    0.0%   68.0%
    another input in the cell switched                  706        68    0.2%    9.6%
    own input moved > 1%                             79,528    12,628   30.2%   15.9%
    another input in the cell moved > 1%          1,397,272    17,132   40.9%    1.2%
    largest input move in the cell 0.1-1%         1,760,590     8,393   20.1%    0.5%
    largest input move in the cell < 0.1%         1,757,175     3,600    8.6%    0.2%
  the same two tables under lookup rules: the current rule 16,222 switches reaching 262,691 rows (4,202 movers) | trim ignored 16,987 switches reaching 235,467 rows (4,029 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 16,156 switches reaching 255,741 rows (4,248 movers)
  gamma-trim cut (0.5%/tail): low 0.06914 / 0.069 / 0.06899, high 8.969 / 8.974 / 8.974; rows within 1% of the cut before refresh 8: low 746, high 920
  fixed-point distance (refresh 8's lookup vs the one its table gives): 0.87% of 5,013,910 rows moved > 1% (p50 4.86e-06, p90 0.000371), 35 switched (0.00%)
  movers: 10.0% in mutual reference pairs (rows: 5.2%); smooth channel (347,148 rows): median |row move / input move| 0.04, 5.6% above 1, 67.4% against the input; Tier-1 relative SE: movers 1.02, others 0.21
  optimizer fallback (pass records 11 and 12; matched to the tables by their trim records: TRUE): 836 cells fell back in refresh 7, 846 in refresh 8; 1,356 in only one of them, 9 chose differently; those cells hold 875 step rows and 659 movers (1.6% of movers; rate 75.31%, all rows 0.84%)
  reading: SMOOTH  (423 s)
```
