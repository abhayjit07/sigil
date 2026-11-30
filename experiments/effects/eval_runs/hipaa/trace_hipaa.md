# Phase 1: inferred effects vs the tracer

Tools traced: **1** (code tools with a Python body, across the census IRs). Each ran once on synthetic arguments in a sandbox; events outside the sandbox were recorded and denied.

| Metric | Value |
|---|---|
| Soundness: tools with an observed effect the inference missed | **0 / 1** |
| Coverage: tools inferred unknown (top) | 0 / 1 |
| Precision loss: unknown tools that showed no effect when traced | 0 / 0 |
| Tools that raised on the synthetic input (events up to the error still checked) | 0 / 1 |

Unknown, by reason: none

| IR | Tool | Inferred | Observed | Missed | Error |
|---|---|---|---|---|---|
| hipaa-compliance.agir | load_references_tool | pure | — | 0 |  |
