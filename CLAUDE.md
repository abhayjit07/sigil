# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Sigil is a skill compiler written in **Jac** (jaclang): `SKILL.md` → AG-IR (a typed YAML graph contract) → a runnable `.jac` agent harness. Around the compiler is a persistent agent (CLI, chat, daemon, channels, and the Observatory web UI), and all of it lives on one object-spatial graph.

## Course project: effect inference (read first)

This fork is a CSE 583 project that extends Sigil with effect inference, so that AG-IR stages can be lowered to run in parallel safely.
- **The plan:** `project_docs/Project Proposal.pdf`.
- **The running record:** `project_docs/PROJECT_LOG.md`, which covers what each commit added, the test baseline on `main`, the latest review against the proposal, known bugs, and the agreed order of fixes. Read it before starting work.

**IMPORTANT: always update `project_docs/`, especially `PROJECT_LOG.md`, with everything you do.** That includes code changes, fixes, experiments, reviews, environment and setup changes, and test runs. Follow the log's existing pattern:
- **Add an entry** under `## Entries`, in chronological order, headed `### YYYY-MM-DD: <what was done> (<who>)`. For commits, add `` (`<short sha>`, <who>) ``. Use absolute dates.
- **In the entry, say:**
  - what changed and where, grouped by area and naming the files and functions;
  - how it was verified: the exact commands, the pass/fail counts, and any timings;
  - what is still broken or missing.
  
  Put findings in order of severity, each with its evidence, such as a failing test or a probe and its result. Keep facts separate from opinions.
- **Refer to the proposal's 5 steps** when the work moves one of them, and update the status table in the latest review when a status changes.
- **Update `## Files touched so far`** when the work touches new files.
- **Never rewrite earlier entries to hide what happened.** If something they say is now out of date, add a new entry that corrects it.

## Toolchain

- **jac is pinned** in `jac.toml` (`jac-version = "==0.37.25"`). That pin is the single source of truth: `install.sh`, CI and the `./sigil` launcher all read it. The launcher refuses to run under any other jac version. Set `SIGIL_JAC_CHECK=0` to bypass that check, or `SIGIL_JAC=<path>` to pick a binary. Moving to a new jac means bumping the pin in the same commit as the migration.
- `jac install` provisions every dependency from `jac.toml`. Don't list packages anywhere else. byLLM is bundled in the native `jac` binary; import it as `jaclang.byllm.lib`.
- The comments in `jac.toml` are load-bearing. The top-level `[byllm]` table is what turns on the litellm backend: without it, every model call fails at runtime and `jac install` still exits 0. Config sections are only read at top level (`[byllm]`, `[scale]`, `[client]`, …), not under `[plugins.*]`.
- Under jac ≥0.37, any file in this web-app project serves by default. To execute a file instead, pass `--no-serve` to `jac run`.

## Commands

```bash
jac install                                            # provision deps from jac.toml

# Run the CLI from source (what ./sigil does locally)
jac run --no-serve src/main.jac -- <command> [args]    # e.g. -- soul, -- compile ./SKILL.md
./sigil <command>                                      # launcher: cds to repo, checks jac pin, sets SIGIL_PWD
SIGIL_NO_DAEMON=1 SIGIL_NO_SERVE=1 ./sigil ...         # stop a CLI command from auto-starting the scheduler / Observatory

# Tests (mirror CI; the three groups MUST run as separate processes)
jac test src/*.test.jac src/report_fix_tests.jac src/lowering_fix_tests.jac
jac test src/compiler/ai/*.test.jac
jac run --no-serve src/compiler/ai/scenarios/<name>.jac   # MockLLM convergence scenarios (spec_loop, lift_e2e, …)

# A single file / single test
jac test src/sigil_cron.test.jac
jac test src/sigil_cron.test.jac -t <test_name>        # or -f '<name expr>'; -x stops on first failure

# Effect-parallel lowering (course project): switches read at compile/run time
SIGIL_ILP=0 ...           # compile: no flow/wait stage lowering (sequential baseline)
SIGIL_EFFECTS=0 ...       # compile: carries-only dependences (ablation; can race)
SIGIL_ILP_SHUFFLE=1 ...   # run: launch each stage's steps in random order
python3 experiments/effects/bench.py --runs 5   # speedup + correctness table -> experiments/effects/results.md

# Web server (Observatory on :8199, loopback only)
./sigil serve            # foreground; `serve start|stop|status|logs` for background
```

Test conventions:
- `foo.test.jac` is an **annex** of `foo.jac` and shares its module scope, so it can use `foo`'s private names without importing them. New annex files are picked up automatically by the `src/*.test.jac` glob.
- `src/report_fix_tests.jac` and `src/lowering_fix_tests.jac` are standalone regression suites. Each test locks in a fault seen in a *running* compiled agent.
- Do not mix `src/compiler/ai/*.test.jac` with other `src` modules in one `jac test` invocation. A jac runtime bug resets by-llm slot globals, which crashes with a `NameError`. For the same reason, the MockLLM scenarios run under `jac run`, not `jac test`.
- Tests use MockLLM and need no API key.
- Mechanical annexes run directly (`jac test src/compiler/mechanical/compiler.test.jac`). Importing a module also runs the annexes of what it imports, so `compiler.test.jac` and `lowering_fix_tests.jac` counts include the `concurrency` and `effects` tests.

## Architecture

### The compiler (`src/compiler/`), split like a classic compiler
- **`mechanical/` (LOWER)** is deterministic and makes no judgment calls. `compiler.jac`'s `transpile_ir(ir_text, name)` turns AG-IR into Jac source, and every IR construct has exactly one lowering. If lowering ever needs a judgment call, the fault is in the front-end. `assets/osp_runtime.py.txt` is a runtime helper library injected verbatim into every generated module, which is why ejected agents are self-contained.
- **`ai/` (LIFT)** is where all model judgment lives. Its stages:
  - `spec_loop` turns SKILL.md into a frozen RuleSet. A grounding check drops any rule whose quote is not verbatim in the skill.
  - `workflow` builds the step spine.
  - `flows` adds IO, context and HIL flows.
  - `assemble` produces the AG-IR YAML.
  - `gates` runs checks G1–G6 plus COMPILE, an oracle that round-trips the IR through `transpile_ir` and `jac check`.
  - The repair ladder runs `autofix` (mechanical) first, then `repair` (scoped model repair), then faithful degradation.
  - `report` classifies the outcome as failed, degraded, fixed or clean.

  `lift.jac` is the public entry. `raise2` is the default front-end; `SIGIL_FRONTEND=legacy|staged` selects older ones. All compile paths (`compile`, `register-skill`, `relearn`) go through one `compile_skill` pathway. The full contract is in `src/compiler/README.md`.
- `src/contracts/` holds the AG-IR standard and its primitives, the contract the front-end authors against.

### The agent hub: `sigil.jac` vs `sigil_core.jac`
- `sigil_core.jac` is the **runtime**: Soul and graph node types, memory, model tiers, the MCP registry, the skill library, config, and `run_compiled`. **It must never import the compiler.** A test asserts this, and the rule is what lets `sigil eject-agent` ship a runtime with no compiler in it.
- `sigil.jac` is the **authoring** half: compile/solve and mutation. It re-exports `sigil_core`, so `import from .sigil { … }` resolves either half.
- Graph shape: `root → Soul` (all config; there are no config files) `→ Registry → TaskGraph` (a compiled skill, versioned via `MutatedFrom`) `→ Attempt` (one run). `Memory` nodes hang off the Soul. `awaken()` rebinds config from the graph on every run.

### Execution and graph concurrency (`sigil_runtime.jac`)
- A compiled skill is written to a module, and the CLI runs it in an **isolated subprocess** so its throwaway task graph never lands on Sigil's persistent graph. Only the procedure (source, AG-IR, stats) persists.
- Several processes share one graph store: CLI, daemon, Observatory, chat. Any read-modify-write of the graph goes through `graph_write(mutate)`, and the read must happen *inside* `mutate`. That function serializes writes with a lock and commits on the spot. `commit_now` / `checkpoint` turn a lost `WriteConflict` race into a message rather than a crash.
- The launcher `cd`s into the repo because jac resolves the graph store relative to the working directory, and it passes the user's real directory as `SIGIL_PWD`. Paths the user types must be resolved against `SIGIL_PWD`.

### HTTP API and Observatory
- `observatory.jac` **must stay at the repo root**, because jac derives the client entry from its basename. It imports the `api_*` walkers, which become `POST /walker/api_*` endpoints, and mounts `web/app.jac`. `web/` has one module per console page.
- Endpoints are a *view* of the CLI's graph. `sigil_api.jac`'s `report_for` answers in-process on the superroot, through the same dispatch table the CLI's `sigil api` uses (`sigil_api_dispatch.jac`). Arg counts are declared once there so the CLI and walkers cannot drift. `SIGIL_API_SUBPROCESS=1` falls back to one subprocess per request.
- The server is deliberately closed: loopback only, no CORS, cross-site and foreign-Host requests refused, jac's admin, docs and graph pages off, and `on_conflict = "fail"` so that side-effecting requests are never replayed. CI asserts all of this. Don't loosen it.

### Docs are runtime input
`docs/reference/*.md` is read by the agent at runtime (the `read_docs` tool, `sigil docs`). Editing those pages changes what the agent tells users about itself.

## Conventions

- Comments usually record the failure that was observed and why the code is shaped the way it is. Read them before changing nearby code, and keep that style when fixing bugs.
- Commit messages use the `fix:`, `feat(scope):`, `test:`, `chore:` prefixes. Don't hand-edit `version` in `jac.toml`: the release workflow syncs it from the tag.
