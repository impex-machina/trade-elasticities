# Does sigma differ by product? (patch 0178)

Profiles of `..\te_p0172\early` and `..\te_p0172\late`; 3,686 and 4,046 cells with a solved sigma, medians 2.785 and 2.856; rev 2c95a14, 2026-12-24 14:25:48 EST. Definitions and the rule: the header of `analysis/sigma_product_census.R`.

**Reading: BY PRODUCT.** Product medians of ln(sigma - 1) correlate between the two periods at 0.77 [0.49, 0.93] (Spearman, 25 products with at least 10 cells in each period); with different importers in the two periods at 0.70.

| predictor of ln(sigma - 1) in the other period | mean absolute error, product medians | median absolute error, single cells | of them, solved in both periods |
|---|---|---|---|
| one number | 0.160 | 0.390 | 0.372 |
| the product's (weight 0.83) | 0.099 | 0.376 | 0.358 |
| the product's and the cell's own (weight of its own 0.08) | -- | -- | 0.359 |

Gain of the product over one number, products resampled: 0.0613 [0.0192, 0.1084] for product medians, 0.0140 [-0.0055, 0.0414] for single cells. Of the cell over its product: -0.0004 [-0.0036, 0.0043].

The products' sigma, mean of the two periods, at the 10th, 50th and 90th percentile: 2.44, 2.83 and 3.22 (unshrunk). Importers, deviations from the product median: Spearman 0.10 over 171 importers (described).

What moves a product's estimate alike in both periods reproduces as well. In worlds whose products do not differ in sigma the update finds next to no difference under these moments, and a large one with products of annual changes (`docs/results/known_truth_sigma_by_product.md`).
