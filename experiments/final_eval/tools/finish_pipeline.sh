#!/bin/bash
# Runs the rest of the final evaluation unattended, one step at a time, after the main
# replay (pid given as $1) exits. Each step logs to $LOGDIR/<step>.log and appends a
# line "<time> <step> exit=<code>" to $LOGDIR/pipeline.status.
#
#   bash experiments/final_eval/tools/finish_pipeline.sh <replay_pid>
#
# Order: S05s stress replay -> live subset (S01, H00; real claude-cc calls) -> p1-p16
# bench with the upstream column -> spawn probe -> the three test groups (as CLAUDE.md
# lists them, as separate processes) -> tables.
cd "$(dirname "$0")/../../.." || exit 1
LOGDIR="${FE_WORK:-/private/tmp/claude-501/s/568147668770/scratchpad/fe_work}/pipeline"
mkdir -p "$LOGDIR"
st() { echo "$(date +%H:%M:%S) $1 exit=$2" >> "$LOGDIR/pipeline.status"; }

if [ -n "$1" ]; then
  while kill -0 "$1" 2>/dev/null; do sleep 20; done
fi
st replay_done 0

# Re-run the replay groups that failed for reasons outside the measurement: S11 (all seq/
# carries/effects runs died with "ModuleNotFoundError: _jac_app_<hash>" at 14:44, cause unknown)
# and S02 (one run hit a graph-store PgWireError 40001 because a manual `jac run` shared the
# fe_work project at 14:48). Their old rows move to runs/replay_superseded.jsonl, kept.
if [ -n "$RERUN" ]; then
  python3 - "$RERUN" <<'EOF'
import json, sys
ids = set(sys.argv[1].split(","))
p = "experiments/final_eval/runs/replay.jsonl"
keep, gone = [], []
for l in open(p):
    (gone if json.loads(l)["id"] in ids else keep).append(l)
open(p, "w").writelines(keep)
open("experiments/final_eval/runs/replay_superseded.jsonl", "a").writelines(gone)
print("moved", len(gone), "rows")
EOF
  python3 -W ignore experiments/final_eval/run_eval.py replay --only "$RERUN" > "$LOGDIR/rerun.log" 2>&1; st rerun_$RERUN $?
fi

python3 -W ignore experiments/final_eval/run_eval.py replay --only S05s > "$LOGDIR/stress.log" 2>&1; st stress $?
python3 -W ignore experiments/final_eval/run_eval.py live --only S01,H00 --runs 2 > "$LOGDIR/live.log" 2>&1; st live $?
python3 -W ignore experiments/final_eval/tools/summarize_calls.py > "$LOGDIR/calls.log" 2>&1; st calls $?
python3 -W ignore experiments/final_eval/tools/bench_final.py --runs 5 > "$LOGDIR/bench.log" 2>&1; st bench $?
python3 -W ignore experiments/effects/spawn_probe.py --runs 20 > "$LOGDIR/spawn.log" 2>&1; st spawn $?

t0=$(date +%s); jac test src/*.test.jac src/report_fix_tests.jac src/lowering_fix_tests.jac > "$LOGDIR/test_core.log" 2>&1; c=$?; echo "wall_s=$(( $(date +%s) - t0 ))" >> "$LOGDIR/test_core.log"; st test_core $c
t0=$(date +%s); jac test src/compiler/ai/*.test.jac > "$LOGDIR/test_ai.log" 2>&1; c=$?; echo "wall_s=$(( $(date +%s) - t0 ))" >> "$LOGDIR/test_ai.log"; st test_ai $c
t0=$(date +%s); jac test src/lowering_fix_tests.jac > "$LOGDIR/test_lowering_fix.log" 2>&1; c=$?; echo "wall_s=$(( $(date +%s) - t0 ))" >> "$LOGDIR/test_lowering_fix.log"; st test_lowering_fix $c
t0=$(date +%s); jac test src/compiler/mechanical/compiler.test.jac > "$LOGDIR/test_compiler.log" 2>&1; c=$?; echo "wall_s=$(( $(date +%s) - t0 ))" >> "$LOGDIR/test_compiler.log"; st test_compiler $c

python3 experiments/final_eval/make_tables.py > "$LOGDIR/tables.log" 2>&1; st tables $?
st all_done 0
