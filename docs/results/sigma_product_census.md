# Does sigma differ by product? (patch 0178)

Profiles of `..\te_p0177\early` and `..\te_p0177\late`; 2,649 and 3,090 cells with a solved sigma, medians 3.721 and 3.973; rev 2c95a14, 2026-12-24 14:25:11 EST. Definitions and the rule: the header of `analysis/sigma_product_census.R`.

**Reading: BY PRODUCT.** Product medians of ln(sigma - 1) correlate between the two periods at 0.89 [0.74, 0.95] (Spearman, 25 products with at least 10 cells in each period); with different importers in the two periods at 0.79.

| predictor of ln(sigma - 1) in the other period | mean absolute error, product medians | median absolute error, single cells | of them, solved in both periods |
|---|---|---|---|
| one number | 0.235 | 0.539 | 0.503 |
| the product's (weight 0.85) | 0.123 | 0.525 | 0.490 |
| the product's and the cell's own (weight of its own 0.08) | -- | -- | 0.496 |

Gain of the product over one number, products resampled: 0.1114 [0.0537, 0.1786] for product medians, 0.0135 [-0.0029, 0.0327] for single cells. Of the cell over its product: -0.0065 [-0.0132, 0.0021].

The products' sigma, mean of the two periods, at the 10th, 50th and 90th percentile: 2.83, 3.73 and 4.82 (unshrunk). Importers, deviations from the product median: Spearman -0.10 over 125 importers (described).

What moves a product's estimate alike in both periods reproduces as well. In worlds whose products do not differ in sigma the update finds next to no difference under these moments, and a large one with products of annual changes (`docs/results/known_truth_sigma_by_product.md`).
