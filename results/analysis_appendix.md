FOA-to-binaural listening test (JAES): analysis report, appendix
================

- [A1 Further checks (not in the analysis
  plan)](#a1-further-checks-not-in-the-analysis-plan)
- [A2 Exploratory: listener
  expertise](#a2-exploratory-listener-expertise)
- [A3 Mixed models](#a3-mixed-models)
  - [A3.1 M1: fixed effects](#a31-m1-fixed-effects)
  - [A3.2 M1: estimated means and
    contrasts](#a32-m1-estimated-means-and-contrasts)
  - [A3.3 Sensitivity of the M1 contrasts to the random
    part](#a33-sensitivity-of-the-m1-contrasts-to-the-random-part)
  - [A3.4 CRM-v2 vs the cardioid decode
    (exploratory)](#a34-crm-v2-vs-the-cardioid-decode-exploratory)
  - [A3.5 Beta and ordered beta GLMMs (checks for the bounded
    scale)](#a35-beta-and-ordered-beta-glmms-checks-for-the-bounded-scale)
  - [A3.6 Variance components](#a36-variance-components)
  - [A3.7 Diagnostics](#a37-diagnostics)
- [A4 Stimulus spectra and their relation to
  ratings](#a4-stimulus-spectra-and-their-relation-to-ratings)

The analyses below supplement the main report (`analysis_report.md`):
further checks, the expertise split, the mixed models and the stimulus
measures. They use the same data and the same kept listeners.

# A1 Further checks (not in the analysis plan)

- **R port of the confirmatory test.** `01_data.R` ports
  `scipy.stats.wilcoxon` to R, because R’s own test treats ties
  differently.[^1] Unlike the Python scripts, the port also ties
  differences that are equal but differ in the last floating-point
  digits. The R port reproduces the Python confirmatory tests (W and p
  of all 4 tests; max relative p difference 2.3e-15). The cardioid
  comparison and the player check below use this port.
- **Web player update.** The update fixed a rare fault inherited from
  webMUSHRA. Sometimes, when a listener switched versions just before
  the automatic fade at the end of the loop, the previous version kept
  playing while the new one was shown as selected. The update also
  removed a script error raised while the test loaded. This error could
  leave an error notice on screen for the whole session. The fixed
  player went live on the site on 2026-11-16 at 11:49 UTC. The test page
  loads the player once, when it opens. So the player a session ran
  depends on when the session started, and the start time is not
  recorded. `data/sessions.csv` counts a session as having run the fixed
  player only if its latest possible start lies at least 10 min after
  the update.[^2] By this rule 33 kept sessions ran the original player
  and 14 the fixed one. On the 33 original-player sessions, 4 of 4
  confirmatory decisions are the same as with all listeners (table
  below).
- **Page position.** scores_long.csv has no page order, but
  data/ratings.csv lists each session’s pages in the order shown (in
  every kept session the training pages come first and the repeats last,
  as the config requires). Added to M1, the test-page position (1-12)
  has a common slope of +0.36 points per page \[0.13, 0.58\] (LRT
  chi2(1) = 9.7, p = 0.002), about +3.9 points from the first to the
  last test page. The system differences do not change detectably with
  position (system x position chi2(2) = 0.8, p = 0.660).

| Dataset | Comparison | n | Mean diff. | p (Holm) | p (Holm), all listeners | Same decision |
|:---|:---|---:|---:|:---|:---|:---|
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | 33 | -39.5 | 9.3e-10 | 5.7e-14 | yes |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | 33 | 3.2 | 0.195 | 0.431 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | 33 | 16.8 | 9.3e-10 | 1.4e-10 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | 33 | 43.7 | 9.3e-10 | 5.7e-14 | yes |

Confirmatory tests on the sessions that ran the original web player.

# A2 Exploratory: listener expertise

This section compares listeners who reported professional or research
experience in audio engineering (n = 16) with all others (n = 31). The
split is descriptive only, since no test was planned for it. The expert
group shows the larger absolute median difference in 6 of 6 comparisons.
The sign is the same in both groups in 6 of 6. The 95% CI of the group
difference[^3] excludes zero in 1 of 6 comparisons. So only that
difference is distinguishable from zero with these group sizes.

| Dataset | Comparison | Experts: n | Experts: median diff. | Others: n | Others: median diff. | Mean diff., experts minus others \[95% CI\] |
|:---|:---|---:|---:|---:|---:|:---|
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | 16 | 1.9 | 31 | 1.8 | +5.2 \[-3.9, 14.2\] |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | 16 | -45.9 | 31 | -34.2 | -9.9 \[-16.4, -3.4\] |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Cardioid decode | 16 | -19.4 | 31 | -16.0 | -4.9 \[-13.5, 3.7\] |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | 16 | 47.1 | 31 | 37.3 | +8.0 \[-1.1, 17.2\] |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | 16 | 18.6 | 31 | 11.0 | +7.4 \[-0.5, 15.3\] |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Cardioid decode | 16 | 9.8 | 31 | 4.5 | +4.7 \[-1.4, 10.7\] |

Paired difference (proposed minus comparison, listener means) by
self-reported audio engineering experience; the last column compares the
group means (Welch t interval).

# A3 Mixed models

All models use the page-level ratings. The reference levels are the
proposed system and the Zhu dataset. The linear models are fitted with
REML (restricted maximum likelihood). Their tests use Kenward-Roger
degrees of freedom (df), a small-sample correction.

- **M1**: the mixed model of the analysis plan, the same as in the
  Python report. It has the three systems and crossed random intercepts
  for listener, listener x system, clip and clip x system. A random
  intercept gives each listener, clip or combination its own shift in
  level. The plan was fixed before data collection. It lists M1 under
  “Exploratory: these are reported, but no claim rests on them”; the
  main report uses M1 as the primary analysis (Section 4.2).[^4]
- **M1_ds** (sensitivity): M1 with a separate clip x system variance for
  each dataset.
- **M3** (sensitivity): M1_ds with two more intercepts. A page intercept
  (listener x clip) lets the six versions on a page share that page’s
  scale use. A listener x system x dataset intercept lets a listener’s
  system preference differ between the datasets.
- **M2 and M2_ds** (exploratory): M1 and M1_ds with the FOA cardioid
  decode as a fourth level.
- **Beta GLMM and ordered beta GLMM** (bounded-scale checks):
  generalised linear mixed models with a logit link and M1’s random
  part. The beta GLMM needs the scores squeezed into (0, 1). The ordered
  beta model takes 0 and 100 as they are.

## A3.1 M1: fixed effects

| Term | Estimate | SE | df (KR) | t | p | 95% CI | Python estimate |
|:---|---:|---:|---:|---:|:---|:---|---:|
| CRM-v2 on Zhu et al. (H3-VR + KU100) | 53.5 | 4.2 | 37.8 | 12.7 | 3.3e-15 | \[45.0, 62.1\] | 53.5 |
| Zhu U-Net minus CRM-v2, on Zhu et al. (H3-VR + KU100) | -1.1 | 4.7 | 23.0 | -0.2 | 0.819 | \[-10.9, 8.7\] | -1.1 |
| A2B minus CRM-v2, on Zhu et al. (H3-VR + KU100) | 38.7 | 4.7 | 23.0 | 8.2 | 3.1e-08 | \[28.9, 48.5\] | 38.7 |
| 3D-MARCo (Ambeo + KU100) minus Zhu et al. (H3-VR + KU100), for CRM-v2 | 26.0 | 5.4 | 25.9 | 4.8 | 5.5e-05 | \[14.9, 37.1\] | 26.0 |
| Interaction: (Zhu U-Net minus CRM-v2) on 3D-MARCo (Ambeo + KU100), relative to Zhu et al. (H3-VR + KU100) | -40.0 | 6.5 | 20.0 | -6.2 | 4.8e-06 | \[-53.5, -26.5\] | -40.0 |
| Interaction: (A2B minus CRM-v2) on 3D-MARCo (Ambeo + KU100), relative to Zhu et al. (H3-VR + KU100) | -54.8 | 6.5 | 20.0 | -8.5 | 4.7e-08 | \[-68.3, -41.3\] | -54.8 |

M1 fixed effects (1692 ratings, 47 listeners).

The R fit reproduces the Python model.[^5] The largest difference is
5.2e-11 points in the fixed effects and 0.0012 in their standard errors.
The p-values come from different methods: Kenward-Roger t here, Wald z
in Python. M1 is not singular and gave no convergence messages.

## A3.2 M1: estimated means and contrasts

| Dataset | Comparison | Estimate | 95% CI | df (KR) | t | p (Holm) | Wilcoxon p (Holm) | Listeners higher / lower / tied |
|:---|:---|---:|:---|---:|---:|:---|:---|:---|
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | 1.1 | \[-8.7, 10.9\] | 23.0 | 0.2 | 0.819 | 0.431 | 27 / 19 / 1 |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | -38.7 | \[-48.5, -28.9\] | 23.0 | -8.2 | 9.2e-08 | 5.7e-14 | 0 / 47 / 0 |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | 41.1 | \[31.3, 50.9\] | 23.0 | 8.7 | 4.2e-08 | 5.7e-14 | 47 / 0 / 0 |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | 16.2 | \[6.3, 26.0\] | 23.0 | 3.4 | 0.005 | 1.4e-10 | 46 / 1 / 0 |

M1 contrasts (emmeans), proposed minus baseline within each dataset;
Holm correction over the 4 contrasts.

The estimated means equal the raw cell means (balanced design), so the
contrast estimates equal the Wilcoxon mean differences. The decision at
0.05 matches the confirmatory test in 4 of 4 comparisons. The M1
confidence intervals (CIs) are 2.3 to 3.0 times as wide as the bootstrap
CIs. The reason is that M1 treats the 6 clips of each dataset as a
sample, through the clip x system variance. The Wilcoxon tests treat
them as fixed. M1 pools one clip x system variance over both datasets.
The next section fits a separate one per dataset.

## A3.3 Sensitivity of the M1 contrasts to the random part

| Dataset | Comparison | Model | Estimate | 95% CI | SE | df (KR) | p (Holm) | Same decision as M1 |
|:---|:---|:---|---:|:---|---:|---:|:---|:---|
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | M1 (analysis plan): one clip x system variance | -38.7 | \[-48.5, -28.9\] | 4.7 | 23.0 | 9.2e-08 | yes |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | M1_ds: clip x system variance per dataset | -38.7 | \[-51.8, -25.6\] | 6.0 | 12.4 | 8.7e-05 | yes |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | M3: M1_ds + page + listener x system x dataset | -38.7 | \[-52.0, -25.4\] | 6.2 | 13.4 | 7.4e-05 | yes |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | M1 (analysis plan): one clip x system variance | 1.1 | \[-8.7, 10.9\] | 4.7 | 23.0 | 0.819 | yes |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | M1_ds: clip x system variance per dataset | 1.1 | \[-12.0, 14.2\] | 6.0 | 12.4 | 0.858 | yes |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | M3: M1_ds + page + listener x system x dataset | 1.1 | \[-12.2, 14.4\] | 6.2 | 13.4 | 0.861 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | M1 (analysis plan): one clip x system variance | 16.2 | \[6.3, 26.0\] | 4.7 | 23.0 | 0.005 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | M1_ds: clip x system variance per dataset | 16.2 | \[9.9, 22.4\] | 2.9 | 14.7 | 1.4e-04 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | M3: M1_ds + page + listener x system x dataset | 16.2 | \[9.5, 22.8\] | 3.2 | 19.9 | 1.2e-04 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | M1 (analysis plan): one clip x system variance | 41.1 | \[31.3, 50.9\] | 4.7 | 23.0 | 4.2e-08 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | M1_ds: clip x system variance per dataset | 41.1 | \[34.8, 47.4\] | 2.9 | 14.7 | 2.8e-09 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | M3: M1_ds + page + listener x system x dataset | 41.1 | \[34.5, 47.8\] | 3.2 | 19.9 | 1.5e-10 | yes |

CRM-v2 minus baseline under 3 random-effects structures (Holm over the 4
contrasts of each model).

| Test | Method | chi2 | df | p | p is |
|:---|:---|---:|---:|:---|:---|
| drop (1 \| clip:system) from M1 | LRT on ML refits (anova) | 136.7 | 1 | 6.8e-32 | boundary-corrected (half) |
| drop (1 \| clip:system) from M1 | LRT on REML fits (same fixed effects), cross-check | 144.2 | 1 | 1.6e-33 | boundary-corrected (half) |
| one clip x system variance (M1) vs one per dataset (M1_ds) | LRT on REML fits (same fixed effects) | 6.2 | 1 | 0.013 | ordinary chi2 |
| add (1 \| listener:clip), the page, to M1 | LRT on REML fits (same fixed effects) | 26.2 | 1 | 1.5e-07 | boundary-corrected (half) |
| then add (1 \| listener:system:dataset) | LRT on REML fits (same fixed effects) | 70.5 | 1 | 2.3e-17 | boundary-corrected (half) |

Likelihood-ratio tests of the random part.

- **Clip x system variance per dataset (M1_ds).** The Zhu clips vary
  more than the 3D-MARCo clips. The clip x system SD is 10.0 points on
  Zhu and 4.0 points on 3D-MARCo. M1 pools them at 7.6. The separate
  variances are supported by the data (LRT, a REML likelihood-ratio
  test: chi2(1) = 6.24, p = 0.013). With separate variances, the
  3D-MARCo CIs are narrower than in M1 and the Zhu CIs wider:
  - proposed minus A2B on 3D-MARCo is +16.2 \[9.9, 22.4\], p_Holm \<
    0.001 (M1: \[6.3, 26.0\], p_Holm = 0.005);
  - proposed minus Zhu U-Net on Zhu widens to \[-12.0, 14.2\] with 12.4
    df (M1: \[-8.7, 10.9\], 23.0 df).

  The Holm decision is the same as in M1 for 4 of 4 contrasts.
- **Page and listener x system x dataset (M3).** Both terms are
  supported by the data. The page SD is 5.6 points (chi2(1) = 26.2,
  boundary p \< 0.001)[^6]. The listener x system x dataset SD is 7.6
  points (chi2(1) = 70.5, boundary p \< 0.001). The listener x system SD
  drops from 6.0 to 3.5. M3 is not singular. Its contrasts keep the M1
  sign in 4 of 4 comparisons and the Holm decision in 4 of 4.

## A3.4 CRM-v2 vs the cardioid decode (exploratory)

This comparison is not in the analysis plan. It is analysed like the
confirmatory ones. Within each dataset, a two-sided Wilcoxon signed-rank
test compares the listener means, with Holm correction over the two
datasets. M2_ds is the check over clips. Like M1_ds, it has a separate
clip x system variance per dataset. M2, with one pooled variance as in
M1, is shown for comparison.

| Dataset | n | Median diff. \[95% CI\] | Mean diff. | Listeners higher / lower / tied | Rank-biserial r | W | p | p (Holm, 2 tests) |
|:---|---:|:---|---:|:---|:---|---:|:---|:---|
| Zhu et al. (H3-VR + KU100) | 47 | -17.5 \[-19.5, -11.5\] | -18.4 | 2 / 44 / 1 | -0.99 | 7 | 5.6e-09 | 1.1e-08 |
| 3D-MARCo (Ambeo + KU100) | 47 | +5.5 \[3.7, 10.8\] | 7.5 | 41 / 6 / 0 | 0.78 | 125 | 5.1e-07 | 5.1e-07 |

CRM-v2 minus cardioid decode: Wilcoxon signed-rank tests on listener
means (R port of the Python test).

| Dataset | Model | Estimate | 95% CI | df (KR) | t | p (Holm, 2 tests) |
|:---|:---|---:|:---|---:|---:|:---|
| Zhu et al. (H3-VR + KU100) | M2_ds: clip x system variance per dataset | -18.4 | \[-29.6, -7.2\] | 18.5 | -3.4 | 0.006 |
| Zhu et al. (H3-VR + KU100) | M2: one clip x system variance | -18.4 | \[-27.2, -9.6\] | 37.9 | -4.2 | 2.9e-04 |
| 3D-MARCo (Ambeo + KU100) | M2_ds: clip x system variance per dataset | 7.5 | \[0.9, 14.0\] | 24.0 | 2.4 | 0.027 |
| 3D-MARCo (Ambeo + KU100) | M2: one clip x system variance | 7.5 | \[-1.3, 16.3\] | 37.9 | 1.7 | 0.094 |

CRM-v2 minus cardioid decode over clips (mixed models).

- **Zhu:** 2 of 47 listeners rated the proposed method higher and 44 the
  cardioid decode (1 tied); median difference -17.5 points \[-19.5,
  -11.5\], Wilcoxon p_Holm \< 0.001 (significant). Over clips, M2_ds
  gives -18.4 points \[-29.6, -7.2\], p_Holm = 0.006; with one pooled
  clip x system variance (M2) the CI is \[-27.2, -9.6\], p_Holm \<
  0.001.
- **3D-MARCo:** 41 of 47 listeners rated the proposed method higher and
  6 the cardioid decode; median difference +5.5 points \[3.7, 10.8\],
  Wilcoxon p_Holm \< 0.001 (significant). Over clips, M2_ds gives +7.5
  points \[0.9, 14.0\], p_Holm = 0.027; with one pooled clip x system
  variance (M2) the CI is \[-1.3, 16.3\], p_Holm = 0.094: whether the
  over-clips result reaches 0.05 depends on how the clip x system
  variance is modelled.

## A3.5 Beta and ordered beta GLMMs (checks for the bounded scale)

| Dataset | Comparison | Odds ratio \[95% CI\] | Points, typical listener and clip \[95% CI\] | p (Holm) | Same decision as M1 |
|:---|:---|:---|:---|:---|:---|
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | 1.02 \[0.65, 1.60\] | +0.5 \[-10.7, 11.8\] | 0.926 | yes |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | 0.08 \[0.05, 0.13\] | -40.0 \[-49.4, -30.6\] | 1.3e-26 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | 8.27 \[5.24, 13.05\] | +46.8 \[37.8, 55.7\] | 3.6e-19 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | 2.50 \[1.58, 3.93\] | +17.7 \[8.6, 26.8\] | 1.6e-04 | yes |

Beta GLMM contrasts, CRM-v2 vs baseline. Odds ratio \> 1 favours CRM-v2.

The beta GLMM converged (positive-definite Hessian; precision phi =
4.02).[^7] It agrees with M1 in sign for 4 of 4 contrasts and in the
Holm decision for 4 of 4. The values on the points scale are for a
typical listener and clip, with the random effects at zero. They are not
population means.

The squeeze puts every rating of 100 (12.2% of the ratings) on one
value. This pile-up is why the per-cell uniformity check below fails.
The result could also depend on the arbitrary squeeze constant. The
ordered beta GLMM avoids the squeeze. It adds separate probabilities for
ratings of exactly 0 and exactly 100 (point masses) to the beta part. It
converged with a positive-definite Hessian. It agrees with M1 in sign
for 4 of 4 contrasts and in the Holm decision for 4 of 4.

| Dataset | Comparison | Log odds \[95% CI\] | z | p (Holm) | Same decision as M1 |
|:---|:---|:---|---:|:---|:---|
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | +0.07 \[-0.31, 0.45\] | 0.4 | 0.713 | yes |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | -2.05 \[-2.45, -1.65\] | -10.1 | 3.3e-23 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | +1.77 \[1.39, 2.15\] | 9.1 | 2.9e-19 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | +0.73 \[0.35, 1.11\] | 3.8 | 3.4e-04 | yes |

Ordered beta GLMM contrasts, proposed minus baseline on the logit scale
(\> 0 favours the proposed method).

## A3.6 Variance components

| Component                | Variance |   SD | Share of total | Python variance |
|:-------------------------|---------:|-----:|:---------------|----------------:|
| Listener (overall level) |    115.6 | 10.8 | 23%            |           115.7 |
| Listener x system        |     36.2 |  6.0 | 7%             |            36.2 |
| Clip (overall level)     |     24.5 |  5.0 | 5%             |            24.5 |
| Clip x system            |     57.2 |  7.6 | 12%            |            57.2 |
| Residual (page-level)    |    262.1 | 16.2 | 53%            |           262.1 |

M1 variance components.

| ICC | Meaning | Value |
|:---|:---|---:|
| listener | Two ratings by the same listener (different system and clip) | 0.23 |
| listener + listener x system | Two ratings by the same listener of the same system (different clips) | 0.31 |
| clip | Two ratings of the same clip (different system and listener) | 0.05 |
| clip + clip x system | Two ratings of the same clip and system (different listeners) | 0.16 |
| all random effects | Adjusted ICC (performance::icc): random-effect variance over random + residual | 0.47 |

Intraclass correlations from the M1 variance components.

The residual (page-level) variance is the largest component, followed by
listener (overall level). The clip x system variance has an SD of 7.6
points. Estimated separately, the SD is 10.0 on Zhu and 4.0 on 3D-MARCo.
This variance means that system differences vary between clips. Dropping
it worsens the fit: chi2(1) = 136.7, boundary-corrected p \< 0.001.[^8]
Section 5 of the main report shows this clip dependence.

## A3.7 Diagnostics

| Dataset                    | Condition          | Ratings | Mean | At 100 | \>= 90 | At 0 |
|:---------------------------|:-------------------|--------:|-----:|:-------|:-------|:-----|
| Zhu et al. (H3-VR + KU100) | Hidden reference   |     282 | 97.4 | 77%    | 93%    | 0%   |
| Zhu et al. (H3-VR + KU100) | CRM-v2             |     282 | 53.5 | 3%     | 9%     | 2%   |
| Zhu et al. (H3-VR + KU100) | Zhu U-Net          |     282 | 52.4 | 3%     | 9%     | 4%   |
| Zhu et al. (H3-VR + KU100) | A2B                |     282 | 92.2 | 52%    | 76%    | 0%   |
| Zhu et al. (H3-VR + KU100) | Cardioid decode    |     282 | 71.9 | 6%     | 20%    | 0%   |
| Zhu et al. (H3-VR + KU100) | Anchor: LP 3.5 kHz |     282 | 32.3 | 2%     | 3%     | 11%  |
| 3D-MARCo (Ambeo + KU100)   | Hidden reference   |     282 | 98.0 | 83%    | 93%    | 0%   |
| 3D-MARCo (Ambeo + KU100)   | CRM-v2             |     282 | 79.5 | 12%    | 35%    | 0%   |
| 3D-MARCo (Ambeo + KU100)   | Zhu U-Net          |     282 | 38.4 | 0%     | 0%     | 7%   |
| 3D-MARCo (Ambeo + KU100)   | A2B                |     282 | 63.4 | 3%     | 12%    | 1%   |
| 3D-MARCo (Ambeo + KU100)   | Cardioid decode    |     282 | 72.0 | 5%     | 18%    | 0%   |
| 3D-MARCo (Ambeo + KU100)   | Anchor: LP 3.5 kHz |     282 | 32.8 | 1%     | 2%     | 13%  |

Ratings at the ends of the scale (page level, kept listeners, repeats
not included).

- M1 residuals: skewness -0.08, excess kurtosis 0.69; residual SD by
  system x dataset ranges from 12.9 (a2b_btpab, zhu) to 17.3 (zhu2022,
  zhu), smallest in the cell with the most ratings at 100 (52%);
  residuals of high fitted values are cut off by the 100 limit (see
  90_diag_M1_LMM_residuals.png). The beta and ordered beta GLMMs are the
  check that the non-constant variance does not drive the conclusions.
- DHARMa (1000 simulations): uniformity KS D = 0.054, p = 9.3e-05;
  dispersion ratio = 0.85, p = 0.010; ratings at 100: observed 12.2%,
  simulated 9.0% (p = 0.022); outliers (outside all simulations) 16 vs
  3.4 expected, p = 5.6e-07 (11 ratings of 0, 5 ratings of 100). With n
  = 1692 even small departures reach significance, so read the Q-Q plot
  (90_diag_beta_GLMM_DHARMa.png) for their size.
- Beta GLMM per-cell uniformity (KS, Holm over 6 system x dataset cells)
  fails for proposed_crm_v2 on marco (p = 0.022, 12% of its ratings at
  100; beta GLMM estimate 81.5 vs raw mean 79.5); zhu2022 on marco (p =
  0.022, 0% of its ratings at 100; beta GLMM estimate 34.7 vs raw mean
  38.4); a2b_btpab on zhu (p = 1.8e-15, 52% of its ratings at 100; beta
  GLMM estimate 93.6 vs raw mean 92.2). All ratings of 100 squeeze to
  one value, so in a cell with many of them the scaled residuals stack
  at one point: a ceiling effect, visible in the right panel of
  90_diag_beta_GLMM_DHARMa.png. The ordered beta model, which needs no
  squeeze, is the check that this does not drive the conclusions.
- Ceiling: on zhu the hidden reference is at 100 in 77% of ratings and
  A2B in 52% (A2B \>= 90 in 76%). A2B is rated at or above the hidden
  reference on 56% of zhu pages: both at 100 on 39%, equal on 40%, A2B
  strictly higher on 16%. Per listener, A2B minus reference has a median
  of -4.0 and a mean of -5.2 points (8 of 47 listeners with A2B \>=
  reference; Wilcoxon p = 9.2e-07). On marco: reference 83% at 100, A2B
  3%.

![90_diag_M1_LMM_residuals.png](../plots/90_diag_M1_LMM_residuals.png)

*M1 diagnostics (residuals, Q-Q plots, residuals per cell, random
effects).*

![90_diag_beta_GLMM_DHARMa.png](../plots/90_diag_beta_GLMM_DHARMa.png)

*Beta GLMM diagnostics (DHARMa scaled residuals).*

# A4 Stimulus spectra and their relation to ratings

**Method** (`analysis/stimulus_spectra.py`). Each condition’s band
levels are expressed relative to the hidden reference of its clip. The
script measures the level in 1/3-octave bands and averages it over the
two ears.[^9] Every stimulus file has the same loudness. The differences
therefore describe spectral balance, meaning how energy is spread over
frequency, at equal loudness. The report uses three ranges: below 1 kHz,
1-3 kHz and from 3 kHz up. Band means weight each band equally. The
spectral distance (`spec_rms`) is the RMS (root-mean-square) level
difference over all bands and both ears. It has no perceptual weighting.
Band IACC (interaural cross-correlation) measures how alike the left-ear
and right-ear signals are in a band. It is the maximum cross-correlation
within ±1 ms. The rating columns below come from the final kept set
(`results/screening/scores_long.csv`). They match the rating columns of
`results/stimuli/stimulus_vs_ratings_per_clip.csv` to 0.0049 points
(rounding).

| Dataset | Condition | dL \< 1k | dL 1-3k | dL \>= 3k | Spectral distance (RMS) | RMS 1-3k | dIACC bands \>= 3k | Mean rating |
|:---|:---|---:|---:|---:|---:|---:|---:|---:|
| Zhu et al. (H3-VR + KU100) | CRM-v2 | -0.18 | -5.28 | -3.05 | 4.24 | 5.91 | 0.56 | 53.53 |
| Zhu et al. (H3-VR + KU100) | Zhu U-Net | -0.35 | -1.28 | -0.99 | 1.76 | 2.01 | 0.56 | 52.43 |
| Zhu et al. (H3-VR + KU100) | A2B | -0.25 | -0.79 | -1.01 | 1.33 | 1.37 | 0.15 | 92.22 |
| Zhu et al. (H3-VR + KU100) | Cardioid decode | -2.36 | 2.20 | 1.62 | 5.31 | 3.03 | 0.30 | 71.94 |
| Zhu et al. (H3-VR + KU100) | Anchor: LP 3.5 kHz | 0.27 | 0.26 | -66.77 | 43.70 | 0.26 | 0.01 | 32.32 |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 | -2.59 | -0.04 | 1.67 | 4.33 | 2.25 | 0.43 | 79.52 |
| 3D-MARCo (Ambeo + KU100) | Zhu U-Net | 1.77 | -0.58 | 7.44 | 6.50 | 2.58 | 0.52 | 38.39 |
| 3D-MARCo (Ambeo + KU100) | A2B | 1.39 | -2.05 | 4.56 | 4.83 | 3.41 | 0.25 | 63.37 |
| 3D-MARCo (Ambeo + KU100) | Cardioid decode | -2.65 | 0.37 | 5.26 | 5.16 | 1.70 | 0.20 | 72.04 |
| 3D-MARCo (Ambeo + KU100) | Anchor: LP 3.5 kHz | 0.08 | 0.07 | -61.25 | 39.91 | 0.09 | 0.01 | 32.78 |

Stimulus measures relative to the hidden reference, mean over the clips
of each dataset (dB; dIACC unitless).

**Level differences on Zhu.**

- At or above 3 kHz, the proposed method is at least 3 dB below the
  reference on 4 of 6 Zhu clips (Zhu 001, Zhu 004, Zhu 005 and Zhu 006,
  -6.7 to -3.4 dB). On the other clips the values are Zhu 002 +2.0 dB
  and Zhu 003 -2.5 dB.
- The deficit is deepest in the presence region (the upper midrange). In
  the mean over clips, every band from 1 to 5 kHz is at least 3 dB below
  the reference. The deepest point is at 2000 Hz (-8.0 dB). The 1-3 kHz
  mean is -5.3 dB (clips -8.8 to -2.3). From 10 kHz up, the mean level
  difference is -2.9 dB, a smaller treble deficit.
- Zhu U-Net and A2B stay close to the reference. At or above 3 kHz,
  their clip means are -2.2 to -0.0 dB (Zhu U-Net) and -1.5 to -0.5 dB
  (A2B). At 1-3 kHz they are -2.3 to +0.2 and -2.2 to -0.3 dB.
- Spectral distance, smallest first, on Zhu: A2B 1.33 \< Zhu U-Net 1.76
  \< CRM-v2 4.24 dB. On 3D-MARCo: CRM-v2 4.33 \< A2B 4.83 \< Zhu U-Net
  6.50 dB, the same order as the mean ratings there. On 3D-MARCo, Zhu
  U-Net is +7.4 dB relative to the reference at or above 3 kHz.

**Cardioid decode on Zhu.** Overall, it is not spectrally closer to the
reference than the proposed method (RMS 5.31 vs 4.24 dB). Its errors lie
outside 1-3 kHz: below 1 kHz (RMS 5.77 vs 2.87 dB) and above 3 kHz. In
the 1-3 kHz range, however, it is closer to the reference than the
proposed method on 6 of 6 clips (mean level +2.2 dB).

**Interaural coherence.** All values in this paragraph are for the bands
from 3 kHz up, averaged over bands and clips. The IACC of the reference
recordings is 0.35 on Zhu and 0.37 on 3D-MARCo. For the proposed method
it is 0.91 and 0.80. For Zhu U-Net it is 0.91 and 0.89, and for A2B 0.50
and 0.62. As a mean change per clip on Zhu, the proposed method raises
IACC by +0.56 and Zhu U-Net by +0.56. A2B raises it by +0.15. On
3D-MARCo the changes are +0.43, +0.52 and +0.25, in the same order.

![stimulus_level_difference.png](stimuli/stimulus_level_difference.png)

*Level difference relative to the hidden reference per 1/3-octave band
(mean of both ears). Thin lines: individual clips; thick lines: mean
over the 6 clips of each dataset; grey band: +-2 dB; dotted lines: 1 and
3 kHz. Drawn by stimulus_spectra.py.*

**Relation to the ratings (exploratory).** The table below gives
Spearman correlations (correlations of ranks) between ratings and two
stimulus measures. Each point is the mean rating of one clip in one
condition (clip x condition means). Points that share a clip or
listeners are not independent. The tests are also not corrected for
multiplicity, that is, for running many tests at once. For these reasons
the table is descriptive.[^10]

| Predictor | Conditions | Zhu | 3D-MARCo | Pooled |
|:---|:---|:---|:---|:---|
| Spectral distance (RMS) | All 5 non-reference conditions | -0.68 (p \< 0.001, n 30) | -0.80 (p \< 0.001, n 30) | -0.69 (p \< 0.001, n 60) |
| Spectral distance (RMS) | Without the LP anchor | -0.45 (p = 0.027, n 24) | -0.65 (p \< 0.001, n 24) | -0.45 (p = 0.001, n 48) |
| Spectral distance (RMS) | Within: CRM-v2 | -0.89 (p = 0.033, n 6) | 0.49 (p = 0.356, n 6) |  |
| Spectral distance (RMS) | Within: Zhu U-Net | -0.43 (p = 0.419, n 6) | -0.60 (p = 0.242, n 6) |  |
| Spectral distance (RMS) | Within: A2B | -0.54 (p = 0.297, n 6) | -0.60 (p = 0.242, n 6) |  |
| Spectral distance (RMS) | Within: Cardioid decode | -0.29 (p = 0.600, n 6) | -0.26 (p = 0.658, n 6) |  |
| Spectral distance (RMS) | Within: Anchor: LP 3.5 kHz | -0.77 (p = 0.103, n 6) | -0.77 (p = 0.103, n 6) |  |
| Level \>= 3 kHz | All 5 non-reference conditions | 0.61 (p \< 0.001, n 30) | 0.08 (p = 0.692, n 30) | 0.32 (p = 0.013, n 60) |
| Level \>= 3 kHz | Without the LP anchor | 0.30 (p = 0.160, n 24) | -0.64 (p \< 0.001, n 24) | -0.22 (p = 0.125, n 48) |
| Level \>= 3 kHz | Within: CRM-v2 | 0.89 (p = 0.033, n 6) | -0.26 (p = 0.658, n 6) |  |
| Level \>= 3 kHz | Within: Zhu U-Net | -0.37 (p = 0.497, n 6) | -0.37 (p = 0.497, n 6) |  |
| Level \>= 3 kHz | Within: A2B | 0.60 (p = 0.242, n 6) | 0.20 (p = 0.714, n 6) |  |
| Level \>= 3 kHz | Within: Cardioid decode | -0.81 (p = 0.072, n 6) | 0.03 (p = 1.000, n 6) |  |
| Level \>= 3 kHz | Within: Anchor: LP 3.5 kHz | 0.77 (p = 0.103, n 6) | 0.89 (p = 0.033, n 6) |  |

Spearman correlation of mean rating with stimulus measures (clip x
condition means).

- Across conditions, a larger spectral distance goes with a lower rating
  (rho = -0.68 on Zhu and -0.80 on 3D-MARCo). Without the LP anchor, the
  values are -0.45 and -0.65.
- The paired comparison uses the 6 Zhu clips. For each clip, it takes
  the rating difference between the proposed method and Zhu U-Net, and
  their difference in spectral distance. The correlation between the two
  is rho = -0.83 (exact permutation p = 0.058). With 6 clips, this
  correlation is descriptive.

[^1]: R’s `wilcox.test()` switches to the normal approximation when two
    listener means tie. `scipy.stats.wilcoxon` keeps its exact null
    distribution, which ignores the ties.

[^2]: The latest possible start is the completion time minus the time on
    the rating pages. The minimum gap after the update allows for the
    time the site’s pages could stay cached. The time on the other pages
    is not recorded, so the true start is earlier than this bound.

[^3]: The group difference is experts minus others, in the mean paired
    difference, with a Welch interval.

[^4]: Kenward-Roger df and Holm-adjusted emmeans contrasts are R
    additions to the plan.

[^5]: The Python model was fitted with statsmodels.

[^6]: A boundary p is the likelihood-ratio p-value halved, because the
    tested variance is zero under the null, which is the edge of its
    allowed range.

[^7]: A positive-definite Hessian means the fit reached a proper
    optimum. Phi is the beta precision: higher values mean less spread
    around the mean.

[^8]: This is a likelihood-ratio test on maximum-likelihood (ML) refits.
    The boundary-corrected p is half the naive p; RLRsim is not
    installed.

[^9]: The band levels come from a Welch PSD (power spectral density
    estimate).

[^10]: The p-values are exact permutation p-values for n \<= 8, and use
    a t approximation otherwise.
