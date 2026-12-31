# Old and new commit hashes

The history of this repository was rewritten twice, and each time its commits got
new hashes:

- on 2026-12-26, to take the PDFs of the two reference papers, which are not ours to
  distribute ([`methodology/reference_papers.md`](methodology/reference_papers.md)), out of
  every version: 343 commits, up to patch 0184;
- on 2026-12-29, to take out paths and other details of the computers that the work was
  done on: 357 commits, from 2026-05-26 up to patch 0198.

No code, estimate or result was changed, and every commit kept its files otherwise, its
date, author and message, except that a message that quotes a commit quotes its new hash.
Each tag names the same version as before.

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

A clone made before 2026-12-30 has an old history. Make a new clone instead of pulling
into it, and do not push from it.
