# How to make every number and every file again

Every number in the [README](../README.md), the [codebook](codebook.md) and the
[record of limitations](known_limitations_record.md), the description of the data on
the [dataset card](hf_dataset_card.md), and each of the published data files come from
a script in this repository and from inputs that anyone can get. This page says which
script, with what, and how long it takes. A test (`tests/testthat/test-replication-0204.R`)
keeps it complete: a record or data file without an entry here fails it.

How the pieces hang together: the pipeline turns BACI into the data files (section 2).
The measurements read those files, BACI itself or synthetic panels, and each writes a
*record*: its numbers to `results/NAME.json`, the same for readers to
`docs/results/NAME.md` (section 3). README, codebook and record of limitations are filled in
from the records by `scripts/build_readme.R`, so a number in them is a number in a record. So are
the tables and figures for a paper: `Rscript paper/exhibits.R` makes them from the records
([`paper/exhibits.md`](../paper/exhibits.md) names the records of each).

For another edition of BACI or other trade data see [`own_data.md`](own_data.md).

## 1. What you need

- **R 4.5 or newer** and the packages: `Rscript -e "renv::restore()"`. A C++ compiler
  belongs to it (README, *Replication setup*).
- **BACI, HS92, release 202601**: free from
  [CEPII](https://www.cepii.fr/CEPII/en/bdd_modele/bdd_modele_item.asp?id=37), which keeps
  its earlier releases as well. Unpack the 30 yearly files into a folder of the name
  `BACI_HS92_V202601` beside this repository.
- **The published files**: `Rscript scripts/download_outputs.R` puts them under
  `data/derived` and checks them (0.9 GB).

All commands are for the repository's root and work in PowerShell as in a Unix shell.
What they make goes beside the repository, as BACI does:

```
trade-elasticities/     this repository
BACI_HS92_V202601/      BACI's yearly files
te_run/  te_files/      section 2
te_products/            section 2, on a PC
te_2pct/                section 3.4
te_second/              section 3.7
te_sim/                 section 3.2
```

**Memory.** The full estimation needs a large machine; 512 GB of memory were at hand, and
128 GB are not enough. A few products can be estimated on a PC (section 2). The rest runs on a PC
where the entry does not say otherwise.

**Disk.** BACI's yearly files, 0.9 GB for the published ones and as much for the raw cache (below),
10 GB for the runs of section 3.4, and about 8 GB for a while during the test by HS6 line (3.3).

**Randomness.** The estimation draws nothing at random. Simulations, samples of products and
resampled intervals have fixed seeds, which stand in the scripts.

**The raw cache.** Several measurements start from BACI added up to HS4 headings, one file of
about 0.9 GB, which stands as `RAW` below. Any run of the pipeline makes it first, with about
10 GB of memory, and leaves it in its folder; the runs of section 3.4 leave it as
`../te_2pct/full/baci_hs92_v202601_elast_country_hs4_raw_cache.rds`. It has 113,781,209 rows,
and another number means another BACI.
`Rscript scripts/check_raw_cache.R --data ../BACI_HS92_V202601 --raw RAW` sets it beside the
yearly files, row for row.

## 2. The data files

The settings of the release are the defaults, so the estimation is one command. It was
run on an AWS `r7a.16xlarge` (64 cores, 512 GB) in 1 to 1½ hours:

```
Rscript scripts/run_estimation.R --data ../BACI_HS92_V202601 --out-dir ../te_run --ncores 62
```

The second command makes the published files from it and says how far each is from the
published one. Nothing in the estimation is drawn at random; small differences come from
the processor and the versions of R and its packages.

```
Rscript scripts/make_data_files.R --run ../te_run --out ../te_files --compare data/derived
```

The table of Stage 1 is that of release v0.9.0 (2026-10-10, commit `a1b01b5`). Every run since has
loaded it, because nothing in that stage has changed: on two panels of simulated trade, 3,235 markets,
the code of that release and the present one return the same table, in all 64 columns.

**On a PC.** Each product is estimated by itself, so a few of them can be made again without the
large machine:

```
Rscript scripts/check_products.R --data ../BACI_HS92_V202601 --out ../te_products --ncores 10
```

It estimates 25 products from BACI's yearly files, both stages, and sets them beside the published
tables, in about 40 minutes with 10 cores. The few numbers that are taken over all products come from the published
files. Another `--product-seed` gives other products.

| Data file | How it is made |
|---|---|
| `stage1/baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds` | the run |
| `stage2a/baci_hs92_v202601_elast_regional_hs4_fixed_sigma.rds` | the run; Stage 2a's second pass, at the σ that Stage 2 solved |
| `stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds`, `stage2b/baci_hs92_v202601_elast_country_hs4_supply_for_comparison.rds` | the run's one country table, split in two by `scripts/split_supply_side.R` |
| `stage2b/baci_hs92_v202601_elast_country_hs4_summary.rds`, `stage2b/baci_hs92_v202601_elast_country_hs4_summary.txt`, `stage2b/baci_hs92_v202601_elast_country_hs4_sigma_update_passes.csv`, `stage2b/baci_hs92_v202601_elast_country_hs4_gamma_v_refresh.csv`, `stage2b/baci_hs92_v202601_elast_country_hs4_sigma_track.csv`, `stage2b/baci_hs92_v202601_elast_country_hs4_sigma_by_product.csv` | the run |
| `product/baci_hs92_v202601_elast_hs4_product_summary.csv`, `product/baci_hs92_v202601_elast_hs4_product_supply_for_comparison.csv` | `analysis/product_summary.R` from the main table and its supply file |
| `stage1/baci_hs92_v202601_elast_country_hs4_feenstra_sigma.parquet`, `stage2a/baci_hs92_v202601_elast_regional_hs4_fixed_sigma.parquet`, `stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.parquet`, `stage2b/baci_hs92_v202601_elast_country_hs4_supply_for_comparison.parquet`, `product/baci_hs92_v202601_elast_hs4_product_summary.parquet`, `product/baci_hs92_v202601_elast_hs4_product_supply_for_comparison.parquet` | `scripts/export_parquet.R`, copies of the files above |
| `validation/liml_validation_tier1a.csv`, `validation/liml_validation_tier1b.csv` | `Rscript validation/capture_liml_validation.R` (simulated; 5 minutes) |
| `validation/se_calibration_mc_summary.csv`, `validation/se_calibration_mc_per_param.csv` | `Rscript validation/monte_carlo_se.R` (simulated; a minute) |
| `validation/bootstrap_se_summary.csv`, `validation/bootstrap_se_cells.csv` | `Rscript validation/bootstrap_se.R --cache RAW --stage1 data/derived/stage1/baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds --n-cells 750 --B 399 --step2-vce kclass --sigma-cap 50 --ncores 62` (15 minutes with 62 cores) |

The six validation files are written to `docs/methodology`, where the committed copies
are. In [`data/manifest.csv`](../data/manifest.csv) the column `pillar` says what a file is: 1 the
estimation, 2 simulations of the first stage, 3 checks of standard errors.

## 3. The records

A record's script writes over the committed files. `git diff` then shows what moved, and
`git restore results docs` brings the committed ones back. Shorter:
`Rscript scripts/compare_record.R results/NAME.json` lists the numbers that are more than
0.1% away, and leaves out dates and paths.

The rules by which a measurement is read were fixed before its numbers. They are in the
script's header or in [`measurement_log.md`](measurement_log.md).

README, codebook and record of limitations name the record beside most numbers. Where they do not,
the numbers come from these:

| In the README | Records |
|---|---|
| *What each number is* | `stage2b_summary`; on γ `price_response_census_v0161` and `exporter_supply_census_v0161`, on σ `sigma_exporter_prices_census_v0170` |
| *Overview* | `stage2b_summary`, `stage1_summary`, `known_truth_release`, `known_truth_sigma_level` |
| *A worked example* | `stage2b_summary`, `stage1_summary`, `product_summary_census`, `product_window_census`, `sigma_cepii_check`, `sigma_exporter_prices_census_v0170`, `sigma_line_census_v0170`, `sigma_product_census_0180`, `sigma_fallback_hierarchy_census_v0170` |
| *The supply file* | `stage2b_summary`, `stage2_shrinkage_census_v0170`, `elasticities_census_v0170`, `price_response_census_v0161`, `country_table_split` |
| *Methodology* | `stage2_dgp_summary` |
| *Known limitations* | `stage1_summary`, `stage2b_summary`, `pillar2_summary`, `stage2_shrinkage_census_v0170`, `stage2_reliability_v0160_cfg`, `sigma_cepii_check` |
| the record of limitations | `stage1_summary`, `stage2b_summary`, `pillar2_summary`, `pillar3_summary`, `bootstrap_se_summary`, `stage2_shrinkage_census_v0170`, `sigma_update_sensitivity_census_v0160`, `sigma_update_sensitivity_census`, `refresh_damp_census`, `refresh_sticky_census`, `ridge_tau2_eb`, `known_truth_eb` |
| the codebook | `stage1_summary`, `stage2b_summary`, `product_summary_census`, `product_window_census`, `country_table_split`, `elasticities_census_v0170`, `price_response_census_v0161`, `stage2_shrinkage_census_v0170`, `tail_trim_census_v0170`, `sigma_exporter_prices_census_v0170`, `sigma_product_census_0180`, `sigma_cepii_check`, `sigma_fallback_hierarchy_census_v0170`, `sigma_update_sensitivity_census_0181`, `sigma_update_sensitivity_census_v0160`, `known_truth_release`, `known_truth_sigma_level` |

### 3.1 From the published files

Minutes, on any computer.

| Record | Command |
|---|---|
| `elasticities_census_v0170`, `tail_trim_census_v0170`, `stage2_shrinkage_census_v0170`, `stage2b_convergence_census_v0170`, `sigma_fallback_hierarchy_census_v0170`, `pole_na_se_census_v0170`, `pole_na_se_census_v0170_cells`, `stage2a_handoff_census_v0170` | `Rscript scripts/refresh_table_censuses.R` |
| `stage1_summary`, `stage2b_summary`, `pillar2_summary`, `pillar3_summary`, `bootstrap_se_summary` | `Rscript analysis/master.R`; the second pair of names is from an early plan of the paper: the first stage, and the standard errors, where the truth is known |
| `optimal_tariff_at_prices_v0170` | `Rscript analysis/optimal_tariff_at_prices.R` |
| `product_summary_census` | `Rscript analysis/product_summary.R --carry-reproducibility`; whether products come back in other years is measured in 3.4 |
| `sigma_update_sensitivity_census_v0160` | `Rscript analysis/sigma_update_sensitivity_census.R --run data/derived/stage2b --json results/sigma_update_sensitivity_census_v0160.json --md docs/results/sigma_update_sensitivity_census_v0160.md` |
| `sigma_order_own` | `Rscript analysis/sigma_order_own.R`, from two other records |
| `stage2_fallback_census_v0170` | `Rscript analysis/stage2_fallback_census.R --csv ../te_run/baci_hs92_v202601_elast_country_hs4_stage2_fallbacks_pass9.csv --stage2b data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds --label universe --out results/stage2_fallback_census_v0170.json --md docs/results/stage2_fallback_census_v0170.md`; the list of restarts is not published, it comes with the run of section 2 |

Three records compare with an earlier release. Its files go into a folder of their own; for
v0.15.0:

```
Rscript scripts/download_outputs.R --release v0.15.0 --dir ../te_v0.15.0
```

| Record | Command |
|---|---|
| `stage2_shrinkage_census_v0150` | `Rscript analysis/stage2_shrinkage_census.R --stage2b ../te_v0.15.0/data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds --stage2a ../te_v0.15.0/data/derived/stage2a/baci_hs92_v202601_elast_regional_hs4_fixed_sigma.rds --shrink-wt-def half --out results/stage2_shrinkage_census_v0150.json --md docs/results/stage2_shrinkage_census_v0150.md` |
| `release_preview_v0160` | `Rscript analysis/release_preview.R --published ../te_v0.15.0/data/derived/stage2b --a ../te_v0.16.0/data/derived/stage2b --b ../te_v0.16.0/data/derived/stage2b --csv docs/results/release_preview_v0160.csv --md ../te_files/release_preview.md`; two of its columns are used, the products' σ in v0.15.0 and in v0.16.0, and those of `--b` are another way to release that was not taken |
| `country_table_split` | `Rscript scripts/split_supply_side.R --in ../te_v0.16.1/data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds --out ../te_files/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds --from v0.16.1` |

### 3.2 Simulations

No data at all: the panels are drawn with fixed seeds, the truth is known, and the
question is what the pipeline or a measurement makes of them. The scripts make what is
missing in their folder and read what is there. Times are for one core.

| Record | Command | Time |
|---|---|---|
| `stage2_dgp_summary` | `Rscript validation/stage2_structural_dgp.R` | 1 minute |
| `pole_rule_accuracy` | `Rscript validation/pole_rule_accuracy.R` | 3 minutes |
| `known_truth_release` | `Rscript validation/known_truth_release.R --out ../te_sim/target --run`; its rows on v0.15.0's settings are read from the runs of `known_truth_sigma_target` in the same folder | 1½ hours |
| `known_truth_sigma_second_update` | `Rscript validation/known_truth_sigma_second_update.R --out ../te_sim/target --run`; BACI's own two levels beside it come from a run of 3.4, with `--baci-run ../te_2pct/full` | 2 hours |
| `known_truth_sigma_target` | `Rscript validation/known_truth_sigma_target.R --out ../te_sim/target --run --flat ../te_sim/ranking`, after `known_truth_product_ranking` | 2½ hours |
| `known_truth_stage2_search` | `Rscript validation/known_truth_stage2_search.R --out ../te_sim/target --run`, after the one above | 1 hour |
| `known_truth_flat_supply` | `Rscript validation/known_truth_flat_supply.R --out ../te_sim/flat --run` | 2 hours |
| `known_truth_sigma_level` | `Rscript validation/known_truth_sigma_level.R --out ../te_sim/level --run` | 1 hour |
| `known_truth_long_run` | `Rscript validation/known_truth_long_run.R --out ../te_sim/level --run`, after the one above | 2 hours |
| `known_truth_shock_variances` | `Rscript validation/known_truth_shock_variances.R --out ../te_sim/shock --run` | 1 hour |
| `known_truth_price_response` | `Rscript validation/known_truth_price_response.R --out ../te_sim/price --run` | ¼ hour |
| `known_truth_exporter_supply` | `Rscript validation/known_truth_exporter_supply.R --out ../te_sim/exporter --run` | 1¼ hours |
| `known_truth_order_size` | `Rscript validation/known_truth_order_size.R --out ../te_sim/orders --run` | ¼ hour |
| `known_truth_direct_supply` | `Rscript validation/known_truth_direct_supply.R --out ../te_sim/direct --run` | 1½ hours |
| `known_truth_sigma_pooled` | `Rscript validation/known_truth_sigma_pooled.R --out ../te_sim/pooled --run` | 1½ hours |
| `known_truth_uv_noise` | `Rscript validation/known_truth_uv_noise.R --out ../te_sim/noise` | 3 hours |
| `known_truth_uv_noise_good_importer` | `Rscript validation/known_truth_uv_noise.R --out ../te_sim/noise --structure good_importer --scales 3` | 1½ hours |
| `known_truth_uv_noise_gaps` | `Rscript validation/known_truth_uv_noise.R --out ../te_sim/noise --scales 3 --noise 0.1 --gap-share 0.33` | ½ hour |
| `known_truth_product_ranking` | `Rscript validation/known_truth_product_ranking.R --out ../te_sim/ranking` | 5 hours |
| `known_truth_ridge_weight` | `Rscript validation/known_truth_ridge_weight.R --worlds ../te_sim/ranking,../te_sim/noise --run --run-prior`, after the four above | 5 hours |
| `known_truth_sigma_by_product` | `Rscript validation/known_truth_sigma_by_product.R --worlds ../te_sim/ranking,../te_sim/noise`, after them | seconds |
| `known_truth_sigma_track` | `Rscript validation/known_truth_sigma_track.R --worlds ../te_sim/ranking,../te_sim/noise --run-sigma`, after them | 1½ hours |
| `known_truth_eq11`, `known_truth_eq11_arms_by_world` | `Rscript validation/known_truth_eq11_worlds.R --out ../te_sim/eq11`, `Rscript validation/known_truth_eq11_shares.R`, `Rscript validation/known_truth_eq11_price_index.R` and `Rscript validation/known_truth_stage1_heterogeneity.R --out ../te_sim/het`; for single panels `validation/known_truth_sigma_update.R` and `validation/known_truth_stage2_arms.R`, whose headers have the calls. The record says which section comes from which | 3 hours |

### 3.3 From BACI, with nothing estimated

| Record | Command | Time |
|---|---|---|
| `price_response_census_v0161` | `Rscript analysis/price_response_census.R --raw RAW` | 20 minutes |
| `exporter_supply_census_v0161` | `Rscript analysis/exporter_supply_census.R --raw RAW` | 15 minutes |
| `sigma_exporter_prices_census_v0170` | `Rscript analysis/sigma_exporter_prices_census.R --raw RAW` | 10 minutes |
| `sigma_line_census_v0170` | `Rscript analysis/sigma_line_census.R --data ../BACI_HS92_V202601` | 7 minutes |
| `demand_by_year` | `Rscript scripts/demand_by_year.R --raw RAW --out ../te_by_year` | 5 minutes |
| `moment_window_census` | `Rscript analysis/moment_window_census.R --data ../BACI_HS92_V202601 --raw-cache RAW --table ../te_v0.15.0/data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds`, with v0.15.0's files as in 3.1 | 52 minutes |
| `unit_value_error_by_trim` | `Rscript analysis/moment_window_census.R --raw-cache RAW --by-trim --product-sample 0.1` | 10 minutes |
| `unit_value_error_by_product` | `Rscript analysis/unit_value_error_by_product.R --raw-cache RAW` | 10 minutes |
| `tariff_weight_census` | `Rscript analysis/tariff_weight_census.R --raw-cache RAW --stage2b ../te_v0.11.2/data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds`, with v0.11.2's files as in 3.1 | 8 minutes |
| `sigma_uv_trim_sensitivity_cap50_t3`, `sigma_uv_trim_sensitivity_cap50_t2`, `sigma_uv_trim_sensitivity_cap50_t15` | `Rscript analysis/sigma_uv_trim_sensitivity.R --cache RAW --thresholds 3,2,1.5 --sigma-cap 50 --out-prefix results/sigma_uv_trim_sensitivity_cap50 --md-prefix docs/results/sigma_uv_trim_sensitivity_cap50`; Stage 1 again on 3% of the cells | 1 hour |

The first three also read the published files, and state the release that they were set
beside. Where that is v0.16.1, the γ are those of v0.17.0's supply file.

### 3.4 From runs on 2% of the products

Whether something comes back in other years can only be seen by estimating it twice. That
is done on 25 of the 1,240 products, drawn with a fixed seed: once on all years, once
each on odd and on even years, and on 1995–2009 and 2010–2024. One command makes the
runs, in 1½ hours with 10 cores, reads them and compares with the committed records:

```
Rscript scripts/subsample_runs.R --data ../BACI_HS92_V202601 --out ../te_2pct --ncores 10
```

| Record | What is read |
|---|---|
| `product_window_census` | whether products' σ, γ and tariffs come back in the other period; the same for odd and even years goes into `product_summary_census` (3.1) |
| `stage2_reliability_v0160_cfg` | whether the differences between a cell's exporters do |
| `sigma_product_census_0180` | whether σ differs by product, and K |
| `sigma_update_sensitivity_census_0181` | how σ moves with the unit-value rule |
| `sigma_window_census_v0110`, `sigma_eb_period_census_v0110` | whether Stage 1's σ comes back in the other period |

These start from the same runs, or from one or two more like them:

| Record | Command |
|---|---|
| `direct_supply_trial` | `Rscript analysis/direct_supply_trial.R --early ../te_2pct/early --late ../te_2pct/late --raw RAW` |
| `known_truth_routing` | `Rscript validation/known_truth_routing.R --worlds ../te_sim/stage2 --stage1 data/derived/stage1/baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds`, on the 18 panels of 3.6 |
| `routing_ab` | `Rscript validation/routing_ab.R --worlds ../te_sim/stage2 --early ../te_2pct/early/baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds --late ../te_2pct/late/baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds --stage1 data/derived/stage1/baci_hs92_v202601_elast_country_hs4_feenstra_sigma.rds`, on the same panels |
| `reference_rule_census` | two runs like `early` and `late` with `--stage 1 --stage1-reference-rule stable`, then `Rscript analysis/reference_rule_census.R --levels-early … --levels-late … --stable-early … --stable-late …`, each a Stage-1 table |
| `stage1_prior_census` | `Rscript scripts/run_estimation.R --stage 1 --data ../BACI_HS92_V202601 --out-dir ../te_30pct --product-sample 0.3 --stage1-moment-window 3`, then `Rscript analysis/stage1_prior_census.R --arm ../te_30pct` |
| `stage2_search_census` | from the Stages 1 and 2a of `full`, two runs with `--stage 2b --stage2-gamma-v-refresh 0 --stage2-sigma-update off`, one of them with `--stage2-gradient numeric`; then `Rscript analysis/stage2_search_census.R --old … --new …` |

### 3.5 With files of others

| Record | Command |
|---|---|
| `sigma_order_census` | `Rscript analysis/sigma_order_census.R --cepii final_tariff_HS4.dta --concordance ../concordance` |
| `sigma_cepii_check` | `Rscript analysis/sigma_cepii_check.R --cepii final_tariff_HS4.dta --table ../te_v0.16.0/data/derived/stage2b/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds --published ../te_v0.15.0/data/derived/stage2b` |

`final_tariff_HS4.dta` holds the elasticities of Fontagné, Guimbard and Orefice (2022) by
HS4 heading, from the authors'
[page](https://sites.google.com/view/product-level-trade-elasticity) ("Dataset HS 4-digit
classification"). `../concordance` is a clone of the R package that carries Rauch's
classes: `git clone https://github.com/insongkim/concordance ../concordance`.

### 3.6 With the code of an earlier release

Some choices were settled under earlier settings, and README and record of limitations
still give the numbers. The record says when and at which revision; revisions from before
2026-12-30 are translated by [`commit_map.csv`](commit_map.csv). Take the code as it was
(`git worktree add ../te_old REVISION`), restore its packages there, and run it there on
the same BACI. "2%" stands for `--product-sample 0.02 --product-seed 20260926`, "halves"
for two runs, with `--t-parity odd` and `--t-parity even`. The Stages 1 and 2a of the
release that came before, fetched as in 3.1, are put into the runs' folders, and Stage 2b
alone is run (`--stage 2b`), where nothing else is said. A copy of `RAW` goes there as well:
without one the older code reads all of BACI at once, for which a PC's memory hardly does.

| Record | Code | Runs |
|---|---|---|
| `stage2_reliability_v091_subsample` | `3e6909d` | 2%, halves, `--stage2-gamma-v-passes 1`, on v0.9.1: without a flag; `--bw-lag raw`; `--exporter-weight bw_sum`; both |
| `stage2_reliability_v091_pole` | `ba6b0e5` | the same without a flag, and with `--stage2-sigma-pole-rule fallback --stage2-sigma-pole-se` 0.5, 1, 2 and 2.5 |
| `stage2_reliability_m_lambda`, `stage2_reliability_m_reference` | `034c1bf` | 2%, halves, `--stage2-gamma-v-passes 1 --stage2-trim-action drop`, on v0.10.0: without a flag; `--shrinkage-lambda` 0.03 and 0.3; `--stage2-reference-rule periods_stable` and `value`, for which Stage 2a is run again as well |
| `stage2_reliability_m_expval` | `400ca53` | as for the reference rule: without a flag, and with `--stage2-export-moment value` |
| `window_drift_census_v0110` | `c7a58f1` | 2%, on v0.11.0: halves, and the periods 1995–2009 and 2010–2024 by `--minyear` and `--maxyear`; then `analysis/window_drift_census.R` |
| `known_truth_stage2` | `b9dfc41` | `Rscript validation/known_truth_stage2.R --out ../te_sim/stage2` (½ hour) |
| `known_truth_structured` | `2e3255c` | `Rscript validation/known_truth_stage2.R --out ../te_sim/stage2 --structures good,good_importer` (¾ hour); with the 6 panels before, these 12 are the 18 of 3.4 |
| `known_truth_ridge` | `f4c7352` | `Rscript validation/known_truth_stage2.R --out ../te_sim/ridge --structures good_importer --arms shipped,ridge_t002,ridge_t01,ridge_t05` (¾ hour) |
| `known_truth_eb` | `b7025b8` | the same with `--arms shipped,half_a_t1,half_b_t1` (½ hour) |
| `ridge_tau2_eb`, `ridge_tau2_check`, `ridge_tariff_check` | `e7c6880` | 2%, on v0.11.1, `--t-parity block-a` and `block-b`: with `--stage2-ridge-scale cell --stage2-ridge-tau2 1` for the first; without a flag and at the τ² it gives for the others; then `analysis/ridge_tau2_eb.R` with `--mode estimate`, `check` and `tariff` |
| `stage2_reliability_ship` | `6326aab` | 2%, on v0.11.4, halves: without a flag and with `--stage2-sigma-update off` |
| `sigma_update_sensitivity_census` | `9600614` | 2%, on v0.12.1, all years: `--stage2-sigma-profile both --stage2-gamma-v-refresh 1 --stage2-sigma-update-trim-grid 1.5,2,3,off` |
| `sigma_update_sensitivity_census_v0130` | `89a3958` | all products, so the large machine: the last two of these flags |
| `refresh_damp_census`, `refresh_sticky_census` | `c6ac99e`, `9f74ca1` | 2%, on v0.13.0, halves and periods: without a flag; `--stage2-gamma-v-refresh-damp 0.5`; `--stage2-gamma-v-refresh-sticky` |

The split halves are read by `analysis/stage2_reliability.R --runs runs.csv --stage2a FILE`,
`runs.csv` with the columns `config,split,path`: a name, `A` or `B`, and the run's table.

### 3.7 The records on BACI a second time

```
Rscript scripts/second_run.R --data ../BACI_HS92_V202601 --out ../te_second --ncores 10 --cepii final_tariff_HS4.dta --concordance ../concordance
```

This starts from BACI's yearly files and the published files. It makes again the records from BACI that
README, card, codebook and the paper's exhibits quote, and the estimates of 25 products (section 2), and
says of each how far it is from the committed one. The last two files are those of 3.5; without them
`sigma_order_census` is left out. It takes 3¼ hours with 10 cores and can be stopped and started.

Not among them are what was measured under earlier settings (3.6), what only the record of limitations
mentions, and two records that need the tables of earlier releases: `country_table_split`, and
`sigma_cepii_check`, whose correlation is in `sigma_order_census` as well.

<!-- second run, entry: written by scripts/second_run.R -->

| Record | What it says |
|---|---|
| `second_run` | how far each record came out from the committed one |
| `products_again` | the same for the published rows of 25 products |

<!-- end of the entry -->

## 4. Does it come out the same?

Simulated numbers do, from one system to the next, or nearly. On 2026-12-30 and 31 these were
made again on Linux with the current code and set beside the committed ones, made on Windows:

| Made again | Result |
|---|---|
| `stage2_dgp_summary` | all 119 values agree |
| `pole_rule_accuracy` | all 522 values agree |
| `known_truth_release`, all nine runs of the pipeline | all 216 values agree, to eight digits |
| the four files of the standard-error simulations under `validation/` | 884 of 887 values agree; three shares of covered intervals moved by less than 0.01, because two of 200 replications have a standard error on one system only |

"Agree" means within 0.1%. Of the real data, the raw cache was set beside BACI's 30 yearly files
on the same day, on the author's PC (`scripts/check_raw_cache.R`): it is what they give, all
113,781,209 rows. The full estimation was last run on 2026-12-26: it takes the large machine.
The way from yearly files in BACI's layout to the published files is run on synthetic data by
the test suite (`tests/testthat/test-runner-e2e-smoke.R`).

<!-- second run: written by scripts/second_run.R -->

On BACI 27 of 28 records came out the same; the table says what moved in the other, and why. From 2026-12-31 to 2027-01-01 these were made again on the author's PC ([`results/second_run.md`](results/second_run.md)):

| Made again | Result |
|---|---|
| published rows of 25 products, from BACI's yearly files | as published: 25 products, 862,533 values in 9 columns of the four tables; 98.66% within 0.1%, all but a few within 1% |
| `price_response_census_v0161` | 22 of 6,988 values moved by more than 0.1%. All of them are in its part on single products. The committed record had been made before its script left products with fewer than ten importers out there; the one made now has taken its place. What the documents and tables quote from that part stays the same at the digits given |
| `exporter_supply_census_v0161` | all 5,313 values agree |
| `sigma_exporter_prices_census_v0170` | all 15,140 values agree |
| `sigma_line_census_v0170` | all 25,175 values agree |
| `demand_by_year` | all 469 values agree |
| `elasticities_census_v0170` | all 79 values agree |
| `tail_trim_census_v0170` | all 36 values agree |
| `stage2_shrinkage_census_v0170` | all 162 values agree |
| `stage2b_convergence_census_v0170` | all 31 values agree |
| `sigma_fallback_hierarchy_census_v0170` | all 51 values agree |
| `pole_na_se_census_v0170` | all 28 values agree |
| `stage2a_handoff_census_v0170` | all 19 values agree |
| `stage1_summary` | all 76 values agree |
| `stage2b_summary` | all 137 values agree |
| `pillar2_summary` | all 277 values agree |
| `pillar3_summary` | all 195 values agree |
| `bootstrap_se_summary` | all 39 values agree |
| `sigma_update_sensitivity_census_v0160` | all 89 values agree |
| `optimal_tariff_at_prices_v0170` | all 35 values agree |
| `sigma_order_own` | all 25 values agree |
| `sigma_order_census` | all 90 values agree |
| `product_window_census` | all 25 values agree, within 1% |
| `product_summary_census` | all 50 values agree, within 1% |
| `stage2_reliability_v0160_cfg` | all 17 values agree, within 1% |
| `sigma_product_census_0180` | all 167 values agree, within 1% |
| `sigma_update_sensitivity_census_0181` | all 131 values agree, within 1% |
| `sigma_window_census_v0110` | all 32 values agree, within 1% |
| `sigma_eb_period_census_v0110` | all 34 values agree, within 1% |

<!-- end of the second run -->

## 5. What is not here

- **Records of earlier releases and of closed trials.** Until v0.17.0 this repository kept
  every record that a later one had superseded, comparisons between runs, and copies of
  results by date. They are out of the current version, because README and record of
  limitations no longer rest on them. They are not lost:
  `git show v0.17.0:docs/results/NAME.md` prints one. Where a comment in the code, a record,
  the methodology notes, [`releases.md`](releases.md), the dataset card or `measurement_log.md`
  name a record or a file that is not here, it is there, and so are the settings it was made with.
- **The author's own storage.** Notes on earlier sessions name folders on S3 or on a computer
  (`rc/…`, `te_…`). They held copies of what the commands above make, and nothing is needed from them.
- **Numbers from the literature.** They are cited where they stand. Those of the study of
  tariffs, which README, card and record quote, are in `R/tariff_study.R`, and those of the
  studies of import prices, which the record and the paper's Tables 7 and 8 quote, in
  `R/price_studies.R`, each with its table and page.
