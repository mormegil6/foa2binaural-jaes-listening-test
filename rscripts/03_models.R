# Mixed models of the page-level ratings, plus the listener-mean tests that R adds to the Python ones.
# Source after 00_paths.R and 01_data.R.
#   M1         the mixed model of the analysis plan (listed there under "Exploratory", same as the Python one): three
#              systems, crossed random intercepts for listener, listener x system, clip and clip x system
#   M1_ds      sensitivity: M1 with a separate clip x system variance per dataset (the Zhu clips vary more)
#   M3         sensitivity: M1_ds plus page (listener x clip) and listener x system x dataset intercepts
#   M2, M2_ds  exploratory: M1 / M1_ds with the FOA cardioid decode as a fourth level (proposed vs cardioid)
#   m_beta     bounded-scale check: beta GLMM (logit) on the squeezed 0-1 scores, random part of M1
#   m_ordbeta  bounded-scale check: ordered beta GLMM (glmmTMB::ordbeta), which takes 0 and 100 as they are
#   position   exploratory: M1 plus the page's position in the session (drift of the scale use, fatigue)
# Listener-mean tests (the Python confirmatory test, ported from scipy): proposed vs the cardioid decode, and the
# confirmatory tests on the sessions that ran the original web player (player column of data/sessions.csv), once
# some sessions ran the player fixed on 2026-11-16.
# Objects for the Rmd: m1, m1_ds, m3, m2, m2_ds, m_beta, m_ordbeta, tab_m1_fixed, tab_emm, tab_contrasts,
#   tab_contrasts_sens, tab_contrasts_cardioid, tab_cardioid_wilcoxon, tab_contrasts_beta, tab_contrasts_ordbeta,
#   tab_varcomp, tab_varcomp_sens, tab_icc, tab_lrt, tab_clip_contrasts, tab_clip_heterogeneity, tab_ceiling,
#   a2b_vs_ref_zhu, tab_position, tab_player, player_info, wilcoxon_check, model_notes, sim_beta (DHARMa residuals).
# Figures: plots/90_diag_M1_LMM_residuals.png, plots/90_diag_beta_GLMM_DHARMa.png.
# Fits, emmeans grids and DHARMa simulations are cached in results/R/03_models_fitted.rds and reused while the model
# data and the model code are unchanged; options(foa2bin.refit = TRUE) forces a refit.

suppressPackageStartupMessages({
  library(lme4)
  library(lmerTest)   # after lme4: lmer() with Satterthwaite / Kenward-Roger tests
  library(glmmTMB)
  library(emmeans)
  library(DHARMa)
  library(ggplot2)
  library(patchwork)
})

# ---- model data ---------------------------------------------------------------------------------------------
# First levels are the reference levels: proposed (system) and zhu (dataset), as in the Python model.
model_data <- function(levs) {
  scores %>%
    filter(condition %in% levs) %>%
    mutate(system = factor(as.character(condition), levels = levs),
           # 0/1 dummies give each dataset its own clip x system variance: (0 + zhu | clip:system)
           zhu = as.numeric(dataset == "zhu"), marco = as.numeric(dataset == "marco")) %>%
    select(listener, dataset, clip, page_id, system, score, zhu, marco)
}
systems_m2 <- c(systems, "anchor_foa_cardioid")
d3 <- model_data(systems)
d4 <- model_data(systems_m2)

# Beta needs y in (0, 1) and 0/100 ratings are common (ceiling), so squeeze toward 0.5 (Smithson & Verkuilen 2006).
# The ordered beta model takes the 0-1 scores as they are.
n_beta    <- nrow(d3)
squeeze   <- function(score) (score / 100 * (n_beta - 1) + 0.5) / n_beta
unsqueeze <- function(y) (y * n_beta - 0.5) / (n_beta - 1) * 100       # back to score points
d3$y01     <- squeeze(d3$score)
d3$score01 <- d3$score / 100

# ---- page position in the session ---------------------------------------------------------------------------
# scores_long.csv has no page order, but data/ratings.csv lists each session's pages in the order they were shown
# (it keeps the row order of the results sheet). That is checked, not assumed: the config shows the training pages
# first and the repeats last, so in a correctly ordered session they sit at those positions. If any kept session
# fails, the position check is skipped.
sheet_pages <- read_csv(ratings_csv, show_col_types = FALSE, col_types = cols(.default = col_character())) %>%
  select(test_id, uuid, trial_id) %>%
  mutate(row = row_number()) %>%
  filter(test_id == TEST_ID, uuid %in% screen$uuid[screen$status == "kept"], !is.na(trial_id)) %>%
  group_by(uuid, trial_id) %>%
  summarise(first_row = min(row), .groups = "drop") %>%
  group_by(uuid) %>%
  mutate(position = rank(first_row), is_train = startsWith(trial_id, "training"),
         is_repeat = endsWith(trial_id, "_repeat"),
         order_ok = all(position[is_train] == seq_len(sum(is_train))) &&
           all(position[is_repeat] > max(position[!is_repeat]))) %>%
  ungroup()
page_order_ok <- nrow(sheet_pages) > 0 && all(sheet_pages$order_ok) &&
  n_distinct(sheet_pages$uuid) == n_listeners
page_pos <- sheet_pages %>%
  filter(!is_train, !is_repeat) %>%
  group_by(uuid) %>% mutate(position = rank(first_row)) %>% ungroup() %>%   # 1 = first test page of the session
  inner_join(screen %>% select(uuid, listener = participant_id), by = "uuid") %>%
  select(listener, page_id = trial_id, position)
d3_pos <- if (page_order_ok) {
  d <- d3 %>% left_join(page_pos %>% mutate(listener = factor(listener, levels(d3$listener))),
                        by = c("listener", "page_id"))
  if (anyNA(d$position)) NULL else mutate(d, position_c = position - mean(position))   # centred: system terms keep their meaning
}

# ---- fits (cached) --------------------------------------------------------------------------------------------
# Fitted inside a function so the formula environment is this function's frame (d3, d4 and the fits): emmeans and
# update() find the data again after readRDS, and the RDS does not drag in the caller's workspace (Rmd or global).
fit_all <- function(d3, d4, d3_pos) {
  m1 <- lmer(score ~ system * dataset + (1 | listener) + (1 | listener:system) + (1 | clip) + (1 | clip:system),
             data = d3, REML = TRUE)
  # M1 forces one clip x system variance on both datasets; M1_ds lets each dataset have its own (M1 is the special
  # case of equal variances, so the REML LRT is an ordinary chi-square(1) test)
  m1_ds <- lmer(score ~ system * dataset + (1 | listener) + (1 | listener:system) + (1 | clip) +
                  (0 + zhu | clip:system) + (0 + marco | clip:system), data = d3, REML = TRUE)
  # Two terms that MUSHRA data usually need: the 6 versions on a page share that page's scale use (listener:clip is
  # the page, as every listener rated each clip once), and a listener's system preference may differ between the
  # datasets (the system ranking crosses over between them)
  m1_pg     <- update(m1, . ~ . + (1 | listener:clip))
  m1_pg_lsd <- update(m1_pg, . ~ . + (1 | listener:system:dataset))
  m3 <- lmer(score ~ system * dataset + (1 | listener) + (1 | listener:system) + (1 | listener:system:dataset) +
               (1 | listener:clip) + (1 | clip) + (0 + zhu | clip:system) + (0 + marco | clip:system),
             data = d3, REML = TRUE)

  m2 <- lmer(score ~ system * dataset + (1 | listener) + (1 | listener:system) + (1 | clip) + (1 | clip:system),
             data = d4, REML = TRUE)
  m2_ds <- lmer(score ~ system * dataset + (1 | listener) + (1 | listener:system) + (1 | clip) +
                  (0 + zhu | clip:system) + (0 + marco | clip:system), data = d4, REML = TRUE)

  m_beta <- glmmTMB(y01 ~ system * dataset + (1 | listener) + (1 | listener:system) + (1 | clip) + (1 | clip:system),
                    data = d3, family = beta_family(link = "logit"))
  m_ordbeta <- glmmTMB(score01 ~ system * dataset + (1 | listener) + (1 | listener:system) + (1 | clip) +
                         (1 | clip:system), data = d3, family = ordbeta())

  # Test of (1 | clip:system): ML refits for anova(); the REML pair (same fixed effects) is the cross-check.
  m1_ml       <- update(m1, REML = FALSE)
  m1_ml_no_cs <- update(m1_ml, . ~ . - (1 | clip:system))
  m1_no_cs    <- update(m1, . ~ . - (1 | clip:system))

  # Page position: fixed-effect terms, so the comparison uses ML fits
  pos <- if (!is.null(d3_pos)) {
    p0 <- lmer(score ~ system * dataset + (1 | listener) + (1 | listener:system) + (1 | clip) + (1 | clip:system),
               data = d3_pos, REML = FALSE)
    p1 <- update(p0, . ~ . + position_c)
    p2 <- update(p1, . ~ . + system:position_c)
    list(p0 = p0, p1 = p1, p2 = p2,
         trends = emtrends(p2, ~ system, var = "position_c", lmer.df = "asymptotic"))
  }

  # Kenward-Roger grids are the slow part after fitting (dense n x n matrices), so they are cached too.
  # Satterthwaite is the fallback if pbkrtest fails.
  emm_lmer <- function(m, d) {
    tryCatch(emmeans(m, ~ system | dataset, data = d, lmer.df = "kenward-roger", pbkrtest.limit = 1e4),
             error = function(e) emmeans(m, ~ system | dataset, data = d, lmer.df = "satterthwaite"))
  }
  coef_lmer <- function(m) {
    tryCatch(list(tab = coef(summary(m, ddf = "Kenward-Roger")), ddf = "Kenward-Roger"),
             error = function(e) list(tab = coef(summary(m, ddf = "Satterthwaite")), ddf = "Satterthwaite"))
  }

  list(m1 = m1, m1_ds = m1_ds, m1_pg = m1_pg, m1_pg_lsd = m1_pg_lsd, m3 = m3, m2 = m2, m2_ds = m2_ds,
       m_beta = m_beta, m_ordbeta = m_ordbeta, m1_ml = m1_ml, m1_ml_no_cs = m1_ml_no_cs, m1_no_cs = m1_no_cs,
       pos = pos,
       emm1 = emm_lmer(m1, d3), emm1_ds = emm_lmer(m1_ds, d3), emm3 = emm_lmer(m3, d3),
       emm2 = emm_lmer(m2, d4), emm2_ds = emm_lmer(m2_ds, d4),
       emm_beta = emmeans(m_beta, ~ system | dataset, data = d3),
       emm_ordbeta = emmeans(m_ordbeta, ~ system | dataset, data = d3),
       m1_coef = coef_lmer(m1),
       sim_beta = simulateResiduals(m_beta, n = 1000, seed = 1))
}

# The key holds the model data themselves, so any change upstream (01_data.R filters, the squeeze, the page order)
# forces a refit even when the row counts stay the same.
fits_rds <- file.path(r_out_dir, "03_models_fitted.rds")
fit_key  <- list(data = list(d3 = d3, d4 = d4, d3_pos = d3_pos),
                 code = paste(c(deparse(body(utils::removeSource(fit_all))), deparse(squeeze)), collapse = "\n"))

use_cache <- !isTRUE(getOption("foa2bin.refit")) && file.exists(fits_rds)
if (use_cache) {
  fits <- readRDS(fits_rds)
  use_cache <- identical(fits$key, fit_key)
}
if (!use_cache) {
  t0 <- Sys.time()
  fits <- fit_all(d3, d4, d3_pos)
  fits$key <- fit_key
  fits$fit_seconds <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
  fits$versions <- sapply(c("lme4", "lmerTest", "glmmTMB", "emmeans", "pbkrtest", "DHARMa"),
                          function(p) as.character(packageVersion(p)))
  saveRDS(fits, fits_rds)
  message(sprintf("03_models: fitted in %.0f s, saved %s", fits$fit_seconds, basename(fits_rds)))
} else {
  message(sprintf("03_models: using cached fits (%s)", basename(fits_rds)))
}

m1 <- fits$m1; m1_ds <- fits$m1_ds; m3 <- fits$m3; m2 <- fits$m2; m2_ds <- fits$m2_ds
m_beta <- fits$m_beta; m_ordbeta <- fits$m_ordbeta
sim_beta <- fits$sim_beta

# ---- helpers ----------------------------------------------------------------------------------------------------
fmt_p <- function(p) ifelse(p < 0.001, formatC(p, format = "e", digits = 1), sprintf("%.3f", p))
fmt1  <- function(x) sprintf("%.1f", x)
# rank-biserial r: 2 decimals, more when that would round a value short of +-1 to +-1.00 (which means that every
# listener rated in one direction)
rb_digits <- function(r) {
  d <- 2
  while (!is.na(r) && abs(r) < 1 - 1e-12 && round(abs(r), d) >= 1 && d < 6) d <- d + 1
  d
}
fmt_rb <- function(r) vapply(r, function(x) formatC(x, format = "f", digits = rb_digits(x)), "")

df_method_of <- function(s) {
  m <- grep("Degrees-of-freedom method", attr(s, "mesg"), value = TRUE)
  if (length(m)) sub(".*method: ", "", m) else "asymptotic (z)"
}

# emmeans summaries name their columns after the scale and df type; bring them to one set of names
tidy_summ <- function(s) {
  dfm <- df_method_of(s)
  s <- as.data.frame(s)
  est <- intersect(c("estimate", "emmean", "response", "odds.ratio", "ratio", "trend"), names(s))[1]
  if (is.na(est)) est <- grep("\\.trend$", names(s), value = TRUE)[1]
  names(s)[names(s) == est] <- "estimate"
  ren <- c(SE = "se", lower.CL = "ci95_lo", upper.CL = "ci95_hi", asymp.LCL = "ci95_lo", asymp.UCL = "ci95_hi",
           t.ratio = "statistic", z.ratio = "statistic", p.value = "p")
  hit <- names(s) %in% names(ren)
  names(s)[hit] <- ren[names(s)[hit]]
  s$null <- NULL
  s$df_method <- dfm
  as_tibble(s)
}

# proposed minus each baseline, the direction of the Python mean_diff
vs_proposed <- function(baselines, levs) {
  setNames(lapply(baselines, function(b) as.numeric(levs == "proposed_crm_v2") - as.numeric(levs == b)),
           paste("proposed_crm_v2 vs", baselines))
}

contrast_table <- function(emm, baselines, model_name, ...) {
  levs <- levels(emm)$system
  s <- summary(contrast(emm, vs_proposed(baselines, levs)), infer = TRUE, adjust = "none", ...)
  tidy_summ(s) %>%
    mutate(model = model_name, dataset = as.character(dataset), comparison = as.character(contrast),
           p_holm = p.adjust(p, "holm")) %>%
    select(model, dataset, comparison, estimate, se, df, ci95_lo, ci95_hi, statistic, p, p_holm, df_method)
}

# listener-level direction of each comparison (from the per-listener means used by the Wilcoxon tests)
listener_counts <- function(baselines) {
  lmeans %>%
    filter(condition %in% c("proposed_crm_v2", baselines)) %>%
    select(listener, dataset, condition, score) %>%
    pivot_wider(names_from = condition, values_from = score) %>%
    pivot_longer(all_of(baselines), names_to = "baseline", values_to = "base") %>%
    mutate(d = proposed_crm_v2 - base) %>%
    group_by(dataset = as.character(dataset), comparison = paste("proposed_crm_v2 vs", baseline)) %>%
    summarise(n_listeners = n(), n_proposed_higher = sum(d > 1e-9), n_baseline_higher = sum(d < -1e-9),
              n_tie = sum(abs(d) <= 1e-9), .groups = "drop")
}

add_labels <- function(tab) {
  tab %>% mutate(dataset_label = label_ds(dataset),
                 comparison_label = paste(label_cond("proposed_crm_v2"), "-",
                                          label_cond(sub("^proposed_crm_v2 vs ", "", comparison))))
}

decision <- function(p) p < 0.05

# variances at zero and correlations at +-1 are the usual reasons for a singular fit
boundary_terms <- function(m) {
  vc <- as.data.frame(VarCorr(m))
  sds  <- vc %>% filter(is.na(var2), grp != "Residual", sdcor < 1e-3)
  cors <- vc %>% filter(!is.na(var2), abs(sdcor) > 0.99)
  c(sprintf("SD of %s by %s = %.2g", sds$var1, sds$grp, sds$sdcor),
    sprintf("correlation of %s and %s by %s = %.3f", cors$var1, cors$var2, cors$grp, cors$sdcor))
}
# singularity is reported separately, so only the other optimizer messages count here
conv_msgs <- function(m) {
  msg <- grep("singular", unlist(m@optinfo$conv$lme4$messages), value = TRUE, invert = TRUE)
  if (length(msg)) paste(msg, collapse = "; ") else "none"
}
fit_state <- function(m) sprintf("convergence messages: %s; singular: %s", conv_msgs(m), if (isSingular(m)) "YES" else "no")

# ---- listener-mean tests, as in the Python pipeline -------------------------------------------------------------
# wilcox_scipy() and rank_biserial() are in 01_data.R: the Python test in R, with exact ties.

# proposed minus each comparison per listener, tested within each dataset; Holm over all rows of the table
paired_tests <- function(others, listeners = levels(lmeans$listener)) {
  lmeans %>%
    filter(listener %in% listeners, condition %in% c("proposed_crm_v2", others)) %>%
    select(listener, dataset, condition, score) %>%
    pivot_wider(names_from = condition, values_from = score) %>%
    pivot_longer(all_of(others), names_to = "other", values_to = "o") %>%
    mutate(d = proposed_crm_v2 - o) %>%
    group_by(dataset = as.character(dataset), comparison = paste("proposed_crm_v2 vs", other)) %>%
    summarise(n = n(), median_diff = median(d), mean_diff = mean(d), n_proposed_higher = sum(d > 0),
              n_other_higher = sum(d < 0), n_tie = sum(d == 0), rank_biserial = rank_biserial(d),
              W = wilcox_scipy(d)[["W"]], p = wilcox_scipy(d)[["p"]], .groups = "drop") %>%
    mutate(p_holm = p.adjust(p, "holm")) %>%
    arrange(factor(dataset, ds_levels), comparison)
}

# ---- 1. M1 fixed effects and the Python comparison ---------------------------------------------------------------
py_mm    <- read_csv(file.path(res_dir, "mixed_model.csv"), show_col_types = FALSE)
py_fixed <- py_mm %>% filter(!startsWith(term, "variance:"))
py_var   <- py_mm %>% filter(startsWith(term, "variance:")) %>%
  transmute(component = sub("^variance: ", "", term), python_variance = estimate)

py_term <- function(term) {
  term <- sub("^\\(Intercept\\)$", "Intercept", term)
  term <- gsub("system([^:]+)", "system[\\1]", term)
  gsub("dataset([^:]+)", "dataset[\\1]", term)
}

ref_sys <- levels(d3$system)[1]
ref_ds  <- levels(d3$dataset)[1]
term_label <- function(term) {
  sys <- sub("^system([^:]+).*", "\\1", term)
  ds  <- sub(".*dataset([^:]+)$", "\\1", term)
  lc  <- function(x) as.character(label_cond(x))
  ld  <- function(x) as.character(label_ds(x))
  case_when(
    term == "(Intercept)"  ~ sprintf("%s on %s", lc(ref_sys), ld(ref_ds)),
    !grepl(":", term) & startsWith(term, "system")  ~ sprintf("%s minus %s, on %s", lc(sys), lc(ref_sys), ld(ref_ds)),
    !grepl(":", term) & startsWith(term, "dataset") ~ sprintf("%s minus %s, for %s", ld(ds), ld(ref_ds), lc(ref_sys)),
    TRUE ~ sprintf("Interaction: (%s minus %s) on %s, relative to %s", lc(sys), lc(ref_sys), ld(ds), ld(ref_ds))
  )
}

m1_coef <- fits$m1_coef
tab_m1_fixed <- as.data.frame(m1_coef$tab) %>%
  tibble::rownames_to_column("term") %>%
  as_tibble() %>%
  transmute(term, label = term_label(term), estimate = Estimate, se = `Std. Error`, df, t = `t value`,
            p = `Pr(>|t|)`, ci95_lo = estimate - qt(0.975, df) * se, ci95_hi = estimate + qt(0.975, df) * se,
            df_method = m1_coef$ddf, term_python = py_term(term)) %>%
  left_join(py_fixed %>% select(term_python = term, python_estimate = estimate, python_se = se, python_p = p),
            by = "term_python") %>%
  mutate(diff_estimate = estimate - python_estimate, diff_se = se - python_se)

# ---- 2. M1 estimated means and contrasts ----------------------------------------------------------------------
cell_means <- function(d) d %>% group_by(dataset = as.character(dataset), system = as.character(system)) %>%
  summarise(raw_mean = mean(score), .groups = "drop")

emm_table <- function(emm, model_name, d) {
  tidy_summ(summary(emm)) %>%
    transmute(model = model_name, dataset = as.character(dataset), system = as.character(system),
              estimate, se, df, ci95_lo = ci95_lo, ci95_hi = ci95_hi, df_method) %>%
    left_join(cell_means(d), by = c("dataset", "system"))
}

# Beta means at random effects = 0 are a "typical listener and clip" (closer to a median than to the mean)
emm_beta_resp <- tidy_summ(summary(fits$emm_beta, type = "response")) %>%
  transmute(model = "Beta GLMM", dataset = as.character(dataset), system = as.character(system),
            estimate = unsqueeze(estimate), se = se * 100 * n_beta / (n_beta - 1), df,
            ci95_lo = unsqueeze(ci95_lo), ci95_hi = unsqueeze(ci95_hi),
            df_method = "asymptotic (z), back-transformed from logit") %>%
  left_join(cell_means(d3), by = c("dataset", "system"))

tab_emm <- bind_rows(emm_table(fits$emm1, "M1", d3), emm_table(fits$emm2, "M2", d4), emm_beta_resp) %>%
  mutate(dataset_label = label_ds(dataset), system_label = label_cond(system))

baselines <- c("zhu2022", "a2b_btpab")
tab_contrasts <- contrast_table(fits$emm1, baselines, "M1") %>%
  left_join(listener_counts(baselines), by = c("dataset", "comparison")) %>%
  left_join(conf %>% select(dataset, comparison, wilcoxon_mean_diff = mean_diff, wilcoxon_p_holm = p_holm),
            by = c("dataset", "comparison")) %>%
  add_labels()
# In a balanced design the EMMs are the raw cell means, so the M1 estimates equal the Wilcoxon mean differences.
# A page dropped by screening rule 5 would break that, and the prose only says so while it holds.
m1_equals_raw <- max(abs(tab_contrasts$estimate - tab_contrasts$wilcoxon_mean_diff)) < 1e-6

# ---- 3. sensitivity of the M1 contrasts to the random part ---------------------------------------------------------
sens_models <- c(M1 = "M1 (analysis plan): one clip x system variance",
                 M1_ds = "M1_ds: clip x system variance per dataset",
                 M3 = "M3: M1_ds + page + listener x system x dataset")
tab_contrasts_sens <- bind_rows(contrast_table(fits$emm1, baselines, "M1"),
                                contrast_table(fits$emm1_ds, baselines, "M1_ds"),
                                contrast_table(fits$emm3, baselines, "M3")) %>%
  left_join(tab_contrasts %>% select(dataset, comparison, m1_estimate = estimate, m1_se = se, m1_p_holm = p_holm),
            by = c("dataset", "comparison")) %>%
  mutate(model_label = unname(sens_models[model]),
         same_sign_as_m1 = sign(estimate) == sign(m1_estimate),
         same_decision_as_m1 = decision(p_holm) == decision(m1_p_holm)) %>%
  add_labels()
sens <- function(model, ds, other, col) {
  tab_contrasts_sens[[col]][tab_contrasts_sens$model == model & tab_contrasts_sens$dataset == ds &
                              tab_contrasts_sens$comparison == paste("proposed_crm_v2 vs", other)]
}

# ---- 4. proposed vs the FOA cardioid decode (exploratory) --------------------------------------------------------
# The same analysis as the confirmatory comparisons: Wilcoxon on listener means, Holm over the two datasets.
# The mixed models are the check over clips; M2_ds lets each dataset have its own clip x system variance, as M1_ds.
tab_cardioid_wilcoxon <- paired_tests("anchor_foa_cardioid") %>% add_labels()
tab_contrasts_cardioid <- bind_rows(contrast_table(fits$emm2, "anchor_foa_cardioid", "M2"),
                                    contrast_table(fits$emm2_ds, "anchor_foa_cardioid", "M2_ds")) %>%
  mutate(model_label = c(M2 = "M2: one clip x system variance", M2_ds = "M2_ds: clip x system variance per dataset")[model]) %>%
  left_join(listener_counts("anchor_foa_cardioid"), by = c("dataset", "comparison")) %>%
  add_labels()

# ---- 5. the Wilcoxon port against Python, and the player update ------------------------------------------------
wilcoxon_check <- paired_tests(baselines) %>%
  inner_join(conf %>% select(dataset, comparison, py_W = W, py_p = p, py_p_holm = p_holm), by = c("dataset", "comparison"))
wilcoxon_ok <- nrow(wilcoxon_check) == nrow(conf) && all(abs(wilcoxon_check$W - wilcoxon_check$py_W) < 1e-9) &&
  all(abs(wilcoxon_check$p - wilcoxon_check$py_p) <= 1e-6 * wilcoxon_check$py_p)

# The web player was fixed on 2026-11-16 (repository avarig-listening-test, commit a60d662, live on GitHub Pages at
# 11:49:10 UTC; design fact, not data). The test page loads the player once, when it opens, so what counts is when a
# session started. The player column of data/sessions.csv (tools/anonymise_sheet_export.py) takes the latest
# possible start, the completion time minus the time on the rating pages: "fixed" if that is at least 10 min after
# the update (GitHub Pages lets browsers cache the page for 10 min), "original" otherwise, empty without a completion
# time. The time on the other pages is not recorded, so a session started earlier than that bound: a "fixed" session
# may still have run the original player, and an "original" one whose bound lies less than 10 min after the update
# may have run the fixed one. The check reruns the confirmatory tests on the original-player sessions; it has nothing
# to do while no kept session ran the fixed player.
player_update_utc <- as.POSIXct("2026-11-16 11:49:10", tz = "UTC")
player_cache_min  <- 10
# The rule that wrote the player column lives in tools/anonymise_sheet_export.py (PLAYER_FIXED_UTC, PLAYER_CACHE_MIN);
# stop if the two copies of the constants have drifted apart, so the text cannot describe another rule.
local({
  py <- readLines(file.path(proj_dir, "tools", "anonymise_sheet_export.py"), warn = FALSE)
  num <- function(pattern) as.numeric(strsplit(sub(pattern, "\\1", grep(pattern, py, value = TRUE)[1]), ",\\s*")[[1]])
  upd <- num("^PLAYER_FIXED_UTC = datetime\\(([0-9, ]+), tzinfo.*$")
  cache <- num("^PLAYER_CACHE_MIN = ([0-9]+).*$")
  py_update <- if (length(upd) == 6) ISOdatetime(upd[1], upd[2], upd[3], upd[4], upd[5], upd[6], tz = "UTC") else NA
  if (is.na(py_update) || py_update != player_update_utc || !identical(cache, player_cache_min))
    stop("player_update_utc / player_cache_min in 03_models.R differ from PLAYER_FIXED_UTC / PLAYER_CACHE_MIN in ",
         "tools/anonymise_sheet_export.py (or these could not be read): make them agree", call. = FALSE)
})
orig_player <- quest$listener[quest$player %in% "original"]
player_info <- list(n_original = length(orig_player), n_fixed = sum(quest$player %in% "fixed"),
                    n_unknown = sum(!quest$player %in% c("original", "fixed")), update = player_update_utc,
                    cache_min = player_cache_min)
tab_player <- if (player_info$n_fixed > 0 && player_info$n_original >= 2) {
  paired_tests(baselines, orig_player) %>%
    left_join(conf %>% select(dataset, comparison, all_mean_diff = mean_diff, all_p_holm = p_holm),
              by = c("dataset", "comparison")) %>%
    mutate(same_decision = decision(p_holm) == decision(all_p_holm)) %>%
    add_labels()
} else NULL

# ---- 6. beta GLMM: response-scale differences and odds ratios; ordered beta ---------------------------------------
con_beta <- vs_proposed(baselines, levels(fits$emm_beta)$system)
beta_resp <- tidy_summ(summary(contrast(regrid(fits$emm_beta), con_beta), infer = TRUE, adjust = "none")) %>%
  mutate(scale = "score points (response scale, typical listener and clip)",
         across(c(estimate, se, ci95_lo, ci95_hi), ~ .x * 100 * n_beta / (n_beta - 1)))
beta_or <- tidy_summ(summary(contrast(fits$emm_beta, con_beta), type = "response", infer = TRUE, adjust = "none")) %>%
  mutate(scale = "odds ratio")

tab_contrasts_beta <- bind_rows(beta_resp, beta_or) %>%
  mutate(model = "Beta GLMM", dataset = as.character(dataset), comparison = as.character(contrast)) %>%
  group_by(scale) %>% mutate(p_holm = p.adjust(p, "holm")) %>% ungroup() %>%
  select(model, scale, dataset, comparison, estimate, se, df, ci95_lo, ci95_hi, statistic, p, p_holm, df_method) %>%
  left_join(tab_contrasts %>% select(dataset, comparison, m1_estimate = estimate, m1_p_holm = p_holm),
            by = c("dataset", "comparison")) %>%
  mutate(beta_sign = sign(if_else(scale == "odds ratio", estimate - 1, estimate)),
         same_sign_as_m1 = beta_sign == sign(m1_estimate),
         same_decision_as_m1 = decision(p_holm) == decision(m1_p_holm)) %>%
  select(-beta_sign) %>%
  add_labels()

# Ordered beta: a beta part for 0 < y < 1 plus point masses at 0 and 1 from cut-points on the same logit scale, so
# ratings of 100 need no squeeze. Contrasts stay on the logit scale (difference in log odds).
tab_contrasts_ordbeta <- contrast_table(fits$emm_ordbeta, baselines, "Ordered beta GLMM") %>%
  left_join(tab_contrasts %>% select(dataset, comparison, m1_estimate = estimate, m1_p_holm = p_holm),
            by = c("dataset", "comparison")) %>%
  mutate(scale = "log odds", same_sign_as_m1 = sign(estimate) == sign(m1_estimate),
         same_decision_as_m1 = decision(p_holm) == decision(m1_p_holm)) %>%
  add_labels()

# ---- 7. variance components, ICCs, tests of the random part ------------------------------------------------------
vc_names <- c(listener = "listener", "listener:system" = "listener_x_system", clip = "clip",
              "clip:system" = "clip_x_system", Residual = "residual")
vc_labels <- c(listener = "Listener (overall level)", listener_x_system = "Listener x system",
               clip = "Clip (overall level)", clip_x_system = "Clip x system", residual = "Residual (page-level)")
tab_varcomp <- as.data.frame(VarCorr(m1)) %>%
  as_tibble() %>%
  transmute(model = "M1", component = unname(vc_names[grp]), variance = vcov, sd = sdcor) %>%
  mutate(component = factor(component, levels = vc_names), label = unname(vc_labels[as.character(component)]),
         share_of_total = variance / sum(variance)) %>%
  arrange(component) %>%
  mutate(component = as.character(component)) %>%
  left_join(py_var, by = "component") %>%
  mutate(diff_vs_python = variance - python_variance)

# SDs of the sensitivity models; lme4 names the second term of a repeated grouping factor "clip.system.1"
vc_sd <- function(m, model) {
  as.data.frame(VarCorr(m)) %>% as_tibble() %>% filter(is.na(var2)) %>%
    transmute(model, component = paste0(gsub("\\.", ":", sub("\\.[0-9]+$", "", grp)),
                                        ifelse(var1 %in% c("zhu", "marco"), paste0(" (", var1, ")"), "")),
              sd = sdcor)
}
tab_varcomp_sens <- bind_rows(vc_sd(m1, "M1"), vc_sd(m1_ds, "M1_ds"), vc_sd(m3, "M3"))
sd_of <- function(model, component) tab_varcomp_sens$sd[tab_varcomp_sens$model == model & tab_varcomp_sens$component == component]

v <- setNames(tab_varcomp$variance, tab_varcomp$component)
v_total <- sum(v)
icc_adj <- performance::icc(m1)$ICC_adjusted
tab_icc <- tibble(
  icc = c("listener", "listener + listener x system", "clip", "clip + clip x system", "all random effects"),
  meaning = c("Two ratings by the same listener (different system and clip)",
              "Two ratings by the same listener of the same system (different clips)",
              "Two ratings of the same clip (different system and listener)",
              "Two ratings of the same clip and system (different listeners)",
              "Adjusted ICC (performance::icc): random-effect variance over random + residual"),
  value = c(v[["listener"]], v[["listener"]] + v[["listener_x_system"]], v[["clip"]],
            v[["clip"]] + v[["clip_x_system"]], NA) / v_total
)
tab_icc$value[5] <- icc_adj

# A variance whose null value is 0 lies on the boundary, so the naive chi-square(1) p is halved (50:50 mixture of
# chi-square(0) and chi-square(1), Self & Liang 1987; RLRsim is not installed). M1 vs M1_ds tests equal variances,
# an interior null, so its p is the ordinary one.
lrt_row <- function(a, test, method, boundary_df1) {
  a <- as.data.frame(a)
  chisq <- a$Chisq[2]; ddf <- a$Df[2]; p <- a$`Pr(>Chisq)`[2]
  tibble(test = test, method = method, chisq = chisq, df = ddf, p_naive = p,
         p_boundary = if (boundary_df1) 0.5 * p else NA_real_,
         p_used = if (boundary_df1) 0.5 * p else p, aic_reduced = a$AIC[1], aic_full = a$AIC[2])
}
tab_lrt <- bind_rows(
  lrt_row(anova(fits$m1_ml_no_cs, fits$m1_ml), "drop (1 | clip:system) from M1", "LRT on ML refits (anova)", TRUE),
  lrt_row(anova(fits$m1_no_cs, m1, refit = FALSE), "drop (1 | clip:system) from M1",
          "LRT on REML fits (same fixed effects), cross-check", TRUE),
  lrt_row(anova(m1, m1_ds, refit = FALSE), "one clip x system variance (M1) vs one per dataset (M1_ds)",
          "LRT on REML fits (same fixed effects)", FALSE),
  lrt_row(anova(m1, fits$m1_pg, refit = FALSE), "add (1 | listener:clip), the page, to M1",
          "LRT on REML fits (same fixed effects)", TRUE),
  lrt_row(anova(fits$m1_pg, fits$m1_pg_lsd, refit = FALSE), "then add (1 | listener:system:dataset)",
          "LRT on REML fits (same fixed effects)", TRUE)
)
lrt_of <- function(pattern) tab_lrt %>% filter(grepl(pattern, test, fixed = TRUE)) %>% slice(1)

# ---- 8. per-clip differences --------------------------------------------------------------------------------------
# Raw: mean over listeners of the page difference, with a t CI and Holm over the clips of a dataset (per comparison).
# M1-based: fixed + clip x system BLUPs, shrunk toward the dataset contrast (the clip intercept cancels).
t_summary <- function(d) {
  if (length(d) < 2 || sd(d) == 0) return(tibble(t_lo = NA_real_, t_hi = NA_real_, p_t = NA_real_))
  tt <- t.test(d)
  tibble(t_lo = tt$conf.int[1], t_hi = tt$conf.int[2], p_t = tt$p.value)
}
clip_others <- c(baselines, "anchor_foa_cardioid")
clip_diffs <- d4 %>%
  select(listener, dataset, clip, system, score) %>%
  pivot_wider(names_from = system, values_from = score) %>%
  pivot_longer(all_of(clip_others), names_to = "baseline", values_to = "base") %>%
  mutate(d = proposed_crm_v2 - base)

clip_grid <- d3 %>% distinct(dataset, clip, system)
clip_grid$model_pred <- predict(m1, newdata = clip_grid, re.form = ~ (1 | clip) + (1 | clip:system))
m1_clip_diff <- clip_grid %>% select(clip, system, model_pred) %>%
  pivot_wider(names_from = system, values_from = model_pred) %>%
  pivot_longer(all_of(baselines), names_to = "baseline", values_to = "base_pred") %>%
  transmute(clip = as.character(clip), baseline, model_diff = proposed_crm_v2 - base_pred)

tab_clip_contrasts <- clip_diffs %>%
  group_by(dataset, clip, baseline) %>%
  summarise(raw_mean_diff = mean(d), t_summary(d), n_listeners = n(), n_proposed_higher = sum(d > 0),
            n_baseline_higher = sum(d < 0), .groups = "drop") %>%
  group_by(dataset, baseline) %>% mutate(p_t_holm = p.adjust(p_t, "holm")) %>% ungroup() %>%
  mutate(clip = as.character(clip)) %>%
  left_join(m1_clip_diff, by = c("clip", "baseline")) %>%   # NA for the cardioid decode (not in M1)
  transmute(dataset = as.character(dataset), clip, comparison = paste("proposed_crm_v2 vs", baseline),
            raw_mean_diff, t_lo, t_hi, p_t, p_t_holm, model_diff, n_listeners, n_proposed_higher, n_baseline_higher,
            direction = case_when(p_t_holm < 0.05 & raw_mean_diff > 0 ~ "proposed higher",
                                  p_t_holm < 0.05 & raw_mean_diff < 0 ~ "proposed lower",
                                  TRUE ~ "no clear difference")) %>%
  arrange(comparison, factor(dataset, ds_levels), clip) %>%
  add_labels()

# Does the difference change between clips? Friedman test of the page-level differences (blocks = listeners), only
# listeners with every clip of the dataset.
tab_clip_heterogeneity <- clip_diffs %>%
  group_by(dataset = as.character(dataset), comparison = paste("proposed_crm_v2 vs", baseline)) %>%
  group_modify(function(x, key) {
    x <- x %>% group_by(listener) %>% filter(n_distinct(clip) == n_distinct(x$clip)) %>% ungroup() %>% droplevels()
    ft <- friedman.test(d ~ clip | listener, data = x)
    tibble(n_listeners = n_distinct(x$listener), n_clips = n_distinct(x$clip), chisq = unname(ft$statistic),
           df = unname(ft$parameter), p = ft$p.value)
  }) %>% ungroup() %>%
  arrange(comparison, factor(dataset, ds_levels)) %>%
  add_labels()

# ---- 9. ceiling effects; A2B against the hidden reference on Zhu ---------------------------------------------------
tab_ceiling <- scores %>%
  group_by(dataset, condition) %>%
  summarise(n = n(), mean = mean(score), share_100 = mean(score == 100), share_ge_90 = mean(score >= 90),
            share_0 = mean(score == 0), .groups = "drop") %>%
  mutate(dataset_label = label_ds(dataset), condition_label = label_cond(condition))
ceil <- function(ds, cond, col) tab_ceiling %>% filter(dataset == ds, condition == cond) %>% pull({{ col }})

# "At or above the reference" mostly counts pages where both are at 100, so the shares are split, and the
# listener-level test says whether A2B is below the reference on average.
a2b_ref_pages <- scores %>%
  filter(dataset == "zhu", condition %in% c("reference", "a2b_btpab")) %>%
  select(listener, page_id, condition, score) %>%
  pivot_wider(names_from = condition, values_from = score)
a2b_ref_listener <- lmeans %>%
  filter(dataset == "zhu", condition %in% c("reference", "a2b_btpab")) %>%
  select(listener, condition, score) %>%
  pivot_wider(names_from = condition, values_from = score) %>%
  mutate(d = a2b_btpab - reference)
a2b_vs_ref_zhu <- tibble(
  n_pages = nrow(a2b_ref_pages),
  ge = mean(a2b_ref_pages$a2b_btpab >= a2b_ref_pages$reference),
  both_100 = mean(a2b_ref_pages$a2b_btpab == 100 & a2b_ref_pages$reference == 100),
  eq = mean(a2b_ref_pages$a2b_btpab == a2b_ref_pages$reference),
  gt = mean(a2b_ref_pages$a2b_btpab > a2b_ref_pages$reference),
  n_listeners = nrow(a2b_ref_listener),
  listener_median_diff = median(a2b_ref_listener$d), listener_mean_diff = mean(a2b_ref_listener$d),
  n_listeners_a2b_ge_ref = sum(a2b_ref_listener$d >= 0),
  wilcoxon_p = wilcox_scipy(a2b_ref_listener$d)[["p"]])

# ---- 10. page position --------------------------------------------------------------------------------------------
tab_position <- if (!is.null(fits$pos)) {
  pz <- function(m, term) { b <- fixef(m)[[term]]; s <- coef(summary(m))[term, "Std. Error"]; c(b, b - 1.96 * s, b + 1.96 * s) }
  a01 <- as.data.frame(anova(fits$pos$p0, fits$pos$p1)); a12 <- as.data.frame(anova(fits$pos$p1, fits$pos$p2))
  sl <- pz(fits$pos$p1, "position_c")
  tr <- tidy_summ(summary(fits$pos$trends, infer = TRUE))
  bind_rows(
    tibble(term = "position, common slope (points per page)", estimate = sl[1], ci95_lo = sl[2], ci95_hi = sl[3],
           chisq = a01$Chisq[2], df = a01$Df[2], p = a01$`Pr(>Chisq)`[2]),
    tibble(term = "system x position (do the system differences drift?)", estimate = NA, ci95_lo = NA, ci95_hi = NA,
           chisq = a12$Chisq[2], df = a12$Df[2], p = a12$`Pr(>Chisq)`[2]),
    tr %>% transmute(term = paste("slope for", label_cond(system), "(points per page)"), estimate, ci95_lo, ci95_hi,
                     chisq = NA_real_, df = NA_real_, p)
  ) %>% mutate(method = "ML fits, LRT; slopes with Wald 95% CI")
} else NULL
pos_row <- function(pattern) tab_position %>% filter(grepl(pattern, term, fixed = TRUE)) %>% slice(1)

# ---- diagnostics: M1 residual plots -------------------------------------------------------------------------------
accent <- "#2B6CB0"
theme_diag <- theme_bw(base_size = 10) +
  theme(panel.grid.minor = element_blank(), panel.grid.major = element_line(colour = "grey92"),
        plot.title = element_text(face = "bold", size = 10))

m1_diag <- d3 %>% mutate(fitted = fitted(m1), resid = resid(m1),
                         system_label = label_cond(system), dataset_label = label_ds(dataset))
p_rf <- ggplot(m1_diag, aes(fitted, resid)) +
  geom_hline(yintercept = 0, colour = "grey50") +
  geom_abline(intercept = c(0, 100), slope = -1, colour = accent, linetype = "dashed") +
  geom_point(alpha = 0.25, size = 0.8, colour = "grey25") +
  labs(title = "Residuals vs fitted", x = "Fitted score (incl. random effects)", y = "Residual",
       subtitle = "Dashed: limits imposed by the 0-100 scale (score = 0 and score = 100)") +
  theme_diag
p_qq <- ggplot(m1_diag, aes(sample = resid)) +
  stat_qq_line(colour = accent) +
  stat_qq(alpha = 0.3, size = 0.8, colour = "grey25") +
  labs(title = "Normal Q-Q plot of residuals", x = "Theoretical quantile", y = "Residual") +
  theme_diag
p_cell <- ggplot(m1_diag, aes(system_label, resid)) +
  geom_hline(yintercept = 0, colour = "grey50") +
  geom_boxplot(fill = "grey90", colour = "grey30", outlier.size = 0.6, outlier.alpha = 0.5, width = 0.6) +
  facet_wrap(~ dataset_label) +
  labs(title = "Residuals by system and dataset", x = NULL, y = "Residual") +
  theme_diag + theme(axis.text.x = element_text(angle = 20, hjust = 1))
re_df <- as.data.frame(ranef(m1)) %>% mutate(grpvar = factor(grpvar, levels = names(vc_names)))
p_re <- ggplot(re_df, aes(sample = condval)) +
  stat_qq_line(colour = accent) +
  stat_qq(size = 1, colour = "grey25") +
  facet_wrap(~ grpvar, scales = "free_y", nrow = 1) +
  labs(title = "Normal Q-Q plots of the random effects (BLUPs)", x = "Theoretical quantile", y = "BLUP") +
  theme_diag
p_m1 <- (p_rf | p_qq) / p_cell / p_re +
  plot_annotation(title = sprintf("M1 diagnostics: linear mixed model, three systems, %d listeners, %d ratings",
                                  n_listeners, nrow(d3)),
                  theme = theme(plot.title = element_text(face = "bold")))
ggsave(file.path(plot_dir, "90_diag_M1_LMM_residuals.png"), p_m1, width = 11, height = 11, dpi = 150)

# ---- diagnostics: beta GLMM (DHARMa) ------------------------------------------------------------------------------
dh_unif <- testUniformity(sim_beta, plot = FALSE)
dh_disp <- testDispersion(sim_beta, plot = FALSE)
ceiling_y <- squeeze(99.5)   # between the squeezed 99 and 100 (scores are integers)
dh_ceil <- testGeneric(sim_beta, summary = function(y) mean(y > ceiling_y), alternative = "two.sided", plot = FALSE)
sim_ceil_share <- mean(apply(sim_beta$simulatedResponse, 2, function(y) mean(y > ceiling_y)))
obs_ceil_share <- mean(d3$y01 > ceiling_y)

dh_out  <- testOutliers(sim_beta, type = "binomial", plot = FALSE)
out_scores <- table(d3$score[sim_beta$scaledResiduals %in% c(0, 1)])   # which ratings fall outside all simulations

# Per-cell uniformity. DHARMa::testCategorical() draws even with plot = FALSE, so the KS tests are run here.
# The predictions DHARMa uses for glmmTMB are fixed-effect only, i.e. one value per system x dataset cell,
# so these cells are also the "residuals vs predicted" check.
tab_beta_cells <- tibble(dataset = as.character(d3$dataset), system = as.character(d3$system),
                         res = sim_beta$scaledResiduals, score = d3$score) %>%
  group_by(dataset, system) %>%
  summarise(ks_p = suppressWarnings(ks.test(res, "punif")$p.value), share_100 = mean(score == 100),
            .groups = "drop") %>%
  mutate(ks_p_holm = p.adjust(ks_p, "holm"))

# DHARMa's own box plot drops overlapping axis labels, so the per-cell panel is a plain boxplot
cell_lab  <- interaction(label_cond(d3$system), label_ds(d3$dataset), sep = "\n", drop = TRUE)
bad_cells <- with(tab_beta_cells %>% filter(ks_p_holm < 0.05),
                  as.character(interaction(label_cond(system), label_ds(dataset), sep = "\n")))
png(file.path(plot_dir, "90_diag_beta_GLMM_DHARMa.png"), width = 2400, height = 950, res = 150)
par(mfrow = c(1, 2), mar = c(6, 4.5, 4.5, 1))
plotQQunif(sim_beta, main = "Beta GLMM: Q-Q plot of scaled residuals")
boxplot(sim_beta$scaledResiduals ~ cell_lab, xaxt = "n", xlab = "", ylab = "Scaled residual (uniform if the model fits)",
        col = ifelse(levels(cell_lab) %in% bad_cells, "#E8A0A0", "grey90"), border = "grey25",
        main = "Scaled residuals by system and dataset")
mtext("Red: uniformity rejected within the cell (KS, Holm over cells, p < 0.05)", side = 3, line = 0.4, cex = 0.8)
abline(h = c(0.25, 0.5, 0.75), lty = 2, col = "grey55")
axis(1, at = seq_along(levels(cell_lab)), labels = FALSE)
# system under each box, dataset once under its group (cells are ordered system within dataset)
n_sys <- nlevels(d3$system)
mtext(rep(as.character(label_cond(levels(d3$system))), nlevels(d3$dataset)), side = 1, line = 1,
      at = seq_along(levels(cell_lab)), cex = 0.75)
mtext(as.character(label_ds(levels(d3$dataset))), side = 1, line = 2.8, font = 2, cex = 0.85,
      at = (seq_len(nlevels(d3$dataset)) - 1) * n_sys + (n_sys + 1) / 2)
invisible(dev.off())

# ---- notes for the Rmd --------------------------------------------------------------------------------------------
fx_ok  <- max(abs(tab_m1_fixed$diff_estimate)) < 0.01
se_ok  <- max(abs(tab_m1_fixed$diff_se)) < 0.01
var_ok <- max(abs(tab_varcomp$diff_vs_python / tab_varcomp$python_variance)) < 0.01

contrast_text <- function(tab, unit = " points") {
  paste(sprintf("%s, %s: %s%s [%s, %s], p_holm = %s", tab$dataset, sub("proposed_crm_v2 vs ", "proposed - ", tab$comparison),
                fmt1(tab$estimate), unit, fmt1(tab$ci95_lo), fmt1(tab$ci95_hi), fmt_p(tab$p_holm)), collapse = "; ")
}
same_dec_text <- function(tab) sprintf("%d of %d the same sign and %d of %d the same Holm decision as M1",
                                       sum(tab$same_sign_as_m1), nrow(tab), sum(tab$same_decision_as_m1), nrow(tab))

resid_sd <- m1_diag %>% group_by(dataset, system) %>% summarise(sd = sd(resid), .groups = "drop")
sd_min <- resid_sd %>% slice_min(sd, n = 1)
sd_max <- resid_sd %>% slice_max(sd, n = 1)
r_std <- (m1_diag$resid - mean(m1_diag$resid)) / sd(m1_diag$resid)

beta_or_tab <- tab_contrasts_beta %>% filter(scale == "odds ratio")
beta_pts    <- tab_contrasts_beta %>% filter(scale != "odds ratio")

zhu_clips <- tab_clip_contrasts %>% filter(dataset == "zhu", comparison == "proposed_crm_v2 vs zhu2022")
clips_where <- function(dir) { x <- zhu_clips$clip[zhu_clips$direction == dir]; if (length(x)) paste(x, collapse = ", ") else "none" }
clip_values <- paste(sprintf("%s %+.1f [%.1f, %.1f] (M1 %+.1f)", zhu_clips$clip, zhu_clips$raw_mean_diff, zhu_clips$t_lo,
                             zhu_clips$t_hi, zhu_clips$model_diff), collapse = ", ")
het_zz <- tab_clip_heterogeneity %>% filter(dataset == "zhu", comparison == "proposed_crm_v2 vs zhu2022")
# M1 CI width relative to the Python bootstrap CI of the listener-mean differences
ci_ratio <- with(tab_contrasts %>% left_join(conf %>% select(dataset, comparison, mean_diff_ci95_lo, mean_diff_ci95_hi),
                                             by = c("dataset", "comparison")),
                 (ci95_hi - ci95_lo) / (mean_diff_ci95_hi - mean_diff_ci95_lo))
lrt_ml <- lrt_of("drop (1 | clip:system)"); lrt_reml <- tab_lrt[2, ]
lrt_ds <- lrt_of("vs one per dataset"); lrt_pg <- lrt_of("listener:clip"); lrt_lsd <- lrt_of("listener:system:dataset")
sens_ds <- tab_contrasts_sens %>% filter(model == "M1_ds")
sens_m3 <- tab_contrasts_sens %>% filter(model == "M3")
card_w  <- tab_cardioid_wilcoxon

model_notes <- c(
  data = sprintf(
    "M1 data: %d ratings (%d kept listeners x %d test pages x %d systems), %d clips nested in %d datasets; M2 adds the cardioid decode (%d ratings).",
    nrow(d3), n_listeners, nrow(d3) / n_listeners / nlevels(d3$system),
    nlevels(d3$system), nlevels(d3$clip), nlevels(d3$dataset), nrow(d4)),
  python = sprintf(
    "M1 vs the Python model (statsmodels): fixed effects %s (max |difference| %.2g points), standard errors %s (max %.2g), variance components %s (max relative difference %.2g). p-values differ by method: statsmodels uses Wald z, the R table uses %s t tests.",
    if (fx_ok) "agree" else "DISAGREE", max(abs(tab_m1_fixed$diff_estimate)),
    if (se_ok) "agree" else "DISAGREE", max(abs(tab_m1_fixed$diff_se)),
    if (var_ok) "agree" else "DISAGREE", max(abs(tab_varcomp$diff_vs_python / tab_varcomp$python_variance)),
    m1_coef$ddf),
  m1_fit = sprintf("M1 %s.", fit_state(m1)),
  m1_df = sprintf(
    "Degrees of freedom for M1 means and contrasts: %s (contrast df %s). Holm correction over the %d contrasts; CIs are unadjusted 95%%.",
    unique(tab_contrasts$df_method), paste(unique(round(tab_contrasts$df, 1)), collapse = ", "), nrow(tab_contrasts)),
  m1_contrasts = sprintf("M1 contrasts: %s.", contrast_text(tab_contrasts)),
  m1_vs_wilcoxon = sprintf(
    "M1 contrast estimates %s the Wilcoxon mean differences (max |difference| %.2g) and the significance decision at 0.05 (Holm) matches the confirmatory Wilcoxon test for %d of %d comparisons. M1 95%% CIs are %.1f-%.1f times as wide as the bootstrap CIs of the listener-mean differences: the model treats the clips as a sample (clip x system variance), whereas the Wilcoxon tests on listener means treat these clips as fixed.",
    if (m1_equals_raw) "equal" else "differ from", max(abs(tab_contrasts$estimate - tab_contrasts$wilcoxon_mean_diff)),
    sum(decision(tab_contrasts$p_holm) == decision(tab_contrasts$wilcoxon_p_holm)), nrow(tab_contrasts),
    min(ci_ratio), max(ci_ratio)),
  m1_ds = sprintf(
    "M1_ds (%s): clip x system SD %.1f on zhu and %.1f on marco (M1, pooled: %.1f); REML LRT against M1 chi2(%d) = %.2f, p = %s. Contrasts: %s. %s.",
    fit_state(m1_ds), sd_of("M1_ds", "clip:system (zhu)"), sd_of("M1_ds", "clip:system (marco)"),
    sqrt(v[["clip_x_system"]]), lrt_ds$df, lrt_ds$chisq, fmt_p(lrt_ds$p_used), contrast_text(sens_ds),
    same_dec_text(sens_ds)),
  m3 = sprintf(
    "M3 (%s%s): page (listener x clip) SD %.1f, REML LRT for adding it to M1 chi2(%d) = %.1f, boundary p = %s; listener x system x dataset SD %.1f, LRT on top of the page term chi2(%d) = %.1f, boundary p = %s. Contrasts: %s. %s (max |change| in SE %.2f points).",
    fit_state(m3), if (length(boundary_terms(m3))) paste0("; ", paste(boundary_terms(m3), collapse = "; ")) else "",
    sd_of("M3", "listener:clip"), lrt_pg$df, lrt_pg$chisq, fmt_p(lrt_pg$p_used),
    sd_of("M3", "listener:system:dataset"), lrt_lsd$df, lrt_lsd$chisq, fmt_p(lrt_lsd$p_used),
    contrast_text(sens_m3), same_dec_text(sens_m3), max(abs(sens_m3$se - sens_m3$m1_se))),
  cardioid = sprintf(
    "Proposed vs FOA cardioid decode (exploratory). Wilcoxon on listener means, Holm over the %d datasets: %s. Over clips: M2 (%s): %s. M2_ds (%s): %s.",
    nrow(card_w), paste(sprintf("%s: median %+.1f, mean %+.1f, %d/%d/%d listeners proposed higher/lower/tied, W = %g, p_holm = %s",
                  card_w$dataset, card_w$median_diff, card_w$mean_diff, card_w$n_proposed_higher, card_w$n_other_higher,
                  card_w$n_tie, card_w$W, fmt_p(card_w$p_holm)), collapse = "; "),
    fit_state(m2), contrast_text(tab_contrasts_cardioid %>% filter(model == "M2")),
    fit_state(m2_ds), contrast_text(tab_contrasts_cardioid %>% filter(model == "M2_ds"))),
  wilcoxon_port = sprintf(
    "The R port %s the Python confirmatory tests (W and p of all %d tests; max relative p difference %.2g).",
    if (wilcoxon_ok) "reproduces" else "DOES NOT reproduce", nrow(wilcoxon_check),
    max(abs(wilcoxon_check$p - wilcoxon_check$py_p) / wilcoxon_check$py_p)),
  player = {
    head <- sprintf(paste(
      "Web player fixed on %s UTC. By the latest possible start of each session (completion time minus the time on",
      "the rating pages; fixed player only if that is at least %d min after the update): %d kept sessions ran the",
      "original player and %d the fixed one%s"),
      format(player_update_utc, "%Y-%m-%d %H:%M"), player_cache_min, player_info$n_original, player_info$n_fixed,
      if (player_info$n_unknown) sprintf(", %d without a completion time", player_info$n_unknown) else "")
    if (is.null(tab_player)) paste0(head, "; nothing to compare.") else
      sprintf("%s. Confirmatory tests on the %d original-player sessions: %d of %d decisions as with all listeners (%s).",
              head, player_info$n_original, sum(tab_player$same_decision), nrow(tab_player),
              paste(sprintf("%s %s: mean %+.1f, p_holm %s", tab_player$dataset,
                            sub("proposed_crm_v2 vs ", "vs ", tab_player$comparison), tab_player$mean_diff,
                            fmt_p(tab_player$p_holm)), collapse = "; "))
  },
  position = if (is.null(tab_position)) {
    "Page position: not checked (the page order in data/ratings.csv failed the training-first / repeats-last check, or a page was missing)."
  } else {
    sprintf("Page position (test page 1-%d, from the row order of data/ratings.csv; training first and repeats last in every kept session): common slope %+.2f points per page [%.2f, %.2f], LRT chi2(%d) = %.1f, p = %s; system x position chi2(%d) = %.1f, p = %s.",
            max(d3_pos$position), pos_row("common slope")$estimate, pos_row("common slope")$ci95_lo,
            pos_row("common slope")$ci95_hi, pos_row("common slope")$df, pos_row("common slope")$chisq,
            fmt_p(pos_row("common slope")$p), pos_row("system x position")$df, pos_row("system x position")$chisq,
            fmt_p(pos_row("system x position")$p))
  },
  beta_fit = sprintf(
    "Beta GLMM: optimizer convergence code %d, positive-definite Hessian: %s, precision parameter phi = %.2f. Scores squeezed with (y(n-1)+0.5)/n, n = %d.",
    m_beta$fit$convergence, if (isTRUE(m_beta$sdr$pdHess)) "yes" else "NO", sigma(m_beta), n_beta),
  beta_agree = sprintf(
    "Beta GLMM vs M1: %d of %d contrasts have the same sign and %d of %d the same Holm decision at 0.05 (odds-ratio scale). Odds ratios: %s. On the response scale (typical listener and clip): %s.",
    sum(beta_or_tab$same_sign_as_m1), nrow(beta_or_tab), sum(beta_or_tab$same_decision_as_m1), nrow(beta_or_tab),
    paste(sprintf("%s %s OR %.2f [%.2f, %.2f]", beta_or_tab$dataset, sub("proposed_crm_v2 vs ", "vs ", beta_or_tab$comparison),
                  beta_or_tab$estimate, beta_or_tab$ci95_lo, beta_or_tab$ci95_hi), collapse = "; "),
    contrast_text(beta_pts)),
  ordbeta = sprintf(
    "Ordered beta GLMM (convergence code %d, positive-definite Hessian: %s): %s; %s.",
    m_ordbeta$fit$convergence, if (isTRUE(m_ordbeta$sdr$pdHess)) "yes" else "NO",
    contrast_text(tab_contrasts_ordbeta, unit = " log odds"), same_dec_text(tab_contrasts_ordbeta)),
  beta_dharma = sprintf(
    "DHARMa (%d simulations): uniformity KS D = %.3f, p = %s; dispersion ratio = %.2f, p = %s; ratings at 100: observed %.1f%%, simulated %.1f%% (p = %s); outliers (outside all simulations) %d vs %.1f expected, p = %s (%s). With n = %d even small departures reach significance, so read the Q-Q plot (90_diag_beta_GLMM_DHARMa.png) for their size.",
    ncol(sim_beta$simulatedResponse), dh_unif$statistic, fmt_p(dh_unif$p.value), dh_disp$statistic,
    fmt_p(dh_disp$p.value), 100 * obs_ceil_share, 100 * sim_ceil_share, fmt_p(dh_ceil$p.value),
    sum(out_scores), n_beta * 2 / (ncol(sim_beta$simulatedResponse) + 1), fmt_p(dh_out$p.value),
    if (length(out_scores)) paste(sprintf("%d %s of %s", as.integer(out_scores),
                                          ifelse(as.integer(out_scores) == 1, "rating", "ratings"), names(out_scores)),
                                  collapse = ", ")
    else "none",
    n_beta),
  beta_cells = {
    bad <- tab_beta_cells %>% filter(ks_p_holm < 0.05) %>%
      left_join(tab_emm %>% filter(model == "Beta GLMM") %>% select(dataset, system, beta_mean = estimate, raw_mean),
                by = c("dataset", "system"))
    if (nrow(bad) == 0) {
      sprintf("Beta GLMM per-cell uniformity (KS, Holm over %d system x dataset cells): no cell deviates.",
              nrow(tab_beta_cells))
    } else {
      sprintf(
        "Beta GLMM per-cell uniformity (KS, Holm over %d system x dataset cells) fails for %s. All ratings of 100 squeeze to one value, so in a cell with many of them the scaled residuals stack at one point: a ceiling effect, visible in the right panel of 90_diag_beta_GLMM_DHARMa.png. The ordered beta model, which needs no squeeze, is the check that this does not drive the conclusions.",
        nrow(tab_beta_cells),
        paste(sprintf("%s on %s (p = %s, %.0f%% of its ratings at 100; beta GLMM estimate %.1f vs raw mean %.1f)",
                      bad$system, bad$dataset, fmt_p(bad$ks_p_holm), 100 * bad$share_100, bad$beta_mean, bad$raw_mean),
              collapse = "; "))
    }
  },
  m1_resid = sprintf(
    "M1 residuals: skewness %.2f, excess kurtosis %.2f; residual SD by system x dataset ranges from %.1f (%s, %s) to %.1f (%s, %s)%s; residuals of high fitted values are cut off by the 100 limit (see 90_diag_M1_LMM_residuals.png). The beta and ordered beta GLMMs are the check that the non-constant variance does not drive the conclusions.",
    mean(r_std^3), mean(r_std^4) - 3, sd_min$sd, sd_min$system, sd_min$dataset, sd_max$sd, sd_max$system, sd_max$dataset,
    {
      top <- tab_ceiling %>% filter(condition %in% systems) %>% slice_max(share_100, n = 1, with_ties = FALSE)
      if (top$condition == sd_min$system && top$dataset == sd_min$dataset)
        sprintf(", smallest in the cell with the most ratings at 100 (%.0f%%)", 100 * top$share_100) else ""
    }),
  ceiling = sprintf(
    "Ceiling: on zhu the hidden reference is at 100 in %.0f%% of ratings and A2B in %.0f%% (A2B >= 90 in %.0f%%). A2B is rated at or above the hidden reference on %.0f%% of zhu pages: both at 100 on %.0f%%, equal on %.0f%%, A2B strictly higher on %.0f%%. Per listener, A2B minus reference has a median of %+.1f and a mean of %+.1f points (%d of %d listeners with A2B >= reference; Wilcoxon p = %s). On marco: reference %.0f%% at 100, A2B %.0f%%.",
    100 * ceil("zhu", "reference", share_100), 100 * ceil("zhu", "a2b_btpab", share_100),
    100 * ceil("zhu", "a2b_btpab", share_ge_90), 100 * a2b_vs_ref_zhu$ge, 100 * a2b_vs_ref_zhu$both_100,
    100 * a2b_vs_ref_zhu$eq, 100 * a2b_vs_ref_zhu$gt, a2b_vs_ref_zhu$listener_median_diff,
    a2b_vs_ref_zhu$listener_mean_diff, a2b_vs_ref_zhu$n_listeners_a2b_ge_ref, a2b_vs_ref_zhu$n_listeners,
    fmt_p(a2b_vs_ref_zhu$wilcoxon_p),
    100 * ceil("marco", "reference", share_100), 100 * ceil("marco", "a2b_btpab", share_100)),
  varcomp = sprintf(
    "M1 variance components (share of total): %s. ICC listener = %.2f (same listener and system: %.2f); ICC clip = %.2f (same clip and system: %.2f); adjusted ICC of all random effects = %.2f.",
    paste(sprintf("%s %.1f (%.0f%%)", tab_varcomp$component, tab_varcomp$variance, 100 * tab_varcomp$share_of_total),
          collapse = ", "),
    tab_icc$value[1], tab_icc$value[2], tab_icc$value[3], tab_icc$value[4], tab_icc$value[5]),
  clip_system = sprintf(
    "Clip x system variance %.1f (SD %.1f points). Test of dropping (1 | clip:system), likelihood-ratio test on ML refits with anova(): chi2(%d) = %.1f, boundary-corrected p = %s (half the naive chi2(1) p; RLRsim is not installed). The same test on the REML fits gives chi2 = %.1f, p = %s. On zhu, proposed - Zhu U-Net by clip (raw mean over listeners [t 95%% CI], M1 clip-level estimate): %s. Friedman test of clip heterogeneity: chi2(%g) = %.1f, p = %s. With Holm over the %d clips: proposed higher on %s, lower on %s, no clear difference on %s.",
    v[["clip_x_system"]], sqrt(v[["clip_x_system"]]), lrt_ml$df, lrt_ml$chisq, fmt_p(lrt_ml$p_boundary),
    lrt_reml$chisq, fmt_p(lrt_reml$p_boundary), clip_values, het_zz$df, het_zz$chisq, fmt_p(het_zz$p),
    nrow(zhu_clips), clips_where("proposed higher"), clips_where("proposed lower"), clips_where("no clear difference"))
)

# ---- save ---------------------------------------------------------------------------------------------------------
out <- function(x, name) write_csv(x, file.path(r_out_dir, name), na = "")
out(tab_m1_fixed,           "03_M1_fixed_effects.csv")
out(tab_emm,                "03_estimated_means_M1_M2_beta.csv")
out(tab_contrasts,          "03_M1_contrasts.csv")
out(tab_contrasts_sens,     "03_M1_sensitivity_contrasts.csv")
out(tab_contrasts_cardioid, "03_M2_contrasts_proposed_vs_cardioid.csv")
out(tab_cardioid_wilcoxon,  "03_cardioid_wilcoxon.csv")
out(tab_contrasts_beta,     "03_beta_GLMM_contrasts.csv")
out(tab_contrasts_ordbeta,  "03_ordbeta_GLMM_contrasts.csv")
out(tab_varcomp,            "03_M1_variance_components.csv")
out(tab_varcomp_sens,       "03_random_effect_SDs_M1_M1ds_M3.csv")
out(tab_icc,                "03_M1_ICC.csv")
out(tab_lrt,                "03_random_effects_LRT.csv")
out(tab_clip_contrasts,     "03_clip_contrasts.csv")
out(tab_clip_heterogeneity, "03_clip_heterogeneity_Friedman.csv")
out(tab_ceiling,            "03_ceiling_shares.csv")
out(a2b_vs_ref_zhu,         "03_A2B_vs_reference_zhu.csv")
if (!is.null(tab_position)) out(tab_position, "03_page_position.csv")
if (!is.null(tab_player))   out(tab_player,   "03_original_player_tests.csv")
out(tibble(topic = names(model_notes), note = unname(model_notes)), "03_model_notes.csv")
