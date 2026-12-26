# Product-level table: independent periods (patch 0130)

Windows `..\te_p0181\early` (1995-2009) and `..\te_p0181\late` (2010-2024): each period's own Stage 1 (patch 0119), Stage 2a and Stage 2b; rev 048147e, 2026-12-26 14:11:33 EST.

Checks: the two windows' Stage-1 tables differ: TRUE; each window's Stage-2b goods are among its Stage-1 goods: TRUE / TRUE; same goods in both windows: TRUE.

| product median | products | Spearman [95% interval over products] | level gap p50 / p90 |
|---|---|---|---|
| gamma_median | 25 | 0.60 [0.26, 0.78] | 27.1% / 98.1% |
| opt_tariff_median | 25 | 0.50 [0.08, 0.77] | 16.8% / 62.5% |

## Did the earlier halves share their inputs?

| run A | run B | Stage-1 table | Stage-2a table |
|---|---|---|---|
| `..\te_p0181\odd` | `..\te_p0181\even` | shared | shared |
| `..\te_p0181\early` | `..\te_p0181\late` | own | own |

**Reading (fixed in patch 0130): reproduces.** Reproduces if both correlations are at least 0.50; does not reproduce if both are below 0.30; otherwise partial. The windows differ in time as well as in data, so drift lowers the correlation too.
