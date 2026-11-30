---
name: run-sigil
description: Run, start, drive, smoke-test or screenshot Sigil (the Jac skill compiler + agent). Use to run the sigil CLI, lower an AG-IR through the mechanical compiler and jac-check it, start/stop the Observatory web UI on :8199, call its /walker/api_* endpoints, screenshot its pages, or run the jac test suites.
---

# Run Sigil

Sigil is a Jac program with three surfaces: the **CLI** (`./sigil`), the
**compiler** (`transpile_ir`: AG-IR → `.jac`), and the **Observatory**, an
HTTP API plus React UI on `127.0.0.1:8199`. All three are driven by one script:
`.claude/skills/run-sigil/drive.sh`. It isolates `SIGIL_HOME`, stops the
daemon and server from auto-starting, lowers IRs directly, starts and stops the
server, wraps `curl`, and takes Playwright screenshots.

All paths are relative to the repo root. Run everything from there. Verified on
macOS (arm64) with jac 0.37.25.

## Prerequisites

- `jac` matching `jac.toml`'s `jac-version` (the launcher refuses others): `jac --version` → `jac 0.37.25`.
- `jac install` once (provisions PyYAML, rich, litellm, … into `.jac/venv`).
- For screenshots only: Node plus Playwright's Chromium, installed into the cache dir `shot.mjs` reads (`PW_DIR`, default `~/.cache/run-sigil`):

```bash
mkdir -p ~/.cache/run-sigil && cd ~/.cache/run-sigil && npm init -y >/dev/null && npm i playwright@1.49.1 && npx playwright install chromium
```

No API key is needed for anything below. Model-calling paths (`compile`,
`solve`, `chat`) need a model connected and are not covered here.

## Run (agent path): `drive.sh`

```bash
D=.claude/skills/run-sigil/drive.sh

# 1. Compiler, direct (fastest loop for src/compiler/mechanical/ PRs; no CLI boot, no graph)
$D lower examples/writing-plans/writing-plans.agir      # -> $TMPDIR/writing_plans.jac, "check: ok"
$D lower examples/csv-clean/csv-clean.agir              # has a SPAWN: exercises the sibling-walker lowering

# 2. CLI (SIGIL_HOME=$TMPDIR/sigil-drive-home, SIGIL_NO_DAEMON=1, SIGIL_NO_SERVE=1)
$D cli soul
$D cli gate examples/writing-plans/writing-plans.agir   # "gate: ok  (1970 lines lowered)"
$D cli library

# 3. Observatory: start, poke the API, screenshot, stop
$D up                                                   # 3-10 min the first time; prints "up: http://127.0.0.1:8199"
$D api api_soul
body=$(python3 -c 'import json;print(json.dumps({"source":open("examples/writing-plans/writing-plans.agir").read(),"kind":"agir"}))')
$D api api_register_skill "$body"                       # {"signature": "writing_plans", "version": 1, ...}
$D shot / /dashboard /skills /skills/writing_plans /settings/models
$D api api_forget '{"signature":"writing_plans"}'       # undo the registration
$D down
```

- `shot` writes `$TMPDIR/sigil-shots/<route>.png` (1440×900) and prints each
  page's visible text and any console errors. Read the text first and open the
  PNG when layout matters. `/skills/<sig>` renders the skill's AG-IR graph.
- Routes are hash routes (`/#/skills`). The library is `/skills`, not
  `/library`. **An unknown route silently renders the Dashboard.**
- `api <walker> [json]` POSTs to `/walker/<walker>` and prints `reports[0]`.
  Walker names are in `observatory.jac`, and their arguments are in
  `src/sigil_api_dispatch.jac`.
- Registering a skill through the API shows up in `$D cli library` right away:
  the CLI and the server share one graph.

## Run (human path)

`./sigil` on a TTY opens the chat REPL, which needs a model. `./sigil serve` runs
the Observatory in the foreground. Open http://localhost:8199 and stop it with
Ctrl-C. Neither is useful headless, so use `drive.sh`.

## Test

```bash
jac test src/sigil_cron.test.jac               # one annex: 15 passed, ~10s
jac test src/lowering_fix_tests.jac            # lowering regressions (183): also loads compiler.test.jac's tests
jac test src/compiler/mechanical/compiler.test.jac   # any mechanical annex runs on its own (compiler: 118)
```

To run a generated agent with no model, lower an IR whose nodes are all code-owned
and call its `run()` from a runner **outside the repo**, so takeover doesn't touch
the project:

```bash
mkdir -p "$TMPDIR/agentrun" && cd "$TMPDIR/agentrun" && cp "$TMPDIR/<name>.jac" agent.jac
printf '%s\n' 'import from jaclang.byllm.lib { Model }' 'import from agent { run }' 'with entry:__main__ {' '    print(run("task text", Model(model_name="gpt-4o-mini"), "x"));' '}' > runner.jac
AGIR_PROGRESS=$PWD/trace.jsonl jac run --no-serve runner.jac   # trace.jsonl: one {"node": …} per node entered
```

The full CI is three **separate** processes (see `.github/workflows/ci.yml`),
and takes 10+ minutes.

## Gotchas

- **Cold boot is slow.** The first `jac run` of `src/main.jac` after a source change takes about 1m50s ("Compiling server modules…"). After that it takes 15-60s ("Restoring prepared application"). Every CLI call pays this, while `lower` pays only for the compiler modules (~40s cold).
- **The graph cannot be relocated.** It lives in the repo's `.jac/` (gitignored) and is shared by the CLI, server and tests. `SIGIL_HOME` only moves `auth/`, `log/`, `run/`, `compile/` and secrets. Undo anything you register (`api_forget` / `cli forget <sig>`). Registering writes `src/crystallized/<sig>_v1.jac`, and forgetting deletes it.
- **"Sources changed during preparation; retry with the new revision."** jac fingerprints *every file in the tree*, including dot-*files* such as Finder's `.DS_Store`, and aborts if any changes during the multi-minute prep. The serve supervisor retries 5 times and then gives up. Concurrent `jac test`/`jac run` runs and editor or Finder writes all trigger it. Don't edit the tree while `up` is waiting, and rerun `up` if it dies.
- **jac cannot load a `.jac` file under `.claude/`.** It becomes module `_jac_app_<hash>..claude`, even with `--no-takeover`, and **`jac run` exits 0 on that load error**. That's why `lower` copies `lower.jac` to `./_driver_lower.jac` at the root, which `.gitignore`'s `_driver_*.jac` already covers.
- **`./sigil serve` is a supervisor** (`main.jac -- serve`) that forks `jac run --serve … observatory.jac`. Killing only the port holder makes the supervisor restart it if the child dies within 15 min. `down` SIGTERMs the supervisor and waits.
- **API envelope:** jac 0.37 returns `data.reports`. The launcher's gateway-mode `call()` (`SIGIL_URL=…`) still reads `data.result.reports`, so it prints the whole envelope.
- The server refuses foreign `Host` headers with a 403 (by design). Use `127.0.0.1:8199` or `localhost:8199`.
- `soul` shows `workspace=~/.sigil/workspace` even with `SIGIL_HOME` set. That is a config string on the graph, not a path the driver writes to.

- **A type error anywhere in the compiler stops every CLI command**, because `main.jac` type-checks the whole program at prep. Run `jac check src/compiler/mechanical/compiler.jac` (~10s) after editing it, before a 2-minute CLI boot tells you the same thing.
- **Generated code can't see the `::py::` block's imports.** `os`, `json` and so on imported there are `Unknown` to Jac-level code (E1032), so emitted Jac code that needs one does a local `import os;`.
- **Use `src.`-absolute imports in `src/compiler/`.** A `...relative` import works when the module is loaded via `main.jac`, but breaks `jac test <that file>` with "attempted relative import beyond top-level package".
- **The `lowering_fix_tests.jac` count includes `compiler.test.jac`.** Importing `compiler.jac` pulls in its annex tests, so a failure attributed to `lowering_fix_tests.jac::<name>` may live in `src/compiler/mechanical/compiler.test.jac`.
- **Private helpers can't be imported**, even by name. `_stage_call_info` is also *nested* inside `_emit_walker` (a column-0 `def` inside the brace body), so it isn't a module attribute at all. To probe internals, use `import src.compiler.mechanical.compiler as C;` in a gitignored `./_driver_*.jac` and call `C._load_ir`, `C._node_tool`, etc.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `✖ Error: error[E1001]: …` (or any `error[E…]`) on every `./sigil` command | a type error in a source file. Run `jac check <that file>`, fix it, rerun |
| `$D lower` → `E1032: Type is Unknown, cannot access attribute "makedirs"` | emitted Jac code uses a `::py::`-only import; add a local `import os;` in the emitter |
| `ImportError: attempted relative import beyond top-level package` from `jac test <file>` | switch that `import from ...x` to `import from src.x` |
| `No module named '_jac_app_….claude'` | you ran a `.jac` under `.claude/` directly. Use `$D lower`. |
| serve log loops `observatory exited while starting (rc 1); starting it again (n/5)` with "Sources changed during preparation" | stop writing to the tree (other `jac` runs, editors, Finder) and rerun `$D up` |
