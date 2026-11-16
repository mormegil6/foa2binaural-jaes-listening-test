FOA-to-binaural listening test (JAES): analysis report
================

- [Main results](#main-results)
- [1 Data and screening](#1-data-and-screening)
  - [1.1 Deviation from the analysis
    plan](#11-deviation-from-the-analysis-plan)
- [2 Participants](#2-participants)
- [3 Validity and reliability](#3-validity-and-reliability)
- [4 Results](#4-results)
  - [4.1 Descriptive statistics](#41-descriptive-statistics)
  - [4.2 Mixed model M1 (primary
    analysis)](#42-mixed-model-m1-primary-analysis)
  - [4.3 Wilcoxon tests on listener
    means](#43-wilcoxon-tests-on-listener-means)
  - [4.4 Robustness checks (analysis
    plan)](#44-robustness-checks-analysis-plan)
- [5 Per-clip results and the clip dependence on
  Zhu](#5-per-clip-results-and-the-clip-dependence-on-zhu)
- [6 Session information](#6-session-information)

This report analyses the web MUSHRA test foa2bin_v4 for the JAES paper
on FOA-to-binaural rendering (MUSHRA: listeners rate several versions of
a sound against a reference; FOA: first-order Ambisonics). It uses the
public data in `data/` (sessions completed 2026-10-28 to 2026-11-22): 52
complete sessions, of which 47 were kept. These are the final data.

The primary analysis is the linear mixed model M1 (Section 4.2): it
tests the four comparisons of the proposed method with Zhu U-Net and A2B
and, unlike tests on listener means, also generalises over clips.
Wilcoxon signed-rank tests on listener means (Section 4.3) give the same
comparisons for these clips only. The analysis plan
(`analysis/analysis_plan.md`) lists the Wilcoxon tests as confirmatory
and M1 as exploratory; this report leads with M1, and the two give the
same decisions (Section 4.2).

Two Python scripts screen listeners and run the Wilcoxon tests.
`analysis/analyze_results.py` follows the analysis plan.
`analysis/analyze_with_added_rule.py` runs the same code with one
screening rule added (Section 1.1). Every analysis in this report uses
the sessions kept under the added rule. R reproduces the Python numbers
(except that R ties equal listener differences exactly, which changes W
in 1 test; see the table note) and adds the figures, mixed models,
sample description and stimulus analysis.

The public data hold no free-text answers. Rule 4 of the plan flags
free-text answers that mention loudspeakers, spatial audio, surround or
head tracking for a manual check; the authors read them in the private
export. In the final data 2 sessions had such a mention, and neither
described listening over loudspeakers or with spatial processing, so
none was excluded on this ground. Technical details appear only as
counts over all published sessions (browser family, Web Audio sample
rate); the headphone model appears only as a derived note.

# Main results

52 sessions, 47 kept after screening (5 excluded). Primary analysis:
mixed model M1 on the page-level ratings, proposed method minus each
baseline, Kenward-Roger df, Holm-corrected over the 4 contrasts. The
Wilcoxon signed-rank tests on listener means (Holm over 4 tests) reach
the same decision for 4 of 4. With the screening rules of the analysis
plan alone, the Wilcoxon decision is the same for 4 of 4 tests (Section
1.1).

| Dataset | Comparison | M1 estimate \[95% CI\] | M1 p (Holm) | At 0.05 | Listeners | CRM-v2 rated higher | Median difference \[95% CI\] | Wilcoxon p (Holm) |
|:---|:---|:---|:---|:---|---:|:---|:---|:---|
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | +1.1 \[-8.7, 10.9\] | 0.819 | not significant | 47 | 27 of 47 | +1.8 \[-0.5, 5.2\] | 0.431 |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | -38.7 \[-48.5, -28.9\] | 9.2e-08 | significant | 47 | 0 of 47 | -38.3 \[-43.5, -33.5\] | 5.7e-14 |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | +41.1 \[31.3, 50.9\] | 4.2e-08 | significant | 47 | 47 of 47 | +40.3 \[33.0, 45.5\] | 5.7e-14 |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | +16.2 \[6.3, 26.0\] | 0.005 | significant | 47 | 46 of 47 | +13.5 \[8.7, 18.3\] | 1.4e-10 |

Main results. Differences are proposed minus the baseline, in points on
the 0-100 scale. M1: mixed model, generalises over listeners and clips;
median difference and Wilcoxon test: listener means, for these clips.

Listener means per condition are in Section 4.1, the mixed model in
Section 4.2 (details in Appendix A3) and the Wilcoxon tests in Section
4.3.

# 1 Data and screening

Sessions were completed between 2026-10-28 and 2026-11-22. The data hold
52 complete sessions of foa2bin_v4 from 52 participant codes. Screening
excluded 5 sessions and kept 47. Of these, 4 failed the plan’s rules and
1 more failed the added rule (Section 1.1).

Two rules flag listeners without excluding them: the strict limit of
ITU-R BS.1534-3 (the MUSHRA standard) on the hidden reference, the
reference itself presented unlabelled among the versions on a page (9
flagged, dropped in a robustness check) and a mean absolute repeat
difference above 20 points (2 flagged). Counts per reason can exceed the
total because a session can fail more than one rule.

| Stage | Reason | Sessions |
|:---|:---|---:|
| Received | Complete sessions received (researchers’ test runs not counted) | 52 |
| Excluded | Failed the headphone check | 1 |
| Excluded | Spatial audio, virtual surround or head tracking switched on | 1 |
| Excluded | Hidden reference below 90 on more than 20% of the test pages (confusions not counted) | 2 |
| Excluded | Hidden reference below 10 on at least 50% of the test pages, confusions included (rule added to the analysis plan) | 1 |
| Excluded | Excluded in total | 5 |
| Kept | Kept for the analysis | 47 |
| Kept, flagged | Hidden reference below 90 on more than 15% of the test pages, confusions included (strict ITU-R BS.1534-3 limit) | 9 |
| Kept, flagged | Mean \|repeat - original\| above 20 points (repeated pages) | 2 |

Screening flow (sessions completed 2026-10-28 to 2026-11-22).

## 1.1 Deviation from the analysis plan

**Added rule.** A session is excluded if its hidden reference is rated
below 10 on at least 50% of its original test pages (training pages and
repeats not counted). Unlike rule 2 of the plan, it counts confusions:
pages on which another version was rated 90 or more.[^1]

**Reason.** Rule 2 excludes a session whose hidden reference is below 90
on more than 20% of its test pages, confusions not counted. The plan
leaves confusions out because a version can sound almost identical to
the reference, as A2B can on the Zhu clips. A hidden reference rated
near 0 is a different case: every page told listeners to rate it 100,
yet the confusion clause would still keep such a session.

**When.** The rule and its two thresholds were set during data
collection, after the first session that met it. Interim results with
the plan’s rules, the tests included, had already been computed. Results
with the plan’s rules alone are therefore reported next to the final
ones.

**Effect.** Sessions that meet the rule: 1. The plan’s rules keep 1 of
them, so the analysis keeps 47 listeners instead of 48. The strict
BS.1534-3 and wired-headphone robustness checks use the plan’s
definitions on the final kept set.

The table compares the Wilcoxon tests with and without the added rule.
The decision at 0.05 is the same for 4 of 4 tests.

| Dataset | Comparison | n (planned / final) | Median diff. (planned / final) | W (planned / final) | p (planned / final) | p (Holm, planned / final) | Same decision |
|:---|:---|:---|:---|:---|:---|:---|:---|
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | 48 / 47 | +2.1 / +1.8 | 472.5 / 468.5 | 0.333 / 0.431 | 0.333 / 0.431 | yes |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | 48 / 47 | -38.2 / -38.3 | 1 / 0 | 1.4e-14 / 1.4e-14 | 4.3e-14 / 5.7e-14 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | 48 / 47 | +39.8 / +40.3 | 0 / 0 | 7.1e-15 / 1.4e-14 | 2.8e-14 / 5.7e-14 | yes |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | 48 / 47 | +13.2 / +13.5 | 54.5 / 36 | 4.1e-10 / 7.1e-11 | 8.2e-10 / 1.4e-10 | yes |

Wilcoxon tests with the screening rules of the analysis plan (planned)
and with the added rule (final). The Python output has W = 55 for
3D-MARCo, CRM-v2 vs A2B (planned). The scripts hold listener means as
floating-point numbers, so two listeners whose differences are the same
size can get separate ranks when the values differ in the last digits.
Here they are tied; p does not change.

# 2 Participants

| Characteristic | Summary |
|:---|:---|
| Listeners (kept) | 47 |
| Age (years) | 18-24: 13 (28%); 25-34: 21 (45%); 35-44: 8 (17%); 45-54: 2 (4%); 55+: 2 (4%); Prefer not to say: 1 (2%) |
| Known hearing impairment (self-reported) | No: 40 (85%); Yes: 2 (4%); Not sure: 4 (9%); Prefer not to say: 1 (2%) |
| Music experience | None: 9 (19%); Hobby: 17 (36%); Music education: 14 (30%); Professional: 7 (15%) |
| Audio engineering experience | None: 11 (23%); Hobby: 9 (19%); Student: 11 (23%); Professional / research: 16 (34%) |
| Spatial / binaural audio experience | None: 10 (21%); Occasional: 23 (49%); Regular: 14 (30%) |
| Previous listening tests | 0: 13 (28%); 1-3: 20 (43%); 4+: 14 (30%) |
| Headphone type | Circumaural, closed: 14 (30%); Circumaural, open: 11 (23%); Supra-aural: 6 (13%); Bluetooth (over/on-ear): 8 (17%); Bluetooth in-ear: 6 (13%); Other: 2 (4%) |
| Headphone connection | Wired (circumaural, supra-aural or in-ear): 31 (66%); Bluetooth: 14 (30%); Other: 2 (4%) |
| Spatial audio / head tracking during the test | Off: 47 (100%) |
| Listening environment | Quiet room: 41 (87%); Some noise: 6 (13%) |
| Audio sample rate (Web Audio context; all 52 published sessions) | 44.1 kHz: 8 (15%); 48 kHz: 43 (83%); 88.2 kHz: 1 (2%) |
| Browser (self-reported, family; all 52 published sessions) | Chrome / Chromium-based: 29 (56%); Firefox-based: 14 (27%); Safari: 6 (12%); Browser not named: 3 (6%) |
| Time on the rating pages (min) | median 23.1 (IQR 16.7-30.8, range 9.4-135.1) |

Kept listeners (N = 47), self-reported in the questionnaire; the sample
rate and browser rows count all 52 published sessions. Time on the
rating pages includes training and repeated pages.

Questionnaire caveats:

- Headphones: 4 of the 31 kept listeners who chose a wired headphone
  type named a model that is Bluetooth-only or mainly Bluetooth (also
  plays over a cable, so the answer may still be right: 4;
  Bluetooth-only: 0; unclear: 0). Wired answers without a model: 2. The
  wired robustness subset of the analysis plan (a wired type and spatial
  processing off; confirmatory_wired.csv) has 31 listeners and includes
  4 of these; without them it would have 27 listeners.
- Browser and sample rate: counts over all 52 published sessions, not
  over the kept listeners (the public data hold them only as counts).
  The browser is derived from a free-text answer, so only the family is
  reliable; sessions that named no browser: 3.
- Time on the rating pages (rating_min) includes the training and
  repeated pages; there is no total session time in the data.

# 3 Validity and reliability

**Hidden reference.** The kept listeners rated the hidden reference 90
or higher on 524 of 564 test pages (92.9%; Zhu 92.9%, 3D-MARCo 92.9%),
median 100.0. Of the 40 pages below 90, 34 were *confusions* (another
version rated 90 or higher). Plan rule 2 does not count these as misses;
the strict BS.1534-3 rule does.

**Low anchor.** The low anchor (the reference low-pass filtered at 3.5
kHz) had page-level medians of 27.0 (Zhu) and 30.0 (3D-MARCo), against
100.0 for the hidden reference.

| Dataset | Test pages | Ref. \>= 90 | Ref. median \[IQR\] | Confusions | LP anchor, page median \[IQR\] | LP anchor, median of listener means |
|:---|---:|:---|:---|---:|:---|----|
| Both datasets | 564 | 524 (92.9%) | 100.0 \[100.0, 100.0\] | 34 | 29.5 \[14.0, 48.2\] | 33.2 |
| Zhu et al. (H3-VR + KU100) | 282 | 262 (92.9%) | 100.0 \[100.0, 100.0\] | 18 | 27.0 \[14.0, 49.8\] | 33.0 |
| 3D-MARCo (Ambeo + KU100) | 282 | 262 (92.9%) | 100.0 \[100.0, 100.0\] | 16 | 30.0 \[15.0, 46.8\] | 34.0 |

Hidden reference and low-pass anchor on the test pages of the kept
listeners (repeats not included).

**Repeated pages.** Two pages were presented twice: Zhu 002 (Zhu) and
Quartet (3D-MARCo). Listeners gave a median of 10 rating pairs. The
per-listener mean absolute difference between the two presentations had
a median of 13.0 points (interquartile range, IQR, 9.9 to 15.6), with 2
listeners above 20 points. The second presentation was rated 2.4 points
lower on average. Condition means correlate across presentations at r =
0.99; the per-listener r has a median of 0.79 (IQR 0.73 to 0.89).[^2]

| Measure | Value |
|:---|:---|
| Listeners with repeated pages | 47 |
| Listeners with both repeated pages | 47 |
| Rating pairs per listener (non-reference conditions), median | 10 |
| Mean \|repeat - original\| per listener (points): median | 13.00 |
| Mean \|repeat - original\| per listener (points): lower quartile | 9.85 |
| Mean \|repeat - original\| per listener (points): upper quartile | 15.60 |
| Mean \|repeat - original\| per listener (points): minimum | 6.40 |
| Mean \|repeat - original\| per listener (points): maximum | 22.90 |
| Listeners with mean \|repeat - original\| above 20 points | 2 |
| Mean signed difference repeat - original (points), mean over listeners | -2.35 |
| Pearson r, original vs repeat means over listeners (10 page x condition cells) | 0.99 |
| Per-listener Pearson r: median | 0.79 |
| Per-listener Pearson r: lower quartile | 0.73 |
| Per-listener Pearson r: upper quartile | 0.89 |
| Per-listener Pearson r: minimum | 0.24 |
| Listeners with undefined r (no variation in their ratings) | 0 |

Test-retest reliability on the repeated pages, hidden reference
excluded.

![04_reliability_repeats.png](../plots/04_reliability_repeats.png)

*Test-retest reliability on the repeated pages (Zhu 002, Quartet). Left:
rating on the original page against the rating on its repetition, one
point per listener and condition; dashed line: identical ratings. Right:
mean absolute difference between the two presentations per listener
(over 10 rating pairs each, hidden reference excluded; N = 47); dashed
line: median.*

# 4 Results

## 4.1 Descriptive statistics

The table and Fig. 1 show listener means over the 6 test pages of each
dataset (N = 47). Conditions ordered by mean:

- **Zhu:** Hidden reference 97.4 \> A2B 92.2 \> Cardioid decode 71.9 \>
  CRM-v2 53.5 \> Zhu U-Net 52.4 \> Anchor: LP 3.5 kHz 32.3.

- **3D-MARCo:** Hidden reference 98.0 \> CRM-v2 79.5 \> Cardioid decode
  72.0 \> A2B 63.4 \> Zhu U-Net 38.4 \> Anchor: LP 3.5 kHz 32.8.

  | Dataset | Condition | Median | IQR | Mean | 95% CI (t) | 95% CI (bootstrap) |
  |:---|:---|---:|:---|---:|:---|:---|
  | Zhu et al. (H3-VR + KU100) | Hidden reference | 99.0 | 96.9 to 100.0 | 97.4 | \[96.3, 98.5\] | \[96.3, 98.4\] |
  | Zhu et al. (H3-VR + KU100) | CRM-v2 | 54.2 | 43.7 to 64.0 | 53.5 | \[49.3, 57.7\] | \[49.5, 57.6\] |
  | Zhu et al. (H3-VR + KU100) | Zhu U-Net | 51.2 | 44.4 to 67.5 | 52.4 | \[46.6, 58.2\] | \[46.7, 58.0\] |
  | Zhu et al. (H3-VR + KU100) | A2B | 93.5 | 89.7 to 97.2 | 92.2 | \[90.2, 94.2\] | \[90.2, 94.1\] |
  | Zhu et al. (H3-VR + KU100) | Cardioid decode | 74.7 | 64.2 to 81.4 | 71.9 | \[67.6, 76.2\] | \[67.6, 76.0\] |
  | Zhu et al. (H3-VR + KU100) | Anchor: LP 3.5 kHz | 33.0 | 18.8 to 43.9 | 32.3 | \[27.1, 37.5\] | \[27.3, 37.4\] |
  | 3D-MARCo (Ambeo + KU100) | Hidden reference | 99.5 | 97.8 to 100.0 | 98.0 | \[96.8, 99.3\] | \[96.6, 99.0\] |
  | 3D-MARCo (Ambeo + KU100) | CRM-v2 | 81.8 | 74.4 to 86.7 | 79.5 | \[76.1, 82.9\] | \[76.0, 82.6\] |
  | 3D-MARCo (Ambeo + KU100) | Zhu U-Net | 39.2 | 27.1 to 50.2 | 38.4 | \[33.3, 43.5\] | \[33.4, 43.2\] |
  | 3D-MARCo (Ambeo + KU100) | A2B | 69.2 | 52.1 to 75.2 | 63.4 | \[58.6, 68.1\] | \[58.7, 67.9\] |
  | 3D-MARCo (Ambeo + KU100) | Cardioid decode | 75.0 | 63.9 to 80.8 | 72.0 | \[67.7, 76.3\] | \[67.6, 76.1\] |
  | 3D-MARCo (Ambeo + KU100) | Anchor: LP 3.5 kHz | 34.0 | 19.2 to 44.9 | 32.8 | \[26.9, 38.6\] | \[27.3, 38.4\] |

  Listener means per dataset and condition (N = 47). The t-based CI over
  listeners follows BS.1534-3 and is the one in the figures. The
  analysis plan specified the percentile bootstrap CI (10 000 resamples
  of listeners, Python summary.csv); the two differ by at most 0.4
  points, for the low anchor on 3D-MARCo.

![01_mushra_by_dataset.png](../plots/01_mushra_by_dataset.png)

*Overall quality per dataset. Each listener’s ratings were first
averaged over the 6 test pages of a dataset (N = 47 listeners). Boxes:
median and interquartile range of these listener means, whiskers to 1.5
times the interquartile range; small points: individual listeners; white
circle and bar beside each box: mean and 95% confidence interval (t
distribution, over listeners).*

## 4.2 Mixed model M1 (primary analysis)

M1 models the page-level ratings of the three systems: score ~ system x
dataset, with crossed random intercepts for listener, listener x system,
clip and clip x system (REML). Each contrast compares the proposed
method with one baseline within one dataset (estimated marginal means,
Kenward-Roger df, Holm correction over 4 contrasts). Because of the clip
x system term, the intervals cover the variation between clips, so they
are wider than intervals over listener means alone. The random part,
sensitivity models and bounded-scale checks are in Appendix A3.

| Dataset | Comparison | Estimate | 95% CI | df (KR) | t | p (Holm) | At 0.05 | Wilcoxon p (Holm) |
|:---|:---|---:|:---|---:|---:|:---|:---|:---|
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | 1.1 | \[-8.7, 10.9\] | 23.0 | 0.2 | 0.819 | not significant | 0.431 |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | -38.7 | \[-48.5, -28.9\] | 23.0 | -8.2 | 9.2e-08 | significant | 5.7e-14 |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | 41.1 | \[31.3, 50.9\] | 23.0 | 8.7 | 4.2e-08 | significant | 5.7e-14 |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | 16.2 | \[6.3, 26.0\] | 23.0 | 3.4 | 0.005 | significant | 1.4e-10 |

M1 contrasts, proposed minus baseline within each dataset
(03_M1_contrasts.csv).

The M1 decision at 0.05 is the same as that of the Wilcoxon test
(Section 4.3) for 4 of 4 comparisons. The M1 intervals are 2.3 to 3.0
times as wide as the bootstrap intervals of the mean differences over
listeners.

## 4.3 Wilcoxon tests on listener means

Each test compares the proposed method with one baseline within one
dataset, using a two-sided paired Wilcoxon signed-rank test on listener
means and Holm correction over 4 tests. Effect sizes: median paired
difference (distribution-free 95% CI), mean difference (bootstrap CI)
and matched-pairs rank-biserial r (-1 to 1).

| Dataset | Comparison | n | Median diff. | Mean diff. \[95% bootstrap CI\] | Rank-biserial r | W | p | p (Holm) |
|:---|:---|---:|---:|:---|----|---:|:---|:---|
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | 47 | 1.8 | +1.1 \[-3.0, 5.2\] | 0.13 | 468.5 | 0.431 | 0.431 |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | 47 | -38.3 | -38.7 \[-42.0, -35.4\] | -1.00 | 0 | 1.4e-14 | 5.7e-14 |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | 47 | 40.3 | +41.1 \[37.0, 45.4\] | 1.00 | 0 | 1.4e-14 | 5.7e-14 |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | 47 | 13.5 | +16.2 \[12.4, 20.0\] | 0.94 | 36 | 7.1e-11 | 1.4e-10 |

Wilcoxon tests on listener means, all kept listeners (confirmatory.csv).

- **Zhu, CRM-v2 vs Zhu U-Net.** Median paired difference +1.8 points
  (95% CI \[-0.5, 5.2\]), mean +1.1 \[-3.0, 5.2\]. 27 of 47 listeners
  rated the proposed method higher, 19 lower, 1 tied; rank-biserial r =
  0.13, W = 468.5, p_Holm = 0.431: not significant at 0.05.
- **Zhu, CRM-v2 vs A2B.** Median paired difference -38.3 points (95% CI
  \[-43.5, -33.5\]), mean -38.7 \[-42.0, -35.4\]. 0 of 47 listeners
  rated the proposed method higher, 47 lower; rank-biserial r = -1.00, W
  = 0, p_Holm \< 0.001: significant at 0.05.
- **3D-MARCo, CRM-v2 vs Zhu U-Net.** Median paired difference +40.3
  points (95% CI \[33.0, 45.5\]), mean +41.1 \[37.0, 45.4\]. 47 of 47
  listeners rated the proposed method higher, 0 lower; rank-biserial r =
  1.00, W = 0, p_Holm \< 0.001: significant at 0.05.
- **3D-MARCo, CRM-v2 vs A2B.** Median paired difference +13.5 points
  (95% CI \[8.7, 18.3\]), mean +16.2 \[12.4, 20.0\]. 46 of 47 listeners
  rated the proposed method higher, 1 lower; rank-biserial r = 0.94, W =
  36, p_Holm \< 0.001: significant at 0.05.

![03_paired_differences.png](../plots/03_paired_differences.png)

*Paired differences per listener between the proposed method and each
comparison condition, computed from the listener means per dataset (N =
47). Positive values favour the proposed method. Small points:
individual listeners; white circle and bar: median and its
distribution-free 95% confidence interval (order statistics); numbers at
the top: listeners with a positive and a negative difference (the rest
are ties). The comparisons with Zhu U-Net and A2B are the four main
comparisons (mixed model M1 and Wilcoxon signed-rank tests, Holm
correction); the comparison with Cardioid decode is exploratory.*

## 4.4 Robustness checks (analysis plan)

Each check reruns the Wilcoxon tests on a subset of the kept listeners.

- **Strict BS.1534-3 hidden-reference rule** (9 flagged listeners
  removed, n = 38): 4 of 4 tests reach the same decision at 0.05 as the
  main analysis. Median differences change by at most 3.2 points. CRM-v2
  vs Zhu U-Net on Zhu stays not significant (p_Holm = 0.277).

- **Wired headphones, spatial processing off** (n = 31): 4 of 4 tests
  reach the same decision. Median differences change by at most 3.7
  points. CRM-v2 vs Zhu U-Net on Zhu: p_Holm = 0.125. In this subset, 4
  listeners named a mainly Bluetooth headphone model that also plays
  over a cable (see Participants), so these wired answers cannot be
  confirmed.

  | Dataset | Comparison | n | Median diff. | Mean diff. \[95% bootstrap CI\] | Rank-biserial r | W | p | p (Holm) |
  |:---|:---|---:|---:|:---|----|---:|:---|:---|
  | Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | 38 | 2.4 | +2.4 \[-2.0, 6.9\] | 0.20 | 279.5 | 0.277 | 0.277 |
  | Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | 38 | -35.1 | -37.7 \[-41.6, -33.9\] | -1.00 | 0 | 7.3e-12 | 2.9e-11 |
  | 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | 38 | 40.8 | +41.7 \[37.2, 46.4\] | 1.00 | 0 | 7.3e-12 | 2.9e-11 |
  | 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | 38 | 13.2 | +15.8 \[12.7, 19.0\] | 1.00 | 0 | 7.3e-12 | 2.9e-11 |

  Robustness: strict BS.1534-3 hidden-reference rule
  (confirmatory_strict.csv).

  | Dataset | Comparison | n | Median diff. | Mean diff. \[95% bootstrap CI\] | Rank-biserial r | W | p | p (Holm) |
  |:---|:---|---:|---:|:---|----|---:|:---|:---|
  | Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | 31 | 2.7 | +3.7 \[-1.3, 8.7\] | 0.32 | 169 | 0.125 | 0.125 |
  | Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | 31 | -38.3 | -39.9 \[-44.3, -35.6\] | -1.00 | 0 | 9.3e-10 | 3.7e-09 |
  | 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | 31 | 43.2 | +43.9 \[38.8, 49.1\] | 1.00 | 0 | 9.3e-10 | 3.7e-09 |
  | 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | 31 | 17.2 | +17.6 \[12.7, 22.4\] | 0.91 | 23 | 6.0e-07 | 1.2e-06 |

  Robustness: wired headphones and spatial processing off
  (confirmatory_wired.csv).

# 5 Per-clip results and the clip dependence on Zhu

![02_mushra_by_clip.png](../plots/02_mushra_by_clip.png)

*Overall quality per clip: mean and 95% confidence interval (t
distribution) over N = 47 listeners, who rated every clip once. Repeated
pages are not included. Some t-based upper limits of the hidden
reference exceed 100, the end of the scale.*

**Zhu, CRM-v2 vs Zhu U-Net.** The difference changes between clips.[^3]
Per clip (paired t-test, Holm over the 6 clips), the proposed method is
clearly higher on Zhu 003 (+29.0 \[21.9, 36.1\]) and clearly lower on
Zhu 006 (-16.8 \[-23.8, -9.9\]). The other 4 clips show no clear
difference. The largest difference, on Zhu 003 (+29.0 points), carries
the positive mean of +1.1: over the other 5 clips the raw mean
difference is -4.5 points.

**3D-MARCo.** The proposed method is above Zhu U-Net on 6 of 6 clips and
above A2B on 6 of 6. Against the cardioid decode, the difference ranges
from -1.8 to +15.5 points (Friedman p \< 0.001). It is clearly positive
on 4 of 6 clips and not clearly different from zero on 2 (A cappella and
Piano).

| Dataset | Clip | Hidden reference | CRM-v2 | Zhu U-Net | A2B | Cardioid decode | Anchor: LP 3.5 kHz |
|:---|:---|---:|---:|---:|---:|---:|---:|
| Zhu et al. (H3-VR + KU100) | Zhu 001 | 98.9 | 43.4 | 46.7 | 89.1 | 68.6 | 32.4 |
| Zhu et al. (H3-VR + KU100) | Zhu 002 | 95.4 | 75.7 | 70.7 | 90.3 | 74.1 | 43.2 |
| Zhu et al. (H3-VR + KU100) | Zhu 003 | 98.2 | 74.9 | 45.9 | 96.3 | 82.2 | 49.1 |
| Zhu et al. (H3-VR + KU100) | Zhu 004 | 98.0 | 46.1 | 47.3 | 92.7 | 70.4 | 23.0 |
| Zhu et al. (H3-VR + KU100) | Zhu 005 | 96.1 | 43.8 | 49.9 | 92.8 | 67.8 | 21.0 |
| Zhu et al. (H3-VR + KU100) | Zhu 006 | 97.7 | 37.3 | 54.1 | 92.2 | 68.6 | 25.3 |
| 3D-MARCo (Ambeo + KU100) | Quartet | 98.3 | 82.6 | 36.5 | 70.9 | 70.8 | 26.4 |
| 3D-MARCo (Ambeo + KU100) | Trio | 97.9 | 79.5 | 33.5 | 69.3 | 74.6 | 33.0 |
| 3D-MARCo (Ambeo + KU100) | Piano | 97.9 | 80.8 | 38.4 | 62.1 | 80.0 | 35.3 |
| 3D-MARCo (Ambeo + KU100) | A cappella | 99.1 | 66.8 | 32.6 | 53.1 | 68.6 | 25.4 |
| 3D-MARCo (Ambeo + KU100) | Speech −60° | 98.0 | 77.8 | 43.4 | 56.8 | 64.3 | 30.6 |
| 3D-MARCo (Ambeo + KU100) | Conga −30° | 96.9 | 89.5 | 45.9 | 67.8 | 74.0 | 45.9 |

Mean rating per clip and condition (N = 47 listeners).

| Dataset | Clip | vs Zhu U-Net | vs A2B | vs Cardioid decode |
|:---|:---|:---|:---|:---|
| Zhu et al. (H3-VR + KU100) | Zhu 001 | -3.3 \[-10.6, 4.1\] (M1 -2.9; 21/26) | -45.6 \[-52.5, -38.8\]\* (M1 -45.0; 1/46) | -25.2 \[-31.8, -18.6\]\* (4/42) |
| Zhu et al. (H3-VR + KU100) | Zhu 002 | +5.0 \[-1.0, 11.0\] (M1 +4.6; 27/16) | -14.6 \[-19.2, -10.0\]\* (M1 -16.8; 5/38) | +1.6 \[-3.5, 6.7\] (28/16) |
| Zhu et al. (H3-VR + KU100) | Zhu 003 | +29.0 \[21.9, 36.1\]\* (M1 +26.6; 41/5) | -21.4 \[-26.9, -15.8\]\* (M1 -22.9; 1/42) | -7.3 \[-13.0, -1.5\]\* (16/29) |
| Zhu et al. (H3-VR + KU100) | Zhu 004 | -1.2 \[-8.4, 6.0\] (M1 -1.0; 20/24) | -46.6 \[-53.8, -39.3\]\* (M1 -45.9; 2/45) | -24.3 \[-33.2, -15.4\]\* (8/38) |
| Zhu et al. (H3-VR + KU100) | Zhu 005 | -6.1 \[-14.2, 1.9\] (M1 -5.5; 21/24) | -49.0 \[-55.5, -42.5\]\* (M1 -48.1; 0/47) | -24.0 \[-31.3, -16.7\]\* (6/40) |
| Zhu et al. (H3-VR + KU100) | Zhu 006 | -16.8 \[-23.8, -9.9\]\* (M1 -15.2; 12/35) | -54.9 \[-61.1, -48.7\]\* (M1 -53.5; 1/46) | -31.3 \[-37.8, -24.8\]\* (3/44) |
| 3D-MARCo (Ambeo + KU100) | Quartet | +46.1 \[38.0, 54.2\]\* (M1 +45.7; 46/1) | +11.7 \[5.5, 17.9\]\* (M1 +12.1; 34/9) | +11.9 \[7.1, 16.7\]\* (35/10) |
| 3D-MARCo (Ambeo + KU100) | Trio | +46.0 \[38.7, 53.3\]\* (M1 +45.6; 46/1) | +10.2 \[4.7, 15.7\]\* (M1 +10.7; 30/12) | +4.9 \[1.1, 8.7\]\* (28/14) |
| 3D-MARCo (Ambeo + KU100) | Piano | +42.4 \[35.4, 49.5\]\* (M1 +42.3; 46/1) | +18.7 \[11.5, 25.9\]\* (M1 +18.5; 38/8) | +0.9 \[-3.2, 4.9\] (24/19) |
| 3D-MARCo (Ambeo + KU100) | A cappella | +34.2 \[28.0, 40.4\]\* (M1 +34.8; 45/1) | +13.7 \[6.7, 20.7\]\* (M1 +13.9; 36/11) | -1.8 \[-8.3, 4.7\] (23/21) |
| 3D-MARCo (Ambeo + KU100) | Speech −60° | +34.4 \[28.6, 40.2\]\* (M1 +35.0; 46/1) | +21.0 \[15.5, 26.5\]\* (M1 +20.6; 40/7) | +13.5 \[7.8, 19.3\]\* (38/7) |
| 3D-MARCo (Ambeo + KU100) | Conga −30° | +43.6 \[37.2, 50.1\]\* (M1 +43.4; 47/0) | +21.7 \[15.8, 27.6\]\* (M1 +21.2; 38/8) | +15.5 \[10.0, 20.9\]\* (36/5) |

CRM-v2 minus comparison per clip: raw mean over listeners with an
unadjusted paired t 95% CI; \* Holm-adjusted p \< 0.05 over the 6 clips
of the dataset. In brackets: M1 clip-level estimate (shrunk toward the
dataset mean; not available for the cardioid decode, which is not in M1)
and the listeners rating the proposed method higher / lower.

| Dataset | Comparison | Listeners | Clips | Friedman chi2 | df | p |
|:---|:---|---:|---:|---:|---:|:---|
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs A2B | 47 | 6 | 101.3 | 5 | 2.8e-20 |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs A2B | 47 | 6 | 11.1 | 5 | 0.049 |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Cardioid decode | 47 | 6 | 62.4 | 5 | 3.9e-12 |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Cardioid decode | 47 | 6 | 39.5 | 5 | 1.9e-07 |
| Zhu et al. (H3-VR + KU100) | CRM-v2 vs Zhu U-Net | 47 | 6 | 75.7 | 5 | 6.5e-15 |
| 3D-MARCo (Ambeo + KU100) | CRM-v2 vs Zhu U-Net | 47 | 6 | 10.8 | 5 | 0.056 |

Does the difference change between clips? Friedman test of the
page-level differences (blocks = listeners).

# 6 Session information

| Package     | Version |
|:------------|:--------|
| R           | 4.4.1   |
| lme4        | 1.1.38  |
| lmerTest    | 3.1.3   |
| pbkrtest    | 0.5.5   |
| emmeans     | 2.0.1   |
| glmmTMB     | 1.1.13  |
| DHARMa      | 0.4.7   |
| performance | 0.15.3  |
| ggplot2     | 4.0.1   |
| patchwork   | 1.3.2   |
| dplyr       | 1.1.4   |
| tidyr       | 1.3.2   |
| readr       | 2.1.6   |
| knitr       | 1.51    |
| rmarkdown   | 2.30    |

Software used for this report (the model fits are cached in
results/R/03_models_fitted.rds).

[^1]: The thresholds are set in `analysis/analyze_with_added_rule.py`.

[^2]: Per screening rule 6, this paragraph and Fig. 4 (right) exclude
    the hidden reference. Including it, the median per-listener
    difference is 11.2 points (the reference sits at 100 both times).

[^3]: Rank-based Friedman test of the page-level differences (proposed
    minus comparison on each test page) over the 6 clips, listeners as
    blocks: chi2(5) = 75.7, p \< 0.001. The clip x system
    likelihood-ratio test of M1, the analysis plan’s mixed model, is in
    Appendix A3 (`analysis_appendix.md`).
