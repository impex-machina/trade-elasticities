# Product-level companion table (patches 0127-0128)

Built from `data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` (1240 products); written to `data/derived/product/baci_hs92_v202601_elast_hs4_product_summary.csv`, its supply side (for comparison only: Known limitations) to `baci_hs92_v202601_elast_hs4_product_supply_for_comparison.csv`; rev ae462c2, 2026-12-29 12:19:39 EST.

The reproducibility rows are carried unchanged from the census of 2026-12-26 14:11:20 EST (rev 048147e) (patch 0164): they compare product medians of gamma and opt_tariff, which this rebuild does not change, and their input tables are no longer on disk.

## Distribution across products (p10 / p25 / p50 / p75 / p90)

- product median gamma: 0.390 / 0.505 / 0.687 / 0.965 / 1.258
- product median opt_tariff: 0.360 / 0.456 / 0.601 / 0.799 / 0.981
- product median sigma: 2.845 / 3.111 / 3.449 / 3.919 / 4.552
- importers with a solved sigma behind a product's sigma: 44 / 85 / 130 / 162 / 183
- weight of the product's own value against the common level: 0.892 / 0.941 / 0.961 / 0.968 / 0.972

## Reproducibility across products

Spearman correlation across products (95% bootstrap interval over products), and the level gap: how far a product's median moves between the two halves, |median_a / median_b - 1| at the median and the 90th percentile across products.

| split | products | median gamma: Spearman | gap p50 / p90 | median opt_tariff: Spearman | gap p50 / p90 |
|---|---|---|---|---|---|
| odd vs even years (within a period) | 25 | 1.00 [0.98, 1.00] | 0.5% / 1.5% | 0.95 [0.85, 0.98] | 4.2% / 14.2% |
| 1995-2009 vs 2010-2024 (across periods) | 25 | 0.60 [0.26, 0.78] | 27.1% / 98.1% | 0.50 [0.08, 0.77] | 16.8% / 62.5% |

**Reading (fixed in patch 0127): publish.** Publish if both odd/even correlations are at least 0.50; do not publish if both are below 0.30; otherwise partial.
