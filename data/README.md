# Data - Codebook

The public dataset of the listening test. The [main README](../README.md#data) describes the test and its sessions.

Each session has 96 rows in `ratings.csv` (16 pages x 6 conditions), 9 rows in `questionnaire.csv` (one per closed question), and 1 row each in `headphone_check.csv` and `sessions.csv`.

## Removed Information

The consent form allows the ratings and questionnaire answers to be published once technical information (such as browser version and times) and free-text answers are removed and participant codes are replaced with new numbers. `tools/anonymise_sheet_export.py` makes `data/` from the private export of the results sheet:

- Participant codes and session ids become `L001`, `L002`, ... in random order, drawn once for the final data, so an id says nothing about when a session took place. The map from the original codes is kept private, outside the repository.
- Removed: arrival and completion times, the browser and device answer, the Web Audio sample rate, the headphone model, comments and other free-text answers, and recorded page errors.
- Kept: the ratings, the closed questionnaire answers, the headphone-check counts, and the time on each page, rounded down to whole seconds. The screening drops pages rated in under 20 s. Rounding down does not change its outcome.
- Derived from the removed answers, which are not published:
  - `session_counts.csv`: counts of browser family and Web Audio sample rate, and the first and last completion dates.
  - `sessions.csv`: per session, the web player it most likely ran (original or fixed; rule below) and whether the headphone model names a Bluetooth model.

## Codebook

**`ratings.csv`**: one row per rated condition on a page. Sessions are in id order. Within a session, rows keep the order of the results sheet: pages in the order shown, training pages first, repeated pages last. This is the only record of the page order.

| Column | Content |
|---|---|
| `test_id` | `foa2bin_v4` |
| `uuid`, `participant_id` | Public session id (`L001`, ...), same value in both. The names follow the results sheet so `analysis/analyze_results.py` reads the files unchanged. Each session counts as one listener. |
| `trial_id` | Page id (table below) |
| `trial_type` | `mushra` |
| `stimulus` | Condition (table below) |
| `score` | Rating, 0-100 |
| `time` | Total time on the page over all visits, in ms, rounded down to whole seconds. Same on every row of a page. |
| `plays` | Times the condition was played |
| `moved` | Whether its slider was moved |

| `stimulus` | Condition |
|---|---|
| `reference` | Hidden reference: the binaural recording of the clip |
| `proposed_crm_v2` | CRM-v2, the proposed complex ratio mask (CRM) renderer |
| `zhu2022` | Zhu U-Net: our re-implementation of the U-Net of Zhu et al. (arXiv:2211.02301, 2022), retrained |
| `a2b_btpab` | A2B (Gebru et al. 2025) |
| `anchor_foa_cardioid` | Cardioid decode: FOA decoded to two virtual cardioid microphones |
| `anchor_lp3500` | Low anchor: the hidden reference low-pass filtered at 3.5 kHz |

| `trial_id` | Dataset | Clip |
|---|---|---|
| `overall_zhu__zhu_001` ... `overall_zhu__zhu_006` | Zhu et al. | Zhu 001-006 |
| `overall_marco__kwartet_1` | 3D-MARCo | Quartet |
| `overall_marco__trio_1` | 3D-MARCo | Trio |
| `overall_marco__fortepian_1` | 3D-MARCo | Piano |
| `overall_marco__acappella_1` | 3D-MARCo | A cappella |
| `overall_marco__mowa_m60` | 3D-MARCo | Speech, single source at -60° |
| `overall_marco__kongi_m30` | 3D-MARCo | Conga, single source at -30° |
| `overall_zhu__zhu_002_repeat`, `overall_marco__kwartet_1_repeat` | both | Repeated pages (Zhu 002, Quartet), same files as the first presentation |
| `training_1`, `training_2` | both | Training pages (Zhu 009, another Trio excerpt); not analysed |

**`questionnaire.csv`**: one row per closed answer (`test_id`, `uuid`, `participant_id`, `key`, `value`). Polish and English labels of the codes are in `configs/listening_test_v4/test.yaml`.

| `key` | Question | Codes |
|---|---|---|
| `age` | Age | `18-24`, `25-34`, `35-44`, `45-54`, `55+`, `na` (prefer not to say) |
| `hearing` | Known hearing impairment | `no`, `yes`, `unsure`, `na` |
| `music` | Music experience | `none`, `hobby`, `education`, `professional` |
| `audio` | Audio engineering experience | `none`, `hobby`, `student`, `professional` (professional or research) |
| `spatial` | Spatial or binaural audio experience | `none`, `some` (occasional), `regular` |
| `tests` | Previous listening tests | `0`, `1-3`, `4+` |
| `headphones` | Headphone type | `over_open`, `over_closed`, `on_ear`, `in_ear` (wired), `bluetooth` (wireless on- or over-ear), `bluetooth_in_ear`, `speakers`, `other` |
| `spatial_processing` | Spatial audio, virtual surround or head tracking on during the test | `off`, `on`, `unknown` |
| `environment` | Listening environment | `quiet`, `some_noise`, `noisy` |

**`headphone_check.csv`**: one row per session, with `test_id`, `uuid`, `participant_id` and the columns below. All but `attempts` refer to the last attempt.

| Column | Content |
|---|---|
| `lr_correct`, `lr_total` | Correct and total trials of the left/right check (4 tones) |
| `antiphase_correct`, `antiphase_total` | Correct and total trials of the antiphase headphone screening test (6 trials)[^woods] |
| `passed` | Whether the check was passed: all 4 left/right and at least 5 of 6 antiphase trials correct |
| `attempts` | Number of attempts. One retry was allowed after a failed first attempt. |

**`sessions.csv`**: one row per session, with `participant_id` and the columns below.

| Column | Content |
|---|---|
| `player` | Web player the session ran: `original` or `fixed`. Empty if the completion time is missing. Rule below. |
| `headphone_model_note` | What the free-text headphone model says about the connection: `bluetooth_only_model`, `bluetooth_model_with_cable` (also plays over a cable), `bluetooth_model_cable_unknown` (depends on the variant), `none` (no Bluetooth model recognised), or empty (no model given). Derived from a table of Bluetooth model names in `tools/anonymise_sheet_export.py`. |

The fixed player went live on 2026-11-16 at 11:49:10 UTC. It fixed a rare fault inherited from webMUSHRA, the web framework the test runs on: switching versions just before the automatic fade at the loop end could leave the previous version playing while the new one was shown as selected. The fault is reported upstream as [webMUSHRA issue #147](https://github.com/audiolabs/webMUSHRA/issues/147). It also removed a script error at load that could leave an error notice on screen for the whole session. The test page loads the player once, when it opens, so the player depends on the session start, which is not recorded. `player` uses the latest possible start: the completion time minus the largest recorded time per page (ms before rounding), summed over all rating pages, training and repeated pages included. A session is `fixed` if this start lies at least 10 minutes after the fixed player went live, since the site lets browsers cache the page for up to 10 minutes, and `original` otherwise. Time on the consent, instruction, headphone-check and questionnaire pages is not recorded, so the true start is earlier: a `fixed` session may still have run the original player, and an `original` session within the 10-minute margin may have run the fixed one.

**`session_counts.csv`**: counts over all published sessions (`variable`, `level`, `n`, `value`).

| `variable` | Content |
|---|---|
| `browser_family` | `chromium`, `firefox`, `safari` or `not_named`, from the free-text browser answer |
| `sample_rate_khz` | Web Audio output sample rate, in kHz (`not_recorded` if missing) |
| `pilot_sessions` | Level `other_test_ids`: sessions of the earlier pilot version, which are not published |
| `collection_date` | Levels `first` and `last`: UTC dates on which the first and last published session were completed. Dates are in `value`; `n` is empty. |

[^woods]: Woods, Siegel, Traer & McDermott (2017), "Headphone screening to facilitate web-based auditory experiments", *Atten. Percept. Psychophys.* 79:2064-2072.
