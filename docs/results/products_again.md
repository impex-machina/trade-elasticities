# The published rows of some products, made again

Written by `scripts/check_products.R`; its header says how and why.

On 2026-12-31, 25 of the 1,240 products (seed 20260926) were estimated again from BACI's yearly files, on a PC with R 4.6.0 on Windows, and set beside the published files of release v0.17.0: **they come out as published**.

Stage 1 is made from BACI alone. Stage 2 starts from the published Stage-1 table; the few numbers that are taken over all products come from the published files.

| Table | Column | Values | Within 0.1% | Within 1% | 99 in 100 are closer than | Furthest |
|---|---|---:|---:|---:|---:|---:|
| Stage 1: importer × product | `sigma` | 4,029 | all | all | below 0.0001% | below 0.0001% |
|  | `gamma` | 3,699 | all | all | below 0.0001% | below 0.0001% |
| Stage 2a: region × region × product | `gamma` | 8,958 | all | all | below 0.0001% | below 0.0001% |
| main table | `substitution_elasticity` | 153,701 | 96.52% | all | 0.612% | 0.612% |
|  | `demand_elasticity` | 153,701 | 96.53% | all | 0.602% | 0.612% |
|  | `import_share` | 153,701 | all | all | below 0.0001% | below 0.0001% |
| supply file | `gamma` | 153,701 | all | all | below 0.0001% | 0.00616% |
|  | `gamma_se` | 82,153 | all but a few | all but a few | 0.000178% | missing in one |
|  | `opt_tariff` | 148,890 | 99.44% | all | 0.0387% | 0.32% |

Every table has the same rows as the published one.
What can still move a row of Stage 2: the bounds of the tails that are cut moved from pass to pass in the published run, and its files have only the last.

Products: 0803, 2201, 2202, 2812, 2817, 2901, 2905, 2917, 3201, 3307, 3404, 4302, 4504, 5209, 5303, 5404, 5702, 5705, 7321, 7325, 8432, 8433, 9018, 9109, 9111.

Rule, set with the script: "as published" means the same rows and at least 99% of each column within 1%. Code: `ffbfbc1`.
