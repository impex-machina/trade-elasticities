# Do the last gamma_V refreshes settle? (patch 0171)

Run `..\te_release\v0.15.0rc1`: 8 refreshes on record; read: refreshes 5-8 (the tables before refreshes 5-8 and the final table); 4,975,974 rows directly estimated, converged and published in every table read (of 5,003,079 in the published one), 211,112 cells; rev 1f9881e, 2026-12-22 16:22:02 EST. Script header: `analysis/refresh_settling_census.R`.

## Per refresh

| refresh | log: rows moved > 1% | log: cells | rows: moved1 | moved2 | persist | flip | cells: moved1 | moved2 | persist | flip |
|---|---|---|---|---|---|---|---|---|---|---|
| 5 | 1.3% | 2.8% | 1.2% | -- | -- | -- | 2.8% | -- | -- | -- |
| 6 | 1.1% | 2.2% | 1.0% | 1.1% | 69.7% | 88.3% | 2.2% | 2.4% | 68.2% | 90.3% |
| 7 | 0.9% | 1.7% | 0.8% | 0.8% | 70.5% | 88.0% | 1.7% | 1.8% | 72.0% | 90.6% |
| 8 | 0.8% | 1.5% | 0.8% | 0.7% | 70.3% | 87.2% | 1.5% | 1.3% | 73.0% | 90.8% |

moved1: the share moved by more than 1% in the refresh; moved2: over it and the refresh before (a two-value cycle shows moved2 far below moved1); persist: of the refresh's movers, the share that also moved in the refresh before; flip: of the rows that moved in both, the share whose move changed sign (a cycle shows flip near 100%, a drift near 0%). The log columns are the run's `_gamma_v_refresh.csv`, on its own row set.

## The last refresh (8)

37,470 rows moved by more than 1% (0.8% of the rows read): median |d ln gamma| 0.023, p90 0.124. Of them, 45.8% were back within 1% of their value two refreshes earlier (median move over the last two refreshes 0.51 of the move in the last one); 18,729 moved by more than 1% in every refresh read; 87.2% of the rows that moved in both of the last two refreshes reversed direction.

By tier: tier 0 3,022, tier 1 34,358, tier 2 90 (Tier 1: 91.7%). They sit in 1,081 of 1,240 goods; the top 10 goods hold 11.9% of them: 8404 644/2,409, 7114 579/2,082, 6210 547/8,239, 4907 521/2,849, 6911 434/7,769, 8609 411/4,998, 8405 392/2,360, 8307 325/4,447, 8539 317/9,147, 8502 299/6,243.

Cells: 3,064 cells' opt_tariff moved by more than 1% (1.5%), median |d ln opt_tariff| 0.028; 50.1% back within 1% of two refreshes earlier; in 753 of 1,240 goods.

**Reading: UNSETTLED.** (SETTLED: the last refresh moved at most 1% of rows and of cells; TWO-VALUE CYCLE: at least 80% reversed and at least 80% back within 1% of two refreshes earlier; DRIFT: at most 20% reversed; UNSETTLED: otherwise -- the rows still moving reverse direction but do not return to where they were.)
