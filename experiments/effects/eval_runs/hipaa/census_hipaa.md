# Phase 0: parallelism census

1 compiled IRs, 7 nodes. Produced by `census.jac` + `census_report.py`; no model calls.

| IR | Nodes | Chain segs (max len) | Stages ≥2 (widths) | Steps in stages | Lowered stages | Guarded | Hard G6_PAR | Advisory | DLP cands | Analysis ms | Lowering ms |
|---|---|---|---|---|---|---|---|---|---|---|---|
| experiments/effects/eval_runs/hipaa/hipaa-compliance.agir | 7 | 1 (6) | 1 (2) | 2 / 7 | 1 | 0 | 0 | 0 | 0 | 0.14 | 322.2 |

**Total:** 1 stages of ≥2 steps, 2 / 7 steps (28.6%) inside one; 1 lowered as flow/wait, 0 behind a runtime alias guard; lowering errors: 0.

## How each node's effects were obtained

| Source | Nodes |
|---|---|
| default | 4 |
| declared | 3 |

Nodes defaulted to unknown (top = `proc:exec`), by reason: none

Code tools: 3 (1 with a Python body, written to `tools_hipaa.jsonl` for Phase 1); inferred unknown, by reason: no code to read (2)

## Multi-step stages

- `hipaa-compliance.agir`: classify_request, identify_scope

## Hard and advisory G6_PAR notes

- none

## Parallel-map (DLP) candidates (not lowered yet)

- none

## Unknown-effect nodes

- none
