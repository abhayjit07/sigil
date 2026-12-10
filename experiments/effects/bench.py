#!/usr/bin/env python3
"""Effects benchmark (proposal step 5): wall clock and correctness of the
effect-parallel ILP lowering against the sequential lowering of the same IR.

    python3 experiments/effects/bench.py [--runs 5] [--delay 1.0] [--only p5,p10]

Run from the repo root. For every probe IR and every mode it lowers the IR with
the run-sigil skill's driver (`.claude/skills/run-sigil/drive.sh lower`, which
also `jac check`s the module), then runs the module N times in a work directory
OUTSIDE the repo ($TMPDIR/sigil-effbench), so the run never touches the project.

Modes (compile-time switches read by src/compiler/mechanical):
  seq      SIGIL_ILP=0       no stage lowering: the sequential baseline
  carries  SIGIL_EFFECTS=0   stages from carry dependences only (ablation)
  effects  (default)         carries + declared/inferred effects + alias guards

Parallel modes run with SIGIL_ILP_SHUFFLE=1, so a stage's steps launch (or, on
the guard's sequential path, run) in a random order each time.

Each step sleeps --delay seconds. Code probes do a read-modify-write of a JSON
ledger (a race loses an update). Model probes use a mock model that sleeps and
answers with a hash of its prompt, so an answer never depends on thread order.

A run is CORRECT when its report and the bytes of every file it wrote equal the
first `seq` run. Results go to experiments/effects/results.md (+ results.json).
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
WORK = os.path.join(os.environ.get("TMPDIR", "/tmp").rstrip("/"), "sigil-effbench")
DATA = os.path.join(WORK, "data")
MODES = [("seq", {"SIGIL_ILP": "0"}), ("carries", {"SIGIL_EFFECTS": "0"}), ("effects", {})]

# ---------------------------------------------------------------------------
# probe IRs. {DATA} and {DELAY} are substituted at run time.
# ---------------------------------------------------------------------------
HEAD = """---
name: {name}
description: {desc}
---
agir_version: 0.1
standalone: true
shape: pipeline
types: {{}}
walker:
  name: {walker}
  carries:
    task: {{ type: str, role: input }}
{carries}nodes:
{nodes}  - {{ id: done, type: RETURN, owner: code, reads: [{done_reads}], writes: [] }}
edges:
{edges}tools:
{tools}"""


def rmw(tag, path_expr, indent=6):
    # read-modify-write of one JSON ledger with a gap: a race loses an update
    lines = [
        "import json, os, time",
        f"_p = {path_expr}",
        "_d = json.load(open(_p)) if os.path.exists(_p) else {}",
        "time.sleep({DELAY})",
        f"_d['{tag}'] = '{tag}'",
        "json.dump(_d, open(_p, 'w'), sort_keys=True)",
        f"return '{tag}-done'",
    ]
    return "\n".join(" " * indent + l for l in lines) + "\n"


def tool(name, sig, surface, serves, body, effects=None):
    t = f"  {name}:\n    sig: \"{sig}\"\n    surface: {surface}\n    serves: [{serves}]\n"
    if effects is not None:
        t += f"    effects: {json.dumps(effects)}\n"
    return t + "    body: |\n" + body


def chain(ids):
    ids = list(ids) + ["done"]
    return "".join(f"  - {{ from: {a}, to: {b} }}\n" for a, b in zip(ids, ids[1:]))


def two_rmw(name, desc, ntype, surface, effects=None, writes=False):
    w_a = "a_out" if writes else ""
    w_b = "b_out" if writes else ""
    carries = ("    a_out: { type: str, produced_by: step_a }\n    b_out: { type: str, produced_by: step_b }\n") if writes else ""
    nodes = (f"  - {{ id: step_a, type: {ntype}, owner: code, reads: [task], writes: [{w_a}] }}\n"
             f"  - {{ id: step_b, type: {ntype}, owner: code, reads: [task], writes: [{w_b}] }}\n")
    ledger = "'{DATA}/ledger.json'"
    tools = (tool("tool_a", "(task: str) -> str", surface, "step_a", rmw("A", ledger), effects)
             + tool("tool_b", "(task: str) -> str", surface, "step_b", rmw("B", ledger), effects))
    return HEAD.format(name=name, desc=desc, walker=name.title().replace("_", "") + "Agent",
                       carries=carries, nodes=nodes, done_reads="a_out, b_out" if writes else "task",
                       edges=chain(["step_a", "step_b"]), tools=tools)


def paths(name, desc, second):
    carries = ("    ledger_a: { type: str, produced_by: pick_a }\n"
               "    ledger_b: { type: str, produced_by: pick_b }\n")
    nodes = ("  - { id: pick_a, type: COMPUTE, owner: code, reads: [task], writes: [ledger_a] }\n"
             "  - { id: pick_b, type: COMPUTE, owner: code, reads: [task], writes: [ledger_b] }\n"
             "  - { id: save_a, type: COMPUTE, owner: code, reads: [ledger_a], writes: [] }\n"
             "  - { id: save_b, type: COMPUTE, owner: code, reads: [ledger_b], writes: [] }\n")
    tools = (tool("pick_a_fn", "(task: str) -> str", "COMPUTE", "pick_a", "      return '{DATA}/ledger.json'\n")
             + tool("pick_b_fn", "(task: str) -> str", "COMPUTE", "pick_b", f"      return '{{DATA}}/{second}'\n")
             + tool("save_a_fn", "(ledger: str) -> str", "COMPUTE", "save_a", rmw("A", "ledger"))
             + tool("save_b_fn", "(ledger: str) -> str", "COMPUTE", "save_b", rmw("B", "ledger")))
    return HEAD.format(name=name, desc=desc, walker=name.title().replace("_", "") + "Agent",
                       carries=carries, nodes=nodes, done_reads="ledger_a, ledger_b",
                       edges=chain(["pick_a", "pick_b", "save_a", "save_b"]), tools=tools)


def pure_code(name, desc):
    nodes = ("  - { id: step_a, type: COMPUTE, owner: code, reads: [task], writes: [] }\n"
             "  - { id: step_b, type: COMPUTE, owner: code, reads: [task], writes: [] }\n")
    body = "      import time\n      time.sleep({DELAY})\n      return task.upper()\n"
    tools = (tool("tool_a", "(task: str) -> str", "COMPUTE", "step_a", body)
             + tool("tool_b", "(task: str) -> str", "COMPUTE", "step_b", body))
    return HEAD.format(name=name, desc=desc, walker=name.title().replace("_", "") + "Agent",
                       carries="", nodes=nodes, done_reads="task", edges=chain(["step_a", "step_b"]), tools=tools)


def war(name, desc):
    carries = ("    x: { type: str, produced_by: seed }\n"
               "    n: { type: str, produced_by: count }\n")
    nodes = ("  - { id: seed, type: COMPUTE, owner: code, reads: [task], writes: [x] }\n"
             "  - { id: count, type: COMPUTE, owner: code, reads: [x], writes: [n] }\n"
             "  - { id: clobber, type: COMPUTE, owner: code, reads: [task], writes: [x] }\n")
    tools = (tool("seed_fn", "(task: str) -> str", "COMPUTE", "seed", "      return 'original'\n")
             + tool("count_fn", "(x: str) -> str", "COMPUTE", "count",
                    "      import time\n      time.sleep({DELAY})\n      return 'saw:' + x\n")
             + tool("clobber_fn", "(task: str) -> str", "COMPUTE", "clobber", "      return 'clobbered'\n"))
    return HEAD.format(name=name, desc=desc, walker=name.title().replace("_", "") + "Agent",
                       carries=carries, nodes=nodes, done_reads="n, x",
                       edges=chain(["seed", "count", "clobber"]), tools=tools)


def models(name, desc, k):
    ids = ["summarize", "make_title", "make_slogan"][:k]
    docs = {"summarize": "Summarize the task in one sentence.",
            "make_title": "Write a short title for the task.",
            "make_slogan": "Write a slogan for the task."}
    carries = "".join(f"    {i}_out: {{ type: str, produced_by: {i} }}\n" for i in ids)
    nodes = "".join(f"  - id: {i}\n    type: GENERATE\n    owner: model\n    doc: {docs[i]}\n    reads: [task]\n    writes: [{i}_out]\n" for i in ids)
    return HEAD.format(name=name, desc=desc, walker=name.title().replace("_", "") + "Agent",
                       carries=carries, nodes=nodes, done_reads=", ".join(i + "_out" for i in ids),
                       edges=chain(ids), tools="  {}\n" if False else "")


def shell_pair(name, desc, cmd_a, cmd_b):
    # two code steps whose tools are shell `command:`s (read by shell_effects.jac)
    nodes = ("  - { id: step_a, type: COMPUTE, owner: code, reads: [task], writes: [] }\n"
             "  - { id: step_b, type: COMPUTE, owner: code, reads: [task], writes: [] }\n")
    tools = "".join(f"  {t}:\n    sig: \"() -> str\"\n    surface: COMPUTE\n    serves: [{sv}]\n    command: \"{c}\"\n"
                    for t, sv, c in [("sh_a", "step_a", cmd_a), ("sh_b", "step_b", cmd_b)])
    return HEAD.format(name=name, desc=desc, walker=name.title().replace("_", "") + "Agent",
                       carries="", nodes=nodes, done_reads="task", edges=chain(["step_a", "step_b"]), tools=tools)


PROBES = [
    # name, IR, what the effects mode must do
    ("p1_declared_lie", two_rmw("p1_declared_lie", "declares pure but rewrites one ledger", "COMPUTE", "COMPUTE", ["pure"]),
     "serialized: the inferred write overrides the false `pure` declaration"),
    ("p2_declared_write", two_rmw("p2_declared_write", "both declare fs:write(ledger)", "ACT", "ACT", ["fs:write(ledger)"]),
     "serialized (declared conflict)"),
    ("p3_undeclared_compute", two_rmw("p3_undeclared_compute", "undeclared code rewrites one ledger, writes carries", "COMPUTE", "COMPUTE", None, True),
     "serialized (inferred fs:write)"),
    ("p4_undeclared_act", two_rmw("p4_undeclared_act", "undeclared ACT rewrites one ledger", "ACT", "ACT"),
     "serialized (inferred fs:write)"),
    ("p5_alias_paths", paths("p5_alias_paths", "two carries hold the SAME ledger path", "ledger.json"),
     "staged, runtime guard falls back to sequential"),
    ("p6_pure_code", pure_code("p6_pure_code", "two undeclared pure code steps"),
     "parallel (inferred pure)"),
    ("p7_two_models", models("p7_two_models", "two independent model steps", 2),
     "parallel"),
    ("p8_undeclared_nowrite", two_rmw("p8_undeclared_nowrite", "undeclared code rewrites one ledger, no carries", "COMPUTE", "COMPUTE"),
     "serialized (inferred fs:write)"),
    ("p10_distinct_paths", paths("p10_distinct_paths", "two carries hold DIFFERENT ledger paths", "ledger2.json"),
     "parallel, runtime guard passes"),
    ("p11_war", war("p11_war", "clobber overwrites x after count reads it"),
     "serialized (carry WAR)"),
    ("p13_three_models", models("p13_three_models", "three independent model steps", 3),
     "parallel"),
    ("p15_shell_disjoint", shell_pair("p15_shell_disjoint", "two shell commands write different files",
                                      "sleep {DELAY} && echo A > {DATA}/a.txt", "sleep {DELAY} && echo B > {DATA}/b.txt"),
     "parallel: the commands are read, a runtime guard compares the two files (was proc:exec, serialized)"),
    ("p16_shell_same_file", shell_pair("p16_shell_same_file", "two shell commands overwrite one file",
                                       "sleep {DELAY} && echo A > {DATA}/same.txt", "echo B > {DATA}/same.txt"),
     "serialized: both commands write same.txt"),
]

RUNNER = """import time;
import json;
import hashlib;
import threading;
import from jaclang.byllm.lib {{ MockLLM }}
import from {mod} {{ run }}

glob _LOCK: any = threading.Lock();

obj SlowMock(MockLLM) {{
    override def model_call_no_stream(params: dict[str, any]) -> object {{
        time.sleep({delay});
        txt = "\\n".join([str(m.get("content", "")) if isinstance(m, dict) else str(getattr(m, "content", m)) for m in (params.get("messages") or [])]);
        with _LOCK {{
            self.outputs = ["OUT-" + hashlib.md5(txt.encode()).hexdigest()[:8]];
            return super.model_call_no_stream(params);
        }}
    }}
}}

with entry {{
    m: any = SlowMock(model_name="mockllm");
    t0 = time.time();
    r = run("write a haiku about compilers", m, "{mod}");
    print("RESULT " + json.dumps({{"t": round(time.time() - t0, 3), "report": str(r)}}));
}}
"""


def sh(cmd, env=None, cwd=None, timeout=900):
    e = dict(os.environ)
    e.update(env or {})
    return subprocess.run(cmd, cwd=cwd, env=e, capture_output=True, text=True, timeout=timeout)


def setup_work():
    os.makedirs(DATA, exist_ok=True)
    toml = os.path.join(WORK, "jac.toml")
    if not os.path.exists(toml):
        with open(toml, "w") as f:
            f.write('[project]\nname = "effbench"\nversion = "0.0.1"\n\n'
                    '[dependencies.pypi]\npyyaml = "latest"\n\n'
                    '# the top-level [byllm] table turns on the litellm backend (see the repo jac.toml)\n'
                    '[byllm.model]\ndefault_model = "gpt-4o-mini"\n')
    if not os.path.isdir(os.path.join(WORK, ".jac")):
        r = sh(["jac", "install"], cwd=WORK)
        if r.returncode != 0:
            sys.exit("jac install failed in " + WORK + ":\n" + r.stdout[-2000:] + r.stderr[-2000:])


def outputs_fingerprint():
    # every file the run wrote: the data dir and any *.out the lowering named
    fp = {}
    for root in (DATA, WORK):
        for fn in sorted(os.listdir(root)):
            p = os.path.join(root, fn)
            if os.path.isfile(p) and (root == DATA or fn.endswith(".out")):
                with open(p, "rb") as f:
                    fp[os.path.relpath(p, WORK)] = hashlib.sha1(f.read()).hexdigest()[:12]
    return fp


def clean_outputs():
    shutil.rmtree(DATA, ignore_errors=True)
    os.makedirs(DATA, exist_ok=True)
    for fn in os.listdir(WORK):
        if fn.endswith(".out"):
            os.remove(os.path.join(WORK, fn))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--runs", type=int, default=5)
    ap.add_argument("--delay", type=float, default=1.0)
    ap.add_argument("--only", default="")
    a = ap.parse_args()
    os.chdir(REPO)
    setup_work()
    only = [x for x in a.only.split(",") if x]
    os.makedirs(os.path.join(HERE, "irs"), exist_ok=True)
    rows = []
    for name, ir_t, expect in PROBES:
        if only and name not in only:
            continue
        with open(os.path.join(HERE, "irs", name + ".agir"), "w") as f:
            f.write(ir_t)       # the template, with {DATA}/{DELAY} placeholders
        ir = ir_t.replace("{DATA}", DATA).replace("{DELAY}", str(a.delay))
        irp = os.path.join(WORK, name + ".agir")
        with open(irp, "w") as f:
            f.write(ir)
        base = None
        for mode, menv in MODES:
            mod = f"{name}_{mode}"
            r = sh(["bash", DRIVE, "lower", irp, os.path.join(WORK, mod + ".jac")], env=menv)
            ok_check = "check: ok" in r.stdout
            with open(os.path.join(WORK, mod + ".jac")) as f:
                src = f.read()
            n_stages = src.count("# Effect-safe ILP stage")
            guarded = "if _ilp_distinct(" in src
            with open(os.path.join(WORK, "run_" + mod + ".jac"), "w") as f:
                f.write(RUNNER.format(mod=mod, delay=a.delay))
            times, correct, ilp_events, errors = [], 0, [], []
            for i in range(a.runs):
                clean_outputs()
                trace = os.path.join(WORK, "trace.jsonl")
                if os.path.exists(trace):
                    os.remove(trace)
                env = {"AGIR_PROGRESS": trace}
                if mode != "seq":
                    env["SIGIL_ILP_SHUFFLE"] = "1"
                rr = sh(["jac", "run", "--no-serve", "run_" + mod + ".jac"], env=env, cwd=WORK)
                line = [l for l in rr.stdout.splitlines() if l.startswith("RESULT ")]
                if not line:
                    errors.append((rr.stdout + rr.stderr)[-600:])
                    continue
                res = json.loads(line[-1][len("RESULT "):])
                obs = {"report": res["report"], "files": outputs_fingerprint()}
                if base is None and mode == "seq":
                    base = obs
                if obs == base:
                    correct += 1
                times.append(res["t"])
                if os.path.exists(trace):
                    for l in open(trace):
                        if '"ilp"' in l:
                            ilp_events.append(json.loads(l)["ilp"])
            rows.append({
                "probe": name, "mode": mode, "expect": expect, "check_ok": ok_check,
                "stages": n_stages, "guarded": guarded, "runs": a.runs, "ok_runs": len(times),
                "correct": correct, "median": statistics.median(times) if times else None,
                "min": min(times) if times else None, "max": max(times) if times else None,
                "ilp_events": sorted(set(ilp_events)), "errors": errors[:1],
            })
            print(json.dumps(rows[-1]), flush=True)
    write_results(rows, a)


def write_results(rows, a):
    with open(os.path.join(HERE, "results.json"), "w") as f:
        json.dump(rows, f, indent=1)
    seq = {r["probe"]: r["median"] for r in rows if r["mode"] == "seq"}
    out = ["# Effects benchmark results", "",
           f"Generated by `python3 experiments/effects/bench.py --runs {a.runs} --delay {a.delay}` "
           f"on {time.strftime('%Y-%m-%d %H:%M')}. Each step sleeps {a.delay} s. Times are the walker's own wall clock "
           "(jac start-up excluded), median of the runs. Correct = report and every written file byte-equal to the first `seq` run. "
           "Parallel modes launch each stage's steps in a random order (`SIGIL_ILP_SHUFFLE=1`).", "",
           "| Probe | Mode | Stages | Guard | Median s (min-max) | Speedup vs seq | Correct | Runtime guard | Expected (effects mode) |",
           "|---|---|---|---|---|---|---|---|---|"]
    for r in rows:
        med = "—" if r["median"] is None else f"{r['median']:.2f} ({r['min']:.2f}-{r['max']:.2f})"
        sp = "—"
        if r["median"] and seq.get(r["probe"]):
            sp = f"{seq[r['probe']] / r['median']:.2f}x"
        corr = f"{r['correct']}/{r['runs']}"
        if r["errors"]:
            corr += " (errors)"
        ev = ", ".join(r["ilp_events"]) or "—"
        out.append(f"| {r['probe']} | {r['mode']} | {r['stages']} | {'yes' if r['guarded'] else 'no'} | {med} | {sp} | {corr} | {ev} | {r['expect'] if r['mode'] == 'effects' else ''} |")
    with open(os.path.join(HERE, "results.md"), "w") as f:
        f.write("\n".join(out) + "\n")
    print("wrote", os.path.join(HERE, "results.md"))


if __name__ == "__main__":
    main()
