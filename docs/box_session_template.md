# Box session template (patch 0104)

The standard shape of an estimation session on EC2, written after the 2026-10-12
v0.10.0 session. Copy it into a release-specific runbook and fill the run-specific
lines. **Costs and durations are stated before every step that uses the box.**

## Before launching (local, $0)

- The code for the release is on `main` and the suite is green.
- Every methodology change in the session has been measured on the 2% subsample
  locally, with a ship rule written down before the numbers, including the
  configuration *as it will ship* (the 2026-10-12 lesson: the subsample grid held
  Stage 2a fixed, the full run did not, and a 25% level shift had to be attributed
  on the box).
- The release gate's expectations are known: `analysis/gate_release.R` with the
  rules the run will use.

## Durations on `r7a.16xlarge`, `--ncores 62`

| step | duration |
|---|---|
| `scripts/box/setup.sh` (placement, packages, hash checks) | ~5 min |
| Stage 2a | ~1 min (~3 min through patch 0181) |
| one Stage-2b pass under the defaults since patch 0182 | ~3 min |
| `--stage all` under them, Stage 1 loaded, seven refreshes | ~50 min |
| one Stage-2b pass with `--defaults-of v0.15.0` | ~37–42 min |
| Stage 1 re-estimated | ~6–10 min (the 2026-09 sessions; run only when Stage 1 changes) |
| upload of an output folder (no cache) | 1–2 min |

The instance bills from launch to termination, idle or not. One run that answers
the question beats two that cross-check it; say which before launching.

## On the box (`ubuntu@ip-…$`)

Since patch 0181 one line does steps 3, 5 and 7 and then switches the box off, so it
does not bill while nobody looks (inside tmux, after steps 1 and 2):
`bash scripts/box/session.sh /tmp/w/out_U rc/<label>/out_U <flags of the run>`.
Launch with the default shutdown behaviour, *Stop*: the disk stays until the instance is
terminated from the console. The gate (step 6) then runs locally, for nothing.

1. Clone `main`; `bash scripts/box/setup.sh /tmp/w/out_H` (~5 min).
2. `tmux new -s rc` as its own command; wait for the green bar.
3. Launch through the gate, on one line:
   `bash scripts/box/preflight.sh /tmp/w/out_H && env RENV_CONFIG_AUTOLOADER_ENABLED=FALSE R_LIBS_USER=$HOME/R/library Rscript scripts/run_estimation.R --data ~/BACI_HS92_V202601 --out-dir /tmp/w/out_H --stage all --ncores 62 2>&1 | tee /tmp/w/out_H/run.log`
   `preflight.sh` refuses outside tmux, so the run cannot end up in the foreground
   SSH shell. Then `Ctrl-b d`.
4. Everything else — checks, quick reads, uploads — from **a second SSH
   connection** (same key, same IP), never by typing into the running window.
   In a `;`-chained launch, Ctrl-C kills the current run and starts the next.
5. The run's records (optimizer-fallback and tail-trim tables, per pass) are written into
   `--out-dir` beside the outputs since patch 0111. On a checkout older than 0111 they land
   in the working directory; move them into the output folder first:
   `mv baci_hs92_v202601_elast_*_stage2_*.csv baci_hs92_v202601_elast_*_stage2_*.rds /tmp/w/out_H/ 2>/dev/null`
6. The gate: `Rscript analysis/gate_release.R --old <released 2b> --new /tmp/w/out_H/<2b table> --stage1 /tmp/w/out_H/<stage1> --pass-log /tmp/w/out_H/<passes csv> --out /tmp/w/out_H/gate.md (under the sigma update, the default since patch 0155, add `--profile /tmp/w/out_H/<_sigma_update_pass1.csv> --update-log /tmp/w/out_H/<_sigma_update_passes.csv>`; patch 0157) --label <release>` — must PASS. Under the defaults since patch 0182 the run also writes `<_sigma_track.csv>`, the step that set the products' σ: give that one to `--update-log`.
7. Upload: `aws s3 cp --recursive /tmp/w/out_H s3://trade-elast-baci-hs92-v202601-hs4/<run folder>/out_H/ --exclude "*raw_cache*" --only-show-errors`.
8. Read `aws s3 cp s3://trade-elast-baci-hs92-v202601-hs4/<folder>/session.txt -` first: `run finished, upload complete`. Terminate from the console, then confirm locally:
   `aws ec2 describe-instances --filters "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[].Instances[].[InstanceId,InstanceType,State.Name]" --output table` — empty.

## After (local, $0)

The release train (`scripts/make_data_files.R` places, splits and copies the tables into a
folder of its own and compares them with the published ones; patch 0204): place the tables, re-run the gate locally, `compare_runs.R`, make the
main table and the supply file out of the run's one table (`Rscript
scripts/split_supply_side.R --in <the run's _fixed_sigma.rds>`; patch 0196), the product
tables (`analysis/product_summary.R`), the Parquet copies, `analysis/master.R` (the summaries, and the exhibits of `paper/`),
`analysis/optimal_tariff_at_prices.R --label vXYZ`, README build and CR-normalized lock check, pin the manifest to
the release tag (`Rscript scripts/pin_manifest_revision.R --revision vX.Y.Z`; patch
0116), `rehash_manifest.R`, suite, commit, tag **before** the upload,
`hf_upload_release.py` (Gate 0 refuses a second upload for a released card entry),
then `py scripts/hf_tag_release.py --oid <hub oid>` (patch 0182): it creates the hub tag
on the uploaded commit -- the pinned manifest's URLs resolve only once it exists --,
without a message, because the refs listing of an annotated tag reports the tag object,
not the commit (patch 0118), checks that it resolves to that commit, and writes the
revision into the card. Commit the card, push, and `--card` puts it on the hub.
Since patch 0206 the card holds only the releases whose numbers are the current ones, two at
least: move an older entry to the top of `docs/releases.md`, as it is. `paper/exhibits.R` names
its records, so give it the new release's, and read `paper/README.md` against the new exhibits.
Every PowerShell block wrapped in `& { … }` so a `throw` ends it.
