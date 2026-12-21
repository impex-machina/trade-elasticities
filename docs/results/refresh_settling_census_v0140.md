# Do the last gamma_V refreshes settle? (patch 0171)

Run `..\te_release\v0.14.0rc1`: 8 refreshes on record; read: refreshes 5-8 (the tables before refreshes 5-8 and the final table); 4,974,872 rows directly estimated, converged and published in every table read (of 5,003,440 in the published one), 211,109 cells; rev e9166ca, 2026-12-21 15:23:05 EST. Script header: `analysis/refresh_settling_census.R`.

## Per refresh

| refresh | log: rows moved > 1% | log: cells | rows: moved1 | moved2 | persist | flip | cells: moved1 | moved2 | persist | flip |
|---|---|---|---|---|---|---|---|---|---|---|
| 5 | 1.8% | 4.5% | 1.8% | -- | -- | -- | 4.5% | -- | -- | -- |
| 6 | 1.6% | 4.1% | 1.6% | 1.8% | 58.3% | 86.8% | 4.1% | 4.9% | 53.9% | 87.6% |
| 7 | 1.6% | 3.8% | 1.5% | 1.7% | 54.5% | 88.0% | 3.8% | 4.6% | 52.5% | 89.2% |
| 8 | 1.5% | 3.8% | 1.4% | 1.6% | 54.5% | 86.6% | 3.8% | 4.4% | 50.1% | 86.8% |

moved1: the share moved by more than 1% in the refresh; moved2: over it and the refresh before (a two-value cycle shows moved2 far below moved1); persist: of the refresh's movers, the share that also moved in the refresh before; flip: of the rows that moved in both, the share whose move changed sign (a cycle shows flip near 100%, a drift near 0%). The log columns are the run's `_gamma_v_refresh.csv`, on its own row set.

## The last refresh (8)

70,075 rows moved by more than 1% (1.4% of the rows read): median |d ln gamma| 0.028, p90 0.224. Of them, 34.3% were back within 1% of their value two refreshes earlier (median move over the last two refreshes 0.62 of the move in the last one); 25,263 moved by more than 1% in every refresh read; 86.6% of the rows that moved in both of the last two refreshes reversed direction.

By tier: tier 0 6,423, tier 1 63,460, tier 2 192 (Tier 1: 90.6%). They sit in 1,138 of 1,240 goods; the top 10 goods hold 10.3% of them: 8404 1,241/2,432, 9508 1,038/2,718, 6812 786/3,011, 7114 695/2,091, 4907 625/2,759, 8405 609/2,355, 8907 568/2,952, 6210 567/8,206, 6405 561/8,061, 5212 543/3,636.

Cells: 7,921 cells' opt_tariff moved by more than 1% (3.8%), median |d ln opt_tariff| 0.035; 31.7% back within 1% of two refreshes earlier; in 983 of 1,240 goods.

**Reading: UNSETTLED.** (SETTLED: the last refresh moved at most 1% of rows and of cells; TWO-VALUE CYCLE: at least 80% reversed and at least 80% back within 1% of two refreshes earlier; DRIFT: at most 20% reversed; UNSETTLED: otherwise -- the rows still moving reverse direction but do not return to where they were.)
