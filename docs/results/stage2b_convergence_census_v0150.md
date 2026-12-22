# Stage-2b optimizer convergence census (v0150)

Table `data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds` (sha256 b491705b35473d08...; rev 1f9881e, 2026-12-22 16:15:53 EST). Published rows only.

- Directly estimated rows (tier 0-2, fitted): 5,011,870 of 6,841,382 published rows.
- **Optimizer non-convergence**: 8,791 rows (0.18% of directly estimated rows) in 659 of 211,115 fitted cells -- the cells whose published point is not a converged optimum: L-BFGS-B stopped without converging (code 52, typically a failed line search, or 1, the iteration cap) and the Nelder-Mead restart did no better or was published without converging.
- Codes among directly estimated rows: 0 = 5,003,079, 1 =       841, 52 =     7,950 (0 converged; 1 iteration cap; 10 Nelder-Mead degeneracy; 51 L-BFGS-B warning; 52 L-BFGS-B error, typically a failed line search).
- Counting the rows the tail trim flagged too: 662 cells with a non-converged directly estimated row (3 whose non-converged rows were all flagged).
- `gamma_se_status == "non_converged"` on directly estimated rows: 8,791 (equal to the code count).
- Imputed reference rows (tier 0, convergence -1: the reference of a cell whose other exporters are all Tier 3): 20,933, 0.42% of tier < 3 rows -- the figure the release gates reported as optimizer non-convergence through patch 0115.
- Tier 3: 1,808,579 rows (26.44% of published rows).

| tier | rows | directly estimated | optimizer non-converged | imputed (-1) |
|---|---|---|---|---|
| 0 |   220,116 |   199,183 |   583 | 20,933 |
| 1 | 4,797,807 | 4,797,807 | 8,140 |      0 |
| 2 |    14,880 |    14,880 |    68 |      0 |

