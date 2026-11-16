#!/usr/bin/env bash
# Run the whole analysis from the public data in data/.
#
#   ./run_all.sh [--spectra]
#
# Steps
#   0. Optional: remake data/ from the private export of the results sheet (tools/anonymise_sheet_export.py).
#      Runs only when these environment variables are set (all four, or none):
#        PRIVATE_RATINGS_CSV      CSV export of the 'ratings' tab
#        PRIVATE_PARTICIPANT_CSV  CSV export of the 'participant' tab
#        PRIVATE_HEADPHONE_CSV    CSV export of the 'headphone_check' tab
#        PRIVATE_ID_MAP           the private map of session ids to public ids (outside the repository; make the
#                                 first one with tools/anonymise_sheet_export.py --new-id-map)
#   1. The screening and tests of the analysis plan, as planned: analysis/analyze_results.py on data/
#      -> results/screening_as_planned/. Then the same with the screening rule added to the plan (a documented
#      deviation, see analysis/analyze_with_added_rule.py) -> results/screening/, the input of the main analysis.
#   2. Only with --spectra: the acoustic measures of the stimuli, analysis/stimulus_spectra.py -> results/stimuli/.
#      The audio is not in this repository: set STIMULI_DIR to the folder that holds it as audio/<name>.wav
#      (configs/listening_test_v4 of the test site's repository). Without --spectra, the files already in
#      results/stimuli/ are used.
#   3. The report: rdocs/analysis_report.Rmd -> results/analysis_report.md, and its appendix:
#      rdocs/analysis_appendix.Rmd -> results/analysis_appendix.md. Both source rscripts/00-04 (through
#      rdocs/_common.Rmd): figures in plots/, tables and the model cache in results/R/.
#   4. The LaTeX values: rscripts/06_values.R -> results/latex_values.tex.
#
# Programs: PYTHON (default: python3) with numpy, scipy, pandas, statsmodels and pyyaml (soundfile too for --spectra);
# RSCRIPT (default: Rscript) with the R packages listed in README.md. Both are checked before step 0.
set -euo pipefail

cd "$(dirname "$0")"
PYTHON="${PYTHON:-python3}"
RSCRIPT="${RSCRIPT:-Rscript}"

spectra=0
for arg in "$@"; do
  case "$arg" in
    --spectra) spectra=1 ;;
    -h|--help) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit 0 ;;
    *) echo "unknown option: $arg (see ./run_all.sh --help)" >&2; exit 2 ;;
  esac
done

# ---- check the programs and settings before anything is written
if (( spectra )); then
  if [[ -z "${STIMULI_DIR:-}" ]]; then
    echo "--spectra needs STIMULI_DIR (the folder that holds the stimuli as audio/<name>.wav)" >&2
    exit 2
  elif [[ ! -d "$STIMULI_DIR/audio" ]]; then
    echo "STIMULI_DIR=$STIMULI_DIR has no audio/ folder (see ./run_all.sh --help)" >&2
    exit 2
  fi
fi
py_modules="numpy, scipy, pandas, statsmodels, yaml"
(( spectra )) && py_modules="$py_modules, soundfile"
if ! command -v "$PYTHON" > /dev/null || ! "$PYTHON" -I -c "import $py_modules" 2> /dev/null; then
  echo "PYTHON=$PYTHON is missing or lacks one of: ${py_modules/yaml/pyyaml}; install them or set PYTHON" >&2
  exit 2
fi
r_packages='c("rmarkdown", "knitr", "dplyr", "tidyr", "readr", "tibble", "ggplot2", "patchwork", "scales", "lme4",
  "lmerTest", "pbkrtest", "glmmTMB", "emmeans", "DHARMa", "performance")'
if ! command -v "$RSCRIPT" > /dev/null; then
  echo "RSCRIPT=$RSCRIPT not found; install R or set RSCRIPT" >&2
  exit 2
fi
"$RSCRIPT" -e "p <- $r_packages
  m <- p[!vapply(p, function(x) suppressWarnings(requireNamespace(x, quietly = TRUE)), TRUE)]
  if (length(m)) { message('R lacks the packages: ', paste(m, collapse = ', ')); quit(status = 2) }" || {
  echo "install the R packages listed in README.md, or set RSCRIPT" >&2
  exit 2
}

private_vars=(PRIVATE_RATINGS_CSV PRIVATE_PARTICIPANT_CSV PRIVATE_HEADPHONE_CSV PRIVATE_ID_MAP)
n_set=0
for v in "${private_vars[@]}"; do [[ -n "${!v:-}" ]] && n_set=$((n_set + 1)); done
if (( n_set == ${#private_vars[@]} )); then
  echo "== 0. anonymise the private export into data/"
  "$PYTHON" -I tools/anonymise_sheet_export.py --ratings "$PRIVATE_RATINGS_CSV" \
    --participant "$PRIVATE_PARTICIPANT_CSV" --headphone "$PRIVATE_HEADPHONE_CSV" \
    --id-map "$PRIVATE_ID_MAP" --out data
elif (( n_set > 0 )); then
  echo "set all of ${private_vars[*]} to remake data/, or none of them" >&2
  exit 2
fi

inputs=(--ratings-csv data/ratings.csv --participant-csv data/questionnaire.csv --headphone-csv data/headphone_check.csv)
echo "== 1a. screening and tests as planned -> results/screening_as_planned/"
"$PYTHON" -I analysis/analyze_results.py "${inputs[@]}" --out results/screening_as_planned --allow-out-in-git
echo "== 1b. screening with the added rule, and tests -> results/screening/"
"$PYTHON" -I analysis/analyze_with_added_rule.py "${inputs[@]}" --out results/screening --allow-out-in-git

if (( spectra )); then
  echo "== 2. stimulus measures -> results/stimuli/"
  "$PYTHON" -I analysis/stimulus_spectra.py --stimuli "$STIMULI_DIR" --out results/stimuli \
    --scores results/screening/scores_long.csv --rscript "$(command -v "$RSCRIPT")"
fi

echo "== 3. report -> results/analysis_report.md, results/analysis_appendix.md"
"$RSCRIPT" -e 'rmarkdown::render("rdocs/analysis_report.Rmd", output_dir = "results", quiet = TRUE)'
"$RSCRIPT" -e 'rmarkdown::render("rdocs/analysis_appendix.Rmd", output_dir = "results", quiet = TRUE)'

echo "== 4. LaTeX values -> results/latex_values.tex"
"$RSCRIPT" rscripts/06_values.R

echo "done"
