# Where Stage 1 departs from Grant and Soderbery's Stata code

Stage 1 of this pipeline is a port to R of the replication package of Grant and
Soderbery (2024), `GS_Data.do`, `GS_Estimation.do` and `mata_LIMLhybrid_hetero.do`
([doi:10.17632/3ffp863bs8.1](https://doi.org/10.17632/3ffp863bs8.1), which its authors
publish under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). This note lists
every change on purpose, with the file and line in the package as distributed, so that
nobody expects the same numbers from both where they differ. What is not listed here is
meant to do what the package does (section C).

Labels such as B7 or F8 are those of the code's comments. "Basis" says how a change was
checked; it is our reading of the code, and corrections are welcome. Records and comparisons named here
that are not in the repository are in the tag `v0.17.0`.

## A. Where the port computes something else

| # | Stata source | There | Here | Basis |
|---|---|---|---|---|
| A1 | `GS_Estimation.do:78` (Step 2) and `:186` (HLIML) | Delta-method matrix is the elementwise-absolute **transpose** of the correct $\partial(\sigma,\rho)/\partial(\eta_1,\eta_2)$ Jacobian with dropped cross-term signs; the two steps also disagree with each other on where the transpose sits (`d*V*d` at `:80` vs `d'*V*d` at `:188` — neither is $JVJ'$) | Correct closed-form Jacobian, standard $JVJ'$ sandwich (B4, v0.3.0) | Re-derived analytically; verified against numerical differentiation |
| A2 | `GS_Estimation.do:80,188` (`/(n-l)`) and `:175` (`(1/n)`) | SE quadratic forms divided by $n-l$ (Step 2 and HLIML) and `v_bar` additionally scaled by $1/n$ (HLIML) | Both divisions dropped | `e(V)` and $H^{-1}\Sigma H^{-1}$ are already properly scaled; synthetic bootstrap shows corrected SEs match bootstrap SDs while the Stata-scaled versions are too small by about $\sqrt{n(n-l)}$ (~500× at HLIML cell sizes) |
| A3 | `GS_Estimation.do:65` | `omega_w = rho_w/(sigma - 1 - sigma*rho_w)` uses the **Step-1** `sigma` variable (already capped at 10 by `:37`) instead of `sigma_w` | `invert_structural()` computes $\omega$ from the same step's $\sigma$ | Internal consistency of the Feenstra inversion |
| A4 | `GS_Estimation.do:178` | `F = l*(e'P_diff e)/(e' * e:^2)` — denominator is $\sum_i e_i^3$ (odd-power, sign-sensitive) | `fstat_het` uses $\sum_i e_i^4$ | Dimensional consistency with the fourth-moment denominator of the companion J statistic (`:180`) |
| A5 | `mata_LIMLhybrid_hetero.do:17-18` | The `exp(log(d-1))` "constraint" mutates a local copy of `d` *after* the thetas are computed and never feeds back into `Q`; the Mata HLIML optimizer is therefore effectively **unconstrained** during optimization | **v0.5.x** (`--stage1-hliml bfgs`): `hliml_core()` returns a large finite penalty when $\sigma \le 1$ or $\omega \le 0$, so BFGS respects the admissible region but cannot reach boundary optima and can stall on the flat $\omega$ ridge. **v0.6.0 default** (`closed`): the HLIML point is the HLIM eigenvector closed form (`hliml_closed_form()`, the unconstrained optimum -- i.e. what the Mata NR converges to when it converges), then feasibility-checked exactly as Stata's `:200-214` block does; if inadmissible, the Step-2 cascade; if that also fails, the constrained boundary optimum (`hliml_boundary_search()`, Soderbery 2015's hybrid behaviour) flagged `final_source == "hliml_boundary"`, adjust 6/7/8, no SE. Census 2026-08-19 (`docs/results/hliml_closed_form_census.md`): 42% of v0.5.x BFGS non-convergences had an admissible closed-form point; where both paths are admissible, median $\lvert\Delta\sigma\rvert$ = 0.0001 and $Q_{cf} \le Q_{bfgs}$ in 99.99% of cells | Code reading; the Stata feasibility-adjust block (`:200-214`) only catches missing/negative results after the fact; census on the full universe |
| A6 | `GS_Estimation.do:211-213` | HLIML-at-cap ($\sigma = 10$) falls back to `sigma_w`, which is **never capped** — Stata's final $\sigma$ can exceed 10 through the fallback | Fallback is capped at 10 with explicit `sigma_capped`/`omega_capped` flags (B9/A1 semantics, v0.3.0) | Downstream consumers need a bounded, flag-annotated schema |
| A7 | `GS_Estimation.do:31-33` | `global rho` is captured **between** the ceiling clamp and the floor clamp, so the $\sigma$ built at `:34` can use an un-floored $\rho$ | Both clamps applied before $\sigma$ is computed | Internal consistency |
| A8 | `GS_Estimation.do:39` (`replace omega = 0.0001 if omega < 0`) and the `adjust == 3` rule | A negative algebraic $\omega$ ($\rho > (\sigma-1)/\sigma$, denominator of $\omega = \rho/(\sigma-1-\sigma\rho)$ negative) is clamped to the **floor** 1e-4 and read as perfectly elastic supply. Geometrically it is the continuation of the admissible interval *past* $\omega = +\infty$ ($\rho$ rises monotonically to $(\sigma-1)/\sigma$ as $\omega \to \infty$), so the floor is the opposite end of the axis. The port reproduced this through v0.6.1 (36,914 interior-HLIML cells, 13.2% of the universe, plus 13,482 Step-2 cells; `docs/results/cf_inversion_census.md`). | From v0.7.0 `invert_structural(negative_omega = "reject")` returns $\omega$ = NA with status `constraint_violated` at every inversion; the closed form is inadmissible, Step 2 carries no $\omega$, and the cell takes the constrained boundary optimum, which lands at the $\omega$ **cap** in 82% of re-routed cells (`--stage1-negative-omega floor` reproduces v0.6.1). | Geometry (the $\theta_1>0,\ \theta_2>1-\theta_1$ region is the $\omega\to\infty$ continuation; $\theta_1\le 0$ is the $\omega\to 0$ one); production Q4 (of 1,558 such cells that reached the boundary search in v0.6.1, 1,333 resolved to the cap edge, 101 to the floor); v0.7.0-rc A/B (`docs/methodology/v061_v070rc_comparison.md`): 138,542 unchanged-route cells identical to zero. |

## B. Other statistics and conventions

| # | Topic | Stata / G&S published protocol | Port | Notes |
|---|---|---|---|---|
| B1 | Weak-IV statistic | `ivreg2 ... robust`: `e(widstat)` = robust Kleibergen–Paap rk Wald F (`GS_Estimation.do:58`); `e(cdf)` also captured | Homoskedastic Cragg–Donald **minimum eigenvalue** (B7, v0.3.0), stored as `fstat_kp` for schema stability | SY critical values are tabulated for CD; the robust KP has no exact SY theory. Comparisons of F distributions to G&S Table 3 are approximate |
| B2 | Overidentification statistic | Step-2 `e(j)` under `robust` is the **Hansen J** (`:59`); the *published screening* uses the HLIML-residual Hausman–Newey J (`jstat`, `:225-227`) | `jstat` = homoskedastic **Sargan** in the Step-2 weighted metric (B8); `jstat_h` = the same HN J as Stata | v0.4.1 adds `sargan_pass_gs` reproducing G&S's published screen from `jstat_h` |
| B3 | Screening dof / CV rows | `error_construct.do`: J screened at $\chi^2(\text{suppliers}-3)$ with suppliers = total exporters incl. reference, CDF < 0.8; SY CVs merged from `StockYogo2005_2EndogRegFullerCritVals.dta` at total supplier count; `Step_5` (Monte Carlo) uses suppliers − 2 | Headline screens use the **effective** excluded count $J_{nr}-1$ (dummies span the constant once reference rows are dropped; G3, v0.4.1); `gs25`/`sargan_pass_gs` reproduce the G&S row/dof conventions for comparability | ivreg2 itself drops one collinear dummy, so the effective count is also what Stata's *estimation* used; G&S's *post-hoc screening* conventions differ from both and from each other |
| B4 | Table of critical values | `StockYogo2005_2EndogRegFullerCritVals.dta` | The same values | In spite of the file's name they are Stock and Yogo's critical values for **LIML**: maximal size of a 5% Wald test, two endogenous regressors (Table 5.4 of the published chapter, Table 4 of NBER technical working paper 284; checked value by value, patch 0210). For Fuller's estimator Stock and Yogo tabulate bias, not size, and for HLIML nothing. The second round is Fuller(1), which is close to LIML, so the screen is an approximation there |
| B5 | HLIML optimizer | Mata Newton–Raphson, `nr`, effectively unconstrained (A5) | v0.5.x: BFGS on the penalized objective; v0.6.0: closed-form eigenvector (no optimizer) + boundary search for inadmissible cells | Interior optima agree (census: 95% within 1%); boundary behaviour is now an explicit, flagged extension (A5) |
| B6 | ω start floor | `:39` floors only **negative** ω at 0.001 | Floors ω < 0.001 as well | Immaterial for starts |
| B7 | Reference selection | `GS_Data.do:45-73`: longest panel ∧ `cusval ≥ max`, fallback `≥ p90`, fallback longest-only; remaining ties broken by `gsort -ref` (largest group id) | Longest panel, ties by cumulative trade value | Deterministic and value-based; differs from GS only in tie-break cascade |
| B8 | Unit-value aggregation | `GS_Data.do:11`: `collapse (mean) uv` — mean of unit values across sub-rows | $\ln(\text{value}/\text{quantity})$ on BACI aggregates | Data-source difference (BACI is already reconciled); ratio-of-sums vs mean-of-ratios |

## C. The same in both (checked against the .do files at these places)

Minimum-data gates (`_N < 5 | products < 3`, `GS_Estimation.do:3`); all-zero
row drop (`GS_Data.do:98`) — reference-exporter rows are excluded in both
implementations; Fuller(1) LIML in Steps 1–2 (`:18`, `:51`); per-exporter
residual-variance weighting and the $1/\hat{s}$ HLIML rescale (`:45-49`,
`:94-96`); the LIML2 jackknife objective $A'(P-\mathrm{diag}P)A/A'A$
(`mata:22`); the HNCS sandwich structure (`:156-174`); the HN J formula
(`:180`); starting-value caps ($\sigma$ at 10, $\omega$ in [0.001, 10],
`:37-41`); the feasibility-adjust cascade semantics (`:200-214`, extended by
B9 flags); $\rho = \omega(\sigma-1)/(1+\sigma\omega)$ (`:142`).

## D. Mistakes of the port, since corrected

| # | Place | What it did | Correction | Basis |
|---|---|---|---|---|
| E1 | `R/liml_estimator.R` `fuller_liml_core()` (Step 2 `e(V)` counterpart of `GS_Estimation.do:51`, `ivreg2 ... fuller(1) robust`) | The "robust" sandwich used the **OLS** meat $X'\mathrm{diag}(u^2)X$ for a k-class estimator; the k-class estimating equations $X_k'(y-X\eta)=0$ imply the meat $X_k'\mathrm{diag}(u^2)X_k$, $X_k = ((1-\kappa)I+\kappa P_Z)X$. Overstates the Step-2 structural SEs (~12× on the Pillar-2 DGP; legacy coverage 100% vs 94% k-class). | `vce = "kclass"` (patch 0061; `--stage1-step2-vce kclass`, stamp `step2_vce_method`), **the default from v0.7.3 (patch 0064)**; `legacy` reproduces every table through v0.7.2 bit-for-bit. Real-data footprint (v0.7.3 rc): Step-2 σ-SE ratio k-class/legacy median 0.195, Step-2 relative SE 1.18 → 0.239. See `stage1_liml.md`, "Step-2 standard errors". | Derivation from the estimating equations; Monte Carlo (`tests/testthat/test-step2-kclass-vce.R`); route-tagged Pillar-2 coverage; consistent with the 2026-07-10 real-data bootstrap on Step-2 strata. Not checked: whether the k-class form gives ivreg2's `e(V)` on one of the package's own markets. |

## E. Not ported

- `error_construct.do` has `gen double omega_FR = omega2/1+omega2`. By the order of
  operations that is 2ω₂ and not ω₂ / (1 + ω₂). The file prepares a comparison with
  Feenstra and Romalis, which this pipeline does not make.
