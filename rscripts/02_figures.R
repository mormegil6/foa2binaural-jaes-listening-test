# Figures for the paper (JAES two-column layout). Source after 00_paths.R and 01_data.R.
# Makes:
#   figs          named list of the four figures (ggplot / patchwork objects)
#   fig_captions  figure captions, same names as figs (counts are computed, nothing hard-coded);
#                 make_fig_captions() builds them from numbers given as text
#   fig_dims      width and height in inches, same names (use them as fig.width / fig.height in the Rmd)
#   fig_files     file stems in plot_dir, same names
#   fig_data      the summaries each figure plots (means, CIs, paired differences, repeat pairs)
# and saves every figure to plot_dir as vector PDF (cairo_pdf, for the paper) and as 300-dpi PNG.

suppressPackageStartupMessages({
  library(ggplot2)
  library(patchwork)
})

# ---- look shared by all figures --------------------------------------------------------------
jaes_full <- 7     # in, full page width (178 mm)
jaes_col  <- 3.4   # in, one column

# Okabe-Ito for the three systems (blue / orange / bluish green pass a colour-vision-deficiency check),
# greys for the reference and the two anchors. Shapes repeat the identity, so the figures survive greyscale;
# the reference is the open diamond in every figure.
cond_colour <- c(reference = "grey15", proposed_crm_v2 = "#0072B2", zhu2022 = "#E69F00", a2b_btpab = "#009E73",
                 anchor_foa_cardioid = "grey45", anchor_lp3500 = "grey62")
cond_fill   <- replace(cond_colour, "reference", "white")
cond_shape  <- c(reference = 23, proposed_crm_v2 = 21, zhu2022 = 24, a2b_btpab = 22,
                 anchor_foa_cardioid = 25, anchor_lp3500 = 4)
stopifnot(setequal(names(cond_colour), cond_levels))

# the plots map aesthetics to the label factor (label_cond), so the palettes are keyed by label
by_label   <- function(v) setNames(unname(v[cond_levels]), cond_labels)
scale_cond <- function(aesthetics = c("colour", "fill", "shape")) list(
  if ("colour" %in% aesthetics) scale_colour_manual(values = by_label(cond_colour), name = NULL, drop = FALSE),
  if ("fill" %in% aesthetics)   scale_fill_manual(values = by_label(cond_fill), name = NULL, drop = FALSE),
  if ("shape" %in% aesthetics)  scale_shape_manual(values = by_label(cond_shape), name = NULL, drop = FALSE))

theme_jaes <- function(base_size = 8) {
  theme_bw(base_size = base_size) +
    theme(panel.grid.minor   = element_blank(),
          panel.grid.major.x = element_blank(),
          panel.grid.major.y = element_line(colour = "grey91", linewidth = 0.3),
          panel.border       = element_rect(colour = "grey55", linewidth = 0.4),
          strip.background   = element_rect(fill = "grey94", colour = "grey55", linewidth = 0.4),
          strip.text         = element_text(size = rel(1), colour = "grey10", margin = margin(2.5, 2, 2.5, 2)),
          axis.ticks         = element_line(colour = "grey55", linewidth = 0.3),
          axis.text          = element_text(colour = "grey15", size = rel(0.9)),
          axis.title         = element_text(size = rel(1)),
          legend.position    = "bottom",
          legend.text        = element_text(size = rel(0.95), margin = margin(l = 1.5, r = 6)),
          legend.key.size    = unit(0.75, "lines"),
          legend.margin      = margin(0, 0, 0, 0),
          legend.box.spacing = unit(3, "pt"),
          plot.margin        = margin(3, 5, 3, 3))
}

y_mushra <- scale_y_continuous("Overall quality (MUSHRA score)", breaks = seq(0, 100, 20))
minus    <- scales::label_number(style_negative = "minus")   # typographic minus on the difference axis

# non-ASCII characters come from intToUtf8(), which marks them UTF-8: typed into the file they turn into
# garbage when the script is run with Rscript from a shell without a UTF-8 locale
chr_minus <- intToUtf8(0x2212)
chr_deg   <- intToUtf8(0xB0)

# short clip names for the axes; an unknown clip id falls back to the id itself
clip_names <- c(kwartet_1 = "Quartet", trio_1 = "Trio", fortepian_1 = "Piano", acappella_1 = "A cappella",
                mowa_m60  = paste0("Speech ", chr_minus, "60", chr_deg),
                kongi_m30 = paste0("Conga ", chr_minus, "30", chr_deg))
label_clip <- function(x) {
  x   <- as.character(x)
  ids <- unique(c(sort(grep("^zhu_", x, value = TRUE)), names(clip_names), sort(x)))
  nm  <- ifelse(grepl("^zhu_", ids), sub("^zhu_", "Zhu ", ids),
                ifelse(ids %in% names(clip_names), clip_names[ids], ids))
  factor(nm[match(x, ids)], levels = unique(nm))
}

# MUSHRA convention (BS.1534-3): mean with a t-based 95% CI over listeners
mean_ci <- function(x, level = 0.95) {
  n <- length(x); m <- mean(x); h <- qt((1 + level) / 2, n - 1) * sd(x) / sqrt(n)
  tibble(mean = m, lo = m - h, hi = m + h, n = n)
}
# distribution-free CI for the median from order statistics: no resampling, so no seed,
# and it does not assume symmetric differences (the confirmatory tests are rank-based too)
median_ci <- function(x, level = 0.95) {
  x <- sort(x); n <- length(x); k <- max(qbinom((1 - level) / 2, n, 0.5), 1)
  tibble(median = median(x), lo = x[k], hi = x[n + 1 - k], n = n)
}

n_pages_ds <- max(lmeans$n_pages)   # test pages per dataset behind each listener mean
jit        <- function(w) position_jitter(width = w, height = 0, seed = 2026)   # same jitter on every rerun
ci_nudge   <- 0.40                  # mean / median marker sits just right of its box or point cloud

fig_data <- list()

# ---- 1. main result: per-listener means per dataset ------------------------------------------
fig_data$by_dataset_points <- lmeans %>%
  mutate(cond = label_cond(condition), ds = label_ds(dataset))
fig_data$by_dataset <- fig_data$by_dataset_points %>%
  group_by(ds, cond) %>%
  summarise(mean_ci(score), .groups = "drop")

p1 <- ggplot(fig_data$by_dataset_points, aes(cond, score)) +
  geom_boxplot(aes(colour = cond, fill = cond), width = 0.55, alpha = 0.25, linewidth = 0.35,
               outlier.shape = NA) +
  geom_point(aes(colour = cond), position = jit(0.14), size = 0.55, alpha = 0.75, stroke = 0) +
  geom_linerange(data = fig_data$by_dataset, aes(y = mean, ymin = lo, ymax = hi),
                 position = position_nudge(x = ci_nudge), linewidth = 0.5) +
  geom_point(data = fig_data$by_dataset, aes(y = mean), position = position_nudge(x = ci_nudge),
             shape = 21, fill = "white", size = 1.5, stroke = 0.55) +
  facet_wrap(~ds) +
  scale_x_discrete(NULL, labels = scales::label_wrap(11)) +   # narrow enough for six labels per panel
  y_mushra +
  coord_cartesian(ylim = c(0, 100)) +
  scale_cond(c("colour", "fill")) +
  theme_jaes() +
  theme(legend.position = "none")

# ---- 2. per clip -----------------------------------------------------------------------------
fig_data$by_clip <- scores %>%
  group_by(dataset, clip, condition) %>%
  summarise(mean_ci(score), .groups = "drop") %>%
  mutate(cond = label_cond(condition), ds = label_ds(dataset), clip_lab = label_clip(clip))

# thin separators between clips: the dodged groups are otherwise hard to assign at a glance
clip_seps <- fig_data$by_clip %>%
  distinct(ds, clip_lab) %>%
  count(ds, name = "n_clips") %>%
  reframe(x = seq_len(n_clips - 1) + 0.5, .by = ds)

dodge6 <- position_dodge(width = 0.8)
p2 <- ggplot(fig_data$by_clip, aes(clip_lab, mean, colour = cond, fill = cond, shape = cond)) +
  geom_vline(data = clip_seps, aes(xintercept = x), colour = "grey85", linewidth = 0.3) +
  geom_linerange(aes(ymin = lo, ymax = hi), position = dodge6, linewidth = 0.45, show.legend = FALSE) +
  geom_point(position = dodge6, size = 1.5, stroke = 0.45) +
  facet_wrap(~ds, ncol = 1, scales = "free_x") +
  scale_x_discrete(NULL) +
  y_mushra +
  coord_cartesian(ylim = c(0, 100)) +
  scale_cond() +
  guides(colour = guide_legend(nrow = 1)) +
  theme_jaes()

# ---- 3. paired differences per listener (the confirmatory comparisons, plus the cardioid anchor) ----
comp_levels <- c("zhu2022", "a2b_btpab", "anchor_foa_cardioid")   # proposed minus each of these

fig_data$diff_points <- lmeans %>%
  select(listener, dataset, condition, score) %>%
  pivot_wider(names_from = condition, values_from = score) %>%
  pivot_longer(all_of(comp_levels), names_to = "other", values_to = "other_score") %>%
  transmute(listener, dataset, other = factor(other, levels = comp_levels),
            diff = proposed_crm_v2 - other_score,
            cond = droplevels(label_cond(other)), ds = label_ds(dataset))

fig_data$diff <- fig_data$diff_points %>%
  group_by(ds, cond) %>%
  summarise(median_ci(diff), n_pos = sum(diff > 0), n_neg = sum(diff < 0), n_tie = sum(diff == 0),
            .groups = "drop") %>%
  mutate(count_lab = sprintf("%d positive\n%d negative", n_pos, n_neg))

p3 <- ggplot(fig_data$diff_points, aes(cond, diff)) +
  geom_hline(yintercept = 0, linetype = "dashed", colour = "grey35", linewidth = 0.35) +
  geom_point(aes(colour = cond, fill = cond, shape = cond), position = jit(0.15),
             size = 1.1, alpha = 0.8, stroke = 0.35) +
  geom_linerange(data = fig_data$diff, aes(y = median, ymin = lo, ymax = hi),
                 position = position_nudge(x = ci_nudge - 0.05), linewidth = 0.55) +
  geom_point(data = fig_data$diff, aes(y = median), position = position_nudge(x = ci_nudge - 0.05),
             shape = 21, fill = "white", size = 1.6, stroke = 0.6) +
  geom_text(data = fig_data$diff, aes(y = Inf, label = count_lab), vjust = 1.25, size = 6.5 / .pt,
            lineheight = 0.9, colour = "grey25") +
  facet_wrap(~ds) +
  scale_x_discrete(NULL, labels = function(x) scales::label_wrap(16)(paste("vs", x))) +
  scale_y_continuous(paste0("Score difference (CRM-v2 ", chr_minus, " comparison)"), labels = minus,
                     expand = expansion(mult = c(0.04, 0.22))) +   # headroom for the counts
  scale_cond() +
  theme_jaes() +
  theme(legend.position = "none")

# ---- 4. reliability: original vs repeated page -----------------------------------------------
rep_pages <- ratings %>% filter(`repeat`) %>% distinct(dataset, clip)

fig_data$repeat_pairs <- ratings %>%
  semi_join(rep_pages, by = c("dataset", "clip")) %>%
  mutate(shown = if_else(`repeat`, "repeated", "original")) %>%
  select(listener, dataset, clip, condition, shown, score) %>%
  pivot_wider(names_from = shown, values_from = score) %>%
  mutate(cond = label_cond(condition), ds = label_ds(dataset), clip_lab = label_clip(clip),
         abs_diff = abs(repeated - original),
         page = paste0(ds, ": ", clip_lab),
         page = factor(page, levels = unique(page[order(ds, clip_lab)])))   # panels in dataset order
stopifnot(is.numeric(fig_data$repeat_pairs$repeated),           # one original and one repeat per cell
          !anyNA(fig_data$repeat_pairs$original), !anyNA(fig_data$repeat_pairs$repeated))

# Right panel as screening rule 6 and the reliability text: the hidden reference is left out, because it sits at 100
# on both presentations and would make listeners look more consistent than they are on the rated differences.
fig_data$repeat_listener <- fig_data$repeat_pairs %>%
  filter(condition != "reference") %>%
  group_by(listener) %>%
  summarise(mean_abs_diff = mean(abs_diff), n_pairs = n(), .groups = "drop")
rep_median <- median(fig_data$repeat_listener$mean_abs_diff)
rep_median_with_ref <- fig_data$repeat_pairs %>% group_by(listener) %>%
  summarise(m = mean(abs_diff), .groups = "drop") %>% with(median(m))   # for the text only

p4a <- ggplot(fig_data$repeat_pairs, aes(original, repeated, colour = cond, fill = cond, shape = cond)) +
  geom_abline(slope = 1, intercept = 0, linetype = "dashed", colour = "grey35", linewidth = 0.35) +
  geom_point(size = 1.15, alpha = 0.7, stroke = 0.35) +
  facet_wrap(~page) +
  scale_x_continuous("Original page", breaks = seq(0, 100, 20)) +
  scale_y_continuous("Repeated page", breaks = seq(0, 100, 20)) +
  coord_equal(xlim = c(0, 100), ylim = c(0, 100)) +
  scale_cond() +
  guides(colour = guide_legend(nrow = 2, byrow = TRUE, override.aes = list(alpha = 1, size = 1.6))) +
  theme_jaes() +
  theme(panel.grid.major.x = element_line(colour = "grey91", linewidth = 0.3))

p4b <- ggplot(fig_data$repeat_listener, aes(mean_abs_diff)) +
  geom_histogram(binwidth = 2, boundary = 0, fill = "grey70", colour = "white", linewidth = 0.3) +
  geom_vline(xintercept = rep_median, linetype = "dashed", colour = "grey15", linewidth = 0.4) +
  annotate("text", x = rep_median, y = Inf, label = sprintf(" median %.1f", rep_median),
           hjust = 0, vjust = 1.4, size = 6.5 / .pt, colour = "grey15") +
  scale_x_continuous("Mean absolute difference per listener\n(hidden reference excluded)", limits = c(0, NA),
                     expand = expansion(mult = c(0, 0.05))) +
  scale_y_continuous("Listeners", breaks = scales::breaks_pretty(), expand = expansion(mult = c(0, 0.12))) +
  theme_jaes()

p4 <- p4a + p4b + plot_layout(widths = c(2, 0.9))

# ---- collect, caption, save ------------------------------------------------------------------
figs <- list(by_dataset = p1, by_clip = p2, paired_diff = p3, reliability = p4)

fig_files <- c(by_dataset  = "01_mushra_by_dataset",
               by_clip     = "02_mushra_by_clip",
               paired_diff = "03_paired_differences",
               reliability = "04_reliability_repeats")

fig_dims <- list(by_dataset  = c(width = jaes_full, height = 3.0),
                 by_clip     = c(width = jaes_full, height = 4.4),
                 paired_diff = c(width = jaes_full, height = 2.9),
                 reliability = c(width = jaes_full, height = 3.0))

# which comparisons the analysis plan makes confirmatory comes from the Python tables, not from this script
conf_others <- unique(sub("^.* vs ", "", conf$comparison))
conf_txt    <- paste(as.character(label_cond(conf_others)), collapse = " and ")
expl_txt    <- paste(as.character(label_cond(setdiff(comp_levels, conf_others))), collapse = " and ")
rep_txt     <- paste(levels(droplevels(fig_data$repeat_pairs$clip_lab)), collapse = ", ")
n_rep_pairs <- unique(fig_data$repeat_listener$n_pairs)

# The numbers enter as text (formatted by the caller)
make_fig_captions <- function(n_pages = n_pages_ds, n_lis = n_listeners, n_pairs = paste(n_rep_pairs, collapse = "/")) c(
  by_dataset = sprintf(paste(
    "Overall quality per dataset. Each listener's ratings were first averaged over the %s test pages of a dataset",
    "(N = %s listeners). Boxes: median and interquartile range of these listener means, whiskers to 1.5 times",
    "the interquartile range; small points: individual listeners; white circle and bar beside each box: mean and",
    "95%% confidence interval (t distribution, over listeners)."), n_pages, n_lis),
  by_clip = sprintf(paste(
    "Overall quality per clip: mean and 95%% confidence interval (t distribution) over N = %s listeners,",
    "who rated every clip once. Repeated pages are not included."), n_lis),
  paired_diff = sprintf(paste(
    "Paired differences per listener between the proposed method and each comparison condition, computed from",
    "the listener means per dataset (N = %s). Positive values favour the proposed method. Small points: individual",
    "listeners; white circle and bar: median and its distribution-free 95%% confidence interval (order statistics);",
    "numbers at the top: listeners with a positive and a negative difference (the rest are ties). The comparisons",
    "with %s are the four main comparisons (mixed model M1 and Wilcoxon signed-rank tests, Holm correction); the",
    "comparison with %s is exploratory."), n_lis, conf_txt, expl_txt),
  reliability = sprintf(paste(
    "Test-retest reliability on the repeated pages (%s). Left: rating on the original page against the rating on",
    "its repetition, one point per listener and condition; dashed line: identical ratings. Right: mean absolute",
    "difference between the two presentations per listener (over %s rating pairs each, hidden reference excluded;",
    "N = %s); dashed line: median."), rep_txt, n_pairs, n_lis)
)
fig_captions <- make_fig_captions()

save_fig <- function(p, stem, dims) {
  f <- file.path(plot_dir, stem)
  ggsave(paste0(f, ".pdf"), p, device = cairo_pdf, width = dims[["width"]], height = dims[["height"]], units = "in")
  ggsave(paste0(f, ".png"), p, device = "png", dpi = 300, bg = "white",
         width = dims[["width"]], height = dims[["height"]], units = "in")
}
for (nm in names(figs)) save_fig(figs[[nm]], fig_files[[nm]], fig_dims[[nm]])

message(sprintf("figures saved to plots/: %s", paste(fig_files, collapse = ", ")))
