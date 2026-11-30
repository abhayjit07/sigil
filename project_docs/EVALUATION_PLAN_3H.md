# Evaluation plan, 3-hour version

This is the evaluation we will actually run. It is a scoped-down version of the [full evaluation plan](EVALUATION_PLAN.md), sized for a course project. It still covers every success metric in the [project proposal](Project%20Proposal.pdf):
- **speed:** wall-clock time;
- **correctness:** 5+ runs compared with a sequential run, under random stage orders;
- **ablation:** carries only vs carries plus effects;
- **tracer check:** the inferred effects compared with what the code actually does.

Results and progress are recorded in [PROJECT_LOG.md](PROJECT_LOG.md).

Status: planned, not started. Written 2026-11-29. Time budget: 3 hours, end to end.

## What we claim, and what we don't

**We claim** that independent steps in real compiled skills run in parallel and finish faster, with the same outputs as the sequential run. We also claim that effects prevent the races a carries-only analysis allows.

**We don't claim** task success (SkillsBench) or Skill Adherence as the SIGIL paper scores it. Both are listed as limitations.

## How this differs from the full plan

| Full plan | 3-hour version |
|---|---|
| 11 compliance skills × 3 tasks, plus a SkillsBench slice | The repo's 9 IRs, plus 3 small public skills from the paper (proposed: `hipaa-compliance`, `data-privacy-expert`, `soc2-system-description`) × 2 tasks we write ourselves |
| Live timing runs | Record each task once with a real model, then replay the recording offline. Recorded latencies are scaled by 0.25, which leaves speedup ratios unchanged and cuts runtime 4×. |
| Expert reference DAGs and a GPT-5 adherence judge | An ordering audit: every parallelized step pair is checked against the SKILL.md text for prescribed order |
| SkillsBench task pass rate | Dropped; noted as a limitation |
| 5 ablations, including concurrency sweeps | carries vs effects only (comes free from the replay modes) |

## Models

Everything runs on the **Claude Code subscription** through Sigil's `claude-cc` backend. No API key is needed.
- **Compiling** (the frontier tier) uses `claude-cc/opus`.
- **Recording** each task's sequential run uses `claude-cc`. Calls run one at a time, so plan throttling cannot skew anything.
- **Replay** makes no model calls.

**Caveat for the report:** recorded latencies include `claude -p` start-up overhead, about 1.5–4 s per call. This stretches model steps, so the speedup ratio is slightly optimistic. We measure the overhead with an empty call, and report the speedup both with it and with it subtracted.

## Before starting (prerequisites)

1. The current verification run has finished, and today's implementation log entry is written.
2. The current work is committed. Every result names this commit.
3. The `claude` CLI is installed and logged in; `sigil connect claude-code` has been done.
4. The team has approved the 3 skills.

## Timeline

### 0:00–0:15 · Setup
- Complete the prerequisites.
- Fetch the 3 public skills.
- Write 2 short tasks per skill.

### 0:15–0:45 · Phase 0: census of available parallelism
- **Compile** the 3 skills with `claude-cc/opus`, all at once in separate processes. Freeze the AG-IR.
- **Census** all 12 IRs (9 existing and 3 new). Record:
  - chain segments, stages of two or more steps, and the share of steps inside them;
  - stage widths;
  - effects by source (declared, inferred, unknown), with the reasons for unknowns;
  - runtime alias guards;
  - hard and advisory G6_PAR issues;
  - the time the analysis adds to compilation.
- **Cutoff: 0:45.** Any skill not compiled by then is dropped, and we continue with what we have.
- **Output:** `experiments/effects/census.md`.

### 0:45–1:10 · Phase 1: check inferred effects against a tracer (proposal step 5)
- Run every code tool in the 12 IRs on sample inputs under a Python `sys.addaudithook` tracer. It records:
  - `open` with its mode;
  - `os.remove` and `os.rename`;
  - `shutil.*`;
  - `subprocess.Popen`;
  - `socket.connect`;
  - `os.putenv`.
- **Metrics:**
  - *Soundness:* every observed effect is covered by the inferred effects. Any miss is a bug, reported with the tool and the event.
  - *Precision:* the share of tools inferred as unknown that showed no effect when traced.
  - *Coverage:* the share of tools left unknown, by reason.
- **Output:** `experiments/effects/trace.md`.

### 1:10–1:40 · Phase 2a: build the record/replay mock and record
- **The mock** extends the mock model in `bench.py`, which sleeps and answers by prompt hash:
  - *record mode* calls the real model and saves each call's slot, prompt hash, response and latency to JSON;
  - *replay mode* answers from that file and sleeps for 0.25 × the recorded latency.
- **Record** one sequential run (`SIGIL_ILP=0`) of each task, about 10 tasks, with `claude-cc`.
- **Measure** the `claude -p` overhead with an empty call.

### 1:40–2:10 · Phase 2b: replay runs
- **Runs:** 3 modes (`seq`, `carries`, `effects`) × 5 runs × each task, with `SIGIL_ILP_SHUFFLE=1` in the parallel modes.
- **Per mode, measure:**
  - *Correctness:* report and carries equal, and every written file byte-equal to `seq`.
  - *Speedup:* the per-task ratio `t_seq / t_par`, with the median and the geometric mean across tasks.
  - *Ideal speedup:* from the sequential trace (`AGIR_PROGRESS` timestamps), the sum of step times divided by the critical path. Report **achieved / ideal**.
  - *Ablation:* steps parallelized and runs failing in `carries` vs `effects`.
- **Output:** `experiments/effects/replay_results.md`.

### 2:10–2:35 · Phase 3: light quality check
- **Ordering audit.** For every step pair the lowering runs in parallel, check the skill's SKILL.md for a prescribed order between them (e.g. "verify before saving"). This can be done by hand or with one `claude-cc` prompt per skill. List each pair as *safe*, *prescribed order (violation)* or *unclear*. `writing-plans` (`verify` alongside `save`) is a known case to check.
- **Calls and tokens.** Model-call counts and tokens must be identical across modes. They come from the replay logs.
- **Smoke run.** One live `effects`-mode run per task with `claude-cc` confirms the parallel program completes against a real model.

### 2:35–3:00 · Write-up
- Put the results tables in `project_docs/`.
- Add a `PROJECT_LOG.md` entry with the commands, counts, timings and findings, in severity order.
- Update the progress table against the proposal.

## Risks and fallbacks

| Risk | Fallback |
|---|---|
| A skill compile with `claude-cc` runs long (a single spec-loop call can pass 10 minutes) | Hard cutoff at 0:45; continue with the IRs available |
| Few stages of two or more in real skills | That is itself a result: report how much parallelism exists and why (data dependences, or unknown third-party code) |
| Subscription usage limits | Calls run one at a time and replay makes none. The budget is roughly 3 compiles + ~10 recordings + ~10 smoke runs |
| The ordering audit finds violations | Report them. The fix is to keep edges linked to an ordering requirement as dependences, and remeasure. That fix is out of scope for these 3 hours. |

## Known limitations, for the report

1. No task-success metric (SkillsBench), and no adherence score comparable with the paper's.
2. The sample is small: about 12 IRs and about 10 tasks, and the tasks are ours, not the paper's.
3. Speedups come from replayed latencies, scaled by 0.25, that include `claude -p` overhead. Both effects are stated, and the overhead-adjusted number is reported.
4. Declared effects are trusted. The tracer check measures how often declarations are wrong.
