# Does the update invent product differences in sigma? (patch 0178)

10 worlds in which products differ in gamma and not in sigma; rev 2c95a14, 2026-12-24 12:50:01 EST. Definitions: the header of `validation/known_truth_sigma_by_product.R`.

**With products of annual changes, yes.** In the worlds with error of BACI's kind the products' median error differs by 0.29 to 0.34 in ln(sigma - 1) (standard deviation over products; sampling alone gives 0.10 to 0.12), and it goes with the product's gamma, r -0.92 to -0.85. **With annual x three-year products, no:** 0.10 to 0.12 with the published ridge weights and 0.11 to 0.13 with the weaker ridge, no more than sampling gives (0.15 to 0.17 and 0.14 to 0.16).

| seed | error | arm | products | solved cells a product | s.d. over products: solved | true | of the error | sampling error | r of the error with the product's ln gamma |
|---|---|---|---|---|---|---|---|---|---|
| 20261018 | BACI's kind | published | 36 | 45 | 0.28 | 0.07 | 0.29 | 0.10 | -0.85 |
| 20261018 | BACI's kind | flag | 36 | 40.5 | 0.09 | 0.07 | 0.10 | 0.15 | +0.10 |
| 20261018 | BACI's kind | ridge | 36 | 41 | 0.10 | 0.07 | 0.11 | 0.14 | +0.01 |
| 20261019 | BACI's kind | published | 36 | 44 | 0.34 | 0.07 | 0.34 | 0.11 | -0.89 |
| 20261019 | BACI's kind | flag | 36 | 40.5 | 0.14 | 0.07 | 0.12 | 0.15 | -0.54 |
| 20261019 | BACI's kind | ridge | 36 | 40 | 0.12 | 0.07 | 0.13 | 0.15 | -0.61 |
| 20261020 | BACI's kind | published | 36 | 43.5 | 0.28 | 0.06 | 0.30 | 0.12 | -0.92 |
| 20261020 | BACI's kind | flag | 36 | 36.5 | 0.15 | 0.07 | 0.11 | 0.17 | +0.18 |
| 20261020 | BACI's kind | ridge | 36 | 38.5 | 0.16 | 0.07 | 0.11 | 0.16 | +0.20 |
| 20261016 | normal, 0.1 x scale 3 | published | 12 | 15 | 0.34 | 0.08 | 0.33 | 0.18 | -0.56 |
| 20261016 | normal, 0.1 x scale 3 | flag | 12 | 13.5 | 0.32 | 0.10 | 0.26 | 0.26 | +0.15 |
| 20261016 | normal, 0.1 x scale 3 | ridge | 12 | 13 | 0.30 | 0.10 | 0.23 | 0.24 | +0.16 |
| 20261017 | normal, 0.1 x scale 3 | published | 12 | 15 | 0.26 | 0.10 | 0.30 | 0.19 | -0.69 |
| 20261017 | normal, 0.1 x scale 3 | flag | 12 | 13.5 | 0.18 | 0.09 | 0.17 | 0.22 | -0.15 |
| 20261017 | normal, 0.1 x scale 3 | ridge | 12 | 14 | 0.16 | 0.07 | 0.17 | 0.23 | -0.24 |
| 20261016 | normal, 0.2 x scale 3 | published | 12 | 15 | 0.47 | 0.08 | 0.51 | 0.21 | -0.86 |
| 20261016 | normal, 0.2 x scale 3 | flag | 12 | 12 | 0.24 | 0.10 | 0.33 | 0.33 | -0.15 |
| 20261016 | normal, 0.2 x scale 3 | ridge | 12 | 13 | 0.23 | 0.09 | 0.26 | 0.28 | -0.44 |
| 20261017 | normal, 0.2 x scale 3 | published | 12 | 15 | 0.40 | 0.09 | 0.48 | 0.18 | -0.71 |
| 20261017 | normal, 0.2 x scale 3 | flag | 12 | 12 | 0.27 | 0.12 | 0.17 | 0.30 | -0.18 |
| 20261017 | normal, 0.2 x scale 3 | ridge | 12 | 12 | 0.26 | 0.11 | 0.23 | 0.30 | -0.52 |
| 20261016 | none | published | 12 | 15 | 0.20 | 0.08 | 0.16 | 0.16 | +0.48 |
| 20261016 | none | flag | 12 | 14 | 0.27 | 0.09 | 0.27 | 0.19 | +0.66 |
| 20261016 | none | ridge | 12 | 14.5 | 0.19 | 0.10 | 0.13 | 0.17 | +0.61 |
| 20261017 | none | published | 12 | 14.5 | 0.13 | 0.10 | 0.13 | 0.14 | +0.41 |
| 20261017 | none | flag | 12 | 13.5 | 0.13 | 0.11 | 0.14 | 0.22 | -0.15 |
| 20261017 | none | ridge | 12 | 14 | 0.13 | 0.11 | 0.16 | 0.22 | -0.05 |
| 20261018 | none | published | 36 | 45 | 0.11 | 0.07 | 0.09 | 0.07 | +0.61 |
