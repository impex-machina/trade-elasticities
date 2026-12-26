# Products' sigma against CEPII's tariff-based elasticities (patch 0181)

Products' sigma from `baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds`; CEPII's elasticities from `final_tariff_HS4.dta` (HS4); rev 4b126e0, 2026-12-26 15:02:08 EST. The rule: the header of `analysis/sigma_cepii_check.R`.

**SUBSTITUTION.** Over 1,190 products the Spearman correlation is 0.08 [0.03, 0.14].

| products' sigma | products | Spearman with CEPII, 95% interval |
|---|---|---|
| new | 1190 | 0.08 [0.03, 0.14] |
| new, products with CEPII's own estimate throughout | 827 | 0.13 [0.06, 0.20] |
| published table, product medians | 1190 | 0.25 [0.20, 0.31] |
