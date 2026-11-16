#!/usr/bin/env python3
"""Screen and analyse the results of the FOA-to-binaural listening test (v4; the v2 pilot configs still work with --config).

    python analysis/analyze_results.py ~/foa2bin_results/ [--ratings-csv ratings.csv] --out ~/foa2bin_report/

--out is required and must not be inside a git work tree (participant data must
never end up in the site repository, which GitHub Pages publishes).

Input
  JSON files or folders of them. A file can hold one webMUSHRA session (the
  JSON download from the finish page), the upload wrapper
  {kind:'webmushra_session', schema:1, ..., session:{...}}, or a list of
  either. Optionally a CSV export of the 'ratings' sheet (one row per rated
  condition; see analysis/README.md for the columns); sessions already read
  from JSON are not read again from the CSV.
  The session configs (--config, default: the site's config, configs/listening_test_v4/test.yaml)
  give the testIds, the page ids and conditions of every test page, whether a
  headphone check is part of a session and the questionnaire answers that mean
  loudspeakers or spatial processing switched on (EXCLUDE_ANSWERS below).

Unit of analysis
  A listener is a participant id (the questionnaire key 'name': P-xxxxxxxx or
  the ?pid= value, upper-cased). Each session (testId) of a listener is
  screened on its own. If a listener has two uploads of the same session, the
  more complete (then the earlier) one is used and the other is reported.
  Training pages (training_*) and repeated pages (*_repeat) never enter the
  scores; repeats are used only for the reliability check.

Screening (fixed before data collection; see analysis/README.md)
  0. config match: a session whose testId is not a config testId, or whose test
     pages or conditions differ from its config (e.g. results of an earlier
     config version, such as the rev1 preview or a session without
     anchor_lp7000): exclude.
  1. headphone check failed, or missing in a session whose config has one: exclude.
  2. hidden reference below 90 on more than 20% of the valid test pages (3 or
     more of 12): exclude (--max-ref-miss-frac; decided 2026-10-21 after the
     pilot, where the BS.1534-3 4.1.2 limit of 15% excluded 3 of 5 careful
     listeners). A page where the listener rated another version 90 or more
     is a confusion, not a miss, and does not count (decided 2026-10-22, before
     data collection: on the Zhu clips A2B can sound like the reference, and
     a careful listener in a test run rated it 100 and the reference lower on
     3 pages). Sessions kept by this rule but with the hidden reference below
     90 (confusions included) on more than 15% of the pages fail the strict
     BS.1534-3 limit; they are flagged, and the confirmatory tests are repeated
     without them. Pages without a reference button (hideReference,
     the session-2 externalisation block) do not count: their hidden 'reference'
     is the binaural recording rated on its own, reported as 'recording'.
  3. mid anchor anchor_lp7000 above 90 on more than 15% of the valid test
     pages: exclude. Pages of an item on which more than 25% of all listeners
     rate the mid anchor above 90 do not count for this rule (BS.1534-3, 4.1.2).
  4. loudspeakers, or spatial audio / virtual surround / head tracking switched
     on, reported in the questionnaire (the answer values in EXCLUDE_ANSWERS):
     exclude. Wireless headphones are allowed (since 2026-10-19). Every listed value must exist in the
     configs' questionnaires, otherwise the script stops (a renamed value would
     silently disable the rule); --allow-missing-exclusion-answers overrides.
  5. page validity: a page where a slider was never moved (moved false), where
     all ratings are identical, or that took less than --min-page-s (20 s, as
     in revision 2) is invalid and dropped.
  6. reliability: mean |repeat - original| over the non-reference conditions;
     above --max-repeat-diff (20) is flagged, and excluded only with
     --exclude-unreliable.
  A session with no valid test page is excluded.
  Sessions whose participant id starts with TEST (researchers' runs of the site) are skipped
  (--keep-test-runs keeps them).

Robustness check
  The confirmatory tests are repeated on the kept session-1 listeners who
  reported wired headphones (WIRED_ANSWERS) and spatial processing off
  (confirmatory_wired.csv). They are reported, not interpreted on their own.

Output (--out)
  report.md, screening.csv, scores_long.csv, listener_means.csv, summary.csv,
  confirmatory.csv, confirmatory_wired.csv, mixed_model.csv, and for session 2
  externalisation_vs_recording.csv and halo.csv (exploratory). All statistics treat the listener as the
  unit: pages are averaged within a listener first.
"""

from __future__ import annotations

import argparse
import csv
import json
import math
import re
import sys
import warnings
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path

import numpy as np
import pandas as pd
import yaml
from scipy import stats

REPO = Path(__file__).resolve().parents[1]
# v4 (one session, 2026-10-22). The v2 pilot (session 1 + session 2 A-D) is analysed with --config
# configs/listening_test_v2/session1_overall.yaml (and the session2_attributes_*.yaml files).
DEFAULT_CONFIGS = [REPO / "configs/listening_test_v4/test.yaml"]
CRITERIA = ["overall", "tone_colour", "localisation", "externalisation", "artefacts"]
# zhu: Zhu et al. real-head recordings; marco: 3D-MARCo (Ambeo FOA + KU100), v4; argentum_pg: v2 pilot only
DATASETS = ["zhu", "marco", "argentum_pg"]
PROPOSED = "proposed_crm_v2"
BASELINES = ["zhu2022", "a2b_btpab"]
SYSTEMS = [PROPOSED] + BASELINES
ORDER = ["reference", "recording", PROPOSED, "zhu2022", "a2b_btpab", "anchor_lp7000", "anchor_foa_cardioid", "anchor_lp3500"]
MID_ANCHOR = "anchor_lp7000"
PAGE_RE = re.compile(r"^(?P<crit>" + "|".join(CRITERIA) + r")_(?P<ds>" + "|".join(DATASETS)
                     + r")__(?P<clip>.+?)(?P<rep>_repeat)?$")
# Rule 2: BS.1534-3 4.1.2 limit, used only for the strict robustness check (the exclusion limit is an option)
STRICT_REF_MISS_FRAC = 0.15
STRICT_FLAG = "fails the strict BS.1534 hidden-reference limit (15%)"
# Rule 4: questionnaire answers (question name -> answer values) that exclude a session.
EXCLUDE_ANSWERS = {"headphones": ("speakers",), "spatial_processing": ("on",)}
# Older answer values that also exclude a session but need not exist in the current configs
# ('loudspeakers' was a duplicate loudspeaker answer on the site from 2026-10-08 to 2026-10-19).
LEGACY_EXCLUDE_ANSWERS = {"headphones": ("loudspeakers",)}
# Robustness check: headphone answers that mean wired headphones (with spatial_processing 'off').
WIRED_ANSWERS = ("over_open", "over_closed", "on_ear", "in_ear")
# Free-text answers matching this are only flagged for a manual check.
EQUIP_RE = re.compile(r"loudspeak|speaker|g[łl]o[śs]nik|spatial|surround|atmos|sonic|7\.1|head.?track|przestrzenn",
                      re.I)
AUTO_KEYS = {"name", "user_agent", "audio_context_rate_hz", "completed_at_utc", "page_errors"}


# ----------------------------------------------------------------------------- configs

@dataclass
class ConfigInfo:
    path: str
    test_id: str
    has_headphone_check: bool
    equipment_exclude: list          # [(question name, value, label)]
    free_text: list                  # names of text questions (checked for mentions only)
    test_pages: list                 # page ids of analysed MUSHRA pages
    page_stimuli: dict = field(default_factory=dict)       # test page id -> frozenset of conditions
    missing_exclusion: list = field(default_factory=list)  # [(question, value)] of EXCLUDE_ANSWERS not found
    no_reference: set = field(default_factory=set)         # test page ids with hideReference (no reference button)


def iter_pages(cfg):
    """All page dicts in config order, through nested (random) page groups."""
    def walk(x):
        if isinstance(x, list):
            for y in x:
                yield from walk(y)
        elif isinstance(x, dict):
            yield x
    yield from walk(cfg.get("pages") or [])


def read_config(path: Path) -> ConfigInfo:
    cfg = yaml.safe_load(path.read_text(encoding="utf-8"))
    hp, excl, free, test_pages, stim, noref = False, [], [], [], {}, set()
    found, has_finish_q = set(), False
    for p in iter_pages(cfg):
        t = p.get("type")
        if t == "headphone_check":
            hp = True
        elif t == "mushra" and PAGE_RE.match(str(p.get("id", ""))):
            test_pages.append(p["id"])
            stim[str(p["id"])] = frozenset(["reference", *(p.get("stimuli") or {}).keys()])
            if p.get("hideReference") is True:
                noref.add(str(p["id"]))
        elif t == "finish":
            for q in p.get("questionnaire", []) or []:
                has_finish_q = True
                name = q.get("name")
                if q.get("response"):
                    for r in q["response"]:
                        v, lab = str(r.get("value", "")), str(r.get("label", ""))
                        if v in EXCLUDE_ANSWERS.get(name, ()):
                            excl.append((name, v, lab))
                            found.add((name, v))
                elif q.get("type") in ("text", "long_text"):
                    free.append(name)
    missing = [(n, v) for n, vals in EXCLUDE_ANSWERS.items() for v in vals if (n, v) not in found] \
        if has_finish_q else []
    return ConfigInfo(str(path), str(cfg.get("testId")), hp, excl, free, test_pages, stim, missing, noref)


def git_root_of(path: Path):
    """The first ancestor of path (or path itself) that holds a .git entry, else None."""
    p = Path(path).expanduser().resolve()
    for q in [p, *p.parents]:
        if (q / ".git").exists():
            return q
    return None


# ----------------------------------------------------------------------------- input

@dataclass
class Unit:
    """One session of one listener."""
    uuid: str
    test_id: str
    pid: str
    source: str
    questionnaire: dict = field(default_factory=dict)
    pages: dict = field(default_factory=dict)       # page id -> {stimulus: {score,time,plays,moved}}
    headphone: dict | None = None                   # summary of the headphone check trial
    completed_at: str = ""
    started_at: str = ""                            # consentGivenAt (JSON only; not in the sheets)
    ratings_only: bool = False                      # from the ratings CSV (no questionnaire, no headphone check
    sheet_parts: dict = field(default_factory=dict)  # unless the participant/headphone_check sheets are given)


def _float(x):
    try:
        return float(x)
    except (TypeError, ValueError):
        return None


def _bool(x):
    if isinstance(x, bool):
        return x
    if x is None or x == "":
        return None
    s = str(x).strip().lower()
    if s in ("true", "1", "yes", "t"):
        return True
    if s in ("false", "0", "no", "f"):
        return False
    return None


def unit_from_session(s: dict, source: str, wrapper: dict | None = None) -> Unit:
    p = s.get("participant") or {}
    q = {}
    for k, v in zip(p.get("name", []) or [], p.get("response", []) or []):
        q[str(k)] = v
    pid = str(q.get("name") or (wrapper or {}).get("participant_id") or "").strip().upper()
    uuid = str(s.get("uuid") or (wrapper or {}).get("uuid") or "")
    u = Unit(uuid=uuid, test_id=str(s.get("testId") or (wrapper or {}).get("test_id") or ""),
             pid=pid or ("UUID-" + uuid[:8].upper()), source=source, questionnaire=q,
             completed_at=str(q.get("completed_at_utc") or (wrapper or {}).get("sent_at") or ""),
             started_at=str(s.get("consentGivenAt") or ""))
    for t in s.get("trials", []) or []:
        typ, tid = t.get("type"), str(t.get("id"))
        if typ == "mushra":
            page = {}
            for r in t.get("responses", []) or []:
                page[str(r.get("stimulus"))] = {"score": _float(r.get("score")), "time": _float(r.get("time")),
                                                "plays": r.get("plays"), "moved": _bool(r.get("moved"))}
            u.pages[tid] = page
        elif typ == "headphone_check":
            u.headphone = dict(t.get("summary") or {})
    return u


def load_json(paths):
    units, problems = [], []
    files = []
    for p in paths:
        p = Path(p)
        files += sorted(p.rglob("*.json")) if p.is_dir() else [p]
    for f in files:
        try:
            obj = json.loads(f.read_text(encoding="utf-8-sig"))
        except (OSError, json.JSONDecodeError) as e:
            problems.append(f"{f}: cannot read ({e})")
            continue
        for i, o in enumerate(obj if isinstance(obj, list) else [obj]):
            src = f"{f.name}" + (f"[{i}]" if isinstance(obj, list) else "")
            if isinstance(o, dict) and o.get("kind") == "webmushra_session" and isinstance(o.get("session"), dict):
                units.append(unit_from_session(o["session"], src, o))
            elif isinstance(o, dict) and "trials" in o:
                units.append(unit_from_session(o, src))
            else:
                problems.append(f"{src}: not a webMUSHRA session or upload wrapper, skipped")
    return units, problems, len(files)


CSV_COLS = {
    "pid": ["participant_id", "participant", "pid", "name"],
    "test_id": ["test_id", "testid"],
    "uuid": ["uuid", "session_uuid", "session_id"],
    "page": ["trial_id", "page_id", "trial", "page"],
    "type": ["trial_type", "type"],
    "stimulus": ["stimulus", "rating_stimulus", "condition"],
    "score": ["score", "rating_score"],
    "time": ["time", "rating_time", "time_ms"],
    "plays": ["plays"],
    "moved": ["moved"],
}


def _cell(v):
    """CSV cell from the Sheets export: strip whitespace and Sheets' text prefix (')."""
    v = "" if v is None else str(v).strip()
    return v[1:] if v.startswith("'") else v


def _read_csv(path):
    csv.field_size_limit(sys.maxsize)
    with open(path, newline="", encoding="utf-8-sig") as fp:
        return [{(k or "").strip().lower(): _cell(v) for k, v in r.items()} for r in csv.DictReader(fp)]


def attach_sheet_csvs(units, participant_csv=None, headphone_csv=None):
    """Fill questionnaire and headphone summary of ratings-only sessions from the
    'participant' (uuid, key, value) and 'headphone_check' sheet exports."""
    by_uuid = {u.uuid: u for u in units if u.ratings_only}
    if participant_csv:
        for r in _read_csv(participant_csv):
            u = by_uuid.get(r.get("uuid", ""))
            if u is not None and r.get("key"):
                u.questionnaire[r["key"]] = r.get("value", "")
    if headphone_csv:
        for r in _read_csv(headphone_csv):
            u = by_uuid.get(r.get("uuid", ""))
            if u is not None:
                u.headphone = {k: r.get(k) for k in ("lr_correct", "lr_total", "antiphase_correct",
                                                     "antiphase_total", "passed", "attempts")}
    for u in by_uuid.values():
        # a sheet that was given but has no row for this session means: nothing recorded
        u.sheet_parts = {"questionnaire": bool(participant_csv), "headphone": bool(headphone_csv)}


def load_ratings_csv(path):
    """CSV export of the ratings sheet: one row per rated condition. If the sheet has a
    column with the whole upload (payload/json/session_json), that is read instead."""
    rows = _read_csv(path)
    if not rows:
        return []
    cols = {c: c for c in rows[0].keys()}
    pay = next((cols[c] for c in ("payload", "json", "session_json", "raw") if c in cols), None)
    if pay:
        units = []
        for i, r in enumerate(rows):
            try:
                o = json.loads(r[pay])
            except (TypeError, json.JSONDecodeError):
                continue
            if isinstance(o, dict) and isinstance(o.get("session"), dict):
                units.append(unit_from_session(o["session"], f"{Path(path).name}:{i + 2}", o))
            elif isinstance(o, dict) and "trials" in o:
                units.append(unit_from_session(o, f"{Path(path).name}:{i + 2}"))
        if units:
            return units
    col = {k: next((cols[c] for c in cands if c in cols), None) for k, cands in CSV_COLS.items()}
    missing = [k for k in ("pid", "test_id", "page", "stimulus", "score") if col[k] is None]
    if missing:
        sys.exit(f"{path}: missing columns for {missing}; have {list(rows[0].keys())}")
    units = {}
    for r in rows:
        if col["type"] and r[col["type"]] and r[col["type"]] != "mushra":
            continue
        pid = r[col["pid"]].strip().upper()
        uuid = (r[col["uuid"]] if col["uuid"] else "") or f"{pid}|{r[col['test_id']]}"
        u = units.get(uuid)
        if u is None:
            u = units[uuid] = Unit(uuid=uuid, test_id=r[col["test_id"]], pid=pid, source=Path(path).name,
                                   ratings_only=True)
        u.pages.setdefault(r[col["page"]], {})[r[col["stimulus"]]] = {
            "score": _float(r[col["score"]]),
            "time": _float(r[col["time"]]) if col["time"] else None,
            "plays": int(_float(r[col["plays"]])) if col["plays"] and _float(r[col["plays"]]) is not None else None,
            "moved": _bool(r[col["moved"]]) if col["moved"] else None,
        }
    return list(units.values())


# ----------------------------------------------------------------------------- screening

def durations(u):
    """(minutes from consent to completion, minutes on all MUSHRA pages incl. training and repeats);
    '' where unknown. The ratings sheet has page times but no start time."""
    total = ""
    try:
        a = datetime.fromisoformat(u.started_at.replace("Z", "+00:00"))
        b = datetime.fromisoformat(u.completed_at.replace("Z", "+00:00"))
        total = round((b - a).total_seconds() / 60, 1)
    except (ValueError, TypeError):
        pass
    times = [max(t) for t in ([v["time"] for v in pg.values() if v.get("time") is not None] for pg in u.pages.values()) if t]
    return total, (round(sum(times) / 60000, 1) if times else "")


def page_problem(page, min_time_ms):
    scores = [v["score"] for v in page.values()]
    if not scores or any(s is None for s in scores):
        return "missing score"
    if any(v.get("moved") is False for v in page.values()):
        return "slider not moved"
    if len(set(scores)) == 1:
        return "all ratings identical"
    if min_time_ms > 0:
        t = [v["time"] for v in page.values() if v.get("time") is not None]
        if t and max(t) < min_time_ms:
            return "too short"
    return None


def screen(units, configs, a):
    """Returns (screening rows, kept units, mid-anchor items disregarded, chosen units,
    valid pages per chosen unit)."""
    cfg_by_id = {c.test_id: c for c in configs}
    # duplicates
    by_uuid, dup_rows = {}, []
    for u in units:
        if u.uuid in by_uuid:
            continue                       # same session read twice (file + upload/CSV)
        by_uuid[u.uuid] = u
    groups = defaultdict(list)
    for u in by_uuid.values():
        groups[(u.pid, u.test_id)].append(u)
    chosen = []
    for key, us in groups.items():
        us.sort(key=lambda u: (-len(u.pages), u.completed_at or "~"))
        chosen.append(us[0])
        for d in us[1:]:
            dup_rows.append(d)

    # per unit: valid pages
    info = {}
    for u in chosen:
        valid, invalid, reasons = {}, {}, defaultdict(int)
        for pid_, page in u.pages.items():
            m = PAGE_RE.match(pid_)
            if not m:
                continue                   # training and other pages
            prob = page_problem(page, a.min_page_s * 1000)
            if prob:
                invalid[pid_] = prob
                reasons[prob] += 1
            else:
                valid[pid_] = page
        info[id(u)] = (valid, invalid, reasons)

    # BS.1534-3 4.1.2: items where > 25% of listeners rate the mid anchor above 90
    anchor_hi = defaultdict(lambda: [0, 0])
    for u in chosen:
        for pid_, page in info[id(u)][0].items():
            if pid_.endswith("_repeat") or MID_ANCHOR not in page:
                continue
            c = anchor_hi[(u.test_id, pid_)]
            c[0] += page[MID_ANCHOR]["score"] > 90
            c[1] += 1
    disregard = {k for k, (hi, n) in anchor_hi.items() if n and hi / n > 0.25}

    rows, kept = [], []
    for u in chosen:
        valid, invalid, reasons = info[id(u)]
        cfg = cfg_by_id.get(u.test_id)
        excl, flags = [], []
        # 0 config match
        if cfg is None and configs:
            excl.append(f"testId {u.test_id!r} not in the configs")
        elif cfg is not None:
            mism = []
            for k, page in u.pages.items():
                m = PAGE_RE.match(k)
                if not m:
                    continue
                base = k[: -len("_repeat")] if m["rep"] else k
                want = cfg.page_stimuli.get(k, cfg.page_stimuli.get(base) if m["rep"] else None)
                if want is None:
                    mism.append(f"page {k} not in config")
                elif set(page) != want:
                    d = sorted(want - set(page))
                    e = sorted(set(page) - want)
                    mism.append(f"{k}: " + ", ".join(([f"missing {', '.join(d)}"] if d else [])
                                                     + ([f"unexpected {', '.join(e)}"] if e else [])))
            if mism:
                excl.append(f"results do not match the config ({len(mism)} pages, e.g. {mism[0]}; "
                            f"earlier config version?)")
        originals = {k: v for k, v in valid.items() if not k.endswith("_repeat")}
        n_orig_total = sum(1 for k in u.pages if PAGE_RE.match(k) and not k.endswith("_repeat"))
        # 1 headphone check
        hp = u.headphone
        if hp is not None:
            passed = _bool(hp.get("passed"))
            hp_txt = (f"{'pass' if passed else 'FAIL'} (L/R {hp.get('lr_correct')}/{hp.get('lr_total')}, "
                      f"antiphase {hp.get('antiphase_correct')}/{hp.get('antiphase_total')}, "
                      f"attempts {hp.get('attempts')})")
            if not passed:
                excl.append("headphone check failed")
        elif u.ratings_only and not u.sheet_parts.get("headphone"):
            hp_txt = "unknown"
            flags.append("ratings CSV without headphone_check sheet: rule 1 not applied")
        elif cfg is not None and cfg.has_headphone_check:
            hp_txt = "MISSING"
            excl.append("headphone check missing")
        else:
            hp_txt = "n/a"
        # 2 hidden reference
        noref = cfg.no_reference if cfg is not None else set()
        ref_pages = [v for k, v in originals.items() if "reference" in v and k not in noref]
        ref_low = sum(v["reference"]["score"] < 90 for v in ref_pages)
        # a miss where another version got 90 or more is a confusion with a version that sounds like the
        # reference: it does not count for the exclusion, only for the strict check (decided 2026-10-22)
        ref_conf = sum(v["reference"]["score"] < 90 and max(x["score"] for k, x in v.items() if k != "reference") >= 90
                       for v in ref_pages)
        ref_miss = ref_low - ref_conf
        ref_frac = ref_miss / len(ref_pages) if ref_pages else float("nan")
        if ref_pages and ref_frac > a.max_ref_miss_frac:
            excl.append(f"hidden reference <90 on {ref_miss}/{len(ref_pages)} pages, not counting "
                        f"{ref_conf} confusion(s) with a version rated 90 or more")
        elif ref_pages and ref_low / len(ref_pages) > STRICT_REF_MISS_FRAC:
            flags.append(STRICT_FLAG)
        # 3 mid anchor
        anc_pages = [v for k, v in originals.items() if MID_ANCHOR in v and (u.test_id, k) not in disregard]
        anc_hi = sum(v[MID_ANCHOR]["score"] > 90 for v in anc_pages)
        anc_frac = anc_hi / len(anc_pages) if anc_pages else float("nan")
        if anc_pages and anc_frac > 0.15:
            excl.append(f"{MID_ANCHOR} >90 on {anc_hi}/{len(anc_pages)} pages")
        # 4 equipment
        equip = []
        if u.ratings_only and not u.sheet_parts.get("questionnaire"):
            flags.append("ratings CSV without participant sheet: rule 4 not applied")
        if cfg is not None and cfg.equipment_exclude:
            for name, val, lab in cfg.equipment_exclude:
                if str(u.questionnaire.get(name, "")) == val:
                    equip.append(f"{name}={val}")
        elif cfg is None:
            for name, vals in EXCLUDE_ANSWERS.items():
                if str(u.questionnaire.get(name, "")) in vals:
                    equip.append(f"{name}={u.questionnaire[name]}")
        for name, vals in LEGACY_EXCLUDE_ANSWERS.items():
            v = str(u.questionnaire.get(name, ""))
            if v in vals and f"{name}={v}" not in equip:
                equip.append(f"{name}={v}")
        if equip:
            excl.append("equipment: " + ", ".join(equip))
        if str(u.questionnaire.get("spatial_processing", "")) == "unknown":
            flags.append("spatial processing unknown")
        free = cfg.free_text if cfg else []
        for k in free:
            v = u.questionnaire.get(k)
            if isinstance(v, str) and EQUIP_RE.search(v):
                flags.append(f"check free text {k}: {v[:40]!r}")
        # 6 repeats
        diffs = []
        for k, v in valid.items():
            if k.endswith("_repeat") and k[: -len("_repeat")] in valid:
                first = valid[k[: -len("_repeat")]]
                diffs += [abs(v[s]["score"] - first[s]["score"]) for s in v if s != "reference" and s in first]
        rep = float(np.mean(diffs)) if diffs else float("nan")
        if diffs and rep > a.max_repeat_diff:
            if a.exclude_unreliable:
                excl.append(f"repeat |diff| {rep:.1f} > {a.max_repeat_diff:g}")
            else:
                flags.append(f"unreliable: repeat |diff| {rep:.1f} > {a.max_repeat_diff:g}")
        if not originals:
            excl.append("no valid test page")
        n_invalid_orig = sum(1 for k in invalid if not k.endswith("_repeat"))
        rows.append({
            "participant_id": u.pid, "test_id": u.test_id, "uuid": u.uuid, "source": u.source,
            "test_pages": n_orig_total, "valid_pages": len(originals), "invalid_pages": n_invalid_orig,
            "invalid_reasons": "; ".join(f"{k} x{n}" for k, n in sorted(reasons.items())),
            "headphone_check": hp_txt,
            "ref_below_90": f"{ref_low}/{len(ref_pages)}" + (f" ({ref_conf} confusions)" if ref_conf else ""),
            "mid_anchor_above_90": f"{anc_hi}/{len(anc_pages)}" if anc_pages else "n/a",
            "repeat_abs_diff": round(rep, 1) if diffs else "",
            "status": "excluded" if excl else "kept",
            "reasons": "; ".join(excl), "flags": "; ".join(flags),
            "headphones": u.questionnaire.get("headphones", ""),
            "spatial_processing": u.questionnaire.get("spatial_processing", ""),
            "total_min": durations(u)[0], "rating_min": durations(u)[1],
        })
        if not excl:
            kept.append(u)
    for d in dup_rows:
        rows.append({"participant_id": d.pid, "test_id": d.test_id, "uuid": d.uuid, "source": d.source,
                     "test_pages": sum(1 for k in d.pages if PAGE_RE.match(k) and not k.endswith("_repeat")),
                     "valid_pages": "", "invalid_pages": "", "invalid_reasons": "", "headphone_check": "",
                     "ref_below_90": "", "mid_anchor_above_90": "", "repeat_abs_diff": "",
                     "status": "duplicate", "reasons": "second upload of this session, ignored", "flags": ""})
    return rows, kept, disregard, chosen, {id(u): info[id(u)][0] for u in chosen}


# ----------------------------------------------------------------------------- statistics

def bootstrap_ci(x, rng, n_boot=10000, level=0.95, stat=np.mean):
    x = np.asarray(x, float)
    if len(x) < 2:
        return (float("nan"), float("nan"))
    idx = rng.integers(0, len(x), size=(n_boot, len(x)))
    b = stat(x[idx], axis=1)
    lo, hi = np.percentile(b, [100 * (1 - level) / 2, 100 * (1 + level) / 2])
    return float(lo), float(hi)


def holm(pvals):
    p = np.asarray(pvals, float)
    out = np.full(len(p), np.nan)
    ok = ~np.isnan(p)
    idx = np.argsort(np.where(ok, p, np.inf))
    m = int(ok.sum())
    running = 0.0
    for rank, i in enumerate(idx[:m]):
        running = max(running, min(1.0, (m - rank) * p[i]))
        out[i] = running
    return out


def rank_biserial(d):
    d = np.asarray(d, float)
    d = d[d != 0]
    if len(d) == 0:
        return float("nan")
    r = stats.rankdata(np.abs(d))
    wp, wm = r[d > 0].sum(), r[d < 0].sum()
    return float((wp - wm) / (wp + wm))


def summarise(lm, keys, rng, n_boot):
    rows = []
    for k, g in lm.groupby(keys, sort=False):
        x = g["score"].to_numpy(float)
        q1, med, q3 = np.percentile(x, [25, 50, 75])
        lo, hi = bootstrap_ci(x, rng, n_boot)
        rows.append(dict(zip(keys, k if isinstance(k, tuple) else (k,)),
                         n_listeners=len(x), median=med, q1=q1, q3=q3, iqr=q3 - q1,
                         mean=x.mean(), ci95_lo=lo, ci95_hi=hi))
    return pd.DataFrame(rows)


def present(df):
    """DATASETS that occur in df, in DATASETS order."""
    have = set(df["dataset"])
    return [ds for ds in DATASETS if ds in have]


def confirmatory(lm1, rng, n_boot, alternative):
    rows = []
    for ds in present(lm1):
        piv = lm1[lm1["dataset"] == ds].pivot_table(index="participant_id", columns="stimulus", values="score")
        for base in BASELINES:
            if PROPOSED not in piv or base not in piv:
                rows.append({"dataset": ds, "comparison": f"{PROPOSED} vs {base}", "n": 0})
                continue
            pair = piv[[PROPOSED, base]].dropna()
            d = (pair[PROPOSED] - pair[base]).to_numpy(float)
            row = {"dataset": ds, "comparison": f"{PROPOSED} vs {base}", "n": len(d),
                   "median_diff": float(np.median(d)) if len(d) else float("nan"),
                   "mean_diff": float(np.mean(d)) if len(d) else float("nan")}
            row["mean_diff_ci95_lo"], row["mean_diff_ci95_hi"] = bootstrap_ci(d, rng, n_boot)
            row["rank_biserial"] = rank_biserial(d)
            if len(d) >= 2 and np.any(d != 0):
                with warnings.catch_warnings():
                    warnings.simplefilter("ignore")
                    res = stats.wilcoxon(d, zero_method="wilcox", alternative=alternative)
                row["W"], row["p"] = float(res.statistic), float(res.pvalue)
            else:
                row["W"], row["p"] = float("nan"), float("nan")
            rows.append(row)
    df = pd.DataFrame(rows)
    if "p" in df:
        df["p_holm"] = holm(df["p"].to_numpy(float))
    return df


def mixed_model(df):
    """score ~ system * dataset, random intercepts for listener and clip (crossed),
    falling back to listener only. Returns (coefficient table, description)."""
    import statsmodels.formula.api as smf
    d = df[df["stimulus"].isin(SYSTEMS)].copy()
    if d["participant_id"].nunique() < 3:
        return None, "not fitted: fewer than 3 listeners"
    d["system"] = pd.Categorical(d["stimulus"], categories=SYSTEMS)
    dss = present(d)
    d["dataset"] = pd.Categorical(d["dataset"], categories=dss)
    formula = "score ~ C(system, Treatment('proposed_crm_v2'))" + (
        " * C(dataset, Treatment('%s'))" % dss[0] if len(dss) > 1 else "")
    lis = {"listener": "0 + C(participant_id)", "listener_x_system": "0 + C(participant_id):C(system)"}
    attempts = [
        ("random intercepts: listener, listener x system, clip, clip x system (crossed)",
         dict(groups=np.ones(len(d)), re_formula="0",
              vc_formula={**lis, "clip": "0 + C(clip)", "clip_x_system": "0 + C(clip):C(system)"})),
        ("random intercepts: listener, listener x system, clip (crossed)",
         dict(groups=np.ones(len(d)), re_formula="0", vc_formula={**lis, "clip": "0 + C(clip)"})),
        ("random intercepts: listener, listener x system",
         dict(groups=d["participant_id"], vc_formula={"listener_x_system": "0 + C(system)"})),
        ("random intercept: listener", dict(groups=d["participant_id"])),
    ]
    for desc, kw in attempts:
        try:
            with warnings.catch_warnings(record=True) as w:
                warnings.simplefilter("always")
                fit = smf.mixedlm(formula, d, **kw).fit(reml=True, method=["lbfgs", "powell"])
            msgs = [str(x.message).lower() for x in w]
            # statsmodels warns when the first optimizer fails and then retries with the next one;
            # only warnings after the last retry concern the fit that is returned
            retry = max((i for i, m in enumerate(msgs) if m.startswith("retrying")), default=-1)
            conv = bool(getattr(fit, "converged", True)) and not any("singular" in m for m in msgs) \
                and not any("converge" in m for m in msgs[retry + 1:])
            # a variance estimated at 0 (boundary) is a valid fit; keep the model and say so
            boundary = any("boundary" in m for m in msgs)
            if not conv and desc != attempts[-1][0]:
                continue
            fe = fit.fe_params
            ci = fit.conf_int().loc[fe.index]
            short = [re.sub(r"C\((\w+), Treatment\('[^']*'\)\)\[T\.([^\]]+)\]", r"\1[\2]", t) for t in fe.index]
            tab = pd.DataFrame({"term": short, "estimate": fe.values, "se": fit.bse_fe.values,
                                "ci95_lo": ci[0].values, "ci95_hi": ci[1].values,
                                "p": fit.pvalues.loc[fe.index].values})
            var = []
            if fit.k_re:
                var.append(("variance: listener", float(fit.cov_re.iloc[0, 0])))
            if fit.k_vc:
                var += [(f"variance: {n}", float(v)) for n, v in zip(fit.model.exog_vc.names, fit.vcomp)]
            var.append(("variance: residual", float(fit.scale)))
            tab = pd.concat([tab, pd.DataFrame({"term": [v[0] for v in var], "estimate": [v[1] for v in var]})],
                            ignore_index=True)
            return tab, f"{desc}; n = {len(d)} ratings, {d['participant_id'].nunique()} listeners" + (
                "" if conv else " (convergence warning)") + (
                " (a variance component is estimated at the boundary, about 0)" if boundary else "")
        except Exception as e:  # noqa: BLE001
            last = f"{desc}: {e}"
            continue
    return None, f"not fitted ({last})" if "last" in locals() else "not fitted"


# ----------------------------------------------------------------------------- report

def fmt(x, nd=1):
    if x is None or (isinstance(x, float) and math.isnan(x)):
        return "-"
    if isinstance(x, (int, np.integer)):
        return str(x)
    if isinstance(x, (float, np.floating)):
        return f"{x:.{nd}f}"
    return str(x)


def md_table(df, cols, nd=1, pcols=()):
    if df is None or len(df) == 0:
        return "(none)\n"
    out = ["| " + " | ".join(cols) + " |", "|" + "---|" * len(cols)]
    for _, r in df.iterrows():
        cells = []
        for c in cols:
            v = r.get(c, "")
            if c in pcols and isinstance(v, (float, np.floating)) and not math.isnan(v):
                cells.append(f"{v:.4f}" if v >= 0.0001 else f"{v:.1e}")
            else:
                cells.append(fmt(v, nd).replace("|", "\\|"))
        out.append("| " + " | ".join(cells) + " |")
    return "\n".join(out) + "\n"


def sort_stim(df, col="stimulus"):
    so = {s: i for i, s in enumerate(ORDER)}
    co = {s: i for i, s in enumerate(CRITERIA)}
    do = {s: i for i, s in enumerate(DATASETS + ["all"])}
    return df.assign(_c=df["criterion"].map(lambda s: co.get(s, 99)), _d=df["dataset"].map(lambda s: do.get(s, 99)),
                     _o=df[col].map(lambda s: so.get(s, 99))).sort_values(["_c", "_d", "_o"]).drop(
        columns=["_c", "_d", "_o"])


def vs_recording(lm, rng, n_boot):
    """Pages rated without a reference (externalisation): each condition minus the recording, per listener."""
    d = lm[lm["stimulus"] != "reference"]
    rows = []
    for (crit, ds), g in d.groupby(["criterion", "dataset"], sort=False):
        piv = g.pivot_table(index=["participant_id", "test_id"], columns="stimulus", values="score")
        if "recording" not in piv:
            continue
        for s in [c for c in ORDER if c in piv and c != "recording"]:
            x = (piv[s] - piv["recording"]).dropna().to_numpy(float)
            lo, hi = bootstrap_ci(x, rng, n_boot)
            rows.append({"criterion": crit, "dataset": ds, "stimulus": s, "n_listeners": len(x),
                         "median_diff": float(np.median(x)) if len(x) else float("nan"),
                         "mean_diff": float(np.mean(x)) if len(x) else float("nan"),
                         "ci95_lo": lo, "ci95_hi": hi})
    return pd.DataFrame(rows, columns=["criterion", "dataset", "stimulus", "n_listeners", "median_diff",
                                       "mean_diff", "ci95_lo", "ci95_hi"])


def halo(lm):
    """How closely a listener's session-2 attribute ratings follow their artefacts (session 2) and overall
    (session 1) ratings: Spearman r per listener over the system x dataset means, summarised over listeners."""
    d = lm[(lm["dataset"] != "all") & lm["stimulus"].isin(SYSTEMS)]
    wide = d.pivot_table(index=["participant_id", "dataset", "stimulus"], columns="criterion", values="score")
    rows = []
    for crit in ["tone_colour", "localisation", "externalisation"]:
        for other in ["artefacts", "overall"]:
            if crit not in wide or other not in wide:
                continue
            rs = []
            for _, g in wide[[crit, other]].dropna().groupby(level=0):
                if len(g) >= 4 and g[crit].nunique() > 1 and g[other].nunique() > 1:
                    rs.append(float(stats.spearmanr(g[crit], g[other])[0]))
            q1, med, q3 = np.percentile(rs, [25, 50, 75]) if rs else (float("nan"),) * 3
            rows.append({"attribute": crit, "compared_with": other, "n_listeners": len(rs),
                         "median_r": med, "q1": q1, "q3": q3})
    return pd.DataFrame(rows, columns=["attribute", "compared_with", "n_listeners", "median_r", "q1", "q3"])


def is_wired_off(u):
    """Robustness subset: wired headphones and spatial processing reported off."""
    return (str(u.questionnaire.get("headphones", "")) in WIRED_ANSWERS
            and str(u.questionnaire.get("spatial_processing", "")) == "off")


def analyse(a):
    configs = []
    cfg_paths = [Path(c) for c in a.config] if a.config else [c for c in DEFAULT_CONFIGS if c.exists()]
    for c in cfg_paths:
        configs.append(read_config(c))
    missing = [(Path(c.path).name, n, v) for c in configs for n, v in c.missing_exclusion]
    if missing:
        msg = ("rule 4: these excluding answers are not in the questionnaire: "
               + ", ".join(f"{f}: {n}={v}" for f, n, v in missing))
        if not a.allow_missing_exclusion_answers:
            sys.exit(f"{msg}\nFix the config or EXCLUDE_ANSWERS, or pass --allow-missing-exclusion-answers.")
        print("warning: " + msg, file=sys.stderr)
    units, problems, n_files = load_json(a.inputs)
    n_json = len(units)
    if a.ratings_csv:
        seen = {u.uuid for u in units}
        extra = [u for u in load_ratings_csv(a.ratings_csv) if u.uuid not in seen]
        attach_sheet_csvs(extra, a.participant_csv, a.headphone_csv)
        units += extra
    if not a.keep_test_runs:
        # researchers' own runs of the site (e.g. ?pid=TEST-01, docs/RESULTS_UPLOAD.md) are not data
        test_runs = [u for u in units if str(u.pid).upper().startswith("TEST")]
        if test_runs:
            print(f"ignored {len(test_runs)} test run(s) (participant id starting with TEST): "
                  + ", ".join(sorted({str(u.pid) for u in test_runs})), file=sys.stderr)
            units = [u for u in units if not str(u.pid).upper().startswith("TEST")]
    rows, kept, disregard, chosen, valid_by_unit = screen(units, configs, a)
    scr = pd.DataFrame(rows)

    # long table of valid original test pages of every chosen unit
    long_rows = []
    kept_ids = {id(u) for u in kept}
    noref = {c.test_id: c.no_reference for c in configs}
    for u in chosen:
        for pid_, page in valid_by_unit[id(u)].items():
            m = PAGE_RE.match(pid_)
            base = pid_[: -len("_repeat")] if m["rep"] else pid_
            for stim, v in page.items():
                # on a page without a reference button the hidden 'reference' is the recording, rated on its own
                name = "recording" if stim == "reference" and base in noref.get(u.test_id, ()) else stim
                long_rows.append({"participant_id": u.pid, "test_id": u.test_id, "page_id": pid_,
                                  "criterion": m["crit"], "dataset": m["ds"], "clip": m["clip"],
                                  "repeat": bool(m["rep"]), "stimulus": name, "score": v["score"],
                                  "plays": v.get("plays"), "moved": v.get("moved"),
                                  "kept": id(u) in kept_ids})
    long = pd.DataFrame(long_rows, columns=["participant_id", "test_id", "page_id", "criterion", "dataset",
                                            "clip", "repeat", "stimulus", "score", "plays", "moved", "kept"])
    use = long[long["kept"] & ~long["repeat"]]
    # per-listener means: criterion x dataset x stimulus; 'all' = mean of the dataset means
    lm = use.groupby(["participant_id", "test_id", "criterion", "dataset", "stimulus"],
                     as_index=False)["score"].mean()
    lm_all = lm.groupby(["participant_id", "test_id", "criterion", "stimulus"], as_index=False)["score"].mean()
    lm_all["dataset"] = "all"
    lm = pd.concat([lm, lm_all], ignore_index=True)
    rng = np.random.default_rng(a.seed)
    summ = summarise(lm, ["criterion", "dataset", "stimulus"], rng, a.n_boot) if len(lm) else pd.DataFrame()
    if len(summ):
        summ = sort_stim(summ)
    lm1 = lm[(lm["criterion"] == "overall") & (lm["dataset"] != "all")]
    conf = confirmatory(lm1, rng, a.n_boot, a.alternative) if len(lm1) else pd.DataFrame()
    # robustness check: the same tests on the listeners with wired headphones and spatial processing off
    s1_keys = set(zip(lm1["participant_id"], lm1["test_id"]))
    s1_units = [u for u in kept if (u.pid, u.test_id) in s1_keys]
    wired = {(u.pid, u.test_id) for u in s1_units if is_wired_off(u)}
    lm1w = lm1[[k in wired for k in zip(lm1["participant_id"], lm1["test_id"])]]
    conf_w = confirmatory(lm1w, np.random.default_rng(a.seed + 1), a.n_boot, a.alternative) if len(lm1w) \
        else pd.DataFrame()
    strict_out = {(r_["participant_id"], r_["test_id"]) for r_ in rows if STRICT_FLAG in (r_.get("flags") or "")}
    lm1s = lm1[[k not in strict_out for k in zip(lm1["participant_id"], lm1["test_id"])]]
    conf_s = confirmatory(lm1s, np.random.default_rng(a.seed + 3), a.n_boot, a.alternative) if len(lm1s) \
        else pd.DataFrame()
    equipment = pd.DataFrame([{"headphones": str(u.questionnaire.get("headphones", "")) or "(none)",
                               "spatial_processing": str(u.questionnaire.get("spatial_processing", "")) or "(none)"}
                              for u in s1_units], columns=["headphones", "spatial_processing"])
    ext = vs_recording(lm, np.random.default_rng(a.seed + 2), a.n_boot)
    hal = halo(lm)
    mm_tab, mm_desc = (None, "not fitted (--no-mixed-model)") if a.no_mixed_model else \
        mixed_model(use[use["criterion"] == "overall"]) if len(use) else (None, "not fitted: no data")
    return dict(configs=configs, missing_exclusion=missing, problems=problems, n_files=n_files, n_json=n_json, units=units,
                screening=scr, long=long, listener_means=lm, summary=summ, confirmatory=conf,
                confirmatory_wired=conf_w, confirmatory_strict=conf_s, n_strict_out=len(strict_out & s1_keys),
                n_s1=len(s1_units), equipment=equipment, ext=ext, halo=hal,
                mixed=(mm_tab, mm_desc), disregard=disregard)


def write_outputs(r, a):
    out = Path(a.out).expanduser()
    out.mkdir(parents=True, exist_ok=True)
    if len(r["screening"]):
        r["screening"] = r["screening"].sort_values(["test_id", "status", "participant_id"],
                                                    key=lambda c: c.map({"kept": 0, "excluded": 1,
                                                                         "duplicate": 2}).fillna(c)
                                                    if c.name == "status" else c, kind="stable")
    r["screening"].to_csv(out / "screening.csv", index=False)
    r["long"].to_csv(out / "scores_long.csv", index=False)
    r["listener_means"].to_csv(out / "listener_means.csv", index=False)
    r["summary"].to_csv(out / "summary.csv", index=False)
    r["confirmatory"].to_csv(out / "confirmatory.csv", index=False)
    r["confirmatory_wired"].to_csv(out / "confirmatory_wired.csv", index=False)
    r["confirmatory_strict"].to_csv(out / "confirmatory_strict.csv", index=False)
    r["ext"].to_csv(out / "externalisation_vs_recording.csv", index=False)
    r["halo"].to_csv(out / "halo.csv", index=False)
    mm_tab, mm_desc = r["mixed"]
    (mm_tab if mm_tab is not None else pd.DataFrame()).to_csv(out / "mixed_model.csv", index=False)

    scr, summ, conf = r["screening"], r["summary"], r["confirmatory"]
    cfg_ids = {c.test_id for c in r["configs"]}
    # session 2 (attribute pages) only exists in the v2 pilot configs; without it, its sections are left out
    has_s2 = bool(len(summ)) and bool((summ["criterion"] != "overall").any())
    s1 = "session-1 " if has_s2 else ""
    L = ["# Listening test results: " + (", ".join(f"`{i}`" for i in sorted(cfg_ids)) or "no config") + "\n"]
    L.append(f"Input: {r['n_files']} JSON files, {r['n_json']} sessions from JSON, "
             f"{len(r['units']) - r['n_json']} more from the ratings CSV. Configs: "
             + (", ".join(f"`{Path(c.path).name}` (testId `{c.test_id}`"
                          + (", headphone check" if c.has_headphone_check else "") + ")" for c in r["configs"])
                or "none (testIds and questionnaire values unknown)") + ".\n")
    for c in r["configs"]:
        if c.equipment_exclude:
            L.append(f"Equipment answers that exclude a session in `{c.test_id}`: "
                     + ", ".join(f"`{n}={v}`" for n, v, _ in c.equipment_exclude) + ".\n")
    for f, n, v in r["missing_exclusion"]:
        L.append(f"**Warning: `{f}` has no answer `{n}={v}`; rule 4 cannot exclude it.**\n")
    for p in r["problems"]:
        L.append(f"- input problem: {p}")
    L.append("\n## Screening\n")
    L.append("Per session of each listener. Rules in `analysis/README.md`. Test pages count originals only "
             "(repeats are used for the reliability column).\n")
    if r["disregard"]:
        L.append("Items where more than 25% of listeners rated the mid anchor above 90, not used for the "
                 "mid-anchor rule (BS.1534-3 4.1.2): " + ", ".join(f"`{t}:{p}`" for t, p in sorted(r["disregard"]))
                 + ".\n")
    # sessions of other tests (e.g. pilot rows in the same sheet) stay in screening.csv; the report only counts them
    other = scr[~scr["test_id"].isin(cfg_ids)] if len(scr) else scr
    scr = scr[scr["test_id"].isin(cfg_ids)] if len(scr) else scr
    if len(other):
        L.append("Not screened, testId not in the configs (listed in screening.csv): "
                 + ", ".join(f"`{k}` {v}" for k, v in other["test_id"].value_counts().sort_index().items()) + ".\n")
    if len(scr):
        L.append(md_table(scr, ["participant_id", "test_id", "valid_pages", "invalid_pages", "headphone_check",
                                "ref_below_90", "mid_anchor_above_90", "repeat_abs_diff", "status", "reasons",
                                "flags"]))
        for tid, g in scr[scr["status"] != "duplicate"].groupby("test_id"):
            L.append(f"- `{tid}`: {len(g)} listeners, {int((g['status'] == 'kept').sum())} kept, "
                     f"{int((g['status'] == 'excluded').sum())} excluded.")
            for col_, what in (("total_min", "from consent to the end"), ("rating_min", "on the rating pages")):
                v = pd.to_numeric(g[col_], errors="coerce").dropna() if col_ in g else pd.Series(dtype=float)
                if len(v):
                    L.append(f"  Time {what}: median {v.median():.0f} min (range {v.min():.0f}-{v.max():.0f}, "
                             f"{len(v)} sessions).")
    n1 = r["listener_means"].query("criterion == 'overall'")["participant_id"].nunique() if len(
        r["listener_means"]) else 0
    L.append("\n## " + ("Session 1: overall quality" if has_s2 else "Overall quality") + " (confirmatory)\n")
    if n1 < a.min_listeners:
        L.append(f"**Only {n1} listeners passed screening; the plan asks for at least {a.min_listeners} before the "
                 f"confirmatory tests are interpreted.**\n")
    L.append("Per-listener mean over the valid pages of each dataset, then across listeners: median and IQR "
             "(BS.1534-3 10.3), mean with a 95% bootstrap CI (listeners resampled). `all` is the mean of a "
             "listener's two dataset means.\n")
    cols = ["dataset", "stimulus", "n_listeners", "median", "q1", "q3", "iqr", "mean", "ci95_lo", "ci95_hi"]
    if len(summ):
        L.append(md_table(summ[summ["criterion"] == "overall"], cols))
    L.append(f"\n### Confirmatory tests\n\nPaired Wilcoxon signed-rank tests on the per-listener means "
             f"({a.alternative}), Holm correction over the {len(conf)} tests. Effect sizes: median paired "
             f"difference (proposed minus baseline, score points) and matched-pairs rank-biserial r "
             f"(+1: proposed rated higher by every listener).\n")
    L.append(md_table(conf, ["dataset", "comparison", "n", "median_diff", "mean_diff", "mean_diff_ci95_lo",
                             "mean_diff_ci95_hi", "rank_biserial", "W", "p", "p_holm"], nd=2,
                      pcols=("p", "p_holm")))
    conf_w, eq = r["confirmatory_wired"], r["equipment"]
    L.append(f"\n### Robustness check: strict BS.1534 hidden-reference rule\n\nThe same tests without the "
             f"{r['n_strict_out']} kept {s1}listeners who rated the hidden reference below 90 on more than 15% "
             f"of their pages, confusions with a version rated 90 or more included (the BS.1534-3 4.1.2 limit; the exclusion "
             f"rule of this test allows up to 20% and does not count confusions).\n")
    L.append(md_table(r["confirmatory_strict"], ["dataset", "comparison", "n", "median_diff", "mean_diff",
                                                 "mean_diff_ci95_lo", "mean_diff_ci95_hi", "rank_biserial", "W", "p",
                                                 "p_holm"], nd=2, pcols=("p", "p_holm")))
    L.append(f"\n### Robustness check: wired headphones, spatial processing off\n\nThe same tests on the "
             f"{int(conf_w['n'].max()) if len(conf_w) else 0} of {r['n_s1']} kept {s1}listeners who reported "
             f"wired headphones and spatial processing off. They check that wireless headphones and unknown "
             f"spatial processing do not change the conclusions; the tests above remain the confirmatory ones.\n")
    if len(eq):
        L.append(f"Kept {s1}listeners by answer: headphones "
                 + ", ".join(f"{k} {v}" for k, v in eq["headphones"].value_counts().items())
                 + "; spatial processing "
                 + ", ".join(f"{k} {v}" for k, v in eq["spatial_processing"].value_counts().items()) + ".\n")
    L.append(md_table(conf_w, ["dataset", "comparison", "n", "median_diff", "mean_diff", "mean_diff_ci95_lo",
                               "mean_diff_ci95_hi", "rank_biserial", "W", "p", "p_holm"], nd=2,
                      pcols=("p", "p_holm")))
    L.append("\n### Secondary: linear mixed model\n")
    L.append(f"`score ~ system * dataset` on the page-level ratings of the three systems (reference level: "
             f"{PROPOSED}, zhu). {mm_desc}. The listener x system intercepts keep a listener's repeated pages "
             f"from counting as independent evidence about a system difference; the clip x system intercepts "
             f"(when the model includes them) show whether system differences vary between clips. The "
             f"Wilcoxon tests above generalise over listeners for these clips only. Supporting analysis only; "
             f"the Wilcoxon tests are the confirmatory ones.\n")
    if mm_tab is not None:
        L.append(md_table(mm_tab, ["term", "estimate", "se", "ci95_lo", "ci95_hi", "p"], nd=2, pcols=("p",)))
    if has_s2:
        L.append("\n## Session 2: attributes (exploratory)\n")
        L.append("Same summary per attribute. No hypothesis tests are planned for session 2. Tone colour and "
                 "localisation are rated as the size of the difference from the reference (100 = no difference), "
                 "artefacts as how strong the added artefacts are (100 = none). Externalisation is rated without a reference, from 'far outside the "
                 "head' (100) to 'in the middle of the head' (0); the binaural recording is one of the rated versions "
                 "(`recording`).\n")
        if len(summ):
            s2 = summ[summ["criterion"] != "overall"]
            L.append(md_table(s2, ["criterion"] + cols))
        L.append("\n### Externalisation compared with the recording\n\nPer listener, each version minus the "
                 "binaural recording (score points; positive = heard further outside the head than the recording), "
                 "then median, mean and a 95% bootstrap CI over listeners.\n")
        L.append(md_table(r["ext"], ["criterion", "dataset", "stimulus", "n_listeners", "median_diff", "mean_diff",
                                     "ci95_lo", "ci95_hi"]))
        L.append("\n### Halo check\n\nPer listener, the Spearman correlation between an attribute and artefacts "
                 "(session 2) or overall quality (session 1), over the listener's six system x dataset means; median "
                 "and quartiles over listeners. Real differences between the systems also make attributes correlate, "
                 "but if an attribute follows artefacts or overall quality almost perfectly (r near 1 for most "
                 "listeners), listeners could not rate it separately and its results are not interpreted on their "
                 "own.\n")
        L.append(md_table(r["halo"], ["attribute", "compared_with", "n_listeners", "median_r", "q1", "q3"], nd=2))
    (out / "report.md").write_text("\n".join(L) + "\n", encoding="utf-8")
    return out / "report.md"


def build_parser():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("inputs", nargs="*", help="JSON files or folders")
    ap.add_argument("--ratings-csv", help="CSV export of the 'ratings' sheet")
    ap.add_argument("--participant-csv", help="CSV export of the 'participant' sheet (with --ratings-csv)")
    ap.add_argument("--headphone-csv", help="CSV export of the 'headphone_check' sheet (with --ratings-csv)")
    ap.add_argument("--config", action="append", help="session YAML (repeatable; default: the site's two)")
    ap.add_argument("--out", required=True,
                    help="output folder, outside any git work tree (it holds participant data)")
    ap.add_argument("--allow-out-in-git", action="store_true",
                    help="allow --out inside a git work tree (only a private, non-published repository)")
    ap.add_argument("--allow-missing-exclusion-answers", action="store_true",
                    help="run even if a value of EXCLUDE_ANSWERS is missing from a questionnaire (rule 4)")
    ap.add_argument("--keep-test-runs", action="store_true",
                    help="analyse sessions whose participant id starts with TEST (skipped by default)")
    ap.add_argument("--max-repeat-diff", type=float, default=20.0)
    ap.add_argument("--max-ref-miss-frac", type=float, default=0.20,
                    help="exclude a session if the hidden reference is <90 on more than this share of its pages "
                         "(default 0.20, i.e. 3 or more of 12; BS.1534-3 uses 0.15)")
    ap.add_argument("--exclude-unreliable", action="store_true")
    ap.add_argument("--min-page-s", type=float, default=20.0,
                    help="pages with less time on them are invalid (default 20 s, as in revision 2; 0 = off)")
    ap.add_argument("--min-listeners", type=int, default=12)
    ap.add_argument("--alternative", choices=["two-sided", "greater", "less"], default="two-sided")
    ap.add_argument("--n-boot", type=int, default=10000)
    ap.add_argument("--seed", type=int, default=20261008)
    ap.add_argument("--no-mixed-model", action="store_true")
    return ap


def main(argv=None):
    a = build_parser().parse_args(argv)
    if not a.inputs and not a.ratings_csv:
        build_parser().error("give JSON files/folders and/or --ratings-csv")
    g = git_root_of(Path(a.out))
    if g is not None and not a.allow_out_in_git:
        sys.exit(f"--out {a.out} is inside the git work tree {g}; results and reports hold participant data. "
                 f"Use a folder outside it (e.g. ~/foa2bin_report), or --allow-out-in-git for a private "
                 f"repository that is never published.")
    for i in [a.ratings_csv, a.participant_csv, a.headphone_csv, *a.inputs]:
        if i and git_root_of(Path(i)) == REPO:
            print(f"warning: input {i} is inside the site repository {REPO}; move participant data out of it "
                  f"so it is never committed and published", file=sys.stderr)
    r = analyse(a)
    path = write_outputs(r, a)
    scr = r["screening"]
    print(f"{len(scr)} sessions screened: "
          + ", ".join(f"{k} {v}" for k, v in scr["status"].value_counts().items()) if len(scr) else "no sessions")
    print(f"report: {path}")
    return r


if __name__ == "__main__":
    main()
