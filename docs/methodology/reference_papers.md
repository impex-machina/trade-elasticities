# The two reference papers

Stage 1 follows Grant and Soderbery (2024), Stage 2 follows Soderbery (2018), and the notes in this
folder cite equations and pages of both. Their PDFs are not in this repository, because they are not
ours to distribute. Read them at the publisher:

- Soderbery, A. (2018). Trade elasticities, heterogeneity, and optimal tariffs.
  *Journal of International Economics*, 114, 44–62.
  <https://doi.org/10.1016/j.jinteco.2018.04.008>. The author has a
  [copy](https://web.ics.purdue.edu/~asoderbe/research/soderbery2018trade/paper.pdf) on his page, and the
  [online appendix](https://ars.els-cdn.com/content/image/1-s2.0-S0022199618300825-mmc1.pdf), where
  Eqs. (8) to (11) are derived, is free at the publisher.
- Grant, M. & Soderbery, A. (2024). Heteroskedastic supply and demand estimation:
  Analysis and testing. *Journal of International Economics*, 150, 103817.
  <https://doi.org/10.1016/j.jinteco.2023.103817>

## The versions that the notes cite

The first is the published article. The second is the working paper of June 2023, whose equation and
page numbers may differ from those of the published article.

| file | pages | SHA-256 |
|---|---|---|
| `soderbery_2018.pdf` | 19 | `7b4b565e5ac28a5e2b37cafd7604d0a9eb5e6cb41b15ad94f0082a43c0f3068e` |
| `grant_soderbery_2024_heteroskedastic_estimation.pdf` | 40 | `9294d4bdaaf8bfcbf3868f17ca34fecdb5b25455f4e2c2742ae391034b2cc617` |

Whoever puts them into this folder need not fear to publish them: Git ignores PDFs here, and
`tests/testthat/test-reference-papers-0184.R` fails if one of the two is committed.
