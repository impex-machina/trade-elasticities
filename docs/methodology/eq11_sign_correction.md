# Two signs in Eq. (11) of Soderbery (2018)

## What differs

Soderbery (2018, JIE 114) obtains Eq. (11), the moment equation of the export side, by
multiplying the errors of his Eqs. (8) and (9). Written out, that product gives the error term
$u = q\varepsilon/(\sigma-1)$ and seven of the nine coefficients as they are in the article. For
the terms in $\Delta\ln s^J_{Vjgt} \Delta\ln p^J_{Vjgt}$ (x5) and
$\Delta\ln s^J_{ijgt} \Delta\ln p^J_{Vjgt}$ (x6) it gives the opposite sign. The online
appendix, A.6, has the same signs as the article. (The article writes $\omega$ for what is $\gamma$
here.)

So the code differs from the printed equation on purpose, and this note says why. From v0.4.1 the
pipeline uses the signs that the product gives. `paper_exact_eq11 = TRUE` (threaded through
`cfg$paper_exact_eq11` and available on every objective/Jacobian entry point) gives the printed ones,
as up to v0.4.0, for comparison runs.

## Derivation

The article's export-side curves, with $g_x \equiv \gamma_x/(1+\gamma_x)$
and $\Delta^v z \equiv \Delta z_i - \Delta z_V$ (focal destination $i$ minus
reference destination $V$):

**Supply (Eq. 8):**
$\Delta^v \ln p = g_I \Delta\ln s_i - g_V \Delta\ln s_V + q$

**Demand (Eq. 9):**
$\Delta^v \ln s = (1-\sigma) \Delta\ln p_i - (1-\sigma_V) \Delta\ln p_V + \varepsilon$

So the residuals are
$q = \Delta p_i - \Delta p_V - g_I \Delta s_i + g_V \Delta s_V$ and
$\varepsilon = \Delta s_i - \Delta s_V + (\sigma-1)\Delta p_i - (\sigma_V-1)\Delta p_V$
(dropping "ln" for brevity). Expanding $q\varepsilon$, collecting the nine
monomials, pulling $(\sigma-1) Y$ with $Y=(\Delta p_i - \Delta p_V)^2$ out of
the price terms, and imposing $E[q\varepsilon]=0$ gives
$Y = \sum_m c_m x_m + q\varepsilon/(\sigma-1)$ with:

| term | regressor | derived $c_m$ | printed (2018) | match |
|---|---|---|---|---|
| x1 | $\Delta s_i^2$ | $\gamma_I/[(1+\gamma_I)(\sigma-1)]$ | same | ✓ |
| x2 | $\Delta s_i \Delta p_i$ | $[\gamma_I(\sigma-2)-1]/[(1+\gamma_I)(\sigma-1)]$ | same | ✓ |
| x3 | $\Delta s_V^2$ | $\gamma_V/[(1+\gamma_V)(\sigma-1)]$ | same | ✓ |
| x4 | $\Delta s_V \Delta p_i$ | $[1-\gamma_V(\sigma-2)]/[(1+\gamma_V)(\sigma-1)]$ | same | ✓ |
| **x5** | $\Delta s_V \Delta p_V$ | $[\gamma_V(\sigma_V-2)-1]/[(1+\gamma_V)(\sigma-1)]$ | $[1-\gamma_V(\sigma_V-2)]/[\cdot]$ | **sign** |
| **x6** | $\Delta s_i \Delta p_V$ | $[1-\gamma_I(\sigma_V-2)]/[(1+\gamma_I)(\sigma-1)]$ | $[\gamma_I(\sigma_V-2)-1]/[\cdot]$ | **sign** |
| x7 | $\Delta s_i \Delta s_V$ | $-[\gamma_V(1+\gamma_I)+\gamma_I(1+\gamma_V)]/[(1+\gamma_I)(1+\gamma_V)(\sigma-1)]$ | same | ✓ |
| x8 | $\Delta p_V^2$ | $(\sigma-\sigma_V)/(\sigma-1)$ | same | ✓ |
| x9 | $\Delta p_V \Delta p_i$ | $(\sigma_V-\sigma)/(\sigma-1)$ | same | ✓ |

The derived set satisfies
$(\sigma-1)Y - \sum_m (\sigma-1) c_m x_m \equiv q\varepsilon$ identically
(verified symbolically with sympy), so that its error term is the
$u = q\varepsilon/(\sigma-1)$ that the article states for Eq. (11).

## A check without algebra

Where $\sigma_I = \sigma_V$, nothing sets the two destinations apart but their names, so the
equation must stay as it is when $i$ and $V$ change places. That turns x2 into x5 and x4 into x6.
The derived coefficients pass: that of x5 is that of x2 with $\gamma_V$ in place of $\gamma_I$, and
that of x6 is that of x4 with $\gamma_I$ in place of $\gamma_V$. The printed ones have the opposite
sign both times.

## Numerical evidence

The structural-DGP harness (`validation/stage2_structural_dgp.R`, Test D)
writes the DGP directly from Eqs. (8)–(9) and evaluates the production
objective at truth:

- derived signs: residual / outcome scale ≈ 0.002–0.004 at $T=10^5$
  (Monte Carlo noise), across a $(\sigma,\sigma_V)$ grid;
- printed signs (`paper_exact_eq11 = TRUE`): 0.32–1.56. Test D keeps them as
  the case that has to come out differently, so that the code cannot change
  back unnoticed.

## What this does not say

This is about two signs in one equation. The article's argument for identification does not depend
on them. Whether the estimates that Soderbery (2018) published were made with these signs or with the
ones derived here cannot be seen from the article, nor from the replication package of Grant and
Soderbery (2024), which covers the homogeneous case and has no Eq. (11). If they were made with the
printed ones, it concerns their $\gamma$; the import side, and with it $\sigma$, does not depend on
them.

This is our reading of the derivation, and corrections are welcome. If a step does not hold, please
open an issue.

Releases up to v0.4.0 of this repository used the printed signs, and all later ones the derived signs.

## Companion note: the error term of Eq. (10)

The same product check applied to the import side (Eq. 10, stated to follow
from the product of the Eq. 5 demand and Eq. 6 supply residuals) confirms
that the five implemented coefficients are the **unique** set
closing the moment identity: $Y - \sum_m c_m x_m$ is exactly proportional
to the residual product. But the proportionality constant consistent with
the printed coefficients is

$$u = - \frac{\gamma_j}{(1+\gamma_j)(\sigma-1)} q \tilde\varepsilon,$$

with $q,\tilde\varepsilon$ as printed in Eqs. (5)–(6), where the article
has the positive sign; the residual difference between the two
conventions is exactly $2u$. This is estimation-irrelevant — only
$E[u]=0$ enters the moment condition, and both signs are mean-zero — so
unlike x5 and x6 it changes no estimate and no code. The same check on
Eq. (11) closes with its printed error term, $+q\varepsilon/(\sigma-1)$.

Checked against the published article (pp. 48 and 50; [`reference_papers.md`](reference_papers.md)):
Eq. (5) has $+\tilde\varepsilon_{jt}$, Eq. (6) has $+q_{jt}$, and Eq. (10) ends in $+u_{jt}$, with $u_{jt}$
defined with the positive sign.
