#!/usr/bin/env bash
# =============================================================================
# scripts/box/session.sh   (patch 0181)
#
# A whole estimation on the box in one line: the gate of preflight.sh, the run,
# the upload, and then the box switches itself off, so it does not bill while
# nobody looks. Inside tmux, from the repo root, after setup.sh:
#   bash scripts/box/session.sh OUT_DIR S3_FOLDER [flags of scripts/run_estimation.R]
# e.g. bash scripts/box/session.sh /tmp/w/out_U rc/v0.16.0rc1/out_U --stage2-moment-window 3
# --data, --out-dir and --ncores are set here.
#
# Upload: everything in OUT_DIR but the raw cache, also when the run failed (the
# log says why); then every file's size on S3 is compared with the box's, and
# the closing line goes to S3 as session.txt.
# Switching off: `shutdown`, two minutes after the last line (`sudo shutdown -c`
# keeps the box on). An on-demand instance launched with the default shutdown
# behaviour, "Stop", keeps its disk, so it is switched off in any case; terminate
# it from the console afterwards. A Spot instance is gone when it shuts down: it
# stays on, and bills, if a file is missing on S3.
# KEEP_ON=1 never switches off. MAX_HOURS (default 5) ends a run that hangs.
# =============================================================================
set -uo pipefail
OUT="${1:?usage: session.sh OUT_DIR S3_FOLDER [flags]}"; DEST="${2:?usage: session.sh OUT_DIR S3_FOLDER [flags]}"; shift 2
BUCKET="${TE_BUCKET:?set TE_BUCKET to the storage of the runs, such as s3://NAME (scripts/box/README.md)}"; HOURLY="4.87"   # r7a.16xlarge, us-east-1, on demand
MAX_HOURS="${MAX_HOURS:-5}"
[ -f scripts/run_estimation.R ] || { echo "session.sh: run from the repo root"; exit 1; }
case "$DEST" in /*|s3:*|"") echo "session.sh: S3_FOLDER is a folder in the bucket, such as rc/v0.16.0rc1/out_U"; exit 1;; esac
DEST="${DEST%/}"
bash scripts/box/preflight.sh "$OUT" || exit 1
if [ -n "$(aws s3 ls "$BUCKET/$DEST/" 2>/dev/null)" ]; then echo "session.sh: $BUCKET/$DEST/ is not empty; give this run a folder of its own"; exit 1; fi
export RENV_CONFIG_AUTOLOADER_ENABLED=FALSE R_LIBS_USER="$HOME/R/library"
CORES=$(( $(nproc --all) > 2 ? $(nproc --all) - 2 : 1 )); T0=$(date +%s)
echo "session: started $(date '+%Y-%m-%d %H:%M %Z') on $CORES cores; flags: $*"
timeout "${MAX_HOURS}h" Rscript scripts/run_estimation.R --data "$HOME/BACI_HS92_V202601" --out-dir "$OUT" --ncores "$CORES" "$@" 2>&1 | tee "$OUT/run.log"
ST=${PIPESTATUS[0]}
if [ "$ST" = 0 ] && tail -3 "$OUT/run.log" | grep -q "^Done\."; then RUN="finished"; elif [ "$ST" = 124 ]; then RUN="STOPPED after $MAX_HOURS hours"; else RUN="FAILED (exit code $ST)"; fi
echo "session: the run $RUN after $(( ($(date +%s) - T0) / 60 )) minutes"
git rev-parse HEAD > "$OUT/commit.txt"; printf '%s\n' "$*" > "$OUT/flags.txt"
missing() {  # the box's files that are not on S3 at their size
  aws s3 ls "$BUCKET/$DEST/" --recursive 2>/dev/null | awk '{s=$3; $1=$2=$3=""; sub(/^ +/, ""); print s "\t" $0}' | sed "s#\t$DEST/#\t#" | LC_ALL=C sort > /tmp/session_s3.txt
  ( cd "$OUT" && find . -type f ! -name "*raw_cache*" -printf '%s\t%P\n' | LC_ALL=C sort ) | LC_ALL=C comm -23 - /tmp/session_s3.txt
}
for try in 1 2 3; do
  aws s3 cp --recursive "$OUT" "$BUCKET/$DEST/" --exclude "*raw_cache*" --only-show-errors
  LEFT="$(missing)"; [ -z "$LEFT" ] && break; echo "session: upload $try is incomplete, trying again"; sleep 20
done
if [ -z "$LEFT" ]; then UP="complete"; echo "session: $(wc -l < /tmp/session_s3.txt) files at their size on $BUCKET/$DEST/"; else UP="INCOMPLETE"; echo "session: NOT on S3:"; echo "$LEFT"; fi
MIN=$(( ($(date +%s) - T0) / 60 ))
echo "session: run $RUN, upload $UP, $MIN minutes, about \$$(awk -v m="$MIN" -v h="$HOURLY" 'BEGIN{printf "%.2f", m / 60 * h}') on demand (without the set-up)" | tee /tmp/session.txt
aws s3 cp /tmp/session.txt "$BUCKET/$DEST/session.txt" --only-show-errors   # patch 0182: read it before terminating the box; run.log alone does not say that every file arrived
if [ "${KEEP_ON:-0}" = 1 ]; then echo "session: KEEP_ON=1, the box stays on and bills"; exit 0; fi
TOK=$(curl -s -m 5 -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 60" || true)
LIFE=$(curl -s -m 5 -H "X-aws-ec2-metadata-token: $TOK" "http://169.254.169.254/latest/meta-data/instance-life-cycle" || true)
if [ "$UP" = "complete" ] || [ "$LIFE" = "on-demand" ]; then
  echo "session: the box switches off in two minutes (sudo shutdown -c keeps it on). Then terminate it from the console."; sudo shutdown -h +2
else
  echo "session: the box STAYS ON and bills: files are missing on S3 and this is not an on-demand instance (life cycle: ${LIFE:-unknown})"
fi
