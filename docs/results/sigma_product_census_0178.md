# Does sigma differ by product? (patch 0178)

Profiles of `..\te_p0178\early` and `..\te_p0178\late`; 2,673 and 3,124 cells with a solved sigma, medians 3.630 and 3.847; rev dd48b75, 2026-12-24 22:05:05 EST. Definitions and the rule: the header of `analysis/sigma_product_census.R`.

**Reading: BY PRODUCT.** Product medians of ln(sigma - 1) correlate between the two periods at 0.93 [0.81, 0.97] (Spearman, 25 products with at least 10 cells in each period); with different importers in the two periods at 0.81.

| predictor of ln(sigma - 1) in the other period | mean absolute error, product medians | median absolute error, single cells | of them, solved in both periods |
|---|---|---|---|
| one number | 0.229 | 0.527 | 0.498 |
| the product's (weight 0.90) | 0.095 | 0.510 | 0.484 |
| the product's and the cell's own (weight of its own 0.07) | -- | -- | 0.481 |

Gain of the product over one number, products resampled: 0.1338 [0.0773, 0.1986] for product medians, 0.0172 [0.0005, 0.0384] for single cells. Of the cell over its product: 0.0031 [-0.0048, 0.0108].

The products' sigma, mean of the two periods, at the 10th, 50th and 90th percentile: 2.78, 3.64 and 4.62 (unshrunk). Importers, deviations from the product median: Spearman -0.07 over 126 importers (described).

K, for `--stage2-sigma-target product` (patch 0179): 10.5 for one of these windows, **5.3 for the full period**. A product with n solved cells then takes n / (n + K) of its own sigma and the rest from the level: 0.90 with 50 cells, 0.97 with 150.

What moves a product's estimate alike in both periods reproduces as well. In worlds whose products do not differ in sigma the update finds next to no difference under these moments, and a large one with products of annual changes (`docs/results/known_truth_sigma_by_product.md`).
