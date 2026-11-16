# Analysis plan and scripts

This plan was fixed before data collection. `analyze_results.py` implements it, and
`simulate_results.py` checks the implementation on synthetic data with known effects.

## What is tested

Each MUSHRA page has the hidden reference, the three systems (`proposed_crm_v2`, `zhu2022`,
`a2b_btpab`) and two further conditions: `anchor_lp3500` (low anchor) and `anchor_foa_cardioid` (FOA
render with virtual cardioids, rated but not used for screening). There is no `anchor_lp7000` mid anchor
in this test (it would be inaudible on most clips; see the configs README), so rule 3 below does not apply;
the code keeps it for configs that do have one. The test (v4, from 2026-10-22, one session) rates
overall quality on 6 Zhu and 6 3D-MARCo clips (`configs/listening_test_v4/test.yaml`). Two pages
are shown a second time (page ids ending in `_repeat`) to measure how consistent each listener is.
The v2 pilot (2026-10-19..20) used 6 Argentum clips instead of 3D-MARCo and had a session 2 with
four attributes; the scripts still read its configs (`--config configs/listening_test_v2/...`), and
"session 1" below means the overall-quality session of either version.

### Confirmatory (session 1 only)

There are four planned comparisons, each made on one dataset (Zhu, 3D-MARCo):

| | Zhu | 3D-MARCo |
|---|---|---|
| `proposed_crm_v2` vs `zhu2022` | test 1 | test 3 |
| `proposed_crm_v2` vs `a2b_btpab` | test 2 | test 4 |

* Each listener's ratings of a system are averaged over the valid pages of a dataset, so each
  listener gives one number per system and dataset. A page is never treated as an independent
  observation.
* Test: paired Wilcoxon signed-rank test across listeners, two-sided. The four p-values are
  corrected with Holm's method, and a test counts as significant if its corrected p is below 0.05.
* Effect sizes: the median paired difference (proposed minus baseline, in score points), and
  the matched-pairs rank-biserial correlation (+1 when every listener rated the proposed system
  higher, -1 when every listener rated it lower). The mean difference is also reported, with a
  95% bootstrap CI that resamples listeners.
* The tests generalise over listeners, for these clips only. Each dataset has 6 fixed clips,
  and a listener's mean averages over them, so a significant result says that listeners prefer
  the system on these 6 clips. It does not by itself show that the difference holds for other
  clips of the dataset. The mixed model below, with its clip × system term, is the check for
  that: a large clip × system variance means the system difference changes from clip to clip.

**Robustness check.** The four tests are repeated on the kept listeners who reported wired
headphones (`over_open`, `over_closed`, `on_ear`, `in_ear`) and spatial processing `off`
(`confirmatory_wired.csv`, and the report lists the answers of all kept listeners). It is
reported next to the confirmatory tests and not interpreted on its own; if its differences point
the other way or are clearly smaller, the paper says so. (Added on 2026-10-19, during the pilot
and before data collection: until then wireless headphones excluded a session.)

Two of the four comparisons are not on equal terms, and the results should be read with that in
mind:

* `a2b_btpab` was trained on the Zhu dataset, so on the Zhu clips it is in-domain.
* No system was trained on 3D-MARCo. It differs from the training data in three ways at once: a new
  corpus and venue, a different FOA microphone (Sennheiser Ambeo, converted to B-format with
  Sennheiser's plugin and rotated to the head's orientation) and a dummy-head reference (Neumann
  KU100, about 26 cm in front of and 51 cm below the Ambeo) instead of a real head. A good 3D-MARCo
  result therefore shows generalisation to new material; a poor one cannot be pinned on one of the
  three differences. (The v2 pilot used Argentum clips, whose reference was an IEM BinauralDecoder
  render rather than a recording, which is why they were replaced.)

### Exploratory

These are reported, but no claim rests on them:

* session 2 (v2 pilot only, all four attributes): the same per-listener summaries, with no hypothesis tests.
  Tone colour and localisation are rated as the size of the difference from the reference
  (labels "No difference" to "Very large difference"), artefacts as how strong the added
  artefacts are ("No artefacts" to "Very strong"; a version that is only duller or elsewhere
  belongs at 100). Externalisation is rated without a reference, from "far outside the head"
  (100) to "in the middle of the head" (0), with the binaural recording as one of the rated
  versions, so a renderer can be heard further outside the head than the recording. For it, each
  version minus the recording is summarised per listener (`externalisation_vs_recording.csv`);
* halo check (session 2, v2 pilot only): per listener, the Spearman correlation between tone colour,
  localisation or externalisation and artefacts (session 2) or overall quality (session 1), over
  the listener's six system × dataset means, summarised over listeners (`halo.csv`). Real system
  differences also make attributes correlate, but if an attribute follows artefacts or overall
  quality almost perfectly for most listeners, it was not rated separately and its results are
  not interpreted on their own. (Scales, the no-reference externalisation block and the halo
  check were set on 2026-10-19, during the pilot and before data collection.)
* the reference and anchor scores, any other pair of systems, and the pooled `all` dataset (the
  mean of a listener's two dataset means);
* the linear mixed model `score ~ system * dataset` on page-level session-1 ratings of the three
  systems. It has crossed random intercepts for listener, listener × system, clip and
  clip × system, and falls back to simpler random parts (first without clip × system) if that
  model does not converge. A variance estimated at 0 is kept and noted in the report. The
  listener × system term stops a listener's repeated pages from counting as independent evidence
  about a system difference. The clip × system term shows whether the system differences vary
  between clips.

### Descriptive statistics

For every system, dataset (and attribute in session 2), computed across listeners:

* median and interquartile range (ITU-R BS.1534-3 §10.3);
* mean with a 95% bootstrap CI (10 000 resamples of listeners, percentile interval).

## Screening

Screening runs separately for each session of each listener, so a listener can be excluded from
one session and kept in the other. Rules 0-4 exclude the session. Rule 5 drops single pages.
Rule 6 only flags a session unless `--exclude-unreliable` is given. Training pages are never
analysed. Repeated pages are used only for rule 6.

0. **Config match.** The session is excluded if its testId is not the testId of one of the
   configs, or if its test pages or their conditions differ from the config (for example results
   from the revision-1 preview, testId `foa2bin_avarig_followup`, which uses the same page ids
   with other clips, or a session recorded before `anchor_lp7000` was added). Such results must
   never be mixed into the statistics.
1. **Headphone check.** If the check was failed, the session is excluded. It is also excluded if
   the session's config has a check and the results contain none.
2. **Hidden reference.** The session is excluded if the hidden reference is rated below 90 on
   more than 20% of the valid test pages that have a reference: 3 or more of 12 in session 1, or
   4 or more of the 18 tone-colour, localisation and artefacts pages in session 2
   (`--max-ref-miss-frac 0.20`). ITU-R BS.1534-3 §4.1.2 sets the limit at 15% (2 of 12); in the
   pilot that limit excluded 3 of 5 careful listeners, whose hidden-reference misses were all on
   pages where another version sounded almost identical, so the limit was relaxed on 2026-10-21,
   before data collection. A page where the listener rated another version 90 or more is a
   confusion, not a miss, and does not count for the exclusion (decided 2026-10-22, also before data
   collection: on the Zhu clips A2B can sound like the reference, and in a test run a careful
   listener rated A2B 100 on every Zhu page and the reference 55-80 on three of them); the
   screening table shows such pages as "(n confusions)". Sessions kept by these rules but with the
   hidden reference below 90 on more than 15% of the pages, confusions included, fail the
   BS.1534-3 limit: they are flagged, and the confirmatory tests are repeated without them
   (`confirmatory_strict.csv`). The
   externalisation pages have no reference button (`hideReference`): their hidden reference is the
   binaural recording rated on its own, reported as `recording`, and does not count here.
3. **Mid anchor** (BS.1534-3 §4.1.2), only if the configs contain `anchor_lp7000` (they do not at present). The session is excluded if `anchor_lp7000` is rated above
   90 on more than 15% of the valid test pages. If more than 25% of all listeners rate the mid
   anchor above 90 on some item, the anchor did not degrade that item enough, so the item does
   not count towards this rule. A session from a config without the anchor is excluded by
   rule 0, so the rule always applies to the current configs.
4. **Reproduction equipment.** The session is excluded if the listener used loudspeakers
   (`headphones` = `speakers`) or had spatial audio, virtual surround or head tracking switched
   on (`spatial_processing` = `on`). Loudspeakers mix both channels at both ears, and spatial
   processing re-renders the binaural signal, so either replaces the cues being rated. Wireless
   headphones are allowed: every listener rates all versions on the same headphones, so their
   frequency response and codec mostly affect how well differences can be heard, not which
   system wins. The robustness check (below) shows whether they change the conclusions. The list
   is fixed in the script (`EXCLUDE_ANSWERS`); `loudspeakers`, the value of a duplicate
   loudspeaker answer the site showed from 2026-10-08 to 2026-10-19, also excludes
   (`LEGACY_EXCLUDE_ANSWERS`, not required in the configs). If a listed value is missing from a
   config's questionnaire, the script stops, so a renamed answer cannot switch the rule off
   without anyone noticing; `--allow-missing-exclusion-answers` runs it anyway and puts a warning
   in the report. `spatial_processing` = `unknown` is flagged. Free-text answers that mention
   loudspeakers, spatial audio, surround, Atmos, Sonic, 7.1, head tracking, głośniki or
   przestrzenny are flagged for a manual check but do not exclude anyone.
5. **Page validity.** A page is invalid and dropped if any slider was never moved (`moved` is
   false), if all ratings on it are identical, or if the listener spent less than 20 s on it
   (`--min-page-s`, twice the clip length, as in revision 2; the time is the page's total time
   over all visits). The site locks "Next" until every condition has been played and every
   slider moved, but that takes only a few seconds, so the time limit is what catches a page
   clicked through without listening. A session with no valid test page is excluded.
6. **Reliability.** For each repeated page, the script takes the absolute difference between the
   repeat and the original for every condition except the hidden reference, and averages these
   differences. A session with an average above 20 points is flagged. It is excluded only with
   `--exclude-unreliable`. The default is to keep and report it.

Sessions whose participant id starts with `TEST` (our own runs of the site, `?pid=TEST-01`) are skipped
before screening; `--keep-test-runs` keeps them.

### Differences from Szymon's revision-2 rules

The revision-2 README and `analyze_results.py` fixed four rules: training pages not analysed;
a page invalid if untouched, all ratings equal or shorter than 20 s; the hidden-reference rule;
and the repeat check (flag only). All four are kept here. The changes are:

* the hidden-reference rule (rule 2) is applied per session, not pooled over both sessions of a
  listener, so that each session is screened on the pages it contains;
* new rules: config match (0), headphone check (1), mid anchor (3), reproduction equipment (4),
  and the `moved` flag recorded by the site in rule 5 (revision 2 could only detect sliders
  left at 100).

If a listener uploaded the same session twice, the script uses the more complete upload (if
both are complete, the earlier one) and reports the other as `duplicate`. A session that
arrives both as a JSON file and in the sheet export is read once, matched by its uuid.

## Number of listeners

Confirmatory claims need at least 12 listeners, and preferably 15, who pass screening in
session 1. Before that, the report prints a warning above the tests. The figures below come
from a simulation with normally distributed differences, at the strictest Holm level
(0.05 / 4 = 0.0125):

| listeners kept | smallest possible p | power, effect dz = 0.8 | power, dz = 1.0 | power, dz = 1.2 |
|---|---|---|---|---|
| 6 | 0.031 (can never pass) | 0 | 0 | 0 |
| 8 | 0.008 | 0.14 | 0.25 | 0.35 |
| 12 | 0.0005 | 0.45 | 0.66 | 0.84 |
| 15 | 0.0001 | 0.60 | 0.81 | 0.94 |
| 20 | <0.0001 | 0.75 | 0.94 | 0.99 |

Here dz is the mean paired difference divided by the standard deviation of the listeners'
differences. With 12-15 listeners the tests will detect large, consistent differences, but they
will usually miss small ones. BS.1534-3 §4.2 notes that 20 listeners are often enough for a
well-controlled test. Choose the target number before collecting data. Screening may be run
while data come in (BS.1534-3 allows this), but run the confirmatory tests once, on the final
data set, and do not stop collecting because a p-value has crossed 0.05.

## Running it

Keep participant results and reports outside this repository. The repository is the
published site (GitHub Pages serves it publicly even when the repository is private), so one
`git add -A` would publish participant data. The script refuses an `--out` folder inside any
git work tree (`--allow-out-in-git` overrides it, for a private repository that is never
published) and warns about input files inside this repository.

```bash
pip install -r requirements-tools.txt

# the authoritative copies: JSON payloads from the Drive folder, plus any files participants sent
python analysis/analyze_results.py ~/foa2bin_results/ --out ~/foa2bin_report/

# from the Google Sheet instead (File > Download > CSV, one file per sheet)
python analysis/analyze_results.py --ratings-csv ~/foa2bin_results/ratings.csv \
    --participant-csv ~/foa2bin_results/participant.csv \
    --headphone-csv ~/foa2bin_results/headphone_check.csv --out ~/foa2bin_report/
```

Input formats:

* A JSON file can hold a raw webMUSHRA session (the file the finish page saves), the upload
  wrapper `{kind: 'webmushra_session', schema: 1, test_id, uuid, participant_id, sent_at,
  user_agent, session}`, or a list of these. A folder argument reads every `*.json` file in it,
  including subfolders.
* `--ratings-csv` takes the `ratings` sheet. It needs the columns `participant_id`, `test_id`,
  `trial_id` and `stimulus`, plus `score`. These are optional: `uuid`, `trial_type`, `time`,
  `plays` and `moved`. Sheets' leading `'` text marker is removed. If the CSV instead has a column
  `payload` (or `json`, `session_json`, `raw`) with the whole upload, the script reads that.
* `--participant-csv` (`uuid, key, value`) and `--headphone-csv` (`uuid, passed, lr_correct,
  ...`) supply rules 1 and 4 for sessions read from the ratings CSV. Without them those rules
  cannot be applied, and every such session gets a flag saying so.
* `--config` gives the session YAMLs. The default is the site's two configs. They provide the
  testIds, whether a session has a headphone check, and the questionnaire values used by rule 4.

Output in `--out` (required):

| file | content |
|---|---|
| `report.md` | screening table, session-1 summary, confirmatory tests, mixed model, session-2 summary |
| `screening.csv` | one row per session: valid and invalid pages, each rule's numbers, status, reasons, flags |
| `scores_long.csv` | every rating on every valid test page (including excluded sessions, column `kept`) |
| `listener_means.csv` | per listener × criterion × dataset × condition |
| `summary.csv` | median, quartiles, IQR, mean, bootstrap CI per criterion × dataset × condition |
| `confirmatory.csv` | the four tests: n, median and mean difference, CI, rank-biserial, W, p, Holm p |
| `confirmatory_strict.csv` | the same tests without the listeners who fail the strict BS.1534 hidden-reference limit (15%) |
| `confirmatory_wired.csv` | the same tests on the listeners with wired headphones and spatial processing off |
| `externalisation_vs_recording.csv` | session 2, externalisation: each version minus the recording, per listener, summarised |
| `halo.csv` | session 2: correlation of each attribute with artefacts and with overall quality |
| `mixed_model.csv` | fixed effects and variance components |

Other options: `--alternative greater` for one-sided tests (only if that was decided before
the data were seen), `--min-page-s` (default 20), `--max-repeat-diff` (default 20),
`--exclude-unreliable`, `--min-listeners`, `--n-boot`, `--seed`, `--no-mixed-model`.

## Checking the scripts on synthetic data

```bash
python analysis/simulate_results.py --out /tmp/sim --verify
```

This writes 2 result files (session 1 and one session-2 variant) for each of 16 good listeners
and for 12 planted problem listeners. The problems are: failed headphone check, missing headphone check, low
hidden-reference ratings (5 pages: excluded; 2 pages: kept but left out of the strict check),
high mid-anchor ratings, spatial audio on (with wireless headphones,
which are allowed), loudspeakers, unreliable repeats,
invalid pages (unmoved slider, identical ratings, 8 s on a page), a duplicate upload, a session
recorded with an earlier config version, and a revision-1 preview session with the same page ids.
The script then runs the analysis and checks every session's screening outcome, the flags, that
the confirmatory tests use exactly the kept session-1 listeners (and the robustness check exactly
those of them with wired headphones and spatial processing off), that the externalisation pages
report the recording and never a hidden reference (if they counted for rule 2, every session 2
would be excluded), that the halo check has data, and that the four known differences are
recovered. The target is the true difference for the simulated clips (the true
mean plus those clips' clip × system effects): it must lie inside the bootstrap CI widened by
2 points, and differences of 12 points or more must be significant. It exits 1 if any check
fails. `--out` must be outside any git work tree.
