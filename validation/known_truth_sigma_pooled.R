#!/usr/bin/env Rscript
# ===========================================================================
# validation/known_truth_sigma_pooled.R  (patch 0201)
#
# Panels whose truth is known, for two questions and the rules that read them
# (docs/next_session_queue.md, (l)):
#   products  does sigma, solved once per product from the moments of all its markets
#             (analysis/sigma_pooled.R), order the products better than the released
#             settings do, and can that be seen without knowing the truth?
#   lines     can it be seen whether the HS6 lines of a heading differ in sigma
#             (analysis/sigma_line_census.R)?
#
# The panels: 36 products or lines, 45 countries, 1995-2024, with one-off errors of
# BACI's kind. Unless said otherwise prices and sales move as BACI's do (the middle
# kind of validation/known_truth_sigma_level.R: nearly flat supply, and demand that goes
# up where costs do).
#   Products, four seeds a kind, read as one panel of 144 products:
#     plain     products differ in sigma, and in nothing else that matters here;
#     volatile  also in how much demand and costs move (s.d. 0.25 in logs, each);
#     uneven    also in how closely demand goes with costs, which the pooled sigma
#               takes to be the same for all (s.d. 0.3 on Fisher's scale);
#     textbook  what the pipeline assumes: demand and costs unrelated, supply steep. The
#               pooled sigma assumes the opposite.
#   Lines, four to a heading, six seeds a kind, read as one panel of 216 lines:
#     lines     the lines of a heading differ in sigma (s.d. 0.25 in ln(sigma - 1)), and
#               headings as much again;
#     volatile  the lines of a heading share its sigma and differ in volatility;
#     uneven    they share it and differ in how closely demand goes with costs.
# None of the seeds had been used before the rule was written.
#
# The released settings run on every panel of products up to the solved sigmas
# (--stage2-sigma-only); the product's sigma is made from them as the release does.
# The outside measure is given the panel's supply slope, and kappa its median sigma.
#
# READING (fixed 2026-12-30, before the first of these panels was read). Both questions
# may be asked of BACI if
#   K1  BETTER is said of at least two of plain, volatile and uneven;
#   K2  over the four kinds of products BETTER is said only where the pooled sigma goes
#       with the truth more closely than the released one, and WORSE only where less;
#   K3  BORNE OUT is said of `lines`;
#   K4  and of neither `volatile` nor `uneven`.
# K1 failed, the other three hold. K1 and K2 are about the products' rule, K3 and K4 about
# the lines'. So the products are not compared on BACI, and the lines are read there. That
# was decided with these panels read, and before any number by line on all of BACI.
# analysis/sigma_line_census.R runs only while K3 and K4 hold in this script's record.
#
# Usage (repo root; local, no EC2; about an hour and a half on one core with --run, 2 min without):
#   Rscript validation/known_truth_sigma_pooled.R --out DIR [--run] [--kinds plain,volatile,uneven,textbook]
#       [--ncores 1] [--json results/known_truth_sigma_pooled.json] [--md docs/results/known_truth_sigma_pooled.md] [--rev TEXT]
# --run makes the panels and runs that are missing (of --kinds only, if given; the lines need no run).
# --rev names the revision in the record, for a tree that is not committed.
# ===========================================================================

suppressPackageStartupMessages({ library(data.table); library(jsonlite) })

KTC_IMPORTERS <- 45L
KTC_PRODUCTS <- list(plain = 20261071:20261074, volatile = 20261075:20261078, uneven = 20261079:20261082, textbook = 20261083:20261086)
KTC_LINES <- list(lines = 20261087:20261092, volatile = 20261093:20261098, uneven = 20261099:20261104)
KTC_VOLATILE <- list(shock_good_sd = 0.25)                                   # as validation/known_truth_shock_variances.R
KTC_UNEVEN <- list(shock_cor_good_sd = 0.3)                                  # the middle kind's correlation is 0.87: 0.78 to 0.93 between the 16th and the 84th percentile
KTC_TEXTBOOK <- list(shock_scale = 3, good_sd = 0.7, importer_sd = 0.5, within_sd = 0.35, exporter_cost = 0.1, exporter_demand = 0.15)      # a median gamma of 0.7; the outside measure needs costs that all of an exporter's products share
KTC_LEFT <- 50L                                                              # flows of other chapters behind an exporter's averages (200 on BACI)

ktc_file <- function(out, set, kind, seed) file.path(out, set, sprintf("%s_%d.rds", kind, seed))

#' One panel. @param set "products" or "lines". @param e the sourced generator (sb) and the settings (h, t, v) of earlier harnesses.
#' @return its file: raw; truth: good, head (lines only), sigma, the mean over the importers weighted by their flows of 100 thousand or more; slope: that of supply, over the
#'   same flows; dir: its BACI folder, which products keep for the pipeline.
ktc_panel <- function(out, set, kind, seed, e) {
  f <- ktc_file(out, set, kind, seed); if (file.exists(f)) return(f); dir.create(dirname(f), recursive = TRUE, showWarnings = FALSE); w <- sub("[.]rds$", "", f); tmp <- file.path(w, "tmp"); on.exit(unlink(tmp, recursive = TRUE), add = TRUE); a <- file.path(tmp, "BACI_HS92_V202601"); b <- file.path(w, "BACI_HS92_V202601"); n <- KTC_IMPORTERS
  how <- c(if (kind == "textbook") KTC_TEXTBOOK else c(e$v$KTV_COMMON, e$v$KTV_KINDS$middle), switch(kind, volatile = KTC_VOLATILE, uneven = KTC_UNEVEN)); L <- NULL
  if (set == "products") how <- c(how, list(lines = e$h$ktp_lines(), sigma_good_sd = e$t$KTT_SIGMA_GOOD_SD)) else { L <- ktc_lines(unique(e$h$ktp_lines()$hs4), kind, seed); how <- c(how, list(lines = data.table(hs4 = L$good, hs6 = paste0(L$good, "00"), uv_rel = 1), sigma_good = stats::setNames(L$effect, L$good))) }
  tr <- do.call(e$sb$make_synthetic_baci_dir, c(list(a, countries = e$h$KTP_COUNTRIES[seq_len(n)], seed = seed, p_trade = 10.5 / (n - 1)), how)); e$sb$add_one_off_error(a, b, seed, exporter_sd = e$v$KTV_ERROR); raw <- e$v$ktv_raw(b); raw[, `:=`(importer = as.integer(importer), exporter = as.integer(exporter))]; big <- raw[cusval >= 100, .N, by = .(importer, exporter, good)]
  s <- as.data.table(tr$sigma)[, .(importer = as.integer(importer), good = as.character(good), s = sigma_true)][big, on = .(importer, good), nomatch = NULL][, .(sigma = sum(s * N) / sum(N)), by = good]
  slope <- as.data.table(tr$gamma)[, .(importer = as.integer(importer), exporter = as.integer(exporter), good = as.character(good), s = gamma_true / (1 + gamma_true))][big, on = .(importer, exporter, good), nomatch = NULL][, sum(s * N) / sum(N)]
  if (!is.null(L)) { raw[, good := L$line[match(good, L$good)]]; s <- L[s, .(good = line, head = substr(line, 1L, 4L), sigma = i.sigma), on = "good"]; unlink(w, recursive = TRUE) }
  saveRDS(list(raw = raw, truth = s, slope = slope, dir = if (is.null(L)) b), f); f
}

#' A panel's 36 lines, four to a heading: good (the code it is generated under), line, effect on ln(sigma - 1).
ktc_lines <- function(goods, kind, seed) {
  L <- data.table(good = goods)[, h := (.I - 1L) %/% 4L + 1L][, line := sprintf("%02d01%d0", 10L + h, seq_len(.N)), by = h]; set.seed(seed + 90001L); s <- if (kind == "lines") c(0.25, 0.25) else c(0.35, 0); L[, effect := stats::rnorm(1L, 0, s[1L]), by = h]; if (s[2L] > 0) L[, effect := effect + stats::rnorm(.N, 0, s[2L])]; L[]
}

#' The seeds of a kind as one panel, each with products and countries of its own (chapters may be shared: no exporter sells in two panels).
#' @param sigma for products: what the release would publish for each panel (good, sigma) and the share of a product's markets at the cap (cap), a list.
#' @return raw, truth (good, sigma, and head or published and cap), slope.
ktc_stack <- function(files, sigma = NULL) {
  p <- lapply(files, readRDS); goods <- sort(unique(p[[1L]]$truth$good)); line <- nchar(goods[1L]) == 6L; ch <- as.integer(substr(goods, 1L, 2L)); k <- stats::ave(seq_along(goods), ch, FUN = seq_along); if (!line && max(k) * length(p) > 99L) stop("too many panels to give each product a code of its own")
  new <- function(g, j) { i <- match(g, goods); if (line) sprintf("%02d%s", ch[i] + 10L * (j - 1L), substr(goods[i], 3L, 6L)) else sprintf("%02d%02d", ch[i], (j - 1L) * max(k) + k[i]) }
  raw <- rbindlist(lapply(seq_along(p), function(j) copy(p[[j]]$raw)[, `:=`(good = new(good, j), importer = importer + 10000L * j, exporter = exporter + 10000L * j)])); tr <- rbindlist(lapply(seq_along(p), function(j) { t <- copy(p[[j]]$truth); if (!is.null(sigma)) { y <- sigma[[j]]; m <- match(as.integer(t$good), as.integer(y$good)); set(t, j = "published", value = y$sigma[m]); set(t, j = "cap", value = y$cap[m]) }; t[, good := new(good, j)]; if (line) t[, head := substr(good, 1L, 4L)]; t }), use.names = TRUE)
  list(raw = raw, truth = tr[order(good)], slope = mean(vapply(p, `[[`, 0, "slope")))
}

.ktc_error <- function(a, b) stats::median(abs(log(a - 1) - log(b - 1)))

#' A kind of products, read by the rule. @return one row: how either sigma, and the share of a product's markets at the cap, goes with the truth; gap, difference and verdict.
ktc_read_products <- function(x, s0, sx, pr) {
  code <- pr$prc_code(copy(x$raw)); t <- x$truth[match(code$goods, good)]; z <- s0$spc_products(code, t$published, sx, pr, level = stats::median(t$sigma), slope = x$slope, slope_se = 0, left = KTC_LEFT); g <- z$gaps[half == "both"]; at <- function(o, nt) g[order == o & net == nt]
  data.table(products = z$read, true = stats::median(t$sigma), released = stats::median(t$published), r_released = s0$.spc_rank(t$published, t$sigma)$r, r_pooled = s0$.spc_rank(z$table$sigma, t$sigma)$r, cap = mean(t$cap), r_cap = s0$.spc_rank(t$cap, t$sigma)$r, error_released = .ktc_error(t$published, t$sigma), error_pooled = .ktc_error(z$table$sigma, t$sigma), kappa = z$kappa,
             gap_pooled = at("pooled", FALSE)$est, gap_released = at("published", FALSE)$est, diff = at("difference", FALSE)$est, lo = at("difference", FALSE)$lo, hi = at("difference", FALSE)$hi, diff_net = at("difference", TRUE)$est, lo_net = at("difference", TRUE)$lo, hi_net = at("difference", TRUE)$hi, reading = z$reading)
}

#' A kind of lines. The median line is given the panel's own median; half, twice: what is said with sigma - 1 at half and at twice that.
ktc_read_lines <- function(x, s0, sl, sx, pr) {
  code <- pr$prc_code(copy(x$raw)); t <- x$truth[match(code$goods, good)]; tmp <- NULL; z <- sl$slc_lines(sl$slc_sums(list(n = 1L, get = function(k) code$d), function(k, y) tmp <<- y, function(k) tmp, code$goods, code$countries, range(code$d$year), s0, sx, pr, left = KTC_LEFT), code$goods, s0, sx, level = stats::median(t$sigma), slope = x$slope, slope_se = 0)
  g <- z$gaps[half == "both"]; dv <- function(v) v - stats::ave(v, t$head); y <- log(t$sigma - 1); s <- log(z$table$sigma - 1); data.table(lines = z$read, headings = z$headings, true_spread = sqrt(sum(dv(y)^2) / (length(y) - uniqueN(t$head))), r_within = stats::cor(dv(s), dv(y), method = "spearman"), halves = z$halves$r, gap = g$est[!g$net], lo = g$lo[!g$net], hi = g$hi[!g$net], gap_net = g$est[g$net], lo_net = g$lo[g$net], hi_net = g$hi[g$net], own = g$own[!g$net], reading = z$reading, at_half = z$levels$reading[1L], at_twice = z$levels$reading[2L])
}

ktc_reading <- function(p, l) {
  better <- p$r_pooled > p$r_released; k <- c(K1 = sum(p$reading == "BETTER" & p$kind != "textbook") >= 2L, K2 = all(better[p$reading == "BETTER"]) && !any(better[p$reading == "WORSE"]), K3 = l[kind == "lines"]$reading == "BORNE OUT", K4 = !any(l[kind != "lines"]$reading == "BORNE OUT")); c(as.list(k), list(holds = all(k), products = k[["K1"]] && k[["K2"]], lines = k[["K3"]] && k[["K4"]]))
}

ktc_md <- function(p, l, r, meta) {
  f <- function(v, d = 2) ifelse(is.finite(v), formatC(v, digits = d, format = "f"), "--"); i <- function(a, lo, hi) sprintf("%s [%s, %s]", f(a), f(lo), f(hi))
  c("# Sigma solved once per product or line: what the two rules say where the truth is known (patch 0201)", "", sprintf("Generated by `validation/known_truth_sigma_pooled.R` (rev %s, %s). Panels, questions and the rule for reading them: its header.", meta$git_rev, meta$timestamp), "",
    sprintf("**%s; %s.** K1 %s, K2 %s, K3 %s, K4 %s.", if (r$products) "The products may be compared on BACI" else "The products are not to be compared on BACI", if (r$lines) "the lines may be read there" else "nor the lines to be read there", if (r$K1) "holds" else "fails", if (r$K2) "holds" else "fails", if (r$K3) "holds" else "fails", if (r$K4) "holds" else "fails"), "", "## Products", "",
    "| kind | true sigma, released (medians) | a product's markets at the cap | their share's rank correlation with the true sigma | rank correlation with the truth: released | pooled | error in ln(sigma - 1), median product: released | pooled | gap between the thirds: released | pooled | pooled less released [95% interval] | exporters' own averages taken out | said |", "|---|---|---|---|---|---|---|---|---|---|---|---|---|",
    p[, sprintf("| %s | %s, %s | %.0f%% | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |", kind, f(true), f(released), 100 * cap, f(r_cap), f(r_released), f(r_pooled), f(error_released), f(error_pooled), f(gap_released), f(gap_pooled), i(diff, lo, hi), i(diff_net, lo_net, hi_net), reading)], "", "The pooled sigma's error leaves out the level, which is set to the panel's own.", "", "## Lines", "",
    "| kind | lines, headings | true spread in a heading | the lines' deviations with the true ones | with those of the other half of the years | gap between the thirds [95% interval] | exporters' own averages taken out | in the lines' own sigma | said | with sigma - 1 at half, at twice |", "|---|---|---|---|---|---|---|---|---|---|",
    l[, sprintf("| %s | %d, %d | %s | %s | %s | %s | %s | %s | %s | %s, %s |", kind, lines, headings, f(true_spread), ifelse(kind == "lines", f(r_within), "--"), f(halves), i(gap, lo, hi), i(gap_net, lo_net, hi_net), f(own), reading, at_half, at_twice)], "", "Lines that share a heading's sigma still differ a little (`true spread`), because each importer has a sigma of its own and a line's is their mean.")
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE); get_arg <- function(flag, default = NULL) { i <- match(flag, args); if (is.na(i) || i == length(args)) default else args[i + 1L] }
  root <- normalizePath(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1L])), ".."), winslash = "/"); out <- get_arg("--out"); if (is.null(out)) stop("usage: Rscript validation/known_truth_sigma_pooled.R --out DIR [--run] [--kinds plain,volatile,uneven,textbook] [--ncores 1] [--json F] [--md F] [--rev TEXT]", call. = FALSE)
  src <- function(f) { e <- new.env(); sys.source(file.path(root, f), envir = e); e }; say <- function(...) cat(sprintf("[%s] ", format(Sys.time(), "%H:%M:%S")), ..., "\n", sep = ""); run_dir <- function(k, s) file.path(sub("[.]rds$", "", ktc_file(out, "products", k, s)), "run"); solved <- function(d) list.files(d, "_country_hs4_sigma_update_pass1[.]csv$", full.names = TRUE)
  if ("--run" %in% args) {
    e <- list(sb = src("validation/synthetic_baci.R"), h = src("validation/known_truth_product_ranking.R"), t = src("validation/known_truth_sigma_target.R"), v = src("validation/known_truth_sigma_level.R")); kt <- src("validation/known_truth_stage2.R"); kt$kt_source(root, kt); l <- src("validation/known_truth_release.R"); kinds <- strsplit(get_arg("--kinds", paste(names(KTC_PRODUCTS), collapse = ",")), ",")[[1L]]
    for (k in kinds) for (s in KTC_PRODUCTS[[k]]) { f <- ktc_panel(out, "products", k, s, e); d <- run_dir(k, s); if (!length(solved(d))) kt$kt_run(root, readRDS(f)$dir, d, c("--stage2-sigma-only", l$KTL_FLAGS), as.integer(get_arg("--ncores", "1")), defaults_of = NULL); say("products, ", k, ", ", s) }
    if (!is.null(get_arg("--kinds"))) { say("made; read them all without --kinds"); quit(save = "no") }; for (k in names(KTC_LINES)) for (s in KTC_LINES[[k]]) { ktc_panel(out, "lines", k, s, e); say("lines, ", k, ", ", s) }
  }
  s0 <- src("analysis/sigma_pooled.R"); sl <- src("analysis/sigma_line_census.R"); sx <- src("analysis/sigma_exporter_prices_census.R"); pr <- src("analysis/price_response_census.R"); up <- src("R/sigma_update.R"); K <- new.env(); for (x in parse(file.path(root, "R/parse_cli.R"), keep.source = FALSE)) if (is.call(x) && identical(x[[1L]], as.name("<-")) && identical(x[[2L]], as.name("SIGMA_PRODUCT_K"))) eval(x, K)
  release <- function(k, s) { d <- fread(solved(run_dir(k, s)), colClasses = list(character = "good")); at <- d[, .(cap = mean(status == "ceiling")), by = good]; at[up$sigma_targets(d, "product", product_k = K$SIGMA_PRODUCT_K)$by_good[, .(good, sigma)], on = "good"] }
  p <- rbindlist(lapply(names(KTC_PRODUCTS), function(k) { S <- KTC_PRODUCTS[[k]]; x <- cbind(kind = k, ktc_read_products(ktc_stack(vapply(S, function(s) ktc_file(out, "products", k, s), ""), lapply(S, function(s) release(k, s))), s0, sx, pr)); say("products, ", k, ": ", x$reading); x }))
  q <- rbindlist(lapply(names(KTC_LINES), function(k) { x <- cbind(kind = k, ktc_read_lines(ktc_stack(vapply(KTC_LINES[[k]], function(s) ktc_file(out, "lines", k, s), "")), s0, sl, sx, pr)); say("lines, ", k, ": ", x$reading); x })); r <- ktc_reading(p, q)
  rev <- get_arg("--rev", tryCatch(system2("git", c("-C", shQuote(root), "rev-parse", "--short", "HEAD"), stdout = TRUE, stderr = FALSE)[1L], error = function(e) NA_character_)); meta <- list(script = "validation/known_truth_sigma_pooled.R", products = KTC_PRODUCTS, lines = KTC_LINES, git_rev = rev, timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"))
  json <- get_arg("--json", file.path(root, "results/known_truth_sigma_pooled.json")); md <- get_arg("--md", file.path(root, "docs/results/known_truth_sigma_pooled.md")); for (f in c(json, md)) dir.create(dirname(f), recursive = TRUE, showWarnings = FALSE)
  write_json(list(meta = meta, reading = r, products = p, lines = q), json, auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null"); L <- ktc_md(p, q, r, meta); writeLines(enc2utf8(L), md, useBytes = TRUE); writeLines(c("", L[-(1:4)], "", paste("->", md)))
}
