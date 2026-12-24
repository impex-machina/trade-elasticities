# Ship-config census (patch 0155)

Base `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` (current defaults) against ship `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` (configuration as it will ship), published rows.

| table | rows | cells | sigma q25/50/75 | gamma q25/50/75 | opt_tariff q25/50/75 | fallback cells | sigma_robust share | Tier-3 share |
|---|---|---|---|---|---|---|---|---|
| base | 153000 | 4887 | 2.560 / 2.678 / 2.824 | 0.533 / 0.690 / 0.989 | 0.505 / 0.700 / 1.036 | 356 | 0.000 | 0.255 |
| ship | 152867 | 4887 | 3.824 / 4.012 / 4.222 | 0.533 / 0.693 / 0.978 | 0.492 / 0.616 / 0.895 | 645 | 0.000 | 0.456 |

Cell by cell: 4887 common cells; sigma moved in 100.0% (median |d ln(sigma-1)| among moved 0.585; r 0.258); opt_tariff moved by > 1% in 96.6% of cells (median |d ln tau| 0.1930); gamma moved by > 1% in 70.3% of 152300 common rows (median |d ln gamma| 0.0261, p90 0.5209).

Product medians: 25 products: Spearman of the median gamma 0.993 and of the median opt_tariff 0.925; median ratio ship / base 0.987 and 0.921.

Median ridge weight of the directly estimated rows: base 0.948, ship 0.991; before the sigma update: base not kept, ship 0.975.

sigma_source (published rows):

| sigma_source | base | ship |
|---|---|---|
| fallback_no_estimate | 911 | 1487 |
| fallback_sigma_edge | 31 | 387 |
| fallback_sigma_pole | 56 | 1099 |
| updated_import_shrunk | 149622 | 129974 |
| updated_level | 2380 | 19920 |
