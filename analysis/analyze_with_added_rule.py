#!/usr/bin/env python3
"""The screening and confirmatory tests of analyze_results.py with one screening rule added to the analysis plan.

    python -I analysis/analyze_with_added_rule.py --ratings-csv data/ratings.csv \
        --participant-csv data/questionnaire.csv --headphone-csv data/headphone_check.csv \
        --out results/screening --allow-out-in-git

Takes the same options as analyze_results.py and writes the same files, plus added_rule.csv.

Added rule (a deviation from analysis/analysis_plan.md)
  A session is excluded if its hidden reference is rated below REF_LIMIT on at least MIN_SHARE of its valid test
  pages that have a reference (the pages rule 2 of the plan counts: original test pages, not training pages or
  repeats). The plan's rule 2 counts a page on which another version is rated 90 or more as a confusion, not a
  miss, because a version can sound almost identical to the reference (A2B on the Zhu clips). That rationale does
  not cover a hidden reference rated near 0, against the instruction on every test page to rate it 100, so the
  confusion clause does not apply to this rule. The rule and its two thresholds were set during data collection,
  after the first session that met it, when interim results with the plan's rules (the confirmatory tests
  included) had already been computed; for this reason the results with the plan's rules alone are reported next
  to the final ones (results/screening_as_planned/). The sessions that meet it are listed in added_rule.csv and marked in the
  reasons column of screening.csv; everything else is as in the plan.

How it is implemented
  analyze_results.py is the record of the plan and is not edited. This script loads it as a module and wraps its
  screen() function: the plan's screening runs unchanged, then the added rule is applied to its result (the
  session's row gets the reason and the session leaves the list of kept sessions). The module's analyse() and
  write_outputs() then run as they are, so the per-listener means, the confirmatory, strict and wired tests, the
  summaries, scores_long.csv and report.md all come from the module's own code, on the final set of kept
  sessions. Applying the rule at the screening step, rather than filtering the output files afterwards, keeps
  every output consistent with one set of kept sessions and copies no test code. Before running, the script
  checks that the module still has the functions and the return shape it relies on, and after running, that
  analyse() called the wrapped screen() exactly once; it stops if not.
"""

from __future__ import annotations

import csv
import importlib.util
import inspect
import sys
from pathlib import Path

# ---- the added rule: its two thresholds, in one place
REF_LIMIT = 10      # the hidden reference counts as "near 0" when rated below this
MIN_SHARE = 0.5     # ... on at least this share of the session's valid test pages with a reference
REASON = ("added rule (not in the analysis plan): hidden reference <{limit} on at least {share:.0%} of the valid test "
          "pages ({k}/{n})")

HERE = Path(__file__).resolve().parent
RECORD = HERE / "analyze_results.py"
NEEDED = ("screen", "analyse", "write_outputs", "main", "build_parser")


def load_record():
    spec = importlib.util.spec_from_file_location("analyze_results", RECORD)
    mod = importlib.util.module_from_spec(spec)
    sys.modules["analyze_results"] = mod          # its dataclasses look the module up by name
    spec.loader.exec_module(mod)
    missing = [n for n in NEEDED if not hasattr(mod, n)]
    if missing:
        sys.exit(f"{RECORD.name} no longer has {', '.join(missing)}; update {Path(__file__).name}")
    params = list(inspect.signature(mod.screen).parameters)
    if params != ["units", "configs", "a"]:
        sys.exit(f"{RECORD.name}: screen{tuple(params)} is not screen(units, configs, a); update {Path(__file__).name}")
    return mod


def ref_pages(valid, cfg):
    """The pages rule 2 of the plan counts: valid original test pages with a reference button."""
    noref = cfg.no_reference if cfg is not None else set()
    return [v for k, v in valid.items() if not k.endswith("_repeat") and "reference" in v and k not in noref]


def wrap_screen(mod, hits, calls):
    plan_screen = mod.screen

    def screen(units, configs, a):
        calls.append(1)
        out = plan_screen(units, configs, a)
        if not (isinstance(out, tuple) and len(out) == 5):
            sys.exit(f"{RECORD.name}: screen() no longer returns 5 values; update {Path(__file__).name}")
        rows, kept, disregard, chosen, valid_by_unit = out
        cfg_by_id = {c.test_id: c for c in configs}
        row_by_uuid = {r["uuid"]: r for r in rows if r.get("status") in ("kept", "excluded")}
        if any(k not in r for r in row_by_uuid.values() for k in ("status", "reasons", "participant_id", "test_id")):
            sys.exit(f"{RECORD.name}: the screening rows changed their columns; update {Path(__file__).name}")
        out_ids = set()
        for u in chosen:
            pages = ref_pages(valid_by_unit[id(u)], cfg_by_id.get(u.test_id))
            k = sum(v["reference"]["score"] < REF_LIMIT for v in pages)
            if not pages or k < MIN_SHARE * len(pages):
                continue
            r = row_by_uuid[u.uuid]
            kept_by_plan = r["status"] == "kept"
            reason = REASON.format(limit=REF_LIMIT, share=MIN_SHARE, k=k, n=len(pages))
            r["reasons"] = "; ".join(x for x in (r["reasons"], reason) if x)
            r["status"] = "excluded"
            out_ids.add(id(u))
            hits.append({"participant_id": u.pid, "test_id": u.test_id, "ref_pages": len(pages),
                         f"ref_below_{REF_LIMIT}": k, "kept_by_plan": kept_by_plan})
        return rows, [u for u in kept if id(u) not in out_ids], disregard, chosen, valid_by_unit

    mod.screen = screen


def write_rule_files(out, hits):
    """added_rule.csv: the thresholds, then one row per session that meets the rule."""
    with open(out / "added_rule.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["participant_id", "test_id", "ref_pages", "ref_below_limit", "kept_by_plan", "ref_limit",
                    "min_share"])
        for h in hits:
            w.writerow([h["participant_id"], h["test_id"], h["ref_pages"], h[f"ref_below_{REF_LIMIT}"],
                        str(h["kept_by_plan"]).lower(), REF_LIMIT, MIN_SHARE])
        if not hits:
            w.writerow(["", "", "", "", "", REF_LIMIT, MIN_SHARE])
    n_new = sum(h["kept_by_plan"] for h in hits)
    note = (f"\n## Added screening rule (deviation from the analysis plan)\n\n"
            f"A session is also excluded if its hidden reference is rated below {REF_LIMIT} on at least "
            f"{MIN_SHARE:.0%} of its valid test pages with a reference, confusions included. The rule is not in the "
            f"analysis plan; it and its thresholds were set during data collection, after the first such session, "
            f"when interim results with the plan's rules had already been computed. It applies to "
            f"{len(hits)} session(s), of which {n_new} would be kept by the plan's rules. The tables above use the "
            f"sessions kept after this rule; the results with the plan's rules alone are in "
            f"results/screening_as_planned/.\n")
    with open(out / "report.md", "a", encoding="utf-8") as f:
        f.write(note)


def main(argv=None):
    mod = load_record()
    hits, calls = [], []
    wrap_screen(mod, hits, calls)
    r = mod.main(argv)
    if len(calls) != 1:
        sys.exit(f"{RECORD.name} called screen() {len(calls)} times instead of once, so the added rule may not have "
                 f"been applied; update {Path(__file__).name}")
    write_rule_files(Path(mod.build_parser().parse_args(argv).out).expanduser(), hits)
    print(f"added rule: {len(hits)} session(s) meet it, {sum(h['kept_by_plan'] for h in hits)} of them kept by the plan")
    return r


if __name__ == "__main__":
    main()
