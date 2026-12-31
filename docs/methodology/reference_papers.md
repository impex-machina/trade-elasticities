# The two reference papers

Stage 1 follows Grant and Soderbery (2024), Stage 2 follows Soderbery (2018), and
the notes in this folder cite equations and pages of both. Their PDFs are not in
this repository, nor in any earlier version of it, because they are not ours to
distribute (patches 0184 and 0185, 2026-12-26). Read them at the publisher:

- Soderbery, A. (2018). Trade elasticities, heterogeneity, and optimal tariffs.
  *Journal of International Economics*, 114, 44–62.
  <https://doi.org/10.1016/j.jinteco.2018.04.008>
- Grant, M. & Soderbery, A. (2024). Heteroskedastic supply and demand estimation:
  Analysis and testing. *Journal of International Economics*, 150, 103817.
  <https://doi.org/10.1016/j.jinteco.2023.103817>

## The copies the code is checked against

They are kept in the project's private S3 bucket, for work on the code only. The
notes were written against these files. The first is the published article; the
second is the working paper of June 2023, whose equation and page numbers may
differ from the published article's.

| file | pages | SHA-256 |
|---|---|---|
| `soderbery_2018.pdf` | 19 | `7b4b565e5ac28a5e2b37cafd7604d0a9eb5e6cb41b15ad94f0082a43c0f3068e` |
| `grant_soderbery_2024_heteroskedastic_estimation.pdf` | 40 | `9294d4bdaaf8bfcbf3868f17ca34fecdb5b25455f4e2c2742ae391034b2cc617` |

From the repo root, with access to the bucket:

```
aws s3 cp s3://trade-elast-baci-hs92-v202601-hs4/references/soderbery_2018.pdf docs/methodology/
aws s3 cp s3://trade-elast-baci-hs92-v202601-hs4/references/grant_soderbery_2024_heteroskedastic_estimation.pdf docs/methodology/
```

Git ignores PDFs in this folder. `tests/testthat/test-reference-papers-0184.R`
fails if one of the two papers is committed again.
