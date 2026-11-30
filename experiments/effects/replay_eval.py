#!/usr/bin/env python3
"""Phase 2 + 3 driver (EVALUATION_PLAN_3H.md): record, replay, live smoke run.

    python3 experiments/effects/replay_eval.py setup   <eval.json>
    python3 experiments/effects/replay_eval.py record  <eval.json>
    python3 experiments/effects/replay_eval.py replay  <eval.json> [--runs 5] [--scale 0.25]
    python3 experiments/effects/replay_eval.py smoke   <eval.json>
    python3 experiments/effects/replay_eval.py report  <eval.json>

eval.json: {"work": "<dir outside the repo>", "skills": {"<name>": {"ir": "<frozen .agir>",
            "bundle": "<skill folder>", "tasks": ["...", "..."]}}}

setup   lowers each frozen IR three ways with the run-sigil driver (seq: SIGIL_ILP=0,
        carries: SIGIL_EFFECTS=0, effects: default), one folder per mode, each holding
        agent.jac + the skill's bundle + replay_runner.jac + sigil_claude_cc.jac.
record  runs each task ONCE in `seq` with the real model ($EVAL_MODEL, default claude-cc/sonnet,
        the user's Claude Code subscription), saving every slot's parsed value and latency.
replay  runs every task x mode x N from the recordings (no model calls), sleeping
        --scale x the recorded latency, stage order shuffled in parallel modes.
        Correct = same report and same output files as the first `seq` replay.
smoke   one LIVE `effects` run per task with claude-cc: does the parallel program
        complete against a real model, and make the same number of calls?
report  writes results to experiments/effects/replay_results.md (+ .json).
"""

import argparse
import hashlib
import json
import os
import shutil
import statistics
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
DRIVE = os.path.join(REPO, ".claude", "skills", "run-sigil", "drive.sh")
MODEL = os.environ.get("EVAL_MODEL", "claude-cc/sonnet")   # record + smoke model (replay_runner reads EVAL_MODEL)
MODES = [("seq", {"SIGIL_ILP": "0"}), ("carries", {"SIGIL_EFFECTS": "0"}), ("effects", {})]
SKIP = {"agent.jac", "replay_runner.jac", "sigil_claude_cc.jac", "trace.jsonl", "jac.toml", "jac.lock"}


def sh(cmd, env=None, cwd=None, timeout=1800):
    e = dict(os.environ)
    e.update(env or {})
    return subprocess.run(cmd, cwd=cwd, env=e, capture_output=True, text=True, timeout=timeout)


def snapshot(d):
    """hash of every file under d that a run could produce or change"""
    out = {}
    for root, dirs, files in os.walk(d):
        dirs[:] = [x for x in dirs if x not in (".jac", "__pycache__", ".sigil_par_0", "node_modules")]
        for fn in files:
            rel = os.path.relpath(os.path.join(root, fn), d)
            if rel in SKIP or fn.endswith((".pyc", ".jir")):
                continue
            try:
                with open(os.path.join(root, fn), "rb") as f:
                    out[rel] = hashlib.sha1(f.read()).hexdigest()[:12]
            except Exception:
                pass
    return out


def restore(d, pristine_dir, before):
    """undo a run: delete files it created, copy back files it changed"""
    now = snapshot(d)
    for rel, h in now.items():
        if rel not in before:
            os.remove(os.path.join(d, rel))
        elif before[rel] != h:
            shutil.copy2(os.path.join(pristine_dir, rel), os.path.join(d, rel))


def load(cfg_path):
    cfg = json.load(open(cfg_path))
    cfg["work"] = os.path.abspath(cfg["work"])
    return cfg


def mode_dir(cfg, skill, mode):
    return os.path.join(cfg["work"], "run", skill, mode)


def setup(cfg):
    w = cfg["work"]
    os.makedirs(w, exist_ok=True)
    toml = os.path.join(w, "jac.toml")
    if not os.path.exists(toml):
        open(toml, "w").write('[project]\nname = "effeval"\nversion = "0.0.1"\n\n[dependencies.pypi]\npyyaml = "latest"\n\n'
                              '# the top-level [byllm] table turns on the litellm backend\n[byllm.model]\ndefault_model = "gpt-4o-mini"\n')
    if not os.path.isdir(os.path.join(w, ".jac")):
        r = sh(["jac", "install"], cwd=w)
        print("jac install:", r.returncode)
    for skill, s in cfg["skills"].items():
        for mode, menv in MODES:
            d = mode_dir(cfg, skill, mode)
            if os.path.isdir(d):
                shutil.rmtree(d)
            shutil.copytree(s["bundle"], d, ignore=shutil.ignore_patterns("SKILL.md", ".git"))
            r = sh(["bash", DRIVE, "lower", s["ir"], os.path.join(d, "agent.jac")], env=menv, cwd=REPO)
            ok = "check: ok" in r.stdout
            shutil.copy2(os.path.join(HERE, "replay_runner.jac"), d)
            shutil.copy2(os.path.join(REPO, "src", "sigil_claude_cc.jac"), d)
            src = open(os.path.join(d, "agent.jac")).read()
            print(f"{skill:28s} {mode:8s} check={'ok' if ok else 'FAILED'} stages={src.count('# Effect-safe ILP stage')} "
                  f"guarded={src.count('if _ilp_distinct(')}")
            pristine = d + ".pristine"
            if os.path.isdir(pristine):
                shutil.rmtree(pristine)
            shutil.copytree(d, pristine)


def run_once(cfg, skill, mode, ti, env_extra):
    d = mode_dir(cfg, skill, mode)
    trace = os.path.join(d, "trace.jsonl")
    if os.path.exists(trace):
        os.remove(trace)
    before = snapshot(d)
    env = {"EVAL_TASK": cfg["skills"][skill]["tasks"][ti], "AGIR_PROGRESS": trace,
           "EVAL_RECORDING": os.path.join(cfg["work"], "rec", f"{skill}_{ti}.pkl")}
    env.update(env_extra)
    t0 = time.time()
    r = sh(["jac", "run", "--no-serve", "replay_runner.jac"], env=env, cwd=d)
    wall = time.time() - t0
    line = [l for l in r.stdout.splitlines() if l.startswith("RESULT ")]
    res = json.loads(line[-1][7:]) if line else {"t": None, "report": "", "error": (r.stdout + r.stderr)[-500:]}
    after = snapshot(d)
    res["files"] = {k: v for k, v in after.items() if before.get(k) != v}
    res["wall"] = round(wall, 2)
    res["trace"] = [json.loads(l) for l in open(trace)] if os.path.exists(trace) else []
    restore(d, d + ".pristine", before)
    return res


def record(cfg):
    os.makedirs(os.path.join(cfg["work"], "rec"), exist_ok=True)
    out = {}
    for skill, s in cfg["skills"].items():
        for ti in range(len(s["tasks"])):
            res = run_once(cfg, skill, "seq", ti, {"EVAL_MODE": "record", "EVAL_MODEL": MODEL})
            out[f"{skill}#{ti}"] = {k: res[k] for k in ("t", "wall", "error", "calls")} | {"report": res["report"][:200]}
            print(json.dumps({"skill": skill, "task": ti, **out[f"{skill}#{ti}"]}), flush=True)
    json.dump(out, open(os.path.join(cfg["work"], "record_summary.json"), "w"), indent=1)


def replay(cfg, runs, scale):
    rows = []
    for skill, s in cfg["skills"].items():
        for ti in range(len(s["tasks"])):
            base = None
            for mode, _ in MODES:
                for k in range(runs):
                    env = {"EVAL_MODE": "replay", "EVAL_SCALE": str(scale)}
                    if mode != "seq":
                        env["SIGIL_ILP_SHUFFLE"] = "1"
                    res = run_once(cfg, skill, mode, ti, env)
                    obs = {"report": res["report"], "files": res["files"]}
                    if base is None and mode == "seq" and not res.get("error"):
                        base = obs
                    rows.append({"skill": skill, "task": ti, "mode": mode, "run": k, "t": res["t"],
                                 "error": res.get("error", ""), "calls": res.get("calls"), "misses": res.get("misses"),
                                 "correct": (obs == base) and not res.get("error"),
                                 "ilp": [e.get("ilp") for e in res["trace"] if "ilp" in e],
                                 "trace": res["trace"] if (mode == "seq" and k == 0) else []})
                    print(json.dumps({x: rows[-1][x] for x in ("skill", "task", "mode", "run", "t", "correct", "calls", "misses", "error")}), flush=True)
    json.dump(rows, open(os.path.join(cfg["work"], "replay_rows.json"), "w"))


def smoke(cfg):
    out = []
    for skill, s in cfg["skills"].items():
        for ti in range(len(s["tasks"])):
            env = {"EVAL_MODE": "record", "EVAL_MODEL": MODEL, "EVAL_RECORDING": os.path.join(cfg["work"], "rec", f"smoke_{skill}_{ti}.pkl")}
            d = mode_dir(cfg, skill, "effects")
            res = run_once(cfg, skill, "effects", ti, env | {})
            out.append({"skill": skill, "task": ti, "t": res["t"], "wall": res["wall"], "error": res.get("error", ""),
                        "calls": res.get("calls"), "ilp": [e.get("ilp") for e in res["trace"] if "ilp" in e]})
            print(json.dumps(out[-1]), flush=True)
    json.dump(out, open(os.path.join(cfg["work"], "smoke.json"), "w"), indent=1)


def gmean(xs):
    xs = [x for x in xs if x and x > 0]
    return (statistics.geometric_mean(xs) if xs else None)


def report(cfg, census_path):
    rows = json.load(open(os.path.join(cfg["work"], "replay_rows.json")))
    rec = json.load(open(os.path.join(cfg["work"], "record_summary.json")))
    smoke_p = os.path.join(cfg["work"], "smoke.json")
    smk = json.load(open(smoke_p)) if os.path.exists(smoke_p) else []
    census = {}
    if census_path and os.path.exists(census_path):
        for l in open(census_path):
            c = json.loads(l)
            census[os.path.basename(c["ir"]).replace(".agir", "")] = c
    L = ["# Phase 2/3: replay and live-smoke results", "",
         "Replay: every model answer comes from one recorded sequential run (" + MODEL + ", Claude Code subscription) "
         "and sleeps for the recorded latency x scale. Times are the walker's own wall clock. Correct = same report "
         "and same output files as the first `seq` replay. Parallel modes shuffle each stage's launch order.", "",
         "| Skill | Task | Mode | Runs | Median s | Speedup vs seq | Ideal | Achieved/ideal | Correct | Model calls | Guard |",
         "|---|---|---|---|---|---|---|---|---|---|---|"]
    out = []
    keys = sorted({(r["skill"], r["task"]) for r in rows})
    for sk, ti in keys:
        rs = [r for r in rows if (r["skill"], r["task"]) == (sk, ti)]
        seq = [r["t"] for r in rs if r["mode"] == "seq" and r["t"] is not None and not r["error"]]
        mseq = statistics.median(seq) if seq else None
        ideal = None
        tr = next((r["trace"] for r in rs if r["mode"] == "seq" and r["trace"]), [])
        c = census.get(sk)
        if tr and c and mseq:
            nodes = [e for e in tr if "node" in e]
            dur = {}
            for a, b in zip(nodes, nodes[1:]):
                dur.setdefault(a["node"], b["t"] - a["t"])
            saved = 0.0
            for st in [x for x in (c.get("stages_ge2") or (c.get("conc") or {}).get("stages", [])) if len(x) >= 2]:
                ds = [dur.get(x, 0.0) for x in st]
                saved += sum(ds) - max(ds)
            total = (nodes[-1]["t"] - nodes[0]["t"]) if len(nodes) > 1 else None
            if total and total > saved:
                ideal = total / (total - saved)
        for mode in ("seq", "carries", "effects"):
            m = [r for r in rs if r["mode"] == mode]
            ts = [r["t"] for r in m if r["t"] is not None and not r["error"]]
            med = statistics.median(ts) if ts else None
            sp = (mseq / med) if (mseq and med) else None
            ach = (sp / ideal) if (sp and ideal and mode == "effects") else None
            calls = sorted({r["calls"] for r in m if r["calls"] is not None})
            ev = sorted({x for r in m for x in r["ilp"] if x})
            corr = sum(1 for r in m if r["correct"])
            out.append({"skill": sk, "task": ti, "mode": mode, "median": med, "speedup": sp, "ideal": ideal,
                        "achieved": ach, "correct": corr, "runs": len(m), "calls": calls, "guard": ev,
                        "errors": sorted({r["error"][:80] for r in m if r["error"]})})
            L.append(f"| {sk} | {ti} | {mode} | {len(m)} | {med if med is None else round(med, 2)} | "
                     f"{'—' if sp is None else f'{sp:.2f}x'} | {'—' if ideal is None or mode != 'effects' else f'{ideal:.2f}x'} | "
                     f"{'—' if ach is None else f'{ach:.0%}'} | {corr}/{len(m)} | {calls} | {', '.join(ev) or '—'} |")
    eff = [o["speedup"] for o in out if o["mode"] == "effects" and o["speedup"]]
    car = [o["speedup"] for o in out if o["mode"] == "carries" and o["speedup"]]
    L += ["", f"Geometric-mean speedup vs seq: effects **{gmean(eff):.2f}x**, carries-only {gmean(car):.2f}x "
          f"(over {len(eff)} tasks)." if eff and car else ""]
    errs = [o for o in out if o["errors"]]
    if errs:
        L += ["", "Errors:"] + [f"- {o['skill']}#{o['task']} {o['mode']}: {'; '.join(o['errors'])}" for o in errs]
    L += ["", "## Recording runs (live, sequential, " + MODEL + ")", "", "| Task | Walker s | Wall s | Model calls | Error |", "|---|---|---|---|---|"]
    for k, v in rec.items():
        L.append(f"| {k} | {v['t']} | {v['wall']} | {v['calls']} | {(v['error'] or '')[:80]} |")
    if smk:
        L += ["", "## Live smoke runs (effects mode, " + MODEL + ")", "", "| Task | Walker s | Model calls | Guard | Error |", "|---|---|---|---|---|"]
        for v in smk:
            L.append(f"| {v['skill']}#{v['task']} | {v['t']} | {v['calls']} | {', '.join(x for x in v['ilp'] if x) or '—'} | {(v['error'] or '')[:80]} |")
    md = os.path.join(HERE, "replay_results.md")
    open(md, "w").write("\n".join(L) + "\n")
    json.dump(out, open(md.replace(".md", ".json"), "w"), indent=1)
    print("wrote", md)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd")
    ap.add_argument("cfg")
    ap.add_argument("--runs", type=int, default=5)
    ap.add_argument("--scale", type=float, default=0.25)
    ap.add_argument("--census", default=os.path.join(HERE, "census.jsonl"))
    a = ap.parse_args()
    cfg = load(a.cfg)
    {"setup": lambda: setup(cfg), "record": lambda: record(cfg), "replay": lambda: replay(cfg, a.runs, a.scale),
     "smoke": lambda: smoke(cfg), "report": lambda: report(cfg, a.census)}[a.cmd]()


if __name__ == "__main__":
    main()
