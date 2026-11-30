#!/usr/bin/env python3
"""Summarize the `claude -p` calls the counting shim captured (EVALUATION_PLAN_3H.md).

    python3 experiments/effects/call_summary.py <label> <shim.log> [out.jsonl]

The shim (SIGIL_CLAUDE_BIN -> claude-count) writes one line per call to <shim.log>
("HH:MM:SS n model") and the call's raw stream-json output to <shim.log>.d/<n>.out.
This keeps, per call, only what the evaluation reports: model, duration, turns,
tokens, cost the CLI reports (subscription calls bill nothing, so it is the API
list price), error flag and result size. Raw outputs stay out of the repo (MBs of
model text). Appends to out.jsonl (default experiments/effects/eval_runs/calls.jsonl).
"""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def one(path):
    init, res = {}, {}
    for line in open(path, errors="replace"):
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            d = json.loads(line)
        except Exception:
            continue
        if d.get("type") == "system" and d.get("subtype") == "init":
            init = d
        elif d.get("type") == "result":
            res = d
    u = res.get("usage") or {}
    return {"model": init.get("model"), "duration_ms": res.get("duration_ms"), "turns": res.get("num_turns"),
            "is_error": res.get("is_error"), "subtype": res.get("subtype"),
            "input_tokens": u.get("input_tokens"), "cache_read": u.get("cache_read_input_tokens"),
            "cache_write": u.get("cache_creation_input_tokens"), "output_tokens": u.get("output_tokens"),
            "cost_usd_list": res.get("total_cost_usd"), "result_chars": len(str(res.get("result") or ""))}


def main():
    label, log = sys.argv[1], sys.argv[2]
    out = sys.argv[3] if len(sys.argv) > 3 else os.path.join(HERE, "eval_runs", "calls.jsonl")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    rows = []
    for line in open(log):
        parts = line.split()
        if len(parts) < 3:
            continue
        t, n, alias = parts[0], parts[1], parts[2]
        p = os.path.join(log + ".d", n + ".out")
        r = {"run": label, "n": int(n), "time": t, "alias": alias}
        r.update(one(p) if os.path.exists(p) else {"note": "output not captured (shim had no tee yet)"})
        rows.append(r)
    refused = sum(1 for _ in open(log + ".refused")) if os.path.exists(log + ".refused") else 0
    with open(out, "a") as f:
        for r in rows:
            f.write(json.dumps(r) + "\n")
    tok = sum((r.get("output_tokens") or 0) for r in rows)
    print(f"{label}: {len(rows)} calls, {refused} refused at the cap, output tokens {tok}, "
          f"errors {sum(1 for r in rows if r.get('is_error'))} -> {out}")


if __name__ == "__main__":
    main()
