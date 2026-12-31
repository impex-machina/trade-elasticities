# analysis/

The measurements. Each script reads the published files, BACI or runs of the pipeline, and writes one
record: its numbers to `results/NAME.json`, the same for reading to
[`docs/results/NAME.md`](../docs/results/README.md). The command, the input and the time of each are in
[`docs/replication.md`](../docs/replication.md), section 3; the rule by which its numbers are read stands
in its header or in [`docs/measurement_log.md`](../docs/measurement_log.md).

**Your own table of elasticities:** `check_elasticities.R` sets it beside what prices and sales show
([`docs/own_data.md`](../docs/own_data.md), section 4).

## Do trade data bear out the estimates?

| Script | Question |
|---|---|
| `price_response_census.R` | How much does an exporter's price in a market rise when that market buys more? |
| `exporter_supply_census.R` | And when all its markets together buy more? |
| `sigma_exporter_prices_census.R` | How much less does an exporter sell of a product when all its other products get dearer? That is σ, measured without the estimator |
| `sigma_order_own.R` | Which order of the products goes with that: today's, or that of v0.15.0? |
| `sigma_line_census.R` | Do the HS6 lines of a heading differ in σ? Its functions are in `sigma_pooled.R` |
| `direct_supply_trial.R` | Is γ better estimated in one regression of its own? |
| `sigma_cepii_check.R`, `sigma_order_census.R` | Do the products come in the order of CEPII's elasticities and of Rauch's classes? |
| `optimal_tariff_at_prices.R` | What are the optimal tariffs at the supply that prices show? |
| `soderbery2018_published.R` | How do the elasticities that Soderbery (2018) published do in the first and the third of these checks? |

## Do the estimates come back in other years?

| Script | Question |
|---|---|
| `product_window_census.R` | Products' σ, γ and tariffs, 1995–2009 against 2010–2024 |
| `sigma_product_census.R` | Does σ differ by product, and how much weight does a product's own σ deserve? |
| `sigma_window_census.R`, `sigma_eb_period_census.R` | Does the first stage's σ by importer and product come back? |
| `sigma_update_window_census.R` | Does the σ that Stage 2 solves for one importer? |
| `window_drift_census.R` | Do the tariffs of the two periods differ by more than noise? |
| `stage2_reliability.R`, `reliability_tier_split.R` | Do differences between the exporters of a market come back? |
| `reference_rule_census.R` | Does another rule for the reference exporter help the first stage? |

## What do errors in the data do?

| Script | Question |
|---|---|
| `moment_window_census.R` | Do BACI's unit values carry errors that last one year? |
| `unit_value_error_by_product.R` | How much, by product? |
| `stage1_prior_census.R` | How much of the first stage's start value for γ is noise? |
| `sigma_uv_trim_sensitivity.R` | How does the first stage's σ move when large changes of unit values are left out? |
| `sigma_update_sensitivity_census.R` | And the published σ? |
| `hs6_survivorship_census.R` | How many markets would be left if one estimated by HS6 line? |
| `region_map_census.R` | Which country codes has the map of Stage 2a's regions no place for? |

## What did the estimation do in the published table?

| Script | Question |
|---|---|
| `product_summary.R` | the product tables, and how well their numbers come back |
| `elasticities_census.R` | how the elasticities are distributed |
| `stage2_shrinkage_census.R` | how much of γ is data, and how much the ridge |
| `stage2b_convergence_census.R`, `stage2_fallback_census.R` | where the search did not converge, and what the second search made of it |
| `stage2_search_census.R` | whether searching in ln γ finds the optimum |
| `tail_trim_census.R`, `trim_diagnostic.R` | which γ are flagged as extreme, and why |
| `pole_na_se_census.R`, `sigma_fallback_hierarchy_census.R` | which markets take a common σ in place of the first stage's |
| `handoff_rows_census.R` | which rows of Stage 2a start Stage 2b |
| `refresh_damp_census.R`, `refresh_sticky_census.R`, `refresh_settling_census.R`, `refresh_tail_census.R` | whether the repeated passes of Stage 2b settle |
| `reference_exporter_census.R` | whether both stages compare with the same exporter |
| `tariff_weight_census.R` | what other weights do to a market's tariff |
| `ridge_tau2_eb.R` | whether a ridge that follows each market's noise does better |
| `sensitivity_sweep.R` | how the flag `sigma_robust` depends on its two thresholds |

## For texts and releases

| Script | What it does |
|---|---|
| `master.R` | from the published files to the summaries that the README and the paper's tables take, and on to those tables; runs `00_setup.R` |
| `00_setup.R` | the summaries |
| `gate_release.R` | must a new table be held back? Set beside its predecessor |
| `compare_runs.R`, `release_preview.R`, `ship_config_census.R` | two runs or releases side by side |

## Of earlier releases

They settled something for the release they were written for, and the current numbers do not rest on them.
Where their records are kept, it is in the tag `v0.17.0`.

| Script | Release |
|---|---|
| `gate_v0100.R` | v0.10.0 |
| `eb_lambda_census.R`, `gamma_v_fixed_point.R` | v0.9.0 |
| `stage2a_prior_rows_census.R` | v0.8.3 |
| `hs4_cf_inversion_census.R` | v0.7.0 |
| `boundary_ab_v061.R` | v0.6.1 |
| `hs4_hliml_closed_form_census.R` | v0.6.0 |
| `hs4_bw_gap_census.R` | v0.5.0 |
| `lambda_diagnostic.R` | v0.3.0 to v0.4.1 |
