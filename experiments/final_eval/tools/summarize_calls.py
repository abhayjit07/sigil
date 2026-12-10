#!/usr/bin/env python3
"""Summarize every `claude -p` call the counting shim captured in the final evaluation.

    python3 experiments/final_eval/tools/summarize_calls.py

Reads WORK/calls/<ID>_<task>.log (record phase) and WORK/calls/live_<ID>_<task>_<cfg>_<run>.log
(live phase), reuses experiments/effects/call_summary.one() for the per-call fields
(model, duration, turns, tokens, list-price cost, error), and REWRITES
experiments/final_eval/runs/calls.jsonl (idempotent: one row per captured call).
Raw stream-json outputs stay in WORK (MBs of model text), out of the repo.
"""

import glob
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
FE = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(os.path.dirname(FE), "effects"))
import call_summary  # noqa: E402

WORK = os.environ.get("FE_WORK", "/private/tmp/claude-501/s/568147668770/scratchpad/fe_work")


def main():
    out = os.path.join(FE, "runs", "calls.jsonl")
    rows = []
    for log in sorted(glob.glob(os.path.join(WORK, "calls", "*.log"))):
        base = os.path.basename(log)[:-4]
        phase = "live" if base.startswith("live_") else ("smoke" if base.startswith("smoke_") else "record")
        for line in open(log):
            parts = line.split()
            if len(parts) < 3:
                continue
            t, n, alias = parts[0], parts[1], parts[2]
            p = os.path.join(log + ".d", n + ".out")
            r = {"phase": phase, "log": base, "n": int(n), "time": t, "alias": alias}
            r.update(call_summary.one(p) if os.path.exists(p) else {"note": "output not captured"})
            rows.append(r)
        if os.path.exists(log + ".refused"):
            for line in open(log + ".refused"):
                rows.append({"phase": phase, "log": base, "refused": line.strip()})
    with open(out, "w") as f:
        for r in rows:
            f.write(json.dumps(r) + "\n")
    calls = [r for r in rows if "refused" not in r]
    for ph in ("record", "live", "smoke"):
        cs = [r for r in calls if r["phase"] == ph]
        if cs:
            print(f"{ph}: {len(cs)} calls, errors {sum(1 for r in cs if r.get('is_error'))}, "
                  f"in {sum(r.get('input_tokens') or 0 for r in cs)}, "
                  f"cache_read {sum(r.get('cache_read') or 0 for r in cs)}, "
                  f"out {sum(r.get('output_tokens') or 0 for r in cs)}, "
                  f"refused {sum(1 for r in rows if r['phase'] == ph and 'refused' in r)}")
    print("->", out)


if __name__ == "__main__":
    main()
