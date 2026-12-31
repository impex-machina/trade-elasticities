# validation/

Tests where the truth is known. Trade data are simulated, the pipeline or a measurement is run on them,
and what comes out is set beside what went in.

**Which script asks what, and with what answer:**
[`docs/methodology/README.md`](../docs/methodology/README.md), "Where the truth is known". The commands and
their times are in [`docs/replication.md`](../docs/replication.md), section 3.2. The rules, fixed before the
numbers, stand in the scripts' headers and in [`docs/measurement_log.md`](../docs/measurement_log.md).

`synthetic_baci.R` draws the trade data: yearly files in BACI's own layout from Soderbery's (2018) model,
with a σ and a γ that one sets and, where asked for, errors in the quantities, gaps in the years, or demand
and cost shocks that go together, as on BACI. Seeds are fixed, so a run gives the same panels again.

A script `known_truth_NAME.R` writes `results/known_truth_NAME.json` and
[`docs/results/known_truth_NAME.md`](../docs/results/README.md). The others:

| Script | Writes |
|---|---|
| `known_truth_stage2.R` | `known_truth_stage2`, `known_truth_structured`, `known_truth_ridge` and `known_truth_eb`, by its options |
| `known_truth_uv_noise.R` | `known_truth_uv_noise`, `known_truth_uv_noise_gaps` and `known_truth_uv_noise_good_importer`, by its options |
| `known_truth_eq11_worlds.R`, `known_truth_eq11_shares.R`, `known_truth_eq11_price_index.R`, `known_truth_stage1_heterogeneity.R`, `known_truth_stage2_arms.R`, `known_truth_sigma_update.R`, `known_truth_sigma_se.R` | print what `docs/results/known_truth_eq11.md` puts together |
| `pole_rule_accuracy.R`, `routing_ab.R` | records of their own names; the second reads BACI as well |
| `stage2_structural_dgp.R` | `results/stage2_dgp_summary.json` |
| `capture_liml_validation.R` | `docs/methodology/liml_validation.md` and its two tables, with the tests in `validate_liml.R` |
| `monte_carlo_se.R` | `docs/methodology/se_calibration_mc_*.csv` |
| `bootstrap_se.R` | `docs/methodology/bootstrap_se_*.csv`, from BACI; the work on one market is in `bootstrap_se_core.R` |
