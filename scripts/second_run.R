#!/usr/bin/env Rscript
# ============================================================================
# scripts/second_run.R  (patch 0211)
#
# The records on BACI, made a second time. README, codebook, record of limitations,
# dataset card and the paper's exhibits rest on measurements that were each made once.
# This script makes those that come from BACI or from the published files again, with
# the commands of docs/replication.md and with the present code, each into a folder of
# its own, and sets them beside the committed ones, value by value. It also makes the
# published rows of 25 products again from BACI's yearly files (scripts/check_products.R).
#
# The steps, in this order, with the time they took on a PC with 10 cores in use:
#   products   the published rows of 25 products; reads BACI's yearly files and leaves
#              the raw cache that the other steps start from            40 minutes
#   prices     price_response_census_v0161                              20 minutes
#   supply     exporter_supply_census_v0161                             15 minutes
#   sigma      sigma_exporter_prices_census_v0170                       10 minutes
#   lines      sigma_line_census_v0170; needs 15 GB of free disk for a while   7 minutes
#   years      demand_by_year                                            4 minutes
#   tables, summaries, passes, tariffs, order
#              what is read from the published files alone      6 minutes together
#   outside    sigma_order_census, if the two files of others are given       seconds
#   halves     scripts/subsample_runs.R: seven runs on 2% of the products, 1 1/2 hours
#
# A step that is done is not made again, so the script can be stopped and started. A
# step that fails is named, and the others go on. `tables` and `summaries` write over the
# committed records, as their scripts do; this one copies what they wrote and puts the
# committed files back. They therefore need results/, docs/results/ and paper/ without
# changes.
#
# When all steps are done it writes results/second_run.json, docs/results/second_run.md,
# and the passages of docs/replication.md and docs/results/README.md that speak of it.
# Until then nothing in the repository changes. The README has a sentence on it as well:
# run scripts/build_readme.R afterwards.
#
# Usage (repo root; the published files in data/derived):
#   Rscript scripts/second_run.R --data ../BACI_HS92_V202601 --out ../te_second [--ncores N]
#       [--cepii final_tariff_HS4.dta --concordance ../concordance]
#       [--only "products,prices"] [--raw RAW] [--product-sample 0.02] [--list]
# --cepii, --concordance: the files of docs/replication.md, section 3.5.
# --raw: start from this raw cache instead of the one that `products` makes.
# --product-sample: the share of the products in `products` and `halves`; the committed
#   records are on 2%, and another share is for trying the script out.
# OUT/about.json, if it is there: {"notes": {RECORD: TEXT}, "code": {STEP: COMMIT}}. A note
#   stands beside what the table says of a record, for instance why one moved; `code` names
#   the commit of steps that were made before this script kept it (patch 0214).
# Exit status: 0 all done, everything as committed; 2 all done, something moved;
# 3 steps are left; 1 a step failed.
# ============================================================================

suppressPackageStartupMessages(library(jsonlite))

SR_PREFIX <- "baci_hs92_v202601_elast_country_hs4"; SR_HERE <- c("results", "docs/results", "paper")
SR_TABLES <- c("elasticities_census_v0170", "tail_trim_census_v0170", "stage2_shrinkage_census_v0170", "stage2b_convergence_census_v0170", "sigma_fallback_hierarchy_census_v0170", "pole_na_se_census_v0170", "stage2a_handoff_census_v0170")
SR_SUMMARIES <- c("stage1_summary", "stage2b_summary", "pillar2_summary", "pillar3_summary", "bootstrap_se_summary")
SR_FROM_RUNS <- c("product_window_census", "product_summary_census", "stage2_reliability_v0160_cfg", "sigma_product_census_0180", "sigma_update_sensitivity_census_0181", "sigma_window_census_v0110", "sigma_eb_period_census_v0110")

#' The steps. @param data BACI's folder. @param raw a raw cache. @param out where things go. @param cores c("--ncores", N) or NULL.
#' @param share c("--product-sample", F) or NULL. @param files c("--cepii", FILE, "--concordance", DIR) or NULL. @return list of (id, what, minutes, records, run = list of commands, here: over the committed files, tol: how far counts as moved).
sr_steps <- function(data, raw, out, cores = NULL, share = NULL, files = NULL) {
  rec <- file.path(out, "records"); J <- function(n) c("--json", file.path(rec, paste0(n, ".json")), "--md", file.path(rec, paste0(n, ".md")))
  S <- function(id, what, minutes, records, ..., here = FALSE, tol = 0.001) list(id = id, what = what, minutes = minutes, records = records, run = list(...), here = here, tol = tol)
  one <- function(id, what, minutes, record, script, ...) S(id, what, minutes, record, c(script, ..., J(record)))
  c(list(S("products", "the published rows of 25 products, from BACI's yearly files", 40, "products_again", c("scripts/check_products.R", "--data", data, "--out", file.path(out, "products"), cores, share, J("products_again"))),
       one("prices", "whether prices answer to demand", 20, "price_response_census_v0161", "analysis/price_response_census.R", "--raw", raw),
       one("supply", "whether exporters have one supply curve", 15, "exporter_supply_census_v0161", "analysis/exporter_supply_census.R", "--raw", raw),
       one("sigma", "sigma from exporters' prices", 10, "sigma_exporter_prices_census_v0170", "analysis/sigma_exporter_prices_census.R", "--raw", raw),
       one("lines", "sigma by HS6 line", 7, "sigma_line_census_v0170", "analysis/sigma_line_census.R", "--data", data),
       one("years", "elasticities by year", 4, "demand_by_year", "scripts/demand_by_year.R", "--raw", raw, "--out", file.path(out, "by_year")),
       S("tables", "percentiles, tails and shrinkage of the published tables", 4, SR_TABLES, c("scripts/refresh_table_censuses.R", "--re-estimated"), here = TRUE),
       S("summaries", "the summaries that README and exhibits quote", 1, SR_SUMMARIES, "analysis/master.R", here = TRUE),
       one("passes", "the last passes of the published run", 1, "sigma_update_sensitivity_census_v0160", "analysis/sigma_update_sensitivity_census.R", "--run", "data/derived/stage2b"),
       S("tariffs", "optimal tariffs at the supply that prices show", 1, "optimal_tariff_at_prices_v0170", c("analysis/optimal_tariff_at_prices.R", "--out", file.path(rec, "optimal_tariff_at_prices_v0170.json"), "--md", file.path(rec, "optimal_tariff_at_prices_v0170.md"))),
       one("order", "which order of the products goes with trade", 1, "sigma_order_own", "analysis/sigma_order_own.R")),
    if (length(files)) list(one("outside", "the order of the products beside CEPII's and Rauch's", 1, "sigma_order_census", "analysis/sigma_order_census.R", files)),
    list(S("halves", "seven runs on 2% of the products", 95, SR_FROM_RUNS, c("scripts/subsample_runs.R", "--data", data, "--out", file.path(out, "2pct"), cores, share), tol = 0.01)))
}

#' Where a step's record lies once it is made.
sr_made <- function(step, record, out) file.path(out, if (step$id == "halves") file.path("2pct", "records") else "records", paste0(record, ".json"))

#' One record beside the committed one. @param old,new parsed records or NULL. @param moved cmr_moved() of scripts/compare_record.R. @param note what to say beside it, or NULL.
#' @return list; `parts`: the parts of the record in which something moved, the furthest first. The note is kept only if something did.
sr_compare <- function(record, old, new, tol, moved, note = NULL) {
  if (is.null(new)) return(list(record = record, made = FALSE)); m <- moved(old, new, tol)
  c(list(record = record, made = TRUE, tolerance = tol, values = attr(m, "values"), moved = nrow(m)), if (nrow(m)) list(parts = as.list(utils::head(unique(sub("[$][^$]*$", "", m$at)), 20L)), furthest = lapply(seq_len(min(nrow(m), 5L)), function(i) list(at = m$at[i], old = m$old[i], new = m$new[i]))), if (nrow(m) && !is.null(note)) list(note = note))
}

sr_n <- function(v) format(v, big.mark = ",", trim = TRUE)
sr_time <- function(m) if (m <= 1) "about a minute" else if (m < 120) paste("about", m, "minutes") else sprintf("about %.0f hours", m / 60)
#' What one line of the table says of a record. A note takes the place of the value that moved furthest.
sr_words <- function(r) paste0(if (!isTRUE(r$made)) "not made" else if (r$moved == 0L) sprintf("all %s values agree%s", sr_n(r$values), if (r$tolerance > 0.001) sprintf(", within %g%%", 100 * r$tolerance) else "") else sprintf("%s of %s values moved by more than %g%%%s", sr_n(r$moved), sr_n(r$values), 100 * r$tolerance,
  if (is.null(r$note)) sprintf("; furthest: `%s`, %s → %s", r$furthest[[1L]]$at, r$furthest[[1L]]$old, r$furthest[[1L]]$new) else ""), if (!is.null(r$note)) paste0(". ", r$note))
sr_products_words <- function(p) { w <- do.call(rbind, lapply(p$tables, function(t) do.call(rbind, lapply(t$columns, as.data.frame)))); sprintf("%s: %d products, %s values in %d columns of the four tables; %s within 0.1%%, %s within 1%%", if (p$says == "AS PUBLISHED") "as published" else "not all as published", length(p$products), sr_n(sum(w$values)), nrow(w), sr_share(stats::weighted.mean(w$within_0.1pct, w$values)), sr_share(stats::weighted.mean(w$within_1pct, w$values))) }
sr_share <- function(v) if (v == 1) "all" else if (v > 0.9999) "all but a few" else sprintf("%.2f%%", 100 * v)

#' Did everything come out as committed? @param o what sr_main() puts together.
sr_agree <- function(o) identical(o$products$says, "AS PUBLISHED") && all(vapply(o$records, function(r) isTRUE(r$made) && r$moved == 0L, TRUE))
#' How many of the records did, in words, and what the table says of the others.
sr_count <- function(o) { left <- Filter(function(r) !isTRUE(r$made) || r$moved > 0L, o$records); said <- length(left) && all(vapply(left, function(r) !is.null(r$note), TRUE))
  list(agree = length(o$records) - length(left), table = if (!length(left)) "the table has the rest" else sprintf("the table says what moved in the other%s%s", if (length(left) > 1L) "s" else "", if (said) ", and why" else "")) }
sr_when <- function(o) { d <- range(vapply(o$steps, function(s) s$date, "")); if (d[1L] == d[2L]) paste("On", d[1L]) else sprintf("From %s to %s", d[1L], d[2L]) }

sr_table <- function(o) c("| Made again | Result |", "|---|---|", sprintf("| published rows of %d products, from BACI's yearly files | %s |", length(o$products$products), sr_products_words(o$products)), vapply(o$records, function(r) sprintf("| `%s` | %s |", r$record, sr_words(r)), ""))

sr_md <- function(o) c("# The records on BACI, made a second time", "", "Written by `scripts/second_run.R`; its header has the steps.", "",
  sprintf("%s, %d records were made again on the author's PC (%s), from BACI's yearly files and the published files of release %s, and set beside the records of commit `%s`. **%s**", sr_when(o), length(o$records), o$meta$r, o$meta$release, o$meta$git_rev,
          if (sr_agree(o)) "Everything came out as committed." else { k <- sr_count(o); sprintf("%d of them came out as committed; %s.", k$agree, k$table) }), "",
  sr_table(o), "", "A value counts as moved if it is more than 0.1% away, or more than 1% in the records that rest on runs of the estimation. Dates, paths and times are left out. The products are in [`products_again.md`](products_again.md).", "",
  "| Step | Date | Minutes | Commit of the code |", "|---|---|---:|---|", vapply(o$steps, function(s) sprintf("| %s | %s | %s | %s |", s$what, s$date, if (s$minutes < 0.5) "below 1" else sprintf("%.0f", s$minutes), if (is.null(s$git_rev)) "" else sprintf("`%s`", s$git_rev)), ""))

# The passages that this script keeps: in docs/replication.md its entry in section 3 and what section 4 says of BACI, and in docs/results/README.md its lines.
SR_MARKS <- list(entry = c("<!-- second run, entry: written by scripts/second_run.R -->", "<!-- end of the entry -->"), text = c("<!-- second run: written by scripts/second_run.R -->", "<!-- end of the second run -->"), folder = c("<!-- second run, records: written by scripts/second_run.R -->", "<!-- end of the records -->"))
SR_GUIDES <- list("docs/replication.md" = c("entry", "text"), "docs/results/README.md" = "folder")
sr_passages <- function(o = NULL) {
  if (is.null(o)) return(list(entry = "Its record will stand here once it has been made.", text = "The records on BACI have not been made a second time. `scripts/second_run.R` does it (section 3.7).", folder = character(0)))
  list(entry = c("| Record | What it says |", "|---|---|", "| `second_run` | how far each record came out from the committed one |", "| `products_again` | the same for the published rows of 25 products |"),
       text = c(paste0(if (sr_agree(o)) "On BACI everything came out the same. " else { k <- sr_count(o); sprintf("On BACI %d of %d records came out the same; %s. ", k$agree, length(o$records), k$table) }, sprintf("%s these were made again on the author's PC ([`results/second_run.md`](results/second_run.md)):", sr_when(o))), "", sr_table(o)),
       folder = c("## Made a second time", "", "| Record | Question |", "|---|---|", "| [`second_run`](second_run.md) | Do the records on BACI come out the same a second time? |", "| [`products_again`](products_again.md) | And the published rows of 25 products, from BACI's yearly files? |"))
}
#' One of the guides with its passages filled in. @param lines the file. @param o the record, or NULL. @param file its name in SR_GUIDES.
sr_guide <- function(lines, o = NULL, file = "docs/replication.md") {
  p <- sr_passages(o); for (k in SR_GUIDES[[file]]) { a <- which(lines == SR_MARKS[[k]][1L]); b <- which(lines == SR_MARKS[[k]][2L]); if (length(a) != 1L || length(b) != 1L || b < a) stop(file, ": the marks of the second run's ", k, " are not there once each", call. = FALSE)
    lines <- c(lines[seq_len(a)], if (length(p[[k]])) c("", p[[k]], ""), lines[b:length(lines)]) }; lines
}
sr_read <- function(f) sub("\r$", "", readLines(f, warn = FALSE, encoding = "UTF-8"))

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  data <- get_arg("--data"); out <- get_arg("--out"); if (is.null(data) || is.null(out)) stop("usage: Rscript scripts/second_run.R --data ../BACI_HS92_V202601 --out ../te_second [--ncores N] [--cepii FILE --concordance DIR] [--only \"products,prices\"] [--raw RAW] [--product-sample 0.02] [--list]", call. = FALSE)
  if (!dir.exists(data)) stop("no folder ", data, call. = FALSE); if (!file.exists("scripts/second_run.R")) stop("run it from the repository's root", call. = FALSE)
  mine <- file.path(out, "products", "stage1", paste0(SR_PREFIX, "_raw_cache.rds")); raw <- get_arg("--raw", mine); opt <- function(k) if (!is.null(get_arg(k))) c(k, get_arg(k)); files <- c(opt("--cepii"), opt("--concordance")); if (length(files) == 2L || length(files) && !all(file.exists(files[c(2L, 4L)]))) stop("--cepii and --concordance go together, and both have to be there", call. = FALSE); steps <- sr_steps(data, raw, out, opt("--ncores"), opt("--product-sample"), files); ids <- vapply(steps, `[[`, "", "id"); names(steps) <- ids
  only <- strsplit(get_arg("--only", paste(ids, collapse = ",")), ",", fixed = TRUE)[[1L]]; if (length(bad <- setdiff(only, ids))) stop("--only: no step ", paste(bad, collapse = ", "), "; there are ", paste(ids, collapse = ", "), call. = FALSE)
  if ("--list" %in% args) { for (s in steps) cat(sprintf("%-9s  %s, %s\n", s$id, s$what, sr_time(s$minutes))); quit(save = "no", status = 0L) }
  rs <- file.path(R.home("bin"), "Rscript"); say <- function(...) { cat(format(Sys.time(), "%H:%M"), "  ", ..., "\n", sep = ""); utils::flush.console() }; for (d in c("records", "done", "logs")) dir.create(file.path(out, d), recursive = TRUE, showWarnings = FALSE)
  git <- function(...) { r <- suppressWarnings(system2("git", c(...), stdout = TRUE, stderr = FALSE)); if (!is.null(attr(r, "status"))) stop("git ", paste(c(...), collapse = " "), " failed", call. = FALSE); r }
  done <- function(id) file.path(out, "done", paste0(id, ".json")); over <- file.path(out, "done", "over_the_committed"); parse <- function(f) fromJSON(paste(readLines(f, warn = FALSE, encoding = "UTF-8"), collapse = "\n"), simplifyVector = FALSE)
  if (file.exists(over)) { git("restore", "--", SR_HERE); unlink(over); say("an earlier step was cut short: the committed records are back in place") }   # it had asked for a clean tree before it began
  failed <- character(0); todo <- intersect(ids, only); there <- todo[vapply(todo, function(i) file.exists(done(i)), TRUE)]; if (length(there)) say("done already: ", paste(there, collapse = ", "))
  for (s in steps[setdiff(todo, there)]) {
    if (s$id %in% c("prices", "supply", "sigma", "years") && !file.exists(raw)) { say(s$id, ": there is no raw cache; the step `products` makes it"); failed <- c(failed, s$id); next }
    if (s$here) { if (length(w <- git("status", "--porcelain", "--", SR_HERE))) { say(s$id, ": not made, because these files have changes: ", paste(trimws(w), collapse = "; ")); failed <- c(failed, s$id); next }; file.create(over) }
    if (s$id == "halves" && file.exists(raw)) { to <- file.path(out, "2pct", "full", basename(raw)); dir.create(dirname(to), recursive = TRUE, showWarnings = FALSE); if (!file.exists(to) && !suppressWarnings(file.link(raw, to))) file.copy(raw, to) }   # BACI is read once
    say(s$id, ": ", s$what, ", ", sr_time(s$minutes)); t0 <- Sys.time(); log <- file.path(out, "logs", paste0(s$id, ".log")); unlink(log); ok <- TRUE
    for (cmd in s$run) { one <- tempfile(); r <- suppressWarnings(system2(rs, shQuote(cmd), stdout = one, stderr = one)); cat("> Rscript ", paste(cmd, collapse = " "), "\n", file = log, append = TRUE, sep = ""); file.append(log, one); unlink(one); if (!as.integer(r) %in% c(0L, if (s$id == "products") 2L)) { ok <- FALSE; say(s$id, ": ", cmd[1L], " stopped, see ", log); break } }
    if (s$here) { from <- file.path("results", paste0(s$records, ".json")); if (ok && any(old <- file.mtime(from) < t0 - 2)) { ok <- FALSE; say(s$id, ": not written: ", paste(s$records[old], collapse = ", "), ", see ", log) }          # the committed file is no record made again
      if (ok) ok <- all(file.copy(from, file.path(out, "records", basename(from)), overwrite = TRUE)); git("restore", "--", SR_HERE); unlink(over) }
    gone <- s$records[!file.exists(vapply(s$records, function(r) sr_made(s, r, out), ""))]; if (ok && length(gone)) { ok <- FALSE; say(s$id, ": no ", paste(gone, collapse = ", "), ", see ", log) }
    if (!ok) { failed <- c(failed, s$id); next }
    m <- as.numeric(difftime(Sys.time(), t0, units = "mins")); write_json(list(id = s$id, what = s$what, date = format(Sys.Date()), minutes = m, git_rev = git("rev-parse", "--short", "HEAD")[1L]), done(s$id), auto_unbox = TRUE, digits = 4); say(sprintf("%s: done in %.0f minutes", s$id, m))
  }
  cmr <- new.env(); sys.source("scripts/compare_record.R", envir = cmr); committed <- function(r) cmr$cmr_parse(cmr$cmr_git("HEAD", paste0("results/", r, ".json")))
  about <- if (file.exists(f <- file.path(out, "about.json"))) parse(f); if (length(bad <- setdiff(c(names(about$notes), names(about$code)), c(ids, unlist(lapply(steps, `[[`, "records")))))) stop(f, ": no step or record ", paste(bad, collapse = ", "), call. = FALSE)
  is_done <- vapply(ids, function(i) file.exists(done(i)), TRUE); ready <- steps[ids != "products" & is_done]; prod <- if (is_done[["products"]]) parse(sr_made(steps$products, "products_again", out))
  o <- list(meta = list(git_rev = git("rev-parse", "--short", "HEAD")[1L], timestamp = format(Sys.time(), tz = "UTC", usetz = TRUE), r = sprintf("R %s.%s on %s", R.version$major, R.version$minor, Sys.info()[["sysname"]]), release = if (is.null(prod)) NA else prod$meta$release), steps = lapply(unname(ids[is_done]), function(i) { d <- parse(done(i)); if (is.null(d$git_rev)) d$git_rev <- about$code[[i]]; d }), products = prod,
            records = unlist(lapply(unname(ready), function(s) lapply(s$records, function(r) tryCatch(sr_compare(r, committed(r), parse(sr_made(s, r, out)), s$tol, cmr$cmr_moved, about$notes[[r]]), error = function(e) stop(r, " could not be compared: ", conditionMessage(e), call. = FALSE)))), recursive = FALSE))
  cat("\n"); if (!is.null(prod)) cat("published rows: ", sr_products_words(prod), "\n", sep = ""); for (r in o$records) cat(r$record, ": ", gsub("→", "->", gsub("`", "", sr_words(r))), "\n", sep = "")
  if (length(failed)) { cat("\nnot done: ", paste(failed, collapse = ", "), "\n", sep = ""); quit(save = "no", status = 1L) }
  if (!all(is_done)) { cat("\nleft: ", paste(ids[!is_done], collapse = ", "), "\n", sep = ""); quit(save = "no", status = 3L) }
  put <- function(f, L) { force(L); con <- file(f, "wb"); writeLines(enc2utf8(L), con, sep = "\n", useBytes = TRUE); close(con) }          # L first: one of them is made from the file that is written
  for (e in c("json", "md")) file.copy(file.path(out, "records", paste0("products_again.", e)), file.path(if (e == "json") "results" else "docs/results", paste0("products_again.", e)), overwrite = TRUE)
  write_json(o, "results/second_run.json", auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); o <- parse("results/second_run.json"); put("docs/results/second_run.md", sr_md(o)); for (g in names(SR_GUIDES)) put(g, sr_guide(sr_read(g), o, g))
  cat("\nwritten: second_run and products_again in results/ and docs/results/, and the passages of ", paste(names(SR_GUIDES), collapse = " and "), "\n", sep = ""); quit(save = "no", status = if (sr_agree(o)) 0L else 2L)
}
