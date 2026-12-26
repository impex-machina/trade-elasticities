# The order of products by sigma, old and new, against two outside orders (patch 0182)

Products' sigma of v0.15.0 (`old`) and v0.16.0 (`new`) from `release_preview_v0160.csv`; rev ea4e7ac, 2026-12-26 16:19:00 EST. Definitions and the rule: the header of `analysis/sigma_order_census.R`.

**MIXED.** The two outside orders do not give one answer.

Rank correlations over products, 95% intervals with the products resampled:

| outside order | products | old | new | new less old | error share | old, given the error share | new, given it | new less old, given it |
|---|---|---|---|---|---|---|---|---|
| CEPII's elasticity, absolute value | 1,190 | 0.25 [0.20, 0.31] | 0.08 [0.02, 0.14] | -0.17 [-0.21, -0.12] | -0.19 [-0.25, -0.13] | 0.33 [0.27, 0.38] | 0.23 [0.17, 0.29] | -0.10 [-0.15, -0.05] |
| Rauch: share exchange-traded or reference-priced | 1,171 | 0.37 [0.32, 0.41] | 0.28 [0.22, 0.33] | -0.09 [-0.13, -0.05] | -0.10 [-0.16, -0.04] | 0.41 [0.37, 0.46] | 0.40 [0.35, 0.45] | -0.02 [-0.06, +0.03] |

Error share of the annual unit-value variance: 0.57, 0.67 and 0.73 at the 10th, 50th and 90th percentile of the products. Its rank correlation with v0.15.0's sigma is +0.29 and with v0.16.0's +0.53; the two sigmas' own is 0.68. The products' ln(sigma - 1) has an s.d. of 0.04 in v0.15.0 and of 0.26 in v0.16.0.

By Rauch's classes, median over products:

| class | products | error share | sigma, v0.15.0 | sigma, v0.16.0 | CEPII |
|---|---|---|---|---|---|
| exchange-traded | 94 | 0.68 | 2.69 | 4.11 | 9.7 |
| reference price | 364 | 0.65 | 2.68 | 3.68 | 9.7 |
| mixed | 28 | 0.63 | 2.68 | 3.54 | 7.4 |
| differentiated | 685 | 0.67 | 2.68 | 3.35 | 5.6 |

The two outside orders go with each other at 0.35.

Described: do the products' differences, taken at face value, bring sigma closer to CEPII's elasticities than one number for all does (share of the variance of ln|e| explained; below zero: further away)? v0.16.0 -0.02 [-0.05, +0.01], v0.15.0 +0.01 [+0.01, +0.02]. Slope of ln|e| on ln sigma, 1 if the differences have the right size: 0.37 [0.14, 0.58] and 5.75 [4.21, 7.40].
