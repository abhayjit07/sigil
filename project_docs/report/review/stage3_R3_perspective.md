# Peer Review Report

## Manuscript Information
- **Title**: Parallelizing AG-IR with Effect Inference (CSE 583 Advanced Compilers, Final Project Report, Group 2)
- **Manuscript ID**: project_docs/report/main.tex (build: main.pdf, 6 pages including references and appendices)
- **Review Date**: 2026-12-10
- **Review Round**: Round 1 review (Stage 3 panel)

---

## Reviewer Information

### Reviewer Role *
Peer Reviewer 3 (Perspective): cross-disciplinary and practical

### Reviewer Identity *
A practitioner of LLM agent infrastructure who builds and operates tool-using agent runtimes, with a focus on latency, cost and the reliability of production agent workflows. Blind spot: the compiler-theoretic details (soundness of the effect lattice, precision of the AST walk), which I take at face value unless they bear on deployment.

### Review Focus *
Whether the reported speedups matter for real skills, where one long model call often dominates, rather than only for synthetic fan-out skills; whether concurrent model calls bring operational costs (rate limits, tokens, cost per run, failure behaviour) that the report should discuss; who benefits from and who pays for the design; and whether the Claude Code versus raise2 front-end comparison is used as setup or as a claim.

---

## Overall Assessment *

### Recommendation *
- [ ] **Accept** — Can be published directly, only minor formatting changes needed
- [x] **Minor Revision** — Minor revisions needed, no re-review after revision
- [ ] **Major Revision** — Substantial revisions needed, re-review required after revision
- [ ] **Reject** — Not suitable for publication in this journal

### Confidence Score *
4 — The latency, cost and reliability questions are my core area; I did not re-check the soundness of the inference itself.

### Summary Assessment *
The report adds static effect inference over Python, shell and built-in tools to Sigil's mechanical back end. It uses carry and effect dependences plus a runtime alias guard to lower independent AG-IR steps to Jac `flow`/`wait`. Over 1,240 record/replay runs the effect-aware lowering is always correct, while carries-only parallelization fails in 81 of 310 runs. From an operator's point of view the engineering is careful. Record/replay isolates scheduling from model variance, the speedups match their critical-path ideal, the analysis costs milliseconds, and the body is candid that the real hipaa skill gains only 5–9% because one long drafting call dominates. The main problems are in framing and operational scope, not in the measurements. The abstract and conclusion lead with 2.79× and a 1.44× geometric mean, but these figures come from synthetic fan-out skills. Using the authors' own rows, I compute about 1.67× on the synthetic model-stage tasks and about 1.10× on the repository and real-skill IRs, and the real skill measured 0.92×/1.01× live. The report also claims that a parallel step "does exactly what the sequential step did". The generated stage head, however, runs every member to completion and only then re-raises the first error. On a failure path, such as the hipaa `verify ∥ save` stage, steps therefore run that the sequential order would have skipped. Tokens, provider rate limits and the CLI-based model route are not discussed. All of this can be fixed with text inside the page budget, so I recommend Minor Revision.

---

## Strengths *

### S1: Record/replay design isolates scheduling from model variance
§5.1 records one live answer and its latency per prompt hash and replays them in every configuration, so "a difference in output is therefore a race, and a difference in time comes from scheduling alone". For a practitioner, this is the right way to measure a scheduling change on top of stochastic, high-variance model calls. The authors also report 0 replay misses and identical model-call counts across configurations (replay.md, the "Model calls" column, is constant within every task).
**Evidence Anchor**: `text: §5.1 Record and replay "A difference in output is therefore a race, and a difference in time comes from scheduling alone."`

### S2: The body is candid about where the gain disappears on a real skill
The Results section does not hide the weak real-skill result. It says hipaa gains 5–9% because "One long drafting call dominates its critical path". It also reports the live hipaa runs at 0.92× and 1.01× and attributes the gap to run-to-run variance. This is exactly the Amdahl effect an operator would expect, and it is stated in plain words.
**Evidence Anchor**: `text: §5.4 Real skills "hipaa gains 5--9\%, both as written by Claude Code (H00) and as written by \sigil{}'s own front end (H00r)."`

### S3: Live runs confirm the fan-out result end to end
The authors did not stop at replay. Sixteen live runs with a real model on every call reproduce the S01 fan-out gain (2.62× and 2.21× live, against 2.79× and 2.03× in replay), with the recorded call counts and the same files written (live.md). This is the minimum evidence that the gain survives real provider latency.
**Evidence Anchor**: `table: live.md — S01 #0 effects 5.57 s vs upstream 14.58 s (2.62×); S01 #1 7.09 s vs 15.66 s (2.21×)`

### S4: Authors are not asked to declare effects
For skill authors, the most useful result is that declarations are optional. With every declaration stripped, the stages are identical on all 13 authored IRs, and false `pure` declarations are overridden by the code (M1, probe p1). The design therefore puts no annotation burden on authors, and an author's mistake cannot silently cause a race in code the pass can read.
**Evidence Anchor**: `text: §5.2 Further static results "With all declarations stripped, \cfg{effects} produces identical stages on all 13 authored IRs."`

### S5: Overhead is negligible, so failing to parallelize costs nothing
Code-only stages run at 0.95–1.06× (noise), and every task is within 0.02× of its critical-path ideal. Analysis takes 0.48–3.41 ms and lowering 7–25 ms. For an operator, this means that turning the feature on cannot make a skill slower in replay.
**Evidence Anchor**: `table: Table 3 / replay.md — effects speedup equals Ideal to within 0.01–0.02× on every listed task`

---

## Weaknesses *

### W1: The headline speedup rests on synthetic fan-out skills, and the real-skill figure is missing from the abstract and conclusion
**Problem**: The abstract and conclusion report "a geometric-mean speedup of 1.44× (up to 2.79×)". The 2.79× is S01, a synthetic skill written as three parallel review passes. From replay.md I reproduce the 1.44× (1.437×) as the geometric mean over 14 tasks. Split by origin, the synthetic model-stage tasks (S01, S02, S06, S07) give about 1.67×. The repository and real-skill IRs (H00, H00r, R_grep) give about 1.10×, hipaa alone gives 1.06×, and hipaa measured live gives 0.97× (0.92× and 1.01×). The 14 tasks behind the mean are not listed in the report. The only real third-party skill appears in the body but in neither the abstract nor the conclusion.
**Evidence Anchor**: `text: Abstract "Our lowering reaches a geometric-mean speedup of 1.44$\times$ (up to 2.79$\times$) on tasks whose stages contain model calls"`
**Why it matters**: A reader deciding whether to deploy this takes the abstract's number as what to expect. In deployed skills, a single long generation step often dominates, as it does here for hipaa. The practical result is "large gains when a skill fans out to independent model calls of similar length, and about 5% otherwise", and the paper's own evidence supports exactly that statement.
**Suggestion**: Add one clause to the abstract and to the conclusion, for example: "on the real hipaa skill, 1.05–1.09× in replay and no measurable change live, because one long drafting call dominates". In §5.4, report the geometric mean separately for synthetic and real/repository tasks, and name the 14 tasks that make up the 1.44×. This takes two lines.
**Severity**: Major
**Confidence**: 5 — core expertise: agent latency; numbers recomputed from results/replay.md and results/live.md

### W2: Failure semantics change under parallel lowering, contradicting "does exactly what the sequential step did"
**Problem**: §4 says the stage design means "a parallel step does exactly what the sequential step did". That holds on the success path. The generated head, however (compiler.jac lines 3082–3084; lowered S01 and H00 modules), waits for *every* member, collects the exceptions, and then raises the first one. Sequentially, an exception in an earlier step stops the walker before later steps run, because the sequential step bodies have no `try`. In the H00 stage `verify_response ∥ save`, a `verify` that raises no longer prevents `save` from writing the response file. In a model-only stage, a failed call no longer stops its siblings, which still run to completion and are billed. The correctness criterion (byte-equal outputs) and the evaluation (0 errors in all live and replay runs) only exercise the success path. The Listing also elides the handler as `{ ... }`.
**Evidence Anchor**: `text: §4 Lowering a stage "so a parallel step does exactly what the sequential step did"`
**Why it matters**: In production, the failure path is where parallelism changes outcomes. Provider errors (429s, timeouts) become more likely when calls are fanned out. "Verify, then save" becomes "save regardless" whenever verify raises. Operators need to know which steps may already have taken effect when a run fails.
**Suggestion**: Qualify the sentence in §4 to "on every successful run". Add one Limitations bullet, for example: "Stage members run to completion even if another member raises; the first error is re-raised after the join, so a failing step no longer prevents its stage siblings' effects". Optionally, describe the handler in Listing 1 instead of eliding it. If space allows, one fault-injection probe (a raising member next to a writing member) would turn this into a measured statement.
**Severity**: Major
**Confidence**: 4 — core expertise: agent-runtime reliability; verified in the emitted code, but not executed

### W3: The operational costs of concurrent model calls are not discussed
**Problem**: §5.4 and §5.6 do not discuss tokens, cost per run, provider rate limits, the maximum number of concurrent calls, or the model route. The evidence to address them is already in the repository. Call counts are identical across configurations, so token use should be unchanged on the success path. calls.md reports 64 live calls with 365,958 cache-write tokens, 78,186 output tokens and 0 cache reads. Stage width is at most 3, which bounds rate-limit pressure. Calls go through the local Claude Code CLI (`claude-cc/sonnet`), not a provider API, but the report says only "Claude Sonnet".
**Evidence Anchor**: `absence: §5.4 Live runs and §5.6 Limitations — expected a statement on token/cost per run, rate-limit exposure and the model route of concurrent calls; checked Abstract, §4, §5.1, §5.4, §5.6, §6, Appendices`
**Why it matters**: Practitioners judge a latency optimization against its cost. Here the cost picture is largely favourable: same calls, same tokens, width ≤ 3. The report should say so, because that is part of the case for deployment. Two caveats also apply in real deployments. (a) With provider-side prompt caching, siblings launched together may each pay a cache write where a sequential run would hit the cache. This evaluation cannot see that effect, because cache reads were 0 in every phase. (b) The CLI route adds per-call process start-up and a large preamble, which shapes the latency profile that the speedups are measured on.
**Suggestion**: Add three sentences to §5.4 or §5.6: call and token counts are unchanged; stage width is ≤ 3, so at most 3 concurrent calls per run; calls went through the Claude Code CLI route with 0 cache reads, so prompt-cache interactions under concurrency were not measured.
**Severity**: Minor
**Confidence**: 5 — core expertise: LLM serving cost and rate limits

### W4: The safety argument is tested only on files, while the abstract motivates services too
**Problem**: The abstract motivates the work with "the files, processes and services a step touches", and the effect domain includes `net`. No evaluated IR or probe has a network effect, however: S01–S11, H00, H00r, R_grep, R_wp, M1, S05s and probes p1–p16 are all file, carry or model steps. The runtime guard is described only for files (realpath) and carries (identity). In the runtime (`_ilp_same`), any other kind falls back to string equality. Two calls to different URLs that mutate the same remote resource would therefore be judged distinct and run in parallel.
**Evidence Anchor**: `text: Abstract "say nothing about the files, processes and services a step touches"`
**Why it matters**: In deployed agents, the most consequential side effects are often external, such as posting a message, creating a ticket, or calling a payment API. Their ordering and aliasing are not decidable from target strings. The report's correctness result (310/310) covers only local files.
**Suggestion**: Add one Limitations bullet: "No task has network effects; `net` targets are compared by string equality, which cannot detect two endpoints that mutate one remote resource." Alternatively, narrow the abstract's sentence to files and carries.
**Severity**: Minor
**Confidence**: 4 — core expertise: tool-using agents; checked the IR folder, the probe list and runtime `_ilp_same`

### W5: Who pays for conservative serialization on real tooling is not characterized
**Problem**: §3.1 makes several kinds of step top, or "unknown". These include interpreters, `git`, `xargs` and `sudo` in shell; any unmodelled import (PyYAML in S09); and any semantic step that drives tools, which is how long agentic steps usually run. Executable steps with no code default to `fs:read(*)`/`fs:write(*)`. These are exactly the tools real skills use most (`python scripts/x.py`, `git`, `npx`). The report gives overall coverage (29 of 103 steps in stages, 28%) but does not say how much of the serialization on H00, H00r, R_grep and R_wp comes from these fallbacks rather than from true dependences.
**Evidence Anchor**: `text: §3.1 Built-ins and model steps "A semantic step that drives tools is top."`
**Why it matters**: The cost of soundness-by-refusal falls on operators and end users of real skills, as latency they do not get back. It falls in the safe direction, which the report correctly stresses. Readers still cannot tell whether the 28% coverage, or the 5% hipaa gain, is limited by the skill's structure (Amdahl) or by the analysis refusing to model common tools.
**Suggestion**: Add one sentence or a column: for each real or repository IR, the number of steps whose effects are top or `*`, with the reason (unmodelled command, tool-driving semantic step, default). If hipaa's serialization is all true dependence plus the drafting call, say so; that sentence would also strengthen W1.
**Severity**: Minor
**Confidence**: 3 — adjacent: the precision of the analysis is outside my focus, but who pays for it is not

### W6: The front-end comparison reads as a result but compares unlike things
**Problem**: In §5.1, the Claude Code authoring is correctly presented as setup, motivated by cost. §5.4 "Front-end cost", however, places 60–79k tokens per Claude Code IR next to raise2's 2.29M tokens and draws a conclusion. The two numbers differ in model (authoring.md says the subagents were Opus 5.5, while the raise2 log is Sonnet, and the report names neither model for authoring), in scope (raise2 includes spec extraction with grounding, gates G1–G6 and repair, while the authors had a validator run at most three times), and in sample size (one raise2 run, which per authoring.md also lost its result to a graph-store failure). The front end also changed the harness more than the lowering did. H00 makes 5 model calls and takes 53.84/60.37 s, while H00r makes 3 calls and takes 17.09/30.33 s in upstream replay. That is a roughly 2–3× difference, against 5–9% from parallelism.
**Evidence Anchor**: `text: §5.4 Front-end cost "The same hipaa skill cost \sigil{}'s raise2 front end 2.29M tokens."`
**Why it matters**: A reader may take this as evidence that a Claude Code author is a drop-in, 30× cheaper replacement for raise2. The report shows neither equal quality (Sigil's headline benefit is adherence, which was not measured for these IRs) nor equal runtime shape.
**Suggestion**: Keep the cost numbers but present them as setup. Name the authoring model. Add "not comparable in model or scope; adherence of the Claude Code IRs was not measured". Add one clause noting that H00 and H00r differ 2–3× in wall time from IR shape alone, which shows that the front end, not only the lowering, decides latency on real skills. Moving the paragraph into §5.1 would save space.
**Severity**: Minor
**Confidence**: 4 — core expertise: LLM pipeline cost; numbers checked against results/authoring.md and replay.md

---

## Detailed Comments *

### Title & Abstract
- The title is accurate. The abstract states the correctness result precisely and fairly ("correct in all 310 of its runs" against 81 of 310 wrong).
- The speed sentence needs the real-skill qualifier (W1). "Every task is within 0.02× of its ideal speedup" is true. Because "ideal" is defined relative to the chosen contiguous stages (§5.4), it measures overhead, not missed opportunity. S06's lost parallelism is still "at ideal". Saying "within 0.02× of the critical-path bound of its stages" would stop readers from taking it as near-optimal scheduling.

### Introduction
- The motivation (Figure 1) is clear and practically compelling. Two steps that look independent from their data both rewrite `output.json`, which is exactly the class of bug operators hit.
- The introduction cites "up to 100% measured mean skill adherence" for Sigil. This benefit comes from the raise2 front end, which the evaluation then replaces (see W6). One clause noting that adherence is out of scope here would avoid an implicit transfer of that claim.

### Literature Review / Theoretical Framework
- The LLMCompiler comparison is the one that matters most to practitioners ("trusts the planner's dependences"), and the contrast is well drawn. A sentence noting that runtimes like LLMCompiler also face the failure-propagation question (W2) would situate the work better. This is optional within the page budget.

### Methodology / Research Design
- **Stakeholders: who benefits.** End users and agent operators gain wall-clock time on skills that fan out to independent model calls (S01: 17.3 s → 6.2 s). Skill authors gain from not having to declare effects (S4). Nothing in the design asks authors to do more work.
- **Stakeholders: who pays.** Conservative serialization costs operators and end users latency on skills that use unmodelled tools or tool-driving model steps (W5). It costs nothing in correctness. Declaring effects is a cost only for code the pass cannot read. There, §3.1 keeps the declaration marked `unverified`, which is "the one place where we must trust the author". An author's wrong declaration on third-party code is therefore the remaining path to a race, and the report does not say whether an `unverified` mark is surfaced to the operator at compile or run time (Question 2).
- **Stakeholders: whose files are exposed.** Races fall on files in the end user's working directory. In this evaluation those were a JSON audit log (S05, M1) and a digest report (S07). In a compliance-oriented skill like hipaa, a lost update to an audit log is an integrity failure, not just a wrong answer. The report states the failure modes ("lost updates to the audit log", `JSONDecodeError` crashes) neutrally. It could add that these hit user-owned artifacts, which is why acting on upstream's advisory stages without effects would be unsafe in deployment.
- The pre-registered oracle is a good practice, though it governs conflicts, not speed. The speed-bearing synthetic skills (S01, S02) were designed by the team as fan-out cases, which W1 asks to be made visible.

### Results / Findings
- Table 3 is clear. A column or footnote marking which rows are synthetic and which are real/repository would carry W1 with no extra text.
- The "Live runs" paragraph says "Its 3 s saving is smaller than the 5–8 s run-to-run variance". The 3 s is the *replay* saving (53.84 → 50.98 s). Live, effects was 4.2 s *slower* on H00 #0 (55.29 vs 51.11 s). With 2 runs per configuration, "variance" here is really a range (4.8 s and 6.4 s for upstream, 0.6 s and 8.1 s for effects). I suggest: "Live, the 3 s replay saving is within the 5–8 s spread of two runs; we cannot resolve it."
- The "Front-end cost" paragraph is discussed in W6.

### Discussion
- The report has no separate discussion. The bullets in §5.6 are honest and specific. They are missing failure semantics (W2), network effects (W4) and operational cost (W3), each a single bullet.
- The sentence "Effects therefore cost no speed where parallelism is safe" is supported: carries-only and effects tie at 1.436× on model-stage tasks.

### Conclusion
- "Our lowering kept the full speedup where parallelism was safe: up to 2.79×, a 1.44× geometric mean" should be followed by the real-skill figure (W1). The proposed next step "evaluating on a larger corpus of real skills" is the right one, and W1 and W5 are its motivation. It could also name "and characterizing which real tools force top".

### References
- Adequate for a course report. Not my focus.

---

## Questions for Authors *

1. In a stage where one member raises (for example, `verify_response` in H00's `verify_response ∥ save` stage), is it intended that the sibling still runs and commits its file? If yes, should the report say so? If no, would cancelling not-yet-started siblings, or running write-effect members only after read-only members succeed, fit the design?
2. Where does a `declared≠code` or `unverified` mark surface to an operator: as a compile-time gate finding, a log line, or only in the IR? An operator running a third-party skill would want to know which stages rest on trusted declarations.
3. How many steps in H00, H00r, R_grep and R_wp were made top or `*` by a fallback (unmodelled command or import, tool-driving semantic step, default for steps with no code), as opposed to a real dependence?
4. Is there any bound on the number of concurrent `flow` launches per run? A bound matters for provider rate limits once non-contiguous scheduling (your proposed next step) produces wider stages.

---

## Minor Issues

### Language / Grammar
- §5.4 Live runs: "Its 3 s saving" refers to replay, not to the live runs being described. Rephrase as suggested above.

### Citation Format
- No issues within my focus.

### Figures and Tables
- Table 3: mark synthetic versus real/repository rows. List or footnote the 14 tasks behind "tasks whose stages contain model calls".
- Listing 1: the `except ... { ... }` elision hides the one line (`raise _ilp_errs[0]`) that determines failure behaviour.

### Layout
- The PDF is 6 pages including references and two appendices, which fits the about-5-page body target. Moving the front-end cost paragraph into §5.1 Setup would free space for the bullets requested above.

---

## Criterion-Bound Judgements *

Calibration status: `NOT_CALIBRATED`

| Dimension | Criterion source | Judgement | Evidence anchor(s) | Rationale | Uncertainty / scope limit | Decision bearing? |
|---|---|---|---|---|---|---|
| Originality | quality_rubrics.md: novelty relative to the stated baseline | MEETS | §2 Related work; §1 contributions | Effect inference over opaque Python/shell tools to make an existing advisory concurrency pass safe to lower is a sensible, clearly scoped course contribution. | Novelty against the compiler literature is for R2. | No |
| Methodological Rigor | quality_rubrics.md: design isolates the variable of interest | MEETS | §5.1 Record and replay; Table 2 | Record/replay with shuffled launch order is a strong design for scheduling and race claims. The failure path is not exercised (W2). | I did not re-run anything. | Partly (W2) |
| Evidence Sufficiency | quality_rubrics.md: evidence supports the claims as stated | PARTLY_MEETS | Abstract; Table 3; live.md | Correctness is well supported for files. The practical speedup claim relies on synthetic fan-out (W1). Services are untested (W4). | Real-skill sample is one skill plus repository IRs. | Yes (W1) |
| Argument Coherence | quality_rubrics.md: conclusions follow from results | PARTLY_MEETS | §4 "does exactly what the sequential step did"; §6 | The body is coherent and candid. The abstract and conclusion lose the real-skill qualifier, and one sentence on failure semantics overstates equivalence. | — | Yes (W1, W2) |
| Writing Quality | quality_rubrics.md: clarity and concision | MEETS | Throughout | Plain, precise, well organized. One ambiguous live-run sentence. | — | No |
| Literature Integration | quality_rubrics.md: positions against relevant work | MEETS | §2 Related work | The LLMCompiler contrast is the right one for practitioners. | Depth of compiler literature outside my focus. | No |
| Significance & Impact | quality_rubrics.md: practical relevance | PARTLY_MEETS | §5.4 Real skills; live.md H00 | The impact is real for fan-out skills. For skills dominated by one long call it is about 5% in replay and unmeasurable live, and operational costs are unstated (W3). | Deployment value depends on how common fan-out is in real skills, which the report cannot show from one real skill. | Yes (W1, W3) |

**Recommendation rationale.** The decision-bearing items are W1, the practical significance shown in the abstract and conclusion, and W2, failure-path equivalence. Both can be repaired with text that fits the page budget and needs no new experiments; a fault-injection probe for W2 is optional. The core correctness contribution is well supported and is not affected by either. I therefore recommend Minor Revision. That is conditional on the abstract and conclusion carrying the real-skill figure, and on §4 and §5.6 stating the failure semantics. Without those two changes, the report would overstate its practical significance to the reader it is most useful to.
