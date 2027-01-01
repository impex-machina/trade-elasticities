# ============================================================================
# test-supply-level-0193.R  (patch 0193)
#
# Prices say that the published gammas are far too high
# (analysis/price_response_census.R), and README, record and card say so. Locks:
#   1. the wording: what scripts/build_readme.R makes of a census, when it names
#      the table, when it says nothing and when it refuses;
#   2. README, record, card, methodology and queue carry the numbers of the
#      committed records, and the card the README's paragraph word for word;
#   3. validation/known_truth_flat_supply.R: its rule, its levels, its record;
#   4. analysis/price_response_census.R: a product with too few importers has no
#      slope of its own (one with a single importer made the summary NaN), and the
#      committed report is what the script makes of the committed numbers;
#   5. no script prints a whole report in one call: R stopped on Windows at the
#      4,095th character of one (2026-12-28).
# ============================================================================

.sl_root <- function() dirname(locate_source_dir())
.sl_rd <- function(...) paste(gsub("\r$", "", readLines(file.path(.sl_root(), ...), warn = FALSE, encoding = "UTF-8")), collapse = "\n")
.sl_flat <- function(x) gsub("\\s+", " ", x)
.sl_js <- function(f) jsonlite::fromJSON(file.path(.sl_root(), "results", f), simplifyVector = FALSE)
.sl_b <- function() { b <- new.env(); for (x in parse(file.path(.sl_root(), "scripts", "build_readme.R"), keep.source = FALSE)) if (is.call(x) && identical(x[[1]], as.name("<-")) && is.call(x[[3]]) && identical(x[[3]][[1]], as.name("function"))) eval(x, b); b$PRICES <- new.env(); sys.source(file.path(.sl_root(), "R", "price_studies.R"), envir = b$PRICES); b }          # patch 0207: PRICES
.sl_has <- function(text, ...) for (x in c(...)) testthat::expect_true(grepl(x, text, fixed = TRUE), info = x)
.sl_census <- function(pairs = "TOO HIGH") {
  row <- function(sample, years, lag, v, implied) list(sample = sample, years = years, lag = lag, response = v[1], lo = v[2], hi = v[3], implied = implied)
  list(meta = list(), reading = list(pairs = pairs, together = "UNCLEAR", products = "PARTLY"), factor = list(response = 0.0124, lo = 0, hi = 0.0341),
       pairs = list(row("all", "all", 1L, c(0.03, 0.01, 0.05), 0.4), row("all", "all", 3L, c(0.0123, -0.0081, 0.0327), 0.42), row("all", "all", 5L, c(0.005, -0.01, 0.02), 0.43), row("small", "all", 3L, c(0.04, 0.02, 0.0612), 0.43), row("no_importer_year", "all", 3L, c(0.09, 0.08, 0.1), 0.4)),
       together = list(row("all", "all", 1L, c(0.13, 0.1, 0.16), 0.6), row("all", "all", 3L, c(0.14, 0.11, 0.17), 0.7), row("all", "all", 5L, c(0.12, 0.08, 0.16), 0.7)),
       products = list(list(lag = 1L, halves = 0.1), list(lag = 3L, halves = 0.41, halves_lo = 0.33, halves_hi = 0.5, with_published = 0.12, with_published_lo = -0.05, with_published_hi = 0.2)))
}
.sl_kf <- function(holds = TRUE) list(meta = list(rule = list(cor = 0.4)), reading = list(holds = holds), runs = list(list(cor = 0.4, gamma = 0.5, gamma_true = 0.04, products_sigma_r = 0.9, products_sigma_error = 0.1, products_gamma_r = 0.3, products_tariff_r = 0.4),
  list(cor = 0.4, gamma = 0.6, gamma_true = 0.04, products_sigma_r = 1, products_sigma_error = 0.2, products_gamma_r = 0.5, products_tariff_r = 0.5), list(cor = 0, gamma = 9, gamma_true = 9, products_sigma_r = 9, products_sigma_error = 9, products_gamma_r = 9, products_tariff_r = 9)))

test_that("the README's words come from the census: its numbers, the table it was made on, and no words for another reading", {
  b <- .sl_b(); b$release_tag <- "v0.99.9"; p <- b$pick_price_response(list(price_response_census_v0999 = .sl_census(), price_response_census_v0161 = .sl_census(), known_truth_price_response = list()))
  expect_identical(p[c("key", "vintage", "fresh")], list(key = "price_response_census_v0999", vintage = "v0.99.9", fresh = TRUE)); expect_null(b$pick_price_response(list(known_truth_price_response = list())))
  t <- b$supply_level_text(p); .sl_has(t, "rises by 0.01% (95% interval \u22120.01 to 0.03), not by the 0.42% that the estimated \u03b3 imply. To match, every \u03b3 would have to be multiplied by 0.01, or by 0.03 at most. So supply is close to perfectly elastic as far as average prices between two countries show, and", "A single supplier is another matter.", "for comparison with papers that use the method."); expect_match(t, "that use the method[.]$")
  u <- b$supply_level_bullet(p, .sl_kf()); .sl_has(u, "rises by 0.012% (95% interval \u22120.008 to 0.033) over three years, not by the 0.42% that the estimated \u03b3 imply. Over", "multiplied by 0.012 (0 to 0.034). The estimation cannot tell: where true supply is nearly flat it returns a median \u03b3 of 0.55 all the same", "The supply files are for comparison: do not use their levels (`docs/results/price_response_census_v0999.md`; record \u00a714).")
  expect_match(u, "^- [*][*]The level"); expect_match(u, "\n$"); expect_false(grepl("cannot tell", b$supply_level_bullet(p, NULL)))
  v <- b$supply_level_record(p, .sl_kf()); .sl_has(v, "0.030% (95% interval 0.010 to 0.050) / 0.012% (\u22120.008 to 0.033) / 0.005% (\u22120.010 to 0.020); the published \u03b3 imply 0.40, 0.42 and 0.43%.", "it lies between 0.040% and 0.040%, and no upper end exceeds 0.061%", "(median \u03b3 0.04) the released configuration returns 0.55", "correlates with the true one at 0.95 and is off by 0.15", "at 0.40 and 0.45 (",
    "0.130% (0.100 to 0.160) / 0.140% (0.110 to 0.170) / 0.120% (0.080 to 0.160), above zero in every reading: 20% of what", "by the rule UNCLEAR", "rank correlation of 0.41 (0.33 to 0.50) (PARTLY) and go with the products' published \u03b3 at 0.12 (\u22120.05 to 0.20)")
  expect_match(b$level_note(p, "low"), "Its level is far too low: do not use it"); .sl_has(b$release_truth_support(list(meta = list(seeds = 1:3, products = 36L, importers = 45L), runs = lapply(1:2, function(i) list(error = "baci", arm = "release", products_sigma_r = 0.8, products_gamma_r = 0.5, products_tariff_r = 0.7, within_good_gamma_r = 0.3, within_good_tariff_r = 0.2, within_r = 0.1))), .sl_kf(), p), "the products' three are 0.95, 0.40 and 0.45", "it goes with their own price response at a rank correlation of 0.12 (95% interval \u22120.05 to 0.20).")
  # a later release whose gammas the census has not read: every sentence with a published number names the table
  b$release_tag <- "v0.99.10"; q <- b$pick_price_response(list(price_response_census_v0999 = .sl_census())); expect_false(q$fresh); for (x in list(b$supply_level_text(q), b$supply_level_bullet(q, NULL), b$supply_level_record(q, NULL))) .sl_has(x, ", measured on the v0.99.9 table")
  b$shipped_sha256 <- function(...) "ab"; z <- .sl_census(); z$meta$stage2b_sha256 <- "AB"; expect_true(b$pick_price_response(list(price_response_census_v0999 = z))$fresh); z$meta$stage2b_sha256 <- "ac"; expect_false(b$pick_price_response(list(price_response_census_v0999 = z))$fresh)
  # (patch 0196) a release whose two files are the measured release's table, value for value: its gammas are the measured ones
  s <- function(from, sha) list(price_response_census_v0999 = .sl_census(), country_table_split = list(meta = list(from = from), main = list(sha256 = sha))); expect_true(b$pick_price_response(s("v0.99.9", "AB"))$fresh); for (v in list(s("v0.99.8", "ab"), s("v0.99.9", "ac"), s(NULL, "ab"))) expect_false(b$pick_price_response(v)$fresh)
  # no census, no words; another reading or a sigma in doubt, no build
  for (x in list(b$supply_level_text(NULL), b$level_note(NULL, "low"), b$supply_level_bullet(NULL, NULL), b$supply_level_record(NULL, NULL))) expect_identical(x, "")
  p$data <- .sl_census("IN LINE"); for (f in list(b$supply_level_text, function(p) b$supply_level_bullet(p, NULL), function(p) b$supply_level_record(p, NULL), function(p) b$level_note(p, "low"))) expect_error(f(p), "only TOO HIGH has a wording"); p$data <- .sl_census(); expect_error(b$supply_level_record(p, .sl_kf(FALSE)), "sigma is in doubt")
  z <- .sl_census(); z$pairs <- z$pairs[-2]; p$data <- z; expect_error(b$supply_level_text(p), "0 rows 'all, all, 3 years' in pairs")
})

test_that("README, record, card, methodology and queue carry the committed records", {
  skip_if_not_installed("jsonlite"); b <- .sl_b(); man <- utils::read.csv(file.path(.sl_root(), "data", "manifest.csv"), stringsAsFactors = FALSE); b$release_tag <- b$manifest_release_tag(man$hf_url); b$shipped_sha256 <- function(...) tolower(man$sha256[grepl("stage2b/.*_fixed_sigma\\.rds$", man$local_path)])
  f <- list.files(file.path(.sl_root(), "results"), "^price_response_census_v[0-9]+[.]json$"); expect_true("price_response_census_v0161.json" %in% f); f <- c(f, intersect("country_table_split.json", list.files(file.path(.sl_root(), "results")))); p <- b$pick_price_response(stats::setNames(lapply(f, .sl_js), sub("[.]json$", "", f))); kf <- .sl_js("known_truth_flat_supply.json")
  g <- list.files(file.path(.sl_root(), "results"), "^exporter_supply_census_v[0-9]+[.]json$"); x <- b$pick_exporter_supply(stats::setNames(lapply(g, .sl_js), sub("[.]json$", "", g)))      # patch 0195
  readme <- .sl_rd("README.md"); card <- .sl_rd("docs", "hf_dataset_card.md"); rec <- .sl_rd("docs", "known_limitations_record.md"); m <- .sl_rd("docs", "methodology", "stage2_country.md"); q <- .sl_rd("docs", "measurement_log.md")
  s2 <- .sl_js("stage2b_summary.json"); lead <- b$supply_level_text(p, x, s2$gamma_median); expect_false(identical(lead, b$supply_level_text(p, x))); .sl_has(lead, sprintf("a larger number, %.2f at the median.)", s2$gamma_median)); .sl_has(readme, lead, b$supply_level_bullet(p, kf, x), b$release_truth_support(.sl_js("known_truth_release.json"), kf, p, .sl_js("known_truth_sigma_level.json"))); .sl_has(rec, b$supply_level_record(p, kf, x, .sl_js("known_truth_order_size.json"))); .sl_has(card, lead)
  for (x in list(readme, card)) { L <- strsplit(x, "\n", fixed = TRUE)[[1]]; i <- which(startsWith(L, lead)); expect_length(i, 1L); expect_true(startsWith(L[i - 2L], "| **Import share** |") && startsWith(L[i + 2L], "**\u03c3 tells products apart, but its level is too high")); expect_gt(which(startsWith(L, "**Who faces what.**")), i + 2L); .sl_has(.sl_flat(x), "Do not take supply elasticities, market power or tariffs from it") }
  for (k in c("supply_elasticity", "gamma", "opt_tariff")) for (x in list(sub("(?s)\n## Supply by product\n.*$", "", .sl_rd("docs", "codebook.md"), perl = TRUE), card)) { L <- strsplit(x, "\n", fixed = TRUE)[[1]]; r <- L[grepl(sprintf("^\\| `%s`[ ,]", k), L)]; expect_length(r, 1L); .sl_has(tolower(r), sprintf("far too %s: do not use it", if (k == "supply_elasticity") "low" else "high")) }
  # the documents written by hand quote v0.16.1's census, whatever comes later
  z <- .sl_js("price_response_census_v0161.json"); expect_identical(z$reading$pairs, "TOO HIGH"); expect_identical(z$reading$together, "UNCLEAR"); expect_length(z$reading$above, 0L); expect_equal(z$rows, 113781209); n <- function(x, d, minus) { y <- formatC(x, digits = d, format = "f"); if (minus) sub("-", "\u2212", y) else y }
  row <- function(part, lag) Filter(function(x) x$sample == "all" && x$years == "all" && x$lag == lag, z[[part]])[[1]]; iv <- function(x, unit = "%", minus = TRUE) sprintf("%s%s (%s to %s)", n(x$response, 3, minus), unit, n(x$lo, 3, minus), n(x$hi, 3, minus)); g2 <- function(v) trimws(formatC(as.numeric(v), digits = 2, format = "g")); a <- row("pairs", 3); d <- row("together", 3)
  for (part in c("pairs", "together")) { .sl_has(m, paste(iv(row(part, 1), ""), iv(row(part, 3), ""), iv(row(part, 5), ""), sep = " | ")); .sl_has(q, sprintf("%s, %s and %s", iv(row(part, 1), minus = FALSE), iv(row(part, 3), minus = FALSE), iv(row(part, 5), minus = FALSE))) }
  old <- .sl_flat(paste(card_lines(.sl_root()), collapse = "\n"))          # patch 0206: the notes the card carried are in docs/releases.md
  .sl_has(old, sprintf("its price there rises by %s over three years", iv(a)), sprintf("The published \u03b3 imply %s%%.", n(a$implied, 2, FALSE)), sprintf("multiplied by %s, or by %s at most", g2(z$factor$response), g2(z$factor$hi)), sprintf("an exporter's prices had risen by %s for each 1%%", iv(d)))
  .sl_has(m, sprintf("multiplied by %s (%s to %s)", g2(z$factor$response), g2(z$factor$lo), g2(z$factor$hi)), sprintf("an inverse elasticity of %s (%s to %s)", n(d$response / (1 - d$response), 3, FALSE), n(d$lo / (1 - d$lo), 3, FALSE), n(d$hi / (1 - d$hi), 3, FALSE)))
  .sl_has(q, sprintf("(a) TOO HIGH, (b) UNCLEAR, the products' order %s.", z$reading$products), "(i) *The supply side leaves the main table -- the author's decision of 2026-12-29, patch 0196, release v0.17.0.*"); for (x in c("4. **What becomes of the supply side**", "The fourth is being measured", "To be measured first: the", "4. **What to build the supply side on**")) expect_false(grepl(x, q, fixed = TRUE)); expect_false(grepl("Until this is settled", m, fixed = TRUE)); expect_true(all(vapply(z$together, function(x) x$lo > 0, NA)))
  top <- Filter(function(x) x$sample != "no_importer_year", z$pairs); expect_true(all(vapply(top, function(x) x$hi < x$implied / 2, NA))); .sl_has(q, sprintf("the highest upper end is %s%%", n(max(vapply(top, `[[`, 0, "hi")), 3, FALSE)))
  # what flat supply does to the rest: the same three documents
  h <- function(k) n(b$.kf_mean(kf, k), 2, FALSE); .sl_has(.sl_flat(card), sprintf("at %s and %s where supply is nearly flat", h("products_gamma_r"), h("products_tariff_r"))); .sl_has(old, sprintf("it returns a median \u03b3 of %s all the same", h("gamma")))
  .sl_has(m, sprintf("puts at %s in place of %s, the products' \u03c3 correlates with the true one at %s and is off by %s", h("gamma"), h("gamma_true"), n(kf$reading$sigma_r, 2, FALSE), n(kf$reading$sigma_error, 2, FALSE))); .sl_has(q, sprintf("it holds**, %s and %s", n(kf$reading$sigma_r, 2, FALSE), n(kf$reading$sigma_error, 2, FALSE)))
})

test_that("the rule on sigma where supply is flat, by hand, and its record", {
  skip_if_not_installed("jsonlite"); e <- new.env(); sys.source(file.path(.sl_root(), "validation", "known_truth_flat_supply.R"), envir = e); dt <- data.table::data.table
  s <- dt(seed = c(20261021L, 20261022L, 20261023L, 20261022L), cor = c(0.4, 0.4, 0.4, 0), products_sigma_r = c(0, 0.9, 0.7, 0), products_sigma_error = c(9, 0.1, 0.3, 9))
  r <- e$ktf_reading(s); expect_equal(r, list(runs = 2L, sigma_r = 0.8, sigma_error = 0.2, holds = TRUE)); expect_false(e$ktf_reading(data.table::copy(s)[2, products_sigma_r := 0.89])$holds); expect_false(e$ktf_reading(data.table::copy(s)[3, products_sigma_error := 0.31])$holds); expect_identical(e$ktf_reading(s[1])$holds, NA)
  h <- new.env(); sys.source(file.path(.sl_root(), "validation", "known_truth_product_ranking.R"), envir = h); key <- data.table::CJ(good = c("0101", "0202", "0303"), importer = 1:2, exporter = 3:4)
  tab <- data.table::copy(key)[, `:=`(gamma = c(0.5, 0.6, 0.7)[match(good, unique(good))], sigma = c(3, 4, 6)[match(good, unique(good))], avg_trade = 1, tier = 1L, convergence = 0L, opt_tariff = 0.3, trim_reason = NA_character_)]; tab <- rbind(tab, data.table::copy(tab)[rep(1L, 9L)][, `:=`(exporter = 5:13, sigma = 99, gamma = 99, trim_reason = "gamma_hi")])          # rows the trim took out count for nothing
  truth <- list(gamma = data.table::copy(key)[, gamma_true := 0.04], sigma = unique(key[, .(importer, good)])[, sigma_true := 3.5]); x <- e$ktf_levels(tab, truth, h, function(g, s, w) mean(g)); expect_equal(x, list(gamma = 0.6, gamma_true = 0.04, tariff = 0.3, tariff_true = 0.04, sigma = 4, sigma_true = 3.5))
  z <- jsonlite::fromJSON(file.path(.sl_root(), "results", "known_truth_flat_supply.json")); runs <- data.table::as.data.table(z$runs); expect_equal(e$ktf_reading(runs), z$reading, tolerance = 1e-6); expect_true(z$reading$holds); expect_identical(z$reading$runs, 2L); expect_setequal(runs[cor == 0.4]$seed, 20261021:20261023); expect_equal(z$meta$gamma_level, 0.042)
  md <- .sl_rd("docs", "results", "known_truth_flat_supply.md"); L <- e$ktf_md(list(reading = z$reading, runs = runs), z$meta); expect_identical(paste(L, collapse = "\n"), md); expect_match(paste(e$ktf_md(list(reading = e$ktf_reading(runs[seed == 20261021L]), runs = runs[seed == 20261021L]), z$meta), collapse = "\n"), "is not read: every panel here")
})

test_that("a product's own slope rests on ten importers, and the report is made of the record", {
  e <- new.env(); sys.source(file.path(.sl_root(), "analysis", "price_response_census.R"), envir = e); K <- 30L; set.seed(5); one <- function(g, k) data.table::CJ(g = g, imp = seq_len(k), half = 1:2)[, zr := runif(.N, 5, 15)][, `:=`(zz = zr / 0.5, zp = 0.2 * zr + rnorm(.N), n = 10L, lag = 3L)]
  s <- one(seq_len(K), 12L); few <- one(K + 1L, 9L); alone <- one(K + 2L, 1L); go <- function(s) e$prc_products(s, mid = seq(0.3, 0.5, length.out = K + 2L), goods = sprintf("%04d", seq_len(K + 2L)), lags = 3L, main = 3L); a <- go(s); b <- go(rbind(s, few, alone)); expect_equal(b, a); expect_equal(b$products$products, K); expect_true(is.finite(b$products$mean) && is.finite(b$products$sd)); expect_equal(e$prc_by_product(rbind(s, few, alone))[order(g)]$importers, c(rep(12L, K), 9L, 1L))
  # one importer: its standard error is 0 but for rounding, and a weight of 1 / 1e-17^2 leaves nothing of the others
  f <- e$prc_spread(c(0.1, 0.2, 0.3, 0.25), c(1e-17, 0.1, 0.1, 0.1)); expect_false(is.finite(f$mean) && is.finite(f$sd) && f$sd < 10)
  n <- go(alone)$products; expect_identical(n$products, 0L); expect_true(is.na(n$halves) && is.na(n$mean)); expect_identical(e$prc_reading(data.table::data.table(sample = "all", years = "all", lag = 3L, response = 0.1, lo = 0, hi = 0.15, implied = 0.4), data.table::data.table(sample = "all", years = "all", lag = 3L, response = 0.1, lo = 0, hi = 0.15, implied = 0.4), n)$products, "NOT READ")
  skip_if_not_installed("jsonlite"); z <- jsonlite::fromJSON(file.path(.sl_root(), "results", "price_response_census_v0161.json")); for (k in c("pairs", "together", "factors", "products", "by_product")) z[[k]] <- data.table::as.data.table(z[[k]])
  md <- .sl_rd("docs", "results", "price_response_census_v0161.md"); expect_identical(paste(e$prc_md(z, z$meta), collapse = "\n"), md); expect_false(grepl("NaN|Inf", md)); .sl_has(md, "| 3 years | 945 of 1,240 | -0.003 | 0.43 | 0.002 (0.003) | 0.08 | 70% | 0.48 [0.40, 0.55] |")
  o <- z; o$meta$min_importers <- NULL; o$products <- data.table::copy(z$products)[1L, `:=`(products = 676L, mean = NA_real_, mean_se = NA_real_, sd = NA_real_)]; .sl_has(paste(e$prc_md(o, o$meta), collapse = "\n"), "| 1 year | 676 of 1,240 | ", " | -- | -- | -- | ", "spoiled the figure; since patch 0193")          # as the record of patch 0192 had it; patch 0214 put the one of the second run in its place
  z$products <- data.table::rbindlist(list(z$products[1:2], n[, lag := 5L]), fill = TRUE); z$meta$min_importers <- 10; x <- paste(e$prc_md(z, z$meta), collapse = "\n"); .sl_has(x, "(a first-stage t of 5 or less) and those with fewer than 10 importers.\n", "| 5 years | 0 of 32 | -- | -- | -- | -- | -- | too few products | too few products |")
})

test_that("no script prints a whole report in one call", {
  one_go <- function(x) grepl("(cat|message|print)\\(.*paste\\(.*collapse = \"\\\\n\"", x); expect_true(one_go("cat(paste(md, collapse = \"\\n\"), \"\\n\")")); expect_true(one_go("cat(\"\\n\", paste(L[-(1:4)], collapse = \"\\n\"), \"\\n\", sep = \"\")")); expect_false(one_go("writeLines(md)"))
  f <- list.files(file.path(.sl_root(), c("analysis", "validation", "scripts", "R")), "[.]R$", full.names = TRUE); expect_gt(length(f), 80L); expect_identical(basename(f[vapply(f, function(p) any(one_go(readLines(p, warn = FALSE, encoding = "UTF-8"))), NA)]), character(0))
})
