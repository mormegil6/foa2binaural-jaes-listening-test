# Sample description for the Participants / Method section: screening flow, who the kept listeners are,
# how reliable they were (repeated pages) and whether the hidden reference and the LP anchor behaved.
# Source after 00_paths.R, 01_data.R, 02_figures.R and 03_models.R.
# Objects made here:
#   tab_flow               sessions received, excluded per reason, kept, kept-but-flagged
#   tab_deviation          the four confirmatory tests with the plan's screening rules alone and with the added rule
#   tab_participants       questionnaire of the kept listeners, long (variable, level, n, percent, value)
#   tab_participants_wide  the same, one row per variable
#   tab_reliability        repeated pages: |repeat - original| and correlations
#   rel_listener           the per-listener reliability numbers behind tab_reliability
#   tab_validity           hidden reference >= 90 and LP anchor, per dataset; over_scale_note() words the caption
#                          sentence for t intervals that pass 100
#   tab_expertise          exploratory expert / other split of the paired differences, with Welch CIs
#   sample_notes           data notes for the report (character vector)
#   sample_text            named list of numbers for the prose
# Saved to results/R as 04_*.csv (one file per object above, rel_listener excepted).
# Everything is computed from the data: nothing here depends on the current counts.
# The public data hold no technical information and no free text. The browser family and the Web Audio sample rate
# are therefore counts over all published sessions (data/session_counts.csv), not over the kept listeners, and the
# check of the headphone model uses the derived column headphone_model_note (data/sessions.csv).

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(readr)
})

# Screening limits of analyze_results.py (its defaults). They only label the rows and cross-check
# the flags; the Python screening.csv stays the source of truth for who is kept or flagged.
MAX_REF_MISS_FRAC    <- 0.20   # exclusion: hidden reference < 90 on more than this share (confusions not counted)
STRICT_REF_MISS_FRAC <- 0.15   # BS.1534-3 limit, flag only (confusions counted)
MAX_REPEAT_DIFF      <- 20     # flag: mean |repeat - original| above this
# STRICT_FLAG and WIRED_ANSWERS, the other two settings of the Python script used here, are in 01_data.R

q1 <- function(x) unname(quantile(x, 0.25, na.rm = TRUE))   # type 7, as numpy's default percentile
q3 <- function(x) unname(quantile(x, 0.75, na.rm = TRUE))
pct <- function(k, n) 100 * k / n
n_noun <- function(k, noun, plural = paste0(noun, "s")) sprintf("%d %s", k, if (k == 1) noun else plural)

kept_screen <- screen %>% filter(status == "kept")

# ---- 1. screening flow ---------------------------------------------------------------------------
# A session can fail several rules, so the reasons are matched one by one against the whole string
# (the per-reason counts can then add up to more than the number of excluded sessions).
reason_dict <- tribble(
  ~key,                      ~label,                                                                ~pattern,
  "config",                  "Results do not match the test configuration",                         "not in the configs|do not match the config",
  "headphone_check_failed",  "Failed the headphone check",                                          "headphone check failed",
  "headphone_check_missing", "Headphone check missing",                                             "headphone check missing",
  "loudspeakers",            "Loudspeakers instead of headphones",                                  "headphones=(speakers|loudspeakers)",
  "spatial_processing",      "Spatial audio, virtual surround or head tracking switched on",       "spatial_processing=on",
  "hidden_reference",        sprintf("Hidden reference below 90 on more than %g%% of the test pages (confusions not counted)",
                                     100 * MAX_REF_MISS_FRAC),                                     "hidden reference <90",
  "mid_anchor",              "Mid anchor above 90 on more than 15% of the test pages",              "anchor_lp7000 >90",
  "unreliable",              sprintf("Mean |repeat - original| above %g points", MAX_REPEAT_DIFF),  "repeat \\|diff\\|",
  "no_valid_page",           "No valid test page",                                                  "no valid test page",
  "added_rule",              sprintf(paste("Hidden reference below %g on at least %g%% of the test pages, confusions included",
                                           "(rule added to the analysis plan)"),
                                     added_rule$ref_limit, 100 * added_rule$min_share),                 "added rule \\(not in the analysis plan\\)"
)

excluded <- screen %>% filter(status == "excluded")
excl_hits <- vapply(reason_dict$pattern, function(p) grepl(p, excluded$reasons), logical(nrow(excluded)))
excl_hits <- matrix(excl_hits, nrow = nrow(excluded), ncol = nrow(reason_dict), dimnames = list(NULL, reason_dict$key))
excl_n <- setNames(colSums(excl_hits), reason_dict$key)
n_excl_other <- sum(rowSums(excl_hits) == 0)
if (n_excl_other > 0) warning(n_excl_other, " excluded session(s) with a reason not in reason_dict: add it there")

# only the two flags reported here are matched; the free-text flags quote comments and stay out
has_flag <- function(pattern) sum(grepl(pattern, kept_screen$flags, fixed = TRUE))
n_flag_strict     <- has_flag(STRICT_FLAG)
n_flag_unreliable <- has_flag("unreliable: repeat |diff|")

tab_flow <- bind_rows(
  tibble(stage = "Received", reason = "Complete sessions received (researchers' test runs not counted)",
         n = nrow(screen)),
  tibble(stage = "Excluded", reason = reason_dict$label, n = unname(excl_n)) %>% filter(n > 0),
  if (n_excl_other > 0) tibble(stage = "Excluded", reason = "Other reason", n = n_excl_other),
  tibble(stage = "Excluded", reason = "Excluded in total", n = nrow(excluded)),
  tibble(stage = "Kept", reason = "Kept for the analysis", n = nrow(kept_screen)),
  tibble(stage = "Kept, flagged",
         reason = c(sprintf("Hidden reference below 90 on more than %g%% of the test pages, confusions included (strict ITU-R BS.1534-3 limit)",
                            100 * STRICT_REF_MISS_FRAC),
                    sprintf("Mean |repeat - original| above %g points (repeated pages)", MAX_REPEAT_DIFF)),
         n = c(n_flag_strict, n_flag_unreliable))
) %>% mutate(n = as.integer(n))
stopifnot(nrow(kept_screen) == n_listeners, nrow(kept_screen) + nrow(excluded) == nrow(screen))

# ---- 1b. deviation from the analysis plan: the confirmatory tests as planned and with the added rule --------------
n_added_rule_meets <- nrow(added_rule$sessions)               # sessions that meet the added rule
n_added_rule_excl  <- sum(added_rule$sessions$kept_by_plan)   # of these, kept by the plan's rules
stopifnot(n_added_rule_excl == sum(screen_planned$status == "kept") - nrow(kept_screen))
tab_deviation <- inner_join(
  conf_planned %>% select(dataset, comparison, n, median_diff, W, p, p_holm),
  conf %>% select(dataset, comparison, n, median_diff, W, p, p_holm),
  by = c("dataset", "comparison"), suffix = c("_planned", "_final")) %>%
  mutate(same_decision = (p_holm_planned < 0.05) == (p_holm_final < 0.05),
         same_sign = sign(median_diff_planned) == sign(median_diff_final))
stopifnot(nrow(tab_deviation) == nrow(conf), nrow(tab_deviation) == nrow(conf_planned))

# ---- 2. participant description ------------------------------------------------------------------
# Codes and English labels as in configs/listening_test_v4/test.yaml. A code missing here is kept under
# its own name with a warning, so a changed questionnaire cannot drop listeners from the table.
count_levels <- function(variable, x, codes, labels) {
  x <- as.character(x)
  unknown <- setdiff(unique(x[!is.na(x)]), codes)
  if (length(unknown)) warning(variable, ": answer code(s) not in the label map: ", paste(unknown, collapse = ", "))
  lab <- ifelse(is.na(x), "No answer", ifelse(x %in% codes, labels[match(x, codes)], x))
  lev <- c(labels, unknown, if (anyNA(x)) "No answer")
  tibble(level = factor(lab, levels = lev)) %>%
    count(level, .drop = FALSE) %>%
    transmute(variable, level = as.character(level), n, percent = pct(n, length(x)))
}

# Rows counted over all published sessions (data/session_counts.csv): n and percent of all sessions, labelled so
n_all_sessions <- nrow(screen)
all_session_rows <- function(variable, var, codes, labels) {
  x <- session_counts %>% filter(variable == !!var)
  unknown <- setdiff(x$level, codes)
  if (length(unknown)) warning(var, ": level(s) not in the label map: ", paste(unknown, collapse = ", "))
  tibble(variable = variable, level = c(labels, unknown),
         n = as.integer(x$n[match(c(codes, unknown), x$level)])) %>%
    mutate(n = coalesce(n, 0L), percent = pct(n, n_all_sessions))
}
all_sessions_tag <- sprintf("all %d published sessions", n_all_sessions)

# Web Audio sample rates seen in the data, in numeric order, labelled in kHz
rate_codes  <- session_counts %>% filter(variable == "sample_rate_khz", level != "not_recorded") %>%
  pull(level) %>% (function(x) x[order(as.numeric(x))])
rate_labels <- paste(rate_codes, "kHz")
if (session_n("sample_rate_khz", "not_recorded") > 0) {
  rate_codes <- c(rate_codes, "not_recorded"); rate_labels <- c(rate_labels, "Not recorded")
}
rate_var    <- sprintf("Audio sample rate (Web Audio context; %s)", all_sessions_tag)
browser_var <- sprintf("Browser (self-reported, family; %s)", all_sessions_tag)

connection <- case_when(quest$headphones %in% WIRED_ANSWERS ~ "wired",
                        quest$headphones %in% c("bluetooth", "bluetooth_in_ear") ~ "bluetooth",
                        !is.na(quest$headphones) ~ "other")

tab_participants <- bind_rows(
  count_levels("Age (years)", quest$age,
               c("18-24", "25-34", "35-44", "45-54", "55+", "na"),
               c("18-24", "25-34", "35-44", "45-54", "55+", "Prefer not to say")),
  count_levels("Known hearing impairment (self-reported)", quest$hearing,
               c("no", "yes", "unsure", "na"), c("No", "Yes", "Not sure", "Prefer not to say")),
  count_levels("Music experience", quest$music,
               c("none", "hobby", "education", "professional"), c("None", "Hobby", "Music education", "Professional")),
  count_levels("Audio engineering experience", quest$audio,
               c("none", "hobby", "student", "professional"), c("None", "Hobby", "Student", "Professional / research")),
  count_levels("Spatial / binaural audio experience", quest$spatial,
               c("none", "some", "regular"), c("None", "Occasional", "Regular")),
  count_levels("Previous listening tests", quest$tests, c("0", "1-3", "4+"), c("0", "1-3", "4+")),
  count_levels("Headphone type", quest$headphones,
               c("over_closed", "over_open", "on_ear", "in_ear", "bluetooth", "bluetooth_in_ear", "other"),
               c("Circumaural, closed", "Circumaural, open", "Supra-aural", "In-ear, wired",
                 "Bluetooth (over/on-ear)", "Bluetooth in-ear", "Other")),
  count_levels("Headphone connection", connection, c("wired", "bluetooth", "other"),
               c("Wired (circumaural, supra-aural or in-ear)", "Bluetooth", "Other")),
  count_levels("Spatial audio / head tracking during the test", quest$spatial_processing,
               c("off", "on", "unknown"), c("Off", "On", "Not sure")),
  count_levels("Listening environment", quest$environment,
               c("quiet", "some_noise", "noisy"), c("Quiet room", "Some noise", "Noisy")),
  all_session_rows(rate_var, "sample_rate_khz", rate_codes, rate_labels),
  all_session_rows(browser_var, "browser_family", c("chromium", "firefox", "safari", "not_named"),
                   c("Chrome / Chromium-based", "Firefox-based", "Safari", "Browser not named"))
)

# rating_min covers every MUSHRA page (training and repeats included), as in screening.csv
rmin <- quest$rating_min
tab_time <- tibble(variable = "Time on the rating pages (min)",
                   level = c("Median", "Lower quartile", "Upper quartile", "Minimum", "Maximum"),
                   value = round(c(median(rmin, na.rm = TRUE), q1(rmin), q3(rmin),
                                   min(rmin, na.rm = TRUE), max(rmin, na.rm = TRUE)), 1))
tab_participants <- bind_rows(tab_participants %>% mutate(value = NA_real_), tab_time)

# one row per variable, zero-count levels left out
tab_participants_wide <- bind_rows(
  tibble(Characteristic = "Listeners (kept)", Summary = as.character(n_listeners)),
  tab_participants %>%
    filter(is.na(value), n > 0) %>%
    group_by(Characteristic = variable) %>%
    summarise(Summary = paste(sprintf("%s: %d (%.0f%%)", level, n, percent), collapse = "; "), .groups = "drop") %>%
    arrange(match(Characteristic, unique(tab_participants$variable))),
  tibble(Characteristic = "Time on the rating pages (min)",
         Summary = sprintf("median %.1f (IQR %.1f-%.1f, range %.1f-%.1f)",
                           tab_time$value[1], tab_time$value[2], tab_time$value[3], tab_time$value[4], tab_time$value[5]))
)

# ---- 3. wired answer but a Bluetooth headphone model ---------------------------------------------
# headphone_model_note (data/sessions.csv) says what the free-text headphone model tells about the connection;
# the model names are matched by tools/anonymise_sheet_export.py (BT_MODELS) and never published.
#   bluetooth_model_with_cable     Bluetooth model that also plays over a cable (the wired answer may still be right)
#   bluetooth_only_model           Bluetooth model without a cable input
#   bluetooth_model_cable_unknown  Bluetooth model, cable input depends on the variant
#   none                           no Bluetooth model recognised;  empty: no model given
wired <- quest$headphones %in% WIRED_ANSWERS
model_note <- coalesce(quest$headphone_model_note, "")
bt_wired <- wired & startsWith(model_note, "bluetooth_")
n_wired          <- sum(wired)
n_wired_no_model <- sum(wired & model_note == "")
n_bt_wired       <- sum(bt_wired)
n_bt_wired_cable <- sum(bt_wired & model_note == "bluetooth_model_with_cable")
n_bt_wired_only  <- sum(bt_wired & model_note == "bluetooth_only_model")
# the wired robustness subset of the analysis plan (is_wired_off in analyze_results.py): a wired type AND spatial
# processing reported off, so it can be smaller than n_wired
wired_off          <- wired & quest$spatial_processing %in% "off"
n_wired_off        <- sum(wired_off)
n_bt_wired_off     <- sum(bt_wired & wired_off)
n_bt_wired_off_cable <- sum(bt_wired & wired_off & model_note == "bluetooth_model_with_cable")
if (nrow(conf_wired) && any(conf_wired$n != n_wired_off))
  warning("wired answers with spatial processing off do not match the n of confirmatory_wired.csv")

# ---- 4. reliability from the repeated pages ------------------------------------------------------
# Same rule as screening rule 6: the hidden reference is left out (it sits at 100 and would inflate r).
rep_pairs <- inner_join(
  ratings %>% filter(`repeat`) %>% transmute(listener, page_id = sub("_repeat$", "", page_id), condition, repeated = score),
  ratings %>% filter(!`repeat`) %>% select(listener, page_id, condition, original = score),
  by = c("listener", "page_id", "condition")
) %>% filter(condition != "reference")

rel_listener <- rep_pairs %>%
  group_by(listener) %>%
  summarise(n_pages       = n_distinct(page_id),
            n_pairs       = n(),
            mean_abs_diff = mean(abs(repeated - original)),
            mean_diff     = mean(repeated - original),
            # r is undefined when a listener gave one score to every version of both pages
            r = if (sd(original) > 0 && sd(repeated) > 0) cor(original, repeated) else NA_real_,
            .groups = "drop")

# cross-check against the Python screening (it rounds to 0.1)
chk <- rel_listener %>% inner_join(screen %>% transmute(listener = participant_id, py = repeat_abs_diff), by = "listener")
if (nrow(chk) != nrow(rel_listener) || any(abs(chk$mean_abs_diff - chk$py) > 0.051))
  warning("per-listener |repeat - original| differs from screening.csv repeat_abs_diff")
if (sum(rel_listener$mean_abs_diff > MAX_REPEAT_DIFF) != n_flag_unreliable)
  warning("listeners above MAX_REPEAT_DIFF do not match the 'unreliable' flags: was Python run with another limit?")

rep_cells <- rep_pairs %>%
  group_by(page_id, condition) %>%
  summarise(original = mean(original), repeated = mean(repeated), .groups = "drop")
r_group <- cor(rep_cells$original, rep_cells$repeated)

mad_l <- rel_listener$mean_abs_diff
r_l   <- rel_listener$r
tab_reliability <- tribble(
  ~measure,                                                                      ~value,
  "Listeners with repeated pages",                                               nrow(rel_listener),
  "Listeners with both repeated pages",                                          sum(rel_listener$n_pages == 2),
  "Rating pairs per listener (non-reference conditions), median",                median(rel_listener$n_pairs),
  "Mean |repeat - original| per listener (points): median",                      median(mad_l),
  "Mean |repeat - original| per listener (points): lower quartile",              q1(mad_l),
  "Mean |repeat - original| per listener (points): upper quartile",              q3(mad_l),
  "Mean |repeat - original| per listener (points): minimum",                     min(mad_l),
  "Mean |repeat - original| per listener (points): maximum",                     max(mad_l),
  sprintf("Listeners with mean |repeat - original| above %g points", MAX_REPEAT_DIFF), sum(mad_l > MAX_REPEAT_DIFF),
  "Mean signed difference repeat - original (points), mean over listeners",      mean(rel_listener$mean_diff),
  sprintf("Pearson r, original vs repeat means over listeners (%d page x condition cells)", nrow(rep_cells)), r_group,
  "Per-listener Pearson r: median",                                              median(r_l, na.rm = TRUE),
  "Per-listener Pearson r: lower quartile",                                      q1(r_l),
  "Per-listener Pearson r: upper quartile",                                      q3(r_l),
  "Per-listener Pearson r: minimum",                                             min(r_l, na.rm = TRUE),
  "Listeners with undefined r (no variation in their ratings)",                  sum(is.na(r_l))
) %>% mutate(value = round(value, 2))

# ---- 5. validity checks: hidden reference and LP anchor -------------------------------------------
# A "confusion" (as in the screening) is a page with the reference below 90 while another version got 90+.
page_ref <- scores %>%
  group_by(listener, dataset, page_id) %>%
  summarise(ref = score[condition == "reference"],
            max_other = max(score[condition != "reference"]),
            lp = score[condition == "anchor_lp3500"], .groups = "drop")

n_strict_check <- page_ref %>% group_by(listener) %>% summarise(f = mean(ref < 90)) %>%
  with(sum(f > STRICT_REF_MISS_FRAC))
if (n_strict_check != n_flag_strict)
  warning("listeners above STRICT_REF_MISS_FRAC do not match the strict BS.1534 flags in screening.csv")

validity_summary <- function(d) {
  lp_listener <- d %>% group_by(listener) %>% summarise(lp = mean(lp), .groups = "drop")
  tibble(n_pages                 = nrow(d),
         ref_ge90_n              = sum(d$ref >= 90),
         ref_ge90_pct            = pct(sum(d$ref >= 90), nrow(d)),
         ref_median              = median(d$ref),
         ref_q1                  = q1(d$ref),
         ref_q3                  = q3(d$ref),
         ref_confusions_n        = sum(d$ref < 90 & d$max_other >= 90),
         lp_median               = median(d$lp),
         lp_q1                   = q1(d$lp),
         lp_q3                   = q3(d$lp),
         lp_median_listener_mean = median(lp_listener$lp))   # comparable with the Python report's medians
}
tab_validity <- bind_rows(
  validity_summary(page_ref) %>% mutate(dataset = "Both datasets", .before = 1),
  page_ref %>% group_by(dataset) %>% group_modify(~ validity_summary(.x)) %>% ungroup() %>%
    mutate(dataset = as.character(label_ds(dataset)))
) %>% mutate(across(where(is.double), ~ round(.x, 1)))

# Caption sentence for intervals whose t-based upper limit passes 100, the end of the scale. tab needs the columns
# condition and hi.
cond_prose <- c(reference = "the hidden reference", proposed_crm_v2 = "the proposed method", zhu2022 = "Zhu U-Net",
                a2b_btpab = "A2B", anchor_foa_cardioid = "the FOA cardioid decode", anchor_lp3500 = "the low anchor")
over_scale_note <- function(tab) {
  hit <- tab$hi > 100
  if (!any(hit)) return("")
  cds <- unique(as.character(tab$condition[hit]))
  n_hit <- sum(hit); n_rows <- sum(as.character(tab$condition) %in% cds)
  names_txt <- if (length(cds) <= 1) cond_prose[[cds]] else
    paste(paste(cond_prose[cds[-length(cds)]], collapse = ", "), "and", cond_prose[[cds[length(cds)]]])
  subject <- if (n_hit == 1) sprintf("%s t-based upper limit of %s exceeds", if (n_rows > 1) "One" else "The", names_txt)
             else sprintf("%s t-based upper limits of %s exceed", if (n_hit < n_rows) "Some" else "The", names_txt)
  sprintf("%s 100, the end of the scale.", subject)
}

# ---- 6. listener expertise (exploratory, not in the analysis plan) ------------------------------
# "Expert" = audio engineering experience "professional / research". Two subgroup medians alone carry no
# uncertainty, so each comparison also gets the expert-minus-other difference of the mean paired difference with a
# Welch 95% CI (listener means, proposed minus comparison).
expert_others <- c("zhu2022", "a2b_btpab", "anchor_foa_cardioid")
welch <- function(x, y) {
  if (length(x) < 2 || length(y) < 2) return(tibble(diff_lo = NA_real_, diff_hi = NA_real_, p_welch = NA_real_))
  tt <- t.test(x, y)
  tibble(diff_lo = tt$conf.int[1], diff_hi = tt$conf.int[2], p_welch = tt$p.value)
}
tab_expertise <- lmeans %>%
  filter(condition %in% c("proposed_crm_v2", expert_others)) %>%
  select(listener, dataset, condition, score) %>%
  pivot_wider(names_from = condition, values_from = score) %>%
  pivot_longer(all_of(expert_others), names_to = "other", values_to = "o") %>%
  mutate(d = proposed_crm_v2 - o,
         expert = as.character(listener) %in% quest$listener[quest$audio %in% "professional"]) %>%
  group_by(dataset = as.character(dataset), other) %>%
  summarise(n_expert = sum(expert), n_other = sum(!expert),
            median_expert = median(d[expert]), median_other = median(d[!expert]),
            mean_expert = mean(d[expert]), mean_other = mean(d[!expert]),
            welch(d[expert], d[!expert]), .groups = "drop") %>%
  mutate(diff_mean = mean_expert - mean_other,
         expert_larger_abs_median = abs(median_expert) > abs(median_other),
         same_sign = sign(median_expert) == sign(median_other),
         ci_excludes_0 = diff_lo > 0 | diff_hi < 0) %>%
  arrange(factor(dataset, ds_levels), factor(other, cond_levels))

# ---- notes and numbers for the prose ------------------------------------------------------------
n_browser_none <- session_n("browser_family", "not_named")
sample_notes <- c(
  sprintf(paste("Headphones: %d of the %d kept listeners who chose a wired headphone type named a model that is",
                "Bluetooth-only or mainly Bluetooth (also plays over a cable, so the answer may still be right: %d;",
                "Bluetooth-only: %d; unclear: %d). Wired answers without a model: %d.",
                "The wired robustness subset of the analysis plan (a wired type and spatial processing off;",
                "confirmatory_wired.csv) has %s and includes %d of these; without them it would have %s."),
          n_bt_wired, n_wired, n_bt_wired_cable, n_bt_wired_only, n_bt_wired - n_bt_wired_cable - n_bt_wired_only,
          n_wired_no_model, n_noun(n_wired_off, "listener"), n_bt_wired_off,
          n_noun(n_wired_off - n_bt_wired_off, "listener")),
  sprintf(paste("Browser and sample rate: counts over all %d published sessions, not over the kept listeners (the public",
                "data hold them only as counts). The browser is derived from a free-text answer, so only the family is",
                "reliable; sessions that named no browser: %d."), n_all_sessions, n_browser_none),
  "Time on the rating pages (rating_min) includes the training and repeated pages; there is no total session time in the data.",
  if (n_distinct(screen$participant_id) != nrow(screen))
    sprintf("%d sessions come from %d distinct participant codes: some listeners took the test more than once.",
            nrow(screen), n_distinct(screen$participant_id)),
  if (any(rel_listener$n_pages < 2) || nrow(rel_listener) < n_listeners)
    sprintf("Repeats: %s %s one or both valid repeated pages.",
            n_noun(n_listeners - sum(rel_listener$n_pages == 2), "kept listener"),
            if (n_listeners - sum(rel_listener$n_pages == 2) == 1) "lacks" else "lack")
)

lev_n <- function(variable, level) {
  k <- tab_participants$n[tab_participants$variable == variable & tab_participants$level == level]
  if (length(k)) k else 0L
}
r1 <- function(x) round(x, 1)
v_all <- tab_validity %>% filter(dataset == "Both datasets")
v_ds  <- function(ds, col) tab_validity[[col]][tab_validity$dataset == label_ds(ds)]

# sessions of the earlier pilot version (other test ids) are not published; their number is in session_counts.csv
n_other_testid <- session_n("pilot_sessions")
n_invalid_kept <- sum(kept_screen$invalid_pages, na.rm = TRUE)   # test pages dropped by rule 5 in kept sessions

sample_text <- c(
  list(n_sessions          = nrow(screen),
       n_participant_codes = n_distinct(screen$participant_id),
       n_excluded          = nrow(excluded),
       n_kept              = n_listeners),
  as.list(setNames(as.integer(excl_n), paste0("excl_", names(excl_n)))),
  list(excl_other            = n_excl_other,
       n_other_testid        = n_other_testid,
       n_invalid_pages_kept  = n_invalid_kept,
       n_flag_strict         = n_flag_strict,
       n_flag_unreliable     = n_flag_unreliable,
       n_age_18_34           = lev_n("Age (years)", "18-24") + lev_n("Age (years)", "25-34"),
       pct_age_18_34         = round(pct(lev_n("Age (years)", "18-24") + lev_n("Age (years)", "25-34"), n_listeners)),
       n_hearing_yes         = lev_n("Known hearing impairment (self-reported)", "Yes"),
       n_hearing_unsure      = lev_n("Known hearing impairment (self-reported)", "Not sure"),
       n_music_professional  = lev_n("Music experience", "Professional"),
       n_audio_professional  = lev_n("Audio engineering experience", "Professional / research"),
       n_audio_none          = lev_n("Audio engineering experience", "None"),
       n_spatial_regular     = lev_n("Spatial / binaural audio experience", "Regular"),
       n_spatial_none        = lev_n("Spatial / binaural audio experience", "None"),
       n_tests_none          = lev_n("Previous listening tests", "0"),
       n_tests_4plus         = lev_n("Previous listening tests", "4+"),
       n_wired               = n_wired,
       pct_wired             = round(pct(n_wired, n_listeners)),
       n_bluetooth           = sum(connection == "bluetooth", na.rm = TRUE),
       n_bt_model_wired      = n_bt_wired,
       n_bt_model_wired_cable = n_bt_wired_cable,
       n_wired_off           = n_wired_off,                                  # = n of confirmatory_wired.csv
       n_bt_model_wired_subset = n_bt_wired_off,                             # of n_bt_model_wired, in that subset
       n_bt_model_wired_subset_cable = n_bt_wired_off_cable,                 # of those, models that also take a cable
       n_added_rule_meets    = n_added_rule_meets,
       n_added_rule_excl     = n_added_rule_excl,
       n_spatial_off         = lev_n("Spatial audio / head tracking during the test", "Off"),
       n_quiet               = lev_n("Listening environment", "Quiet room"),
       pct_quiet             = round(pct(lev_n("Listening environment", "Quiet room"), n_listeners)),
       n_rate_48k            = lev_n(rate_var, "48 kHz"),                      # all published sessions
       n_browser_chromium    = lev_n(browser_var, "Chrome / Chromium-based"),   # all published sessions
       n_browser_firefox     = lev_n(browser_var, "Firefox-based"),
       n_browser_safari      = lev_n(browser_var, "Safari"),
       rating_min_median     = tab_time$value[1],
       rating_min_q1         = tab_time$value[2],
       rating_min_q3         = tab_time$value[3],
       rating_min_min        = tab_time$value[4],
       rating_min_max        = tab_time$value[5],
       rel_absdiff_median    = r1(median(mad_l)),
       rel_absdiff_q1        = r1(q1(mad_l)),
       rel_absdiff_q3        = r1(q3(mad_l)),
       rel_signed_mean       = r1(mean(rel_listener$mean_diff)),
       rel_r_group           = round(r_group, 2),
       rel_r_listener_median = round(median(r_l, na.rm = TRUE), 2),
       rel_r_listener_q1     = round(q1(r_l), 2),
       rel_r_listener_q3     = round(q3(r_l), 2),
       n_test_pages          = v_all$n_pages,
       ref_ge90_pct          = v_all$ref_ge90_pct,
       ref_ge90_pct_zhu      = v_ds("zhu", "ref_ge90_pct"),
       ref_ge90_pct_marco    = v_ds("marco", "ref_ge90_pct"),
       ref_median            = v_all$ref_median,
       ref_confusions        = v_all$ref_confusions_n,
       ref_confusions_zhu    = v_ds("zhu", "ref_confusions_n"),
       lp_median_zhu         = v_ds("zhu", "lp_median"),
       lp_median_marco       = v_ds("marco", "lp_median"))
)

# ---- save ---------------------------------------------------------------------------------------
write_csv(tab_flow,              file.path(r_out_dir, "04_screening_flow.csv"))
write_csv(tab_deviation,         file.path(r_out_dir, "04_deviation_confirmatory.csv"))
write_csv(tab_participants %>% mutate(percent = round(percent, 1)),   # rounded only here, so the tables round once
          file.path(r_out_dir, "04_participants_long.csv"), na = "")
write_csv(tab_participants_wide, file.path(r_out_dir, "04_participants_paper.csv"))
write_csv(tab_reliability,       file.path(r_out_dir, "04_repeat_reliability.csv"))
write_csv(tab_validity,          file.path(r_out_dir, "04_validity_reference_anchor.csv"))
write_csv(tibble(name = names(sample_text), value = unlist(sample_text)), file.path(r_out_dir, "04_sample_text_values.csv"))
write_csv(tibble(note = sample_notes),  file.path(r_out_dir, "04_sample_notes.csv"))
write_csv(tab_expertise,         file.path(r_out_dir, "04_expertise_split.csv"))

message(sprintf("sample: %d sessions, %d excluded, %d kept (%d strict-flagged, %d unreliable); repeat |diff| median %.1f; ref >= 90 on %.1f%% of pages",
                sample_text$n_sessions, sample_text$n_excluded, sample_text$n_kept, n_flag_strict, n_flag_unreliable,
                sample_text$rel_absdiff_median, sample_text$ref_ge90_pct))
