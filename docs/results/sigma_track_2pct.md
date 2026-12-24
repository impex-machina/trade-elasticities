# Sigma on its own track: what changes in the table (patch 0177)

Gammas: `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds`. Sigma: `baci_hs92_v202601_elast_country_hs4_sigma_update_pass1.csv`. Level 4.012, shrinkage weight 0.255 (the sigma run's own). 4,887 cells, 25 products, 153,000 published rows.

| | input table | output table |
|---|---|---|
| sigma, quartiles over cells | 2.560 / 2.678 / 2.824 | 3.824 / 4.012 / 4.222 |
| opt_tariff, quartiles over cells | 0.505 / 0.700 / 1.036 | 0.494 / 0.682 / 1.014 |
| opt_tariff, median over products of the product median | 0.695 | 0.680 |

ln(sigma - 1) moves by +0.585 at the median cell; a product's median opt_tariff by -1.6% at the median product, and products rank as before (Spearman 0.998). The gammas do not change.

| sigma_source | cells | rows |
|---|---|---|
| `updated_import_shrunk` | 3,321 | 130,105 |
| `updated_level` | 1,210 | 21,897 |
| `fallback_no_estimate` | 335 | 911 |
| `fallback_sigma_pole` | 13 | 56 |
| `fallback_sigma_edge` | 8 | 31 |
