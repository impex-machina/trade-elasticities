# The estimator, from start to end

What `scripts/run_estimation.R` does with trade data at its default settings: every step in the
order in which it is taken, every equation, every setting. This page is for writing the methods
section of a paper, for checking the code, and for using the method on other data. Why a setting
is what it is, and what was tried in its place, is in the notebook
[`stage2_country.md`](stage2_country.md) and in the records named below. A test
(`tests/testthat/test-paper-0206.R`) follows sections 3, 5, 6 and 8 to the letter, from yearly values
and quantities, and has to arrive at the code's numbers; it also compares every value of section 9
with the defaults.

**What the results are worth is a separate question, and it comes first.** The method does not tell
flat supply from steep: on BACI it returns supply curves about 100 times as steep as prices show,
so its γ, 1/γ and optimal tariffs are for comparison with papers that use it. The level of σ is too
high as well; the differences between products are borne out. Section 11 has the measurements.

The method is that of two papers. Soderbery (2018) gives every importer, exporter and product a
supply curve of its own and finds it from how much prices and sales vary. Grant and Soderbery
(2024) give the estimator that starts it. Where this pipeline departs from them is in section 10.

In the code a *market* (one importer, one product) is a `cell` and a product a `good`.

## 1. What goes in and what comes out

*In:* the yearly value and quantity of trade by exporter, importer and product, in the layout of
[BACI](https://www.cepii.fr/CEPII/en/bdd_modele/bdd_modele_item.asp?id=37).

*Out:*

- for each product, σ: the elasticity of substitution between its exporters;
- for each importer, exporter and product, the elasticity of the demand that the exporter faces,
  which follows from σ and its market share;
- for each importer, exporter and product, γ: by how many percent the exporter's price rises when
  the importer buys 1% more in quantity, the inverse of the supply elasticity; and from γ and σ an optimal
  tariff for each market. These are in a file of their own.

## 2. The model

An importer $I$ spends a given amount on a product and divides it between exporters $j$ by a CES
demand. With $s_j$ the exporter's share of that spending, $p_j$ its price and $x_j$ the value it
sells, the changes from year to year in logs are

$$\Delta \ln s_j = -(\sigma - 1) \Delta \ln p_j + \phi + \varepsilon_j \qquad\text{(demand)}$$

$$\Delta \ln p_j = \frac{\gamma_j}{1+\gamma_j} \Delta \ln x_j + \eta_j \qquad\text{(supply)}$$

$\phi$ is common to all exporters in the market. $\varepsilon_j$ is a change in taste or quality,
$\eta_j$ a change in cost. If the quantity supplied rises by $1/\gamma_j$ percent for each percent
of price, then the price rises by $\gamma_j/(1+\gamma_j)$ percent for each percent of *value*,
which is what the supply line says.

**What identifies σ and γ is one assumption: an exporter's demand and cost shocks are unrelated.**
Then the average product of the two shocks is zero, which gives one equation per exporter in σ and
γ. Exporters whose shocks have different relative sizes give different equations, and σ and the γ
are where they fit together best. There is no instrument in the usual sense.

## 3. The data behind an equation

1. Flows with a positive value and a positive quantity. HS6 lines are added up to HS4 headings; the
   unit value, value over quantity, stands for the price.
2. Changes between consecutive calendar years. A pair that does not trade in a year has no change
   across the gap.
3. In Stage 2, years in which a unit value changes by a factor of 7.4 or more,
   $\lvert\Delta\ln p\rvert\ge 2$, are left out. In Stage 1 they stay
   ([`sample_rule_decision.md`](sample_rule_decision.md)).
4. A market needs two exporters and three years. Stage 1 needs three exporters besides the
   reference of point 5, and five observations.
5. In every market one exporter $k$ is the *reference*: the one with the most yearly changes, and of
   several the one with the largest value. Differences against it,
   $\Delta^k z_j = \Delta z_j - \Delta z_k$, take $\phi$ out.

**Errors that last one year.** BACI's quantities behave as if they carried an error that is gone the
next year. It is in the unit value too, and the square of a yearly change counts it twice. So where
an equation of Stage 2 asks for the average of a product of two changes $a_t$ and $b_t$, it takes

$$\tfrac12 (a_t B_t + A_t b_t), \qquad A_t = a_{t-1}+a_t+a_{t+1}, \quad B_t = b_{t-1}+b_t+b_{t+1},$$

a yearly change times the three-year change around it. The two share no error, and the expected
value is that of the shocks. An exporter needs four years in a row to have one. A year in which this
product can be formed for an exporter and for the reference is called *usable* below. Stage 1 keeps
the product of two yearly changes.

**Averages.** $E_w[\cdot]$ below is an exporter's average over its usable years with the weights of
Broda and Weinstein (2006), $T^{3/2} (1/x_t + 1/x_{t-1})^{-1/2}$, $x_t$ its value in the market and
$T$ the number of years in which it sells there.

## 4. Stage 1: a first σ for every market

Suppose for a moment that all exporters in a market share one γ, written ω here. With
$a = \Delta^k\ln s_j$ and $b = \Delta^k\ln p_j$ the assumption of section 2 gives Feenstra's (1994)
regression

$$b^2 = \frac{\omega}{(1+\omega)(\sigma-1)} a^2 + \frac{\omega(\sigma-2)-1}{(1+\omega)(\sigma-1)} ab + u .$$

It is estimated with a dummy for each exporter as the instruments, in three rounds: Fuller's (1977)
LIML; the same weighted by the inverse of each exporter's residual variance; then Grant and
Soderbery's (2024) heteroskedastic LIML, whose objective is a ratio of quadratic forms, so that its
minimum is an eigenvector and no search is needed. The two coefficients give σ and ω.

The last round counts if its point makes sense: $1<\sigma<50$ and $0<\omega<10$. If not, the second
round's counts; if that does not either, the best point on the edge of the admissible region. A
market whose σ ends at the limit of 50 or lies within one standard error of 1 is treated as if it
had none and gets the median σ of the others.

This σ is not the published one. It starts Stage 2, which gives up the assumption that all γ in a
market are the same.

## 5. Stage 2: a supply curve for every exporter in a market

σ is held fixed here, and the γ of a market are found together.

**The import side** compares an exporter $j$ with the reference $k$ in the same market. Demand and
supply of section 2 give the two shocks

$$e = a + (\sigma-1) b, \qquad S = (1+\gamma_j) b - \gamma_j a - \frac{\gamma_j-\gamma_k}{\gamma_k} \Delta\ln p_k ,$$

$e$ of demand and $S$ of supply. Each $j$ with at least three usable years gives one equation,
$E_w[e S]=0$, with the residual

$$r_j = \frac{E_w[e S]}{(\sigma-1)(1+\gamma_j)} .$$

Written out it is Eq. (10) of Soderbery (2018). With $\gamma_j=\gamma_k=\omega$ it is Feenstra's.

**The export side** compares the exporter's sales in the market $I$ with its sales in $V$, the
largest of its other markets, so that what makes it dearer everywhere drops out. With
$g=\gamma/(1+\gamma)$ and $x$ the value sold,

$$q = (\Delta\ln p_I - g_I \Delta\ln x_I) - (\Delta\ln p_V - g_V \Delta\ln x_V),$$

$$d = \big(\Delta\ln x_I + (\sigma-1)\Delta\ln p_I\big) - \big(\Delta\ln x_V + (\sigma_V-1)\Delta\ln p_V\big), \qquad r_m = \frac{E_w[q d]}{\sigma-1} .$$

This is his Eq. (11), with two signs as the product gives them and values in the place of shares
(section 10).
$\gamma_V$ is the exporter's own γ in $V$, from the pass before. The average is over the years that are
usable in both markets, one at least, with the weights of $I$. The reference exporter has such an
equation too.

**What is minimized.** Over the logs of all γ of the market,

$$\sum_j w_j (r_j-\bar r)^2 + \sum_m w_m r_m^2 + \lambda\sum_i\big(\ln\gamma_i-\ln\bar\gamma\big)^2 .$$

- $w_j$ is the exporter's value in the market over its $n$ usable years, times $\min(n,10)/10$, scaled
  so that they add up to the number of import-side equations. An export-side equation has the weight
  of its exporter, the reference's the largest weight in the market.
- $\bar r$ is the weighted mean of the import-side residuals: a constant for the market, estimated
  along with the rest (Soderbery's footnote 14). It is used where two or more export-side equations
  hold the γ in place, and is 0 elsewhere.
- The last sum pulls every γ toward the product's value $\bar\gamma$. It is the main source of the
  published γ: at the median estimated row it makes up 93% of the curvature
  (`docs/results/stage2_shrinkage_census_v0170.md`).
- The search is L-BFGS-B in the logs with the exact gradient, from one starting value for all γ of a
  market, and no γ goes below $10^{-6}$. If it does not converge, a Nelder–Mead search starts again
  and the better of the two counts.

**Who gets what** (column `tier`):

| | Condition | What the γ rests on |
|---|---|---|
| 1 | three usable years here and at least two other markets | import side and export side |
| 2 | three usable years here | import side |
| 3 | fewer | no estimate: the product's $\bar\gamma$ |
| 0 | the reference exporter | every import-side equation of the market, and an export side of its own |

**Twice: by region, then by country.** Stage 2a takes the 13 large countries (China with Hong Kong and
Macao) and 7 regions of Soderbery's Table 1, with $\lambda=0.0085$ and, for $\bar\gamma$, the median ω
of the product's Stage-1 markets that are not at a limit. Stage 2b takes countries, with $\lambda=0.017$ and, for
$\bar\gamma$, the median γ that Stage 2a estimated for the product.

## 6. σ solved again

At given γ the residual $r_j$ is a straight line in $\theta=1/(\sigma-1)$, so a market's σ needs no
search. With $c_j=(\gamma_j-\gamma_k)/(\gamma_k(1+\gamma_j))$,

$$y_j = E_w[b^2]-g_j E_w[ab]-c_j E_w[b \Delta\ln p_k], \qquad z_j = g_j E_w[a^2]-E_w[ab]+c_j E_w[a \Delta\ln p_k],$$

$$\hat\theta = \frac{\sum_j w_j y_j z_j}{\sum_j w_j z_j^2}, \qquad \hat\sigma = 1+1/\hat\theta .$$

Only the import side is used, without $\bar r$, because the export side does not determine σ even where
the truth is known (`docs/results/known_truth_eq11.md`). Solutions beyond 1.02 or 50 are left out.

What a single importer adds to a product's σ does not come back in other years
(`docs/results/sigma_product_census_0180.md`), so the published σ is one number per product. With
$m$ the median of $\ln(\hat\sigma-1)$ over the product's $n$ solved markets and $L$ the median over
the solved markets of all products,

$$\sigma = 1+\exp\Big(L+\frac{n}{n+5.3} (m-L)\Big).$$

## 7. The order of the steps

1. Data (section 3) and Stage 1.
2. Stage 2a at Stage 1's σ.
3. Stage 2b, first pass, at Stage 1's σ; $\gamma_V$ is the median that Stage 2a found for the
   region of $V$.
4. σ solved again in every market with these γ. $1+\exp(L)$, 3.538 on BACI, is the σ of all steps
   from here to 7, the same for every market.
5. Stage 2a again, and from it the products' $\bar\gamma$ and the regions' $\gamma_V$.
6. Stage 2b again.
7. Up to twelve more passes of Stage 2b. Each reads $\gamma_V$ from the table of the pass before; an
   exporter that drops out of that table keeps its last value from the third pass on. They end with
   the first pass that moves fewer than 1% of the estimated rows, and the optimal tariff of fewer
   than 1% of the markets, by more than 1%. On BACI that was the seventh.
8. Each product gets its σ of section 6, the same for every importer. No γ changes.
9. The lowest and the highest 0.5% of the γ are flagged (`trim_reason`) and count in no statistic.
10. Tariffs and elasticities (section 8).

σ is solved once. Solving it again at the last γ would raise its common level
(`stage2_country.md`, "The defaults since v0.16.0").

## 8. What is made from σ and γ

- **Demand that an exporter faces:** $\sigma-(\sigma-1) s$, $s$ its share of the importer's imports
  of the product, all years together. Within a product it differs through $s$ alone.
- **Supply that an importer faces:** $1/\gamma$.
- **Optimal tariff of a market** (Soderbery 2018), over the exporters whose γ is estimated and not
  flagged, with $\bar x_j$ their mean yearly value:

$$\tau = \frac{\sum_j \bar x_j \gamma_j/(1+\sigma\gamma_j)}{\sum_j \bar x_j/(1+\sigma\gamma_j)} .$$

- **Standard error of γ**, σ given: with $J$ the derivatives of the residuals, $r_j-\bar r$ and $r_m$,
  $W$ the weights, and $s^2$ the weighted sum of the squared residuals over the number of equations
  less that of the parameters, $\bar r$ among them,

$$V = s^2 A^{-1}(J'WJ)A^{-1}, \qquad A = J'WJ+\lambda \mathrm{diag}(1/\gamma^2) .$$

  It counts sampling error alone, not that the level of γ hangs on σ and on $\bar\gamma$. The
  derivation is in [`stage2_derivation.md`](stage2_derivation.md). The published σ has none.

## 9. Every setting

`Rscript scripts/run_estimation.R --help` says more about each. A setting that is not in these
tables is off, or has no effect with the ones that are.

**Data and Stage 1**

| What | Setting | Value |
|---|---|---|
| Product level | `--agg-level` | `hs4` |
| First year | `--minyear` | `1995` |
| Fewest exporters, years, and markets of an exporter for an export side | `min_exporters`, `min_periods`, `min_destinations` in `R/build_config.R` | `2`, `3`, `2` |
| Moments of Stage 1 | `--stage1-moment-window` | `1` |
| Reference exporter of Stage 1 | `--stage1-reference-rule` | `levels` |
| How the last round is solved | `--stage1-hliml` | `closed` |
| Upper limit of σ | `--stage1-sigma-cap` | `50` |
| A solution with ω < 0 | `--stage1-negative-omega` | `reject` |
| Whether the last round admits a point that a rounding up of ω made | `--stage1-cf-admissibility` | `legacy`, without effect while the line above rejects |
| ω of markets at the limit of σ, in the products' values | `--stage1-capped-omega` | `drop` |
| Standard errors on an edge, and of the second round | `--stage1-edge-se`, `--stage1-step2-vce` | `hncs`, `kclass` |

**Stage 2: data and weights**

| What | Setting | Value |
|---|---|---|
| Moments of Stage 2 | `--stage2-moment-window` | `3` |
| Largest change in a unit value, in logs | `uv_outlier_threshold` in `R/build_config.R` | `2` |
| Weight of a year: where the year before comes from | `--bw-lag` | `calendar` |
| Weight of an exporter; years from which it is full | `--exporter-weight`; `weight_period_floor` in `R/build_config.R` | `trade_value`; `10` |
| Years counted on the export side | `--stage2-export-period-count` | `panel` |
| Export side on values or on shares | `--stage2-export-moment` | `value` |
| An exporter's total, used on shares only | `--stage2-export-total` | `quantity` |
| Reference exporter of Stage 2 | `--stage2-reference-rule` | `periods_value` |
| Export side of the reference exporter; constant of the import side | `--stage2-ref-export-moment`, `--stage2-import-constant` | `on`, `on` |
| Years for an estimate, with and without an export side | `tier1_min_periods`, `tier2_min_periods` in `R/build_config.R` | `3`, `3` |
| Other markets for an export side | `--stage2-tier1-min-dests` | `2` |

**Stage 2: the pull toward the product's value**

| What | Setting | Value |
|---|---|---|
| λ of Stage 2b | `--shrinkage-lambda` | `0.017` |
| λ of Stage 2a | `--stage2a-lambda` | `0.0085` |
| Form, and where it applies | `--stage2-prior`, `--stage2-ridge-domain` | `log`, `all` |
| Its weight by market | `--stage2-ridge-scale` | `none` |
| Rows of Stage 2a behind the products' values | `--stage2b-prior-source`, `--stage2a-handoff-rows` | `estimated`, `published` |
| Markets of Stage 1 without a usable σ | `--stage2-sigma-edge`, `--stage2-sigma-pole-rule`, `--stage2-sigma-pole-se` | `fallback`, `fallback`, `1` |

**Stage 2: search and standard errors**

| What | Setting | Value |
|---|---|---|
| Search | `--stage2-gradient`, `--stage2-maxit`, `--stage2-fallback` | `log`, `5000`, `best` |
| Standard error | `--stage2-se` | `sandwich` |
| Tails flagged, and what happens to them | `tail_trim_pct` in `R/build_config.R`; `--stage2-trim`, `--stage2-trim-action`, `--stage2-trim-sigma-tail` | `0.005`; `v2`, `flag`, `auto` |

**σ and the passes**

| What | Setting | Value |
|---|---|---|
| Passes before σ is solved; $\gamma_V$ of the first | `--stage2-gamma-v-passes`; `--stage2-gamma-v-source`, `--stage2a-gamma-v-default` | `1`; `regional`, `priors` |
| σ solved again: how often, how, for which stages | `--stage2-sigma-update`, `--stage2-sigma-update-passes`, `--stage2-sigma-profile`, `--stage2-sigma-update-scope` | `import`, `1`, `closed`, `2a2b` |
| σ in the passes, and in the finished table | `--stage2-sigma-target`, `--stage2-sigma-publish` | `level`, `product` |
| Number of markets at which a product's own σ and the common level count alike | `--stage2-sigma-product-k` | `5.3` |
| Markets that cannot be solved | `--stage2-sigma-update-unprofiled` | `level` |
| Most further passes; share that may still move | `--stage2-gamma-v-refresh`; `--stage2-gamma-v-refresh-until` | `12`; `0.01` |
| Mixing with the pass before | `--stage2-gamma-v-refresh-damp` | `1`, none |
| Keep the last value of an exporter that drops out, from pass | `--stage2-gamma-v-refresh-sticky-from` | `3` |

Three numbers were set on BACI's HS4 panel: the two λ and 5.3. On other data they are a starting
point; [`../own_data.md`](../own_data.md) says how to set them again.

## 10. Where this departs from the two papers

From **Soderbery (2018)**:

1. Two of the nine terms of his Eq. (11) have the opposite sign here, the one that the product of his
   Eqs. (8) and (9) gives ([`eq11_sign_correction.md`](eq11_sign_correction.md)).
2. The export side is on values, not on the shares of his Eq. (8). The supply line of section 2
   holds on values. On shares it misses a term with the exporter's total sales
   (`docs/results/known_truth_eq11.md`).
3. σ is one number per product, not one per importer and product, and it is solved from the import
   side alone, between two passes for γ.
4. The moments take a yearly change times a three-year change (section 3).
5. γ is estimated by country with a pull toward a product's value that comes from the estimates by
   region. The published numbers are by country.

From **Grant and Soderbery (2024)**, whose code Stage 1 follows: the list with line numbers is in
[`stata_port_deviations.md`](stata_port_deviations.md). The one that moves results most: a negative ω
lies beyond infinity, not below zero, so such a solution is rejected instead of being set to the
lowest value ([`beyond_infinity_correction.md`](beyond_infinity_correction.md)). The limit of σ is
50, where their code has 10.

## 11. What the estimator can and cannot do

| | Measured | Record |
|---|---|---|
| Differences between products in σ | come back in other years at 0.93; the third with the highest σ lies above the third with the lowest when measured another way, too | `sigma_product_census_0180`, `sigma_exporter_prices_census_v0170` |
| The level of σ | too high: about 3.6 for the average product, against 1.9 over three years on BACI's own prices and 2.1 over ten years from tariffs | `sigma_exporter_prices_census_v0170`, `R/tariff_study.R` |
| Differences between the importers of a product in σ | do not come back in other years; none are published | `sigma_product_census_0180` |
| The level of γ | about 100 times too high: 1% more sales, by value, go with an average price higher by 0.010% (−0.009 to 0.030), not by 0.42% | `price_response_census_v0161` |
| What it costs a single supplier to make more | cannot be seen: BACI has neither orders nor firms, and larger orders that cost less can hide costs that rise | `known_truth_order_size`, `R/price_studies.R` |
| Flat supply | is not recognized: where the true γ is 0.036 the estimate is 0.52 | `known_truth_flat_supply` |
| Differences between the exporters in a market in γ | rank correlation 0.04 between two periods, 0.09 with the truth where the assumptions hold | `stage2_reliability_v0160_cfg`, `known_truth_release` |

The records are in `results/` and, for reading, in `docs/results/`. As tables and figures:
[`paper/exhibits.md`](../../paper/exhibits.md).

## References

Broda, C. and Weinstein, D. E. (2006), "Globalization and the Gains from Variety", *Quarterly
Journal of Economics* 121(2). Feenstra, R. C. (1994), "New Product Varieties and the Measurement of
International Prices", *American Economic Review* 84(1). Fuller, W. A. (1977), "Some Properties of a
Modification of the Limited Information Estimator", *Econometrica* 45(4). Grant, M. and Soderbery, A.
(2024) and Soderbery, A. (2018): [`reference_papers.md`](reference_papers.md). All with their
identifiers in [`paper/references.bib`](../../paper/references.bib).
