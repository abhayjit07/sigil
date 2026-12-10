# Raw final-evaluation artifacts

These were copied on 2026-12-10 from the scratch work folder (`fe_work`) and committed, so
nothing from the evaluation lives only in a scratch folder. The raw call outputs include the
local Claude Code session preamble: paths, installed plugins and hooks. They contain no keys
(`"apiKeySource":"none"` in every call).

| Path | What it holds |
|---|---|
| `rec/<ID>_<task>.pkl` | The recordings every replay used: per prompt hash, the slot's parsed answer and its latency. |
| `rec/live_*.pkl` | What the live runs recorded. |
| `calls/<ID>_<task>.log` and `.log.d/<n>.out` | The counting shim's call list, and each `claude -p` call's raw stream-json output (tokens, duration). |
| `pipeline/` | Logs of each `finish_pipeline.sh` step, the tests, and both re-runs. |
| `run_traces/<ID>/<cfg>/trace.jsonl` | The step trace (`AGIR_PROGRESS`) of the LAST run in each run folder. The first run's trace of each group is also in `runs/replay.jsonl`. |
| `replay_progress.jsonl` | One line per run of the main replay, in run order. |

To replay again, rebuild the run folders with `run_eval.py setup`, then put `rec/` back:

    FE_WORK=<dir> python3 experiments/final_eval/run_eval.py setup
    cp -R experiments/final_eval/raw/rec <dir>/rec
    FE_WORK=<dir> python3 experiments/final_eval/run_eval.py replay

The run folders themselves (346 MB in `fe_work/run/`) were not copied: every other file in them
duplicates something in the repo. That covers the lowered `agent.jac` (`lowered/`), the bundles
(`skills/*/bundle/`), `sigil_claude_cc.jac` (`src/`), and `replay_runner.jac` (the pre-fix
version, as committed in `8079269`). This was checked by content hash over all 837 files.
