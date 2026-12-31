# Methodology

**Start with [`estimator.md`](estimator.md)**: what the pipeline does with trade data from start to
end, with every equation, every setting and where it departs from the two papers it follows. The
other files here are the notes behind it.

| Question | Where |
|---|---|
| How do I make a number or a file again? | [`../replication.md`](../replication.md) |
| How do I use the method on other data? | [`../own_data.md`](../own_data.md) |
| What can a paper say, with which table? | [`../../paper/README.md`](../../paper/README.md) |
| What does a column of a published file hold? | [`../codebook.md`](../codebook.md) |
| What are the limits, in full? | [`../known_limitations_record.md`](../known_limitations_record.md) |
| By which rules were the measurements read, and what was closed? | [`../measurement_log.md`](../measurement_log.md) |
| What changed from release to release? | [`../releases.md`](../releases.md) |

## Notes on single steps

| File | What it settles |
|---|---|
| [`stage1_liml.md`](stage1_liml.md) | Stage 1: closed form, the way from one round to the next, standard errors, the upper limit of σ |
| [`beyond_infinity_correction.md`](beyond_infinity_correction.md) | why a negative ω means supply steeper than any finite ω, and what is done with such markets |
| [`v071_edge_se.md`](v071_edge_se.md) | standard errors for estimates on the edge of the admissible region |
| [`sample_rule_decision.md`](sample_rule_decision.md) | why Stage 1 keeps large changes in unit values |
| [`stata_port_deviations.md`](stata_port_deviations.md) | every place where Stage 1 departs from Grant and Soderbery's code |
| [`eq11_sign_correction.md`](eq11_sign_correction.md) | the two signs in Soderbery's Eq. (11) |
| [`stage2_derivation.md`](stage2_derivation.md) | the derivatives and the variance behind `gamma_se` |
| [`stage2_country.md`](stage2_country.md) | the notebook of Stage 2, by patch: each choice, what was tried in its place and with what result. Of lasting interest are its last sections, on the elasticities by pair and on the levels of γ and σ seen from outside |
| [`reference_papers.md`](reference_papers.md) | the two papers, and which copies the notes cite |

`liml_validation.md` and the `.csv` files are results of the first three simulations below. Where a
note or a file name says *Pillar 2* or *Pillar 3*, it means the simulations of Stage 1
(`validate_liml.R`) and of the standard errors (`monte_carlo_se.R`): names from an early plan.

## Where the truth is known

What the estimator or a measurement returns when the answer is known can only be seen on simulated
data. The scripts are in `validation/`, their records in `results/` and `../results/`; commands and
times are in `../replication.md`, 3.2.

**The parts**

| Script | Question | Answer |
|---|---|---|
| `validate_liml.R`, `capture_liml_validation.R` | Does Stage 1 find σ and ω of single markets that keep its assumptions? | Table A5 of the paper's exhibits; `liml_validation.md` |
| `monte_carlo_se.R` | Is the standard error of γ the right size? | Table A6 |
| `bootstrap_se.R` | Are Stage 1's standard errors right on BACI? (exporters drawn again) | `stage1_liml.md` |
| `stage2_structural_dgp.R` | Do the equations hold at the truth? | yes; the printed Eq. (11) does not |
| `synthetic_baci.R` | makes the simulated trade for all that follows, in BACI's layout | |

**The whole pipeline**

| Script | Question | Answer |
|---|---|---|
| `known_truth_release.R` | What do the settings of the release return where the assumptions hold? | products well, exporters hardly |
| `known_truth_flat_supply.R` | And where supply is nearly flat? | a steep curve all the same |
| `known_truth_sigma_level.R` | And where prices and sales go together as little as on BACI? | σ of the wrong level, products in a loose order; `analysis/sigma_exporter_prices_census.R` finds both, and on BACI the published level is too high over three years and the order is borne out |
| `known_truth_long_run.R` | What does lowering all σ to the level that tariffs show do? | it helps; a table of its own is not better |

**The measurements that need no estimator**

| Script | Question | Answer |
|---|---|---|
| `known_truth_price_response.R` | Does `analysis/price_response_census.R` find the slope of supply? | yes, up to 0.08 too high where an exporter has one curve |
| `known_truth_exporter_supply.R` | Does `analysis/exporter_supply_census.R` tell one curve per exporter from one per pair? | yes; on BACI the curve is nearly flat (`../results/exporter_supply_census_v0161.md`) |
| `known_truth_order_size.R` | Would these two show it if larger orders were cheaper and costs rose behind a flat average price? | not if the costs belong to the one market; otherwise yes, and BACI shows none of it |
| `known_truth_direct_supply.R` | γ from one regression per pair, in place of the estimator? | not adopted |

**Choices in the estimation**

| Script | Question | Answer |
|---|---|---|
| `known_truth_uv_noise.R`, `known_truth_product_ranking.R` | What do errors that last one year do, and what do moments without them? | they pull σ down; the moments of section 3 of `estimator.md` |
| `known_truth_ridge_weight.R` | Which λ with these moments? | 0.017 and 0.0085 |
| `known_truth_sigma_by_product.R`, `known_truth_sigma_target.R` | One σ, one per product, or one per market? | per product, set at the end |
| `known_truth_sigma_second_update.R` | Solve σ a second time? | no |
| `known_truth_sigma_pooled.R` (patch 0201) | σ once per product or HS6 line, from all its markets together? | orders products better where trade is like BACI's, worse where the assumptions hold; `../../analysis/sigma_line_census.R` read it on BACI, UNCLEAR, so there is no table by line |
| `known_truth_sigma_track.R` | σ from other moments than γ? | better than the yearly ones for both; now all of Stage 2 has the new moments |
| `known_truth_stage2_search.R` | Search in γ or in ln γ? | in ln γ |
| `known_truth_shock_variances.R` | Do products look different in σ because their shocks differ in size? | a little |
| `known_truth_stage2.R` | Do γ and tariffs track differences between products, importers, exporters? Several settings of λ | products yes, importers a little, exporters no; under earlier settings |
| `known_truth_routing.R`, `routing_ab.R` | Where the closed form of Stage 1 fails, the second round or the edge? | the second round |
| `pole_rule_accuracy.R` | Does setting aside a σ near 1 bring results nearer to the truth? | no; what it brings is that two halves of the data agree better |
| `known_truth_eq11_worlds.R`, `known_truth_eq11_shares.R`, `known_truth_eq11_price_index.R`, `known_truth_stage2_arms.R`, `known_truth_sigma_update.R`, `known_truth_stage1_heterogeneity.R`, `known_truth_sigma_se.R` | Which side determines σ, and what does the export side add? | the import side; `../results/known_truth_eq11.md` |

The same questions on BACI are asked by the scripts in `analysis/`, each of which says in its header
what it measures and by which rule. Those that are not in `../replication.md` belong to closed
questions; `stage2_country.md` names them where it uses them. Two more: `analysis/product_summary.R`
makes the table by product, `../../analysis/tariff_weight_census.R` asks how much the weights of
exporters matter for the optimal tariff, and `../../scripts/demand_by_year.R` (patch 0201) works out
`demand_elasticity` for every year; it estimates nothing, so its files are not published
(`../results/demand_by_year.md`).

## Earlier states

The description of the runs of May 2026, comparisons between earlier releases and the draft of a
validation section from before v0.7.4 are in the tag `v0.17.0`:
`git show v0.17.0:docs/methodology/NAME`.
