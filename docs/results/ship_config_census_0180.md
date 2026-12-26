# Ship-config census (patch 0155)

Base `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` (current defaults) against ship `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` (configuration as it will ship), published rows.

| table | rows | cells | sigma q25/50/75 | gamma q25/50/75 | opt_tariff q25/50/75 | fallback cells | sigma_robust share | Tier-3 share |
|---|---|---|---|---|---|---|---|---|
| base | 152867 | 4887 | 3.624 / 3.624 / 3.624 | 0.513 / 0.614 / 0.975 | 0.398 / 0.566 / 0.834 | 0 | 0.000 | 0.456 |
| ship | 152867 | 4887 | 3.622 / 3.622 / 3.622 | 0.513 / 0.614 / 0.975 | 0.398 / 0.567 / 0.833 | 0 | 0.000 | 0.456 |

Cell by cell: 4887 common cells; sigma moved in 100.0% (median |d ln(sigma-1)| among moved 0.001; r NA); opt_tariff moved by > 1% in 1.1% of cells (median |d ln tau| 0.0002); gamma moved by > 1% in 1.3% of 152861 common rows (median |d ln gamma| 0.0000, p90 0.0006).

Product medians: 25 products: Spearman of the median gamma 0.999 and of the median opt_tariff 0.999; median ratio ship / base 1.000 and 1.000.

Median ridge weight of the directly estimated rows: base 0.945, ship 0.945; before the sigma update: base 0.890, ship 0.888.

sigma_source (published rows):

| sigma_source | base | ship |
|---|---|---|
| updated_level | 152867 | 152867 |
