# Stage-2a rows handed to Stage 2b: all vs published (patch 0110)

Table: `baci_hs92_v202601_elast_regional_hs4_fixed_sigma.rds` (428,035 rows, sha256 b9ea2f7fdb18); generated 2026-12-26 14:16:28 EST at rev 048147e.

Flagged (trimmed) rows in the table: 3,604 (gamma_hi 1802, gamma_lo 1802).
Rows behind the priors (directly estimated, gamma > 0): all 360,316, published 356,712.

| input | units | moved | missing in one | abs d ln |
|---|---|---|---|---|
| good-level prior | 1240 goods | 666 | 0 | p50 3e-05 / p90 0.00931 / p99 0.149 / max 1.06 |
| regional gamma_V | 24664 region x good | 2501 | 11 | p50 0 / p90 0.000368 / p99 0.543 / max 6.07 |

Starting values (init_from_regional()) move with the same rows and are not censused; they affect only the optimizer's path.
