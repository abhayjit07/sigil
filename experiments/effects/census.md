# Phase 0: parallelism census

10 compiled IRs, 61 nodes. Produced by `census.jac` + `census_report.py`; no model calls.

| IR | Nodes | Chain segs (max len) | Stages ≥2 (widths) | Steps in stages | Lowered stages | Guarded | Hard G6_PAR | Advisory | DLP cands | Analysis ms | Lowering ms |
|---|---|---|---|---|---|---|---|---|---|---|---|
| examples/csv-clean/csv-clean.agir | 16 | 9 (4) | 0 (—) | 0 / 16 | 0 | 0 | 0 | 0 | 7 | 2.48 | 25.7 |
| examples/writing-plans/writing-plans.agir | 6 | 1 (5) | 1 (2) | 2 / 6 | 1 | 0 | 0 | 0 | 0 | 0.65 | 7.1 |
| docs/reference/agir-cookbook/bug_report.agir | 4 | 1 (3) | 0 (—) | 0 / 4 | 0 | 0 | 0 | 0 | 0 | 0.71 | 11.8 |
| docs/reference/agir-cookbook/confirm_delete.agir | 5 | 2 (2) | 0 (—) | 0 / 5 | 0 | 0 | 0 | 0 | 0 | 1.21 | 9.2 |
| docs/reference/agir-cookbook/contact_to_csv.agir | 5 | 1 (4) | 1 (2) | 2 / 5 | 1 | 0 | 0 | 0 | 0 | 0.65 | 7.2 |
| docs/reference/agir-cookbook/doc_tldr.agir | 4 | 1 (3) | 0 (—) | 0 / 4 | 0 | 0 | 0 | 0 | 0 | 0.05 | 9.0 |
| docs/reference/agir-cookbook/grep_summary.agir | 6 | 1 (5) | 1 (2) | 2 / 6 | 1 | 0 | 0 | 0 | 0 | 0.07 | 11.5 |
| docs/reference/agir-cookbook/md_to_text.agir | 4 | 1 (3) | 0 (—) | 0 / 4 | 0 | 0 | 0 | 0 | 0 | 0.65 | 11.7 |
| docs/reference/agir-cookbook/word_frequency.agir | 4 | 1 (3) | 0 (—) | 0 / 4 | 0 | 0 | 0 | 0 | 0 | 0.37 | 10.7 |
| experiments/effects/eval_runs/hipaa/hipaa-compliance.agir | 7 | 1 (6) | 1 (2) | 2 / 7 | 1 | 0 | 0 | 0 | 0 | 0.14 | 322.2 |

**Total:** 4 stages of ≥2 steps, 8 / 61 steps (13.1%) inside one; 4 lowered as flow/wait, 0 behind a runtime alias guard; lowering errors: 0.

## How each node's effects were obtained

| Source | Nodes |
|---|---|
| inferred | 25 |
| default | 24 |
| declared | 12 |

Nodes defaulted to unknown (top = `proc:exec`), by reason: none

Code tools: 37 (26 with a Python body, written to `tools_all.jsonl` for Phase 1); inferred unknown, by reason: no code to read (11)

## Multi-step stages

- `writing-plans.agir`: verify, save
- `contact_to_csv.agir`: build_row, extract_path
- `grep_summary.agir`: extract_path, extract_pattern
- `hipaa-compliance.agir`: classify_request, identify_scope

## Hard and advisory G6_PAR notes

- none

## Parallel-map (DLP) candidates (not lowered yet)

- `csv-clean.agir`: carry 'proposed_headers' (list) feeds tool-backed code node 'apply_header_rename' — item-parallel map candidate (language-level parallelism, no harness support needed)
- `csv-clean.agir`: carry 'proposed_headers' (list) feeds tool-backed code node 'write_cleaned_csv' — item-parallel map candidate (language-level parallelism, no harness support needed)
- `csv-clean.agir`: carry 'proposed_headers' (list) feeds tool-backed code node 'verify_headers_match_proposed_order' — item-parallel map candidate (language-level parallelism, no harness support needed)
- `csv-clean.agir`: carry 'written_headers' (list) feeds tool-backed code node 'check_parses_with_header' — item-parallel map candidate (language-level parallelism, no harness support needed)
- `csv-clean.agir`: carry 'written_headers' (list) feeds tool-backed code node 'verify_header_regex' — item-parallel map candidate (language-level parallelism, no harness support needed)
- `csv-clean.agir`: carry 'written_headers' (list) feeds tool-backed code node 'verify_header_uniqueness' — item-parallel map candidate (language-level parallelism, no harness support needed)
- `csv-clean.agir`: carry 'written_headers' (list) feeds tool-backed code node 'verify_headers_match_proposed_order' — item-parallel map candidate (language-level parallelism, no harness support needed)

## Unknown-effect nodes

- none
