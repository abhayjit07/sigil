# Runs: speed and correctness (record once, replay)

Every model answer and its latency come from ONE recorded `upstream` run (claude-cc/sonnet); replays sleep the recorded latency (scale 1.0), so every configuration sees identical answers and latencies. Times are the walker's own wall clock (jac start-up excluded). **Correct** = the report and every file the run wrote are byte-equal to the first `upstream` replay of that task. Parallel configurations launch each stage's steps in a random order (`SIGIL_ILP_SHUFFLE=1`). **Ideal** = (sum of step times) / (critical path) from the upstream trace and our effects-mode stages.

| IR | Task | Config | Runs | Median s | Speedup vs upstream | Ideal | Correct | Wrong runs differ in | Model calls | Guard decisions | Errors |
|---|---|---|---|---|---|---|---|---|---|---|---|
| H00 | 0 | upstream | 5 | 53.84 | 1.00× |  | 5/5 |  | [5] | — |  |
| H00 | 0 | seq | 5 | 53.84 | 1.00× |  | 5/5 |  | [5] | — |  |
| H00 | 0 | carries | 5 | 50.97 | 1.06× |  | 5/5 |  | [5] | — |  |
| H00 | 0 | effects | 5 | 50.98 | 1.06× | 1.06× | 5/5 |  | [5] | — |  |
| H00 | 1 | upstream | 5 | 60.37 | 1.00× |  | 5/5 |  | [5] | — |  |
| H00 | 1 | seq | 5 | 60.36 | 1.00× |  | 5/5 |  | [5] | — |  |
| H00 | 1 | carries | 5 | 57.76 | 1.05× |  | 5/5 |  | [5] | — |  |
| H00 | 1 | effects | 5 | 57.76 | 1.05× | 1.05× | 5/5 |  | [5] | — |  |
| H00r | 0 | upstream | 5 | 17.09 | 1.00× |  | 5/5 |  | [3] | — |  |
| H00r | 0 | seq | 5 | 17.08 | 1.00× |  | 5/5 |  | [3] | — |  |
| H00r | 0 | carries | 5 | 15.73 | 1.09× |  | 5/5 |  | [3] | — |  |
| H00r | 0 | effects | 5 | 15.73 | 1.09× | 1.09× | 5/5 |  | [3] | parallel×5 |  |
| H00r | 1 | upstream | 5 | 30.33 | 1.00× |  | 5/5 |  | [3] | — |  |
| H00r | 1 | seq | 5 | 30.33 | 1.00× |  | 5/5 |  | [3] | — |  |
| H00r | 1 | carries | 5 | 28.95 | 1.05× |  | 5/5 |  | [3] | — |  |
| H00r | 1 | effects | 5 | 28.95 | 1.05× | 1.05× | 5/5 |  | [3] | parallel×5 |  |
| M1 | 0 | upstream | 20 | 0.28 | 1.00× |  | 20/20 |  | [0] | — |  |
| M1 | 0 | seq | 20 | 0.28 | 0.99× |  | 20/20 |  | [0] | — |  |
| M1 | 0 | carries | 20 | 0.29 | 0.97× |  | 10/20 | audit.json×6 | [0] | — | JSONDecodeError: Extra data: line 10 column 5 (char 98); JSONDecodeError: Extra data: line 8 column 2 (char 75) |
| M1 | 0 | effects | 20 | 0.28 | 0.99× | 1.00× | 20/20 |  | [0] | — |  |
| M1 | 1 | upstream | 20 | 0.28 | 1.00× |  | 20/20 |  | [0] | — |  |
| M1 | 1 | seq | 20 | 0.29 | 0.96× |  | 20/20 |  | [0] | — |  |
| M1 | 1 | carries | 20 | 0.30 | 0.93× |  | 17/20 | audit.json×2 | [0] | — | JSONDecodeError: Extra data: line 10 column 2 (char 116) |
| M1 | 1 | effects | 20 | 0.29 | 0.97× | 1.00× | 20/20 |  | [0] | — |  |
| R_grep | 0 | upstream | 5 | 4.93 | 1.00× |  | 5/5 |  | [3] | — |  |
| R_grep | 0 | seq | 5 | 4.94 | 1.00× |  | 5/5 |  | [3] | — |  |
| R_grep | 0 | carries | 5 | 3.85 | 1.28× |  | 5/5 |  | [3] | — |  |
| R_grep | 0 | effects | 5 | 3.85 | 1.28× | 1.29× | 5/5 |  | [3] | — |  |
| R_wp | 0 | upstream | 5 | 23.36 | 1.00× |  | 5/5 |  | [2] | — |  |
| R_wp | 0 | seq | 5 | 23.36 | 1.00× |  | 5/5 |  | [2] | — |  |
| R_wp | 0 | carries | 5 | 23.36 | 1.00× |  | 5/5 |  | [2] | — |  |
| R_wp | 0 | effects | 5 | 23.36 | 1.00× | 1.00× | 5/5 |  | [2] | — |  |
| S01 | 0 | upstream | 5 | 17.34 | 1.00× |  | 5/5 |  | [3] | — |  |
| S01 | 0 | seq | 5 | 17.34 | 1.00× |  | 5/5 |  | [3] | — |  |
| S01 | 0 | carries | 5 | 6.21 | 2.79× |  | 5/5 |  | [3] | — |  |
| S01 | 0 | effects | 5 | 6.21 | 2.79× | 2.80× | 5/5 |  | [3] | — |  |
| S01 | 1 | upstream | 5 | 17.24 | 1.00× |  | 5/5 |  | [3] | — |  |
| S01 | 1 | seq | 5 | 17.24 | 1.00× |  | 5/5 |  | [3] | — |  |
| S01 | 1 | carries | 5 | 8.50 | 2.03× |  | 5/5 |  | [3] | — |  |
| S01 | 1 | effects | 5 | 8.51 | 2.03× | 2.03× | 5/5 |  | [3] | — |  |
| S02 | 0 | upstream | 5 | 8.39 | 1.00× |  | 5/5 |  | [4] | — |  |
| S02 | 0 | seq | 5 | 8.39 | 1.00× |  | 5/5 |  | [4] | — |  |
| S02 | 0 | carries | 5 | 4.38 | 1.92× |  | 5/5 |  | [4] | — |  |
| S02 | 0 | effects | 5 | 4.38 | 1.91× | 1.92× | 5/5 |  | [4] | — |  |
| S02 | 1 | upstream | 5 | 8.05 | 1.00× |  | 5/5 |  | [4] | — |  |
| S02 | 1 | seq | 5 | 8.05 | 1.00× |  | 5/5 |  | [4] | — |  |
| S02 | 1 | carries | 5 | 4.38 | 1.84× |  | 5/5 |  | [4] | — |  |
| S02 | 1 | effects | 5 | 4.38 | 1.84× | 1.85× | 5/5 |  | [4] | — |  |
| S03 | 0 | upstream | 5 | 2.27 | 1.00× |  | 5/5 |  | [1] | — |  |
| S03 | 0 | seq | 5 | 2.28 | 1.00× |  | 5/5 |  | [1] | — |  |
| S03 | 0 | carries | 5 | 2.28 | 1.00× |  | 5/5 |  | [1] | — |  |
| S03 | 0 | effects | 5 | 2.28 | 1.00× | 1.00× | 5/5 |  | [1] | — |  |
| S03 | 1 | upstream | 5 | 2.84 | 1.00× |  | 5/5 |  | [1] | — |  |
| S03 | 1 | seq | 5 | 2.85 | 1.00× |  | 5/5 |  | [1] | — |  |
| S03 | 1 | carries | 5 | 2.85 | 1.00× |  | 5/5 |  | [1] | — |  |
| S03 | 1 | effects | 5 | 2.84 | 1.00× | 1.00× | 5/5 |  | [1] | — |  |
| S04 | 0 | upstream | 5 | 1.60 | 1.00× |  | 5/5 |  | [1] | — |  |
| S04 | 0 | seq | 5 | 1.60 | 1.00× |  | 5/5 |  | [1] | — |  |
| S04 | 0 | carries | 5 | 1.60 | 1.00× |  | 5/5 |  | [1] | — |  |
| S04 | 0 | effects | 5 | 1.60 | 1.00× | 1.01× | 5/5 |  | [1] | — |  |
| S04 | 1 | upstream | 5 | 1.71 | 1.00× |  | 5/5 |  | [1] | — |  |
| S04 | 1 | seq | 5 | 1.71 | 1.00× |  | 5/5 |  | [1] | — |  |
| S04 | 1 | carries | 5 | 1.71 | 1.00× |  | 5/5 |  | [1] | — |  |
| S04 | 1 | effects | 5 | 1.71 | 1.00× | 1.01× | 5/5 |  | [1] | — |  |
| S05 | 0 | upstream | 20 | 0.28 | 1.00× |  | 20/20 |  | [0] | — |  |
| S05 | 0 | seq | 20 | 0.28 | 1.01× |  | 20/20 |  | [0] | — |  |
| S05 | 0 | carries | 20 | 0.30 | 0.94× |  | 12/20 | audit.json×6 | [0] | — | JSONDecodeError: Extra data: line 10 column 5 (char 98); JSONDecodeError: Extra data: line 3 column 3 (char 21) |
| S05 | 0 | effects | 20 | 0.29 | 0.99× | 1.00× | 20/20 |  | [0] | — |  |
| S05 | 1 | upstream | 20 | 0.28 | 1.00× |  | 20/20 |  | [0] | — |  |
| S05 | 1 | seq | 20 | 0.28 | 1.01× |  | 20/20 |  | [0] | — |  |
| S05 | 1 | carries | 20 | 0.29 | 0.97× |  | 13/20 | audit.json×4 | [0] | — | JSONDecodeError: Extra data: line 11 column 5 (char 121); JSONDecodeError: Extra data: line 3 column 3 (char 21) |
| S05 | 1 | effects | 20 | 0.28 | 1.01× | 1.00× | 20/20 |  | [0] | — |  |
| S05s | 0 | upstream | 20 | 0.55 | 1.00× |  | 20/20 |  | [0] | — |  |
| S05s | 0 | seq | 20 | 0.54 | 1.01× |  | 20/20 |  | [0] | — |  |
| S05s | 0 | carries | 20 | 0.35 | 1.57× |  | 0/20 | audit.json×18 | [0] | — | JSONDecodeError: Extra data: line 3 column 3 (char 21) |
| S05s | 0 | effects | 20 | 0.54 | 1.00× | — | 20/20 |  | [0] | — |  |
| S05s | 1 | upstream | 20 | 0.53 | 1.00× |  | 20/20 |  | [0] | — |  |
| S05s | 1 | seq | 20 | 0.53 | 1.00× |  | 20/20 |  | [0] | — |  |
| S05s | 1 | carries | 20 | 0.36 | 1.48× |  | 0/20 | audit.json×14 | [0] | — | JSONDecodeError: Extra data: line 3 column 3 (char 21); JSONDecodeError: Extra data: line 9 column 3 (char 99) |
| S05s | 1 | effects | 20 | 0.54 | 0.99× | — | 20/20 |  | [0] | — |  |
| S06 | 0 | upstream | 10 | 4.19 | 1.00× |  | 10/10 |  | [2] | — |  |
| S06 | 0 | seq | 10 | 4.19 | 1.00× |  | 10/10 |  | [2] | — |  |
| S06 | 0 | carries | 10 | 4.20 | 1.00× |  | 10/10 |  | [2] | — |  |
| S06 | 0 | effects | 10 | 4.20 | 1.00× | 1.00× | 10/10 |  | [2] | — |  |
| S06 | 1 | upstream | 10 | 3.50 | 1.00× |  | 10/10 |  | [2] | — |  |
| S06 | 1 | seq | 10 | 3.50 | 1.00× |  | 10/10 |  | [2] | — |  |
| S06 | 1 | carries | 10 | 3.50 | 1.00× |  | 10/10 |  | [2] | — |  |
| S06 | 1 | effects | 10 | 3.50 | 1.00× | 1.00× | 10/10 |  | [2] | — |  |
| S07 | 0 | upstream | 10 | 4.00 | 1.00× |  | 10/10 |  | [2] | — |  |
| S07 | 0 | seq | 10 | 4.00 | 1.00× |  | 10/10 |  | [2] | — |  |
| S07 | 0 | carries | 10 | 2.52 | 1.59× |  | 10/10 |  | [2] | — |  |
| S07 | 0 | effects | 10 | 2.52 | 1.59× | 1.60× | 10/10 |  | [2] | — |  |
| S07 | 1 | upstream | 10 | 4.40 | 1.00× |  | 10/10 |  | [2] | — |  |
| S07 | 1 | seq | 10 | 4.40 | 1.00× |  | 10/10 |  | [2] | — |  |
| S07 | 1 | carries | 10 | 2.45 | 1.79× |  | 3/10 | report×7, digest.md×7 | [2] | — |  |
| S07 | 1 | effects | 10 | 2.45 | 1.79× | 1.81× | 10/10 |  | [2] | — |  |
| S07 | 2 | upstream | 10 | 4.29 | 1.00× |  | 10/10 |  | [2] | — |  |
| S07 | 2 | seq | 10 | 4.29 | 1.00× |  | 10/10 |  | [2] | — |  |
| S07 | 2 | carries | 10 | 2.47 | 1.74× |  | 4/10 | report×6, out/digest.md×6 | [2] | — |  |
| S07 | 2 | effects | 10 | 2.46 | 1.74× | 1.75× | 10/10 |  | [2] | — |  |
| S08 | 0 | upstream | 20 | 0.12 | 1.00× |  | 20/20 |  | [0] | — |  |
| S08 | 0 | seq | 20 | 0.12 | 1.02× |  | 20/20 |  | [0] | — |  |
| S08 | 0 | carries | 20 | 0.12 | 1.00× |  | 20/20 |  | [0] | — |  |
| S08 | 0 | effects | 20 | 0.12 | 1.01× | 1.00× | 20/20 |  | [0] | — |  |
| S08 | 1 | upstream | 20 | 0.10 | 1.00× |  | 20/20 |  | [0] | — |  |
| S08 | 1 | seq | 20 | 0.10 | 1.01× |  | 20/20 |  | [0] | — |  |
| S08 | 1 | carries | 20 | 0.10 | 1.00× |  | 20/20 |  | [0] | — |  |
| S08 | 1 | effects | 20 | 0.10 | 0.99× | 1.00× | 20/20 |  | [0] | — |  |
| S09 | 0 | upstream | 5 | 0.11 | 1.00× |  | 5/5 |  | [0] | — |  |
| S09 | 0 | seq | 5 | 0.14 | 0.79× |  | 5/5 |  | [0] | — |  |
| S09 | 0 | carries | 5 | 0.11 | 0.99× |  | 5/5 |  | [0] | — |  |
| S09 | 0 | effects | 5 | 0.11 | 0.95× | 1.08× | 5/5 |  | [0] | parallel×5 |  |
| S09 | 1 | upstream | 5 | 0.11 | 1.00× |  | 5/5 |  | [0] | — |  |
| S09 | 1 | seq | 5 | 0.11 | 1.08× |  | 5/5 |  | [0] | — |  |
| S09 | 1 | carries | 5 | 0.11 | 1.03× |  | 5/5 |  | [0] | — |  |
| S09 | 1 | effects | 5 | 0.11 | 1.06× | 1.09× | 5/5 |  | [0] | parallel×5 |  |
| S10 | 0 | upstream | 5 | 3.23 | 1.00× |  | 5/5 |  | [1] | — |  |
| S10 | 0 | seq | 5 | 3.23 | 1.00× |  | 5/5 |  | [1] | — |  |
| S10 | 0 | carries | 5 | 3.23 | 1.00× |  | 5/5 |  | [1] | — |  |
| S10 | 0 | effects | 5 | 3.23 | 1.00× | 1.00× | 5/5 |  | [1] | — |  |
| S10 | 1 | upstream | 5 | 1.98 | 1.00× |  | 5/5 |  | [1] | — |  |
| S10 | 1 | seq | 5 | 1.98 | 1.00× |  | 5/5 |  | [1] | — |  |
| S10 | 1 | carries | 5 | 1.99 | 1.00× |  | 5/5 |  | [1] | — |  |
| S10 | 1 | effects | 5 | 1.99 | 1.00× | 1.00× | 5/5 |  | [1] | — |  |
| S11 | 0 | upstream | 5 | 5.33 | 1.00× |  | 5/5 |  | [3] | — |  |
| S11 | 0 | seq | 5 | 5.33 | 1.00× |  | 5/5 |  | [3] | — |  |
| S11 | 0 | carries | 5 | 5.33 | 1.00× |  | 5/5 |  | [3] | — |  |
| S11 | 0 | effects | 5 | 5.33 | 1.00× | 1.00× | 5/5 |  | [3] | — |  |
| S11 | 1 | upstream | 5 | 4.58 | 1.00× |  | 5/5 |  | [3] | — |  |
| S11 | 1 | seq | 5 | 4.58 | 1.00× |  | 5/5 |  | [3] | — |  |
| S11 | 1 | carries | 5 | 4.59 | 1.00× |  | 5/5 |  | [3] | — |  |
| S11 | 1 | effects | 5 | 4.58 | 1.00× | 1.00× | 5/5 |  | [3] | — |  |

## Summary per configuration

| Config | Tasks | Runs | Correct runs | Tasks with ≥1 wrong run | Geo-mean speedup vs upstream (all tasks) | Geo-mean speedup (tasks with a model stage) |
|---|---|---|---|---|---|---|
| upstream | 33 | 310 | 310 | 0 | 1.00× | 1.00× |
| seq | 33 | 310 | 310 | 0 | 1.00× | 1.00× |
| carries | 33 | 310 | 229 | 8 | 1.19× | 1.44× |
| effects | 33 | 310 | 310 | 0 | 1.16× | 1.44× |
