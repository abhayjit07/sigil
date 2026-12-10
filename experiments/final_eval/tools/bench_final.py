#!/usr/bin/env python3
"""The p1-p16 mechanism probes (experiments/effects/bench.py), re-run on the final
code with an `upstream` column (Sigil at c62f8b4, lowered in the upstream worktree).

    python3 experiments/final_eval/tools/bench_final.py [--runs 5] [--delay 1.0]

bench.py is imported, not edited: its results and IR templates go to
experiments/final_eval/results/bench/ instead of experiments/effects/.
Correct = byte-equal to the first `seq` run (bench.py's rule); `upstream` runs after
`seq`, so its correctness column also checks upstream == our sequential lowering.
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
FE = os.path.dirname(HERE)
REPO = os.path.abspath(os.path.join(FE, "..", ".."))
sys.path.insert(0, os.path.join(REPO, "experiments", "effects"))
import bench  # noqa: E402

UPSTREAM = os.environ.get("FE_UPSTREAM", "/private/tmp/claude-501/s/568147668770/scratchpad/upstream-wt")
OUT = os.path.join(FE, "results", "bench")
os.makedirs(OUT, exist_ok=True)
bench.HERE = OUT
bench.MODES = [("seq", {"SIGIL_ILP": "0"}), ("upstream", {"FE_UPSTREAM_LOWER": "1"}),
               ("carries", {"SIGIL_EFFECTS": "0"}), ("effects", {})]
_sh = bench.sh


def sh(cmd, env=None, cwd=None, timeout=900):
    if env and env.get("FE_UPSTREAM_LOWER") == "1" and len(cmd) >= 5 and cmd[2] == "lower":
        return _sh(["jac", "run", "--no-serve", "_driver_lower.jac", "--", cmd[3], cmd[4]], cwd=UPSTREAM, timeout=timeout)
    return _sh(cmd, env=env, cwd=cwd, timeout=timeout)


bench.sh = sh

if __name__ == "__main__":
    bench.main()
