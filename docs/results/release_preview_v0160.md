# The two ways to release, product by product (patch 0179)

Published `stage2b`; (a) the new moments in all of Stage 2, `..\te_release\v0.16.0rc1`; (b) the published gammas beside the new sigma, `..\te_release\v0.16.0rc1\way_b.rds`. 1,240 products; rev 048147e, 2026-12-26 14:05:31 EST. Definitions: the header of `analysis/release_preview.R`.

| | sigma, median product (10th to 90th percentile) | gamma, new / published | rank with published | opt_tariff, new / published | rank with published | imputed rows | of total trade |
|---|---|---|---|---|---|---|---|
| published | 2.68 (2.60 to 2.75) | | | | | 26.4% | 0.2% |
| (a) | 3.45 (2.85 to 4.55) | 0.95 | 0.97 | 0.82 | 0.96 | 47.1% | 0.9% |
| (b) | 3.45 (2.85 to 4.55) | 1.00 | 1.00 | 0.99 | 1.00 | 26.4% | 0.2% |

| HS4 | | cells | sigma: published | (a) | (b) | gamma: published, (b) | (a) | opt_tariff: published | (a) | (b) |
|---|---|---|---|---|---|---|---|---|---|---|
| 2709 | crude oil | 155 | 2.78 | 7.42 | 7.42 | 0.47 | 0.45 | 0.45 | 0.41 | 0.45 |
| 8703 | cars | 232 | 2.98 | 6.11 | 6.11 | 2.19 | 2.11 | 1.99 | 1.51 | 1.95 |
| 2710 | refined petroleum | 232 | 2.88 | 4.98 | 4.98 | 0.44 | 0.42 | 0.45 | 0.34 | 0.44 |
| 8542 | integrated circuits | 226 | 2.62 | 2.85 | 2.85 | 1.59 | 1.50 | 1.38 | 0.85 | 1.35 |
| 8471 | computers | 232 | 2.63 | 3.63 | 3.63 | 1.31 | 1.29 | 1.59 | 1.19 | 1.57 |
| 8708 | vehicle parts | 232 | 2.61 | 3.66 | 3.66 | 0.73 | 0.73 | 0.83 | 0.74 | 0.82 |
| 2711 | petroleum gases | 222 | 2.74 | 4.17 | 4.17 | 0.51 | 0.50 | 0.49 | 0.41 | 0.48 |
| 3004 | medicaments | 230 | 2.55 | 2.67 | 2.67 | 1.24 | 1.22 | 1.63 | 1.27 | 1.62 |
| 7108 | gold | 144 | 2.68 | 4.74 | 4.74 | 0.43 | 0.41 | 0.39 | 0.34 | 0.38 |
| 8525 | transmitters and cameras | 232 | 2.71 | 3.90 | 3.90 | 1.92 | 1.74 | 1.32 | 0.74 | 1.25 |
| 8473 | office-machine parts | 232 | 2.58 | 2.96 | 2.96 | 1.32 | 1.28 | 1.61 | 1.10 | 1.60 |
| 8802 | aircraft | 173 | 2.69 | 3.57 | 3.57 | 1.25 | 1.07 | 0.92 | 0.64 | 0.91 |
| 8704 | trucks | 231 | 2.86 | 5.59 | 5.59 | 1.11 | 1.06 | 1.08 | 0.86 | 1.06 |
| 2701 | coal | 179 | 2.76 | 4.04 | 4.04 | 0.43 | 0.42 | 0.43 | 0.36 | 0.43 |
| 8411 | jet engines and gas turbines | 204 | 2.68 | 3.06 | 3.06 | 1.21 | 1.05 | 1.01 | 0.66 | 0.99 |
| 8544 | insulated cable | 232 | 2.68 | 3.51 | 3.51 | 0.92 | 0.90 | 0.96 | 0.80 | 0.95 |
| 3002 | vaccines and blood products | 224 | 2.58 | 3.41 | 3.41 | 1.03 | 0.96 | 1.32 | 0.83 | 1.29 |
| 8479 | other machines | 232 | 2.58 | 3.57 | 3.57 | 0.85 | 0.80 | 1.15 | 0.73 | 1.13 |
| 2601 | iron ore | 111 | 2.79 | 3.46 | 3.46 | 0.47 | 0.46 | 0.47 | 0.42 | 0.47 |
| 9018 | medical instruments | 232 | 2.49 | 2.88 | 2.88 | 1.21 | 1.19 | 1.56 | 1.19 | 1.55 |
| 8517 | telephone equipment | 231 | 2.66 | 3.48 | 3.48 | 1.34 | 1.26 | 1.35 | 0.84 | 1.29 |
| 8504 | transformers and converters | 232 | 2.63 | 3.18 | 3.18 | 1.15 | 1.12 | 1.12 | 0.81 | 1.10 |
| 8536 | switches and connectors | 231 | 2.56 | 3.01 | 3.01 | 1.21 | 1.20 | 1.40 | 1.18 | 1.39 |
| 8541 | semiconductor devices | 221 | 2.65 | 2.84 | 2.84 | 1.29 | 1.17 | 1.05 | 0.65 | 1.04 |
| 8481 | taps and valves | 233 | 2.61 | 3.48 | 3.48 | 1.15 | 1.14 | 1.26 | 1.08 | 1.25 |

The 25 products with the most trade in the published table, largest first; all of them are in `release_preview_v0160.csv`. Medians over published rows: sigma and opt_tariff over cells, gamma over directly estimated rows.
