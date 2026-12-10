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

### 2026-11-29: Sound effect-parallel lowering, effect inference, and the benchmark (`6a38a6a`, Vinay)

This works through the review's suggested order of fixes (1 to 4, except the parallel map), plus two holes found while doing it. Agreed scope: the core fixes only. The parallel map (DLP), the audit-hook tracer and real PARALLEL isolation are deferred (see the end of this entry). The code is in `6a38a6a`; the source tree matches it exactly. `experiments/effects/results.md`/`.json` in that commit are from the 21:55 run, which predates the late-binding fix (p10 0/5). The corrected 22:22 results below are in the working tree, not yet committed.

**What changed**

*Lowering: each stage step runs its full sequential code (`src/compiler/mechanical/compiler.jac`). Fixes findings 1 and 2.*
- **Removed:** the nested `_stage_call_info` and the call-expression stage head.
- **How a stage lowers now:**
  - Every stage member computes its normal body through the existing per-type code. In the node loop, a stage-safe body is stored and replaced by a marker.
  - A post-pass after the loop then emits one walker method `def _stg_<id>() { <the normal body> }` per member.
  - The head launches each method **by name**: `for _k in _ilp_order([0, 1, …]) { if _k == 0 { _ilp_futs.append(flow self._stg_a()); } elif … }`. It then waits for all of them and re-raises the first exception. (Why by name: see "Found during verification" below.)
  - Followers become `if not self._stage_done.get(id) { self._stg_<id>(); }`.
  - If any member is not stage-safe, the whole stage goes back inline and runs sequentially, exactly as before.
- **New helpers:**
  - `_stage_member_ok(n)`: the step types that may join a stage (model steps and COMPUTE, OBSERVE and ACT). Excludes a DELEGATE from a legacy CALL, and steps that read or write `script`.
  - `_stage_safe(body)`: rejects a body containing `visit`, `disengage`, `return`, `spawn`, `flow`, `wait`, `here` or `report`. Comments and string literals are ignored.
- **Argument recording.** `_bind_args` is split into `_bind_arg_list` plus a joining wrapper. `_bind_args_rec` records `{param: argument expression}` per node at all 6 tool-dispatch sites in `_emit_walker`.
- **`_ilp_target_expr`** turns one side of an alias guard into the runtime expression. If it cannot, the stage stays sequential.
- **`SIGIL_ILP=0`** (compile time) disables stage lowering. This is the sequential baseline.
- **The empty-answer retry** is emitted as `{ _nothink_push(); try { … } finally { _nothink_pop(); } }`.

*Analysis (`src/compiler/mechanical/concurrency.jac`)*
- **Carry WAR and WAW edges (new hole, finding 8).**
  - In the pairwise chain loop, v depends on u whenever it reads what u writes, writes what u reads, or writes what u writes. Before, only RAW existed, through a last-writer `_producers` map.
  - `_mutated_carries` adds the carries a step may change in place: an inferred `carry:write(c)`, and, for top (unknown) code, every non-scalar carry it reads.
- **Unknown is top (finding 3).** `_node_effects` checks, in order:
  1. declared effects, on the node or on its tool, bound through the tool signature;
  2. otherwise effects inferred from the tool's code, or from a node-level inline body (`effects.jac`);
  3. otherwise `proc:exec` with `src: default`, i.e. top.

  A COMPUTE with no code stays `pure`. Tool-less ACT and OBSERVE keep `fs:write(*)` and `fs:read(*)`. Each effect now carries `src` (declared, inferred or default), `param` (the signature parameter, or `?` when the single-read heuristic guessed the carry) and `why` (the reason code was unknown, shown in G6_PAR notes).
- **Runtime alias guards (finding 4).**
  - `_guard_pair`: a pair of effects of the same kind, with at least one write, whose concrete targets have different names. Such a pair adds no edge; it is recorded in the new `stage_guards` output, keyed by stage head.
  - The lowering turns each recorded pair into `if _ilp_distinct([[kind, <u's argument>, <v's argument>], …]) { parallel } else { sequential }`.
- **`_node_tool_meta`** resolves tools in the lowering's order: a list `tool:` uses its first entry, then `serves`, then a tool named after the node.
- **Chains stop at a real edge guard** (`_chain_segments`): a control dependence.
- **PARALLEL check (risk 7).**
  - It is hard (`issues`) only when `_proven` holds: both effects declared or inferred, same kind, same concrete target.
  - Conflicts that come from defaults, `*` or `proc` become advisory `G6_PAR (unproven)` notes in `opportunities`.
- **`SIGIL_EFFECTS=0`** gives the carries-only ablation: no effect edges, no guards and no PARALLEL effect check.

*Static effect inference, proposal step 1 (new `src/compiler/mechanical/effects.jac`)*
- `infer_tool_effects(tool_meta)` returns a list of effects, or `None` for unknown.
- `infer_effects_explained` also returns the reason.
- **Rules:**
  - a shell `command:` or a body that is not Python gives `proc:exec`;
  - Python ASTs (parsed as in `envbind._body_imports`) cover `open`, `io.open` and `codecs.open` by mode; `pathlib.Path` methods, including derived paths (`with_suffix`, `/`, `.parent`); the `os`, `shutil`, `glob` file calls; `subprocess`, `os.system` and `_sigil_run_py`; `requests`, `httpx`, `urllib` and `socket`; `os.environ` and `os.getenv`; and a mutation of a parameter (`append`, `x[k] = …`, …), which gives `carry:write(<param>)`.
- **Targets:** a string literal, a parameter, or a local assigned once from either. Anything else is `*`.
- **Gives up (top)** on `exec`, `eval`, `__import__`, `setattr`, `global`, a `getattr` on a module, an import outside the pure or modelled list, an unknown free function, a call through a local that is not a def or lambda, a computed callee, or an unknown method on a parameter.

*Runtime (`assets/osp_runtime.py.txt`)*
- **New helpers:**
  - `_ilp_distinct` / `_ilp_same`: fs targets compared by `realpath`, including one path inside the other; carry targets by identity; other kinds by string; empty counts as aliased.
  - `_ilp_order`: `SIGIL_ILP_SHUFFLE=1` gives a random launch order.
  - `_ilp_note`: writes the guard's decision to `AGIR_PROGRESS`.
- **`_nothink_push/_pop` are now a thread-local depth** that the think hook reads. Before, they overwrote `os.environ["SIGIL_THINK"]` process-wide, so one stage member's retry disabled thinking for its siblings, and interleaved push/pop could leave it stuck at `false`.

*Docs*
- `src/contracts/agir-standard.md`: the `carry:write(t)` kind, and the rule: declared, then inferred, then top; declared effects are trusted.
- `CLAUDE.md`: the three switches, the benchmark command, and how annex test counts add up.

*Benchmark, proposal step 5 (new `experiments/effects/`)*
- `bench.py` generates 11 probe IRs (templates saved in `irs/`) and lowers each in 3 modes:
  - `seq`: `SIGIL_ILP=0`;
  - `carries`: `SIGIL_EFFECTS=0`;
  - `effects`.
- Lowering goes through the run-sigil driver, `drive.sh lower`, which also `jac check`s each module.
- Each module runs 5 times, outside the repo, in `$TMPDIR/sigil-effbench`. The parallel modes run with `SIGIL_ILP_SHUFFLE=1`.
- Code steps do a read-modify-write of a JSON ledger, with a 1 s gap. Model steps use a mock model that sleeps 1 s and answers with a hash of its prompt, so answers don't depend on thread order.
- A run counts as correct when its report and every file it wrote are byte-equal to the first `seq` run.
- Output: `results.md` and `results.json`.

*Tests*
- `effects.test.jac` (new): 14 tests.
- `concurrency.test.jac`: +11 tests, for WAR, WAW, inference, top versus pure, mutable carries, guards, the ablation, PARALLEL advisory notes, tool resolution, node-level binding and guarded links.
- `compiler.test.jac`: the ILP test is rewritten (method form, sequential destination, guard expression, `jac check` of the output). +3 tests: a model stage keeps fence strip, retry, trace and list cleanup; `SIGIL_ILP=0`; WAR.
- `lowering_fix_tests.jac`: an edit-mode stage keeps `_apply_edits`. The no-think test is updated to the thread-local contract.

**How it was verified**
All runs used jac 0.37.25 on the uncommitted tree, after the final fixes. Baselines were taken before any edit.

| Check | Command | Before | After |
|---|---|---|---|
| Inference tests | `jac test src/compiler/mechanical/effects.test.jac` | (new) | 14 passed |
| Concurrency annex | `jac test src/compiler/mechanical/concurrency.test.jac` | 30 passed | 55 passed (includes the effects annex) |
| Compiler annex | `jac test src/compiler/mechanical/compiler.test.jac` | 118 passed | 146 passed |
| Lowering regressions | `jac test src/lowering_fix_tests.jac` | 176 passed | 206 passed |
| Other mechanical annexes | toolib, envbind, cookbook | 10, 19, — | 10, 19, 300 passed |
| Core CI group | `jac test src/*.test.jac src/report_fix_tests.jac src/lowering_fix_tests.jac` | 4081 passed, 1 crashed | 4277 passed, 0 failed, 1 crashed |
| AI CI group | `jac test src/compiler/ai/*.test.jac` | — | 3519 passed |
| MockLLM scenarios | `jac run --no-serve src/compiler/ai/scenarios/<name>.jac` | — | 7/7 OK (see note) |
| CLI boot | `printf '/exit\n' \| jac run --no-serve src/main.jac -- chat` | — | boots, rc 0 |
| Lower + `jac check` | `.claude/skills/run-sigil/drive.sh lower <ir>` over examples, cookbook, review probes, bench IRs | — | 33/33 `check: ok` |
| Corpus analysis | `_driver_effscan.jac` over `examples/*/*.agir` and the cookbook | 0 hard G6_PAR issues | 0 hard G6_PAR issues. New stage: `writing-plans` [verify, save]. `verify` is now inferred pure (a regex check); before, it was `fs:read(*)` by default. |

- **The crash.** "1 crashed" is `lowering_fix_tests.jac` dying as one item inside the combined run ("worker exited", wait status 0). The same file passes on its own, and the crash appears both before and after these changes.
- **`runtime_budget` passes only on the first run in a checkout** (on `main` too). The scenario's generated module copies its own directory into the working directory, which leaves `spin_probe.jac` at the repo root (gitignored). On every later run, jac's type checker resolves `import spin_probe` to that file and fails with `E1053: Cannot assign MockLLM to parameter 'model' of type Model`. Checked on this branch and on a `main` worktree: with the leftover file present, both fail; with it moved aside, the scenario passes. The leftover was removed. This is an upstream issue and was there before our work.

**Benchmark** (`python3 experiments/effects/bench.py --runs 5 --delay 1.0`, full table in [experiments/effects/results.md](../experiments/effects/results.md)). Each step sleeps 1 s, so the speedups are fixed by construction. This validates the mechanism and the ablation, not real-world gains.

| Probe | What it tests | carries-only | effects |
|---|---|---|---|
| p2, p3, p4, p8 | two steps rewriting one ledger (declared, or found by inference) | 1.96–1.97×, **0/5 correct** | 1.00×, 5/5 correct (serialized) |
| p5 | two carries holding the same path | 1.97×, **0/5 correct** | runtime guard → sequential, 5/5 correct |
| p10 | two carries holding different paths | 1.96×, 5/5 correct | runtime guard → parallel, 1.96×, 5/5 correct |
| p6, p7 | pure code; two model steps | 1.96–1.97×, 5/5 | 1.96–1.97×, 5/5 correct |
| p13 | three model steps | 2.92×, 5/5 | 2.90×, 5/5 correct |
| p11 | write-after-read on a carry | serialized, 5/5 | serialized, 5/5 correct |
| p1 | declares `pure` but rewrites a ledger | 0/5 | **0/5** (declarations are trusted; see open item 1) |

Sequential runs take 2.04–2.06 s for two steps and 3.05–3.08 s for three. Parallel runs take 1.03–1.06 s.

**Found during verification: Jac `flow` binds its variables late (fixed).**
- **What happened.** The first version of the stage head launched `[flow _fn() for _fn in _ilp_order(_ilp_fns)]`. In the benchmark, `p10_distinct_paths` scored **0/5 correct in both parallel modes**: in every shuffled run, one of the two ledger files was never written.
- **Probe** ([experiments/effects/flow_late_binding.jac](../experiments/effects/flow_late_binding.jac)): five functions, each appending its own tag.
  - Launched with `for _g in fns { futs.append(flow _g()); }`, all 3 runs gave `['e','e','e','e','e']`: the last function ran five times.
  - The comprehension form happened to pass in the probe. It is a race between the pool thread and the loop variable.
- **Cause.** `flow` evaluates its expression's variables when the pool thread starts, not when `flow` executes.
- **Fix.** The head dispatches on an index list and launches `flow self._stg_<id>()`, a constant callee. p10 under `SIGIL_ILP_SHUFFLE=1` then wrote both ledgers in **10/10** runs, against 0/3 before.
- **Regression test.** `lowering_fix_tests.jac`: "an ILP stage launches each step by name, never through a loop variable".
- **Same pattern upstream (not changed).** The upstream SPAWN/PARALLEL lowering emits `[flow (root spawn Sib(task=_t, idx=_i, …)) for (_i, _t) in enumerate(_tasks)]`, the same late-binding shape. A worker may receive the wrong sub-task, or a duplicate one. Not verified at run time yet. Listed below.

**Code review.** I ran the `code-review` skill (medium) on the diff. It returned 9 findings, and I checked each against the code:
1. **Speculative execution past a guarded edge.** Not reproducible: a lone guarded forward edge lowers to `if g {visit v} else {visit v}`. I still hardened it: chains now stop at real guards, with a test.
2. **`_node_tool_meta` differed from `_node_tool`.** Real. Fixed, with a test.
3. **Derived or reassigned `Path` writes were inferred `pure`.** Real. Fixed, with tests.
4. **A call through a function-valued local, or `getattr` on a module, was inferred `pure`.** Real. Fixed, with tests.
5. **Node-level effects compared names as literals.** Real. They now bind through the tool signature, and a guessed carry is unresolvable. Test added.
6. **No-think leaked across threads.** Real. Fixed with a thread-local.
7. **PARALLEL isolation is cosmetic.** Known as finding 6. Deferred.
8. **A push without a pop when the retry raises.** It existed before; fixed with `try/finally`.
9. **No log entry for this work.** This entry.

**Still broken or missing, most serious first**
1. **Declared effects are trusted.** `p1_declared_lie` declares `pure` while rewriting a shared ledger, and races in effects mode: 0/5 correct. The proposal's tracer check is not built yet (it is planned in EVALUATION_PLAN_3H.md, Phase 1).
2. **Upstream SPAWN/PARALLEL may hand a worker the wrong sub-task.** It launches through a comprehension over `(_i, _t)`, which `flow` binds late (see above). This is unverified at run time and was there before this work.
3. **Possible ordering regression in adherence.** Steps the skill prescribes in sequence may now run in parallel; `writing-plans` runs `verify` alongside `save`. Not measured yet (EVALUATION_PLAN_3H.md, Phase 3).
4. **PARALLEL `private_write`/`worktree` isolation is still cosmetic** (finding 6), and it still silences the G6_PAR effect check.
5. **Inference refuses third-party libraries.** Any import outside the allowlist (openpyxl, pandas, PIL, …) is unknown, so it counts as top. That is sound, but such steps never parallelize.
6. **`discretionary` edges are not yet treated as control.** Chains stop only at edges with a real `guard`.
7. **The parallel map (DLP) is not started.** It is the second half of proposal step 4.
8. **Cosmetic.** In TTY mode, the trace lines of concurrent model steps interleave, and `_TUI["llm_t"]` timings are shared.
9. **Already present before this work.** The `lowering_fix_tests.jac` crash in the combined run, and the `runtime_budget` scenario, which passes only on the first run in a checkout (see the verification notes).

**Progress against the proposal (updated; replaces the table in the 2026-11-29 review for current status)**

| Step | Status | Notes |
|---|---|---|
| 1. Infer effects statically | **Done for Python and shell bodies** | AST inference for fs, net, env, proc and in-place carry writes; a shell command gives `proc:exec`. Unknown is top everywhere. Third-party libraries are top. Idempotence is not inferred. |
| 2. Add effect edges | **Done** | Carry RAW, WAR and WAW edges plus effect edges. Targets with different names get a runtime alias guard over the arguments actually passed. |
| 3. Schedule into stages | **Done** | `_pack_stages` over the merged edges. Chains stop at guarded links. |
| 4. Lower to Jac | **Done for ILP stages; parallel map not started** | Each step's full sequential body runs as a `_stg_` method on the flow pool, with alias guards and error propagation. PARALLEL isolation is still cosmetic. |
| 5. Validate and measure | **Partial** | Benchmark with 3 modes, 5 runs, random order and byte-equality checks. The carries-only ablation is in place. The tracer check against declared effects is not started. |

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

### 2026-11-29: 3-hour evaluation plan (Vinay)

- **New [EVALUATION_PLAN_3H.md](EVALUATION_PLAN_3H.md):** the scoped-down evaluation we will actually run. It fits in 3 hours and still covers every metric the proposal names: speed, correctness over 5 runs under random stage orders, the carries-only ablation, and the tracer check.
- **What was cut from the full plan:**
  - the workload is now the repo's 9 IRs plus 3 public skills from the paper, with 2 tasks each that we write;
  - timing comes from record-and-replay with latencies scaled by 0.25, not from live runs;
  - an ordering audit of each parallelized step pair against the SKILL.md replaces the GPT-5 adherence judge;
  - SkillsBench is dropped.
- **Models:** everything runs on the Claude Code subscription (`claude-cc`). Calls run one at a time; replay makes none.
- **[EVALUATION_PLAN.md](EVALUATION_PLAN.md)** now points to the 3-hour version, and the full version is kept for reference.
- **Status:** planned, not started. Waiting on the prerequisites listed in the plan (commit, `claude` login, approval of the 3 skills).

### 2026-11-30: 3-hour evaluation run, on Sonnet (Vinay, with Claude Code)

Runs [EVALUATION_PLAN_3H.md](EVALUATION_PLAN_3H.md) Phases 0–3 plus the ordering audit (proposal step 5, measurement). Nothing committed yet.

**Budget incident first (2026-11-29, 23:20–23:28).**
- Three compiles were started in parallel on `claude-cc/opus`: `hipaa-compliance`, `data-privacy-expert` and `soc2-system-description`. They exhausted the Claude Code subscription's session limit, the CLI returned 429 "session limit · resets 1:50am", and all three failed with no IR.
- The calls were not counted, because the adapter runs `claude -p --no-session-persistence` and nothing logs them. Roughly 10–25 Opus calls were made.
- **What changed as a result:**
  - The frontier tier is now `claude-cc/sonnet` (`SIGIL_CLAUDE_FRONTIER`) and the small tier stays `claude-cc/haiku`.
  - One paid step runs at a time.
  - Every call goes through a counting shim with a hard cap (below).
  - `data-privacy-expert` and `soc2` are dropped.

**Tooling added (`experiments/effects/`, all new, untracked):**
- **`census.jac`:** a data dump per IR, with no model calls. It records:
  - `extract_concurrency` (stages, issues, opportunities, dlp, stage_guards) and the chain segments;
  - every node's effects with `src` / `param` / `why`, and every tool's `infer_effects_explained`;
  - the stages the lowering emits and its alias guards;
  - the analysis and lowering time.
  
  Fix along the way: `default=str` in a `json.dumps` call does not parse, because `default` is a Jac keyword; it needs a backtick.
- **`census_report.py`:** aggregates the dump into `census.md` and writes the `tools.jsonl` the tracer reads.
- **`trace_effects.py`:** the Phase 1 tracer. Each tool body runs once, in a `python3 -I` subprocess inside a temp dir, under `sys.addaudithook`. Writes outside the sandbox, subprocesses and network access are recorded and denied.
- **`replay_runner.jac` + `replay_eval.py`:** record/replay through byLLM's `invoke(mt_run)` seam.
  - The key is the md5 of the prompt messages; the parsed value and the latency are pickled.
  - The model comes from `EVAL_MODEL`, default `claude-cc/sonnet`.
  - `report` now reads both the old `stages_ge2` and the new `conc.stages` census formats.
- **`call_summary.py`:** turns the shim's captured stream-json into one line per call (model, duration, tokens, error) in `eval_runs/calls.jsonl`.
- **Counting shim** (`eval_runs/inputs/claude-count.sh`, wired in through `SIGIL_CLAUDE_BIN`):
  - logs every `claude -p`, refuses calls past `CLAUDE_COUNT_CAP`, and from the second compile onwards saves each call's raw output;
  - raw outputs stay in the scratchpad (6 MB); only the summaries are in the repo.
- **All artifacts are in `experiments/effects/eval_runs/`:**
  - `hipaa/`: the Sonnet-compiled AG-IR, plus its census and trace;
  - `lowered/`: all 4 skills × seq/carries/effects `.jac`;
  - `recordings/`: `.pkl` answers, record/replay rows, and `smoke.json`;
  - `logs/`: compile logs with the account redacted, per-run call logs and refusals, and the tail of the error for the failed graph-store save;
  - `inputs/`: eval configs, task bundles and the shim.

**Model calls, exact (all `claude-sonnet-5-5`):**

| Step | Calls | Notes |
|---|---|---|
| `hipaa` compile, attempt 1 | 30 + 3 refused | Hit the cap of 30, no IR |
| Recording attempt 1 | 15 + 6 refused | See finding 3 |
| `writing-plans` record | 2 | |
| `hipaa` compile, attempt 2 | 46 | Cap 55. 213k output tokens, 1014 s of model time. IR written, then the save failed (finding 2). |
| `hipaa` record, 2 tasks | 6 | |
| Live smoke runs | 6 | |
| **Total** | **105** | Plus the earlier ~10–25 Opus calls |

**Results.** Tasks were written by us. Replays: 5 runs × 3 modes at latency scale 1.0, with stage launch order shuffled in the parallel modes. Correct means the same report and output files as the first seq replay.

| Skill | Parallel stage | seq s | effects s | Speedup | Ideal | Correct (seq/carries/effects) |
|---|---|---|---|---|---|---|
| grep_summary | extract_path ∥ extract_pattern (2 model) | 6.46 | 4.70 | **1.37×** | 1.38× | 5/5, 5/5, 5/5 |
| hipaa-compliance #0 | classify_request ∥ identify_scope (2 model) | 21.26 | 19.03 | **1.12×** | 1.12× | 5/5, 5/5, 5/5 |
| hipaa-compliance #1 | same | 27.56 | 25.04 | **1.10×** | 1.10× | 5/5, 5/5, 5/5 |
| writing-plans | verify ∥ save (2 code) | 15.57 | 15.57 | 1.00× | 1.00× | 5/5, 5/5, 5/5 |

- Geometric-mean speedup: **1.14×** over 4 tasks. Achieved speedup equals the ideal in every case.
- Speedups are small because each skill has at most one 2-wide stage, and the long `draft_response` / `write_tasks` / `summarize` calls stay on the critical path.
- **Live smoke run (effects mode):** grep_summary 9.3 s and hipaa #0 21.8 s. Both completed, with the same call counts as their recordings (3 and 3).
- **Phase 0, census of 10 IRs (61 nodes):**
  - 4 stages, all 2 wide, holding 8 / 61 steps (13.1%); all 4 are lowered as flow/wait, and 0 needed a runtime alias guard;
  - 0 hard and 0 advisory G6_PAR notes, and 0 nodes defaulted to unknown;
  - 7 DLP candidates, all in csv-clean, none lowered yet;
  - analysis takes ≤ 2.5 ms per IR, and lowering ≤ 26 ms (repo IRs) or 322 ms (hipaa).
- **Phase 1, tracer on 26 code tools:**
  - **0 / 26 unsound**, 0 inferred unknown;
  - 3 tools raised on the synthetic input, but their events up to the error were still checked;
  - imprecision: 6 tools get a `*` target where a param-derived path was available. Example: `read_input_csv` opens `input_csv_path = task_input_path`.
- **Ordering audit:** none of the 4 parallel pairs violates an order the SKILL.md states.
  - grep_summary and contact_to_csv: the paired steps read only `task` or independent carries.
  - hipaa: `classify_request` and `identify_scope` both read only `task`, and the skill's "identify scope" step has no data dependence on the classification.
  - writing-plans: SKILL.md has no "verify before save" rule, and `save` does not read `plan_ok`. The sequential program saves even when `plan_ok=False`, as the recorded run shows. So the adherence risk noted in the 2026-11-29 plan does not arise.

**Findings, by severity:**
1. **Precision: effect targets bind by position, not by the lowering's argument binding (finding 4 of the review, still open; now seen on a real compiled skill).**
   - In hipaa, `emit_review` and `emit_technical_assessment` both get `fs:write(answer_md)`, where `answer_md` is the *content* carry. The lowered code writes two different files: `_outname(task, "review_file.out")` and `_outname(task, "technical_file.out")` (`eval_runs/lowered/hipaa-compliance.effects.jac`, lines 2208 and 2214).
   - So effects mode serialized a pair that carries-only ran in parallel, correctly (5/5).
   - This is sound but conservative, and costs nothing here (fast code steps).
2. **Upstream: the compile's graph save lost its connection.**
   - Attempt 2 finished the IR, wrote `agent.agir`, then failed in `_persist` (`src/sigil.jac:111`, `reg +>:Crystallized:+> tg`) with `PgWireError 08006 "connection lost mid-transaction; retry"`. No `agent.jac` was ejected.
   - The 46-call compile has no resume, so a retry would have cost about 46 more calls. We lowered the saved IR ourselves instead.
   - Evidence: `eval_runs/logs/hipaa_attempt2_error_tail.txt`.
3. **Cost: one slot looped 12+ CLI calls.**
   - In contact_to_csv, the `extract_contact` slot (EXTRACT returning the `ExtractContactOut` object) made 12 CLI calls inside one byLLM `invoke` in 37 s, then hit the cap. writing-plans in the same batch got the refusals.
   - The outputs were not captured then, so the cause is unknown: byLLM retrying, or re-asking on a structured answer it could not parse. contact_to_csv was dropped.
   - Next: rerun with the shim's output capture, cap 5.
4. **Cost: a raise2 compile of a 9 KB skill takes 46 Sonnet calls and 213k output tokens.** One call's output was 245 KB. Our first estimate was 15–40 calls.
5. **Measurement limits.**
   - The tasks are ours (1–2 per skill), so n = 4 tasks.
   - Replay reproduces recorded latencies, not live variance.
   - The tracer uses one synthetic input per tool.
   - The "Guard" column of the report is empty because the progress trace has no `ilp` events.

**Still to do:**
- the contact_to_csv loop (finding 3);
- target binding through `_bind_arg_list` (finding 1);
- DLP lowering for the csv-clean candidates (tomorrow's plan);
- more tasks per skill;
- removing the `$S/main-wt` worktree;
- committing `experiments/effects/` when asked.

**Progress against the proposal (updated after this run; replaces the table in the 6a38a6a entry for current status)**

| Step | Status | Notes |
|---|---|---|
| 1. Infer effects statically | **Done for Python and shell bodies** | Unchanged. The tracer found 0 / 26 unsound. Targets fall back to `*` for 6 tools where a param-derived path exists. |
| 2. Add effect edges | **Done; target binding imprecise** | Unchanged. Targets bind by position, not through `_bind_args`, which causes a false conflict in hipaa (finding 1). |
| 3. Schedule into stages | **Done** | Unchanged. |
| 4. Lower to Jac | **Done for ILP stages; parallel map not started** | Unchanged. 7 DLP candidates (csv-clean) are waiting for the parallel map. PARALLEL isolation is still cosmetic. |
| 5. Validate and measure | **Mostly done** | Done: census; tracer against *inferred* effects; record/replay on real Sonnet answers (4 tasks, 3 modes, 5 shuffled runs, 60/60 correct, geometric mean 1.14×); live smoke runs; ordering audit. Missing: a tracer check of *declared* effects (`p1_declared_lie` still races); more tasks and skills; a carries-only run that shows a real lost update on a compiled skill (only the synthetic p8/p11 show it). |

### 2026-11-30: Final project report (Vinay, with Claude Code)

- **New `project_docs/report/`:** `main.tex`, `references.bib` and the built `main.pdf`, 5 pages including references.
  - It uses the ACM conference proceedings template (`\documentclass[sigconf,nonacm]{acmart}`), the same class as the Overleaf "ACM Conference Proceedings: new master template". The folder uploads to Overleaf as is.
  - Sections: introduction, background, methodology, implementation, a step-by-step worked example (`grep_summary`: AG-IR, effects, dependence graph, stages, generated stage code, timeline), evaluation (Q1–Q4), limitations and conclusion.
  - Figures are drawn in TikZ/pgfplots: the pipeline, the `grep_summary` dependence graph, the replay timeline, the synthetic-benchmark speedups with correctness labels, and achieved vs ideal speedup on real skills. Tables cover the example's nodes and effects, the tracer check, and the real-skill replay.
- **Sources:** the proposal, the Sigil paper (arXiv:2607.27309), this log, `experiments/effects/results.md` (synthetic benchmark, 2026-11-29 22:22 run), `census.md`, `trace.md` and `replay_results.md` (2026-11-30 run).
- **Build and verification:** `cd project_docs/report && tectonic main.tex` gives 5 pages with no errors and no overfull boxes. I checked the pages visually by rendering them with `pdftoppm`.
- **Corrections made while writing:**
  - Carries-only fails in 6 of 11 probes, not 5, because p1 also races.
  - The `hipaa` drafting call takes 16–21 s.
- **Claims are kept to measured data.** The report says the speedup comes from the parallel lowering and that effects only remove parallelism. It also says no compiled skill has yet shown a carries-only race.

### 2026-12-07: Status check against the proposal and the report (Vinay, with Claude Code)

- **Read-only review.** I read the proposal, `report/main.pdf` and this log, and checked them against `git log`. No code changed and no tests ran.
- **Corrections to earlier entries:**
  - The 2026-11-30 entries say the work was "not committed yet". It has been committed since: `71576ef` (corrected `results.md`, the evaluation plans, the log), `cbf0c48` (`experiments/effects/` evaluation scripts and `eval_runs/`) and `9aaa600` (the report). The tree on `feature/effect-extension` is clean.
  - The `$S/main-wt` worktree of `main` is still registered. `git worktree list` marks it `prunable`, so its directory is gone; `git worktree prune` would remove the entry.
- **The report agrees with this log.** Its Limitations section lists the same open items as the 2026-11-30 entries: trusted declarations (p1), positional target binding (hipaa), third-party imports as top, no parallel map, cosmetic isolation, the upstream SPAWN late binding, and a small evaluation.
- **Status table:** unchanged from the 2026-11-30 run.

### 2026-12-07: Worktree pruned, and the open items triaged (Vinay, with Claude Code)

**Progress**
- I ran `git worktree prune -v`, which printed "Removing worktrees/main-wt: gitdir file points to non-existent location". `git worktree list` now shows only the main checkout. This closes the "removing the `$S/main-wt` worktree" item from the 2026-11-30 entry.

**Analysis** (answers Vinay asked for; no code changed)
- **Proposal scope.**
  - PARALLEL `private_write`/`worktree` isolation is not part of the proposal. It came in with `10e275a`.
  - Its one real hazard: when a PARALLEL declares it, the G6_PAR effect check is skipped, even though nothing is isolated at run time.
- **Precision of target binding (2026-11-30, finding 1).** This is not a soundness bug. It only loses parallelism.
  - In `hipaa`, the pair `emit_review` / `emit_technical_assessment` gets `fs:write(answer_md)` twice, because `write_file`'s first parameter (`path`) is bound to the step's first read (`answer_md`).
  - The lowered code writes `review_file.out` and `technical_file.out` (`eval_runs/lowered/hipaa-compliance.effects.jac`, lines 2208 and 2214).
  - Both steps are millisecond file writes, so fixing this would not change the measured times. It belongs to proposal step 2.
- **DLP candidates.** All 7 are in `csv-clean`. They are code steps over a short list of header names, so a parallel map there would show almost no speedup.
- **Upstream SPAWN late binding.** It is at `compiler.jac:2920` and `:2922`: `[flow (root spawn Sib(task=_t, idx=_i…)) for (_i, _t) in enumerate(_tasks)]`. It is still unverified at run time.

**Decisions**
- Vinay deferred two items to later: the size of the evaluation (more tasks and skills), and the smaller items (the `contact_to_csv` call loop, third-party imports counted as top, `discretionary` edges, interleaved TUI trace lines).

**Open questions**
- [x] Fix the target binding (bind through `_bind_arg_list`), or leave it as a documented limitation? **Fixed** (Vinay, 2026-12-07): see the next entry.
- [x] For isolation: stop it from skipping the G6_PAR check, or leave it and document it? **Removed** (Vinay, 2026-12-07): the code `10e275a` added was deleted, since it isolated nothing and the proposal does not ask for it.
- [x] Fix and test the upstream SPAWN late binding, or leave it as an upstream note? **Probe it, change no upstream code** (Vinay, 2026-12-07). The probe confirmed the bug; see the next entry.

### 2026-12-07: Declared effects checked against the code, effect targets bound like the lowering, cosmetic isolation removed, SPAWN late binding confirmed (Vinay, with Claude Code)

Works through the plan agreed on 2026-12-07. Nothing committed yet.

**Decisions** (Vinay)
- Fix p1: declared effects must be checked against the code too.
- When the code cannot be analysed (e.g. it imports openpyxl) but declares effects: trust the declaration, with an advisory `unverified` note.
- Fix the positional target binding.
- Delete the PARALLEL isolation code that `10e275a` added.
- Probe the upstream SPAWN bug, but change no upstream code.
- **Do not re-run the evaluation with Claude Code now, and do not update the report yet.** Both happen at the end. So no census, replay or report rebuild was done; checks below are unit tests, `jac check` of lowered modules, and mock-model runs only.
- The parallel map (DLP), the evaluation size and the small items stay deferred.

**Implementation**

*1. Declared effects are checked, not trusted (`src/compiler/mechanical/concurrency.jac`). Closes open item 1 of the `6a38a6a` entry (p1).*
- `_node_effects` no longer returns declared effects straight away. For a code step (not a model step) it calls the new `_checked_declared`, which works as follows.
  - **Built-in tools** (or a bodiless stub named after one, which the lowering fills with the built-in's code) are checked against the built-in's audited table in `toolib.jac`, not re-inferred. Re-inferring them fails: `write_file` uses `globals`, `http_get` uses `urllib.request.Request`, and `read_file` would lose its `path` target to `*`. The new `_mark_builtin` tags such a tool and copies the built-in's `sig` when the stub has none, as `_normalize_builtins` does.
  - **Code that can be read:** the effects the inference finds that the declaration does not cover (new `_covers`: `proc` covers all, `*` covers any target, a write covers a read) are added, with `why: "declared≠code: declared [...]"`. A declared `pure` is dropped once a real effect is added.
  - **Code that cannot be read:** the declaration is kept, with `why: "unverified: <reason>"`.
  - New helper `_node_code_meta`, shared with the existing inference path.
- `extract_concurrency` adds advisory notes: `G6_PAR (declared≠code)` and `G6_PAR (unverified)`. They never fail a compile.

*2. Effect targets bind through the lowering's own arguments (`concurrency.jac`, `compiler.jac`). Closes finding 1 of the 2026-11-30 run (hipaa).*
- `extract_concurrency(ir, bindings=None)`, `_node_effects(n, ir, binding)` and `_bound_effects(…, binding)`: when the lowering recorded the argument it passes for an effect's parameter, the target is that expression. A bare `self.<carry>` becomes the carry name (new `_arg_target`).
  - Two different expressions → the existing runtime alias guard.
  - The same expression → a static conflict.
  - No bindings (the G6_PAR gate in `gates.jac`, `census.jac`) → unchanged.
- `compiler.jac`:
  - New `_lowering_bindings(ir)` runs a dry pass of `_emit_walker(copy.deepcopy(ir), True)`: stage lowering off, `_FALLBACKS` and `_INTERMEDIATES` saved and restored. It collects `bound_rec`, the `{param: argument}` record that `_bind_args_rec` already fills at every tool call.
  - New glob `_DRY_BOUND`, new `import copy`, and a new `_dry` parameter on `_emit_walker`.
  - `extract_concurrency(ir, _lowering_bindings(ir))` is the call the lowering now makes.

*3. Cosmetic PARALLEL isolation removed (`compiler.jac`, `concurrency.jac`, contracts, tests).*
- **`compiler.jac`:** the SPAWN lowering is back to upstream `c62f8b4` text exactly (`git diff c62f8b4` no longer shows it):
  - the `iso` read without the `n.get("isolation")` fallback;
  - the two-element `spawn_sibs`;
  - one `_futs = [flow (root spawn …)]` line, with its original comment;
  - a sibling walker without `workdir`, `os.makedirs` or the `[isolated workdir: …]` prefix.
- **`concurrency.jac`:** `iso` / `write_isolated` removed. The PARALLEL effect check (ours) now runs whatever `isolation:` says. The hard-issue text no longer suggests "isolate writes (private_write/worktree)".
- **Contracts:** `worktree` is removed from the isolation lists in `agir-primitives.md` and `agir-standard.md`. Upstream's `private_write` / `shared_read` / `orchestrator_owned` stay.
- **Tests:**
  - Deleted the `compiler.test.jac` test "PARALLEL with worktree/private_write isolation passes per-sibling workdir".
  - `concurrency.test.jac`'s PARALLEL test now asserts that a proven conflict is flagged **with** `isolation: private_write` too.

*4. Docs.* The `agir-standard.md` effects paragraph now says declared effects are checked (and how), not "trusted as written".

*5. Benchmark and probe (`experiments/effects/`).*
- **`bench.py`:** p1's expectation is now "serialized: the inferred write overrides the false `pure` declaration".
- **New `spawn_probe.py`:** lowers one PARALLEL over N literal sub-tasks and runs it against a mock model that sleeps and records which sub-task each worker call received. Output goes to `spawn_probe_results.json` (n=8) and `spawn_probe_results_n32.json` (n=32).
  - The first version counted workers from the run's report, which is truncated after about 20 workers. It now counts what the mock received.

**How it was verified** (jac 0.37.25, uncommitted tree)

| Check | Command | Result |
|---|---|---|
| Analysis annex | `jac test src/compiler/mechanical/concurrency.test.jac` | 60 passed (was 55; +5 new) |
| Lowering annex | `jac test src/compiler/mechanical/compiler.test.jac` | 151 passed |
| Inference | `jac test src/compiler/mechanical/effects.test.jac` | 14 passed |
| Lowering regressions | `jac test src/lowering_fix_tests.jac` | 211 passed |
| Core CI group | `jac test src/*.test.jac src/report_fix_tests.jac src/lowering_fix_tests.jac` | 4312 passed, 0 failed, 1 crashed (the known `lowering_fix_tests` worker exit; the file passes alone) |
| AI CI group | `jac test src/compiler/ai/*.test.jac` | 3574 passed |
| Lower + `jac check` | `drive.sh lower` over `examples/*/*.agir`, `docs/reference/agir-cookbook/*.agir`, the hipaa IR | 10/10 `check: ok` |

- **New tests in `concurrency.test.jac`:**
  - a declared-`pure` read-modify-write is serialized, with a `declared≠code` note (p1);
  - a declaration covering the code is kept as written;
  - unreadable code (openpyxl) with a declaration is trusted, with an `unverified` note;
  - a built-in stub that declares `pure` gets `fs:write(out_path)` back, and the built-in's own effects are not re-inferred;
  - bindings turn hipaa's double `fs:write(answer_md)` into a guarded stage; the same expression stays a conflict; no bindings is unchanged.
- **`compiler.test.jac`:**
  - The ILP test's old "conflict" case (both steps read `path_a`) is now expected to lower as a **guarded stage**. The code it generates writes `res_a.out` and `res_b.out`, so the old expectation was the false conflict. A real conflict (two bodies writing `ledger.json`) replaces it and stays sequential.
  - New test "the effect analysis sees the lowering's argument bindings; the dry pass leaks nothing": the hipaa shape lowers to `_ilp_distinct([["fs", _outname(self.task, "review_file.out"), _outname(self.task, "technical_file.out")]])`, which passes `jac check`.
  - The same IR **without** a declared `write_file` tool stays sequential: the lowering then writes both deliverables through `_write_artifact` to one file, `answer_md.out`, a real conflict.
  - Running `_lowering_bindings` leaves the `SIGIL_ILP=0` output byte-identical.
- **hipaa lowering** (`drive.sh lower …/hipaa-compliance.agir`): now 2 parallel stages instead of 1. The new one is `emit_review ∥ emit_technical_assessment`, behind a runtime guard comparing the two `_outname(…)` paths.
- **p1 and p10, mock model** (`bench.py --runs 5 --only p1_declared_lie,p10_distinct_paths`):

  | Probe | seq | carries-only | effects |
  |---|---|---|---|
  | p1 | 5/5, 2.06 s | 0/5, 1.05 s | **5/5, 2.05 s** (serialized; was 0/5) |
  | p10 | 5/5, 2.05 s | 5/5, 1.04 s | 5/5, 1.04 s (runtime guard → parallel) |

  `bench.py` rewrites `results.md`/`.json`. The committed 2026-11-29 files were restored afterwards: re-running the whole benchmark is part of the deferred re-evaluation.

**SPAWN late binding: confirmed** (`python3 experiments/effects/spawn_probe.py`)

| Sub-tasks | Mock delay | Runs | Every worker got its own sub-task |
|---|---|---|---|
| 8 | 0.3 s | 30 | **30/30** |
| 32 | 0.02 s | 30 | **0/30** |

- **What happens with 32 sub-tasks, identically in every run:** workers 0–13 receive sub-tasks 0–13, and workers 14–31 all receive `SUBTASK_31`. Sub-tasks 14–30 never run, and nothing reports an error.
- **Cause:** Jac's `flow` reads `_t` when the pool thread starts. Upstream's comprehension `[flow (root spawn Sib(task=_t, idx=_i)) for (_i, _t) in enumerate(_tasks)]` is correct only while every launch starts at once. Workers queued behind a full pool start after the comprehension has ended, and see its last value. The pool on this machine appears to run 14 at a time (inferred from the cut-off, not measured).
- **Scope:**
  - Upstream code, present since before our work (`c62f8b4`). Per the decision above, it is **not changed**.
  - It does not affect effect inference or our stage lowering: PARALLEL is a barrier and never joins an ILP stage, and our stages launch each step through a constant callee (`flow self._stg_<id>()`).
  - It affects any skill whose PARALLEL fans out over more sub-tasks than the pool holds.

**Still open**
- The re-evaluation is deferred until the end: full `bench.py`, census, hipaa replay, and the report (`main.tex`, PDF).
  - Expected changes: p1 serialized and 5/5; hipaa 2 stages, 1 of them guarded.
  - The report's Limitations should drop trusted declarations, positional binding and cosmetic isolation, and state the SPAWN bug as confirmed.
- **Precision left behind on purpose:** effects of unreadable third-party code are still declared-or-top. A declaration on such code is now trusted, with a note.
- **Upstream:** SPAWN late binding (above). Also, two `write_file` ACT steps with no declared tool write the same `<content>.out` file. That conflict is real, and our analysis keeps such steps sequential.

**Progress against the proposal (updated; replaces the table in the 2026-11-30 run entry for current status)**

| Step | Status | Notes |
|---|---|---|
| 1. Infer effects statically | **Done for Python and shell bodies; declarations checked** | Declared effects are unioned with what the code is seen to do. Built-ins are checked against their audited table. Only unreadable code keeps an unchecked declaration, flagged `unverified`. Idempotence is not inferred. |
| 2. Add effect edges | **Done** | Targets bind through the lowering's own argument expressions, so the analysis and the code agree. Different expressions get a runtime alias guard. |
| 3. Schedule into stages | **Done** | Unchanged. |
| 4. Lower to Jac | **Done for ILP stages; parallel map not started** | Cosmetic PARALLEL isolation removed; the SPAWN lowering is back to upstream's. |
| 5. Validate and measure | **Mostly done; re-run pending** | p1 now 5/5 in effects mode (mock). The full benchmark, census, replay and report update are deferred to the end. |

### 2026-12-07: How to run the final evaluation: the paper's setup, and Claude Code vs the API (Vinay, with Claude Code)

**Analysis** (from `project_docs/Sigil_arxiv_paper.pdf`, §4 and Appendix B; no code or runs)
- **What the paper measures.** It compares Sigil against a ReAct agent given the SKILL.md, on three questions:
  - adherence (RQ1): 11 compliance skills × 3 tasks × 3 runs, judged by GPT-5 against expert-reviewed requirement DAGs (directed acyclic graphs);
  - runtime tokens (RQ2): tokens per call and total;
  - SkillsBench pass rate (RQ3), through an OpenHands agent.
- **Models in the paper.**
  - Runtime: Claude Opus 5, GLM-5.2, GPT-4o, Llama-3.1-8B.
  - Compile: Opus 5, GLM-5.3, GPT-5.6-Sol.
  - The models are called directly (byLLM/litellm). The paper reports no wall-clock latency.
- **Our claim is narrower.** It is effect-parallel Sigil against sequential Sigil, so the baseline is our own `SIGIL_ILP=0` lowering, not SKILL.md.
  - Primary metrics: wall-clock speedup, and correctness under shuffled stage orders, both from the proposal.
  - Secondary: no regression on the paper's metrics. Tokens should be identical by construction, since the same calls are made in a different order. Adherence can change only through reordering, which the ordering audit covers.
- **Why the Claude Code adapter (`src/sigil_claude_cc.jac`) is a poor fit for timing.**
  - Every model call is a `claude -p` subprocess, so process start-up is added to each step's latency.
  - Each call carries a fixed agent preamble plus Claude Code's own system prompt. The recorded calls show about 2.5k cached prompt tokens per call. So prompts and token counts are not the paper's.
  - The subscription's session limits already stopped one run (the 429 on 2026-11-29). Concurrent calls may also be throttled, which would confound the very speedup being measured.
- **The API** gives raw prompts, per-call token usage and real concurrency, like the paper's setup.

**Open questions**
- [ ] Run the final evaluation through the Anthropic API (recommended), or through Claude Code? Which model for compiling, and which for running?

### 2026-12-07: Shell commands are read for their effects (proposal step 1) (Vinay, with Claude Code)

**Decisions**
- Vinay asked for the "read shell strings" part of proposal step 1. Until now a shell command was always `proc:exec` (top): it conflicted with every step and never ran in parallel.

**Implementation**
- **New `src/compiler/mechanical/shell_effects.jac`** (judgment-free, mechanical half). Three entry points:
  - `command_effects(cmd, params)`: a tool's `command:`, read the way `_run_cmd` runs it. `_cmd_line` mirrors `compiler.jac` `_cmd_prefix`: first line only, comment dropped, cut after a `.py` script or `-m <module>`. Each `{param}` placeholder becomes that parameter, and a parameter with no placeholder is appended at the end of the line, as at run time.
  - `script_effects(script, cwd_known)`: a shell string.
  - `argv_effects(words, cwd_known)`: an argv list with no shell.
- **What it reads:**
  - shlex tokenizing; the separators `|`, `||`, `&&`, `;`, `&`;
  - redirections `>`, `>>`, `<`, `<>`, `&>`, `>&`; `/dev/null` and fd duplications such as `2>&1` are not files;
  - leading `VAR=value` words; `cd`, after which every relative path becomes `*`.
- **A table of commands with the operands each reads or writes:**
  - read-only: `cat`, `head`, `wc`, `ls`, `diff`, …;
  - writes: `touch`, `mkdir`, `rm`, `mv`, `tee`, `chmod`;
  - `cp`/`ln` (last operand written);
  - `sort -o`, `uniq in out`;
  - `grep`/`rg` (pattern skipped, `-r` reads `.`);
  - `jq` (filter skipped);
  - `awk` (program skipped);
  - `sed` (`-i` writes);
  - `find` (start points read);
  - `curl`/`wget` (`net:read`, or `net:write` when it sends data; `-o`/`-O` write a file);
  - `pandoc`, `pdftotext`, `zip`, `unzip`;
  - commands with no file effect: `echo`, `sleep`, `tr`, ….
- **Targets:** a literal path, a parameter, or `*` when the path is built at run time (`$VAR`, a glob, `~`, a brace expansion, text around a placeholder, a relative path after `cd`).
- **Unknown, and so top** (sound by refusal):
  - any command not in the table: interpreters (`python3 x.py`, `bash`, `node`), `xargs`, `sudo`, `git`, …;
  - `$(…)`, backticks, process substitution, here-documents, subshells, brace groups;
  - `find -exec`/`-delete`, `cp -t`/`mv -t`, `sed -f`, a sed script beyond `s///`, `d`, `p`, `q`, `=`, `awk -f`, an awk program that writes or runs commands, `curl -K`.
- **Known imprecision, in the safe direction:** quoting is not tracked, so a quoted `>` or `*` reads as an operator or a glob. That can only add effects.
- **`effects.jac`:**
  - A `command:` now goes through `command_effects`; one it cannot read is unknown (None), with the reason as `why: "shell: …"`.
  - In Python bodies, `subprocess.run/call/check_call/check_output/Popen` and `os.system` go through the new `_Infer.shell_call`:
    - a literal argv (string literals and parameters) → `argv_effects`;
    - a literal string with `shell=True`, or to `os.system` → `script_effects`;
    - `cwd=` makes relative paths `*`;
    - anything computed (`'sort ' + path`, an argv held in a variable), a non-literal `shell=`, or `executable=` stays `proc:exec`, as before.
  - A non-Python body is unchanged (`proc:exec`).
- **Docs:** the `src/contracts/agir-standard.md` effects paragraph now describes the shell reading.
- **Benchmark (`experiments/effects/bench.py`):** new helper `shell_pair`, and probes `p15_shell_disjoint` and `p16_shell_same_file`.

**How it was verified**

| Check | Command | Result |
|---|---|---|
| Shell reader | `jac test src/compiler/mechanical/shell_effects.test.jac` (new) | 9 passed |
| Inference | `jac test src/compiler/mechanical/effects.test.jac` | 23 passed (includes the shell annex) |
| Analysis | `jac test src/compiler/mechanical/concurrency.test.jac` | 70 passed |
| Lowering annex | `jac test src/compiler/mechanical/compiler.test.jac` | 161 passed |
| Lowering regressions | `jac test src/lowering_fix_tests.jac` | 221 passed |
| Core CI group | `jac test src/*.test.jac src/report_fix_tests.jac src/lowering_fix_tests.jac` | 4382 passed, 0 failed, 1 crashed (the known worker exit) |
| AI CI group | `jac test src/compiler/ai/*.test.jac` | 3684 passed |
| Lower + `jac check` | `drive.sh lower` over the examples, the cookbook and hipaa | 10/10 ok; stages unchanged (none of these IRs has a shell command) |

- **Tests changed because the behaviour changed on purpose** (`effects.test.jac`):
  - "a shell command or shell body runs a process" is now "a shell command is read for its files…". `pandoc in.md -o out.pdf` gives `fs:read(in.md)` and `fs:write(out.pdf)`.
  - "subprocess and os.system run a process" now expects `subprocess.run(['ls'])` → `fs:read(.)`, and keeps `proc:exec` for computed or unreadable commands.
  - While writing those tests I found that `ls`/`du` with no operand read the working directory, which the first version missed. Fixed: they read `.`.
- **New analysis test:** two shell steps writing different files pack into one stage behind a runtime guard; writing one file keeps them sequential; `python3 job.py` stays top, with `why` starting with `shell:`.
- **Shell probes, mock run with no model** (`bench.py --runs 5 --only p15_shell_disjoint,p16_shell_same_file`):

  | Probe | seq | carries-only | effects |
  |---|---|---|---|
  | p15: `sleep; echo A > a.txt` ∥ `sleep; echo B > b.txt` | 5/5, 2.08 s | 5/5, 1.06 s | **5/5, 1.06 s**, guard → parallel |
  | p16: `sleep; echo A > same.txt` ∥ `echo B > same.txt` | 5/5, 1.07 s | **0/5** | **5/5**, serialized |

  Before this change, p15 in effects mode would have been serialized: both commands were `proc:exec`. The committed `results.md`/`.json` were restored afterwards; the full benchmark re-run is part of the deferred re-evaluation.

**Still open**
- The tracer (`trace_effects.py`) checks Python bodies only; the audit hook cannot see inside a child shell. The shell reader is checked by unit tests and the p15/p16 runs, not by a tracer.
- None of the evaluated real skills (grep_summary, hipaa, writing-plans, contact_to_csv) uses a shell command, so this does not change their numbers.
- Precision: unknown options of a modelled command are treated as flags, so a value-taking option's value may be read as an operand. That can only add effects.

**Progress against the proposal:** step 1 is now **done for Python bodies, shell commands and built-in tools**. Still missing in step 1: idempotence.

### 2026-12-07: Cost and time estimate for the final evaluation on Opus 5.5 via OpenRouter (Vinay, with Claude Code)

**Analysis** (estimate only; no calls made)
- **Price.** From https://openrouter.ai/anthropic/claude-opus-5.5 (fetched 2026-12-07): $4/M input and $20/M output for the Anthropic, Bedrock, Vertex, Azure and Claude-Platform-on-AWS providers. There are also $4.40/$22 rows (EU) and one Anthropic row at $8/$40 that the page does not explain. The page shows no cache prices, context length or throughput. The estimate assumes no prompt caching.
- **Basis:** measured on Sonnet on 2026-11-30 (`eval_runs/calls.jsonl`).
  - A raise2 compile of hipaa took 46 calls: 2.08M input and 213k output tokens, 1014 s of model time.
  - A runtime task took 2–3 calls of about 1.5k input and 0.5–1.2k output tokens, 6–7 s each.
- **Assumed scope:**
  - Compile 3 paper skills with Opus: hipaa again, plus 2 more.
  - 3 tasks for each of those, plus 2 tasks for each of the 3 repo IRs: 15 tasks.
  - Record each task once.
  - Live timing: 3 runs per task in seq and effects modes.
  - Replays and the mock benchmark make no calls.
- **Estimate:**
  - about 140 compile calls (≈ $37; range $25–75 with retries);
  - about 315 runtime calls (≈ $8; up to $30 if the new skills have more model steps);
  - **total ≈ 450 calls, $45–100**;
  - **wall time ≈ 3–4 h**, mostly unattended. Compiles take ≈ 1–1.5 h, or ≈ 30–40 min if the three run concurrently.

**Open questions**
- [ ] Which 2 more paper skills to compile (the 3H plan named data-privacy-expert and soc2-system-description)? Set an OpenRouter spending cap before starting.

## Files touched so far

| Area | Files |
|---|---|
| Analysis | `src/compiler/mechanical/concurrency.jac`, `concurrency.test.jac`, `effects.jac`, `effects.test.jac` |
| Built-in effects | `src/compiler/mechanical/toolib.jac` |
| Lowering | `src/compiler/mechanical/compiler.jac`, `compiler.test.jac`, `assets/osp_runtime.py.txt`, `src/lowering_fix_tests.jac` |
| Front end | `src/compiler/ai/flows.jac`, `author_direct.jac`, `assemble.jac` |
| Contract | `src/contracts/agir-standard.md`, `agir-primitives.md` |
| Repo docs | `CLAUDE.md` (effect switches, benchmark command, annex test counts) |
| Agent instructions | `CLAUDE.md`, `AGENTS.md` |
| Evaluation | `project_docs/EVALUATION_PLAN.md`, `EVALUATION_PLAN_3H.md`, `experiments/effects/` |
| Report (2026-11-30) | `project_docs/report/main.tex`, `references.bib`, `main.pdf` |
| Declared-effect check, binding, isolation removal (2026-12-07) | `src/compiler/mechanical/concurrency.jac`, `concurrency.test.jac`, `compiler.jac`, `compiler.test.jac`, `src/contracts/agir-standard.md`, `agir-primitives.md`, `experiments/effects/bench.py` |
| Shell effects (2026-12-07) | `src/compiler/mechanical/shell_effects.jac`, `shell_effects.test.jac`, `effects.jac`, `effects.test.jac`, `concurrency.test.jac`, `src/contracts/agir-standard.md`, `experiments/effects/bench.py` |
| SPAWN probe (2026-12-07) | `experiments/effects/spawn_probe.py`, `spawn_probe_results.json`, `spawn_probe_results_n32.json` |
| Evaluation run (2026-11-30) | `experiments/effects/census.jac`, `census_report.py`, `trace_effects.py`, `replay_runner.jac`, `replay_eval.py`, `call_summary.py`, `census.md`, `census_raw.jsonl`, `trace.md`, `trace.json`, `replay_results.md`, `replay_results.json`, `eval_runs/` |
