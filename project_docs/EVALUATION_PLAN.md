# Evaluation plan: effect-parallel AG-IR

This plan says how we will show whether our changes improve Sigil, and by how much. The changes are effect inference, effect and carry dependence edges, and the flow/wait stage lowering. The plan follows the success metrics in the [project proposal](Project%20Proposal.pdf) and the evaluation design of the [SIGIL paper](Sigil_arxiv_paper.pdf). Progress is recorded in [PROJECT_LOG.md](PROJECT_LOG.md).

Status: planned, not started. Written 2026-11-29. **The evaluation we will actually run is the scoped-down [3-hour version](EVALUATION_PLAN_3H.md). This document is the full version, kept for reference.**

## 1. The claim we are testing

**Compiled skills finish faster in wall-clock time when independent steps run in parallel. Correctness, skill adherence, token use and task success do not get worse.**

That claim combines three sources:
- **The proposal (slide 5) names three measures:**
  - *speed*: wall-clock time;
  - *correctness*: pass rate over 5+ runs against a sequential run, with the same files under random stage orders;
  - *ablation*: carries only, against carries plus effects.

  Step 5 of the proposal also asks us to *check the static effects against a tracer*.
- **The paper measures adherence, tokens and task success.** It does not measure latency:
  - RQ1: Skill Adherence on 11 compliance skills;
  - RQ2: runtime tokens;
  - RQ3: SkillsBench Task Macro Pass Rate.
- **Latency is the gap we fill** (proposal, slide 2). That means the paper's three metrics are the things we must not make worse.

## 2. What we already have, and what it does not show

`experiments/effects/bench.py` has 11 synthetic probes, 3 modes (`seq`, `carries`, `effects`), 5 runs each, random stage order, and byte-level checks of the output against `seq`.
- **Each step sleeps 1 s,** so the speedups (2×, 2.9×) are guaranteed by construction.
- **What it does show:** the mechanism works, unsafe parallelism is caught or prevented, and the ablation behaves as expected.
- **What it does not show:** any real-world speedup.

It stays in place as a regression and mechanism test. It already caught one real bug: Jac's `flow` binding its variables late.

## 3. Rules that apply to every phase

1. **Compile once and freeze.** Each skill is compiled to AG-IR a single time. Every mode runs that same IR; only the lowering switch changes:
   - `SIGIL_ILP=0` for sequential;
   - `SIGIL_EFFECTS=0` for carries only;
   - the default for carries plus effects.

   Recompiling for each mode would mix the compiler model's randomness into the comparison.
2. **Pair the comparisons.** Each task is run in every mode, and speedup is the ratio for that task, `t_seq / t_par`.
3. **Run in random order.** Parallel modes run with `SIGIL_ILP_SHUFFLE=1`.
4. **Report the spread.** Give medians with IQR, the geometric mean of per-task speedups with a bootstrap 95% CI, and the number of runs.
5. **Keep everything.** Commit the frozen AG-IR, the run traces (`AGIR_PROGRESS`), and the scripts and raw results under `experiments/effects/`.

## 4. Workloads

| Tier | What | Purpose |
|---|---|---|
| A | The existing synthetic probes (`experiments/effects/irs/`) | The mechanism, race detection and the ablation. Regression. |
| B | The paper's 11 public compliance skills (Table 4: soc2, data-privacy, iso27001, hipaa, dora, analytical-method-validation, clinical-decision-support, iso-standards-readiness, relsa, clinical-reports, treatment-plans), × 3 tasks | Adherence and latency on the skills where order matters most |
| C | A slice of SkillsBench: tasks whose compiled IR has at least one stage of two or more steps (chosen in Phase 0) | Task success and latency on end-to-end tasks. The repo has run SkillsBench before: see `docs/skillsbench-compiler-bugs.md` and its direct-run harness. |
| D | The repo's own IRs: `examples/*`, `docs/reference/agir-cookbook/*` | A smoke test. They are too small to support claims. |

## 5. Phases

### Phase 0: How much parallelism exists (no model calls at run time)

- **Compile** tiers B, C and D with the frontier model, then freeze the IRs.
- **Run a static census per IR,** extending `_driver_effscan.jac` into a committed script. Record:
  - the number of chain segments, stages of two or more steps, and the share of steps inside them;
  - the stage widths;
  - how each step's effects were obtained: declared, inferred, or unknown (top), and the `why` for each unknown;
  - the alias guards emitted;
  - hard and advisory G6_PAR issues, compared with `main`;
  - the time the analysis adds to compilation.
- **Output:** a table plus a histogram of stage widths.
- **Decision point.** If real skills rarely have stages of two or more, the headline result becomes how much parallelism compiled skills expose and why. The reasons might be that most step chains are true data dependences, or that third-party code is unknown. The speedup study shrinks accordingly.

### Phase 1: Check inferred effects against a tracer (proposal step 5)

- **Trace.** Run each code tool on its task inputs under a Python `sys.addaudithook` tracer that records:
  - `open` with its mode;
  - `os.remove` and `os.rename`;
  - `shutil.*`;
  - `subprocess.Popen`;
  - `socket.connect`;
  - `os.putenv`.

  Map each event to the effect grammar.
- **Metrics, per tool and overall:**
  - *Soundness*: every observed effect is covered by the inferred effects. **Any miss is a bug,** reported with the tool and the event.
  - *Precision*: of the tools inferred as `proc:exec` (top), the share that showed no effect when traced. That is the parallelism lost to conservatism.
  - *Coverage*: the share of tools left unknown, broken down by reason (unmodelled import, unknown call, …).
- **Also check declared effects.** For tools that declare effects, run the same comparison. It exposes untruthful declarations, like probe `p1_declared_lie`.

### Phase 2: Replay runs, for correctness and timing (deterministic)

Real models are not deterministic, so even two sequential runs differ byte for byte. To isolate the scheduling:
1. **Record.** Run each task once in `seq` mode with a real model. Record each model call: slot, a hash of the prompt, the response, and the latency.
2. **Replay.** Run every mode at least 5 times against a mock model. The mock looks up each prompt in the recording, returns the recorded response, and sleeps for the recorded latency.
3. **Check correctness** as the proposal defines it: report and carries equal, and every written file byte-equal to `seq`, under random stage orders. Expected:
   - `effects`: all runs pass;
   - `carries`: failures wherever an effect conflict exists. This is the ablation.
4. **Measure time:**
   - the measured speedup;
   - the **ideal speedup** from the sequential trace: the sum of step times divided by the critical path through the dependence graph;
   - **achieved / ideal.** This separates the parallelism that exists from the parallelism we actually realize.

Cost: one recorded run per task. Everything else is replay.

### Phase 3: Live runs

- **Runs:** each task × 3 modes × 3 runs, with real runtime models (§6).
- **Measure:**
  - wall-clock time;
  - the number of model calls. It must be identical across modes, since parallelism must not add or drop calls.
  - total tokens, input plus output. They should be within noise, as RQ2 measures them.
- **Check that nothing regressed:**
  - **Task success (tier C):** SkillsBench Task Macro Pass Rate, using the paper's formula (Appendix G).
  - **Skill Adherence (tier B):** the paper's protocol (Appendix D). Build reference DAGs, a GPT-5 judge, and SA averaged over runs, then tasks, then skills. Compare `seq` with `effects`.

### Phase 4: Ablations and sensitivity

- carries only vs carries plus effects: steps that run in parallel, races observed, speedup;
- declared effects only vs declared plus inferred: what inference contributes;
- runtime alias guards on vs off: how often a guard falls back to sequential, and what that costs;
- provider concurrency (1, 2, 4 calls in flight): how sensitive the speedup is to rate limits.

## 6. Models and access

Sigil supports these backends (`docs/reference/models.md`):
- `claude-cc/<alias>`: your Claude Code subscription, through `claude -p`, with no key;
- `chatgpt-plan`;
- OpenRouter;
- Ollama;
- direct API keys.

| Role | Recommendation | Why |
|---|---|---|
| Compiling skills (`frontier` tier) | `claude-cc/opus`, on the subscription (`sigil --claude compile …`) | Compiling is rare, expensive and judgment-heavy; this is the use the repo docs recommend for this route. The paper compiled with Claude Opus 5. |
| Running skills for timing (`small` tier) | An API model with stable latency, e.g. through **OpenRouter**: one small model (gpt-4o-mini or Llama-3.1-8B) and one strong one (GPT-4o or Claude Sonnet) | Steady latency and per-call token counts. GPT-4o and Llama-3.1-8B are runtime models in the paper. |
| Development and smoke tests | `claude-cc`, on the subscription | Free under the plan. |
| Adherence judge (Phase 3) | GPT-5, as in the paper (OpenAI key or OpenRouter) | Keeps SA comparable with the paper. |

Avoid two setups for timing:
- **`claude-cc` as the runtime model.** Every call starts a `claude -p` process and sends about 9k tokens of preamble, adding roughly 1.5–4 s per step. The timing would partly measure CLI overhead. Several calls at once may also be throttled by plan limits, which distorts the parallel speedup.
- **Local Ollama.** By default one GPU serves requests one at a time, so parallel model steps cannot speed up.

Cost: replay (Phase 2) makes most runs nearly free. Live runs (Phase 3) with a small model on OpenRouter should be modest; check current prices before launching.

## 7. Risks to check before claiming anything

1. **Prescribed order vs data order (the biggest risk).** The order of AG-IR steps often encodes the skill's *prescribed* sequence, not just incidental prose. Our pass reorders any steps with no data or effect dependence. In `examples/writing-plans`, `verify` now runs alongside `save`; if the skill means "verify before saving", the paper's adherence judge counts that as an ordering violation. Phase 3's adherence comparison will find this. If it happens, the fix is to keep edges linked to an ordering requirement in the IR as dependences, and to report how much speedup that leaves.
2. **Control edges.** Chains stop at edges with a real `guard`, but `modality: discretionary` edges are not yet treated as control. Check this in Phase 0, and fix it if it matters.
3. **Upstream SPAWN/PARALLEL lowering.** It launches `flow` inside a comprehension over `(_i, _t)`, the same late-binding pattern we fixed in the stage lowering. Test it at run time before using PARALLEL skills in the results.
4. **Amdahl's law.** Speedup is bounded by stage width and by the share of time spent in staged steps. Report achieved against ideal (Phase 2), not only raw speedup.
5. **Declared effects are trusted.** A wrong declaration races, as `p1_declared_lie` shows. Phase 1 measures how often declarations are wrong.

## 8. Deliverables

- `experiments/effects/census.*`: the Phase 0 census script and its output table.
- `experiments/effects/trace_effects.*`: the Phase 1 tracer and its soundness and precision report.
- `experiments/effects/replay/`: record-and-replay mock, recordings, and Phase 2 results.
- `experiments/effects/live/`: Phase 3 runner, raw results, SA judge outputs.
- A results section for the final report:
  - speedup per skill, with the geometric mean and its CI;
  - achieved against ideal speedup;
  - the correctness table, with the ablation;
  - tracer soundness and precision;
  - SA, tokens and pass rate, `seq` against `effects`.
