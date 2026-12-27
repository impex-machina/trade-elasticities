# Old and new commit hashes

The history of this repository was rewritten once, on 2026-12-26, to take two
things out of every version: the PDFs of the two reference papers
([`methodology/reference_papers.md`](methodology/reference_papers.md)), which had
been there since the first commit, and an email address in one merge commit. All
343 commits up to patch 0184 got new hashes. Their files, dates and messages are
otherwise the same, a message that quotes a commit now quotes its new hash, and
each tag names the same version as before.

Records written before that day keep the hashes they were written with, as
`git_rev` in `results/*.json` or as "rev" and "commit" in `docs/`.
[`commit_map.csv`](commit_map.csv) translates them; the first seven characters are
enough:

```
grep ^e9166ca docs/commit_map.csv                  # bash
Select-String "^e9166ca" docs\commit_map.csv       # PowerShell
```

Three hashes in `results/` are not in the table, because they were never on
`main`: `4b126e0` and `ea4e7ac` are steps of the branch that became the v0.16.0
release commit, and `d9f02d8` is a working copy of patch 0180.

The original history is in the project's private S3 bucket, as
`backup/trade-elasticities_original_history.bundle`; `git clone` opens the file.

A clone made before that day still has the old history. Make a new clone instead
of pulling into it, and do not push from it: that would bring the removed files
back.
