#!/usr/bin/env python3
"""Final evaluation driver: lower each frozen AG-IR four ways, record once, replay, live.

    python3 experiments/final_eval/run_eval.py setup  [--only S01,S05] [--jobs 4]
    python3 experiments/final_eval/run_eval.py record [--only ...]
    python3 experiments/final_eval/run_eval.py replay [--only ...] [--runs N]
    python3 experiments/final_eval/run_eval.py live   [--only S01,H00] [--runs 2]

Run from the repo root. The work folder is OUTSIDE the repo ($FE_WORK, default the
session scratchpad's fe_work), because every run writes files into its own folder.

Configurations (the "with and without our solution" axis):
  upstream  Sigil at c62f8b4 (before 10e275a), lowered in the upstream worktree ($FE_UPSTREAM):
            sequential; its concurrency pass is advisory only. THE BASELINE.
  seq       our compiler, SIGIL_ILP=0 (sanity: must equal upstream)
  carries   our compiler, SIGIL_EFFECTS=0 (naive parallelization: carry dependences only)
  effects   our compiler, default (carries + effects + runtime alias guards)

record  runs each task ONCE in `upstream` with the real model (claude-cc/sonnet via the
        Claude Code subscription), through the counting shim (tools/claude-count.sh), and
        pickles every slot's parsed answer + latency keyed by prompt hash
        (experiments/effects/replay_runner.jac).
replay  answers every model call from that recording and sleeps the recorded latency, so
        all configurations see identical answers and latencies: an output difference is
        a race, a time difference is scheduling. Parallel configurations shuffle each
        stage's launch order (SIGIL_ILP_SHUFFLE=1). Correct = the report and every file
        the run wrote are byte-equal to the first `upstream` replay of the task.
live    real model calls every run (no recording), `upstream` and `effects`: the speedup
        under real latency variance and concurrent `claude -p` calls. Correctness there is
        structural only (no error, same files written, same call count).
"""

import argparse
import concurrent.futures as cf
import json
import os
import shutil
import statistics
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(REPO, "experiments", "effects"))
from replay_eval import snapshot, restore  # noqa: E402  (same equality the 2026-11-30 run used)

SCRATCH = "/private/tmp/claude-501/s/568147668770/scratchpad"
WORK = os.environ.get("FE_WORK", os.path.join(SCRATCH, "fe_work"))
UPSTREAM = os.environ.get("FE_UPSTREAM", os.path.join(SCRATCH, "upstream-wt"))
DRIVE = os.path.join(REPO, ".claude", "skills", "run-sigil", "drive.sh")
RUNNER = os.path.join(REPO, "experiments", "effects", "replay_runner.jac")
ADAPTER = os.path.join(REPO, "src", "sigil_claude_cc.jac")
SHIM = os.path.join(HERE, "tools", "claude-count.sh")
MODEL = os.environ.get("EVAL_MODEL", "claude-cc/sonnet")
CONFIGS = ["upstream", "seq", "carries", "effects"]
ENV = {"upstream": {}, "seq": {"SIGIL_ILP": "0"}, "carries": {"SIGIL_EFFECTS": "0"}, "effects": {}}
RUNS_DIR = os.path.join(HERE, "runs")


def sh(cmd, env=None, cwd=None, timeout=3600):
    e = dict(os.environ)
    e.update(env or {})
    return subprocess.run(cmd, cwd=cwd, env=e, capture_output=True, text=True, timeout=timeout)


# ---------------------------------------------------------------------------
# the suite: every entry has a frozen IR, a bundle (copied into its run folder)
# and tasks. `runs` is the replay count (decided 2026-12-10: 5; 20 for code-only
# hazard skills; 10 for hazard skills with model calls).
# ---------------------------------------------------------------------------
def suite():
    sk = os.path.join(HERE, "skills")
    out = {}
    runs = {"S05": 20, "M1": 20, "S08": 20, "S06": 10, "S07": 10}
    for d in sorted(os.listdir(sk)):
        p = os.path.join(sk, d)
        if not os.path.isdir(p) or not os.path.exists(os.path.join(p, "tasks.json")):
            continue
        sid = d.split("_")[0]
        tasks = json.load(open(os.path.join(p, "tasks.json")))["tasks"]
        out[sid] = {"ir": os.path.join(HERE, "irs", sid + ".agir"), "bundle": os.path.join(p, "bundle"),
                    "tasks": tasks, "runs": runs.get(sid, 5), "kind": "synthetic" if sid.startswith("S") else "real"}
    s05 = out.get("S05")
    if s05:
        out["M1"] = dict(s05, ir=os.path.join(HERE, "irs", "M1.agir"), runs=20, kind="mutation")
        # labelled STRESS variant: 50 ms between each ledger tool's read and write of audit.json
        out["S05s"] = dict(s05, ir=os.path.join(HERE, "irs", "S05s.agir"), runs=20, kind="stress")
    h = out.get("H00")
    if h:
        out["H00r"] = dict(h, ir=os.path.join(REPO, "experiments", "effects", "eval_runs", "hipaa", "hipaa-compliance.agir"),
                           kind="real (raise2 IR, 2026-11-30)")
    old = os.path.join(REPO, "experiments", "effects", "eval_runs", "inputs")
    repo_tasks = {
        "R_grep": ("docs/reference/agir-cookbook/grep_summary.agir", "grep_summary",
                   "Search the notes directory for the regex TODO and write a short summary of what the matches show to summary.txt"),
        "R_contact": ("docs/reference/agir-cookbook/contact_to_csv.agir", "contact_to_csv",
                      "Add Ada Lovelace (ada@analytical.org, Analytical Engines Ltd) to contacts.csv"),
        "R_wp": ("examples/writing-plans/writing-plans.agir", "writing-plans",
                 "Add a --dry-run flag to a small Python CLI that deletes log files older than N days; keep the plan to two tasks"),
    }
    for k, (ir, b, t) in repo_tasks.items():
        out[k] = {"ir": os.path.join(REPO, ir), "bundle": os.path.join(old, "bundles", b), "tasks": [t], "runs": 5,
                  "kind": "repo IR"}
    return out


def pick(st, only):
    if not only:
        return st
    want = [x.strip() for x in only.split(",") if x.strip()]
    return {k: st[k] for k in want if k in st}


def cdir(sid, cfg):
    return os.path.join(WORK, "run", sid, cfg)


# ---------------------------------------------------------------------------
# setup: lower every IR in every configuration into its own run folder
# ---------------------------------------------------------------------------
def _work_root():
    os.makedirs(WORK, exist_ok=True)
    toml = os.path.join(WORK, "jac.toml")
    if not os.path.exists(toml):
        open(toml, "w").write('[project]\nname = "feeval"\nversion = "0.0.1"\n\n[dependencies.pypi]\npyyaml = "latest"\n\n'
                              '# the top-level [byllm] table turns on the litellm backend\n[byllm.model]\ndefault_model = "gpt-4o-mini"\n')
    venv = os.path.join(WORK, ".jac", "venv")
    if not os.path.exists(venv):
        os.makedirs(os.path.dirname(venv), exist_ok=True)
        os.symlink(os.path.join(REPO, ".jac", "venv"), venv)   # same jac pin, same deps


def _lower(sid, e, cfg):
    d = cdir(sid, cfg)
    if os.path.isdir(d):
        shutil.rmtree(d)
    shutil.copytree(e["bundle"], d, ignore=shutil.ignore_patterns("SKILL.md", ".git", ".keep"))
    # keep empty folders the skill expects (export/, out/)
    for root, dirs, files in os.walk(e["bundle"]):
        for f in files:
            if f == ".keep":
                os.makedirs(os.path.join(d, os.path.relpath(root, e["bundle"])), exist_ok=True)
    out = os.path.join(d, "agent.jac")
    t0 = time.time()
    if cfg == "upstream":
        r = sh(["jac", "run", "--no-serve", "_driver_lower.jac", "--", e["ir"], out], cwd=UPSTREAM)
    else:
        r = sh(["bash", DRIVE, "lower", e["ir"], out], env=ENV[cfg], cwd=REPO)
    dt = time.time() - t0
    ok = "check: ok" in r.stdout
    shutil.copy2(RUNNER, d)
    shutil.copy2(ADAPTER, d)
    src = open(out).read() if os.path.exists(out) else ""
    pristine = d + ".pristine"
    if os.path.isdir(pristine):
        shutil.rmtree(pristine)
    shutil.copytree(d, pristine)
    return {"id": sid, "config": cfg, "check": ok, "lines": len(src.splitlines()), "lower_s": round(dt, 1),
            "stages": src.count("# Effect-safe ILP stage"), "guarded": src.count("if _ilp_distinct("),
            "err": "" if ok else (r.stdout + r.stderr)[-600:]}


def setup(st, jobs):
    _work_root()
    os.makedirs(os.path.join(HERE, "lowered"), exist_ok=True)
    rows = []
    with cf.ThreadPoolExecutor(jobs) as ex:
        futs = [ex.submit(_lower, sid, e, c) for sid, e in st.items() for c in CONFIGS]
        for f in cf.as_completed(futs):
            r = f.result()
            rows.append(r)
            print(json.dumps({k: r[k] for k in ("id", "config", "check", "lines", "stages", "guarded", "lower_s")}), flush=True)
            # keep a copy of each generated module in the repo (small, reviewable)
            src = os.path.join(cdir(r["id"], r["config"]), "agent.jac")
            if os.path.exists(src):
                shutil.copy2(src, os.path.join(HERE, "lowered", f"{r['id']}.{r['config']}.jac"))
    _append(os.path.join(RUNS_DIR, "setup.jsonl"), rows)


# ---------------------------------------------------------------------------
# one run of one task in one configuration
# ---------------------------------------------------------------------------
def run_once(sid, e, cfg, ti, env_extra):
    d = cdir(sid, cfg)
    trace = os.path.join(d, "trace.jsonl")
    if os.path.exists(trace):
        os.remove(trace)
    before = snapshot(d)
    env = {"EVAL_TASK": e["tasks"][ti], "AGIR_PROGRESS": trace,
           "EVAL_RECORDING": os.path.join(WORK, "rec", f"{sid}_{ti}.pkl")}
    env.update(env_extra)
    t0 = time.time()
    try:
        r = sh(["jac", "run", "--no-serve", "replay_runner.jac"], env=env, cwd=d, timeout=900)
        out, err_txt = r.stdout, r.stderr
    except subprocess.TimeoutExpired as ex:
        out, err_txt = (ex.stdout or ""), "TIMEOUT 900s"
        out = out.decode() if isinstance(out, bytes) else out
    wall = time.time() - t0
    line = [l for l in out.splitlines() if l.startswith("RESULT ")]
    res = json.loads(line[-1][7:]) if line else {"t": None, "report": "", "error": (out + err_txt)[-600:], "calls": None}
    after = snapshot(d)
    changed = {k: v for k, v in after.items() if before.get(k) != v}
    res["files"] = changed
    res["mtimes"] = {}
    for k in changed:
        try:
            res["mtimes"][k] = os.stat(os.path.join(d, k)).st_mtime_ns
        except OSError:
            pass
    res["wall"] = round(wall, 2)
    res["trace"] = []
    if os.path.exists(trace):
        for l in open(trace):
            try:
                res["trace"].append(json.loads(l))
            except Exception:
                pass
    restore(d, d + ".pristine", before)
    return res


def _append(path, rows):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "a") as f:
        for r in rows:
            f.write(json.dumps(r) + "\n")


def record(st):
    os.makedirs(os.path.join(WORK, "rec"), exist_ok=True)
    os.makedirs(os.path.join(WORK, "calls"), exist_ok=True)
    for sid, e in st.items():
        for ti in range(len(e["tasks"])):
            log = os.path.join(WORK, "calls", f"{sid}_{ti}.log")
            for p in (log, log + ".refused"):
                if os.path.exists(p):
                    os.remove(p)
            if os.path.isdir(log + ".d"):
                shutil.rmtree(log + ".d")
            env = {"EVAL_MODE": "record", "EVAL_MODEL": MODEL, "SIGIL_CLAUDE_BIN": SHIM,
                   "CLAUDE_COUNT_LOG": log, "CLAUDE_COUNT_CAP": "15"}
            res = run_once(sid, e, "upstream", ti, env)
            row = {"id": sid, "task": ti, "t": res.get("t"), "wall": res["wall"], "calls": res.get("calls"),
                   "recorded": res.get("recorded"), "error": res.get("error", ""), "files": res["files"],
                   "report": str(res.get("report", ""))[:300], "time": time.strftime("%H:%M:%S")}
            _append(os.path.join(RUNS_DIR, "record.jsonl"), [row])
            print(json.dumps({k: row[k] for k in ("id", "task", "t", "calls", "error")}), flush=True)


def replay(st, runs_override):
    for sid, e in st.items():
        n = runs_override or e["runs"]
        for ti in range(len(e["tasks"])):
            for cfg in CONFIGS:
                rows = []
                for k in range(n):
                    env = {"EVAL_MODE": "replay", "EVAL_SCALE": "1.0"}
                    if cfg in ("carries", "effects"):
                        env["SIGIL_ILP_SHUFFLE"] = "1"
                    res = run_once(sid, e, cfg, ti, env)
                    rows.append({"id": sid, "task": ti, "config": cfg, "run": k, "t": res.get("t"), "wall": res["wall"],
                                 "error": res.get("error", ""), "calls": res.get("calls"), "misses": res.get("misses"),
                                 "report": res.get("report", ""), "files": res["files"], "mtimes": res["mtimes"],
                                 "ilp": [x.get("ilp") for x in res["trace"] if "ilp" in x],
                                 "trace": res["trace"] if k == 0 else []})
                    print(json.dumps({x: rows[-1][x] for x in ("id", "task", "config", "run", "t", "calls", "misses", "error")}), flush=True)
                _append(os.path.join(RUNS_DIR, "replay.jsonl"), rows)


def live(st, runs):
    os.makedirs(os.path.join(WORK, "calls"), exist_ok=True)
    for sid, e in st.items():
        for ti in range(len(e["tasks"])):
            for k in range(runs):
                for cfg in ("upstream", "effects"):
                    tag = f"live_{sid}_{ti}_{cfg}_{k}"
                    log = os.path.join(WORK, "calls", tag + ".log")
                    env = {"EVAL_MODE": "record", "EVAL_MODEL": MODEL, "SIGIL_CLAUDE_BIN": SHIM,
                           "CLAUDE_COUNT_LOG": log, "CLAUDE_COUNT_CAP": "15",
                           "EVAL_RECORDING": os.path.join(WORK, "rec", tag + ".pkl")}
                    res = run_once(sid, e, cfg, ti, env)
                    row = {"id": sid, "task": ti, "config": cfg, "run": k, "t": res.get("t"), "wall": res["wall"],
                           "calls": res.get("calls"), "error": res.get("error", ""), "files": sorted(res["files"]),
                           "ilp": [x.get("ilp") for x in res["trace"] if "ilp" in x], "time": time.strftime("%H:%M:%S")}
                    _append(os.path.join(RUNS_DIR, "live.jsonl"), [row])
                    print(json.dumps({x: row[x] for x in ("id", "task", "config", "run", "t", "calls", "error")}), flush=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["setup", "record", "replay", "live", "suite"])
    ap.add_argument("--only", default="")
    ap.add_argument("--runs", type=int, default=0)
    ap.add_argument("--jobs", type=int, default=4)
    a = ap.parse_args()
    st = pick(suite(), a.only)
    if a.cmd == "suite":
        print(json.dumps({k: {x: v[x] for x in ("ir", "runs", "kind")} | {"tasks": len(v["tasks"])} for k, v in st.items()}, indent=1))
    elif a.cmd == "setup":
        setup(st, a.jobs)
    elif a.cmd == "record":
        record(st)
    elif a.cmd == "replay":
        replay(st, a.runs)
    elif a.cmd == "live":
        live(st, a.runs or 2)


if __name__ == "__main__":
    main()
