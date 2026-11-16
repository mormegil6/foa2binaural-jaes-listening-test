# Load the data: the Python screening output plus the questionnaire and the session tables. Source 00_paths.R first.
# Objects made here (used by the other scripts and the report):
#   screen          one row per session (kept or excluded, reasons, durations)
#   ratings         every rating of the kept listeners: test pages and repeats (column `repeat`)
#   scores          kept listeners, test pages only (no repeats): the data of every analysis
#   lmeans          per-listener mean per dataset x condition (the unit of the confirmatory tests)
#   quest           closed questionnaire answers of the kept listeners, one row each, with the session columns
#                   player and headphone_model_note (data/sessions.csv) and the time on the rating pages
#   session_counts  counts over all published sessions (browser family, sample rate, pilot sessions) and the
#                   first and last collection date (data/session_counts.csv)
#   conf, conf_strict, conf_wired   the confirmatory Wilcoxon tests of the plan and its two robustness checks, on the
#                   final kept set (results/screening/)
#   added_rule      the screening rule added to the plan: its thresholds and the sessions that meet it
#   screen_planned, conf_planned    screening and confirmatory tests with the plan's rules alone
#                   (results/screening_as_planned/), for the comparison with the final ones
#   wilcox_scipy(), rank_biserial()  the Wilcoxon test of the Python scripts in R, with exact ties
#   float_ties      the Python tests whose W or p change with exact ties, with the Python values; conf* hold the
#                   values with exact ties (last section)
# Factor levels fix the order and the labels used in every table and figure.

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(readr)
})

TEST_ID <- "foa2bin_v4"

cond_levels <- c("reference", "proposed_crm_v2", "zhu2022", "a2b_btpab", "anchor_foa_cardioid", "anchor_lp3500")
cond_labels <- c("Hidden reference", "CRM-v2", "Zhu U-Net", "A2B", "Cardioid decode",
                 "Anchor: LP 3.5 kHz")
systems     <- c("proposed_crm_v2", "zhu2022", "a2b_btpab")          # the three compared renderers
ds_levels   <- c("zhu", "marco")
ds_labels   <- c("Zhu et al. (H3-VR + KU100)", "3D-MARCo (Ambeo + KU100)")   # FOA microphone + dummy head

if (!file.exists(file.path(res_dir, "screening.csv")))
  stop("results/screening/ is missing: run analysis/analyze_with_added_rule.py first (./run_all.sh)", call. = FALSE)
screen <- read_csv(file.path(res_dir, "screening.csv"), show_col_types = FALSE) %>%
  filter(test_id == TEST_ID)

long <- read_csv(file.path(res_dir, "scores_long.csv"), show_col_types = FALSE,
                 col_types = cols(`repeat` = col_logical(), moved = col_logical(), kept = col_logical())) %>%
  filter(test_id == TEST_ID, criterion == "overall")

ratings <- long %>%
  filter(kept) %>%
  transmute(listener = factor(participant_id),
            dataset  = factor(dataset, levels = ds_levels),
            clip     = factor(clip),
            page_id,
            `repeat`,
            condition = factor(stimulus, levels = cond_levels),
            score, plays)
stopifnot(!anyNA(ratings$condition), !anyNA(ratings$dataset))

scores <- ratings %>% filter(!`repeat`) %>% select(-`repeat`)

lmeans <- scores %>%
  group_by(listener, dataset, condition) %>%
  summarise(score = mean(score), n_pages = n(), .groups = "drop")

# closed questionnaire answers (long -> one row per kept listener) and the derived session columns
sessions <- read_csv(sessions_csv, show_col_types = FALSE, col_types = cols(.default = col_character()))
quest <- read_csv(quest_csv, show_col_types = FALSE, col_types = cols(.default = col_character())) %>%
  filter(test_id == TEST_ID, participant_id %in% levels(ratings$listener)) %>%
  distinct(participant_id, key, .keep_all = TRUE) %>%
  select(listener = participant_id, key, value) %>%
  pivot_wider(names_from = key, values_from = value) %>%
  left_join(sessions %>% rename(listener = participant_id), by = "listener") %>%
  left_join(screen %>% select(listener = participant_id, rating_min), by = "listener")

# counts over all published sessions; the collection dates are in `value`
session_counts <- read_csv(session_counts_csv, show_col_types = FALSE,
                           col_types = cols(n = col_integer(), .default = col_character()))
session_n <- function(var, lev = NULL) {
  x <- session_counts[session_counts$variable == var, ]
  if (!is.null(lev)) x <- x[x$level %in% lev, ]
  sum(x$n)
}

read_conf <- function(f) read_csv(file.path(res_dir, f), show_col_types = FALSE)
conf        <- read_conf("confirmatory.csv")
conf_strict <- read_conf("confirmatory_strict.csv")
conf_wired  <- read_conf("confirmatory_wired.csv")

# the added rule (analysis/analyze_with_added_rule.py): thresholds and the sessions that meet it; and the as-planned run
if (!file.exists(file.path(res_dir, "added_rule.csv")) || !file.exists(file.path(plan_dir, "confirmatory.csv")))
  stop("results/screening/added_rule.csv or results/screening_as_planned/ is missing: run ./run_all.sh", call. = FALSE)
added_rule_csv <- read_csv(file.path(res_dir, "added_rule.csv"), show_col_types = FALSE,
                           col_types = cols(participant_id = col_character(), test_id = col_character(),
                                            kept_by_plan = col_logical(), .default = col_double()))
added_rule <- list(ref_limit = unique(added_rule_csv$ref_limit), min_share = unique(added_rule_csv$min_share),
                   sessions = added_rule_csv %>% filter(!is.na(participant_id), test_id == TEST_ID))
stopifnot(length(added_rule$ref_limit) == 1, length(added_rule$min_share) == 1)
screen_planned <- read_csv(file.path(plan_dir, "screening.csv"), show_col_types = FALSE) %>% filter(test_id == TEST_ID)
conf_planned   <- read_csv(file.path(plan_dir, "confirmatory.csv"), show_col_types = FALSE)

# Sanity checks. Every test page of a kept listener has all 6 conditions, and each kept listener has as many test
# pages as the screening counted valid: 12 unless screening rule 5 dropped a page, which is allowed (and reported),
# so it must not stop the run.
n_listeners <- nlevels(ratings$listener)
pages_kept <- scores %>% count(listener, page_id, name = "n_cond")
pages_per_listener <- pages_kept %>% count(listener, name = "n_pages") %>%
  left_join(screen %>% transmute(listener = participant_id, valid_pages), by = "listener")
stopifnot(n_listeners == sum(screen$status == "kept"),
          # the added rule only removes sessions the plan kept: the final kept set is the plan's minus those
          setequal(screen$participant_id[screen$status == "kept"],
                   setdiff(screen_planned$participant_id[screen_planned$status == "kept"],
                           added_rule$sessions$participant_id)),
          all(pages_kept$n_cond == length(cond_levels)),
          all(pages_per_listener$n_pages == pages_per_listener$valid_pages),
          nrow(quest) == n_listeners,
          nrow(sessions) == nrow(screen),
          setequal(session_counts$variable, c("browser_family", "sample_rate_khz", "pilot_sessions", "collection_date")))
n_pages_dropped <- sum(screen$invalid_pages[screen$status == "kept"], na.rm = TRUE)
if (n_pages_dropped > 0)
  message(sprintf("%d test page(s) of kept listeners were dropped by screening rule 5", n_pages_dropped))

# ---- the Wilcoxon test in R, and the Python tests with exact ties ------------------------------------------------
# scipy.stats.wilcoxon(d, zero_method = "wilcox") of scipy 1.13 in R: zero differences are dropped; the exact null
# distribution is used when n <= 50 and no difference is zero, otherwise the normal approximation with tie
# correction and no continuity correction. R's wilcox.test() leaves the exact test at the first tie (listener means
# tie often), so it would not reproduce the Python p-values; this port does (checked below and in 03_models.R).
# Ties are exact: the differences are rounded to 1e-9 first. A listener mean is a mean of integer ratings over a few
# pages, held as a floating-point number, so two equal differences (9 2/3 and -9 2/3 points, say) can differ in the
# last digits; scipy then gives them separate ranks instead of their average rank.
wilcox_scipy <- function(d, exact_ties = TRUE) {
  if (exact_ties) d <- round(d, 9)
  exact <- length(d) <= 50 && !any(d == 0)
  d <- d[d != 0]; n <- length(d)
  if (n == 0) return(c(W = NA_real_, p = NA_real_))
  r <- rank(abs(d)); r_plus <- sum(r[d > 0])
  W <- min(r_plus, n * (n + 1) / 2 - r_plus)
  if (exact) {
    k <- floor(r_plus)   # scipy truncates a tied (x.5) rank sum
    p <- min(1, 2 * min(psignrank(k, n), 1 - psignrank(k - 1, n)))
  } else {
    tie <- table(r)
    z <- (r_plus - n * (n + 1) / 4) / sqrt(n * (n + 1) * (2 * n + 1) / 24 - sum(tie^3 - tie) / 48)
    p <- 2 * pnorm(-abs(z))
  }
  c(W = W, p = p)
}
rank_biserial <- function(d, exact_ties = TRUE) {
  if (exact_ties) d <- round(d, 9)
  d <- d[d != 0]; r <- rank(abs(d)); (sum(r[d > 0]) - sum(r[d < 0])) / sum(r)
}

# Each Python test table is recomputed from the Python listener means (listener_means.csv). Without the rounding,
# the port must reproduce the script's n, W and p, which checks the port and the listener subsets. With it, a test
# whose W or p changes takes the values with exact ties (rank-biserial r too, and Holm redone over the table if a p
# changes); float_ties keeps the Python values for the notes in the report.
STRICT_FLAG   <- "fails the strict BS.1534 hidden-reference limit"   # start of STRICT_FLAG in the Python script
WIRED_ANSWERS <- c("over_open", "over_closed", "on_ear", "in_ear")   # as WIRED_ANSWERS there
py_lmeans <- function(dir)
  read_csv(file.path(dir, "listener_means.csv"), show_col_types = FALSE,
           col_types = cols(score = col_double(), .default = col_character())) %>%
  filter(test_id == TEST_ID, criterion == "overall", dataset != "all")
retest <- function(lm, ids, exact_ties) {
  lm %>%
    filter(participant_id %in% ids, stimulus %in% c("proposed_crm_v2", "zhu2022", "a2b_btpab")) %>%
    select(participant_id, dataset, stimulus, score) %>%
    pivot_wider(names_from = stimulus, values_from = score) %>%
    pivot_longer(c(zhu2022, a2b_btpab), names_to = "other", values_to = "o") %>%
    filter(!is.na(proposed_crm_v2), !is.na(o)) %>%
    group_by(dataset, comparison = paste("proposed_crm_v2 vs", other)) %>%
    summarise(n_r = n(), W_r = wilcox_scipy(proposed_crm_v2 - o, exact_ties)[["W"]],
              p_r = wilcox_scipy(proposed_crm_v2 - o, exact_ties)[["p"]],
              rb_r = rank_biserial(proposed_crm_v2 - o, exact_ties), .groups = "drop")
}
with_exact_ties <- function(tab, name, lm, ids) {
  if (!nrow(tab)) return(list(tab = tab, ties = NULL))
  key <- c("dataset", "comparison")
  raw <- left_join(tab, retest(lm, ids, FALSE), by = key)
  if (anyNA(raw$n_r) || any(raw$n_r != raw$n | abs(raw$W_r - raw$W) > 1e-9 | abs(raw$p_r - raw$p) > 1e-6 * raw$p))
    stop("the R port of the Wilcoxon test does not reproduce the Python tests (", name, ")", call. = FALSE)
  ex <- left_join(tab, retest(lm, ids, TRUE), by = key)
  p_changed <- abs(ex$p_r - ex$p) > 1e-6 * ex$p
  changed <- abs(ex$W_r - ex$W) > 1e-9 | p_changed
  if (!any(changed)) return(list(tab = tab, ties = NULL))
  ties <- tab[changed, ] %>% transmute(table = name, dataset, comparison, W_python = W, p_python = p)
  tab$W[changed] <- ex$W_r[changed]
  tab$p[p_changed] <- ex$p_r[p_changed]
  tab$rank_biserial[changed] <- ex$rb_r[changed]
  if (any(p_changed)) tab$p_holm <- p.adjust(tab$p, "holm")
  list(tab = tab, ties = left_join(ties, tab %>% select(all_of(key), W, p), by = key))
}
kept_ids <- screen$participant_id[screen$status == "kept"]
lm_final <- py_lmeans(res_dir)
exact_tie_tabs <- list(
  final   = with_exact_ties(conf, "final", lm_final, kept_ids),
  planned = with_exact_ties(conf_planned, "planned", py_lmeans(plan_dir),
                            screen_planned$participant_id[screen_planned$status == "kept"]),
  strict  = with_exact_ties(conf_strict, "strict", lm_final,
                            kept_ids[!grepl(STRICT_FLAG, screen$flags[screen$status == "kept"], fixed = TRUE)]),
  wired   = with_exact_ties(conf_wired, "wired", lm_final,
                            quest$listener[quest$headphones %in% WIRED_ANSWERS & quest$spatial_processing %in% "off"]))
conf         <- exact_tie_tabs$final$tab
conf_planned <- exact_tie_tabs$planned$tab
conf_strict  <- exact_tie_tabs$strict$tab
conf_wired   <- exact_tie_tabs$wired$tab
float_ties <- bind_rows(c(list(tibble(table = character(), dataset = character(), comparison = character(),
                                      W_python = double(), p_python = double(), W = double(), p = double())),
                          unname(lapply(exact_tie_tabs, `[[`, "ties"))))
if (nrow(float_ties))
  message(sprintf("exact ties change W or p of %d Python test(s): %s", nrow(float_ties),
                  paste(float_ties$table, float_ties$dataset, float_ties$comparison, collapse = "; ")))

label_cond <- function(x) factor(cond_labels[match(as.character(x), cond_levels)], levels = cond_labels)
label_ds   <- function(x) factor(ds_labels[match(as.character(x), ds_levels)], levels = ds_labels)

message(sprintf("data (%s): %d sessions, %d kept, %d ratings on test pages",
                data_label, nrow(screen), n_listeners, nrow(scores)))
