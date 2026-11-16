#!/usr/bin/env python3
"""Make the public dataset from the private export of the results sheet.

    python tools/anonymise_sheet_export.py --ratings ratings.csv --participant participant.csv \
        --headphone headphone_check.csv --id-map id_map.csv [--new-id-map] --out data/

The inputs are CSV exports of the 'ratings', 'participant' and 'headphone_check' tabs of the
results sheet of the listening test (one row per rated condition, per questionnaire answer and
per headphone check). Only sessions of the main test (test id foa2bin_v4) are kept; the
researchers' own runs (participant ids starting with TEST) are dropped.

As promised in the consent form, the public files hold no technical information, no times of
day and no free text, and the participant codes are replaced with new numbers:
  - participant codes and session ids become L001, L002, ... in a random order, so that a public
    id says nothing about when the session took place. The private map (--id-map) records the
    numbers and keeps them stable when the script is re-run on a later export; it must stay
    outside the repository and must not be published. A new map is made only with --new-id-map
    (never over an existing file). Sessions that are new in a later export get the numbers after
    the existing ones, again in random order; before the data are first published, a new map for
    the final export numbers all sessions in one random order;
  - dropped: arrival times, completion times, browser and device, audio sample rate, headphone
    model, comments and the other free-text answers, recorded page errors;
  - kept: the ratings (page, condition, score, number of plays, whether the slider was moved),
    the time spent on each page rounded down to whole seconds (needed for the planned
    20 s page rule; rounding down keeps that rule's outcome), the closed questionnaire
    answers and the headphone check counts.
Column names stay those of the sheet, so analysis/analyze_results.py reads the public files
unchanged.

The map and the three inputs are refused if they lie inside this repository or inside --out.
Every check runs before anything is written; then the map is written, then the public files
(made in a temporary folder) are moved into --out.

Output (--out)
  ratings.csv          one row per rated condition. Sessions in the order of their public ids;
                       within a session, the row order of the sheet: the pages in the order they
                       were shown (training pages first, repeated pages last), which is the only
                       record of the page order. The script checks that order and warns about any
                       session that breaks it.
  questionnaire.csv    closed questionnaire answers (long: key, value).
  headphone_check.csv  headphone check counts (of the last attempt).
  sessions.csv         one row per published session:
                         player: which web player the session ran. The fixed player went live on
                           2026-11-16 at 11:49:10 UTC (PLAYER_FIXED_UTC below). The test page is a
                           single-page app that loads the player once, when it opens, so what counts
                           is when the session started. The start is not recorded; its latest
                           possible value is the completion time minus the total time on the rating
                           pages (per page the largest recorded time, in raw ms, summed over all
                           pages, training and repeated pages included; a page without a time counts
                           as 0). 'fixed' if that latest possible start is at least PLAYER_CACHE_MIN
                           (10) minutes after the update went live, because GitHub Pages lets
                           browsers cache the page for up to 10 minutes and a page opened earlier
                           may still have loaded the original scripts; 'original' otherwise; empty
                           if the completion time is missing. Residual uncertainty: the time on the
                           consent, instruction, headphone-check and questionnaire pages is not
                           recorded, so every session started earlier than this bound. A 'fixed'
                           session may therefore still have run the original player, and an
                           'original' session whose bound lies less than 10 minutes after the update
                           may have run the fixed one;
                         headphone_model_note: what the free-text headphone model says about the
                           connection, from a table of Bluetooth model names (BT_MODELS below):
                           'bluetooth_only_model', 'bluetooth_model_with_cable' (the model also
                           plays over a cable), 'bluetooth_model_cable_unknown' (depends on the
                           variant), 'none' (no Bluetooth model recognised) or empty (no model
                           given). The text itself is never written.
  session_counts.csv   counts over all published sessions (columns variable, level, n, value),
                       for the parts of the technical and free-text answers the paper reports:
                         browser_family     chromium / firefox / safari / not_named, from the
                                            free-text browser answer (BROWSER_FAMILIES below);
                         sample_rate_khz    Web Audio context sample rate, in kHz
                                            ('not_recorded' if missing);
                         pilot_sessions     sessions of the earlier pilot version (other test ids;
                                            not published), level 'other_test_ids';
                         collection_date    level 'first' / 'last': the first and the last date
                                            (UTC, date only) on which a published session was
                                            completed; the date is in the 'value' column and n is
                                            empty.
"""
import argparse
import csv
import random
import re
import shutil
import sys
import tempfile
from datetime import datetime, timedelta, timezone
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
TEST_ID = "foa2bin_v4"
QUESTION_KEYS = ["age", "hearing", "music", "audio", "spatial", "tests", "headphones",
                 "spatial_processing", "environment"]   # closed questions only
RATING_COLS = ["test_id", "uuid", "participant_id", "trial_id", "trial_type", "stimulus", "score",
               "time", "plays", "moved"]
HEADPHONE_COLS = ["test_id", "uuid", "participant_id", "lr_correct", "lr_total", "antiphase_correct",
                  "antiphase_total", "passed", "attempts"]
SESSION_COLS = ["participant_id", "player", "headphone_model_note"]
COUNT_COLS = ["variable", "level", "n", "value"]
MAP_COLS = ["uuid", "public_id", "participant_id", "first_received_at"]
INPUT_COLS = {"ratings": ["received_at", *RATING_COLS],
              "participant": ["test_id", "uuid", "participant_id", "key", "value"],
              "headphone": HEADPHONE_COLS}

# The fixed web player went live at this moment (repository avarig-listening-test, commit a60d662,
# pushed to GitHub Pages); a design fact, not data. GitHub Pages serves the HTML with
# Cache-Control max-age=600, so a page opened up to 10 minutes later may still have used the old
# scripts; only a session whose latest possible start lies at least this long after the update
# counts as having run the fixed player.
PLAYER_FIXED_UTC = datetime(2026, 11, 16, 11, 49, 10, tzinfo=timezone.utc)
PLAYER_CACHE_MIN = 10

# Browser family from the free-text "browser and computer" answer, as reported in the paper:
# Firefox forks first, then Chromium-based browsers ("chr[a-z]?om" also catches one-letter typos),
# then Safari. First match wins.
BROWSER_FAMILIES = [
    ("firefox", r"firefox|librewolf|iceraven|waterfox|floorp|\bzen\b|mullvad|tor browser|pale ?moon|seamonkey"),
    ("chromium", r"chr[a-z]?om|brave|\bedge\b|\bopera\b|\bopr\b|vivaldi|falkon|\barc\b|yandex|samsung internet|thorium"),
    ("safari", r"safari|orion"),
]

# Headphone models that are Bluetooth-only or mainly Bluetooth, matched against the lower-cased
# free-text model. cable: True if the model also plays over a cable (3.5 mm or USB audio), so a
# "wired" questionnaire answer may still be right; False if it has no cable input; None if that
# depends on the exact variant. First matching row wins.
BT_MODELS = [
    ("Sony WH-1000XM", True, r"wh[- ]?1000|1000 ?x ?m[0-9]|\bxm[2-6]\b"),
    ("Sony WH-ULT / ULT Wear", True, r"wh[- ]?ult|ult ?wear|\bult ?900"),
    ("Sony WH-CH / WH-XB / WH-H", None, r"wh[- ]?(ch|xb|h)[0-9]"),
    ("Sony true-wireless (WF, LinkBuds)", False, r"\bwf[- ]?[0-9a-z]|linkbuds"),
    ("Bose QuietComfort earbuds", False, r"(quiet ?comfort|\bqc) ?(ultra )?earbuds"),
    ("Bose QC 35/45/Ultra/SE, Bose 700", True, r"(quiet ?comfort|\bqc) ?(35|45|ultra|se)\b|bose (nc ?)?700"),
    ("Apple AirPods Max", True, r"air ?pods ?(pro ?)?max"),
    ("Apple AirPods, Beats earbuds", False, r"air ?pods|powerbeats|beats (fit|flex)|studio buds"),
    ("Beats Studio / Solo", True, r"beats (studio|solo) ?(3|4|pro|wireless)"),
    ("Sennheiser Momentum (wireless)", True, r"momentum ?(3|4|wireless)"),
    ("Sennheiser BT models", None, r"hd ?[0-9]{3} ?bt|hd ?4\.[0-9]0|pxc ?550|accentum"),
    ("Jabra Evolve 65/75/85, Elite 45h/85h", True, r"evolve ?2? ?(65|75|85)|elite ?(45|85) ?h"),
    ("Jabra Elite earbuds", False, r"jabra elite"),
    ("JBL Tune 5x0BT", False, r"tune ?5[1-9]0(?! ?c\b)"),   # not the wired USB-C Tune 5x0C
    ("JBL Tune 7x0 / NC", True, r"tune ?(7[0-9]0|[0-9]{3} ?nc)"),
    ("Bowers & Wilkins PX", True, r"\bpx ?[5-8]\b"),
    ("Other true-wireless earbuds", False, r"galaxy buds|freebuds|nothing ear|earbuds|\btws\b"),
    ("Named as Bluetooth / wireless", None, r"bluetooth|wireless|bezprzew|\bbt\b|[0-9]bt\b"),
]


def arrival(s):
    """Arrival time as sortable ISO text; the sheet exports either ISO or dd/mm/yyyy hh:mm:ss."""
    s = s.strip()
    if len(s) >= 10 and s[2] == "/" and s[5] == "/":
        return f"{s[6:10]}-{s[3:5]}-{s[0:2]}{s[10:]}"
    return s


def read(path):
    with open(path, newline="", encoding="utf-8-sig") as fh:
        return list(csv.DictReader(fh))


def write(path, cols, rows, label=None):
    with open(path, "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=cols, lineterminator="\n")
        w.writeheader()
        w.writerows(rows)
    print(f"wrote {label or path} ({len(rows)} rows)")


def inside(path, folder):
    """True if path (resolved, symbolic links followed) is folder or lies below it."""
    p, f = Path(path).expanduser().resolve(), Path(folder).expanduser().resolve()
    return p == f or f in p.parents


def answer(text):
    """A free-text answer, or None when empty (an export cell of 'NA' counts as empty, as in R's readr)."""
    t = (text or "").strip()
    return None if t in ("", "NA") else t


def browser_family(text):
    t = (answer(text) or "").lower()
    return next((fam for fam, pat in BROWSER_FAMILIES if re.search(pat, t)), "not_named")


def headphone_model_note(text):
    t = answer(text)
    if t is None:
        return ""
    hit = next((cable for _, cable, pat in BT_MODELS if re.search(pat, t.lower())), "no match")
    return {"no match": "none", True: "bluetooth_model_with_cable", False: "bluetooth_only_model",
            None: "bluetooth_model_cable_unknown"}[hit]


def utc_time(text):
    """ISO 8601 UTC text as the sheet stores it ('2026-11-16T11:49:10.123Z'), or None if it has another form."""
    m = re.fullmatch(r"(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,6}))?(?:Z|\+00:?00)", text)
    if not m:
        return None
    y, mo, d, h, mi, s, frac = m.groups()
    return datetime(int(y), int(mo), int(d), int(h), int(mi), int(s), int((frac or "0").ljust(6, "0")),
                    tzinfo=timezone.utc)


def player(completed_at_utc, rating_ms):
    """'fixed' if the latest possible start (completion minus the time on the rating pages) is at least
    PLAYER_CACHE_MIN minutes after the fixed player went live, 'original' otherwise, '' without a completion time.
    The start itself is earlier than this bound (the time on the other pages is not recorded)."""
    t = answer(completed_at_utc)
    if t is None:
        return ""
    done = utc_time(t)
    if done is None:
        raise ValueError("completed_at_utc is not ISO 8601 UTC text")
    latest_start = done - timedelta(milliseconds=rating_ms)
    return "fixed" if latest_start >= PLAYER_FIXED_UTC + timedelta(minutes=PLAYER_CACHE_MIN) else "original"


def khz(rate_hz):
    t = answer(rate_hz)
    if t is None:
        return "not_recorded"
    return f"{float(t) / 1000:g}"


def page_order_ok(trial_ids):
    """Pages in the order of their first row: training pages first, repeated pages last."""
    pages = list(dict.fromkeys(trial_ids))
    train = [i for i, p in enumerate(pages) if p.startswith("training")]
    rep = [i for i, p in enumerate(pages) if p.endswith("_repeat")]
    rest = [i for i, p in enumerate(pages) if not p.endswith("_repeat")]
    return train == list(range(len(train))) and (not rep or not rest or min(rep) > max(rest))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--ratings", required=True)
    ap.add_argument("--participant", required=True)
    ap.add_argument("--headphone", required=True)
    ap.add_argument("--id-map", required=True,
                    help="private CSV of session ids and public ids; must exist unless --new-id-map is given")
    ap.add_argument("--new-id-map", action="store_true",
                    help="make a new map at --id-map (refused if that file exists)")
    ap.add_argument("--out", required=True, help="folder for the public CSV files")
    a = ap.parse_args()

    # ---- paths: private files never inside the repository or the output folder ---------------------------------
    mp, out = Path(a.id_map).expanduser(), Path(a.out).expanduser()
    for what, p in (("--id-map", mp), ("--ratings", a.ratings), ("--participant", a.participant),
                    ("--headphone", a.headphone)):
        for folder, name in ((REPO, "the repository"), (out, "--out")):
            if inside(p, folder):
                sys.exit(f"{what} {p} is inside {name} ({folder}); keep the private files outside it")
    for what, p in (("--ratings", a.ratings), ("--participant", a.participant), ("--headphone", a.headphone)):
        if not Path(p).is_file():
            sys.exit(f"{what} {p} does not exist")
    if a.new_id_map and mp.exists():
        sys.exit(f"--new-id-map: {mp} exists; give a new path (an existing map is never overwritten)")
    if not a.new_id_map and not mp.is_file():
        sys.exit(f"--id-map {mp} does not exist; check the path, or give --new-id-map to make a new map there")

    # ---- inputs ---------------------------------------------------------------------------------------------------
    tables = {"ratings": read(a.ratings), "participant": read(a.participant), "headphone": read(a.headphone)}
    for name, rows in tables.items():
        missing = [c for c in INPUT_COLS[name] if rows and c not in rows[0]]
        if not rows or missing:
            sys.exit(f"--{name} {getattr(a, name)}: " + (f"missing columns {', '.join(missing)}" if rows else "no rows"))

    def not_test_run(r):
        return not r["participant_id"].upper().startswith("TEST")

    def main_test(r):
        return r["test_id"] == TEST_ID and not_test_run(r)

    all_ratings = tables["ratings"]
    ratings = [r for r in all_ratings if main_test(r)]
    quest = [r for r in tables["participant"] if main_test(r)]
    hp = [r for r in tables["headphone"] if main_test(r)]
    if not ratings:
        sys.exit(f"--ratings {a.ratings}: no rows of test {TEST_ID}")

    # ---- public ids: a random order, kept stable by the private map -----------------------------------------------
    old_map = [] if a.new_id_map else read(mp)
    if old_map and [c for c in MAP_COLS if c not in old_map[0]]:
        sys.exit(f"--id-map {mp}: expected the columns {', '.join(MAP_COLS)}")
    old_map = [{c: r[c] for c in MAP_COLS} for r in old_map]
    by_arrival = [r["public_id"] for r in sorted(old_map, key=lambda r: (r["first_received_at"], r["uuid"]))]
    if len(old_map) >= 8 and by_arrival == sorted(by_arrival):
        # numbered by arrival (as an earlier version of this script did): the ids would give away the order
        sys.exit(f"--id-map {mp}: its public ids follow the order in which the sessions arrived. "
                 f"Make a new map at a new path with --new-id-map, so that the ids are in a random order.")
    idmap = {r["uuid"]: r["public_id"] for r in old_map}
    first_seen = {}
    for r in ratings:
        t = arrival(r["received_at"])
        if r["uuid"] not in first_seen or t < first_seen[r["uuid"]]:
            first_seen[r["uuid"]] = t
    new = sorted(u for u in first_seen if u not in idmap)
    random.SystemRandom().shuffle(new)
    n = max([int(v[1:]) for v in idmap.values()] or [0])
    for k, u in enumerate(new, start=n + 1):
        idmap[u] = f"L{k:03d}"
    pid_of = {}
    for r in ratings:
        pid_of.setdefault(r["uuid"], r["participant_id"])
    map_rows = old_map + [{"uuid": u, "public_id": idmap[u], "participant_id": pid_of[u],
                           "first_received_at": first_seen[u]} for u in new]
    map_rows.sort(key=lambda r: r["public_id"])

    unknown = {r["uuid"] for r in quest + hp} - set(first_seen)
    if unknown:
        sys.exit(f"questionnaire or headphone rows without ratings: {len(unknown)} session(s)")

    def anon(r):
        pid = idmap[r["uuid"]]
        return {"test_id": r["test_id"], "uuid": pid, "participant_id": pid}

    # ---- the public tables ----------------------------------------------------------------------------------------
    # ratings: the sheet's row order is the presentation order within each session, so it is kept within a session;
    # the sessions are sorted by public id (a stable sort), so their order says nothing about when they arrived
    pub_r = []
    for r in ratings:
        t = float(r["time"]) if r["time"] not in ("", None) else None
        pub_r.append({**anon(r), "trial_id": r["trial_id"], "trial_type": r["trial_type"],
                      "stimulus": r["stimulus"], "score": r["score"],
                      "time": "" if t is None else int(t // 1000) * 1000,   # whole seconds, in ms
                      "plays": r["plays"], "moved": r["moved"]})
    pub_r.sort(key=lambda r: r["participant_id"])
    by_session = {}
    for r in pub_r:
        by_session.setdefault(r["participant_id"], []).append(r["trial_id"])
    bad = sorted(s for s, pages in by_session.items() if not page_order_ok(pages))

    pub_q = [{**anon(r), "key": r["key"], "value": r["value"]} for r in quest if r["key"] in QUESTION_KEYS]
    pub_q.sort(key=lambda r: (r["participant_id"], QUESTION_KEYS.index(r["key"])))

    pub_h = [{**anon(r), **{k: r[k] for k in HEADPHONE_COLS[3:]}} for r in hp]
    pub_h.sort(key=lambda r: r["participant_id"])

    # per session: the first answer of each key (as the analysis does), for the derived columns only
    answers = {}
    for r in quest:
        answers.setdefault(idmap[r["uuid"]], {}).setdefault(r["key"], r["value"])
    # time on the rating pages per session, raw ms (not the rounded public value): per page the largest recorded
    # time, summed over all pages (training and repeated pages included); a page without a time counts as 0
    page_ms = {}
    for r in ratings:
        t = answer(r["time"])
        if t is not None:
            key = (idmap[r["uuid"]], r["trial_id"])
            page_ms[key] = max(page_ms.get(key, 0.0), float(t))
    rating_ms = {}
    for (s, _), ms in page_ms.items():
        rating_ms[s] = rating_ms.get(s, 0.0) + ms
    sessions = sorted(by_session)
    pub_s = []
    for s in sessions:
        try:
            pl = player(answers.get(s, {}).get("completed_at_utc"), rating_ms.get(s, 0.0))
        except ValueError as e:
            sys.exit(f"session {s}: {e}; nothing was written")
        pub_s.append({"participant_id": s, "player": pl,
                      "headphone_model_note": headphone_model_note(answers.get(s, {}).get("headphone_model"))})

    # counts over all published sessions
    def counts(variable, values, levels):
        extra = sorted(set(values) - set(levels))
        return [{"variable": variable, "level": lv, "n": values.count(lv), "value": ""} for lv in levels + extra]

    fams = [browser_family(answers.get(s, {}).get("browser_device")) for s in sessions]
    rates = [khz(answers.get(s, {}).get("audio_context_rate_hz")) for s in sessions]
    rate_levels = sorted({x for x in rates if x != "not_recorded"}, key=float)
    rate_levels += ["not_recorded"] if "not_recorded" in rates else []
    pilot = {(r["test_id"], r["uuid"]) for r in all_ratings
             if r["test_id"] != TEST_ID and r["test_id"].startswith("foa2bin_") and not_test_run(r)}
    dates = sorted(t[:10] for s in sessions if (t := answer(answers.get(s, {}).get("completed_at_utc"))))
    pub_c = (counts("browser_family", fams, ["chromium", "firefox", "safari", "not_named"])
             + counts("sample_rate_khz", rates, rate_levels)
             + [{"variable": "pilot_sessions", "level": "other_test_ids", "n": len(pilot), "value": ""}])
    if dates:
        pub_c += [{"variable": "collection_date", "level": "first", "n": "", "value": dates[0]},
                  {"variable": "collection_date", "level": "last", "n": "", "value": dates[-1]}]

    # ---- write: the map first (all checks have passed), then the public files ------------------------------------
    # A failure after the map is written leaves data/ as it was; a re-run then reuses the map.
    if new or a.new_id_map:
        mp.parent.mkdir(parents=True, exist_ok=True)
        tmp_map = mp.with_name(mp.name + ".tmp")
        write(tmp_map, MAP_COLS, map_rows, label=mp)
        tmp_map.replace(mp)
        if old_map:
            print(f"note: {len(new)} new session(s) get the ids after the existing ones "
                  f"(L{n + 1:03d}-L{n + len(new):03d}), so they can be told apart as later sessions. Unless ids of "
                  f"this map have been published, make a new map for the published data (--new-id-map).",
                  file=sys.stderr)
    else:
        print(f"id map unchanged ({len(map_rows)} sessions): {mp}")

    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        files = [("ratings.csv", RATING_COLS, pub_r),
                 ("questionnaire.csv", ["test_id", "uuid", "participant_id", "key", "value"], pub_q),
                 ("headphone_check.csv", HEADPHONE_COLS, pub_h),
                 ("sessions.csv", SESSION_COLS, pub_s),
                 ("session_counts.csv", COUNT_COLS, pub_c)]
        for name, cols, rows in files:
            write(tmp / name, cols, rows, label=out / name)
        for name, _, _ in files:
            shutil.move(str(tmp / name), str(out / name))

    if bad:
        print(f"warning: {len(bad)} session(s) do not list the training pages first and the repeated pages last: "
              f"{', '.join(bad)}; the page-position check of the analysis will be skipped", file=sys.stderr)
    else:
        print(f"page order: all {len(by_session)} sessions list the training pages first and the repeated pages last")
    print(f"{len(sessions)} sessions, public ids {sessions[0]}..{sessions[-1]}")


if __name__ == "__main__":
    main()
