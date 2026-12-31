# Writing a paper with this

For a paper *about* these estimates and the method behind them (sections 1 to 5) and for one that
only *uses* the elasticities (section 6). The method on other data has a guide of its own:
[`docs/own_data.md`](../docs/own_data.md).

| Here | |
|---|---|
| [`exhibits.md`](exhibits.md) | all tables and figures on one page, with notes and sources |
| [`exhibits/`](exhibits) | each of them as LaTeX and CSV, figures also as PDF and PNG; [`all.tex`](exhibits/all.tex) puts them into one document |
| [`exhibits.R`](exhibits.R) | makes all of it from the records of this repository, in seconds |
| [`references.bib`](references.bib) | the literature, with identifiers |

```
Rscript paper/exhibits.R
```

needs a clone, R and the packages, and no download. A test makes the files again and compares, so
they are always those of the current records.

## 1. What the evidence supports

| Statement | Exhibits | How firm it is |
|---|---|---|
| The method returns steep supply curves on BACI, and BACI's own prices contradict them: an exporter's average price hardly rises when a market buys more from it. | Tables 2 and 7, Figure 2 | In every sample, over one, three and five years and in both halves of the period (Table A8); read by a rule that was fixed before the numbers. The measurement finds the true slope on simulated trade (Table A2). |
| Other studies that measure average prices find little or no response either. | Table 8 | Five estimates for US tariffs of 2018 to 2025, from −0.03% to 0.11% for 1% more bought, in quantity, none of them told from zero. The method's median is 0.78%, more than twice the steepest number of any study, single suppliers included. |
| The method cannot tell flat supply from steep. Where the true curve is nearly flat, it returns a steep one all the same. | Table 4 | On three simulated panels. The cause is known: demand and cost shocks that go together, which the method rules out. |
| Nor does an exporter have one common curve for all its markets that is anything but nearly flat. | Table 6 | By a rule fixed beforehand. One reading is higher: an exporter's average price rises by 0.135% with 1% more sales, by value, to all markets (Table A8, (b)). By its rule that is unclear, and most of it is something other than such a curve. |
| The level of σ is too high. | Figures 1 and 3, Table A1 | Over three years BACI alone shows it, provided that supply is as flat as prices show. Over ten years BACI alone leaves it open, and changes in tariffs show it. Where the measurement errs on simulated trade, it is upward (Table A3), and no other treatment of unit values brings the estimate down (Table A4). |
| Products differ in σ in the order that the method gives them. | Figure 4, Tables 5 and A7 | Firm for thirds of the products, loose for a single one: rank correlation 0.41 with its own σ measured another way. |
| What sets one importer of a product apart from another, or one exporter in a market from another, does not come back in other years. | Table 5 | On 25 products drawn at random. |
| The code does what the method says. | Tables A5 and A6 | On simulated data that keep the method's assumptions. A test follows the text of [`estimator.md`](../docs/methodology/estimator.md) from yearly values and quantities and arrives at the code's numbers. |

**What not to say.** That supply is perfectly elastic: what raises all exporters' prices at once
does not show in these measurements. That single suppliers have flat supply: BACI has average
prices, and neither orders nor firms (*Other studies of import prices*, below). That a buyer's
optimal tariff is 0.8%: Table 7 is about average prices, and where larger orders cost less the price
at a given order size can say something else. That σ is 1.9, or 2.1: the intervals are wide, and the
number depends on the horizon. That the method fails everywhere: this is BACI, yearly, at HS4. Unit
values are not prices, and what is said about them holds for unit values.

**What is open.** Whether supply is flat, or costs rise and cheaper larger orders offset them: BACI
rules out some such worlds and leaves others (Table A9). Whether the HS6 lines of a heading differ
in σ (Table A7, notes). How the estimates of Soderbery (2018) themselves, made from other data and
years, do in the check against prices;
[`analysis/soderbery2018_published.R`](../analysis/soderbery2018_published.R) fetches them and makes it.
Whether tariffs, exchange rates or monthly customs data would give a supply curve where BACI
gives none. [`docs/measurement_log.md`](../docs/measurement_log.md) has the measurements,
their rules and what was closed.

### Other studies of import prices

Recent papers on what tariffs do to import prices seem to disagree with one another and with the
first row above. Mostly they measure different things. Table 8 puts their numbers on one scale;
[`R/price_studies.R`](../R/price_studies.R) has the table and page of each.

| What is measured | By whom | What it can see |
|---|---|---|
| The average price of a product from a country | Amiti, Redding and Weinstein (2019), Fajgelbaum et al. (2020), Fajgelbaum and Khandelwal (2026), and here | The sum of all that moves it: what sellers charge, how large the orders are, who sells and who buys. Between −0.03 and 0.11 in all of them, and none told from zero. |
| The price at a given order size, and the discount on a larger order | Ganapati and Hottman (2026), from the orders in US import records | Both slopes, 0.12 and −0.28. About half of a change in quantity goes through the size of orders, so on average prices they cancel. |
| One supplier and its buyers | Alviarez et al. (2026), from US import records | A supplier's costs, inferred from what its large and small buyers pay, for relationships that go on and in the short run. New and ended relationships, which an average price includes, are left out. |
| How products differ | Soderbery and Tobias (2026) | Products where the price before duty falls, stays or rises when a tariff comes. On BACI, too, some products slope up and others down (Table A8). Farm goods lean to the first kind there, and food is the steepest group here (Table 6). |

The first row of the evidence does not depend on which of them is right. The method works on average
prices, and there no study comes near its level. What does depend on it is what stands behind a flat
average price. If larger orders cost less everywhere, something of the same size has to work against
it. Costs that all of an exporter's markets share would show on BACI, and do not. Costs that belong
to the one market would not show (Table A9), and Alviarez et al. give a supplier just such a cost
curve. For a buyer that chooses the size of its orders the optimal tariff would then be higher than
Table 7 has it (its notes).

## 2. Where the text of each part is

| Part of a paper | Source |
|---|---|
| Data | [`docs/methodology/estimator.md`](../docs/methodology/estimator.md), section 3; Table 1 |
| The model and the estimator | the same, sections 2 to 8 |
| Settings, for an appendix | the same, section 9 |
| Departures from the published method | the same, section 10 |
| Measuring supply from prices | header of [`analysis/price_response_census.R`](../analysis/price_response_census.R) and of [`analysis/exporter_supply_census.R`](../analysis/exporter_supply_census.R); [`stage2_country.md`](../docs/methodology/stage2_country.md), "The level of γ, seen from outside" and "One supply curve per exporter" |
| Measuring σ from exporters' prices | header of [`analysis/sigma_exporter_prices_census.R`](../analysis/sigma_exporter_prices_census.R); the same notebook, "The level of σ, seen from outside" |
| The rules fixed beforehand | [`docs/measurement_log.md`](../docs/measurement_log.md), (g), (h), (j), (n) and (o) |
| What other studies found | [`R/price_studies.R`](../R/price_studies.R), [`R/tariff_study.R`](../R/tariff_study.R) |
| Simulations | headers of the scripts in [`validation/`](../validation) and their records in [`docs/results/`](../docs/results) |
| Limitations | [`docs/known_limitations_record.md`](../docs/known_limitations_record.md) |

Take numbers in the text from the `.csv` files beside the exhibits or from the records they name,
not from memory: with a new release the exhibits move, and a sentence does not.

## 3. What a journal asks for, and where it is

The list follows the
[Social Science Data Editors' template](https://social-science-data-editors.github.io/template_README/),
which the data editors of the American Economic Association, the *Review of Economic Studies*, the
*Economic Journal* and the *Canadian Journal of Economics* endorse.

| Asked for | Here |
|---|---|
| Data availability statement | section 4, ready to be copied |
| Right to use and to pass on the data | section 4 |
| License of code and of data | MIT ([`LICENSE`](../LICENSE)); CC BY 4.0 for the estimates; what the first stage owes to Grant and Soderbery's package is in the [README](../README.md#license) |
| List of data files | [`docs/replication.md`](../docs/replication.md), section 2; checksums in [`data/manifest.csv`](../data/manifest.csv) |
| Description of variables | [`docs/codebook.md`](../docs/codebook.md), every column of every file |
| Software and versions | [`renv.lock`](../renv.lock); README, *Replication setup* |
| Randomness | none in the estimation; simulations and resampling have fixed seeds, in the scripts |
| Memory, storage, time | `docs/replication.md`, sections 1 to 3 |
| Description of the programs, instructions | `docs/replication.md` |
| List of tables and figures with their programs | [`exhibits.md`](exhibits.md): each names its sources; `docs/replication.md` says how each source is made |
| References for data as well as for literature | [`references.bib`](references.bib) |
| Use of AI | [`docs/ai_use.md`](../docs/ai_use.md): wording for the methods section, for the declaration before the references and for the editor, and what each publisher asks for |
| Archive with a persistent identifier | at submission |

What a data editor will do first is run it on a clean machine. Without BACI that is
`renv::restore()`, `Rscript paper/exhibits.R` and the tests, all of which GitHub does on every
change. With BACI it is `docs/replication.md` from the top. How much of it has been run twice is in
its section 4.

## 4. Data availability statement

> The trade data are BACI of CEPII, HS 1992, release 202601, 1995–2024 (Gaulier and Zignago 2010),
> which anyone can download free of charge from
> https://www.cepii.fr/CEPII/en/bdd_modele/bdd_modele_item.asp?id=37 under the Etalab Open Licence 2.0. They
> are not part of the replication package; CEPII keeps earlier releases. The estimates are public
> under CC BY 4.0 (impex-machina 2026). The elasticities from changes in tariffs are those of Table 3
> in Boehm, Levchenko and Pandalai-Nayar (2023). Two outside measures of the order of products are
> public as well: the elasticities by HS4 heading of Fontagné, Guimbard and Orefice (2022), from the
> authors' page, and the classes of Rauch (1999), from the R package `concordance`. No data are
> confidential, and none had to be bought.

## 5. What a paper on the method still needs

- The published estimates of Soderbery (2018) set beside prices (section 1, *What is open*; an hour).
  It is the first comparison a reader will miss.
- A second look at the working papers of Table 8. Their numbers can have changed since December
  2026, and `R/price_studies.R` says which version was read.
- The releases it rests on: v0.17.0 of the data, and that of the code in
  [`CITATION.cff`](../CITATION.cff). If the code changes for the paper, a new tag.

## 6. Using the elasticities in a paper on something else

**Which number.** `substitution_elasticity` for how readily buyers switch between the exporters of a
product; `demand_elasticity` for what one exporter faces in one market. Both are in the
[main table](https://huggingface.co/datasets/impex-machina/trade-elasticities). Nothing in the supply
file is a measure of supply, market power or optimal tariffs; it is there to compare methods.

**How.** Use them to order products or to sort them into groups. Where the level matters, take it down
first (README, first section, says by how much for your horizon) and show the result at both levels.
Do not read a difference between two importers or two exporters of a product as a difference in
taste: it is a difference in market share.

**What to write.** For instance:

> Elasticities of substitution between the exporters of a product are those of impex-machina (2026,
> release v0.17.0) for 1,240 HS4 headings, estimated from BACI with the method of Soderbery (2018)
> and Grant and Soderbery (2024). We use them to rank products. Their level is higher than what
> exporters' price changes and changes in tariffs show; lowering all of them to the level that
> tariffs show after ten years does not change our results.

The last half-sentence is a check to make, not a phrase to copy: take 1.5 off every σ, not going
below 1, and run it again.

**What to cite:** the dataset with its release, the two papers behind the method, and BACI. All four
are in [`references.bib`](references.bib).
