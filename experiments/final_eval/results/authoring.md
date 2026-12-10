# AG-IR generation: Claude Code subagents as Sigil's DIRECT front-end

Each IR was written by one blind Claude Code subagent (Opus 5.5) from the same inputs Sigil's direct front-end gives its model (`author_agir_direct` instruction, `writing-ag-ir.md`, two golden IRs, the SKILL.md), plus a mechanical validator (parse, lower, `jac check`, residual gates G4/G4_INPUT/constraints/G6_ENV/G6_PAR-hard; no model) it could run at most 3 times. Tokens, tool calls and time are the subagent's own usage report.

| IR | Tokens | Tool calls | Time s | Validation runs | First run | Final | Nodes (model) | Tools | Effect sources (declared / inferred / default) |
|---|---|---|---|---|---|---|---|---|---|
| H00 | 78,755 | 9 | 149 | 2 | VALID with 1 G6_ENV finding (unguarded write in save_response); wrapped in try/except OSError | VALID | 10 (5) | 4 | 4 / 2 / 6 |
| S01 | 60,030 | 5 | 64 | 1 | VALID, 0 findings | VALID | 9 (3) | 5 | 5 / 0 / 4 |
| S02 | 63,073 | 8 | 57 | 1 | VALID, 0 findings | VALID | 8 (4) | 3 | 3 / 0 / 5 |
| S03 | 61,004 | 5 | 75 | 2 | VALID with 3 G6_ENV findings (write-mode open() flagged); wrapped writes in try/except OSError | VALID | 9 (1) | 7 | 7 / 6 / 2 |
| S04 | 62,670 | 6 | 67 | 1 | VALID, 0 findings | VALID | 8 (1) | 6 | 6 / 2 / 2 |
| S05 | 64,063 | 5 | 76 | 1 | VALID, 0 findings | VALID | 8 (0) | 7 | 15 / 0 / 1 |
| S06 | 62,415 | 4 | 67 | 1 | VALID, 0 findings | VALID | 8 (2) | 4 | 5 / 2 / 3 |
| S07 | 64,798 | 6 | 88 | 2 | 3 G6_ENV findings (filename lookups invented defaults); fixed by returning an empty sentinel | VALID | 9 (2) | 6 | 6 / 2 / 3 |
| S08 | 60,499 | 5 | 50 | 1 | VALID, 0 findings | VALID | 6 (0) | 5 | 8 / 0 / 1 |
| S09 | 61,713 | 6 | 69 | 2 | VALID with 3 G6_ENV findings (no error handling around YAML parse and writes); added try blocks | VALID | 8 (0) | 7 | 7 / 0 / 1 |
| S10 | 61,348 | 7 | 57 | 2 | VALID with 1 G6_ENV finding (unguarded open() in save_report); wrapped in try/except | VALID | 5 (1) | 3 | 4 / 1 / 2 |
| S11 | 60,400 | 5 | 46 | 1 | VALID, 0 findings | VALID | 7 (3) | 3 | 3 / 0 / 4 |

**12 IRs:** 12 VALID; 7 valid and gate-clean on the first validation run. Median 62,064 tokens (range 60,030–78,755), median 67 s (range 46–149 s) per IR.

For comparison, the logged raise2 compile of the same hipaa skill (2026-11-30, `claude-cc/sonnet`): 46 model calls, 2.08M input + 213k output tokens, 1014 s of model time, plus a graph-store failure that lost the result.
