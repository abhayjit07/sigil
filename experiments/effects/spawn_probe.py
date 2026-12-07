"""Probe: does upstream's PARALLEL/SPAWN lowering hand every worker its own sub-task?

Upstream lowers a PARALLEL node to
    _futs = [flow (root spawn <Sib>(task=_t, idx=_i)) for (_i, _t) in enumerate(_tasks)];
and Jac's `flow` reads its expression's variables when the pool thread starts
(experiments/effects/flow_late_binding.jac: the for-loop form ran the LAST
function five times). If the comprehension form is affected too, a worker gets
another worker's sub-task: a duplicate runs and one sub-task never does.

This lowers one PARALLEL with N literal sub-tasks (`concurrency.spawn`), runs it
against a mock model that sleeps and echoes back the sub-task it was given, and
checks, per run, that the N results are exactly the N sub-tasks with none twice.
No real model is called.

    python3 experiments/effects/spawn_probe.py [--runs 20] [--n 8] [--delay 0.3]
"""
import argparse
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bench import DRIVE, WORK, setup_work, sh  # noqa: E402

IR = """---
name: p14_spawn_fanout
description: one PARALLEL over {n} literal sub-tasks
---
agir_version: 0.1
standalone: true
shape: pipeline
types: {{}}
walker:
  name: P14SpawnFanoutAgent
  carries:
    task: {{ type: str, role: input }}
    results: {{ type: str, produced_by: fan }}
nodes:
  - id: fan
    type: PARALLEL
    owner: model
    doc: Handle one sub-task.
    reads: [task]
    writes: [results]
    concurrency:
      spawn: [{subtasks}]
  - {{ id: done, type: RETURN, owner: code, reads: [results], writes: [] }}
edges:
  - {{ from: fan, to: done }}
tools:
"""

RUNNER = """import time;
import json;
import re;
import threading;
import from jaclang.byllm.lib {{ MockLLM }}
import from {mod} {{ run }}

glob _LOCK: any = threading.Lock();
glob _SEEN: list[str] = [];

obj EchoMock(MockLLM) {{
    override def model_call_no_stream(params: dict[str, any]) -> object {{
        time.sleep({delay});
        txt = "\\n".join([str(m.get("content", "")) if isinstance(m, dict) else str(getattr(m, "content", m)) for m in (params.get("messages") or [])]);
        got = sorted(set(re.findall(r"SUBTASK_\\d+", txt)));
        with _LOCK {{
            _SEEN.append(",".join(got));
            self.outputs = ["GOT:" + ",".join(got)];
            return super.model_call_no_stream(params);
        }}
    }}
}}

with entry {{
    m: any = EchoMock(model_name="mockllm");
    r = run("probe", m, "{mod}");
    print("RESULT " + json.dumps({{"report": str(r)[:200], "seen": list(_SEEN)}}));
}}
"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--runs", type=int, default=20)
    ap.add_argument("--n", type=int, default=8)
    ap.add_argument("--delay", type=float, default=0.3)
    a = ap.parse_args()
    setup_work()
    subtasks = [f"SUBTASK_{i}" for i in range(a.n)]
    mod = "p14_spawn_fanout"
    irp = os.path.join(WORK, mod + ".agir")
    with open(irp, "w") as f:
        f.write(IR.format(n=a.n, subtasks=", ".join(subtasks)))
    r = sh(["bash", DRIVE, "lower", irp, os.path.join(WORK, mod + ".jac")])
    print(r.stdout.strip().splitlines()[-1])
    src = open(os.path.join(WORK, mod + ".jac")).read()
    launch = [ln.strip() for ln in src.splitlines() if "_futs = [flow" in ln]
    print("launch line:", launch)
    with open(os.path.join(WORK, "run_" + mod + ".jac"), "w") as f:
        f.write(RUNNER.format(mod=mod, delay=a.delay))
    rows = []
    for i in range(a.runs):
        rr = sh(["jac", "run", "--no-serve", "run_" + mod + ".jac"], cwd=WORK)
        line = [ln for ln in rr.stdout.splitlines() if ln.startswith("RESULT ")]
        if not line:
            rows.append({"run": i, "error": (rr.stdout + rr.stderr)[-400:]})
            print(json.dumps(rows[-1]))
            continue
        # what the model was actually asked, one entry per worker call (the
        # report itself is truncated past ~20 workers, so it cannot be counted)
        got = json.loads(line[-1][len("RESULT "):])["seen"]
        flat = [t for g in got for t in g.split(",") if t]
        ok = sorted(flat) == sorted(subtasks) and len(got) == a.n
        rows.append({"run": i, "ok": ok, "workers": len(got), "received": flat})
        print(json.dumps({"run": i, "ok": ok, "workers": len(got),
                          "dupes": sorted({t for t in flat if flat.count(t) > 1}),
                          "missing": sorted(set(subtasks) - set(flat))}), flush=True)
    good = sum(1 for x in rows if x.get("ok"))
    print(f"SUMMARY: {good}/{a.runs} runs gave every worker its own sub-task (n={a.n}, delay={a.delay})")
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "spawn_probe_results.json"), "w") as f:
        json.dump({"runs": a.runs, "n": a.n, "delay": a.delay, "launch": launch, "ok": good, "rows": rows}, f, indent=1)


if __name__ == "__main__":
    main()
