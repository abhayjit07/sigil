# Live runs (real model every run, no recording)

claude-cc/sonnet; `upstream` and `effects`, alternating. Correctness is structural: no error, the same files written, the same number of model calls.

| IR | Task | Config | Runs | Median s | Times s | Speedup vs upstream | Calls | Files | Errors |
|---|---|---|---|---|---|---|---|---|---|
| H00 | 0 | upstream | 2 | 51.11 | 48.7, 53.5 | 1.00× | [5] | [1] |  |
| H00 | 0 | effects | 2 | 55.29 | 55.6, 55.0 | 0.92× | [5] | [1] |  |
| H00 | 1 | upstream | 2 | 68.70 | 71.9, 65.5 | 1.00× | [5] | [1] |  |
| H00 | 1 | effects | 2 | 68.13 | 64.1, 72.2 | 1.01× | [5] | [1] |  |
| S01 | 0 | upstream | 2 | 14.58 | 14.9, 14.2 | 1.00× | [3] | [1] |  |
| S01 | 0 | effects | 2 | 5.57 | 5.7, 5.4 | 2.62× | [3] | [1] |  |
| S01 | 1 | upstream | 2 | 15.66 | 14.8, 16.5 | 1.00× | [3] | [1] |  |
| S01 | 1 | effects | 2 | 7.09 | 5.2, 9.0 | 2.21× | [3] | [1] |  |
