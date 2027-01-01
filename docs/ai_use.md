# Use of AI

This project was made with the help of an AI model. This page says what the model did, what it did
not do and how its work was checked. Section 4 has the wording that journals ask for in a paper that
rests on this repository, and section 5 says which journal asks for what.

## 1. In short

- **The tool.** Claude, a large language model made by Anthropic, in the versions that were current
  from spring 2026 to January 2027. The last two were Claude Opus 5.5 and Claude Opus 5.6.
- **What it was used for.** Writing and changing most of the code and of the documentation, looking
  for errors, proposing tests and ways to measure, and running simulations.
- **What it was not used for.** The model supplied no data and no results of its own. Every number in
  the data files and in the records comes from a program in this repository, run on public data or on
  trade that was simulated with a fixed seed. Numbers of other studies stand with their source. The
  figures are drawn by code from the same records.
- **Who answers for it.** The author of this repository, who chose the question, the data and the
  method, decided what was changed and what is published, and is responsible for all of it. An AI
  model cannot be an author, and is none here.

## 2. Who did what

| Part | The AI model | The author |
|---|---|---|
| Question, data and method | explained and compared methods | chose them |
| Code | wrote most of it, and most of its tests | decided on each change, installed it and ran the tests |
| Estimation, and measurements on BACI | wrote the programs and the commands | ran them, on a PC and on a rented server |
| Simulated trade | wrote the programs and ran many of them | ran others, and decided what followed from them |
| The papers' equations | derived them again, partly with a computer-algebra program | decided where this repository departs from them |
| Reading of results | proposed the rules for reading the main measurements before their numbers were there, and drafted what the results mean | decided what is measured and what is published |
| Other studies | searched for them and copied out their numbers, each with its table and page | asked for the comparison, and decided how far it goes |
| Documentation | wrote most of the text | asked for it, and decided what went in |

## 3. How its work was checked

A language model can be wrong and sound sure of itself. Here the same model wrote most of the code
and most of the tests, so one mistake could sit in both. The checks that count are therefore those
that do not depend on it:

- **Trade with a known truth.** The pipeline is run on simulated trade whose elasticities are known,
  both where the method's assumptions hold and where they do not
  ([`paper/exhibits.md`](../paper/exhibits.md), Tables 4, A2, A3, A5, A6 and A9).
- **Rules before numbers.** How the main measurements on BACI would be read was fixed and committed
  before their numbers were there ([`measurement_log.md`](measurement_log.md)). Readings that speak
  against the estimates are published like the others; the first section of the README is about one.
- **Made a second time.** [`replication.md`](replication.md), section 4, says which results have been
  made twice and how far they came out the same.
- **Tests.** Those that a change touches run on the author's PC before it is published, and all of
  them, more than 600, on GitHub after it. One goes from yearly values and quantities to the estimates
  by the text of [`estimator.md`](methodology/estimator.md) alone and arrives at the code's numbers.
- **Sources.** A number from another study stands with its table and page, in
  [`R/tariff_study.R`](../R/tariff_study.R) and [`R/price_studies.R`](../R/price_studies.R).

Anyone can repeat all of this from public data, with or without an AI model.

## 4. Wording for a paper

Journals want up to three things: what AI did in the research, in the section on methods; what it did
in the writing, in a declaration of its own; and a line to the editor on submission. Brackets are to
be filled in or left out. Whoever signs a sentence about checking has to have done it, for the parts
of the code and the numbers that the paper uses.

**Data and methods, or an appendix.**

> *Use of AI in the analysis.* The programs for the estimation, the simulations and the tests are in R
> and C++ and were written with the help of Claude, a large language model (Anthropic; versions up to
> Claude Opus 5.6). It also ran simulations and drafted the documentation. The author[s] chose the
> question, the data and the method, decided on every change to the programs, and ran the estimation
> and the measurements on the trade data. The model supplied no data and no results of its own: every
> number comes from the published programs (impex-machina 2027), run on public data or on trade that
> they simulate, and the figures are drawn from these numbers by code. The programs were checked on
> simulated trade with known elasticities, and the main results were made a second time. The
> repository has a full account in `docs/ai_use.md`.

**Before the references.** The heading is Elsevier's; where a journal has no such section, the text
goes into the acknowledgments or a footnote.

> **Declaration of generative AI and AI-assisted technologies in the manuscript preparation process.**
> Claude (Anthropic, [version]) was used to [draft parts of the text / improve the language / check the
> references]. The author[s] checked and edited everything that came from it and answer[s] for the whole
> article.

Where AI had no part in the text, say so: "No AI tool was used to write this article. For its use in
the analysis see Section [n]."

**On the submission form or in the cover letter.**

> The programs behind this paper were written with the help of Claude, a large language model by
> Anthropic; Section [n] says how, and how they were checked. [It was also used for the text, as declared
> before the references.] It supplied no data and no results of its own, and the author[s] answer[s] for
> all of the content.

**In the README of the replication package.**

> Most of the code was written with the help of an AI model. `docs/ai_use.md` says what it did and how
> its work was checked.

**What to keep.** The conversations with the model, with their dates and versions. An editor can ask how
something came about, and one publisher below counts them among the details to give.

## 5. What journals ask for

As read at the end of December 2026, in part from copies of the pages that were some weeks old. Where
they speak of it they agree on two points: an AI model cannot be an author, and the authors answer for
everything. The rules change, so read the journal's own page on the day of submission.

| Publisher or society | AI in code and analysis | AI in the text | Also |
|---|---|---|---|
| [Elsevier](https://www.elsevier.com/en-au/about/policies-and-standards/generative-ai-policies-for-journals) (*Journal of International Economics* and others) | in the methods section, with the tool, its version and its maker, so that it can be repeated | in a declaration of its own before the references: which tool, what for, and how it was overseen | charts only from the data, by methods that the paper reports; spelling and grammar need no declaration |
| [American Economic Association](https://www.aeaweb.org/journals/app/editorial-policy) | not mentioned | described briefly on submission | the authors check the facts |
| [Econometric Society](https://econometricsociety.org/publications/econometrica/editorial-procedures-and-policies) | allowed; the page names no place to declare it | the same | the authors verify what the tool returns |
| [Springer Nature](https://group.springernature.com/gp/group/ai/ai-guidance-for-our-researchers-and-communities) | in the methods section | in a declaration at the end of the paper | details can include versions, dates and prompts |
| [Wiley](https://authors.wiley.com/ethics-guidelines/index.html) | on submission, and in the methods section, a disclosure or the acknowledgments | the same; spelling and grammar need no disclosure | what it was for, whether it shaped arguments or conclusions, and how the authors checked it |
| [Taylor & Francis](https://taylorandfrancis.com/our-policies/ai-policy/) | allowed, with a thorough revision | a statement with the tool's full name, its version, how and why it was used | |
| Chicago: [*Journal of Politics*](https://www.journals.uchicago.edu/journals/jop/instruct) | every use, code included, in the text or a footnote | the same | the statement goes on the submission form as well |
| Chicago: [*Journal of Labor Economics*](https://www.journals.uchicago.edu/journals/jole/instruct) | only where it widened what the paper could do, which it did here | where it produced or changed content | |
| [Committee on Publication Ethics](https://publicationethics.org/guidance/cope-position/authorship-and-ai-tools), whose statement many journals follow | in the methods section: which tool, and how it was used | the same | |

The pages of Oxford University Press (*Quarterly Journal of Economics*, *Review of Economic Studies*,
*Economic Journal*) could not be read for this list.

## 6. AI in the Git history

Of the 378 commits up to v0.17.1, 136 have an author name such as "fresh-eyes audit", "claude-assessment"
or "Claude (fresh-eyes review)". They are patches that the model wrote in the course of a review and that
the author installed. Ten others, of November and December 2026, end in a line "Co-Authored-By: Claude
Opus 5.5". Tools set these names; they are no claim of authorship. The remaining commits have code and
text that the model wrote as well.
