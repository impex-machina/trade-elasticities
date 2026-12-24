# One-off error in unit values, by trim (patch 0176)

124 goods (`--product-sample 0.1 --product-seed 20260926`), years 1995-2024; rev 38cb657, 2026-12-24 00:51:00 EST. Annual changes of unit values net of their importer-good-year mean, cells of at least four exporters.

| trim, absolute d ln p below | changes kept | variance | lag 1 | lag 2 | variance of lasting changes: variance + 2 x first autocovariance | mean annual x three-year product |
|---|---|---|---|---|---|---|
| 1 | 72.9% | 0.154 | -0.218 | -0.023 | 0.095 | 0.061 |
| 1.5 | 82.2% | 0.287 | -0.263 | -0.022 | 0.153 | 0.095 |
| 2 | 87.5% | 0.430 | -0.298 | -0.022 | 0.202 | 0.120 |
| 3 | 92.7% | 0.696 | -0.349 | -0.023 | 0.263 | 0.147 |
| none | 96.2% | 1.244 | -0.427 | -0.025 | 0.300 | 0.144 |

With a normal error of one size the rows for 2, 3 and none would be nearly the same. Without a trim the two estimates of the lasting variance agree if every change has a neighbour; under one the first is too high, because the trim drops the years in which a large error reverses.
