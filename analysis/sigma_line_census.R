#!/usr/bin/env Rscript
# ============================================================================
# analysis/sigma_line_census.R  (patch 0201)
#
# Do the HS6 lines of an HS4 heading differ in sigma? If they do, elasticities by
# HS6 line are worth having; if not, a table by line would only spread its heading's
# sigma over more rows. The rule that reads this script is in
# docs/next_session_queue.md, (l).
#
# Each line gets a pooled sigma (analysis/sigma_pooled.R: the moments of all its markets
# added up, then solved once), with the median line at 1.94, the sigma of all products
# over three years. What is read is a line's deviation from its heading: ln(sigma - 1)
# less the mean over the heading's lines, which hardly depends on that level; the
# reading is also given at half and at twice sigma - 1. The lines of all headings are
# cut into thirds by it, and `gap` is the sigma that the highest third shows less that
# of the lowest, when all of an exporter's products get dearer at once. The thirds come
# from one half of the years and are read in the other. A heading has lines in the
# highest third about as often as in the lowest, so what headings have in common drops
# out. Lines of a heading that differ in how much their prices and sales move, or in how
# closely demand goes with costs, but not in sigma, show no gap: that is checked where
# the truth is known (validation/known_truth_sigma_pooled.R), and this script does not
# run unless it holds.
#
# RULE (fixed 2026-12-30, before any number by line on BACI):
#   BORNE OUT      the gap's interval lies above 0 as it stands and with the exporters'
#                  own averages taken out, and the gap is above 0 in both halves of the
#                  years;
#   NOT BORNE OUT  both intervals reach 0 and end below half of the gap in the lines' own
#                  sigma;
#   UNCLEAR        otherwise.
#
# Left out: lines with fewer than 100 pair-years of changes in either half, lines whose
# lasting variance of price is not above 0 in either half or over all years, and lines
# whose heading has no other. HS 1992 lines are converted by CEPII from the edition a
# country reports in; a line that was split or merged since then carries that noise.
#
# An exporter's average price change is taken over its flows by line here, of other
# chapters, 200 at least.
#
# Usage (repo root; local, no EC2, $0; about 10 minutes, for reading all of BACI by line):
#   Rscript analysis/sigma_line_census.R --data BACI_DIR [--release v0170] [--sums F.rds]
#       [--parts 16] [--tmp DIR] [--json F] [--md F] [--table F.csv]
# BACI's files are cut into parts on disk (--tmp, the session's own by default: about 8 GB
# for a while) so that one part is held at a time. --sums keeps what they come down to, and
# starts from there if the file exists: reading it takes seconds. --table writes the lines'
# sigmas.
# ============================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

SLC_LEVELS <- c(0.5, 2)                                                      # the reading is repeated with the median line's sigma - 1 at these multiples

#' BACI's year files cut into parts of whole chapters, one file per part and year. @return countries, lines, years, parts, rows.
slc_split <- function(files, dir, n_parts = 16L, say = function(...) NULL) {
  dir.create(dir, recursive = TRUE, showWarnings = FALSE); read <- function(f, cols) fread(f, select = cols, colClasses = list(character = "k"), showProgress = FALSE)
  h <- read(files[ceiling(length(files) / 2)], "k")[, .N, by = .(h = as.integer(k) %/% 10000L)]; w <- numeric(99L); w[h$h] <- h$N; part <- pmin(n_parts, 1L + as.integer(floor((cumsum(w) - w / 2) / sum(w) * n_parts))); countries <- lines <- years <- integer(); rows <- 0
  for (f in files) {
    d <- read(f, c("t", "i", "j", "k", "v", "q")); if (is.character(d$q)) set(d, j = "q", value = suppressWarnings(as.numeric(trimws(d$q)))); d <- d[!is.na(q) & v > 0 & q > 0]; set(d, j = "k", value = as.integer(d$k)); y <- unique(d$t); if (length(y) != 1L) stop(basename(f), " holds ", length(y), " years", call. = FALSE)
    p <- part[d$k %/% 10000L]; for (x in split(seq_len(nrow(d)), p)) saveRDS(d[x], file.path(dir, sprintf("p%02d_%d.rds", p[x[1L]], y)), compress = FALSE); countries <- union(countries, unique(c(d$i, d$j))); lines <- union(lines, unique(d$k)); years <- c(years, y); rows <- rows + nrow(d); say(y, ": ", format(nrow(d), big.mark = ","), " rows")
  }
  list(countries = sort(countries), lines = sort(lines), years = sort(years), parts = sort(unique(part[lines %/% 10000L])), rows = rows)
}

#' One part as prc_code() would have it: imp, exp, g, year, r, q, pid, sorted by line, pair and year; the numbers are places in info$countries and info$lines.
slc_part <- function(dir, k, info) {
  d <- rbindlist(lapply(list.files(dir, sprintf("^p%02d_\\d+[.]rds$", k), full.names = TRUE), readRDS)); d <- d[, .(imp = match(j, info$countries), exp = match(i, info$countries), g = match(k, info$lines), year = as.integer(t), r = as.numeric(v), q = as.numeric(q))]
  setorderv(d, c("g", "imp", "exp", "year")); set(d, j = "pid", value = rleidv(d, cols = c("g", "imp", "exp"))); d
}

#' Each line's deviation from its heading, by the moments of either half. @param m spc_sigmas() of the lines. @param head each line's heading.
#' @return d_early, d_late (NA where a line is not read), lines (how many the heading has that are read).
slc_deviations <- function(m, head) {
  x <- data.table(head = head, e = log(m$early - 1), l = log(m$late - 1)); x[, ok := is.finite(e) & is.finite(l)]; x[, lines := sum(ok), by = head]; x[, ok := ok & lines >= 2L]
  x[, `:=`(d_early = NA_real_, d_late = NA_real_)]; x[(ok), `:=`(d_early = e - mean(e), d_late = l - mean(l)), by = head]; x[, .(d_early, d_late, lines)]
}

slc_reading <- function(gaps) {
  g <- gaps[order == "lines" & half == "both"]; h <- gaps[order == "lines" & half != "both" & !net]; if (nrow(g) < 2L || !all(is.finite(c(g$lo, g$hi, g$own)))) return("UNCLEAR")
  if (all(g$lo > 0) && nrow(h) == 2L && all(h$est > 0)) "BORNE OUT" else if (all(g$lo <= 0 & g$hi < g$own / 2)) "NOT BORNE OUT" else "UNCLEAR"
}

#' Both passes over the parts. @param s0 analysis/sigma_pooled.R, sourced. @param parts,put,take see spc_first(), spc_second(). @param lines HS6 codes as text, in the order of g.
#' @return w: the lines' moments, spc_wide(); R: the sums that every reading is made of, spc_second().
slc_sums <- function(parts, put, take, lines, countries, years, s0, sx, pr, left = sx$SXP_LEFT, chunk = 3e6, say = function(...) NULL) {
  N <- length(countries); chap <- as.integer(substr(lines, 1L, 2L)); one <- s0$spc_first(parts, chap, put, N, years, sx, pr, chunk, say); cl <- countries; cl[cl %in% sx$SXP_EURO] <- 0L
  list(w = s0$spc_wide(one$moments, length(lines)), R = s0$spc_second(parts$n, take, chap, s0$spc_costs(one$sums, N, years[2L] - years[1L] + 1L, left), cl, N, years[1L], sx, pr, chunk, say))
}

#' From the sums to the reading. @param x slc_sums(). @param level the median line's sigma.
#' @return table (line, head, sigma, early, late, d_early, d_late, n, A, B, C), headings, read, spread, halves, level, kappa, gaps, reading; levels: the same reading at SLC_LEVELS.
slc_lines <- function(x, lines, s0, sx, level = s0$SPC_LEVEL, slope = sx$SXP_SLOPE[[1L]], slope_se = sx$SXP_SLOPE_SE) {
  head <- substr(lines, 1L, 4L); own <- function(L) { kappa <- s0$spc_kappa(x$w[n_early >= s0$SPC_MIN & n_late >= s0$SPC_MIN], L); m <- s0$spc_sigmas(copy(x$w), kappa); list(level = L, kappa = kappa, m = m, d = slc_deviations(m, head)) }
  o <- lapply(1 + c(1, SLC_LEVELS) * (level - 1), own); m <- o[[1L]]$m; d <- o[[1L]]$d; ok <- is.finite(d$d_early); if (sum(ok) < 9L) stop("fewer than nine lines of headings with two or more can be read", call. = FALSE); k <- uniqueN(head[ok]); th <- function(v) { k <- is.finite(v); r <- integer(length(v)); r[k] <- sx$sxp_thirds(v[k]); r }
  gaps <- lapply(o, function(y) s0$spc_gaps(x$R, list(lines = list(x = list(early = th(y$d$d_late), late = th(y$d$d_early)), own = y$m$sigma)), slope, slope_se, sx)); g <- gaps[[1L]]
  list(table = m[, .(line = lines, head, sigma, early, late, d_early = d$d_early, d_late = d$d_late, n, A, B, C)], read = sum(ok), headings = k, spread = sqrt(max(0, sum(d$d_early[ok] * d$d_late[ok]) / (sum(ok) - k))), halves = s0$.spc_rank(d$d_early, d$d_late), level = level, kappa = o[[1L]]$kappa, gaps = g, reading = slc_reading(g),
       levels = rbindlist(Map(function(y, h) cbind(data.table(level = y$level, kappa = y$kappa), h[half == "both" & !net, .(est, lo, hi, own)], reading = slc_reading(h)), o[-1L], gaps[-1L])))
}

slc_md <- function(z, meta, ci) {
  f <- function(v, d = 2) ifelse(is.finite(v), formatC(v, digits = d, format = "f"), "--"); n <- function(v) format(v, big.mark = ",", trim = TRUE); g <- z$gaps; v <- z$levels; G <- function(nt, h = "both") g[net == nt & half == h]; c2 <- function(nt, h = "both") ci(G(nt, h)[, .(est, lo, hi)]); t <- z$table
  said <- c("BORNE OUT" = "lines that lie high in their heading by their own sigma do so by what trade shows as well", "NOT BORNE OUT" = "trade shows no difference between lines that lie high in their heading by their own sigma and lines that lie low", UNCLEAR = "the interval does not settle it")
  c(sprintf("# Do the HS6 lines of a heading differ in sigma? (%s)", meta$release), "", sprintf("Generated by `analysis/sigma_line_census.R` (rev %s, %s, %s minutes) from BACI by line, %s flows. What is read and the rule: its header and `docs/next_session_queue.md`, (l).", meta$git_rev, meta$timestamp, meta$minutes, n(meta$rows)), "",
    sprintf("**Reading: %s**, %s.", z$reading, said[[z$reading]]), "",
    sprintf("%s lines of %s headings, cut into thirds by how far a line lies from its heading. Lowest to highest third: %s to %s when all of an exporter's products get dearer at once, over 3 years.", n(z$read), n(z$headings), f(G(FALSE)$low), f(G(FALSE)$high)), "",
    "| gap between the thirds | [95% interval] |", "|---|---|", sprintf("| as it stands | %s |", c2(FALSE)), sprintf("| exporters' own averages taken out | %s |", c2(TRUE)), sprintf("| 1995-2009 | %s |", c2(FALSE, "early")), sprintf("| 2010-2024 | %s |", c2(FALSE, "late")), sprintf("| in the lines' own sigma, same weights | %s |", f(G(FALSE)$own)), "",
    sprintf("The deviations come back in the other half of the years at a rank correlation of %s. Noise taken out, they have a standard deviation of %s in ln(sigma - 1). %s of %s lines have too few flows, or a price variance that is not above 0.", ci(z$halves), f(z$spread), n(sum(is.na(t$early) | is.na(t$late))), n(nrow(t))), "",
    paste0(sprintf("The median line is set to a sigma of %s (kappa %s). ", f(z$level), f(z$kappa, 3)), paste(sprintf("With it at %s the gap is %s: %s.", f(v$level), ci(v[, .(est, lo, hi)]), v$reading), collapse = " ")))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1L])), ".."), winslash = "/"); t0 <- Sys.time(); say <- function(...) cat(sprintf("[%4.1f min] ", as.numeric(difftime(Sys.time(), t0, units = "mins"))), ..., "\n", sep = ""); src <- function(f) { e <- new.env(); sys.source(file.path(root, f), envir = e); e }
  data <- get_arg("--data"); rel <- get_arg("--release", "v0170"); if (is.null(data)) stop("usage: Rscript analysis/sigma_line_census.R --data BACI_DIR [--release v0170] [--sums F] [--parts 16] [--tmp DIR] [--json F] [--md F] [--table F]", call. = FALSE); files <- sort(list.files(data, "^BACI_HS.*_Y\\d{4}_V.*\\.csv$", full.names = TRUE)); if (!length(files)) stop("no BACI year files in ", data, call. = FALSE)
  k <- file.path(root, "results/known_truth_sigma_pooled.json"); if (!file.exists(k) || !isTRUE(fromJSON(k)$reading$lines)) stop("the check at known truth does not hold (results/known_truth_sigma_pooled.json): this step is not run", call. = FALSE)
  s0 <- src("analysis/sigma_pooled.R"); pr <- src("analysis/price_response_census.R"); sx <- src("analysis/sigma_exporter_prices_census.R"); dir <- tempfile("te_lines_", get_arg("--tmp", tempdir()))
  keep <- get_arg("--sums"); if (!is.null(keep) && file.exists(keep)) { x <- readRDS(keep); say("the sums are there already: ", keep) } else {
    x <- tryCatch({      # the parts are deleted whatever happens
      info <- slc_split(files, dir, as.integer(get_arg("--parts", "16")), say); lines <- sprintf("%06d", info$lines); say(format(info$rows, big.mark = ","), " flows with a quantity, ", length(lines), " lines, ", length(info$countries), " countries, in ", length(info$parts), " parts")
      at <- function(k) file.path(dir, sprintf("changes_%02d.rds", k)); parts <- list(n = length(info$parts), get = function(k) { d <- slc_part(dir, info$parts[k], info); unlink(list.files(dir, sprintf("^p%02d_", info$parts[k]), full.names = TRUE)); d })
      c(slc_sums(parts, function(k, x) saveRDS(x, at(k), compress = FALSE), function(k) { x <- readRDS(at(k)); unlink(at(k)); x }, lines, info$countries, range(info$years), s0, sx, pr, say = say), list(info = info))
    }, finally = unlink(dir, recursive = TRUE)); if (!is.null(keep)) { dir.create(dirname(keep), recursive = TRUE, showWarnings = FALSE); saveRDS(x, keep); say("the sums are kept in ", keep) }
  }
  info <- x$info; z <- slc_lines(x, sprintf("%06d", info$lines), s0, sx); say("read")
  rev <- tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1L], error = function(e) NA_character_); meta <- list(script = "analysis/sigma_line_census.R", release = sub("^v(\\d)(\\d+)(\\d)$", "v\\1.\\2.\\3", rel), rows = info$rows, years = range(info$years), slope = sx$SXP_SLOPE[[1L]], slope_se = sx$SXP_SLOPE_SE, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), minutes = round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1))
  json <- get_arg("--json", file.path(root, sprintf("results/sigma_line_census_%s.json", rel))); md <- get_arg("--md", file.path(root, sprintf("docs/results/sigma_line_census_%s.md", rel))); for (p in c(json, md)) dir.create(dirname(p), recursive = TRUE, showWarnings = FALSE); tb <- get_arg("--table"); if (!is.null(tb)) fwrite(z$table, tb)
  write_json(c(list(meta = meta), z[setdiff(names(z), "table")], list(lines = z$table[, .(line, n, sigma = round(sigma, 4), early = round(early, 4), late = round(late, 4))])), json, auto_unbox = TRUE, digits = 8, na = "null"); L <- slc_md(z, meta, s0$.spc_ci); writeLines(enc2utf8(L), md, useBytes = TRUE); say("done"); writeLines(c("", L[-(1:4)], "", paste("->", md)))
}
