# The method on other data

For estimating elasticities from another edition of BACI, from other years or from trade data of
your own, and for checking elasticities that you have from somewhere else. What the estimation does,
equation by equation: [`methodology/estimator.md`](methodology/estimator.md).

**Plan for the check in section 4 from the start.** On BACI the supply curves of this method came
out about 100 times as steep as prices show, and nothing in the estimation itself gives that away:
it converges, the standard errors are small, and where the true supply is flat it still returns steep
curves. The check needs the same trade data and no estimator. If supply is all you want to know,
start with the check.

All commands are for the repository's root and work in PowerShell as in a Unix shell.
[`replication.md`](replication.md), section 1, says what has to be installed.

## 1. The data

One CSV file per year, in a folder of its own, laid out and named like BACI's:

| Column | |
|---|---|
| `t` | year |
| `i`, `j` | exporter, importer: whole numbers |
| `k` | product: HS6 code, with or without the leading zero |
| `v` | value, in thousand dollars |
| `q` | quantity, in tons or any other unit that stays the same for a product |

- **BACI in another edition of the HS** works as it comes. The edition decides the first year: 1995
  for HS92, 2002 for HS02, 2012 for HS12, 2017 for HS17; HS22, which starts in 2022, is too short.
  Leave the folder its name (`BACI_HS02_V202601`): the names of all files that are made start with it.
- **Other sources** have to be brought into this layout. Stage 2a groups the countries of BACI's code
  list into the regions of `R/region_map.R`; a code that is not there goes into a group "other".
- **Years.** A flow has to be there four years in a row to count in Stage 2, because a yearly change
  is multiplied by the three-year change around it. With BACI's 30 years three in ten of the pairs
  that ever trade get a γ of their own. `--minyear` and `--maxyear` cut the period; without
  `--minyear` it starts in 1995.
- **Quantities.** A flow without one is left out: there is no price without it.

## 2. The estimation

```
Rscript scripts/run_estimation.R --data ../BACI_HS02_V202601 --out-dir ../te_own/run --ncores 10
Rscript scripts/make_data_files.R --run ../te_own/run --out ../te_own/files
```

The first command estimates; the second makes the files that are published here from the run: the
main table, its supply file, the tables of Stages 1 and 2a, and the table by product.

All of BACI takes a machine with 512 GB of memory and 64 cores 1 to 1½ hours, and a PC does not hold
it. On a PC take part of the products: `--product-sample 0.02` draws 2% of them, always the same ones
for the same `--product-seed`. `--agg-level hs6` estimates HS6 lines in place of headings; that is
four times as many products with less trade in each, and on BACI it is not settled that the lines of
a heading differ in σ at all
([`results/sigma_line_census_v0170.md`](results/sigma_line_census_v0170.md)).

## 3. What was set on BACI

Everything is in the tables of `estimator.md`, section 9. Three numbers were set on BACI's HS4 panel
and are only a starting point elsewhere.

**How far a product's σ is its own** (`--stage2-sigma-product-k`, 5.3): the number of importers at
which the product's own σ and the common level count alike. Estimate twice, on two halves of the years,
and stop at σ; for BACI in HS02, 2002 to 2024:

```
Rscript scripts/run_estimation.R --data ../BACI_HS02_V202601 --out-dir ../te_own/early --maxyear 2012 --stage2-sigma-only --product-sample 0.02
Rscript scripts/run_estimation.R --data ../BACI_HS02_V202601 --out-dir ../te_own/late --minyear 2013 --stage2-sigma-only --product-sample 0.02
Rscript analysis/sigma_product_census.R --early ../te_own/early --late ../te_own/late --json ../te_own/k.json --md ../te_own/k.md
```

Two percent of the products are enough for this one, and were behind BACI's 5.3. The last command
also says whether products differ in σ at all. If it says `ONE NUMBER`, give all products the
common level with `--stage2-sigma-publish passes`.

**How hard γ is pulled toward its product's value** (`--shrinkage-lambda`, 0.017, and
`--stage2a-lambda`, half of it). No rule finds it. `gamma_shrink_wt` in the supply file says for every
γ how much of it is the product's value, 0 to 1; the median on BACI is 0.93. Estimate again with
half and with twice the number, and see what of your result changes.

**What counts as an error in a unit value** (`uv_outlier_threshold` in `R/build_config.R`, 2: a factor
of 7.4 from one year to the next). This one was taken over from the literature. σ rises when more is
cut off; `--stage2-sigma-update-trim-grid 1.5,2,3,off` solves it at four limits at the end of a run
and changes nothing else.

## 4. The check against prices and sales

It works for any table of elasticities: from this pipeline, from another method, or published ones.

```
Rscript analysis/check_elasticities.R --elasticities TABLE --data ../BACI_HS02_V202601 --out ../te_own/check
```

`TABLE` is an `.rds`, `.csv` or `.parquet` file with a column `good` and `gamma`, `sigma` or both.
After a run of this pipeline take the run's own table, `…_country_hs4_fixed_sigma.rds`, which has both,
and give `--raw` with the run's `…_raw_cache.rds` in place of `--data`. Other names of columns, tables
by region, HS6: the script's header says how.

It writes `check.md` with two answers.

- **Supply.** By how much an exporter's average price rises when its market buys 1% more from it (by value), and
  by how much it should by the table. The first number does not rest on γ, σ or the assumption that
  demand and cost shocks are unrelated. It is about average prices, which are what the method works
  on, too. What a single supplier's costs do can be hidden behind them where larger orders cost less
  ([`methodology/stage2_country.md`](methodology/stage2_country.md), "Behind a flat average price").
- **σ.** How much less an exporter sells of a product when all its other products get dearer, against
  the table's σ, over 1, 3, 5 and 10 years; and whether the products that the table puts highest are
  the highest.

How far to trust the check: on simulated trade with known elasticities it finds the slope of supply
to within 0.02, or up to 0.08 too high where one curve serves all of an exporter's markets
([`results/known_truth_price_response.md`](results/known_truth_price_response.md)). σ it finds
where σ is low or middling; where it is high it comes out too high
([`results/known_truth_sigma_level.md`](results/known_truth_sigma_level.md)). It needs many products
and exporters: on a few dozen products the intervals are too wide to tell anything about σ. Over all of
BACI it takes 40 minutes for supply and 17 for σ, on a PC.

## 5. An example that runs in two minutes

Simulated trade of 8 products between 15 countries, with elasticities that are known because they
were put in:

```
Rscript validation/synthetic_baci.R --out ../te_try --goods 8 --years 2005:2024 --shock-scale 3 --good-sd 0.7
Rscript scripts/run_estimation.R --data ../te_try/BACI_HS92_V202601 --out-dir ../te_try/run --ncores 2
Rscript scripts/make_data_files.R --run ../te_try/run --out ../te_try/files
Rscript analysis/check_elasticities.R --elasticities ../te_try/run/baci_hs92_v202601_elast_country_hs4_fixed_sigma.rds --raw ../te_try/run/baci_hs92_v202601_elast_country_hs4_raw_cache.rds --out ../te_try/check --min-other-flows 20
```

The check calls the supply curves in line with prices here, because the simulated trade keeps the
method's assumption that demand and cost shocks are unrelated. The true values are in
`../te_try/truth.rds`: `sigma` by importer and product, `gamma` by importer, exporter and product
(columns `sigma_true` and `gamma_true`).
`validation/synthetic_baci.R` has more settings, among them related shocks and errors in quantities,
to try the method on data like yours.

## 6. What to report

- the version of this code (tag or commit) and every setting that is not the default;
- which editions and years of which data, and how many flows had no quantity;
- the check of section 4 beside the estimates;
- for differences between importers, exporters or products: whether they come back when the
  estimation is repeated on other years.
