# ============================================================================
# test-box-session-0181.R
#
# (patch 0181) scripts/box/session.sh runs the estimation, uploads the outputs,
# checks them on S3 and switches the box off. Here aws, sudo, curl and Rscript
# are stand-ins on the PATH that write down what they were asked:
#   1. a finished run: every file but the raw cache is uploaded, the box goes off;
#   2. a failed run: its log is uploaded and the box goes off as well;
#   3. an upload that does not work: an on-demand box (its disk stays) goes off,
#      a Spot one stays on;
#   4. KEEP_ON, an S3 folder in use, a shell outside tmux.
# ============================================================================

.bx_run <- function(run = "ok", s3 = "ok", life = "on-demand", env = character(0), used = FALSE, tmux = "x") {
  root <- dirname(locate_source_dir()); td <- normalizePath(tempfile("te_bx_"), winslash = "/", mustWork = FALSE); for (d in c("bin", "out", "s3", "home")) dir.create(file.path(td, d), recursive = TRUE); q <- function(...) shQuote(file.path(td, ...))
  put <- function(name, lines) { f <- file.path(td, "bin", name); writeLines(c("#!/usr/bin/env bash", lines), f); Sys.chmod(f, "755") }
  put("aws", c('case "$1 $2" in', '"sts get-caller-identity") echo "arn:aws:sts::1:assumed-role/x/y";;',
               '"s3 ls") P="${3#s3://trade-elast-baci-hs92-v202601-hs4/}"; if [ -n "$(find "$S3DIR/$P" -type f 2>/dev/null)" ]; then ( cd "$S3DIR" && find "${P%/}" -type f -printf "2026-12-25 03:00:00 %10s %p\\n" ); else exit 1; fi;;',
               '"s3 cp") [ "$S3MODE" = ok ] || exit 1; if [ "$3" != --recursive ]; then F="$S3DIR/${4#s3://trade-elast-baci-hs92-v202601-hs4/}"; mkdir -p "$(dirname "$F")"; cp "$3" "$F"; exit 0; fi; P="${5#s3://trade-elast-baci-hs92-v202601-hs4/}"; mkdir -p "$S3DIR/$P"; ( cd "$4" && find . -type f ! -name "*raw_cache*" -exec cp --parents {} "$S3DIR/$P" \\; );;', "esac"))
  put("sudo", 'echo "$*" >> "$BXLOG"'); put("curl", 'case "$*" in *life-cycle*) printf "%s" "$BXLIFE";; *) printf token;; esac'); put("sleep", "exit 0")
  put("Rscript", c('case "$1" in -e) exit 0;; esac', 'echo "Rscript $*" >> "$BXLOG"', 'while [ $# -gt 0 ]; do [ "$1" = --out-dir ] && OUT="$2"; shift; done', 'mkdir -p "$OUT/sub"; echo table > "$OUT/a table.rds"; echo more > "$OUT/sub/b.csv"; echo running', '[ "$BXRUN" = ok ] && { echo; echo "Done."; } || { echo "Error: no"; exit 1; }'))
  system2("truncate", c("-s", "917536992", q("out", "baci_hs92_v202601_elast_country_hs4_raw_cache.rds"))); if (used) { dir.create(file.path(td, "s3", "rc/t/out"), recursive = TRUE); writeLines("x", file.path(td, "s3", "rc/t/out/x")) }
  vars <- c(sprintf("PATH=%s:%s", file.path(td, "bin"), Sys.getenv("PATH")), sprintf("HOME=%s", file.path(td, "home")), sprintf("S3DIR=%s", file.path(td, "s3")), paste0("S3MODE=", s3), sprintf("BXLOG=%s", file.path(td, "log")), paste0("BXLIFE=", life), paste0("BXRUN=", run), paste0("TMUX=", tmux), env)
  out <- suppressWarnings(system2("bash", c("-c", shQuote(sprintf("cd %s && bash scripts/box/session.sh %s rc/t/out --stage2-moment-window 3 2>&1", shQuote(root), q("out")))), stdout = TRUE, env = vars)); st <- attr(out, "status")
  list(out = out, status = if (is.null(st)) 0L else st, log = if (file.exists(file.path(td, "log"))) readLines(file.path(td, "log")) else character(0), s3 = list.files(file.path(td, "s3"), recursive = TRUE), dir = td)
}
.bx_skip <- function() { skip_on_os(c("windows", "mac")); for (b in c("bash", "truncate", "comm", "timeout")) skip_if(!nzchar(Sys.which(b)), paste(b, "is not here")) }

test_that("session.sh: a finished run is uploaded whole and the box goes off; so is a failed one's log", {
  .bx_skip(); a <- .bx_run(); on.exit(unlink(a$dir, recursive = TRUE), add = TRUE); all <- paste(a$out, collapse = "\n"); expect_identical(a$status, 0L)
  expect_match(a$log[1], "--ncores [0-9]+ --stage2-moment-window 3$"); expect_match(a$log[1], "--data .*/BACI_HS92_V202601 --out-dir .*/out "); expect_setequal(a$s3, file.path("rc/t/out", c("a table.rds", "sub/b.csv", "run.log", "commit.txt", "flags.txt", "session.txt")))   # patch 0182: the closing line, too
  expect_match(all, "the run finished after 0 minutes", fixed = TRUE); expect_match(all, "5 files at their size", fixed = TRUE); expect_match(all, "run finished, upload complete", fixed = TRUE); expect_match(paste(readLines(file.path(a$dir, "s3", "rc/t/out", "session.txt")), collapse = " "), "run finished, upload complete", fixed = TRUE)
  expect_identical(a$log[length(a$log)], "shutdown -h +2")
  b <- .bx_run(run = "no"); on.exit(unlink(b$dir, recursive = TRUE), add = TRUE); expect_match(paste(b$out, collapse = "\n"), "the run FAILED (exit code 1)", fixed = TRUE); expect_true("rc/t/out/run.log" %in% b$s3); expect_identical(b$log[length(b$log)], "shutdown -h +2")
})

test_that("session.sh: files missing on S3 keep a Spot box on, not an on-demand one; KEEP_ON, a folder in use, no tmux", {
  .bx_skip(); a <- .bx_run(s3 = "no"); on.exit(unlink(a$dir, recursive = TRUE), add = TRUE); expect_match(paste(a$out, collapse = "\n"), "upload INCOMPLETE", fixed = TRUE); expect_match(paste(a$out, collapse = "\n"), "a table.rds", fixed = TRUE); expect_identical(a$log[length(a$log)], "shutdown -h +2")
  b <- .bx_run(s3 = "no", life = "spot"); on.exit(unlink(b$dir, recursive = TRUE), add = TRUE); expect_match(paste(b$out, collapse = "\n"), "the box STAYS ON and bills", fixed = TRUE); expect_false(any(grepl("shutdown", b$log)))
  d <- .bx_run(life = "spot"); on.exit(unlink(d$dir, recursive = TRUE), add = TRUE); expect_identical(d$log[length(d$log)], "shutdown -h +2"); k <- .bx_run(env = "KEEP_ON=1"); on.exit(unlink(k$dir, recursive = TRUE), add = TRUE); expect_false(any(grepl("shutdown", k$log))); expect_true("rc/t/out/run.log" %in% k$s3)
  u <- .bx_run(used = TRUE); on.exit(unlink(u$dir, recursive = TRUE), add = TRUE); expect_identical(u$status, 1L); expect_match(paste(u$out, collapse = "\n"), "is not empty", fixed = TRUE); expect_identical(u$log, character(0))
  n <- .bx_run(tmux = ""); on.exit(unlink(n$dir, recursive = TRUE), add = TRUE); expect_identical(n$status, 1L); expect_match(paste(n$out, collapse = "\n"), "not inside tmux", fixed = TRUE); expect_identical(n$log, character(0))
})
