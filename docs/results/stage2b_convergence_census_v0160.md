# Stage-2b optimizer convergence census (v0160)

Table `data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` (sha256 a0b87bdd502d5e8f...; rev 048147e, 2026-12-26 14:14:58 EST). Published rows only.

- Directly estimated rows (tier 0-2, fitted): 3,584,046 of 6,855,804 published rows.
- **Optimizer non-convergence**: 75 rows (0.00% of directly estimated rows) in 23 of 187,097 fitted cells -- the cells whose published point is not a converged optimum: L-BFGS-B stopped without converging (code 52, typically a failed line search, or 1, the iteration cap) and the Nelder-Mead restart did no better or was published without converging.
- Codes among directly estimated rows: 0 = 3,583,971, 1 =        26, 52 =        49 (0 converged; 1 iteration cap; 10 Nelder-Mead degeneracy; 51 L-BFGS-B warning; 52 L-BFGS-B error, typically a failed line search).
- Counting the rows the tail trim flagged too: 23 cells with a non-converged directly estimated row (0 whose non-converged rows were all flagged).
- `gamma_se_status == "non_converged"` on directly estimated rows: 75 (equal to the code count).
- Imputed reference rows (tier 0, convergence -1: the reference of a cell whose other exporters are all Tier 3): 44,936, 1.24% of tier < 3 rows -- the figure the release gates reported as optimizer non-convergence through patch 0115.
- Tier 3: 3,226,822 rows (47.07% of published rows).

| tier | rows | directly estimated | optimizer non-converged | imputed (-1) |
|---|---|---|---|---|
| 0 |   225,092 |   180,156 | 18 | 44,936 |
| 1 | 3,398,911 | 3,398,911 | 57 |      0 |
| 2 |     4,979 |     4,979 |  0 |      0 |

