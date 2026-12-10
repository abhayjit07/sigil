#!/usr/bin/env python3
"""Build every results table of the final evaluation from the raw rows.

    python3 experiments/final_eval/make_tables.py

Inputs (all under experiments/final_eval/):
  authoring/*.json              one per blind author (cost, validation rounds)
  runs/setup.jsonl              lowering of every IR x configuration (jac check)
  results/census.jsonl          our analysis, as the lowering calls it (effects + carries-only)
  results/census_stripped.jsonl the same IRs with every declared `effects:` removed
  results/census_upstream.jsonl upstream c62f8b4's advisory G6_PAR opportunities
  results/oracle_map.json       pre-registered oracle, mapped onto the authored node ids
  runs/record.jsonl, runs/replay.jsonl, runs/live.jsonl, runs/calls.jsonl
Outputs: results/*.md and results/summary.json.
"""

import glob
import json
import os
import re
import statistics

HERE = os.path.dirname(os.path.abspath(__file__))
RES = os.path.join(HERE, "results")
RUNS = os.path.join(HERE, "runs")
CONFIGS = ["upstream", "seq", "carries", "effects"]


def jl(path):
    if not os.path.exists(path):
        return []
    out = []
    for l in open(path):
        l = l.strip()
        if l:
            try:
                out.append(json.loads(l))
            except Exception:
                pass
    return out


def key_of(path):
    b = os.path.basename(path).replace(".agir", "")
    m = {"hipaa-compliance": "H00r", "grep_summary": "R_grep", "contact_to_csv": "R_contact",
         "writing-plans": "R_wp", "csv-clean": "R_csv"}
    return m.get(b, b)


def gmean(xs):
    xs = [x for x in xs if x and x > 0]
    return statistics.geometric_mean(xs) if xs else None


def f2(x, suf=""):
    return "—" if x is None else f"{x:.2f}{suf}"


def multi(stages):
    return [list(s) for s in (stages or []) if len(s) >= 2]


def stage_str(stages):
    return "; ".join("∥".join(s) for s in multi(stages)) or "—"


# ---------------------------------------------------------------------------
def authoring_table(census):
    rows = []
    for p in sorted(glob.glob(os.path.join(HERE, "authoring", "*.json"))):
        a = json.load(open(p))
        c = census.get(a["id"], {})
        nodes = c.get("nodes", [])
        model = sum(1 for n in nodes if str(n.get("type")) in ("SELECT", "EXTRACT", "MUTATE", "GENERATE", "DELEGATE"))
        effs = c.get("effects", {})
        src = {}
        for nid, el in effs.items():
            for e in el or []:
                s = e.get("src", "?") if isinstance(e, dict) else "?"
                src[s] = src.get(s, 0) + 1
        rows.append(a | {"nodes": len(nodes), "model_nodes": model, "tools": len(c.get("tools", {})),
                         "effect_src": src})
    L = ["# AG-IR generation: Claude Code subagents as Sigil's DIRECT front-end", "",
         "Each IR was written by one blind Claude Code subagent (Opus 5.5) from the same inputs Sigil's direct front-end gives its model "
         "(`author_agir_direct` instruction, `writing-ag-ir.md`, two golden IRs, the SKILL.md), plus a mechanical validator "
         "(parse, lower, `jac check`, residual gates G4/G4_INPUT/constraints/G6_ENV/G6_PAR-hard; no model) it could run at most 3 times. "
         "Tokens, tool calls and time are the subagent's own usage report.", "",
         "| IR | Tokens | Tool calls | Time s | Validation runs | First run | Final | Nodes (model) | Tools | Effect sources (declared / inferred / default) |",
         "|---|---|---|---|---|---|---|---|---|---|"]
    for r in rows:
        es = r["effect_src"]
        first = "VALID, 0 findings" if r["validation_runs"] == 1 else (r.get("first_run") or "")
        L.append(f"| {r['id']} | {r['subagent_tokens']:,} | {r['tool_uses']} | {r['duration_ms'] / 1000:.0f} | {r['validation_runs']} | "
                 f"{first} | {r['final']} | {r['nodes']} ({r['model_nodes']}) | {r['tools']} | "
                 f"{es.get('declared', 0)} / {es.get('inferred', 0)} / {es.get('default', 0)} |")
    if rows:
        tok = [r["subagent_tokens"] for r in rows]
        sec = [r["duration_ms"] / 1000 for r in rows]
        L += ["", f"**{len(rows)} IRs:** {sum(1 for r in rows if r['final'] == 'VALID')} VALID; "
              f"{sum(1 for r in rows if r['validation_runs'] == 1)} valid and gate-clean on the first validation run. "
              f"Median {statistics.median(tok):,.0f} tokens (range {min(tok):,}–{max(tok):,}), "
              f"median {statistics.median(sec):.0f} s (range {min(sec):.0f}–{max(sec):.0f} s) per IR.", "",
              "For comparison, the logged raise2 compile of the same hipaa skill (2026-11-30, `claude-cc/sonnet`): "
              "46 model calls, 2.08M input + 213k output tokens, 1014 s of model time, plus a graph-store failure that lost the result."]
    return L, rows


# ---------------------------------------------------------------------------
def static_table(census, stripped, upstream, setup, omap):
    L = ["# Static analysis: what each compiler would run in parallel", "",
         "Stages of 2+ steps. **upstream advisory** = the G6_PAR opportunities upstream Sigil (c62f8b4) reports but never lowers. "
         "**carries** = our lowering with `SIGIL_EFFECTS=0`. **effects** = our lowering (guarded stages marked `[g]`). "
         "**inference only** = effects mode on the same IR with every declared `effects:` removed. "
         "Checks: `jac check` of the module lowered in upstream / seq / carries / effects.", "",
         "| IR | Nodes | upstream advisory | carries | effects | inference only | Guards | jac check (u/s/c/e) | Analysis ms | Lowering ms |",
         "|---|---|---|---|---|---|---|---|---|---|"]
    chk = {}
    for r in setup:
        chk[(r["id"], r["config"])] = r["check"]
    out = []
    for k in sorted(census):
        c = census[k]
        up = upstream.get(k, {})
        upst = []
        for o in (up.get("conc") or {}).get("opportunities", []):
            m = re.search(r"nodes \[([^\]]+)\]", str(o))
            if m:
                upst.append([x.strip() for x in m.group(1).split(",")])
        eff = multi(c["conc"].get("stages"))
        guards = c["conc"].get("stage_guards") or {}
        eff_s = "; ".join(("∥".join(s) + (" [g]" if s[0] in guards else "")) for s in eff) or "—"
        st = stripped.get(k)
        st_s = stage_str(st["conc"].get("stages")) if st else "n/a"
        cks = "/".join("✓" if chk.get((k, cfg)) else ("✗" if (k, cfg) in chk else "·") for cfg in CONFIGS)
        L.append(f"| {k} | {len(c.get('nodes', []))} | {stage_str(upst)} | {stage_str(c['conc_carries'].get('stages'))} | "
                 f"{eff_s} | {st_s} | {len(guards)} | {cks} | {c['analysis_ms']} | {c['lowering_ms']} |")
        out.append({"id": k, "upstream_advisory": upst, "carries": multi(c["conc_carries"].get("stages")), "effects": eff,
                    "guarded_heads": list(guards), "inference_only": multi(st["conc"].get("stages")) if st else None,
                    "analysis_ms": c["analysis_ms"], "lowering_ms": c["lowering_ms"]})
    # conflict detection vs the pre-registered oracle
    if omap:
        L += ["", "## Against the pre-registered oracle", "",
              "Pairs of steps a configuration runs (or advises running) in the same stage, scored against the oracle: "
              "a **true conflict** pair in one stage is a race (unsafe); an **independent** pair kept apart is lost parallelism. "
              "A guarded pair counts as safe (the guard serializes it when the targets alias).", "",
              "| IR | Hazard realized in the IR | True-conflict pairs | upstream advisory: unsafe | carries: unsafe | effects: unsafe | Independent pairs | carries: parallel | effects: parallel | inference only: parallel |",
              "|---|---|---|---|---|---|---|---|---|---|"]
        tot = {"tc": 0, "up_bad": 0, "car_bad": 0, "eff_bad": 0, "ind": 0, "car_par": 0, "eff_par": 0, "inf_par": 0}
        for o in out:
            m = omap.get(o["id"])
            if not m:
                continue

            def together(stages, a, b, guarded=()):
                for s in stages or []:
                    if a in s and b in s:
                        return "guarded" if s[0] in guarded else True
                return False
            tcs = m.get("true_conflicts", [])
            ind = m.get("independent", [])
            ub = sum(1 for a, b in tcs if together(o["upstream_advisory"], a, b) is True)
            cb = sum(1 for a, b in tcs if together(o["carries"], a, b) is True)
            eb = sum(1 for a, b in tcs if together(o["effects"], a, b, o["guarded_heads"]) is True)
            cp = sum(1 for a, b in ind if together(o["carries"], a, b))
            ep = sum(1 for a, b in ind if together(o["effects"], a, b, o["guarded_heads"]))
            ip = None if o["inference_only"] is None else sum(1 for a, b in ind if together(o["inference_only"], a, b))
            for kk, v in (("tc", len(tcs)), ("up_bad", ub), ("car_bad", cb), ("eff_bad", eb), ("ind", len(ind)),
                          ("car_par", cp), ("eff_par", ep), ("inf_par", ip)):
                if v is not None:
                    tot[kk] += v
            if ip is not None:
                tot["ind_stripped"] = tot.get("ind_stripped", 0) + len(ind)
                tot["eff_par_stripped_ir"] = tot.get("eff_par_stripped_ir", 0) + ep
            L.append(f"| {o['id']} | {m.get('hazard_realized', '—')} | {len(tcs)} | {ub} | {cb} | {eb} | {len(ind)} | {cp} | {ep} | {'n/a' if ip is None else ip} |")
        L.append(f"| **total** | | {tot['tc']} | {tot['up_bad']} | {tot['car_bad']} | {tot['eff_bad']} | {tot['ind']} | "
                 f"{tot['car_par']} | {tot['eff_par']} | {tot['inf_par']} of {tot.get('ind_stripped', 0)} (effects: {tot.get('eff_par_stripped_ir', 0)}) |")
        notes = [f"- **{k}**: {v['note']}" for k, v in omap.items() if v.get("note")]
        if notes:
            L += ["", "Oracle mapping notes:", ""] + notes
        return L, out, tot
    return L, out, None


# ---------------------------------------------------------------------------
def ideal_speedup(trace, stages):
    nodes = [e for e in trace if "node" in e]
    if len(nodes) < 2:
        return None
    dur = {}
    for a, b in zip(nodes, nodes[1:]):
        dur.setdefault(a["node"], b["t"] - a["t"])
    total = nodes[-1]["t"] - nodes[0]["t"]
    saved = 0.0
    for st in multi(stages):
        ds = [dur.get(x, 0.0) for x in st]
        saved += sum(ds) - max(ds)
    if total <= 0 or total <= saved:
        return None
    return total / (total - saved)


def dynamic_table(replay, census):
    L = ["# Runs: speed and correctness (record once, replay)", "",
         "Every model answer and its latency come from ONE recorded `upstream` run (claude-cc/sonnet); replays sleep the recorded latency "
         "(scale 1.0), so every configuration sees identical answers and latencies. Times are the walker's own wall clock (jac start-up excluded). "
         "**Correct** = the report and every file the run wrote are byte-equal to the first `upstream` replay of that task. "
         "Parallel configurations launch each stage's steps in a random order (`SIGIL_ILP_SHUFFLE=1`). "
         "**Ideal** = (sum of step times) / (critical path) from the upstream trace and our effects-mode stages.", "",
         "| IR | Task | Config | Runs | Median s | Speedup vs upstream | Ideal | Correct | Wrong runs differ in | Model calls | Guard decisions | Errors |",
         "|---|---|---|---|---|---|---|---|---|---|---|---|"]
    keys = sorted({(r["id"], r["task"]) for r in replay}, key=lambda x: (x[0], x[1]))
    out = []
    for sid, ti in keys:
        rs = [r for r in replay if r["id"] == sid and r["task"] == ti]
        base = next((r for r in rs if r["config"] == "upstream" and not r["error"]), None)
        bobs = {"report": base["report"], "files": base["files"]} if base else None
        up_t = [r["t"] for r in rs if r["config"] == "upstream" and r["t"] is not None and not r["error"]]
        mup = statistics.median(up_t) if up_t else None
        tr = next((r["trace"] for r in rs if r["config"] == "upstream" and r["trace"]), [])
        c = census.get(sid)
        ideal = ideal_speedup(tr, c["conc"].get("stages")) if (c and tr) else None
        for cfg in CONFIGS:
            m = [r for r in rs if r["config"] == cfg]
            if not m:
                continue
            ts = [r["t"] for r in m if r["t"] is not None and not r["error"]]
            med = statistics.median(ts) if ts else None
            sp = (mup / med) if (mup and med) else None
            corr = sum(1 for r in m if bobs is not None and not r["error"] and {"report": r["report"], "files": r["files"]} == bobs)
            calls = sorted({r["calls"] for r in m if r["calls"] is not None})
            ev = {}
            for r in m:
                for x in r["ilp"]:
                    ev[x] = ev.get(x, 0) + 1
            errs = sorted({str(r["error"])[:70] for r in m if r["error"]})
            diff = {}
            for r in m:
                if bobs is None or r["error"] or {"report": r["report"], "files": r["files"]} == bobs:
                    continue
                ks = ["report"] if r["report"] != bobs["report"] else []
                ks += sorted(k for k in set(r["files"]) | set(bobs["files"]) if r["files"].get(k) != bobs["files"].get(k))
                for k in ks:
                    diff[k] = diff.get(k, 0) + 1
            out.append({"differs": diff, "id": sid, "task": ti, "config": cfg, "runs": len(m), "median": med, "speedup": sp,
                        "ideal": ideal if cfg == "effects" else None, "correct": corr, "calls": calls, "guard": ev,
                        "errors": errs, "min": min(ts) if ts else None, "max": max(ts) if ts else None})
            L.append(f"| {sid} | {ti} | {cfg} | {len(m)} | {f2(med)} | {f2(sp, '×')} | {f2(ideal, '×') if cfg == 'effects' else ''} | "
                     f"{corr}/{len(m)} | {', '.join(f'{k}×{v}' for k, v in diff.items()) or ''} | {calls} | {', '.join(f'{k}×{v}' for k, v in ev.items()) or '—'} | {'; '.join(errs) or ''} |")
    # summary per configuration
    L += ["", "## Summary per configuration", "",
          "| Config | Tasks | Runs | Correct runs | Tasks with ≥1 wrong run | Geo-mean speedup vs upstream (all tasks) | Geo-mean speedup (tasks with a model stage) |",
          "|---|---|---|---|---|---|---|"]
    summ = {}
    for cfg in CONFIGS:
        o = [x for x in out if x["config"] == cfg]
        if not o:
            continue
        sps = [x["speedup"] for x in o if x["speedup"]]
        par = [x["speedup"] for x in o if x["speedup"] and census.get(x["id"]) and any(
            any(str(n.get("type")) in ("SELECT", "EXTRACT", "MUTATE", "GENERATE", "DELEGATE")
                for n in census[x["id"]]["nodes"] if n.get("id") in s) for s in multi(census[x["id"]]["conc"].get("stages")))]
        runs = sum(x["runs"] for x in o)
        corr = sum(x["correct"] for x in o)
        bad = sum(1 for x in o if x["correct"] < x["runs"])
        summ[cfg] = {"tasks": len(o), "runs": runs, "correct": corr, "tasks_wrong": bad, "gmean": gmean(sps), "gmean_model_stage": gmean(par)}
        L.append(f"| {cfg} | {len(o)} | {runs} | {corr} | {bad} | {f2(gmean(sps), '×')} | {f2(gmean(par), '×')} |")
    return L, out, summ


def live_table(live):
    if not live:
        return [], []
    L = ["# Live runs (real model every run, no recording)", "",
         "claude-cc/sonnet; `upstream` and `effects`, alternating. Correctness is structural: no error, the same files written, the same number of model calls.", "",
         "| IR | Task | Config | Runs | Median s | Times s | Speedup vs upstream | Calls | Files | Errors |", "|---|---|---|---|---|---|---|---|---|---|"]
    out = []
    for sid, ti in sorted({(r["id"], r["task"]) for r in live}):
        rs = [r for r in live if r["id"] == sid and r["task"] == ti]
        up = [r["t"] for r in rs if r["config"] == "upstream" and r["t"] and not r["error"]]
        mu = statistics.median(up) if up else None
        for cfg in ("upstream", "effects"):
            m = [r for r in rs if r["config"] == cfg]
            ts = [r["t"] for r in m if r["t"] and not r["error"]]
            med = statistics.median(ts) if ts else None
            sp = mu / med if (mu and med) else None
            out.append({"id": sid, "task": ti, "config": cfg, "median": med, "speedup": sp, "times": ts})
            L.append(f"| {sid} | {ti} | {cfg} | {len(m)} | {f2(med)} | {', '.join(f'{t:.1f}' for t in ts)} | {f2(sp, '×')} | "
                     f"{sorted({r['calls'] for r in m})} | {sorted({len(r['files']) for r in m})} | {'; '.join(sorted({str(r['error'])[:60] for r in m if r['error']}))} |")
    return L, out


def calls_table(calls, record):
    if not calls:
        return []
    L = ["# Model calls made by this evaluation (counting shim)", "",
         "| Phase | Calls | Input tokens | Cache write | Cache read | Output tokens | Model time s | Errors | Refused at cap |", "|---|---|---|---|---|---|---|---|---|"]
    for ph in sorted({c["phase"] for c in calls}):
        refused = sum(1 for c in calls if c["phase"] == ph and "refused" in c)
        cs = [c for c in calls if c["phase"] == ph and "refused" not in c]
        L.append(f"| {ph} | {len(cs)} | {sum(c.get('input_tokens') or 0 for c in cs):,} | {sum(c.get('cache_write') or 0 for c in cs):,} | {sum(c.get('cache_read') or 0 for c in cs):,} | "
                 f"{sum(c.get('output_tokens') or 0 for c in cs):,} | {sum((c.get('duration_ms') or 0) for c in cs) / 1000:.0f} | "
                 f"{sum(1 for c in cs if c.get('is_error'))} | {refused} |")
    per = {}
    for c in calls:
        if c["phase"] == "record" and "refused" not in c:
            per[c["log"]] = per.get(c["log"], 0) + 1
    L += ["", "Record phase, CLI calls per task log: " + ", ".join(f"{k} {v}" for k, v in sorted(per.items())) + "."]
    return L


IR_PATHS = {"H00r": "experiments/effects/eval_runs/hipaa/hipaa-compliance.agir",
            "R_wp": "examples/writing-plans/writing-plans.agir",
            "R_contact": "docs/reference/agir-cookbook/contact_to_csv.agir"}


def constraint_table():
    """Every authored `require_before` constraint against every lowered stage: a constraint is
    violated when its `before` and `after` steps share one stage (they may then run in either order)."""
    repo = os.path.dirname(os.path.dirname(HERE))
    L = ["# Ordering audit: authored `require_before` constraints vs. lowered stages", "",
         "A constraint is broken when its `before` and `after` steps land in one parallel stage. `upstream` lowers no stages "
         "(its advisory G6_PAR opportunities equal the carries-only stages); `seq` lowers none by construction.", "",
         "| IR | Constraints | Broken in carries | Broken in effects |", "|---|---|---|---|"]
    rows = []
    for f in sorted(glob.glob(os.path.join(HERE, "lowered", "*.effects.jac"))):
        sid = os.path.basename(f).split(".")[0]
        p = os.path.join(repo, IR_PATHS.get(sid, f"experiments/final_eval/irs/{sid}.agir"))
        if not os.path.exists(p):
            continue
        cons = re.findall(r"id:\s*([\w-]+),\s*kind:\s*require_before,\s*before:\s*(\w+),\s*after:\s*(\w+)", open(p).read())
        row = {"id": sid, "constraints": len(cons)}
        for cfg in ("carries", "effects"):
            src = open(f.replace(".effects.", f".{cfg}.")).read()
            stages = [json.loads(m.replace("'", '"')) for m in re.findall(r"# Effect-safe ILP stage (\[[^\]]*\])", src)]
            row[cfg] = [cid for cid, b, a in cons if any(b in st and a in st for st in stages)]
        rows.append(row)
        L.append(f"| {sid} | {len(cons)} | {', '.join(row['carries']) or '—'} | {', '.join(row['effects']) or '—'} |")
    L.append(f"| **total** | {sum(r['constraints'] for r in rows)} | {sum(len(r['carries']) for r in rows)} | {sum(len(r['effects']) for r in rows)} |")
    return L, rows


def main():
    census = {key_of(c["ir"]): c for c in jl(os.path.join(RES, "census.jsonl"))}
    stripped = {key_of(c["ir"]): c for c in jl(os.path.join(RES, "census_stripped.jsonl"))}
    upstream = {key_of(c["ir"]): c for c in jl(os.path.join(RES, "census_upstream.jsonl"))}
    setup = jl(os.path.join(RUNS, "setup.jsonl"))
    omap_p = os.path.join(RES, "oracle_map.json")
    omap = json.load(open(omap_p)) if os.path.exists(omap_p) else {}
    summary = {}
    A, arows = authoring_table(census)
    open(os.path.join(RES, "authoring.md"), "w").write("\n".join(A) + "\n")
    summary["authoring"] = arows
    S, srows, tot = static_table(census, stripped, upstream, setup, omap)
    open(os.path.join(RES, "static.md"), "w").write("\n".join(S) + "\n")
    summary["static"] = srows
    summary["oracle_totals"] = tot
    K, krows = constraint_table()
    open(os.path.join(RES, "constraints.md"), "w").write("\n".join(K) + "\n")
    summary["constraints"] = krows
    replay = jl(os.path.join(RUNS, "replay.jsonl"))
    if replay:
        D, drows, dsum = dynamic_table(replay, census)
        open(os.path.join(RES, "replay.md"), "w").write("\n".join(D) + "\n")
        summary["replay"] = drows
        summary["replay_summary"] = dsum
    live = jl(os.path.join(RUNS, "live.jsonl"))
    if live:
        V, vrows = live_table(live)
        open(os.path.join(RES, "live.md"), "w").write("\n".join(V) + "\n")
        summary["live"] = vrows
    C = calls_table(jl(os.path.join(RUNS, "calls.jsonl")), jl(os.path.join(RUNS, "record.jsonl")))
    if C:
        open(os.path.join(RES, "calls.md"), "w").write("\n".join(C) + "\n")
    json.dump(summary, open(os.path.join(RES, "summary.json"), "w"), indent=1, default=str)
    print("wrote", sorted(os.listdir(RES)))


if __name__ == "__main__":
    main()
