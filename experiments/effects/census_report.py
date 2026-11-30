#!/usr/bin/env python3
"""Phase 0 census report (EVALUATION_PLAN_3H.md). No model calls.

    python3 experiments/effects/census_report.py census_raw.jsonl [census.md] [tools.jsonl]

Reads the per-IR dump written by census.jac and answers: how much parallelism do
compiled skills expose, and why not more? Writes census.md (one table row per IR
plus totals, effect sources, unknown reasons, guards, issues, DLP candidates) and
tools.jsonl, the per-code-tool input that trace_effects.py (Phase 1) runs.
"""

import json
import os
import sys
from collections import Counter


def _why_key(w):
    w = str(w or "").strip()
    return (w.split("'")[0].strip() if "'" in w else w) or "?"


def summarize(r):
    nodes = [n for n in r.get("nodes", []) if isinstance(n, dict)]
    conc = r.get("conc") or {}
    stages = [list(s) for s in conc.get("stages", [])]
    multi = [s for s in stages if len(s) >= 2]
    segs = [list(s) for s in r.get("segments", [])]
    src = Counter()
    kinds = Counter()
    unknown_why = Counter()
    unknown_nodes = []
    for nid, effs in (r.get("effects") or {}).items():
        effs = effs or []
        s0 = str(effs[0].get("src", "")) if effs else "none"
        src[s0] += 1
        for e in effs:
            kinds[f"{e.get('kind')}:{e.get('mode')}"] += 1
        if any(e.get("src") == "default" and e.get("kind") == "proc" for e in effs):
            w = next((e.get("why") for e in effs if e.get("why")), "")
            unknown_why[_why_key(w)] += 1
            unknown_nodes.append((nid, w))
    tools_unknown = Counter()
    for tn, t in (r.get("tools") or {}).items():
        inf = t.get("inferred") or {}
        if inf.get("effects") is None:
            tools_unknown[_why_key(inf.get("why"))] += 1
    return {
        "name": os.path.relpath(r["ir"]) if os.path.isabs(r["ir"]) else r["ir"],
        "nodes": len(nodes),
        "segments": len(segs),
        "seg_max": max((len(s) for s in segs), default=0),
        "multi": multi,
        "widths": [len(s) for s in multi],
        "in_multi": sum(len(s) for s in multi),
        "lowered": r.get("lowered_stages", 0),
        "guarded": r.get("guarded_stages", 0),
        "lower_error": r.get("lower_error", ""),
        "src": src, "kinds": kinds,
        "unknown_why": unknown_why, "unknown_nodes": unknown_nodes,
        "tools": len(r.get("tools") or {}), "tools_unknown": tools_unknown,
        "issues": list(conc.get("issues", [])),
        "advisory": [o for o in conc.get("opportunities", []) if "unproven" in o],
        "dlp": list(conc.get("dlp", [])),
        "guards": conc.get("stage_guards") or {},
        "an_ms": r.get("analysis_ms", 0), "low_ms": r.get("lowering_ms", 0),
    }


def tool_rows(r):
    for tn, t in (r.get("tools") or {}).items():
        meta = t.get("meta") or {}
        body = str(meta.get("body") or "")
        if not body.strip() or str(meta.get("command") or "").strip():
            continue
        inf = t.get("inferred") or {}
        yield {"ir": r["ir"], "tool": str(tn), "sig": str(meta.get("sig") or ""),
               "params": list(t.get("params") or []), "body": body,
               "declared": list(meta.get("effects") or []),
               "inferred": inf.get("effects"), "why": str(inf.get("why") or "")}


def main():
    raw = sys.argv[1]
    out_md = sys.argv[2] if len(sys.argv) > 2 else "experiments/effects/census.md"
    out_tools = sys.argv[3] if len(sys.argv) > 3 else os.path.join(os.path.dirname(raw), "tools.jsonl")
    recs = [json.loads(l) for l in open(raw) if l.strip()]
    S = [summarize(r) for r in recs]
    with open(out_tools, "w") as f:
        nt = 0
        for r in recs:
            for row in tool_rows(r):
                f.write(json.dumps(row) + "\n")
                nt += 1
    tot_nodes = sum(s["nodes"] for s in S)
    tot_in = sum(s["in_multi"] for s in S)
    src = sum((s["src"] for s in S), Counter())
    why = sum((s["unknown_why"] for s in S), Counter())
    twhy = sum((s["tools_unknown"] for s in S), Counter())
    L = ["# Phase 0: parallelism census", "",
         f"{len(S)} compiled IRs, {tot_nodes} nodes. Produced by `census.jac` + `census_report.py`; no model calls.", "",
         "| IR | Nodes | Chain segs (max len) | Stages ≥2 (widths) | Steps in stages | Lowered stages | Guarded | Hard G6_PAR | Advisory | DLP cands | Analysis ms | Lowering ms |",
         "|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for s in S:
        L.append(f"| {s['name']} | {s['nodes']} | {s['segments']} ({s['seg_max']}) | {len(s['multi'])} ({', '.join(map(str, s['widths'])) or '—'}) | "
                 f"{s['in_multi']} / {s['nodes']} | {s['lowered']} | {s['guarded']} | {len(s['issues'])} | {len(s['advisory'])} | {len(s['dlp'])} | "
                 f"{s['an_ms']} | {s['low_ms']} |")
    L += ["", f"**Total:** {sum(len(s['multi']) for s in S)} stages of ≥2 steps, {tot_in} / {tot_nodes} steps "
          f"({(100.0 * tot_in / tot_nodes) if tot_nodes else 0:.1f}%) inside one; "
          f"{sum(s['lowered'] for s in S)} lowered as flow/wait, {sum(s['guarded'] for s in S)} behind a runtime alias guard; "
          f"lowering errors: {sum(1 for s in S if s['lower_error'])}.", "",
          "## How each node's effects were obtained", "",
          "| Source | Nodes |", "|---|---|"]
    for k, v in src.most_common():
        L.append(f"| {k} | {v} |")
    L += ["", "Nodes defaulted to unknown (top = `proc:exec`), by reason: " +
          (", ".join(f"{k} ({v})" for k, v in why.most_common()) or "none"), "",
          f"Code tools: {sum(s['tools'] for s in S)} ({nt} with a Python body, written to `{os.path.basename(out_tools)}` for Phase 1); "
          "inferred unknown, by reason: " + (", ".join(f"{k} ({v})" for k, v in twhy.most_common()) or "none"), ""]
    L += ["## Multi-step stages", ""]
    for s in S:
        for st in s["multi"]:
            g = s["guards"].get(st[0]) if isinstance(s["guards"], dict) else None
            L.append(f"- `{os.path.basename(s['name'])}`: {', '.join(st)}" + (f" (alias guard: {len(g)} pair(s))" if g else ""))
    if not any(s["multi"] for s in S):
        L.append("- none")
    L += ["", "## Hard and advisory G6_PAR notes", ""]
    for s in S:
        for i in s["issues"]:
            L.append(f"- hard, `{os.path.basename(s['name'])}`: {i[:220]}")
        for a in s["advisory"]:
            L.append(f"- advisory, `{os.path.basename(s['name'])}`: {a[:220]}")
    if not any(s["issues"] or s["advisory"] for s in S):
        L.append("- none")
    L += ["", "## Parallel-map (DLP) candidates (not lowered yet)", ""]
    for s in S:
        for d in s["dlp"]:
            L.append(f"- `{os.path.basename(s['name'])}`: {d.replace('G6_PAR-DLP: ', '')[:200]}")
    if not any(s["dlp"] for s in S):
        L.append("- none")
    L += ["", "## Unknown-effect nodes", ""]
    for s in S:
        for nid, w in s["unknown_nodes"]:
            L.append(f"- `{os.path.basename(s['name'])}` / `{nid}`: {w or '(no reason recorded)'}")
    if not any(s["unknown_nodes"] for s in S):
        L.append("- none")
    open(out_md, "w").write("\n".join(L) + "\n")
    print(f"{len(S)} IRs, {tot_nodes} nodes, {tot_in} in stages>=2, tools for tracer: {nt} -> {out_tools}; report -> {out_md}")


if __name__ == "__main__":
    main()
