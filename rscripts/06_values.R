# LaTeX values: the numbers of the listening-test analysis as macros in results/latex_values.tex
# (\newcommand{\name}{value}).
#
#   Rscript rscripts/06_values.R      sources 00-04 (the model fits come from the cache) and writes the file
#
#   put_value(name, value, digits, signed, p_value)  registers a number under a macro name and returns its text
#   V(name)                                           the text of a registered value
#   register_values()                                 the key results, registered from the objects of 01-04:
#                                                     sample and screening (with the rule added to the analysis
#                                                     plan and the confirmatory tests as planned), questionnaire
#                                                     table, validity, reliability, descriptives, confirmatory and
#                                                     exploratory Wilcoxon tests, model contrasts, variance
#                                                     components, clip differences, ceiling, page position,
#                                                     stimulus measures
#   register_derived_values()                         numbers derived from those objects: headphone-check trials,
#                                                     robustness-check summaries, decision counts, clip summaries,
#                                                     band-level summaries of the stimuli, software versions
#   write_values(path)                                writes all registered values
# Macro names are letters only, camelCase: a topic prefix, then dataset, comparison or condition and the statistic,
# e.g. \confMarcoPropVsZhuEtAlMedianDiff. Keys: datasets Zhu, Marco; conditions Ref, Prop, ZhuEtAl, AtoB, Cardioid,
# LowAnchor; digits in labels are spelled out (zhu_003 -> ZhuThree, 48 kHz -> FortyEightKHz).
# Formatting: fixed decimals (rank-biserial r gets more than 2 when 2 would round it to +-1.00, see rb_digits() in
# 03_models.R); signed values and negative numbers are wrapped in \ensuremath{} (a true minus sign in
# text and in math); p-values carry their relation, "\ensuremath{= 0.012}" or "\ensuremath{< 0.001}", for text
# such as "p_Holm = 0.012"; percentages are numbers without the % sign.

# ---- registry ------------------------------------------------------------------------------------------------------
if (!exists("latex_values", inherits = FALSE) || !is.environment(latex_values)) {
  latex_values <- new.env()
  latex_values$.order <- character()
}

num_words <- function(n) {
  ones <- c("Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve",
            "Thirteen", "Fourteen", "Fifteen", "Sixteen", "Seventeen", "Eighteen", "Nineteen")
  tens <- c("", "", "Twenty", "Thirty", "Forty", "Fifty", "Sixty", "Seventy", "Eighty", "Ninety")
  if (n < 20) return(ones[n + 1])
  if (n < 100) return(paste0(tens[n %/% 10 + 1], if (n %% 10) ones[n %% 10 + 1] else ""))
  if (n < 1000) return(paste0(ones[n %/% 100 + 1], "Hundred", if (n %% 100) num_words(n %% 100) else ""))
  stop("num_words: ", n, " is too large for a macro name")
}
# "Zhu 003" -> "ZhuThree", "1-3" -> "OneToThree", "55+" -> "FiftyFivePlus", "44.1 kHz" -> "FortyFourPointOneKHz"
letters_only <- function(x) {
  x <- gsub("([0-9])-([0-9])", "\\1 To \\2", x)
  x <- gsub("([0-9])\\.([0-9])", "\\1 Point \\2", x)
  x <- gsub("\\+", " Plus ", x)
  m <- gregexpr("[0-9]+", x)
  regmatches(x, m) <- lapply(regmatches(x, m), function(d) paste0(" ", vapply(as.integer(d), num_words, ""), " "))
  w <- strsplit(gsub("[^A-Za-z]+", " ", x), " ")[[1]]
  w <- w[w != ""]
  paste0(toupper(substring(w, 1, 1)), substring(w, 2), collapse = "")
}
mname <- function(...) {
  n <- paste0(vapply(c(...), letters_only, ""), collapse = "")
  paste0(tolower(substr(n, 1, 1)), substr(n, 2, nchar(n)))
}

key_ds   <- c(zhu = "Zhu", marco = "Marco")
key_cond <- c(reference = "Ref", proposed_crm_v2 = "Prop", zhu2022 = "ZhuEtAl", a2b_btpab = "AtoB",
              anchor_foa_cardioid = "Cardioid", anchor_lp3500 = "LowAnchor")
key_cmp  <- function(comparison) paste0("PropVs", key_cond[sub("^proposed_crm_v2 vs ", "", comparison)])
key_clip <- function(clip) vapply(as.character(label_clip(clip)), letters_only, "", USE.NAMES = FALSE)

fmt_p_rel <- function(p) ifelse(p < 0.001, "< 0.001", paste("=", formatC(p, format = "f", digits = 3)))

# digits = NA keeps R's default printing (e.g. a median of integer ratings: 28 or 28.5); character values stay text
put_value <- function(name, value, digits = 0, signed = FALSE, p_value = FALSE) {
  stopifnot(length(name) == 1, grepl("^[a-z][A-Za-z]*$", name), length(value) == 1)
  if (is.character(value)) {
    text <- value; tex <- value
  } else if (is.na(value)) {
    stop("put_value: ", name, " is NA")
  } else if (p_value) {
    text <- fmt_p_rel(value); tex <- sprintf("\\ensuremath{%s}", sub(" ", "", text))
  } else {
    text <- if (is.na(digits)) format(value) else if (signed) sprintf(paste0("%+.", digits, "f"), value)
            else formatC(value, format = "f", digits = digits)
    tex <- if (grepl("^[-+]", text)) sprintf("\\ensuremath{%s}", text) else text
  }
  old <- get0(name, envir = latex_values, inherits = FALSE)
  if (!is.null(old) && !identical(old$text, text))
    stop(sprintf("value %s registered twice with different values: %s, then %s", name, old$text, text))
  if (is.null(old)) {
    assign(name, list(text = text, tex = tex), envir = latex_values)
    latex_values$.order <- c(latex_values$.order, name)
  }
  text
}
V <- function(name) {
  x <- get0(name, envir = latex_values, inherits = FALSE)
  if (is.null(x)) stop("V(): no value registered under ", name)
  x$text
}

write_values <- function(path) {
  nm <- latex_values$.order
  lines <- c(sprintf("%% LaTeX values of the listening-test analysis (%s). Generated by rscripts/06_values.R from", data_label),
             "% the public data; do not edit: rerun run_all.sh. Use \\name{} or $\\name$ in the text.",
             sprintf("\\newcommand{\\%s}{%s}", nm, vapply(nm, function(n) get(n, envir = latex_values)$tex, "")))
  writeLines(enc2utf8(lines), path, useBytes = TRUE)
  invisible(length(nm))
}

# ---- derived tables ---------------------------------------------------------------------------------------------
# Descriptives of the listener means per dataset x condition: median/IQR and mean with t-based 95% CI (BS.1534-3),
# with the percentile bootstrap CI of the Python summary.csv alongside.
desc_table <- function() {
  py_boot <- read_csv(file.path(res_dir, "summary.csv"), show_col_types = FALSE) %>%
    filter(criterion == "overall") %>%
    transmute(dataset = factor(dataset, ds_levels), condition = factor(stimulus, cond_levels),
              boot_lo = ci95_lo, boot_hi = ci95_hi)
  lmeans %>% group_by(dataset, condition) %>%
    summarise(median = median(score), q1 = q1(score), q3 = q3(score), mean_ci(score), .groups = "drop") %>%
    left_join(py_boot, by = c("dataset", "condition"))
}
# Per-listener paired differences, proposed minus each comparison: median with its distribution-free CI and counts
pdiff_table <- function() {
  fig_data$diff_points %>%
    group_by(dataset = as.character(dataset), other = as.character(other)) %>%
    summarise(median_ci(diff), mean = mean(diff), n_pos = sum(diff > 0), n_neg = sum(diff < 0),
              n_tie = sum(diff == 0), .groups = "drop")
}
stim_tables <- function() {
  if (!file.exists(file.path(stim_dir, "stimulus_summary_per_dataset.csv"))) return(NULL)
  list(ds    = read_csv(file.path(stim_dir, "stimulus_summary_per_dataset.csv"), show_col_types = FALSE),
       clip  = read_csv(file.path(stim_dir, "stimulus_summary_per_clip.csv"), show_col_types = FALSE),
       bands = read_csv(file.path(stim_dir, "stimulus_bands_vs_reference.csv"), show_col_types = FALSE))
}

# ---- the key results ---------------------------------------------------------------------------------------------
register_values <- function() {
  pv <- put_value

  # sample, screening, design (counts the tables below do not hold)
  st <- sample_text
  for (k in c("n_sessions", "n_participant_codes", "n_excluded", "n_kept", grep("^excl_", names(st), value = TRUE),
              "n_other_testid", "n_invalid_pages_kept", "n_flag_strict", "n_flag_unreliable", "n_age_18_34",
              "pct_age_18_34", "n_bt_model_wired", "n_bt_model_wired_cable", "n_bt_model_wired_subset"))
    pv(mname(k), st[[k]], 0)
  pv("nBtModelWiredOnly", n_bt_wired_only, 0)
  pv("nWiredNoModel", n_wired_no_model, 0)
  pv("nConditions", length(cond_levels), 0)
  pv("nTestPages", max(count(distinct(scores, listener, page_id), listener)$n), 0)   # per listener, by design
  pv("nPagesPerDataset", max(lmeans$n_pages), 0)
  for (ds in ds_levels) pv(mname("nClips", key_ds[[ds]]), n_distinct(scores$clip[scores$dataset == ds]), 0)
  pv("nRatingsMOne", nrow(d3), 0)
  pv("screenRefMissPct", 100 * MAX_REF_MISS_FRAC, 0)
  pv("screenStrictRefMissPct", 100 * STRICT_REF_MISS_FRAC, 0)
  pv("screenMaxRepeatDiff", MAX_REPEAT_DIFF, 0)
  pv("collectionFirstDate", format(collection_dates[["first"]]))
  pv("collectionLastDate", format(collection_dates[["last"]]))
  pv("playerNOriginal", player_info$n_original, 0)
  pv("playerNFixed", player_info$n_fixed, 0)
  pv("playerNNoCompletionTime", player_info$n_unknown, 0)
  pv("playerCacheMinutes", player_info$cache_min, 0)

  # questionnaire table (kept listeners; sample rate and browser over all published sessions)
  var_key <- c("Age (years)" = "Age", "Known hearing impairment (self-reported)" = "Hearing",
               "Music experience" = "Music", "Audio engineering experience" = "AudioEng",
               "Spatial / binaural audio experience" = "Spatial", "Previous listening tests" = "Tests",
               "Headphone type" = "HpType", "Headphone connection" = "HpConnection",
               "Spatial audio / head tracking during the test" = "SpatialProcessing",
               "Listening environment" = "Environment")
  var_key[[rate_var]] <- "SessionsSampleRate"
  var_key[[browser_var]] <- "SessionsBrowser"
  tp <- tab_participants %>% filter(is.na(value))
  stopifnot(all(tp$variable %in% names(var_key)))
  for (i in seq_len(nrow(tp))) {
    base <- mname("part", var_key[[tp$variable[i]]], tp$level[i])
    denom <- if (startsWith(var_key[[tp$variable[i]]], "Sessions")) n_all_sessions else n_listeners
    pv(base, tp$n[i], 0)
    pv(paste0(base, "Pct"), 100 * tp$n[i] / denom, 0)
  }
  pv("partNSessionsDenominator", n_all_sessions, 0)
  tt <- tab_time
  for (i in seq_len(nrow(tt))) pv(mname("ratingMin", tt$level[i]), tt$value[i], 1)

  # validity: hidden reference and LP anchor (medians and quartiles with one fixed decimal, so the format does not
  # change between exports)
  vkey <- c("Both datasets" = "All", setNames(key_ds, as.character(label_ds(names(key_ds)))))
  vcols <- c(n_pages = 0, ref_ge90_n = 0, ref_ge90_pct = 1, ref_median = 1, ref_q1 = 1, ref_q3 = 1,
             ref_confusions_n = 0, lp_median = 1, lp_q1 = 1, lp_q3 = 1, lp_median_listener_mean = 1)
  for (i in seq_len(nrow(tab_validity))) for (cl in names(vcols))
    pv(mname("validity", vkey[[tab_validity$dataset[i]]], cl), tab_validity[[cl]][i], vcols[[cl]])
  pv("validityAllRefBelowNinetyN", tab_validity$n_pages[1] - tab_validity$ref_ge90_n[1], 0)

  # the screening rule added to the analysis plan, and the screening as planned
  pv("addedRuleRefLimit", added_rule$ref_limit, 0)
  pv("addedRuleMinSharePct", 100 * added_rule$min_share, 0)
  pv("addedRuleNMeets", n_added_rule_meets, 0)
  pv("addedRuleNExcluded", n_added_rule_excl, 0)
  pv("plannedNKept", sum(screen_planned$status == "kept"), 0)
  pv("plannedNExcluded", sum(screen_planned$status == "excluded"), 0)
  pv("plannedSameDecisions", sum(tab_deviation$same_decision), 0)
  pv("plannedSameSign", sum(tab_deviation$same_sign), 0)
  pv("plannedNTests", nrow(tab_deviation), 0)

  # reliability (repeated pages, hidden reference excluded)
  rl <- rel_listener
  rel <- list(relNListeners = list(nrow(rl), 0), relNListenersBothPages = list(sum(rl$n_pages == 2), 0),
              relPairsPerListener = list(median(rl$n_pairs), 0),
              relAbsDiffMedian = list(median(rl$mean_abs_diff), 1), relAbsDiffLowerQuartile = list(q1(rl$mean_abs_diff), 1),
              relAbsDiffUpperQuartile = list(q3(rl$mean_abs_diff), 1), relAbsDiffMin = list(min(rl$mean_abs_diff), 1),
              relAbsDiffMax = list(max(rl$mean_abs_diff), 1),
              relAbsDiffMedianWithRef = list(rep_median_with_ref, 1),
              relNAboveLimit = list(sum(rl$mean_abs_diff > MAX_REPEAT_DIFF), 0),
              relSignedMean = list(mean(rl$mean_diff), 1, TRUE),
              relRGroup = list(r_group, 2), relRListenerMedian = list(median(rl$r, na.rm = TRUE), 2),
              relRListenerLowerQuartile = list(q1(rl$r), 2), relRListenerUpperQuartile = list(q3(rl$r), 2),
              relNRUndefined = list(sum(is.na(rl$r)), 0))
  for (k in names(rel)) pv(k, rel[[k]][[1]], rel[[k]][[2]], signed = length(rel[[k]]) > 2 && rel[[k]][[3]])

  # descriptives per dataset x condition (listener means)
  desc <- desc_table()
  desc_stats <- c(Mean = "mean", Lo = "lo", Hi = "hi", Median = "median", LowerQuartile = "q1", UpperQuartile = "q3",
                  BootLo = "boot_lo", BootHi = "boot_hi")
  for (i in seq_len(nrow(desc))) {
    b <- mname("desc", key_ds[[as.character(desc$dataset[i])]], key_cond[[as.character(desc$condition[i])]])
    for (s in names(desc_stats)) pv(paste0(b, s), desc[[desc_stats[[s]]]][i], 1)
  }
  pv("descTVsBootMaxDiff", with(desc, max(abs(c(round(lo, 1) - round(boot_lo, 1), round(hi, 1) - round(boot_hi, 1))))), 1)   # as printed

  # confirmatory Wilcoxon tests (Python) and their robustness subsets; the cardioid tests (R port)
  pd <- pdiff_table()
  reg_tests <- function(tab, prefix, with_ci = FALSE, boot = FALSE) {
    for (i in seq_len(nrow(tab))) {
      b <- mname(prefix, key_ds[[tab$dataset[i]]], key_cmp(tab$comparison[i]))
      pv(paste0(b, "N"), tab$n[i], 0)
      pv(paste0(b, "MedianDiff"), tab$median_diff[i], 1, signed = TRUE)
      pv(paste0(b, "MeanDiff"), tab$mean_diff[i], 1, signed = TRUE)
      if (boot) {
        pv(paste0(b, "MeanBootLo"), tab$mean_diff_ci95_lo[i], 1)
        pv(paste0(b, "MeanBootHi"), tab$mean_diff_ci95_hi[i], 1)
      }
      pv(paste0(b, "RankBiserial"), tab$rank_biserial[i], rb_digits(tab$rank_biserial[i]))
      pv(paste0(b, "W"), tab$W[i], NA)
      pv(paste0(b, "P"), tab$p[i], p_value = TRUE)
      pv(paste0(b, "PHolm"), tab$p_holm[i], p_value = TRUE)
      if (with_ci) {
        r <- pd[pd$dataset == tab$dataset[i] & paste("proposed_crm_v2 vs", pd$other) == tab$comparison[i], ]
        stopifnot(nrow(r) == 1, abs(r$median - tab$median_diff[i]) < 1e-9)
        pv(paste0(b, "MedianLo"), r$lo, 1)
        pv(paste0(b, "MedianHi"), r$hi, 1)
        pv(paste0(b, "NHigher"), r$n_pos, 0)
        pv(paste0(b, "NLower"), r$n_neg, 0)
        pv(paste0(b, "NTie"), r$n_tie, 0)
      }
    }
  }
  reg_tests(conf, "conf", with_ci = TRUE, boot = TRUE)
  reg_tests(conf_planned, "plannedConf", boot = TRUE)   # as planned, without the added screening rule
  reg_tests(conf_strict, "confStrict", boot = TRUE)
  reg_tests(conf_wired, "confWired", boot = TRUE)
  reg_tests(tab_cardioid_wilcoxon, "cardioid", with_ci = TRUE)
  if (!is.null(tab_player)) reg_tests(tab_player, "confOriginalPlayer")

  # model contrasts: M1 (analysis plan), M1_ds and M3 (random part), M2 and M2_ds (cardioid), beta and ordered beta
  reg_contrasts <- function(tab, prefix, digits = 1, signed = TRUE, df = TRUE) {
    for (i in seq_len(nrow(tab))) {
      b <- mname(prefix, key_ds[[tab$dataset[i]]], key_cmp(tab$comparison[i]))
      pv(paste0(b, "Est"), tab$estimate[i], digits, signed = signed)
      pv(paste0(b, "Lo"), tab$ci95_lo[i], digits)
      pv(paste0(b, "Hi"), tab$ci95_hi[i], digits)
      if (df) pv(paste0(b, "Df"), tab$df[i], 1)
      pv(paste0(b, "PHolm"), tab$p_holm[i], p_value = TRUE)
    }
  }
  sens_prefix <- c(M1 = "mOne", M1_ds = "mOneDs", M3 = "mThree")
  for (m in names(sens_prefix)) reg_contrasts(tab_contrasts_sens %>% filter(model == m), sens_prefix[[m]])
  reg_contrasts(tab_contrasts_cardioid %>% filter(model == "M2"), "mTwo")
  reg_contrasts(tab_contrasts_cardioid %>% filter(model == "M2_ds"), "mTwoDs")
  reg_contrasts(tab_contrasts_beta %>% filter(scale == "odds ratio"), "betaOr", digits = 2, signed = FALSE, df = FALSE)
  reg_contrasts(tab_contrasts_beta %>% filter(scale != "odds ratio"), "betaPts", df = FALSE)
  reg_contrasts(tab_contrasts_ordbeta, "ordBeta", digits = 2, df = FALSE)
  pv("mOneSameDecisionAsWilcoxon", sum(decision(tab_contrasts$p_holm) == decision(tab_contrasts$wilcoxon_p_holm)), 0)
  pv("mOneNContrasts", nrow(tab_contrasts), 0)
  pv("mOneCiRatioMin", min(ci_ratio), 1)
  pv("mOneCiRatioMax", max(ci_ratio), 1)
  bor <- tab_contrasts_beta %>% filter(scale == "odds ratio")
  pv("betaSameSignAsMOne", sum(bor$same_sign_as_m1), 0)
  pv("betaSameDecisionAsMOne", sum(bor$same_decision_as_m1), 0)
  pv("ordBetaSameSignAsMOne", sum(tab_contrasts_ordbeta$same_sign_as_m1), 0)
  pv("ordBetaSameDecisionAsMOne", sum(tab_contrasts_ordbeta$same_decision_as_m1), 0)
  fx_key <- function(term) {
    term <- sub("^\\(Intercept\\)$", "Intercept", term)
    term <- gsub("system([^:]+)", "Sys\\1", term)
    term <- gsub("dataset([^:]+)", "Ds\\1", term)
    for (k in names(key_cond)) term <- gsub(paste0("Sys", k), paste0("Sys", key_cond[[k]]), term, fixed = TRUE)
    for (k in names(key_ds)) term <- gsub(paste0("Ds", k), paste0("Ds", key_ds[[k]]), term, fixed = TRUE)
    gsub(":", "", term)
  }
  for (i in seq_len(nrow(tab_m1_fixed))) {
    b <- mname("mOneFixed", fx_key(tab_m1_fixed$term[i]))
    pv(paste0(b, "Est"), tab_m1_fixed$estimate[i], 1, signed = TRUE)
    pv(paste0(b, "Lo"), tab_m1_fixed$ci95_lo[i], 1)
    pv(paste0(b, "Hi"), tab_m1_fixed$ci95_hi[i], 1)
  }

  # variance components, ICCs, random-effect SDs, likelihood-ratio tests
  vc_key <- c(listener = "Listener", listener_x_system = "ListenerSystem", clip = "Clip", clip_x_system = "ClipSystem",
              residual = "Residual")
  for (i in seq_len(nrow(tab_varcomp))) {
    b <- mname("varComp", vc_key[[tab_varcomp$component[i]]])
    pv(paste0(b, "Var"), tab_varcomp$variance[i], 1)
    pv(paste0(b, "Sd"), tab_varcomp$sd[i], 1)
    pv(paste0(b, "SharePct"), 100 * tab_varcomp$share_of_total[i], 0)
  }
  icc_key <- c("listener" = "Listener", "listener + listener x system" = "ListenerSystem", "clip" = "Clip",
               "clip + clip x system" = "ClipSystem", "all random effects" = "Adjusted")
  for (i in seq_len(nrow(tab_icc))) pv(mname("icc", icc_key[[tab_icc$icc[i]]]), tab_icc$value[i], 2)
  pv("sdMOneDsClipSystemZhu", sd_of("M1_ds", "clip:system (zhu)"), 1)
  pv("sdMOneDsClipSystemMarco", sd_of("M1_ds", "clip:system (marco)"), 1)
  pv("sdMOneListenerSystem", sd_of("M1", "listener:system"), 1)
  pv("sdMThreeListenerSystem", sd_of("M3", "listener:system"), 1)
  pv("sdMThreePage", sd_of("M3", "listener:clip"), 1)
  pv("sdMThreeListenerSystemDataset", sd_of("M3", "listener:system:dataset"), 1)
  lrt_key <- c("lrtClipSystem", "lrtClipSystemReml", "lrtClipSystemPerDataset", "lrtPage", "lrtListenerSystemDataset")
  stopifnot(nrow(tab_lrt) == length(lrt_key))
  for (i in seq_len(nrow(tab_lrt))) {
    pv(paste0(lrt_key[i], "Chisq"), tab_lrt$chisq[i], 1)
    pv(paste0(lrt_key[i], "Df"), tab_lrt$df[i], 0)
    pv(paste0(lrt_key[i], "P"), tab_lrt$p_used[i], p_value = TRUE)
  }

  # per-clip differences and their heterogeneity
  for (i in seq_len(nrow(tab_clip_contrasts))) {
    r <- tab_clip_contrasts[i, ]
    b <- mname("clip", key_ds[[r$dataset]], key_clip(r$clip), key_cmp(r$comparison))
    pv(paste0(b, "Diff"), r$raw_mean_diff, 1, signed = TRUE)
    pv(paste0(b, "Lo"), r$t_lo, 1)
    pv(paste0(b, "Hi"), r$t_hi, 1)
    if (!is.na(r$p_t_holm)) pv(paste0(b, "PHolm"), r$p_t_holm, p_value = TRUE)
    if (!is.na(r$model_diff)) pv(paste0(b, "ModelDiff"), r$model_diff, 1, signed = TRUE)
  }
  for (i in seq_len(nrow(tab_clip_heterogeneity))) {
    r <- tab_clip_heterogeneity[i, ]
    b <- mname("clipHet", key_ds[[r$dataset]], key_cmp(r$comparison))
    pv(paste0(b, "Chisq"), r$chisq, 1)
    pv(paste0(b, "Df"), r$df, 0)
    pv(paste0(b, "P"), r$p, p_value = TRUE)
  }

  # ceiling; A2B against the hidden reference on Zhu
  for (i in seq_len(nrow(tab_ceiling))) {
    b <- mname("ceil", key_ds[[as.character(tab_ceiling$dataset[i])]], key_cond[[as.character(tab_ceiling$condition[i])]])
    pv(paste0(b, "AtHundredPct"), 100 * tab_ceiling$share_100[i], 0)
    pv(paste0(b, "AtLeastNinetyPct"), 100 * tab_ceiling$share_ge_90[i], 0)
  }
  pv("ceilAllAtHundredPct", 100 * mean(d3$score == 100), 1)
  a2b <- a2b_vs_ref_zhu
  pv("atobRefZhuGePct", 100 * a2b$ge, 0)
  pv("atobRefZhuBothHundredPct", 100 * a2b$both_100, 0)
  pv("atobRefZhuGtPct", 100 * a2b$gt, 0)
  pv("atobRefZhuListenerMeanDiffAbs", abs(a2b$listener_mean_diff), 1)
  pv("atobRefZhuListenerMeanDiff", a2b$listener_mean_diff, 1, signed = TRUE)
  pv("atobRefZhuListenerMedianDiff", a2b$listener_median_diff, 1, signed = TRUE)
  pv("atobRefZhuNGe", a2b$n_listeners_a2b_ge_ref, 0)
  pv("atobRefZhuN", a2b$n_listeners, 0)
  pv("atobRefZhuP", a2b$wilcoxon_p, p_value = TRUE)

  # page position
  if (!is.null(tab_position)) {
    pc <- pos_row("common slope"); px <- pos_row("system x position")
    pv("positionNPages", max(d3_pos$position), 0)
    pv("positionSlope", pc$estimate, 2, signed = TRUE)
    pv("positionSlopeLo", pc$ci95_lo, 2)
    pv("positionSlopeHi", pc$ci95_hi, 2)
    pv("positionSlopeChisq", pc$chisq, 1)
    pv("positionSlopeDf", pc$df, 0)
    pv("positionSlopeP", pc$p, p_value = TRUE)
    pv("positionSystemChisq", px$chisq, 1)
    pv("positionSystemDf", px$df, 0)
    pv("positionSystemP", px$p, p_value = TRUE)
  }

  # expertise split (exploratory)
  ex <- tab_expertise
  pv("expertN", unique(ex$n_expert), 0)
  pv("expertNOther", unique(ex$n_other), 0)
  pv("expertNComparisons", nrow(ex), 0)
  pv("expertNLargerAbsMedian", sum(ex$expert_larger_abs_median), 0)
  pv("expertNSameSign", sum(ex$same_sign), 0)
  pv("expertNCiExcludesZero", sum(ex$ci_excludes_0, na.rm = TRUE), 0)

  # stimulus measures: mean over the clips of a dataset (dB; IACC change unitless)
  stim <- stim_tables()
  if (!is.null(stim)) {
    meas <- c(dlevel_lt1k_db = "LevelBelowOneK", dlevel_1k3k_db = "LevelOneToThreeK", dlevel_gt3k_db = "LevelAboveThreeK",
              spec_rms_db = "SpecRms", spec_rms_lt1k_db = "SpecRmsBelowOneK", spec_rms_1k3k_db = "SpecRmsOneToThreeK",
              spec_rms_gt3k_db = "SpecRmsAboveThreeK", diacc_band_gt3k = "IaccChangeAboveThreeK")
    sd <- stim$ds %>% filter(measure %in% names(meas))
    for (i in seq_len(nrow(sd)))
      pv(mname("stim", key_ds[[sd$dataset[i]]], key_cond[[sd$condition[i]]], meas[[sd$measure[i]]]), sd$mean[i],
         if (sd$measure[i] == "diacc_band_gt3k") 2 else 1, signed = startsWith(sd$measure[i], "dlevel") || sd$measure[i] == "diacc_band_gt3k")
    iacc <- stim$bands %>% filter(fc_hz >= 3000) %>% group_by(dataset, condition) %>% summarise(m = mean(iacc), .groups = "drop")
    for (i in seq_len(nrow(iacc)))
      pv(mname("stim", key_ds[[iacc$dataset[i]]], key_cond[[iacc$condition[i]]], "IaccAboveThreeK"), iacc$m[i], 2)
  }
  invisible(length(latex_values$.order))
}

# ---- numbers derived from the objects of 01-04 ---------------------------------------------------------------------
register_derived_values <- function() {
  pv <- put_value
  # trial counts of the headphone check, read from the screening strings, e.g. "pass (L/R 4/4, antiphase 6/6, ...)"
  trials <- function(what) {
    m <- regmatches(screen$headphone_check, regexpr(paste0(what, " [0-9]+/[0-9]+"), screen$headphone_check))
    paste(unique(sub(".*/", "", m)), collapse = " or ")
  }
  pv("hpCheckLrTrials", trials("L/R"))
  pv("hpCheckAntiphaseTrials", trials("antiphase"))

  # robustness checks of the plan (on the final kept set): n, decisions as in the main tests, largest median change
  robust <- function(tab, prefix) {
    j <- inner_join(conf, tab, by = c("dataset", "comparison"), suffix = c("", "_r"))
    pv(mname(prefix, "NListeners"), unique(tab$n), 0)
    pv(mname(prefix, "SameDecisions"), sum((j$p_holm < 0.05) == (j$p_holm_r < 0.05)), 0)
    pv(mname(prefix, "NTests"), nrow(j), 0)
    pv(mname(prefix, "MaxMedianChange"), max(abs(j$median_diff_r - j$median_diff)), 1)
  }
  robust(conf_strict, "confStrict")
  robust(conf_wired, "confWired")
  if (!is.null(tab_player)) {
    pv("playerSameDecisions", sum(tab_player$same_decision), 0)
    pv("playerNTests", nrow(tab_player), 0)
  }

  # sensitivity models: decisions that differ from M1 (registered only when there are any)
  changed <- function(tab, prefix)
    if (!all(tab$same_decision_as_m1)) pv(mname(prefix, "NChangedDecisions"), sum(!tab$same_decision_as_m1), 0)
  changed(tab_contrasts_sens %>% filter(model == "M1_ds"), "mOneDs")
  changed(tab_contrasts_sens %>% filter(model == "M3"), "mThree")

  # per-clip summaries
  mc_card <- tab_clip_contrasts %>% filter(dataset == "marco", comparison == "proposed_crm_v2 vs anchor_foa_cardioid")
  pv("clipMarcoPropVsCardioidNUnclear", sum(mc_card$direction == "no clear difference"), 0)
  zc <- tab_clip_contrasts %>% filter(dataset == "zhu", comparison == "proposed_crm_v2 vs zhu2022") %>%
    arrange(desc(raw_mean_diff))
  pv("clipZhuPropVsZhuEtAlMeanWithoutTop", mean(zc$raw_mean_diff[-1]), 1, signed = TRUE)
  pv("clipZhuPropVsZhuEtAlNWithoutTop", nrow(zc) - 1, 0)
  pv("clipZhuPropVsZhuEtAlNUnclear", sum(zc$direction == "no clear difference"), 0)
  for (other in c("zhu2022", "a2b_btpab")) {
    k <- tab_clip_contrasts %>% filter(dataset == "marco", comparison == paste("proposed_crm_v2 vs", other)) %>%
      with(sum(raw_mean_diff > 0))
    pv(mname("clipMarco", key_cmp(paste("proposed_crm_v2 vs", other)), "NPositive"), k, 0)
  }

  # band-level summaries of the stimuli (results/stimuli; the acoustic measures do not use ratings)
  stim <- stim_tables()
  if (!is.null(stim)) {
    p_bands <- stim$bands %>% filter(dataset == "zhu", condition == "proposed_crm_v2") %>%
      group_by(band_hz) %>% summarise(d = mean(dlevel_db), .groups = "drop") %>% arrange(band_hz)
    deepest <- p_bands %>% slice_min(d, n = 1)
    # the dip: the run of adjacent bands at least 3 dB down around the deepest band (mean over clips)
    i <- which.min(p_bands$d); ok <- p_bands$d <= -3; lo <- hi <- i
    while (lo > 1 && ok[lo - 1]) lo <- lo - 1
    while (hi < nrow(p_bands) && ok[hi + 1]) hi <- hi + 1
    khz <- function(hz) as.character(hz / 1000)   # nominal band centres: 1, 1.25, ... 5
    if (ok[i]) {
      pv("stimZhuPropDipFromKHz", khz(p_bands$band_hz[lo]))
      pv("stimZhuPropDipToKHz", khz(p_bands$band_hz[hi]))
    }
    # reference energy above the 7 kHz mid-anchor cut-off (bands from 8 kHz up), relative to the whole spectrum
    ref_hf <- stim$bands %>% filter(condition == "reference") %>% group_by(dataset, clip) %>%
      summarise(l = 10 * log10(sum(10^(level_left_db[fc_hz >= 7000] / 10)) / sum(10^(level_left_db / 10))),
                r = 10 * log10(sum(10^(level_right_db[fc_hz >= 7000] / 10)) / sum(10^(level_right_db / 10))),
                .groups = "drop") %>% mutate(db = (l + r) / 2)
    pv("stimRefAboveSevenKBelowTotalMin", -max(ref_hf$db), 0)
    pv("stimRefAboveSevenKBelowTotalMax", -min(ref_hf$db), 0)
    others_max <- stim$clip %>% filter(dataset == "zhu", condition %in% c("zhu2022", "a2b_btpab")) %>%
      with(max(abs(c(dlevel_1k3k_db, dlevel_gt3k_db))))
    # paired across the Zhu clips: rating advantage of proposed over zhu2022 vs its difference in spectral distance
    rat <- scores %>% filter(dataset == "zhu", condition %in% c("proposed_crm_v2", "zhu2022")) %>%
      group_by(clip = as.character(clip), condition = as.character(condition)) %>% summarise(r = mean(score), .groups = "drop")
    pz <- stim$clip %>% filter(dataset == "zhu", condition %in% c("proposed_crm_v2", "zhu2022")) %>%
      select(clip, condition, spec_rms_db) %>% inner_join(rat, by = c("clip", "condition")) %>%
      pivot_wider(names_from = condition, values_from = c(spec_rms_db, r))
    dx <- pz$spec_rms_db_proposed_crm_v2 - pz$spec_rms_db_zhu2022
    dy <- pz$r_proposed_crm_v2 - pz$r_zhu2022
    rho <- cor(rank(dx), rank(dy))
    # exact two-sided permutation p over all orderings (n is the number of clips, 6 here)
    perm <- function(n) if (n == 1) matrix(1L) else { p <- perm(n - 1); do.call(rbind, lapply(seq_len(n), function(i) cbind(i, p + (p >= i)))) }
    p_rho <- if (length(dx) <= 8) mean(abs(apply(perm(length(dx)), 1, function(i) cor(rank(dx), rank(dy)[i]))) >= abs(rho) - 1e-12) else NA
    pv("stimZhuPropDeepestBandDb", deepest$d, 1)
    pv("stimZhuPropDeepestBandHz", deepest$band_hz, 0)
    pv("stimZhuPropLevelAboveTenK", mean(p_bands$d[p_bands$band_hz >= 10000]), 1, signed = TRUE)
    pv("stimZhuOthersMaxAbsLevel", others_max, 1)
    pv("stimZhuRatingAdvantageVsSpecRmsRho", rho, 2)
    pv("stimZhuRatingAdvantageVsSpecRmsP", p_rho, p_value = TRUE)
  }

  # FOA cardioid decode minus the low anchor (means of the listener means)
  desc <- desc_table()
  dmean <- function(ds, cond) desc$mean[desc$dataset == ds & desc$condition == cond]
  for (ds in ds_levels)
    pv(mname("desc", key_ds[[ds]], "CardioidMinusLowAnchor"), dmean(ds, "anchor_foa_cardioid") - dmean(ds, "anchor_lp3500"), 1)

  pv("figRepeatPairsPerListener", paste(n_rep_pairs, collapse = "/"))
  for (p in c("lme4", "lmerTest", "pbkrtest", "emmeans", "glmmTMB", "DHARMa"))
    pv(mname("ver", p), as.character(packageVersion(p)))
  pv("verR", paste(R.version$major, R.version$minor, sep = "."))
  invisible(length(latex_values$.order))
}

# ---- run as a script: compute everything and write the file --------------------------------------------------------
if (sys.nframe() == 0L) {
  local({
    here_dir <- dirname(normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))))
    for (f in c("00_paths.R", "01_data.R", "02_figures.R", "03_models.R", "04_sample.R"))
      source(file.path(here_dir, f), local = globalenv())
  })
  register_values()
  register_derived_values()
  n <- write_values(values_tex)
  message(sprintf("%d LaTeX values written to results/latex_values.tex", n))
}
