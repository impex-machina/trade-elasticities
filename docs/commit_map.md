# Old and new commit hashes

The history of this repository was rewritten twice, and each time its commits got
new hashes:

- on 2026-12-26, to take the PDFs of the two reference papers
  ([`methodology/reference_papers.md`](methodology/reference_papers.md)) out of every
  version, and an email address out of one merge commit: 343 commits, up to patch 0184;
- on 2026-12-29, to take out what was personal: the home folder in the full paths that
  records and run sheets had noted, which reads `~` now, initials, which read "the
  author", an email address, and a word in two old run sheets: 357 commits, from
  2026-05-26 up to patch 0198.

Everything else in them is as it was: files, dates, authors and messages, except that a
message that quotes a commit quotes its new hash. Each tag names the same version as
before.

Records keep the hashes they were written with, as `git_rev` in `results/*.json` or as
"rev" and "commit" in `docs/`. [`commit_map.csv`](commit_map.csv) translates them,
whichever of the two earlier histories they come from; the first seven characters are
enough:

```
grep ^e9166ca docs/commit_map.csv                  # bash
Select-String "^e9166ca" docs\commit_map.csv       # PowerShell
```

A hash that is not in its first column and dates from before 2026-05-26 or after
2026-12-29 is still valid. Three hashes in `results/` are nowhere, because they were
never on `main`: `4b126e0` and `ea4e7ac` are steps of the branch that became the v0.16.0
release commit, and `d9f02d8` is a working copy of patch 0180.

Both earlier histories are in the project's private S3 bucket, under `backup/`, as
bundles that `git clone` opens.

A clone made before 2026-12-30 still has an old history. Make a new clone instead of
pulling into it, and do not push from it: that would bring back what was removed.

`scripts/check_private.R` keeps home folders and private words out of new commits
(`git config core.hooksPath scripts/hooks` installs it).
