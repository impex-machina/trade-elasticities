# scripts/

What a user runs, then what the repository needs for itself. Every script says in its header what it
reads, what it writes and how it is called.

## To get, make and check the numbers

| Script | What it does |
|---|---|
| `download_outputs.R` | fetches the published files of the current release, or of an earlier one, and checks them against `data/manifest.csv` |
| `run_estimation.R` | the estimation, from BACI's yearly files to the country table; the release's settings are the defaults |
| `make_data_files.R` | from such a run to the published files, with the next two and `analysis/product_summary.R`; says how far each is from the published one |
| `split_supply_side.R` | a run's country table in two: the main table and the supply file |
| `export_parquet.R` | the Parquet copies |
| `check_products.R` | the published estimates of some products, made again on a PC from BACI's yearly files |
| `subsample_runs.R` | the runs on 2% of the products, and the records made from them |
| `second_run.R` | the records on BACI a second time, each beside the committed one |
| `refresh_table_censuses.R` | the records that need only the published files |
| `demand_by_year.R` | the demand elasticity an exporter faces, for every year |
| `check_raw_cache.R` | is a raw cache what BACI's yearly files give? |
| `compare_record.R` | does a record made again say the same as the committed one? |

[`docs/replication.md`](../docs/replication.md) has the commands in order, with what each needs and how
long it takes; for other trade data see [`docs/own_data.md`](../docs/own_data.md).

## For the repository itself

| Script | What it does |
|---|---|
| `build_readme.R` | writes `README.md`, `docs/codebook.md` and `docs/known_limitations_record.md` from their templates and `results/*.json` |
| `check_private.R` | keeps home folders and other private details out of what is committed |
| `hooks/pre-commit`, `hooks/commit-msg` | run both before a commit; `git config core.hooksPath scripts/hooks` turns them on |

## For a new release of the data

| Script | What it does |
|---|---|
| `register_manifest_file.R` | a new file into `data/manifest.csv` |
| `rehash_manifest.R` | the manifest's checksums from the files |
| `pin_manifest_revision.R` | the manifest's addresses to the release's tag |
| `hf_upload_release.py` | the files to Hugging Face, all in one commit or none |
| `hf_tag_release.py` | the release's tag there, and the dataset card |
| [`box/`](box/README.md) | a full estimation on a rented machine |

## Upgrades of earlier releases

Each of these changed a finished table without estimating anything again. The estimation has done all of
it by itself since, so none is needed for the current numbers; they show how the tables of those
releases were made.

| Script | Release |
|---|---|
| `add_elasticities.R` | v0.16.1: the elasticities under plain names |
| `apply_sigma_track.R` | a trial before v0.16.0: the σ of one run beside the γ of another |
| `rebuild_stage2b_summary.R` | v0.11.4: the summary files |
| `add_opt_tariff_total.R` | v0.11.3: tariffs weighted by total trade |
| `build_export_totals.R` | v0.10.2: exporters' totals from all flows, for a trial; the option it feeds is off |
| `add_sigma_source.R` | v0.10.1: where each σ comes from |
| `add_gamma_v_resid.R`, `add_trim_flags.R` | v0.10.0: how far the last pass moved a γ, and which γ are extreme |
| `apply_sigma_edge_se_rule.R` | v0.9.1: no standard error of σ where σ sits on an edge |
| `recompute_opt_tariff.R` | v0.8.3: tariffs over the published rows |
| `patch_stage1_boundary_corner.R`, `patch_stage1_boundary_flags.R`, `patch_stage1_diagnostics.R` | v0.7.0, v0.6.0 and v0.4.1: flags and tests of the first stage |
