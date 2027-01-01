# docs/results/

The records of all measurements, for reading. The same numbers stand in `results/NAME.json`, from which
README, record of limitations, codebook and the paper's tables take them. Each record names the script
that wrote it, the revision and the day; [`docs/replication.md`](../replication.md), section 3, has the
command for each, and [`docs/measurement_log.md`](../measurement_log.md) the rule by which it is read and
what was done about it.

A name that ends in `_v0170` belongs to a release, and v0.17.0 has the estimates of v0.16.0 and v0.16.1.
`patch 0190` and the like are this project's own count of its changes: `git log --grep "patch 0190"` shows
that one. Records that later ones replaced are in the tag `v0.17.0`
(`git show v0.17.0:docs/results/NAME.md`).

## What prices and sales on BACI show

| Record | Question |
|---|---|
| [`price_response_census_v0161`](price_response_census_v0161.md) | How much does an exporter's price in a market rise when that market buys more, and what does γ imply? |
| [`exporter_supply_census_v0161`](exporter_supply_census_v0161.md) | And when all its markets together buy more? |
| [`sigma_exporter_prices_census_v0170`](sigma_exporter_prices_census_v0170.md) | σ from the price changes of an exporter's other products: its level, and whether products differ as published |
| [`sigma_order_own`](sigma_order_own.md) | Does today's order of the products go better with that than v0.15.0's? |
| [`sigma_line_census_v0170`](sigma_line_census_v0170.md) | Do the HS6 lines of a heading differ in σ? |
| [`direct_supply_trial`](direct_supply_trial.md) | Is γ better estimated in one regression of its own? |
| [`optimal_tariff_at_prices_v0170`](optimal_tariff_at_prices_v0170.md) | The optimal tariffs at the supply that prices show |
| [`demand_by_year`](demand_by_year.md) | The demand elasticity of a pair, year by year |

## Beside other sources

| Record | Question |
|---|---|
| [`sigma_cepii_check`](sigma_cepii_check.md) | Products' σ against CEPII's tariff-based elasticities |
| [`sigma_order_census`](sigma_order_census.md) | The order of products, v0.15.0's and v0.16.0's, against CEPII's elasticities and Rauch's classes |

## Do the estimates come back in other years?

| Record | Question |
|---|---|
| [`product_window_census`](product_window_census.md) | Products' σ, γ and tariffs, 1995–2009 against 2010–2024 |
| [`product_summary_census`](product_summary_census.md) | The product table, and how well its numbers come back in odd and even years |
| [`sigma_product_census_0180`](sigma_product_census_0180.md) | Does σ differ by product, and how much weight does a product's own σ deserve? |
| [`sigma_window_census_v0110`](sigma_window_census_v0110.md) | Does the first stage's σ by importer and product come back? |
| [`sigma_eb_period_census_v0110`](sigma_eb_period_census_v0110.md) | Does it, once pulled toward the average? |
| [`window_drift_census_v0110`](window_drift_census_v0110.md) | Do the tariffs of the two periods differ by more than noise? |
| [`stage2_reliability_v0160_cfg`](stage2_reliability_v0160_cfg.md) | Do differences between the exporters of a market come back? Under today's settings |
| [`stage2_reliability_ship`](stage2_reliability_ship.md), [`stage2_reliability_m_expval`](stage2_reliability_m_expval.md), [`stage2_reliability_m_lambda`](stage2_reliability_m_lambda.md), [`stage2_reliability_m_reference`](stage2_reliability_m_reference.md), [`stage2_reliability_v091_pole`](stage2_reliability_v091_pole.md), [`stage2_reliability_v091_subsample`](stage2_reliability_v091_subsample.md) | The same under earlier settings, by which a choice was made: σ solved again; exports by value; the ridge; the reference exporter; the rule for σ near 1; the weights of the rows |

## Errors in the data

| Record | Question |
|---|---|
| [`moment_window_census`](moment_window_census.md) | Do BACI's unit values carry errors that last one year? |
| [`unit_value_error_by_trim`](unit_value_error_by_trim.md) | How much of it is left at which limit for large changes? |
| [`stage1_prior_census`](stage1_prior_census.md) | How much of the first stage's start value for γ is noise? |
| [`sigma_uv_trim_sensitivity_cap50_t3`](sigma_uv_trim_sensitivity_cap50_t3.md), [`sigma_uv_trim_sensitivity_cap50_t2`](sigma_uv_trim_sensitivity_cap50_t2.md), [`sigma_uv_trim_sensitivity_cap50_t15`](sigma_uv_trim_sensitivity_cap50_t15.md) | The first stage's σ without changes of unit values above 3, 2 and 1.5 in logs |
| [`sigma_update_sensitivity_census`](sigma_update_sensitivity_census.md), [`sigma_update_sensitivity_census_0181`](sigma_update_sensitivity_census_0181.md), [`sigma_update_sensitivity_census_v0130`](sigma_update_sensitivity_census_v0130.md), [`sigma_update_sensitivity_census_v0160`](sigma_update_sensitivity_census_v0160.md) | The σ solved in Stage 2: by the limit for large changes, by the way it is solved, and from pass to pass |

## What the estimation did in the published table

| Record | Question |
|---|---|
| [`elasticities_census_v0170`](elasticities_census_v0170.md) | How the elasticities are distributed |
| [`stage2_shrinkage_census_v0170`](stage2_shrinkage_census_v0170.md), [`stage2_shrinkage_census_v0150`](stage2_shrinkage_census_v0150.md) | How much of γ is data, and how much the ridge; now and in v0.15.0 |
| [`tail_trim_census_v0170`](tail_trim_census_v0170.md) | Which γ are flagged as extreme, and what that does to a market |
| [`stage2b_convergence_census_v0170`](stage2b_convergence_census_v0170.md) | Where the search did not converge |
| [`stage2_fallback_census_v0170`](stage2_fallback_census_v0170.md) | What the second search made of it |
| [`stage2_search_census`](stage2_search_census.md) | The search in ln γ against the one in γ |
| [`sigma_fallback_hierarchy_census_v0170`](sigma_fallback_hierarchy_census_v0170.md) | Which markets take a common σ in place of the first stage's, and what a product's σ would do there |
| [`pole_na_se_census_v0170`](pole_na_se_census_v0170.md) | Which markets the rule for σ near 1 cannot judge |
| [`stage2a_handoff_census_v0170`](stage2a_handoff_census_v0170.md) | Which rows of Stage 2a start Stage 2b |
| [`tariff_weight_census`](tariff_weight_census.md) | What other weights do to a market's tariff |
| [`refresh_damp_census`](refresh_damp_census.md), [`refresh_sticky_census`](refresh_sticky_census.md) | Two ways to make the repeated passes of Stage 2b settle |
| [`reference_rule_census`](reference_rule_census.md) | Another rule for the reference exporter in the first stage |
| [`routing_ab`](routing_ab.md) | The first stage's two ways where the closed form is not admissible |
| [`ridge_tau2_eb`](ridge_tau2_eb.md), [`ridge_tau2_check`](ridge_tau2_check.md), [`ridge_tariff_check`](ridge_tariff_check.md) | A ridge that follows each market's noise: how strong, does it help, and what does it do to tariffs? |

## Simulations with a known truth

| Record | Question |
|---|---|
| [`known_truth_release`](known_truth_release.md) | How well does the current release recover σ, γ and the optimal tariff? |
| [`known_truth_flat_supply`](known_truth_flat_supply.md) | What does it make of nearly flat supply? |
| [`known_truth_price_response`](known_truth_price_response.md), [`known_truth_exporter_supply`](known_truth_exporter_supply.md) | Do the two measurements of supply on BACI find the true slope? |
| [`known_truth_sigma_level`](known_truth_sigma_level.md) | Does the measurement of σ find its true level and order? |
| [`known_truth_long_run`](known_truth_long_run.md) | Would a table with σ at the level that tariffs show be nearer to the truth? |
| [`known_truth_order_size`](known_truth_order_size.md) | What would BACI show if larger orders were cheaper? |
| [`known_truth_sigma_pooled`](known_truth_sigma_pooled.md) | Can one tell by the rules used on BACI whether products or HS6 lines differ in σ? |
| [`known_truth_direct_supply`](known_truth_direct_supply.md) | Does γ from one regression come nearer to the truth? |
| [`known_truth_uv_noise`](known_truth_uv_noise.md), [`known_truth_uv_noise_gaps`](known_truth_uv_noise_gaps.md), [`known_truth_uv_noise_good_importer`](known_truth_uv_noise_good_importer.md) | What do errors in quantities do, and what do the three-year moments do about them? By size of the error, with gaps in the years, and where products and importers differ |
| [`known_truth_product_ranking`](known_truth_product_ranking.md), [`known_truth_ridge_weight`](known_truth_ridge_weight.md) | Does the estimation rank products right, and with which ridge? |
| [`known_truth_sigma_by_product`](known_truth_sigma_by_product.md), [`known_truth_sigma_target`](known_truth_sigma_target.md), [`known_truth_shock_variances`](known_truth_shock_variances.md) | One σ, one per product or one per market? Does the estimation see products differ where they do not? |
| [`known_truth_sigma_track`](known_truth_sigma_track.md), [`known_truth_sigma_second_update`](known_truth_sigma_second_update.md) | σ from another run than γ; σ solved a second time |
| [`known_truth_stage2_search`](known_truth_stage2_search.md) | The search in ln γ against the one in γ |
| [`known_truth_routing`](known_truth_routing.md) | Which of the first stage's ways to σ is how far off? |
| [`pole_rule_accuracy`](pole_rule_accuracy.md) | What does the rule for σ near 1 do to the tariffs? |
| [`known_truth_eq11`](known_truth_eq11.md) | Why σ came out too low until v0.11, and which part of Eq. (11) is to blame |
| [`known_truth_stage2`](known_truth_stage2.md), [`known_truth_structured`](known_truth_structured.md), [`known_truth_ridge`](known_truth_ridge.md), [`known_truth_eb`](known_truth_eb.md) | What v0.11 recovered: by the size of the shocks, by what products differ in, with other ridges |

<!-- second run, records: written by scripts/second_run.R -->

## Made a second time

| Record | Question |
|---|---|
| [`second_run`](second_run.md) | Do the records on BACI come out the same a second time? |
| [`products_again`](products_again.md) | And the published rows of 25 products, from BACI's yearly files? |

<!-- end of the records -->

Two tables come with the records: `release_preview_v0160.csv`, each product's σ, γ and tariff in v0.15.0 and in v0.16.0,
which `sigma_order_census` and `sigma_order_own` read, and `unit_value_error_by_product.csv`, the size of the errors in unit
values by product, which `sigma_order_census` reads.
