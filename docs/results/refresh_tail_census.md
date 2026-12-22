# What drives the rows the last gamma_V refreshes still move? (patch 0172)

Repo rev 5d860de, 2026-12-21 21:39:15 EST. Script header: `analysis/refresh_tail_census.R`. Each row's Eq. (11) export moment takes gamma_V from the lookup built from the table before the refresh -- the gamma of the same exporter and good at its largest other destination, where that row is directly estimated, converged and inside the 0.5% gamma trim, the Stage-2a regional median where it is not -- so an input changes either smoothly or by a switch (the row entering or leaving the lookup).

Reading per run (fixed before the numbers; a description, nothing is decided by it): SWITCHES if at least half of the last refresh's movers sit in cells where an input switched in or out of the lookup; SMOOTH otherwise if at least half sit in cells where an input moved smoothly by more than 1%; AMPLIFIED otherwise if at least half sit in cells whose inputs all moved by at most 1%; MIXED otherwise.

## Summary

| run | refreshes | last refresh: rows moved > 1% | movers in switch-hit cells | smooth | quiet | lookup switches (next refresh) | fixed-point distance: rows > 1% / switched | reading |
|---|---|---|---|---|---|---|---|---|
| te_release/v0.14.0rc1 | 8 (undamped) | 1.51% of 4,994,870 | 39.9% | 47.7% | 12.4% | 17,102 (16,082) | 1.51% / 16,082 | MIXED |
| te_p0169/odd | 8 (undamped) | 0.85% of 90,217 | 39.2% | 48.6% | 12.2% | 198 (285) | 0.85% / 285 | MIXED |
| te_p0169/even | 8 (undamped) | 0.41% of 92,167 | 16.1% | 64.0% | 19.8% | 267 (206) | 0.41% / 206 | SMOOTH |
| te_p0169/early | 8 (undamped) | 0.64% of 73,367 | 64.5% | 7.4% | 28.0% | 264 (161) | 0.64% / 161 | SWITCHES |
| te_p0169/late | 8 (undamped) | 0.51% of 97,773 | 33.0% | 37.7% | 29.4% | 225 (186) | 0.51% / 186 | MIXED |
| te_p0170/odd | 8 (damped from refresh 3 (weight 0.5)) | 0.67% of 90,311 | 55.5% | 27.6% | 16.9% | 178 (171) | 0.83% / 171 | SWITCHES |
| te_p0170/even | 5 (damped from refresh 3 (weight 0.5)) | 0.34% of 92,129 | 23.3% | 65.6% | 11.0% | 234 (190) | 0.91% / 190 | SMOOTH |
| te_p0170/early | 6 (damped from refresh 3 (weight 0.5)) | 0.42% of 73,380 | 23.3% | 25.2% | 51.5% | 248 (155) | 0.97% / 155 | AMPLIFIED |
| te_p0170/late | 6 (damped from refresh 3 (weight 0.5)) | 0.50% of 97,804 | 26.4% | 44.5% | 29.1% | 414 (117) | 0.84% / 117 | MIXED |

Movers in switch-hit cells: own input switched, or another input in the cell did. Smooth: no switch in the cell and an input moved by more than 1%. Quiet: every input in the cell moved by at most 1%. Fixed-point distance: the lookup the last refresh ran with against the one its own table gives -- for an undamped, unsticky run the last step itself; for a damped run what an undamped next refresh would still change.

## te_release/v0.14.0rc1

```
== te_release/v0.14.0rc1: 8 refreshes, undamped; lookups rebuilt from refresh 7 ==
  checks: lookups = the run's (refresh 7 5,001,968 rows TRUE, ln-mean TRUE; refresh 8 5,002,382 rows TRUE, ln-mean TRUE); refresh 8's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 7 / before 8 / final): TRUE/TRUE/TRUE
  refresh 8: 4,994,870 rows, 75,251 moved > 1% (1.51%; log 1.51%; cells in the log 3.75%); movers by tier: 0 6,768, 1 68,267, 2 216
  inputs between refreshes 7 and 8: 5,068,500 export rows; 4,871,258 in the lookup both times, 2.5% of them moved > 1%; 20,697 rows' input switched
  switches: 17,102 lookup rows (8,758 entered, 8,344 left): entered 8,082 (not converged); left 7,686 (not converged); entered 676 (gamma trim); left 658 (gamma trim); 48.0% switch back in the final table; the next refresh would see 16,082
  movers by what changed among their cell's inputs (switches reach 493,218 rows, 30,043 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup          19,573     8,911   11.8%   45.5%
    another input in the cell switched              473,645    21,132   28.1%    4.5%
    own input moved > 1%                             89,943    17,011   22.6%   18.9%
    another input in the cell moved > 1%          1,383,981    18,852   25.1%    1.4%
    largest input move in the cell 0.1-1%         1,548,244     6,514    8.7%    0.4%
    largest input move in the cell < 0.1%         1,479,484     2,831    3.8%    0.2%
  the same two tables under lookup rules: the current rule 17,102 switches reaching 493,218 rows (30,043 movers) | trim ignored 17,020 switches reaching 250,030 rows (11,275 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 17,056 switches reaching 486,502 rows (29,525 movers)
  gamma-trim cut (0.5%/tail): low 0.06976 / 0.06969 / 0.0693, high 8.95 / 8.956 / 8.963; rows within 1% of the cut before refresh 8: low 752, high 915
  fixed-point distance (refresh 8's lookup vs the one its table gives): 1.51% of 4,994,870 rows moved > 1% (p50 6.72e-06, p90 0.000491), 16,082 switched (0.32%)
  movers: 8.9% in mutual reference pairs (rows: 5.2%); smooth channel (353,478 rows): median |row move / input move| 0.0361, 5.3% above 1, 67.6% against the input; Tier-1 relative SE: movers 0.814, others 0.208
  optimizer fallback (pass records 11 and 12; matched to the tables by their trim records: TRUE): 859 cells fell back in refresh 7, 851 in refresh 8; 1,356 in only one of them, 3 chose differently; those cells hold 861 step rows and 654 movers (0.9% of movers; rate 75.96%, all rows 1.51%)
  reading: MIXED  (84 s)
```

## te_p0169/odd

```
== te_p0169/odd: 8 refreshes, undamped; lookups rebuilt from refresh 7 ==
  checks: lookups = the run's (refresh 7 90,352 rows TRUE, ln-mean n/a; refresh 8 90,352 rows TRUE, ln-mean n/a); refresh 8's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 7 / before 8 / final): TRUE/TRUE/TRUE
  refresh 8: 90,217 rows, 763 moved > 1% (0.85%; log 0.85%; cells in the log 2.14%); movers by tier: 0 83, 1 679, 2 1
  inputs between refreshes 7 and 8: 91,862 export rows; 88,820 in the lookup both times, 1.4% of them moved > 1%; 177 rows' input switched
  switches: 198 lookup rows (99 entered, 99 left): left 82 (not converged); entered 82 (not converged); left 17 (gamma trim); entered 17 (gamma trim); 59.1% switch back in the final table; the next refresh would see 285
  movers by what changed among their cell's inputs (switches reach 5,229 rows, 299 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup             156       102   13.4%   65.4%
    another input in the cell switched                5,073       197   25.8%    3.9%
    own input moved > 1%                                974       231   30.3%   23.7%
    another input in the cell moved > 1%             19,228       140   18.3%    0.7%
    largest input move in the cell 0.1-1%            17,156        32    4.2%    0.2%
    largest input move in the cell < 0.1%            47,630        61    8.0%    0.1%
  the same two tables under lookup rules: the current rule 198 switches reaching 5,229 rows (299 movers) | trim ignored 182 switches reaching 771 rows (1 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 194 switches reaching 7,247 rows (301 movers)
  gamma-trim cut (0.5%/tail): low 0.07199 / 0.07156 / 0.07178, high 6.341 / 6.325 / 6.352; rows within 1% of the cut before refresh 8: low 15, high 21
  fixed-point distance (refresh 8's lookup vs the one its table gives): 0.85% of 90,217 rows moved > 1% (p50 8.65e-06, p90 0.000298), 285 switched (0.31%)
  movers: 9.4% in mutual reference pairs (rows: 5.3%); smooth channel (2,940 rows): median |row move / input move| 0.0319, 3.4% above 1, 71.2% against the input; Tier-1 relative SE: movers 0.565, others 0.229
  optimizer fallback (pass records 11 and 12; matched to the tables by their trim records: TRUE): 13 cells fell back in refresh 7, 11 in refresh 8; 22 in only one of them, 0 chose differently; those cells hold 9 step rows and 7 movers (0.9% of movers; rate 77.78%, all rows 0.85%)
  reading: MIXED  (2 s)
```

## te_p0169/even

```
== te_p0169/even: 8 refreshes, undamped; lookups rebuilt from refresh 7 ==
  checks: lookups = the run's (refresh 7 92,197 rows TRUE, ln-mean n/a; refresh 8 92,266 rows TRUE, ln-mean n/a); refresh 8's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 7 / before 8 / final): TRUE/TRUE/TRUE
  refresh 8: 92,167 rows, 378 moved > 1% (0.41%; log 0.41%; cells in the log 1.17%); movers by tier: 0 41, 1 337
  inputs between refreshes 7 and 8: 93,758 export rows; 90,550 in the lookup both times, 1.4% of them moved > 1%; 57 rows' input switched
  switches: 267 lookup rows (168 entered, 99 left): entered 161 (not converged); left 92 (not converged); left 7 (gamma trim); entered 7 (gamma trim); 34.5% switch back in the final table; the next refresh would see 206
  movers by what changed among their cell's inputs (switches reach 1,713 rows, 61 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup              56        15    4.0%   26.8%
    another input in the cell switched                1,657        46   12.2%    2.8%
    own input moved > 1%                              1,073       157   41.5%   14.6%
    another input in the cell moved > 1%             18,141        85   22.5%    0.5%
    largest input move in the cell 0.1-1%            32,994        26    6.9%    0.1%
    largest input move in the cell < 0.1%            38,246        49   13.0%    0.1%
  the same two tables under lookup rules: the current rule 267 switches reaching 1,713 rows (61 movers) | trim ignored 269 switches reaching 1,553 rows (28 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 264 switches reaching 2,269 rows (61 movers)
  gamma-trim cut (0.5%/tail): low 0.07191 / 0.07158 / 0.07164, high 6.215 / 6.203 / 6.215; rows within 1% of the cut before refresh 8: low 19, high 16
  fixed-point distance (refresh 8's lookup vs the one its table gives): 0.41% of 92,167 rows moved > 1% (p50 7.69e-06, p90 0.000259), 206 switched (0.22%)
  movers: 17.5% in mutual reference pairs (rows: 5.3%); smooth channel (4,278 rows): median |row move / input move| 0.0325, 3.3% above 1, 70.1% against the input; Tier-1 relative SE: movers 0.645, others 0.233
  optimizer fallback (pass records 11 and 12; matched to the tables by their trim records: TRUE): 17 cells fell back in refresh 7, 15 in refresh 8; 28 in only one of them, 0 chose differently; those cells hold 8 step rows and 2 movers (0.5% of movers; rate 25.00%, all rows 0.41%)
  reading: SMOOTH  (3 s)
```

## te_p0169/early

```
== te_p0169/early: 8 refreshes, undamped; lookups rebuilt from refresh 7 ==
  checks: lookups = the run's (refresh 7 73,406 rows TRUE, ln-mean n/a; refresh 8 73,436 rows TRUE, ln-mean n/a); refresh 8's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 7 / before 8 / final): TRUE/TRUE/TRUE
  refresh 8: 73,367 rows, 471 moved > 1% (0.64%; log 0.64%; cells in the log 2.12%); movers by tier: 0 60, 1 407, 2 4
  inputs between refreshes 7 and 8: 74,568 export rows; 72,191 in the lookup both times, 0.3% of them moved > 1%; 194 rows' input switched
  switches: 264 lookup rows (147 entered, 117 left): entered 139 (not converged); left 109 (not converged); left 8 (gamma trim); entered 8 (gamma trim); 34.5% switch back in the final table; the next refresh would see 161
  movers by what changed among their cell's inputs (switches reach 3,376 rows, 304 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup             182        97   20.6%   53.3%
    another input in the cell switched                3,194       207   43.9%    6.5%
    own input moved > 1%                                152        12    2.5%    7.9%
    another input in the cell moved > 1%              3,698        23    4.9%    0.6%
    largest input move in the cell 0.1-1%            21,406        15    3.2%    0.1%
    largest input move in the cell < 0.1%            44,735       117   24.8%    0.3%
  the same two tables under lookup rules: the current rule 264 switches reaching 3,376 rows (304 movers) | trim ignored 268 switches reaching 2,165 rows (67 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 260 switches reaching 3,376 rows (304 movers)
  gamma-trim cut (0.5%/tail): low 0.07659 / 0.07684 / 0.07603, high 7.161 / 7.15 / 7.159; rows within 1% of the cut before refresh 8: low 14, high 22
  fixed-point distance (refresh 8's lookup vs the one its table gives): 0.64% of 73,367 rows moved > 1% (p50 3.38e-07, p90 0.000162), 161 switched (0.22%)
  movers: 8.8% in mutual reference pairs (rows: 6.2%); smooth channel (1,876 rows): median |row move / input move| 0.0228, 2.0% above 1, 66.2% against the input; Tier-1 relative SE: movers 0.731, others 0.2
  optimizer fallback (pass records 11 and 12; matched to the tables by their trim records: TRUE): 19 cells fell back in refresh 7, 15 in refresh 8; 26 in only one of them, 1 chose differently; those cells hold 17 step rows and 9 movers (1.9% of movers; rate 52.94%, all rows 0.64%)
  reading: SWITCHES  (2 s)
```

## te_p0169/late

```
== te_p0169/late: 8 refreshes, undamped; lookups rebuilt from refresh 7 ==
  checks: lookups = the run's (refresh 7 97,862 rows TRUE, ln-mean n/a; refresh 8 97,887 rows TRUE, ln-mean n/a); refresh 8's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 7 / before 8 / final): TRUE/TRUE/TRUE
  refresh 8: 97,773 rows, 494 moved > 1% (0.51%; log 0.51%; cells in the log 0.87%); movers by tier: 0 39, 1 454, 2 1
  inputs between refreshes 7 and 8: 99,070 export rows; 95,585 in the lookup both times, 0.7% of them moved > 1%; 310 rows' input switched
  switches: 225 lookup rows (125 entered, 100 left): entered 105 (not converged); left 80 (not converged); left 20 (gamma trim); entered 20 (gamma trim); 31.1% switch back in the final table; the next refresh would see 186
  movers by what changed among their cell's inputs (switches reach 6,523 rows, 163 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup             290       104   21.1%   35.9%
    another input in the cell switched                6,233        59   11.9%    0.9%
    own input moved > 1%                                536        48    9.7%    9.0%
    another input in the cell moved > 1%             11,443       138   27.9%    1.2%
    largest input move in the cell 0.1-1%            31,034        98   19.8%    0.3%
    largest input move in the cell < 0.1%            48,237        47    9.5%    0.1%
  the same two tables under lookup rules: the current rule 225 switches reaching 6,523 rows (163 movers) | trim ignored 197 switches reaching 4,150 rows (67 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 212 switches reaching 7,688 rows (163 movers)
  gamma-trim cut (0.5%/tail): low 0.08768 / 0.08628 / 0.08617, high 7.121 / 7.137 / 7.148; rows within 1% of the cut before refresh 8: low 21, high 17
  fixed-point distance (refresh 8's lookup vs the one its table gives): 0.51% of 97,773 rows moved > 1% (p50 4.16e-07, p90 0.000177), 186 switched (0.19%)
  movers: 9.3% in mutual reference pairs (rows: 5.3%); smooth channel (3,866 rows): median |row move / input move| 0.0139, 2.9% above 1, 64.9% against the input; Tier-1 relative SE: movers 0.911, others 0.151
  optimizer fallback (pass records 11 and 12; matched to the tables by their trim records: TRUE): 10 cells fell back in refresh 7, 10 in refresh 8; 12 in only one of them, 0 chose differently; those cells hold 10 step rows and 10 movers (2.0% of movers; rate 100.00%, all rows 0.51%)
  reading: MIXED  (3 s)
```

## te_p0170/odd

```
== te_p0170/odd: 8 refreshes, damped from refresh 3 (weight 0.5); lookups rebuilt from refresh 2 ==
  checks: lookups = the run's (refresh 7 90,425 rows TRUE, ln-mean TRUE; refresh 8 90,397 rows TRUE, ln-mean TRUE); refresh 8's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 7 / before 8 / final): TRUE/TRUE/TRUE
  refresh 8: 90,311 rows, 605 moved > 1% (0.67%; log 0.67%; cells in the log 1.59%); movers by tier: 0 72, 1 532, 2 1
  inputs between refreshes 7 and 8: 91,862 export rows; 88,823 in the lookup both times, 0.8% of them moved > 1%; 208 rows' input switched
  switches: 178 lookup rows (75 entered, 103 left): left 92 (not converged); entered 63 (not converged); entered 12 (gamma trim); left 11 (gamma trim); 50.6% switch back in the final table; the next refresh would see 171
  movers by what changed among their cell's inputs (switches reach 6,498 rows, 336 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup             194       138   22.8%   71.1%
    another input in the cell switched                6,304       198   32.7%    3.1%
    own input moved > 1%                                652        97   16.0%   14.9%
    another input in the cell moved > 1%             15,322        70   11.6%    0.5%
    largest input move in the cell 0.1-1%            42,384        73   12.1%    0.2%
    largest input move in the cell < 0.1%            25,455        29    4.8%    0.1%
  the same two tables under lookup rules: the current rule 178 switches reaching 6,498 rows (336 movers) | trim ignored 170 switches reaching 349 rows (20 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 174 switches reaching 3,982 rows (262 movers)
  gamma-trim cut (0.5%/tail): low 0.07218 / 0.07177 / 0.07196, high 6.333 / 6.338 / 6.344; rows within 1% of the cut before refresh 8: low 16, high 21
  fixed-point distance (refresh 8's lookup vs the one its table gives): 0.83% of 90,311 rows moved > 1% (p50 1.52e-05, p90 0.000342), 171 switched (0.19%)
  movers: 7.6% in mutual reference pairs (rows: 5.3%); smooth channel (4,819 rows): median |row move / input move| 0.0302, 2.6% above 1, 68.8% against the input; Tier-1 relative SE: movers 0.597, others 0.229
  optimizer fallback (pass records 11 and 12; matched to the tables by their trim records: TRUE): 11 cells fell back in refresh 7, 16 in refresh 8; 21 in only one of them, 0 chose differently; those cells hold 6 step rows and 6 movers (1.0% of movers; rate 100.00%, all rows 0.67%)
  reading: SWITCHES  (5 s)
```

## te_p0170/even

```
== te_p0170/even: 5 refreshes, damped from refresh 3 (weight 0.5); lookups rebuilt from refresh 2 ==
  checks: lookups = the run's (refresh 4 92,299 rows TRUE, ln-mean TRUE; refresh 5 92,221 rows TRUE, ln-mean TRUE); refresh 5's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 4 / before 5 / final): TRUE/TRUE/TRUE
  refresh 5: 92,129 rows, 317 moved > 1% (0.34%; log 0.34%; cells in the log 0.93%); movers by tier: 0 37, 1 280
  inputs between refreshes 4 and 5: 93,758 export rows; 90,433 in the lookup both times, 2.7% of them moved > 1%; 172 rows' input switched
  switches: 234 lookup rows (78 entered, 156 left): left 152 (not converged); entered 74 (not converged); left 4 (gamma trim); entered 4 (gamma trim); 44.0% switch back in the final table; the next refresh would see 190
  movers by what changed among their cell's inputs (switches reach 2,573 rows, 74 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup             150        36   11.4%   24.0%
    another input in the cell switched                2,423        38   12.0%    1.6%
    own input moved > 1%                              2,240        96   30.3%    4.3%
    another input in the cell moved > 1%             44,100       112   35.3%    0.3%
    largest input move in the cell 0.1-1%            35,190        27    8.5%    0.1%
    largest input move in the cell < 0.1%             8,026         8    2.5%    0.1%
  the same two tables under lookup rules: the current rule 234 switches reaching 2,573 rows (74 movers) | trim ignored 240 switches reaching 2,914 rows (97 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 231 switches reaching 2,642 rows (74 movers)
  gamma-trim cut (0.5%/tail): low 0.07155 / 0.07182 / 0.07177, high 6.228 / 6.22 / 6.229; rows within 1% of the cut before refresh 5: low 21, high 13
  fixed-point distance (refresh 5's lookup vs the one its table gives): 0.91% of 92,129 rows moved > 1% (p50 3.01e-05, p90 0.000642), 190 switched (0.21%)
  movers: 22.1% in mutual reference pairs (rows: 5.3%); smooth channel (11,499 rows): median |row move / input move| 0.0248, 1.8% above 1, 69.1% against the input; Tier-1 relative SE: movers 0.486, others 0.233
  optimizer fallback (pass records 8 and 9; matched to the tables by their trim records: TRUE): 8 cells fell back in refresh 4, 16 in refresh 5; 22 in only one of them, 0 chose differently; those cells hold 2 step rows and 0 movers (0.0% of movers; rate 0.00%, all rows 0.34%)
  reading: SMOOTH  (4 s)
```

## te_p0170/early

```
== te_p0170/early: 6 refreshes, damped from refresh 3 (weight 0.5); lookups rebuilt from refresh 2 ==
  checks: lookups = the run's (refresh 5 73,411 rows TRUE, ln-mean TRUE; refresh 6 73,433 rows TRUE, ln-mean TRUE); refresh 6's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 5 / before 6 / final): TRUE/TRUE/TRUE
  refresh 6: 73,380 rows, 305 moved > 1% (0.42%; log 0.42%; cells in the log 0.97%); movers by tier: 0 38, 1 264, 2 3
  inputs between refreshes 5 and 6: 74,568 export rows; 72,236 in the lookup both times, 1.2% of them moved > 1%; 101 rows' input switched
  switches: 248 lookup rows (135 entered, 113 left): entered 132 (not converged); left 110 (not converged); left 3 (gamma trim); entered 3 (gamma trim); 40.3% switch back in the final table; the next refresh would see 155
  movers by what changed among their cell's inputs (switches reach 2,572 rows, 71 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup              99        28    9.2%   28.3%
    another input in the cell switched                2,473        43   14.1%    1.7%
    own input moved > 1%                                763        43   14.1%    5.6%
    another input in the cell moved > 1%             12,171        34   11.1%    0.3%
    largest input move in the cell 0.1-1%            27,878        97   31.8%    0.3%
    largest input move in the cell < 0.1%            29,996        60   19.7%    0.2%
  the same two tables under lookup rules: the current rule 248 switches reaching 2,572 rows (71 movers) | trim ignored 261 switches reaching 3,224 rows (35 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 246 switches reaching 2,572 rows (71 movers)
  gamma-trim cut (0.5%/tail): low 0.07635 / 0.07659 / 0.07586, high 7.159 / 7.156 / 7.151; rows within 1% of the cut before refresh 6: low 13, high 22
  fixed-point distance (refresh 6's lookup vs the one its table gives): 0.97% of 73,380 rows moved > 1% (p50 7.23e-06, p90 0.000329), 155 switched (0.21%)
  movers: 11.9% in mutual reference pairs (rows: 6.2%); smooth channel (5,219 rows): median |row move / input move| 0.0235, 2.1% above 1, 68.4% against the input; Tier-1 relative SE: movers 1.03, others 0.201
  optimizer fallback (pass records 9 and 10; matched to the tables by their trim records: TRUE): 20 cells fell back in refresh 5, 15 in refresh 6; 27 in only one of them, 0 chose differently; those cells hold 34 step rows and 29 movers (9.5% of movers; rate 85.29%, all rows 0.42%)
  reading: AMPLIFIED  (3 s)
```

## te_p0170/late

```
== te_p0170/late: 6 refreshes, damped from refresh 3 (weight 0.5); lookups rebuilt from refresh 2 ==
  checks: lookups = the run's (refresh 5 97,692 rows TRUE, ln-mean TRUE; refresh 6 97,874 rows TRUE, ln-mean TRUE); refresh 6's logged step reproduces: TRUE; V row in the table for 100.0% of export rows; cut reproduces (before 5 / before 6 / final): TRUE/TRUE/TRUE
  refresh 6: 97,804 rows, 488 moved > 1% (0.50%; log 0.50%; cells in the log 0.87%); movers by tier: 0 37, 1 451
  inputs between refreshes 5 and 6: 99,070 export rows; 95,524 in the lookup both times, 1.3% of them moved > 1%; 293 rows' input switched
  switches: 414 lookup rows (298 entered, 116 left): entered 275 (not converged); left 93 (not converged); left 23 (gamma trim); entered 23 (gamma trim); 11.8% switch back in the final table; the next refresh would see 117
  movers by what changed among their cell's inputs (switches reach 8,515 rows, 129 movers; consistent: TRUE):
                                                       rows    movers   share    rate
    own input switched in/out of the lookup             286        90   18.4%   31.5%
    another input in the cell switched                8,229        39    8.0%    0.5%
    own input moved > 1%                              1,094        65   13.3%    5.9%
    another input in the cell moved > 1%             17,129       152   31.1%    0.9%
    largest input move in the cell 0.1-1%            47,961       119   24.4%    0.2%
    largest input move in the cell < 0.1%            23,105        23    4.7%    0.1%
  the same two tables under lookup rules: the current rule 414 switches reaching 8,515 rows (129 movers) | trim ignored 384 switches reaching 8,251 rows (73 movers) | trim and convergence ignored 0 switches reaching 0 rows (0 movers) | gamma-trim cut frozen at the earlier table's 399 switches reaching 7,449 rows (114 movers)
  gamma-trim cut (0.5%/tail): low 0.08835 / 0.08631 / 0.08628, high 7.129 / 7.176 / 7.157; rows within 1% of the cut before refresh 6: low 17, high 17
  fixed-point distance (refresh 6's lookup vs the one its table gives): 0.84% of 97,804 rows moved > 1% (p50 4.69e-06, p90 0.00033), 117 switched (0.12%)
  movers: 10.0% in mutual reference pairs (rows: 5.3%); smooth channel (5,628 rows): median |row move / input move| 0.0166, 2.3% above 1, 67.9% against the input; Tier-1 relative SE: movers 0.86, others 0.151
  optimizer fallback (pass records 9 and 10; matched to the tables by their trim records: TRUE): 14 cells fell back in refresh 5, 16 in refresh 6; 16 in only one of them, 0 chose differently; those cells hold 0 step rows and 0 movers (0.0% of movers; rate --, all rows 0.50%)
  reading: MIXED  (4 s)
```
