# The search in ln gamma against the search in gamma, on BACI (patch 0180)

One Stage-2b pass on the same inputs with `--stage2-gradient numeric` (`baci_hs92_v202601_elast_country_hs4_fixed_sigma_pass1.rds`) and `log` (`baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds`); rev 6686141, 2026-12-25 04:55:08 EST. The rule: the header of `analysis/stage2_search_census.R`.

**The search in ln gamma: AS GOOD OR BETTER.** Its objective is above the other's by more than 1e-4 in 0.30% of 4,046 cells and below it by as much in 5.4%; cells without convergence 55 -> 0. The median row's gamma moves by 6.1e-05 in logs, 6.1% of rows by more than 1%.

| | cells | objective higher | lower | lower by > 1% | not converged | gamma moves > 1%, rows | > 10% | > 1%, cells with > 20 rows |
|---|---|---|---|---|---|---|---|---|
| BACI | 4,046 | 0.30% | 5.4% | 0.9% | 55 -> 0 | 6.1% | 2.4% | 6.2% |
