# What the tail trim does to a cell, and what a ridge weight near 1 means (v0160)

Table `data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` (sha256 a0b87bdd502d5e8f...; rev 506a65e, 2026-12-26 17:36:21 EST). Definitions: the header of `analysis/tail_trim_census.R`.

- The trim takes 36,204 rows out of 187,310 cells with an estimate, 18,102 at the low end and 18,102 at the high one; they carry 0.6% and 2.1% of the trade of the directly estimated rows.
- It reaches 28,793 cells (15.4%), takes out the largest supplier in 8,418 (4.5%) and leaves 213 without an estimate.
- It moves `opt_tariff` by more than 10% in 21,273 cells (11.4%, with 9.6% of trade); in a cell it reaches by a factor of 1.30 at the median and 3.50 at the 90th percentile. The median over all cells is 0.606 with the trim and 0.603 without.
- `opt_tariff` rebuilt from the published rows: largest relative difference 3.1e-16. Its maximum is 11.8 on published rows and 490.4 on flagged ones, which keep the cell's value from before the trim.

- 56.7% of the 3,574,089 published rows with a ridge weight have one of 0.9 or more. Half of these lie within 2.7% of the good's prior and 90% within 26.5%; 2.4% are more than a factor of two away. Below a weight of 0.5 half are more than 105.9% away.
- Of the 35,701 flagged rows with a weight, 11,952 have one of 0.9 or more, and lie a factor of 28 from the prior at the median.

