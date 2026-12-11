# Peer Review Report

## Manuscript Information
- **Title**: Parallelizing AG-IR with Effect Inference
- **Manuscript ID**: CSE 583 final project report, Group 2 (`project_docs/report/main.tex`, `main.pdf`)
- **Review Date**: 2026-12-10
- **Review Round**: Round 1 review (stage 3 panel)

---

## Reviewer Information

### Reviewer Role *
Peer Reviewer 1 (Methodology)

### Reviewer Identity *
Experimental systems researcher who works on performance evaluation and on testing for concurrency bugs: record/replay, schedule perturbation, and finding flaky tests and races.

### Review Focus *
Whether the record/replay design and the shuffled launch order can back the claims that effects mode is "never wrong" and that its speedups come from scheduling alone. Whether the run counts, the correctness criterion and the way speed is summarized (medians, "ideal", geometric means, live runs) are strong enough for the claims. Whether the threats from agent-authored IRs and author-written oracles are disclosed. I did not assess whether the static effect inference is sound (my blind spot).

---

## Overall Assessment *

### Recommendation *
- [ ] **Accept**
- [ ] **Minor Revision**
- [x] **Major Revision**: Substantial revisions are needed, and the revision should be re-reviewed. Almost all of them are rewording, scoping and disclosure that fit the 5-page budget. Only W2 asks for a small extra experiment, and it is optional.
- [ ] **Reject**

### Confidence Score *
4. Record/replay, schedule perturbation and race-detection power are my core expertise. I did not judge the soundness of the effect analysis itself.

### Summary Assessment *
The report adds effect inference to Sigil's mechanical back end so that stages of independent AG-IR steps can be lowered to Jac `flow`/`wait`. It evaluates the lowering against upstream Sigil with 1,240 record/replay runs, 65 probe runs and 16 live runs, and it reports that effects mode is correct in 310 of 310 runs, a 1.44× geometric-mean speedup on tasks with model stages, and a gap of at most 0.02× from ideal. The replay harness is well built. Answers are keyed by prompt hash and there were 0 misses. Upstream and seq are byte-identical in all 620 of their runs, so the harness is deterministic, and the carries-only ablation fails 81 times, so the harness can see races. The dynamic safety claim, however, is stronger than the design allows. 70 of the 310 effects runs have no parallel stage, and 120 more are hazard tasks that effects mode simply runs in order. Only 55 runs, over 5 stages, put a writing step beside another step. The only perturbation is launch order, and nothing shows that the millisecond stage members ever overlapped. Using the ablation's own failure rate, 5 runs can miss a race that shows up 15% of the time with probability 0.44. The "within 0.02× of ideal" claim is false for S09 and M1 #1. Speed rests on a single latency recording per task and on 2 live runs per configuration. The report also does not say that the same coding assistant that built the analysis wrote the synthetic skills and oracles, or that 8 of the 26 "pre-registered" conflict pairs were added only when the oracle was mapped onto the IRs. The static result and the carries-only failures do hold, so the paper's core survives. The repairs are mostly scoping and disclosure, which is why I recommend Major Revision.

---

## Strengths *

### S1: A deterministic replay harness, with that determinism shown in the data
Every configuration replays the same parsed answers and sleeps the same recorded latencies, with answers looked up by a hash of the prompt. A race that changed a prompt would therefore show up as a replay miss. I checked `runs/replay.jsonl` (1,240 rows): there are 0 misses, and every task has one model-call count across all four configurations. Upstream and seq are byte-correct in 620 of 620 runs. That is the right control: it shows that a byte difference in a parallel configuration cannot come from leftover nondeterminism in the harness.
**Evidence Anchor**: `text: §5.1 Record and replay "There were 0 replay misses, and model-call counts were identical across configurations."`

### S2: A positive control shows the detector can see races
The carries-only ablation is built from upstream's own advisory stages (the static table confirms that the two columns are identical on all 18 IRs). It turns race detection into a measured quantity, not an assumption. I recomputed Table 2 from the rows: 81 wrong runs over 8 tasks, and 41 of 100 on the unstressed conflicting tasks (8+7+10+3+7+6). Both match.
**Evidence Anchor**: `table: Table 2 — carries 229/310 vs effects 310/310; per-task wrong counts reproduce from runs/replay.jsonl`

### S3: The baseline is the real upstream at a fixed commit, with a sequential sanity check
Upstream is lowered in its own worktree at `c62f8b4` under the same jac pin, and `seq` checks that turning off ILP gives back upstream's behaviour. This is better than comparing against a hand-written sequential version.
**Evidence Anchor**: `text: §5.1 Configurations "Sigil at c62f8b4, the commit before our first change, in its own worktree with the same jac 0.37.25"`

### S4: The oracles record predicted outcomes, and negative results are reported
Each `oracle.yaml` states the expected outcome for every configuration ahead of time (for example, S05: "carries: ... RACES"; "effects: serialized, correct"). The report also admits that 4 pre-registered hazards were never realized, that S03 loses 3 safe pairs, and that packing is contiguous. That candour adds to the report's credibility.
**Evidence Anchor**: `text: §5.6 Limitations "Four of the pre-registered hazards were not realized in the IRs (S06, S08, S09 and S10)"`

### S5: The correctness criterion is strict, and crashes count as failures
"Correct" means the report and every written file are byte-equal to the authored-order result, and a run that raised an error counts as wrong (`make_tables.py`, `dynamic_table`). This is stricter than serializability. For the claim that "a parallel step does exactly what the sequential step did", it is the right choice: S07's reordered sections are rightly scored as wrong.
**Evidence Anchor**: `text: §5.1 Record and replay "A run is correct when its report and every file it wrote are byte-equal to the first upstream replay."`

### S6: The numbers can be regenerated from the raw rows
I recomputed from `results/summary.json` and the JSONL rows: the 1.436× geometric mean over the 14 model-stage tasks for both carries and effects; the all-task means without S05s (carries 1.170×, effects 1.176×), which confirms the paper's explanation of carries' higher 1.19×; and the live times in the log. All of them match.
**Evidence Anchor**: `text: Appendix B "All results regenerate from the raw rows with python3 experiments/final_eval/make_tables.py."`

---

## Weaknesses *

### W1: Most of the "310 of 310" effects runs could not have raced
**Problem**: The headline counts every effects run as evidence of safety. I classified the 310 effects runs by the effects-mode stages in `results/census.jsonl`:
- **70 runs (S03, S08, S10, S11) have no parallel stage at all.**
- **120 runs (S05, M1, S05s) are the hazard tasks.** There effects mode runs the conflicting steps in order. Their only stage is two `pure` locate steps.
- **65 runs** overlap only model calls or read-only steps (S01, S02, S04, S07, R_grep).
- **Only 55 runs**, over 5 stages, run a writing step beside another step: H00 `verify_response∥save`, H00r's guarded `emit_review∥emit_technical_assessment`, S06 `append_decisions∥write_action_items`, R_wp `verify∥save`, and S09's guarded `write_settings∥read_changelog_md`.

The oracle marks every one of those 5 pairs as disjoint. So on the hazard tasks the dynamic result restates the static result (Table 1: 0 of 26 conflicting pairs share a stage) rather than adding independent evidence. Where effects mode *does* run writers in parallel, there are 5 to 20 runs per task.
**Evidence Anchor**: `text: §6 Conclusion "Over 1,240 replayed runs under random launch orders, our lowering was never wrong."`
**Why it matters**: A reader takes "310/310 under random launch orders" as 310 trials of the claim that parallel effects stages do not race. The trials that bear on that claim number 55. Even if they were independent and informative, 0 failures in 55 runs bounds the per-run failure rate only at about 5% (rule of three), not the about 1% that 0 of 310 suggests.
**Suggestion**: Add one row or sentence to Table 2 that splits the 310 effects runs into four groups: no stage (70), hazard serialized (120), model or read-only stages (65), and writer stages run in parallel (55). Reword the abstract and conclusion to "correct in all 310 runs, including all 55 in which a writing step ran in parallel". Say outright that on the hazard tasks correctness follows from serialization. That is the intended behaviour, and the static result already shows it.
**Severity**: Major
**Confidence**: 5 (core expertise in concurrency testing; I recomputed the split from census.jsonl and the replay rows)

### W2: Launch-order shuffling is weak perturbation, and nothing shows the members overlapped
**Problem**: The only perturbation is `SIGIL_ILP_SHUFFLE`, which changes the launch order of 2 or 3 futures on Jac's thread pool. Every other interleaving is left to the OS and the GIL. Two consequences follow:
- **The detector misses rare races.** The ablation's own failure rates calibrate it: 15% per run on M1 #1 (3 of 20) and 35–50% on S05. At 15%, 5 runs miss the race with probability 0.85^5 = 0.44, 10 runs with 0.20, and 20 runs with 0.04.
- **Runs were allocated the wrong way round for testing effects mode.** The most runs (20) went to tasks where effects mode serializes, and the fewest (5) went to H00, H00r, R_wp and S09, the tasks where effects mode actually runs writers in parallel.

The code-only stage members (S09: about 2 ms in total; `write_settings` to `report` spans 5 ms in the first effects trace) may well run one after the other even when launched together. The traces record only node-entry times, not member start and end, so the paper cannot show that any writer stage overlapped. In-memory carry WAR/WAW races are never exercised dynamically either: probe p11 has no stage even in carries mode. With a 5 ms GIL switch interval, a short pure-Python critical section would almost never be preempted.
**Evidence Anchor**: `text: §5.1 Record and replay "with 5–20 runs per task and the most on the hazard tasks."`
**Why it matters**: This is how such an evaluation produces a false "0 races". A missed effect in a writer stage would surface only if the two members overlapped in time and the race showed up in the few runs available. The S05s stress variant shows the authors know how to make a race likely: 0 of 40 correct under carries once a 50 ms sleep is added. But stress was applied only where effects mode serializes.
**Suggestion**: The textual repair is enough: state the detection power using the carries rates above, and say that the perturbation is launch order only. If time allows, two cheap additions would close most of the gap: (a) log the start and end of each `_stg_*` member and report the fraction of runs in which the members overlapped; (b) re-run the 5 writer stages with S05s-style random jitter (0–50 ms) around each tool call, for 20 runs each. That is 100 short runs, and only S09 and R_wp take milliseconds.
**Severity**: Major
**Confidence**: 5 (core expertise: schedule perturbation and race-manifestation probability)

### W3: Speed rests on one latency recording, and the live check cannot settle it
**Problem**: Every replay of a task sleeps the *same* recorded latencies, so the replay medians have almost no spread (I measured at most 1.6% max−min over the median on any model-stage task). They therefore say nothing about the real source of uncertainty, which is the latency sample. That sample was taken once per task, sequentially, in upstream. Two assumptions follow:
- the speedups are for one latency mix (S01 #0 gives 2.79× and S01 #1 gives 2.03× on the same IR, purely because their latencies balance differently);
- latency does not change when calls are concurrent.

The live check has 2 runs per configuration. Its times are S01 #1 effects 5.16 and 9.02 s, and H00 #0 effects 55.6 and 55.0 s against upstream 48.7 and 53.5 s. In every pair, upstream ran before effects, so warm-up and prompt-cache effects would favour effects mode. H00 #0's 0.92× (both effects runs slower than both upstream runs) is put down to variance. With n=2 the data cannot tell that apart from a real slowdown. The stated "5–8 s" run-to-run variance is also really 0.6–8.1 s across the four pairs.
**Evidence Anchor**: `text: §5.4 Live runs "Its 3 s saving is smaller than the 5–8 s run-to-run variance of its long drafting call."`
**Why it matters**: The 1.44× headline is a property of the recorded latencies. The live data supports it only for S01, and the live design has an order confound.
**Suggestion**:
- Say in §5.1 that the speedups are for one recorded latency sample per task and that replay assumes latency does not depend on concurrency.
- In the live paragraph, give all eight pairs of times (or min–max), call H00 "inconclusive at n=2" rather than attributing it to variance, and note the fixed upstream-then-effects order.
- Optionally, report the ideal speedup when it is recomputed with the latencies from the 16 live runs, as a sensitivity range.
**Severity**: Major
**Confidence**: 5 (core expertise: performance-evaluation methodology)

### W4: The workload and oracle threats are not disclosed
**Problem**: Three facts in the project log bear on validity, and the report states none of them.
- **Who wrote the skills and oracles.** The synthetic skills and their oracles were written by Claude Code, the assistant that also implemented the analysis (PROJECT_LOG ll. 830, 864–865). They were not reviewed by a human before the runs (PROJECT_LOG l. 1572, open question). So the hazards were designed by the party that knew which patterns the inference models: `open` with JSON read-modify-write, appends and shell redirections.
- **The oracle was extended after the fact.** The oracle mapping added pairs after the IRs existed. S05's `oracle.yaml` lists 6 true conflicts, while `oracle_map.json` scores 10, adding the 4 `report_keys` pairs "when mapping". M1 inherits the same 10. So 8 of the "26 pre-registered" conflict pairs, and the one S05 independent pair, were not pre-registered.
- **The evidence is concentrated.** 20 of the 26 conflict pairs and 6 of the 8 failing tasks in Table 2 come from one skill, S05, and from two variants of it that the authors built (M1, S05s). Only two hazard patterns are realized in all.

The report says "We wrote 11 synthetic skills", which hides who wrote them. Its Limitations section says only "small and agent-authored". (The IR-authoring threat is disclosed: §5.1 Front end describes the blind subagents and their inputs.)
**Evidence Anchor**: `text: §5.1 Workload "We wrote 11 synthetic skills (S01–S11) and pre-registered an oracle for each before any IR existed."`
**Why it matters**: If the same agent writes the test generator, the oracle and the system under test, it can overfit to the patterns the analysis handles. The 26 and 21 figures in Table 1 look broader than the two hazard patterns behind them.
**Suggestion**:
- In §5.1, say who wrote the skills and the oracles, and that the oracles were not reviewed by a human beforehand.
- In Table 1's caption, split the conflict pairs into pre-registered and added at mapping (18 + 8).
- In Limitations, add that the measured races come from two realized hazard patterns, one of which accounts for 20 of the 26 pairs.

That is three sentences in all.
**Severity**: Major
**Confidence**: 4 (the facts are checked against the log and the oracle files; whether they bias results is a judgement)

### W5: A factual error in the abstract, §5.4 and the conclusion: "every task is within 0.02× of ideal"
**Problem**: I recomputed the gap between achieved and ideal speedup for every effects task from `results/summary.json`:
- S09 #0 reaches 0.95× against an ideal of 1.08×, a gap of 0.13;
- S09 #1 reaches 1.06× against 1.09×, a gap of 0.03;
- M1 #1 reaches 0.97× against 1.00×, a gap of 0.03;
- S05s has no ideal at all.

The claim does hold on all 14 model-stage tasks (largest gap 0.015). In a related claim, §5.5 says seq "matched upstream's outputs and times in every replay", but seq's median on S09 #0 is 0.79× upstream's (0.135 s against 0.107 s), and on M1 #1 it is 0.96×. Under replay the "ideal" is also nearly tautological. It is computed from the same recorded step times that the replay sleeps, so it measures the overhead of the stage machinery, not how close the lowering comes to the best possible schedule. (The definition is given; the framing "near ideal" invites the stronger reading.)
**Evidence Anchor**: `text: Abstract "every task is within 0.02× of its ideal speedup"`
**Why it matters**: A checkable number in the abstract is wrong. The underlying point, that the stage machinery adds no overhead next to model latency, is still true.
**Suggestion**: Write "every task with a model call in a stage is within 0.02× of its ideal; millisecond tasks vary by ±0.13× with timer noise". In §5.5 change "and times" to "and, on tasks longer than 1 s, times". Call the ideal "the overhead-free speedup for these stages".
**Severity**: Minor
**Confidence**: 5 (recomputed from the results files)

### W6: The replaced runs are not disclosed
**Problem**: 280 replay rows were superseded and re-run (`runs/replay_superseded.jsonl`): all of S11 and S05s, because of harness faults, and all of S02. The S02 re-run was triggered by an *effects-mode* run that errored with `PgWireError 40001`, which the log puts down to a concurrent manual `jac run` by the operator. The reasons are logged and plausible, but the paper reports 310/310 without saying that a group containing an effects error was re-run.
**Evidence Anchor**: `absence: §5.1 Record and replay and §5.6 Limitations — expected a statement that 280 rows were replaced and why, including one effects-mode error; checked §5.1, §5.4, §5.6, Appendix B`
**Why it matters**: Re-running a group that contained a failure in the treatment arm is a known way to bias a pass rate, even when it is justified. Saying so costs one sentence and keeps the 310/310 credible.
**Suggestion**: Add to §5.1: "280 rows from three groups were re-run after harness faults (a pickling bug, a missing recording, and one effects run in S02 that hit a graph-store conflict caused by a concurrent manual run); the old rows are kept in `replay_superseded.jsonl`."
**Severity**: Minor
**Confidence**: 5 (checked the superseded rows and PROJECT_LOG ll. 1270–1290 and 1413–1436)

### W7: The guard's runtime fallback is tested once, on 5 runs
**Problem**: In the whole-skill replays the guard chose "parallel" in all 20 of its decisions (S09 and H00r). Its fallback to authored order, the path that matters for safety, runs only in probe p5 (5 runs). S07 task 2 (`out/digest.md` against `./out/digest.md`) was designed to test realpath aliasing, but the append target resolved to `*`, so effects mode serialized it statically and the guard never ran. Directory containment is never exercised.
**Evidence Anchor**: `text: §5.4 "The runtime guard decided at run time in 20 runs (S09 and H00r). It chose “parallel” every time"`
**Why it matters**: The guard is presented as one of the three mechanisms. Its alias-detection path has 5 runs of evidence, on one probe.
**Suggestion**: Say this in one clause. If possible, add a probe in which two carries hold `x` and `./x`, or a file and its parent directory.
**Severity**: Minor
**Confidence**: 4 (core expertise; I confirmed from the static table and the bench results)

### W8: The failure labels and the geometric-mean grouping need a sentence each
**Problem**:
- **"Lost updates" is an inference.** The rows hold only content hashes, so "lost update", "lost separator" and "reorder" cannot be checked from the artifacts. `replay.md` says only "audit.json×6".
- **The grouping is not spelled out.** The "model-stage" group behind the geometric mean is 14 tasks defined by the effects-mode stage structure. It includes S06 (1.00×), counts S07 three times and hipaa four times (H00 and H00r), and so covers 7 IRs and 6 distinct skills.
- **The live check is structural only.** "Wrote the same files" in the live runs means the same file *names*; live correctness is structural, as `run_eval.py` says.
- **Deleted files go unnoticed.** `snapshot` cannot detect a file deleted by a run, and `restore` does not put it back. No skill here deletes files, but the criterion as stated ("every file it wrote") should say so.
**Evidence Anchor**: `text: §5.4 "The failures are lost updates to the audit log, and JSONDecodeError crashes when one step reads the log while another is halfway through rewriting it."`
**Why it matters**: These are small precision gaps, but together they make the dynamic results look better characterized than they are.
**Suggestion**:
- Keep one wrong-run sample of `audit.json` per failure class, or soften the wording to "audit.json differs (lost keys in the inspected samples)".
- List the 14 tasks, or name the 7 IRs, in a footnote.
- Write "wrote files with the same names" for the live runs.
**Severity**: Minor
**Confidence**: 4 (checked make_tables.py, run_eval.py and replay_eval.snapshot)

---

## Detailed Comments *

### Title & Abstract
- The abstract's dynamic claims need the scoping in W1 and the correction in W5. "On 33 tasks replayed 1,240 times" is accurate, but only 310 of those runs are effects runs, and only 55 of them exercise parallel writers.

### Introduction
- The motivation (Figure 1) is clear, and the contributions match what was evaluated.

### Literature Review / Theoretical Framework
- Not my focus. Related work on schedule perturbation and race detection (for example PCT-style randomized scheduling, or stress testing with noise injection) would place the shuffling design in context, if there is room.

### Methodology / Research Design
- Record/replay is sound for the claim "an output difference is a race". The prompt-hash key turns any race that changes a model input into a miss, and the 620/620 upstream/seq agreement rules out other nondeterminism.
- "A difference in time comes from scheduling alone" holds for model latencies, which are slept. It holds less well for millisecond code stages, where timer and OS noise dominates (S09 upstream varies from 0.103 to 0.195 s). The configurations ran in blocks, not interleaved, on a laptop the log shows was on battery. That matters only for the millisecond tasks, which the paper already calls noise.
- Two design choices limit the safety claim: perturbation by launch order alone, and the allocation of runs (W1, W2).

### Results / Findings
- Tables 1–3 match the raw data wherever I checked: the 21/26, 0/26 and 22/25 pair counts; the 229/310 and 310/310 correct-run counts; the 81 and 41/100 failure counts; the 1.44×, 1.16× and 1.19× geometric means; and every row of Table 3.
- Table 3 gives medians with no spread. For replay this is harmless (at most 1.6% range), but say so in the caption ("max−min ≤ 2% of the median").

### Discussion
- §5.6 is candid. It should add the W4 disclosures and the fact that perturbation is launch order only.

### Conclusion
- "Never wrong" should carry the scope from W1. "Within 0.02× of ideal" should carry the correction from W5.

### References
- Not assessed.

---

## Questions for Authors *

1. How many of the 55 effects runs with a parallel writer stage actually overlapped the members in time? Can the `_stg_*` methods log start and end times so this can be reported?
2. Would you re-run the five writer stages (H00, H00r, S06, R_wp, S09) with random 0–50 ms jitter around each tool call, as S05s does for carries? Does effects mode stay at 0 failures?
3. Were the 8 conflict pairs added "when mapping" (S05 and M1 `report_keys`) added before or after you saw any replay results?
4. Why does upstream always run before effects in each live pair, and is prompt caching through `claude -p` shared between the runs?

---

## Minor Issues

### Figures and Tables
- Table 3 caption: add the spread statement suggested above.
- Table 2: add the stratified effects denominator (W1).

### Layout
- Appendix A says correct means "byte-equal to the first seq run", while the main replay uses "the first upstream replay". Note the difference in one clause.

---

## Criterion-Bound Judgements *

Calibration status: `NOT_CALIBRATED`

| Dimension | Criterion source | Judgement | Evidence anchor(s) | Rationale | Uncertainty / scope limit | Decision bearing? |
|---|---|---|---|---|---|---|
| Originality | quality_rubrics | NOT_ASSESSED | — | Outside methodology focus | — | No |
| Methodological Rigor | quality_rubrics | PARTLY_MEETS | §5.1; Table 2; runs/replay.jsonl | The replay harness and controls are strong (S1–S3); the perturbation is weak and the runs are allocated the wrong way round (W2) | No overlap data exists to settle W2 | Yes |
| Evidence Sufficiency | quality_rubrics | PARTLY_MEETS | Abstract; §6; census.jsonl | 55 informative runs back "never wrong"; one latency recording and n=2 live runs back speed (W1, W3) | The static result independently supports safety on the hazard tasks | Yes |
| Argument Coherence | quality_rubrics | MEETS | §5.2–5.4 | The claims follow the tables, apart from W5's factual slip | — | No |
| Writing Quality | quality_rubrics | MEETS | whole | Clear, numerical, candid limitations | — | No |
| Literature Integration | quality_rubrics | NOT_ASSESSED | — | Reviewer 2's remit | — | No |
| Significance & Impact | quality_rubrics | NOT_ASSESSED | — | Outside focus | — | No |

The recommendation rests on two decision-bearing criteria, Methodological Rigor and Evidence Sufficiency. Both can be repaired within the page budget: scope the "never wrong" claim (W1), state the detection power and the perturbation used (W2), qualify the speed claims (W3), and disclose who wrote the workload and when the oracle was extended (W4). None of these needs new data. The optional overlap-and-jitter runs under W2 would turn PARTLY_MEETS into MEETS on rigor.
