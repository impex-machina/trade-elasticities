# Stage 2's search: in gamma, or in ln gamma (patch 0180)

Rev 0ea976f, 2026-12-24 22:43:15 EST. The worlds, the runs and the rules: the headers of `validation/known_truth_stage2_search.R` and `analysis/stage2_search_census.R`.

**One pass on identical inputs: AS GOOD OR BETTER.** `log` against `numeric`:

| | cells | objective higher | lower | lower by > 1% | not converged | gamma moves > 1%, rows | > 10% | > 1%, cells with > 20 rows |
|---|---|---|---|---|---|---|---|---|
| published settings, usual cells | 1,618 | 0.12% | 0.6% | 0.1% | 4 -> 0 | 1.3% | 0.4% | 0.0% |
| published settings, large cells | 135 | 0.00% | 5.2% | 1.5% | 2 -> 0 | 5.0% | 2.2% | 5.0% |
| new settings, usual cells | 1,618 | 0.12% | 3.1% | 0.4% | 14 -> 0 | 4.4% | 1.5% | 0.0% |
| new settings, large cells | 135 | 0.00% | 19.3% | 3.7% | 6 -> 0 | 17.3% | 7.7% | 17.3% |
| new settings, large cells, BACI's ridge | 135 | 0.00% | 36.3% | 6.7% | 11 -> 0 | 30.0% | 12.7% | 30.0% |

**The whole short run, new settings, against the truth: NO LOSS.** On average over the three worlds the error of cells' opt_tariff differs by -0.002, of gamma by -0.001, the products' r of gamma by +0.001 [-0.001, +0.002] and of opt_tariff by +0.001 [-0.004, +0.006] (goods resampled).

| seed | search | cells' opt_tariff | gamma, rows | products' r of gamma | of opt_tariff | cells not converged |
|---|---|---|---|---|---|---|
| 20261021 | numeric | 0.485 | 0.617 | 0.607 | 0.792 | 5 |
| 20261021 | log | 0.481 | 0.617 | 0.607 | 0.793 | 0 |
| 20261022 | numeric | 0.541 | 0.646 | 0.535 | 0.770 | 3 |
| 20261022 | log | 0.542 | 0.645 | 0.537 | 0.772 | 0 |
| 20261023 | numeric | 0.536 | 0.654 | 0.563 | 0.777 | 2 |
| 20261023 | log | 0.535 | 0.654 | 0.564 | 0.776 | 0 |
| 20261031, large cells | numeric | 0.472 | 0.546 | -- | -- | 1 |
| 20261031, large cells | log | 0.476 | 0.545 | -- | -- | 0 |
