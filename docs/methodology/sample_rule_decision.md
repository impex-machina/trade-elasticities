# The Stage-1 sample rule: tested, not adopted (2026-09-22; re-run at the shipped σ cap, 2026-10-26)

## Question

Stage 2 drops differenced observations with |Δ ln p| ≥ 2.0 before estimating
γ; Stage 1 estimates σ on the untrimmed cache. Should Stage 1 use the same
sample? The consistency argument says yes — γ is estimated conditional on σ,
so identifying σ on observations the γ stage discards is incoherent. This
note records the test and why the answer is no.

## Evidence

**Universe A/B** (`v072_v080rc_compare_runs.md`; S3 `v080rc_run_20260922/`):
`--stage1-uv-trim 2.0` on the v0.7.2 command line.

| | v0.7.2 (untrimmed) | rc (trim 2.0) |
|---|---|---|
| differenced observations | 80.4M | 72.3M (−10.1%) |
| cells touched (lost ≥ 1 observation) | — | 71.5% |
| untouched cells: σ changed | — | **0** (effect is purely direct) |
| σ median (p25 / p75) | 2.462 (1.58 / 4.90) | 3.731 (2.06 / 7.72) |
| σ at the cap, clean cells | 13.7% | **19.0%** |
| σ-SE coverage / σ-robust rows | 89.8% / 17.6% | 84.2% / 14.9% |
| interior / boundary / Step 2 | 43.3 / 30.5 / 26.2% | 47.8 / 24.6 / 27.6% |
| ω at the cap | 20.6% | 12.3% |
| 2b γ median; γ > 1 | 0.650; 21.4% | 0.419; 7.1% |
| γ-SE ok; γ boundary status | 54.7%; 11.3% | 64.6%; 2.8% |
| opt_tariff median | 0.649 | 0.515 |
| tiers | 3.3 / 70.0 / 0.2 / 26.4 | 3.3 / 70.1 / 0.2 / 26.4 |
| σ coverage churn | — | 18,562 cells gain a σ, 18,463 lose one |
| structural ratios vs Soderbery (0.408 / 0.532 / 0.217) | 0.394 / 0.684 / 0.234 | 0.295 / 0.366 / 0.108 |

**Threshold curve** (same 5,613-cell subsample, seed 20260921, serial;
`docs/results/sigma_uv_trim_sensitivity_{obs,t3,t15}.md`):

| rule | σ median | p25 / p75 | cells identical | signed median Δσ/σ | route changed |
|---|---|---|---|---|---|
| untrimmed | 2.466 | 1.56 / 4.80 | — | — | — |
| \|Δ ln p\| < 3.0 | 3.003 | 1.78 / 5.67 | 14.9% | +2.9% | 39.5% |
| \|Δ ln p\| < 2.0 | 3.636 | 2.06 / 7.40 | 7.0% | +23.8% | 51.0% |
| \|Δ ln p\| < 1.5 | 4.536 | 2.31 / 9.23 | 4.9% | +46.6% | 54.3% |

The subsample's untrimmed median (2.466) matches the universe (2.462); its
2.0 result (3.636) matches the universe rc (3.731) to within the subsample's
noise.

## Reading

σ rises with every tightening and never plateaus: +22%, +47%, +84%. If the
rule were removing a distinct population of mismeasured unit values, σ
would move once and stabilise; instead it tracks the threshold. Feenstra's
estimator identifies σ from the variance of Δ ln p across exporters; any
rule that removes large price movements removes identifying variance,
signal and noise alike, and pushes σ up without limit — at 1.5 a quarter of
cells sat at or near v0.7.2's cap of 10 (at the shipped cap of 50 the upper
quartile at 1.5, 11.2, lies past that old cap). The universe rc shows the same thing
from the other side: the trimmed run pins 19.0% of clean cells at the cap
against 13.7%, and σ-SE coverage and the σ-robust screen fall with it.

The γ stage, by contrast, is healthier under the trim (γ-SE coverage up ten
points, boundary status down from 11.3% to 2.8%), which is why Stage 2
trims and should continue to.

## At the shipped cap (2026-10-26, patch 0145)

The evidence above ran on v0.7.2's Stage 1 at a σ cap of 10; the shipped
Stage 1 has used 50 since v0.9.0. The threshold curve was re-run on the
shipped panel at the shipped cap (`--sigma-cap 50`, seed 20260921) on a 3%
subsample of 8,419 cells. R draws the subsample sequentially, so it contains
the September 2% subsample's 5,613 cells. The untrimmed run reproduces the
published Stage-1 table cell by cell (σ within 1e-6 on all 5,513 cells ok in
both; `--check-shipped`), so it is the shipped estimator on the shipped data
(`docs/results/sigma_uv_trim_sensitivity_cap50_t{3,2,15}.md`).

| rule | σ median, cap 10 (2%) | σ median, cap 50 (3%) | p25 / p75, cap 50 | cells moved > 10% | route changed | σ-SE finite | σ at the cap |
|---|---|---|---|---|---|---|---|
| untrimmed | 2.466 | 2.496 | 1.571 / 5.027 | — | — | 95.0% | 8.2% |
| \|Δ ln p\| < 3.0 | 3.003 | 3.043 | 1.803 / 6.055 | 71.5% | 39.1% | 94.3% | 7.5% |
| \|Δ ln p\| < 2.0 | 3.636 | 3.781 | 2.085 / 8.062 | 85.2% | 50.4% | 92.7% | 8.9% |
| \|Δ ln p\| < 1.5 | 4.536 | 4.720 | 2.372 / 11.154 | 88.4% | 53.9% | 91.1% | 10.6% |

The reading stands, and sharpens. σ rises with every tightening and never
plateaus: +22%, +51%, +89% at the shipped cap, against +22%, +47%, +84% at
10. At 1.5 the upper quartile (11.2) lies past the old cap, so the cap-10
runs were truncating the rise, not creating it. What the cap of 10 did
inflate is the pile-up at the cap: at 50, 8.2% of cells sit at the cap
untrimmed and 10.6% at 1.5, against a quarter at or near 10 in September.
σ-SE coverage falls with each tightening (95.0% → 91.1%). The universe A/B
was not re-run (it is a full Stage-1 run); its cap-10 figures above remain
the record.

## Decision

- The Stage-1 sample stays untrimmed. v0.7.2 remained the current release (2026-09-22); every later release keeps the untrimmed Stage-1 sample.
  No threshold can be defended as "the clean σ", so none is shipped as the
  headline.
- The asymmetry between the stages is a stated design choice: Stage 1
  needs the price variation; Stage 2's moment equations do not lean on it
  the same way and keep the inherited rule.
- The trimmed σ is a robustness result. `--stage1-uv-trim` stays in the
  pipeline; the subsample script and the rc artefacts are the record; the
  card carries a sentence pointing here.
- Consequence for readers: σ from HS4 BACI unit values is sensitive to
  cleaning rules, and any comparison with a σ estimated under a different
  rule (including Soderbery's) must say which rule.

## Addendum: what the dropped changes are (2026-12-23, patch 0176)

The reading above takes the missing plateau to mean that the trim removes
identifying variance along with noise. That inference does not hold. An error
in the quantity that is large in some years and small in the others gives the
same curve. In a known-truth world with such error (36 products, 45 importers,
seed 20261018 of `validation/known_truth_product_ranking.R`; true median σ
2.77) Stage 1's median σ is 2.14 untrimmed and 2.27, 2.55 and 2.76 at 3.0, 2.0
and 1.5: it rises with every tightening and does not plateau. In the same world
without error it stays between 3.08 and 3.12.

Nor are the dropped changes price variation that lasts. On a public extract of
BACI (importers in Africa) the variance of annual unit-value changes is 0.53
under the 2.0 rule and 1.76 without a rule, but the part that lasts, measured
by annual × three-year products, is 0.15 either way (`stage2_country.md`,
"Noise in unit values").
What the untrimmed sample adds is almost all one-off error, and Stage 1 squares
it. `analysis/moment_window_census.R --by-trim` reads the same on any sample of
BACI, every importer included.

The decision not to ship a trim stands, for another reason: a threshold trades
error against variance and nothing says where to stop.
`--stage1-moment-window 3` (patch 0175) takes the error out without one, but on
BACI it made Stage 1's prior less reliable (0.50 against 0.74). So Stage 1 stays
as it is, and only Stage 2 uses the new moments, since v0.16.0
(`docs/next_session_queue.md`, (e), steps 5 and 12). The draft paragraph below
should not be used as it stands: its sentence that the rule "removes identifying
price variance rather than a distinct population of mismeasured observations" is
not supported, and the dataset card has withdrawn it.

## What was built and kept

`--stage1-uv-trim` (0057), `analysis/sigma_uv_trim_sensitivity.R` (0052,
0056, 0059: `--variant obs|row`, `--threshold`, cap-share and route-mix
lines). Not adopted: the per-cell `sigma_untrimmed` columns proposed for a
trimmed release (patch 0058, never applied). Patch 0145 added
`--check-shipped` (the untrimmed run must reproduce the published Stage-1
table before any trimmed run starts) and `--thresholds` (one baseline for
several trims); the cap-50 records are
`results/sigma_uv_trim_sensitivity_cap50_t{3,2,15}.json`.

## Paper paragraph (draft)

*We tested whether σ should be estimated on the same trimmed sample as γ.
On a random 3% subsample of (importer, HS4) cells, whose untrimmed estimates
reproduce the published σ cell by cell, applying the |Δ ln p| < 2 rule
inside the Feenstra stage raises the median σ from 2.50 to 3.78 and moves
85% of cells by more than 10%; tightening the rule from 3.0 to 2.0 to 1.5
gives medians of 3.04, 3.78 and 4.72, with no plateau, while the share of
cells with a finite σ standard error falls from 95.0% to 91.1%. The rule
removes identifying price variance rather than a distinct population of
mismeasured observations, so no threshold is privileged. We therefore
report σ on the untrimmed sample, treat the trimmed estimates as a
robustness check, and note that comparisons across studies must state the
unit-value cleaning rule under which σ was estimated.*
