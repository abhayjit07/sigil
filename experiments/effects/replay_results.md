# Phase 2/3: replay and live-smoke results

Replay: every model answer comes from one recorded sequential run (claude-cc/sonnet, Claude Code subscription) and sleeps for the recorded latency x scale. Times are the walker's own wall clock. Correct = same report and same output files as the first `seq` replay. Parallel modes shuffle each stage's launch order.

| Skill | Task | Mode | Runs | Median s | Speedup vs seq | Ideal | Achieved/ideal | Correct | Model calls | Guard |
|---|---|---|---|---|---|---|---|---|---|---|
| grep_summary | 0 | seq | 5 | 6.46 | 1.00x | — | — | 5/5 | [3] | — |
| grep_summary | 0 | carries | 5 | 4.7 | 1.37x | — | — | 5/5 | [3] | — |
| grep_summary | 0 | effects | 5 | 4.7 | 1.37x | 1.38x | 100% | 5/5 | [3] | — |
| hipaa-compliance | 0 | seq | 5 | 21.26 | 1.00x | — | — | 5/5 | [3] | — |
| hipaa-compliance | 0 | carries | 5 | 19.03 | 1.12x | — | — | 5/5 | [3] | — |
| hipaa-compliance | 0 | effects | 5 | 19.03 | 1.12x | 1.12x | 100% | 5/5 | [3] | — |
| hipaa-compliance | 1 | seq | 5 | 27.56 | 1.00x | — | — | 5/5 | [3] | — |
| hipaa-compliance | 1 | carries | 5 | 25.04 | 1.10x | — | — | 5/5 | [3] | — |
| hipaa-compliance | 1 | effects | 5 | 25.04 | 1.10x | 1.10x | 100% | 5/5 | [3] | — |
| writing-plans | 0 | seq | 5 | 15.57 | 1.00x | — | — | 5/5 | [2] | — |
| writing-plans | 0 | carries | 5 | 15.57 | 1.00x | — | — | 5/5 | [2] | — |
| writing-plans | 0 | effects | 5 | 15.57 | 1.00x | 1.00x | 100% | 5/5 | [2] | — |

Geometric-mean speedup vs seq: effects **1.14x**, carries-only 1.14x (over 4 tasks).

## Recording runs (live, sequential, claude-cc/sonnet)

| Task | Walker s | Wall s | Model calls | Error |
|---|---|---|---|---|
| grep_summary#0 | 6.436 | 10.06 | 3 |  |
| writing-plans#0 | 15.538 | 18.66 | 2 |  |
| hipaa-compliance#0 | 21.232 | 24.84 | 3 |  |
| hipaa-compliance#1 | 27.52 | 30.34 | 3 |  |

## Live smoke runs (effects mode, claude-cc/sonnet)

| Task | Walker s | Model calls | Guard | Error |
|---|---|---|---|---|
| grep_summary#0 | 9.319 | 3 | — |  |
| hipaa-compliance#0 | 21.814 | 3 | — |  |
