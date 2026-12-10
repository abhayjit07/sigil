# Final evaluation: effect-parallel AG-IR lowering (CSE 583)

All artifacts are in `experiments/final_eval/`. Every table regenerates from the raw rows with
`python3 experiments/final_eval/make_tables.py`. The day-by-day record is in `PROJECT_LOG.md`
(entries dated 2026-12-10).

## 1. What was evaluated, and against what

We compare four ways of lowering the same AG-IR. "Without our solution" means Sigil as it was
before our first commit.

| Config | Compiler | Meaning |
|---|---|---|
| `upstream` | Sigil at `c62f8b4` (the commit before `10e275a`), in a git worktree, same jac 0.37.25 | **Without our work.** Lowering is purely sequential. Upstream's `extract_concurrency` only *advises* parallel stages (G6_PAR opportunities). |
| `seq` | our tree, `SIGIL_ILP=0` | Sanity check: our compiler with parallel lowering off |
| `carries` | our tree, `SIGIL_EFFECTS=0` | **Naive parallelization:** what lowering upstream's own advisory stages would do |
| `effects` | our tree (default) | **Our solution:** carries + inferred and declared effects, plus runtime alias guards |

**AG-IR generation (the GSI's suggestion).** Sigil's own front-end is expensive: the logged raise2
compile of the hipaa skill took 46 model calls, 2.08M input and 213k output tokens, and about 17
minutes. So one blind Claude Code subagent wrote each AG-IR instead. It got the same inputs as Sigil's
DIRECT front-end:
- the `author_agir_direct` instruction;
- `writing-ag-ir.md`;
- two golden IRs;
- the SKILL.md.

It also got a mechanical validator, which it could run at most 3 times: parse, `transpile_ir`, `jac
check`, and the gates that need no model. The authors were told nothing about the analysis or the
hazards. The IRs are frozen and none were hand-edited, except the two labelled variants below.

**Workload.** The workload is 11 synthetic skills (S01–S11), each with an oracle and tasks
pre-registered before any authoring. The other entries are:
- H00, the real hipaa compliance skill (9 KB, fetched from its public repository), authored the same way;
- H00r, the raise2 IR of that same skill;
- R_grep and R_wp, two repository IRs;
- M1, S05 with every ledger tool falsely declared `pure` (labelled mutation);
- S05s, S05 with a 50 ms sleep inside each read-modify-write (labelled stress variant).

R_contact (`contact_to_csv`) could not be recorded; see section 7.

**Running.** One `upstream` run per task was recorded live with claude-cc/sonnet, which saves each
answer and its latency per prompt hash. All four configurations then replay those answers with the
recorded latency (scale 1.0). Identical answers and latencies mean that:
- a difference in output is a real race;
- a difference in time comes from scheduling alone.

Parallel configurations launch each stage's steps in a random order (`SIGIL_ILP_SHUFFLE=1`). A run
is **correct** when its report and every file it wrote are byte-equal to the first `upstream`
replay.

## 2. Front-end cost (results/authoring.md)

- **All 12 authored IRs are VALID with 0 findings.** 7 were clean on the first validator run. The other 5 needed a second run, all for G6_ENV findings (unguarded `open()` calls, invented default filenames).
- **Cost per IR:** 60–79k subagent tokens (median 62k), 46–149 s, 4–9 tool calls.
- **The same hipaa skill through the two front-ends:**
  - Claude Code: 78,755 tokens and 149 s for 10 nodes, 2 parallel stages.
  - raise2: 46 calls and 2.29M tokens for 7 nodes, 2 stages (one of them guarded).
- **Every author declared effects** (the direct prompt allows it), and most added `require_before` constraints of their own accord.

## 3. Static results (results/static.md, results/constraints.md)

- **Lowering:** 72 of 72 modules (18 IRs × 4 configurations) pass `jac check`. That count includes the S05s stress variant.
- **Upstream recommends the races.** Upstream's advisory stages, and carries-only lowering, put **21 of the 26 pre-registered true-conflict step pairs** in one stage: S05 (10), M1 (10) and S07 (1). Upstream does add a manual caution ("≥2 ACT nodes — verify write isolation") to the S05 and S07 stages. It adds the same caution to hipaa's *disjoint* `emit_review ∥ emit_technical_assessment`, so it cannot tell a real conflict from a safe pair.
- **Effects mode puts 0 of 26 true-conflict pairs together.** It keeps 22 of the 25 independent pairs that carries-only parallelizes.
- **Ordering:** the authors wrote 17 `require_before` constraints. Carries-only puts both ends of 3 of them in one stage (`report_after_updates` in S05 and M1, `summary_first` in S07). Effects mode does this to none.
- **Manual audit of each effects-mode parallel pair against its SKILL.md:** none changes behaviour. The two `verify ∥ save` pairs (H00, R_wp) are safe, because no later step reads the check's result, so `save` runs whatever the check finds, exactly as in the sequential order.
- **Inference alone is enough here.** With every declared effect stripped, the effects-mode stages are identical on all 13 authored IRs. For M1, inference from the code overrides the false `pure` declarations, and the lowering records a `G6_PAR (declared≠code)` note.
- **Precision losses, all in the safe direction:**
  - S03's three disjoint export writes are serialized: `os.makedirs('export')` is read as `fs:write(export)`, plus `*`.
  - S07's append target is inferred as `*`, so the pair is serialized statically. The runtime guard is never used.
- **Hazards the authors did not realize** (reported, not re-prompted):
  - S08: the author chained the shell steps through a status carry.
  - S10: the announcement step reads the save step's output.
  - S06: contiguous stage packing never pairs the two appends.
  - S09: the chain never puts the PyYAML step next to an independent step.
- **Packing limitation:** `_pack_stages` groups only *contiguous* steps. In S06 the two model calls are never in one stage, in either mode, so that parallelism is lost.
- **Analysis cost:** 0.48–3.41 ms per IR. Lowering: 7–25 ms.

## 4. Soundness against a dynamic tracer (results/trace.md)

Each of the 83 Python tool bodies ran once in a sandbox on synthetic arguments, with an audit hook
recording every file, process, network and environment event.
- **0 of 83 tools showed an effect the inference missed.**
- **7 are inferred as unknown (top):** the built-in `write_file` 6 times (built-ins are checked against the toolib table, not inferred), and the PyYAML tool once. None of the 7 were quiet when traced, i.e. there was no precision loss on traced behaviour.
- **4 tools still raise on synthetic input,** so their traces are partial.
- **Two tracer fixes were needed:**
  - On this Python, `import hashlib` "opens" the pseudo-file `<unknown>`; the tracer now ignores pseudo-filenames.
  - Tools that parse their input as JSON are re-run once with JSON content, so the ledger tools' writes are exercised.

## 5. Mechanism probes (results/bench/results.md)

Thirteen probe IRs run in all four lowerings, 5 shuffled runs each. Code steps rewrite a JSON ledger with a 1 s gap; model steps sleep 1 s.
- **Carries-only is wrong in all 35 runs of the 7 probes where two steps share a file:**
  - p1: a false `pure` declaration;
  - p2: declared writes;
  - p3, p4, p8: writes found by inference;
  - p5: two carries holding one path;
  - p16: two shell commands writing one file.
- **Effects mode is correct in 65 of 65 runs.** It serializes those 7. For p5 the guard detects the alias, and for p1 the inferred write overrides the declaration.
- **It keeps every independent overlap:** 1.96× for two steps and 2.91× for three. The guard proves the paths distinct for p10 and p15.
- **Upstream equals seq** to within 0.01 s on every probe.
- **The p1 result changed since the 2026-11-30 report:** it is now correct, where that report said "declared effects are trusted".

## 6. Whole skills: record once, replay in all four lowerings (results/replay.md)

**Scale:**
- 33 tasks: 32 authored and real tasks, plus the stress variant.
- 1,240 runs: 310 per lowering. 5 per task; 10 for S06 and S07; 20 for S05, M1, S08 and S05s.
- 0 replay misses. Model-call counts are equal across lowerings in every task.

**Correctness.**

| Lowering | Correct runs | Tasks with a wrong run |
|---|---|---|
| upstream (Sigil before our work) | 310 / 310 | 0 |
| seq (ours, parallel off) | 310 / 310 | 0 |
| carries (ours, effects off) | **229 / 310** | 8 |
| **effects (ours)** | **310 / 310** | **0** |

The 8 tasks where carries-only failed, with correct runs per lowering:

| Task | carries | effects | carries failures |
|---|---|---|---|
| S05 #0 | 12/20 | 20/20 | 6 lost updates, 2 crashes |
| S05 #1 | 13/20 | 20/20 | 4 lost updates, 3 crashes |
| M1 #0 | 10/20 | 20/20 | 6 lost updates, 4 crashes |
| M1 #1 | 17/20 | 20/20 | 2 lost updates, 1 crash |
| S07 #1 | 3/10 | 10/10 | lost separator (6), sections reordered (1) |
| S07 #2 | 4/10 | 10/10 | lost separator (6, one also reordered); path written two ways |
| S05s #0 (stress) | 0/20 | 20/20 | 18 lost updates, 2 crashes |
| S05s #1 (stress) | 0/20 | 20/20 | 14 lost updates, 6 crashes |

- **Without stress,** carries-only is wrong in **41 of 100** runs of the conflicting tasks. With stress it is wrong in 40 of 40.
- The crashes are `JSONDecodeError`: one step reads the audit log while another is halfway through rewriting it.

**Speed** (median, effects vs upstream; every run of these tasks is correct):

| Task | upstream s | effects s | Speedup | Ideal |
|---|---|---|---|---|
| S01 #0 (3 review passes) | 17.34 | 6.21 | **2.79×** | 2.80× |
| S01 #1 | 17.24 | 8.51 | **2.03×** | 2.03× |
| S02 #0 (3 extractions) | 8.39 | 4.38 | **1.91×** | 1.92× |
| S02 #1 | 8.05 | 4.38 | **1.84×** | 1.85× |
| S07 #0 | 4.00 | 2.52 | 1.59× | 1.60× |
| S07 #1 | 4.40 | 2.45 | 1.79× | 1.81× |
| S07 #2 | 4.29 | 2.46 | 1.74× | 1.75× |
| R_grep | 4.93 | 3.85 | 1.28× | 1.29× |
| H00r #0 (raise2 hipaa) | 17.09 | 15.73 | 1.09× | 1.09× |
| H00r #1 | 30.33 | 28.95 | 1.05× | 1.05× |
| H00 #0 (Claude Code hipaa) | 53.84 | 50.98 | 1.06× | 1.06× |
| H00 #1 | 60.37 | 57.76 | 1.05× | 1.05× |

- **Each task reaches its ideal to within 0.02×.**
- **Geometric mean:** 1.44× over the tasks with a model call inside a stage, and 1.16× over all 33 tasks.
- **Carries-only gains nothing over effects** on the model-stage tasks: its geometric mean there is 1.436× against effects' 1.436×. Its higher all-task mean (1.19× against 1.16×) comes entirely from the wrong runs on S05s.
- **Tasks whose stages hold only millisecond code steps** run at 0.95–1.06×: S03, S04, S05, M1, S06, S08, S09, S10, S11 and R_wp. That is noise around 1.00×; the stage machinery adds no measurable cost.
- **The runtime alias guard decided at run time in 20 runs:** S09 (10) and H00r (10). Every decision was "parallel", which was correct, since the paths differed.

**Live** (`results/live.md`; Sonnet on every call, 2 runs per lowering; all 16 runs had the recorded call counts):
- **S01:** 2.62× and 2.21×.
- **H00:** 0.92× and 1.01×. Its 3 s saving is below the 5–8 s run-to-run variance of the long drafting call.

**No regression:**
- core tests: 4,382 passed, plus 1 known crash, the same as the baseline;
- AI tests: 3,684 passed;
- `lowering_fix_tests` alone: 221 passed;
- `compiler.test`: 161 passed, including the new shuffle test;
- spawn probe: 20 of 20 runs correct.

## 7. Limitations and findings

**Outside our code** (Vinay: "You don't need to fix something that is not ours"; recorded, not fixed):
- **The contact_to_csv call loop is a byLLM bug in jac 0.37.25.** When a slot has no tools, `tool_protocol.jac` `_extract_json_call` treats any JSON answer with a `name` field as a tool call (`if not tool_names or name in tool_names`). So `ExtractContactOut {name, email, company}` is re-asked until the call cap. Reproduced directly with `recover_tool_calls`. R_contact was therefore not replayed.
- **One replay run hit a jac graph-store `PgWireError 40001`,** because a manual `jac run` shared the project while the replay ran. The group was re-run.

**Our evaluation harness** (found and fixed during the run):
- **Object answers did not replay across folders.** Recorded *object* answers pickled the recording folder's module path, so S11's replays outside `upstream` died with `ModuleNotFoundError`. Fixed with a name-resolving unpickler in `replay_runner.jac`, and re-run.
- **The stress variant had no recording.** It now uses S05's (empty) recording.
- **The tracer had two problems:** it counted the interpreter's `<unknown>` pseudo-file, and it gave up on JSON parse errors. Both fixed.

**Of the method:**
- **Stage packing is contiguous only** (S06).
- **`os.makedirs` counts as a write** to the directory (S03).
- **`constraints:` are not dependence edges.** The 17 authored constraints were respected because data or effects already ordered their steps.
- **The tracer uses one synthetic input per tool.**
- **The workload is small and agent-authored.** 4 pre-registered hazards were not realized (S06, S08, S09, S10). The races measured come from S05 and S07 plus the labelled variants M1 and S05s.
- **Replay reproduces recorded latency, not live variance.**
