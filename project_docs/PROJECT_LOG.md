# Project log: Parallelizing AG-IR with Effect Inference

CSE 583 (Advanced Compilers), Group 2: Abhayjit Singh Gulati, Adithyan Raja, Shankhanil Borthakur, Sri Satya Vinay Venneti.

This log records what has been built so far, in commit order, and the state of the tree as of each entry. The plan it is measured against is the [project proposal](Project%20Proposal.pdf).

## The plan, in brief

Sigil compiles a `SKILL.md` into an AG-IR and lowers that to a Jac program. That program runs its steps one after another in the order the author wrote them. The upstream concurrency pass (`extract_concurrency`) already finds steps that could run together, but it only reports them as advisory warnings, and it only looks at carries (the data passed between steps). Two steps that write the same file share no carry, so the pass would call them parallel.

The proposal has five steps:

1. **Infer effects statically.** Read Python ASTs, shell strings and built-in tools to record an `effects` field per tool. Unknown means "may touch anything" (top).
2. **Add effect edges.** Merge carry dependences with read/write conflicts on the same file or resource into one dependence graph.
3. **Schedule into stages.** Group steps with no edge between them.
4. **Lower to Jac.** Each stage becomes `flow` / `wait`, reusing the existing PARALLEL lowering. List inputs become a parallel map.
5. **Validate and measure.** Check static effects against the tracer, then measure wall-clock speedup and correctness against sequential runs (5+ runs, random stage orders), with an ablation of carries-only vs carries + effects.

## Baseline: upstream Sigil before our work

Upstream `main` is at `c62f8b4` (v0.7.16). The relevant pieces we build on:

- **`src/compiler/mechanical/concurrency.jac`**: `extract_concurrency(ir)` builds carry dependences, then splits each linear chain into stages of steps with no data dependence between them. It returns:
  - `stages`
  - `opportunities`: stages of two or more steps, reported as advisory G6_PAR notes
  - `issues`: PARALLEL branches that share a moving carry, reported as hard G6_PAR issues
  - `dlp`: list carries feeding a tool-backed code node, which are candidates for a parallel map

  Nothing it finds is lowered.
- **`src/compiler/ai/gates.jac`**: `gate_concurrency` wraps `extract_concurrency` as the G6_PAR gate. Opportunities never block a compile. Issues are hard.
- **`src/compiler/mechanical/compiler.jac`**: an explicit `PARALLEL` node already lowers to `flow (root spawn <Sib>(...))` / `wait`, with one sibling walker per sub-task. This is the mechanism the proposal says it will reuse.

## Entries

### 2026-11-27: Effects marking, effect edges, and ILP lowering (`10e275a`, Abhayjit)

Commit `10e275a` "feature: parallel effects marking", on `feature/parallel-marking`. `feature/effect-extension` points at the same commit. It changes 10 files (+509 / −16).

**1. An effect vocabulary and an `effects` field in the AG-IR**
- The grammar is `pure`, `fs:read(t)`, `fs:write(t)`, `net:read(t)`, `net:write(t)`, `env:read(t)`, `env:write(t)` and `proc:exec`. The target `t` is optional and defaults to `*`, meaning any target.
- `effects` is an optional field on nodes and on tools. It is documented in `src/contracts/agir-standard.md`.
- The front end carries it through:
  - `ToolDef.effects` in `ai/flows.jac`
  - read back from authored IR in `ai/author_direct.jac`
  - emitted into the IR's tools table in `ai/assemble.jac`
- The direct-author prompt (`author_direct.jac`) now tells the frontier model it may declare `effects` on custom tools and on ACT/OBSERVE nodes.

**2. Effects on built-in tools** (`mechanical/toolib.jac`)

| Built-in tools | Effect |
|---|---|
| `read_file`, `list_dir`, `glob_files`, `grep` | `fs:read(path)` |
| `write_file` | `fs:write(path)` |
| `run_command` | `proc:exec` |
| `http_get` | `net:read(url)` |
| `send_message` | `net:write(channel)` |

**3. Resolving each node's effects** (`concurrency.jac`, `_node_effects`)

The first rule that applies wins:
1. Effects declared on the node itself.
2. Effects declared on its tool. A tool is matched by the node's `tool:` name, then by the tool's `serves` list, then in the built-in table. Each effect's target, which is a tool parameter name, is bound to the node's corresponding `reads` carry, by position in the tool's signature.
3. Defaults by node type when nothing is declared:

| Node type | Default effect |
|---|---|
| Model node (SELECT, EXTRACT, MUTATE, GENERATE, DELEGATE) with `autonomy.tools` | `proc:exec` |
| Model node without tools | `pure` |
| COMPUTE | `pure` |
| OBSERVE | `fs:read(*)`, or `net:read(*)` if the tool's surface says NET |
| ACT | `fs:write(*)`, or `fs:read(*)` if its surface is OBSERVE |
| Anything else | `pure` |

Effects are **declared**, not inferred: no Python AST or shell-string analysis exists yet.

**4. Effect conflicts become dependence edges** (`extract_concurrency`)

Two effects conflict when all of the following hold:
- neither is `pure`, unless one of them is `proc:exec`, which conflicts with everything;
- they are of the same kind;
- at least one is a write;
- their targets may alias. Targets are compared as names: `*` aliases everything, and otherwise two targets alias only when the names are equal.

For every ordered pair of nodes in the same linear chain whose effects conflict, the pass adds a dependence edge. The existing stage packer then runs on the combined carry + effect graph.

**5. PARALLEL branches with conflicting effects are a hard G6_PAR issue** (`extract_concurrency`)
- Two PARALLEL branches whose effects conflict now raise a hard G6_PAR issue, unless the PARALLEL declares `isolation: private_write` or `worktree`. `worktree` is new to the contract in `agir-primitives.md`.
- Because hard G6_PAR issues can fail a compile, this can make previously passing compiles fail.
- The old caution text on stages with two or more ACT nodes was removed. Those stages are now handled by effects.

**6. Lowering ILP stages to `flow` / `wait`** (`compiler.jac`)

`_emit_walker` now calls `extract_concurrency`. A stage of two or more nodes is lowered only if every node in it is eligible under `_stage_call_info`:

| Rule | Eligible when |
|---|---|
| Node type | a model node, or a COMPUTE, OBSERVE or ACT node with a tool |
| Writes | at most one carry, and not a code-owned carry |
| Reads | carry reads are scalars only (`str`, `int`, `float`, `bool`), because jac requires that of `flow` |
| Exclusions | no `script` carry, no legacy CALL, no extractor writes |

For an eligible stage:
- The first node launches every member with `flow`, then `wait`s each future into its carry.
- It marks the other members done in a new `_stage_done` walker field.
- Each later member's body is wrapped in `if not self._stage_done.get(<id>)`, so it does not run a second time.

**7. Isolation for PARALLEL siblings** (`compiler.jac`)
- When isolation is `private_write` or `worktree`, each spawned sibling gets `workdir=".sigil_par_<i>"`.
- The sibling creates that directory and prefixes its task text with `[isolated workdir: …]`.
- It does not change directory, and the tool calls are not redirected.

**8. Tests**
- `concurrency.test.jac` gains five analysis tests:
  - same-target writes serialize;
  - disjoint writes pack;
  - shared reads pack;
  - `proc:exec` serializes;
  - PARALLEL write conflicts are flagged unless isolated.
- `compiler.test.jac` gains two lowering tests: one for the ILP stage `flow`/`wait`, and one for the PARALLEL `workdir`.

**Not in this commit**
- DLP (the parallel map) is still advisory only.
- Nothing infers effects from tool bodies or commands.
- `env:*` effects and idempotence are in the grammar but nothing produces them.
- There is no runtime tracer check, benchmark or ablation.

### 2026-11-29: Toolchain set up, and the state of the branch verified (Vinay)

**Environment**
- Installed jac **0.37.25**, the version pinned in `jac.toml`. The machine previously had 0.37.23.
- `jac install` provisioned the Python and npm dependencies. The litellm backend probe passes.
- jac 0.37.25 ships PostgreSQL 19, and the machine-wide graph store `~/.cache/jac/pg/main` had been created by PostgreSQL 18, which 19 cannot open. The old store was moved to `~/.cache/jac/pg/main.pg18-backup-20261129`, not deleted, and jac created a new one.
- On clean `main`, `sigil chat` now boots: v0.7.16, on the new store.

**State of `10e275a`**

1. **`compiler.jac` did not compile.** In `_stage_call_info` (line 2439), `ckeys = set(carries.keys())` collides with the `list` type that `_emit_walker` already gave `ckeys`. jac rejects this with `E1001 Cannot assign set[str] to list[Any]`. Because `compiler.jac` is imported almost everywhere, the whole tool was down on this branch, including `sigil chat`.
   - Cause: `_stage_call_info` is written in the middle of `_emit_walker`'s body (after the join-indegree loop), so it is a nested function. It should be a top-level function before `_emit_walker`.
   - Current state: an uncommitted edit in the working tree changes the line to `ckeys: set[str] = set(...)`, and the file compiles again.
2. **The two new lowering tests error** with `TypeError: 'NoneType' object is not iterable`. Their IR fixtures have no `types:` section, so `_emit_walker` → `_node_index` → `_arch` calls `list(None)`. Every other fixture in these suites declares `types:`. These tests have never passed: until fix 1, the file did not compile.
3. **The mechanical test files cannot be run directly.**
   - `jac test src/compiler/mechanical/*.test.jac` fails with `ImportError: attempted relative import beyond top-level package`. This happens on `main` too.
   - CI never names them. They run because `src/lowering_fix_tests.jac` imports `compiler.jac`, and that import loads its annexes.
   - To run them, use `jac test src/lowering_fix_tests.jac` (it also runs the `compiler.jac` annex tests), with `-f '<name>'` to filter.
4. With fix 1 applied, `jac test src/lowering_fix_tests.jac` reports 180 passed, 1 failed and 2 errors. The 2 errors are item 2.
5. **The ILP lowering miscompiles model steps that have post-processing. This is a regression: the same suite passes on `main`, 168/168.** The failing test is "an edit source is matched by name overlap, and a path is never one", in `lowering_fix_tests.jac:1721`.
   - In that IR, the three edit-producing model steps (`plan_dependency_edits`, `refactor_adapter_class`, `update_security_tests`) have no shared carry. They are packed into one stage.
   - The stage head emits `flow <slot>(…)` / `self.<carry> = str(wait …)` for each step. That stores the **raw model output** (the edit list) in the result carry.
   - This skips `_apply_edits(…)`, the code that normally turns the edit list into the edited file.
   - The followers' normal bodies are then disabled by `_stage_done`, so `edited_pom`, `refactored_config` and `updated_tests` end up holding edit instructions instead of edited files.
   - The underlying problem: `_stage_call_info` only rebuilds a node's *call expression*. Any per-node lowering beyond that (edit application, output casting or validation, guards) is lost for every node in a lowered stage.

**Baseline on `main` with jac 0.37.25 on this machine.** This is for comparing later runs.

| Suite | Result |
|---|---|
| `jac test src/*.test.jac src/report_fix_tests.jac src/lowering_fix_tests.jac` | 4010 passed, 15 failed, 1 crashed (worker exit). These failures exist on `main` and are not caused by our work. |
| `jac test src/compiler/ai/*.test.jac` | 3102 passed |
| `jac test src/lowering_fix_tests.jac` alone | 168 passed |

**Also observed in the code** (to be weighed in the proposal review)
- **Effect targets are carry names, not values.** Two different carries can hold the same path at runtime and still be treated as disjoint. The "disjoint" lowering test is an example: its `prep` tool returns `'out.txt'` for both `path_a` and `path_b`, so both writes go to the same file, yet the stage is lowered as parallel.
- **The defaults are not "unknown = top".** A COMPUTE node, or a custom tool with no declared `effects`, defaults to `pure` even when its body writes files or runs commands.

### 2026-11-29: Review of `10e275a` against the proposal (Vinay)

**Verdict.** The effect analysis catches the conflicts it is told about, and the parallel lowering gives a real 2× speedup where it applies. But the lowering produces wrong programs in two ways, the analysis lets undeclared writes through, and none of the measurement work has started. It isn't ready to merge.

**How this was checked.** Each probe is a small AG-IR, compiled with the branch compiler (with the local `ckeys` fix applied) and then run. The steps sleep 2 s. In the race probes, each step does a read-modify-write on a shared JSON file, so any race shows up as a lost update. Model steps ran against a `MockLLM` subclass that sleeps 2 s per call. Sequential baselines are the same IR with both steps marked `proc:exec`, which forces serialization.

| Probe | What it tests | Analysis result | Parallel lowering | Runtime result |
|---|---|---|---|---|
| `p2` | Two ACT steps, both declaring `fs:write(ledger)` | serialized ✅ | no | — |
| `p4` | Two ACT steps writing one file, nothing declared | serialized ✅ (default `fs:write(*)`) | no | — |
| `p3` | Two COMPUTE steps writing one file, nothing declared | **parallel ❌** (default `pure`) | no, because they write carries | — |
| `p5` | `fs:write(path)` through carries `path_a`/`path_b` that hold the same path | **parallel ❌** (aliasing by name) | no, because they write carries | — |
| `p6` | Two pure code steps that write no carry | parallel ✅ | yes | **2.10 s vs 4.07 s sequential** |
| `p7` | Two independent model steps | parallel ✅ | yes | **2.03–2.14 s (5 runs) vs 4.04–4.06 s**; values land in the right carries |
| `p8` | Like `p3`, but the steps write no carry | **parallel ❌** | yes | **lost update**: the ledger holds only `{"B": …}` |
| `p9` | Like `p5`, but the steps write no carry | **parallel ❌** | yes | both steps wrote **`artifact.out`**, which was left as corrupt JSON `{"B": …}}` |

In `p7` the model replies sometimes come back swapped between the two carries. This comes from the test setup, not the compiler: both concurrent calls take from one shared, prompt-blind mock queue.

**Progress against the proposal**

| Step | Status | Notes |
|---|---|---|
| 1. Infer effects statically | **Partial** | Effects are only declared, either by the authoring model or in a table for 8 built-in tools. Nothing reads Python code or shell commands. "Unknown = top" holds only for ACT and OBSERVE steps; undeclared COMPUTE steps and custom code tools default to `pure`. `env:*` effects and idempotence are in the grammar, but nothing produces them. |
| 2. Add effect edges | **Done, with a hole** | Conflicts become dependence edges within each linear chain. Targets are compared by carry name, not by runtime value. |
| 3. Schedule into stages | **Done** | Reuses the existing `_pack_stages`, which now sees the effect edges. |
| 4. Lower to Jac | **Partial, and incorrect** | `flow`/`wait` stages, only for model steps and for code steps that write no carry. The parallel map (DLP) isn't started. PARALLEL isolation is cosmetic. |
| 5. Validate and measure | **Not started** | No tracer check, benchmark, random-order runs or ablation. There's no switch to turn effects off, which the carries-only ablation needs. |

**Findings, most serious first**

1. **The stage lowering drops each step's extra code.** `_stage_call_info` rebuilds only the call expression. The head's normal code is replaced entirely, and `_stage_done` switches off the followers' code. Any per-step lowering beyond the call (`_apply_edits`, output casting and validation, guards) is lost.
   - Evidence: "an edit source is matched by name overlap" passes on `main` and fails on the branch.
2. **The stage lowering creates a file collision the analysis can't see.**
   - For a step with no write carry, the stage binds the tool's path argument with the default write target `"artifact"`. So every such step writes `artifact.out`. The sequential lowering uses a per-step name (`path_b.out`).
   - Evidence: `p9`.
3. **Undeclared code counts as `pure`, which is unsound.**
   - This is exactly the race the proposal promised to prevent.
   - Evidence: `p8`.
4. **Effect targets alias by carry name.** Two carries holding the same path are treated as disjoint.
   - The commit's own "disjoint writes" test is an example: its `prep` tool returns `'out.txt'` for both paths.
   - Evidence: `p5` and `p9`.
5. **The commit doesn't build as committed.**
   - `compiler.jac` doesn't compile without the local `ckeys` fix.
   - Both new lowering tests error, because their IRs have no `types:` section.
   - The "disjoint writes" lowering test can't pass even once that is fixed: code steps that write a carry are never eligible for the parallel lowering.
6. **PARALLEL `private_write`/`worktree` isolation is cosmetic.** The sibling creates `.sigil_par_<i>` and adds `[isolated workdir: …]` to its task text. It never changes directory, so the worker's tools still share the working directory.
7. **Risk, not verified yet.** An undeclared ACT step defaults to `fs:write(*)`. A PARALLEL with ACT steps in two or more branches and no isolation therefore now raises a hard G6_PAR issue. Existing skills that compiled before may now fail. Test this on real skills.

What does work: the 5 analysis unit tests pass, and both `p2` and `p4` serialize correctly. The lowering is a genuine speedup (`p6`, `p7`), but its reach is narrow: code steps that write a result carry, which is most code steps, are never parallelized.

**Suggested order of fixes**
1. **Correctness of the lowering.** Only parallelize a step whose normal generated code is a single call, or run each step's full normal code inside the stage. Bind output paths the same way the sequential lowering does.
2. **Unknown = top.** Undeclared code tools should conflict with everything. Then add inference from Python ASTs and shell strings, which is proposal step 1.
3. **Aliasing.** When conflicting targets are different carries, emit a runtime check that falls back to sequential if the actual values are equal.
4. **Measurement.** Add a switch for carries-only vs carries + effects, then build the harness: wall-clock time, 5+ runs, random stage orders, and checking that outputs and files match the sequential run. After that, add the parallel map.

### 2026-11-29: Agent instructions for the repo (Vinay)

- **`CLAUDE.md` (new):**
  - build, test and architecture notes for coding agents;
  - a "Course project" section pointing to `project_docs/`.
- **`AGENTS.md` (new):** points other coding agents to `CLAUDE.md` and to `project_docs/PROJECT_LOG.md`.
- **Both files** carry the same rule: every piece of work, including code, fixes, experiments, reviews, setup and test runs, gets a dated entry in this log in the existing pattern. That means what changed and where, how it was verified, and findings in order of severity with their evidence.
- Not yet committed. `jac.lock`, which `jac install` created, is also untracked.

### 2026-11-29: First fixes after the review, and the run-sigil skill (`89d91d9`, Vinay)

This entry was written afterwards, from the commit's diff. The commit itself added no log entry. The previous commits `c93bc6e`, `041c37c` and `1862b10` committed the work already logged above: the `ckeys` fix, this log, `CLAUDE.md`, `AGENTS.md`, `jac.lock`, and the run-sigil driver scripts.

**What changed**
- **Imports (`compiler.jac`, `concurrency.jac`).** `import from ...sigil_agir_yaml` / `...sigil_ais` became `src.`-absolute. The mechanical annexes now run directly, which fixes item 3 of the 2026-11-29 state entry (`jac test src/compiler/mechanical/compiler.test.jac`: 118 passed).
- **`_transpile`.** An IR without `types:` gets `{}`, which fixes the `'NoneType' object is not iterable` errors in both new lowering tests (review finding 5).
- **`_stage_call_info`:**
  - The `code_owned` rejection now applies only to model steps. Before, it rejected every COMPUTE or ACT step, so no code step that writes a carry could join a stage (finding 5, third bullet).
  - EDIT-mode model steps are excluded from stages, so `_apply_edits` is no longer dropped. The regression test "an edit source is matched by name overlap" passes again. This fixes finding 1 for that one case only.
- **SPAWN sibling.** A local `import os;` before `os.makedirs(self.workdir…)`. Without it, `jac check` failed with E1032 on every IR with a SPAWN. A test asserts the import order.
- **`_normalize_builtins`** copies a builtin's `effects` onto a declared stub tool. **`concurrency._builtin_backed`** reads those effects for a stub named after a builtin, so a stub `write_file` is no longer the ACT fallback `fs:write(*)`.
- **`.claude/skills/run-sigil/`.** `SKILL.md` documents `drive.sh` (`cli`, `lower`, `up`, `api`, `shot`, `down`); `drive.sh` gained file handling.

**Still open after this commit** (found by reading it on 2026-11-29; addressed in the next entry):
- Findings 1 and 2 in general. `_stage_call_info` still rebuilds only a call, so every other per-step lowering is still dropped (fence strip, list cleanup, empty-answer retry, tracing, multi-write), and code steps' paths are still bound to `artifact.out`.
- Findings 3, 4 and 6.
- `_stage_call_info` is still nested inside `_emit_walker`.

### 2026-11-29: Evaluation plan (Vinay)

- **New [EVALUATION_PLAN.md](EVALUATION_PLAN.md)** sets out how we will measure the effect-parallel lowering. It is based on the proposal's metrics (wall-clock time, correctness over 5+ runs under random stage orders, and the carries-only ablation) and on the SIGIL paper's evaluation (adherence on 11 compliance skills, runtime tokens, SkillsBench pass rate). Our claim: lower latency, without regressing on what the paper measures.
- **Phases:**
  1. a static census of how much parallelism compiled skills expose;
  2. a tracer check (`sys.addaudithook`) of inferred effects, for soundness and precision (proposal step 5);
  3. record-and-replay runs, for deterministic correctness and timing, including achieved against ideal speedup;
  4. live runs for tokens, SkillsBench pass rate and Skill Adherence;
  5. ablations.
- **Models:** compile with `claude-cc/opus` on the Claude Code subscription. Time runs with API models through OpenRouter (a small model and a strong one). Avoid `claude-cc` and local Ollama for timing.
- **Main risk recorded:** reordering steps that the skill prescribes in sequence could lower adherence. `writing-plans` now runs `verify` alongside `save`.
- **Why it was written:** a review of what `experiments/effects/bench.py` shows. It is synthetic: each step sleeps 1 s, so its 2× and 3× speedups are guaranteed by construction. It validates the mechanism and the ablation, but measures no real-world improvement.
- **Status:** planned; nothing implemented.

## Files touched so far

| Area | Files |
|---|---|
| Analysis | `src/compiler/mechanical/concurrency.jac`, `concurrency.test.jac` |
| Built-in effects | `src/compiler/mechanical/toolib.jac` |
| Lowering | `src/compiler/mechanical/compiler.jac`, `compiler.test.jac` |
| Front end | `src/compiler/ai/flows.jac`, `author_direct.jac`, `assemble.jac` |
| Contract | `src/contracts/agir-standard.md`, `agir-primitives.md` |
| Agent instructions | `CLAUDE.md`, `AGENTS.md` |
| Evaluation | `project_docs/EVALUATION_PLAN.md`, `experiments/effects/` |
