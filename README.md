[![DOI](https://img.shields.io/badge/DOI-10.5281%2Fzenodo.24559330-blue.svg)](https://doi.org/10.5281/zenodo.24559330) [![R](https://img.shields.io/badge/R-4.4.1-blue.svg)]() [![lme4](https://img.shields.io/badge/lme4-1.1-blue.svg)]() [![lmerTest](https://img.shields.io/badge/lmerTest-3.1-blue.svg)]() [![glmmTMB](https://img.shields.io/badge/glmmTMB-1.1-blue.svg)]() [![emmeans](https://img.shields.io/badge/emmeans-2.0-blue.svg)]() [![DHARMa](https://img.shields.io/badge/DHARMa-0.4-blue.svg)]() [![Python](https://img.shields.io/badge/Python-3.9-blue.svg)]() [![SciPy](https://img.shields.io/badge/SciPy-1.13-blue.svg)]() [![License: CC BY 4.0](https://img.shields.io/badge/License-CC%20BY%204.0-lightgrey.svg)](https://creativecommons.org/licenses/by/4.0/)

# FOA-to-Binaural Listening Test (JAES) - Supplementary Materials

Supplementary materials for the paper:

***"Perceptual Evaluation of Neural Ambisonics-to-Binaural Renderers, Including a Complex Ratio Mask Model"***  
Bartłomiej Mróz\* · Szymon Zaporowski\* · *Journal of the Audio Engineering Society* [in preparation]  
\* Both authors contributed equally to this work.

Archived on Zenodo: the release used for the paper is v1.0.0, [doi:10.5281/zenodo.24559331](https://doi.org/10.5281/zenodo.24559331); the badge DOI always resolves to the latest version.

The paper extends the AVARIG 2026 paper [*"Complex Ratio Mask Ambisonics-to-Binaural Rendering with Intensity Vector Features and Perceptual Multi-Objective Optimization"*](https://aes.org/publications/elibrary-page/?id=23351)
(Zaporowski & Mróz) with a MUSHRA listening test.
Listeners rated binaural renderings of first-order Ambisonics (FOA) recordings against a recorded binaural reference.

This repository holds the anonymised ratings, questionnaire and headphone-check data, the test configuration, the analysis plan with its Python screening and tests, the R analysis behind every number, table and figure of the listening-test part of the paper, and acoustic measures of the stimuli.

## Documents

| Document | What it is |
|---|---|
| [`results/analysis_report.md`](results/analysis_report.md) | The analysis report: screening, participants, results (mixed model M1 and Wilcoxon tests), per-clip results |
| [`results/analysis_appendix.md`](results/analysis_appendix.md) | The appendix: further checks, expertise split, mixed models, stimulus measures |
| [`data/README.md`](data/README.md) | Codebook: removed information, every column and answer code |
| [`analysis/analysis_plan.md`](analysis/analysis_plan.md) | The analysis plan as fixed before data collection, copied unchanged |
| [`results/screening/report.md`](results/screening/report.md) | Screening and confirmatory tests, written by the screening script with the added rule |
| [`results/screening_as_planned/report.md`](results/screening_as_planned/report.md) | The same with the plan's rules alone |

## Repository Structure

```
.
├── data/
│   ├── ratings.csv                  # One row per rated condition on a page
│   ├── questionnaire.csv            # Closed questionnaire answers (long format)
│   ├── headphone_check.csv          # Headphone check, one row per session
│   ├── sessions.csv                 # Two derived categories per session
│   ├── session_counts.csv           # Counts over all published sessions
│   └── README.md                    # Codebook: removed information, columns and codes
├── configs/listening_test_v4/
│   ├── test.yaml                    # The test as the site ran it: pages, conditions, instructions, questionnaire
│   └── manifest.json                # Stimulus file of every page and condition, with alignment, gain and loudness
├── analysis/
│   ├── analysis_plan.md             # The analysis plan as fixed before data collection (copied unchanged)
│   ├── analyze_results.py           # Screening and confirmatory tests of the analysis plan (copied unchanged)
│   ├── analyze_with_added_rule.py   # The same with the screening rule added to the plan
│   └── stimulus_spectra.py          # Acoustic measures of the stimuli (needs the audio)
├── tools/
│   └── anonymise_sheet_export.py    # Makes data/ from the private export of the results sheet
├── rscripts/
│   ├── 00_paths.R                   # Paths and data label; sourced first
│   ├── 01_data.R                    # Loading, labels, and the Wilcoxon test in R (exact ties)
│   ├── 02_figures.R                 # Figures
│   ├── 03_models.R                  # Mixed models and further listener-mean tests
│   ├── 04_sample.R                  # Screening flow, sample description, reliability, validity
│   └── 06_values.R                  # Value registry and LaTeX macros
├── rdocs/                           # R Markdown sources of the report and appendix
│   └── _common.Rmd                  # Shared setup of both; sources rscripts/00-04
├── results/                         # Outputs, see Outputs
├── plots/                           # Figures: vector PDF (for the paper) and PNG
├── run_all.sh                       # Runs the whole analysis from data/
├── CITATION.cff                     # Citation metadata (also read by GitHub and Zenodo)
├── LICENSE
└── README.md
```

## Data

**Test**: MUSHRA (ITU-R BS.1534-3), online on the participants' own computers and headphones, in a modified [webMUSHRA](https://github.com/audiolabs/webMUSHRA) 1.4.3 ([doi:10.5334/jors.187](https://doi.org/10.5334/jors.187)), test id `foa2bin_v4`, online from 2026-10-22 until 2026-11-23 09:18 CET, when the results endpoint was closed; the sessions were completed from 2026-10-28 to 2026-11-22.  
**Session**: volume setting, headphone check, 2 training pages, 12 test pages in random order, then 2 repeated pages in random order, questionnaire.  
**Clips**: 12 excerpts of 10 s, six from the Zhu et al. dataset and six from 3D-MARCo. In both, the reference is a binaural recording with a Neumann KU100 dummy head, made at the same time as the first-order Ambisonics recording (Zoom H3-VR in Zhu et al., Sennheiser Ambeo in 3D-MARCo).  
**Conditions**: hidden reference, three renderers and two anchors, rated 0 to 100 against the reference.  
**Participants**: 52 sessions published (each counted as one listener), 47 kept after screening, 5 excluded (final data)

`data/` holds every published session; `results/screening/screening.csv` lists which are kept, and why.
Sessions of the earlier pilot version and the researchers' own test runs are not included.
Participant codes become ids `L001`, `L002`, ... in random order, drawn once for the final data; times, technical information and free-text answers are removed; the time on each page is kept, rounded down to whole seconds.
[`data/README.md`](data/README.md) is the codebook.

### Test Configuration and Analysis Plan

`configs/listening_test_v4/test.yaml` (the test the site ran), `manifest.json`, `analysis/analysis_plan.md` and `analysis/analyze_results.py` are copied unchanged from the test-site repository, which is not yet public.[^README-1]

[^README-1]: The plan is `analysis/README.md` of the test-site repository at commit 8300882 (2026-10-22), the name the script uses for it. The script is from commit 2fd4b1b (2026-11-16); the later commits change neither the screening rules nor the tests. Files they name that are not copied: the generator script in the header of `test.yaml`, `simulate_results.py` and the v2 pilot configs.

**Correction to the plan.** The plan, and a comment in its script, describe the Zhu et al. reference as a real head. Zhu et al. recorded it with a Neumann KU100 dummy head (Zhu et al. 2024, Section IV-A), as 3D-MARCo was. Of the three ways in which the plan says 3D-MARCo differs from the training data, the third is therefore the position of the head relative to the microphone (about 26 cm in front of and 51 cm below the Ambeo), not the kind of head. The copied files are left unchanged.

**Deviation from the analysis plan.** One screening rule was added during data collection.
It also excludes a session if its hidden reference is rated below 10 on at least half of its valid test pages, every valid test page counting toward the half.
The rule and its two thresholds were set after the first session that met it, when interim results with the plan's rules, confirmatory tests included, had been computed.
`analysis/analyze_with_added_rule.py` runs `analyze_results.py` unchanged with the rule added (`results/screening/`).
The results as planned are in `results/screening_as_planned/`.
Section 1.1 of `results/analysis_report.md` gives the reason and compares the two.

## Reproducing the Analysis

### Prerequisites

R:

```r
install.packages(c(
  "rmarkdown", "knitr",
  "dplyr", "tidyr", "readr", "tibble",
  "ggplot2", "patchwork", "scales",
  "lme4", "lmerTest",
  "pbkrtest",     # Kenward-Roger tests
  "glmmTMB",      # Beta and ordered beta GLMMs
  "emmeans",      # Estimated marginal means and contrasts
  "DHARMa",       # Simulation-based residual diagnostics
  "performance"   # ICC
))
```

Rendering needs pandoc (bundled with RStudio); PDF figures need cairo (`capabilities("cairo")`).

Python 3:

```bash
pip install numpy scipy pandas statsmodels pyyaml   # screening and confirmatory tests
pip install soundfile                               # only for the acoustic measures (--spectra)
```

Versions used for the committed outputs:

- R 4.4.1: lme4 1.1.38, lmerTest 3.1.3, pbkrtest 0.5.5, glmmTMB 1.1.13, emmeans 2.0.1, DHARMa 0.4.7, performance 0.15.3, ggplot2 4.0.1
- Python 3.9: NumPy 2.0.2, SciPy 1.13.1, pandas 2.3.3, statsmodels 0.14.6, PyYAML 6.0.3, soundfile 0.13.1

### Run the Analysis

```bash
./run_all.sh               # screening, report, figures, tables, LaTeX values
./run_all.sh --spectra     # also the acoustic measures of the stimuli (needs the audio, see Not Included)
```

The script checks the packages, then runs four steps (outputs below):

1. `analysis/analyze_results.py` and `analysis/analyze_with_added_rule.py`
2. Only with `--spectra`: `analysis/stimulus_spectra.py`
3. `rdocs/analysis_report.Rmd` and `rdocs/analysis_appendix.Rmd`, which source `rscripts/00`-`04`
4. `rscripts/06_values.R`

`./run_all.sh --help` lists the settings (interpreters, stimulus folder, private export files).
Model fits are cached in `results/R/03_models_fitted.rds` and HTML previews written to `results/*.html` (neither committed); delete the .rds to refit.
In a git checkout, the screening scripts need `--allow-out-in-git` to write inside the work tree; `run_all.sh` passes it. The guard comes from the test-site repository and is not needed for the anonymised files here.
With the versions above, a re-run reproduces the committed outputs byte for byte, except the PDF figures, which differ in their creation date and the byte offsets after it.

### Outputs

| Path | Made by | Content |
|---|---|---|
| `results/screening/` | `analyze_with_added_rule.py` | The files of the next row for the final kept set, plus `added_rule.csv` (thresholds and the sessions that meet the rule) |
| `results/screening_as_planned/` | `analyze_results.py` | `screening.csv` (one row per session), `scores_long.csv`, `listener_means.csv`, `summary.csv`, `confirmatory.csv`, `confirmatory_strict.csv`, `confirmatory_wired.csv`, `mixed_model.csv`, `report.md`. `externalisation_vs_recording.csv` and `halo.csv` are empty: this test has no such session type |
| `results/R/03_*.csv` | `rscripts/03_models.R` | Mixed models, their random part, per-clip results and further tests |
| `results/R/04_*.csv` | `rscripts/04_sample.R` | Screening flow, deviation comparison, questionnaire, reliability, validity, expertise split |
| `results/stimuli/` | `stimulus_spectra.py` | Level, ILD and IACC differences from the hidden reference, their Spearman correlations with the ratings, and a figure |
| `results/analysis_report.md`, `results/analysis_appendix.md` | `rdocs/*.Rmd` | Report and appendix, with figures linked from `plots/` and `results/stimuli/` |
| `results/latex_values.tex` | `rscripts/06_values.R` | The numbers of the analysis as `\newcommand{\name}{value}` |
| `plots/` | `rscripts/02_figures.R`, `03_models.R` | Figures `01`-`04` as PDF (via `cairo_pdf`) and PNG; `90_diag_*.png` are model diagnostics |

### LaTeX Values

Macro names in `results/latex_values.tex` are camelCase letters: topic, then dataset, comparison or condition, then statistic, as in `\confMarcoPropVsZhuEtAlMedianDiff`.
Datasets are `Zhu` and `Marco`; conditions are `Ref`, `Prop`, `ZhuEtAl`, `AtoB`, `Cardioid` and `LowAnchor`; digits are spelled out (`ZhuThree`).
Signed values come as `\ensuremath{...}`; p-values also carry their relation (`\ensuremath{=0.012}`, `\ensuremath{<0.001}`). Both work in text and in math mode.

| Topics | Content |
|---|---|
| `n`, `excl`, `screen`, `collection`, `player` | Sessions, exclusions, screening limits, collection dates, web player versions |
| `addedRule`, `planned`, `plannedConf` | The added rule, and results with the plan's rules alone |
| `part`, `pct`, `rating`, `hp` | Questionnaire (`partSessions...` count all published sessions), percentages, time on rating pages, headphone check |
| `validity`, `rel`, `fig` | Hidden reference and anchors, repeated pages, figure details |
| `desc`, `conf`, `confStrict`, `confWired`, `confOriginalPlayer`, `cardioid` | Listener means and Wilcoxon tests; `confOriginalPlayer` (and `results/R/03_original_player_tests.csv`): the same tests on sessions that ran the original player, written only when at least one kept session ran the fixed one |
| `mOne`, `mOneDs`, `mThree`, `mTwo`, `mTwoDs`, `betaOr`, `betaPts`, `ordBeta` | Model contrasts |
| `varComp`, `icc`, `sd`, `lrt` | Random part of the models |
| `clip`, `clipHet`, `ceil`, `atobRefZhu`, `position`, `expert` | Per-clip results, ceiling shares, A2B against the reference, page position, expertise split |
| `stim`, `ver` | Stimulus measures and software versions |

## Not Included

- **Stimuli.** The 84 stimulus files (14 clips x 6 conditions, training clips included) are made from two third-party datasets under their own licences: the Zhu et al. dataset (BTPAB, Y. Zhu et al., "End-to-End Paired Ambisonic-Binaural Audio Rendering", IEEE/CAA J. Autom. Sinica 11(2), 2024, [doi:10.1109/JAS.2023.123969](https://doi.org/10.1109/JAS.2023.123969); data CC BY 4.0, [doi:10.5281/zenodo.7212795](https://doi.org/10.5281/zenodo.7212795)) and 3D-MARCo (© 2019 Hyunkook Lee and Dale Johnson, APL, University of Huddersfield, CC BY-NC 3.0 according to its description paper; the Zenodo record lists CC BY 3.0; [doi:10.5281/zenodo.3477602](https://doi.org/10.5281/zenodo.3477602)). `configs/listening_test_v4/manifest.json` lists every file; `--spectra` needs them.
- **Raw results.** The web-test exports and the map from original codes to public ids stay private under the consent form. `tools/anonymise_sheet_export.py` documents what was removed.
- **The web test.** The test site (listening.bmroz.eu) is in the test-site repository, `avarig-listening-test`.

## Citation

If you use this data or analysis code, please cite the main paper:

```
[BibTeX citation will be added upon publication]
```

## License

This work is licensed under a [Creative Commons Attribution 4.0 International License][cc-by].

[![CC BY 4.0][cc-by-image]][cc-by]

[cc-by]: https://creativecommons.org/licenses/by/4.0/
[cc-by-image]: https://i.creativecommons.org/l/by/4.0/88x31.png
[cc-by-shield]: https://img.shields.io/badge/License-CC%20BY%204.0-lightgrey.svg

The recordings of the Zhu et al. dataset and of 3D-MARCo are not included in this repository and are not covered by
this licence.

## Contact

Bartłomiej Mróz · bartlomiej.mroz@pg.edu.pl · Department of Multimedia Systems, Gdańsk University of Technology · [bmroz.eu](https://bmroz.eu)
