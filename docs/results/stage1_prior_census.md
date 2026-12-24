# The Stage-1 prior by product: how much of it is noise (patch 0176)

355 products with at least 10 supplying cells in both tables; 200 random halves of the importers; published table `baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds`; rev 38cb657, 2026-12-23 23:02:43 EST. Definitions and the reading: the header of `analysis/stage1_prior_census.R`.

| Stage 1 | cells with an estimate | clean | fallback sigma | cells per product that supply the prior | r between halves of the importers | reliability of the whole prior | its root |
|---|---|---|---|---|---|---|---|
| published | 54,560 | 62% | 2.48 | 60 | 0.58 | 0.74 | 0.86 |
| window | 46,015 | 48% | 2.77 | 39 | 0.33 | 0.50 | 0.70 |

**`window` against the published Stage 1: FALLS BACK.** Reliability changes by -0.242 [-0.332, -0.163], products resampled. The two priors correlate at 0.60 across products, and the level of ln omega moves by -0.23 at the median.

The root is the prior's correlation with its noise-free value. That value need not be the truth: what error adds to every cell of a product alike agrees between the halves too. The cell counts are over the products of each table that both hold.
