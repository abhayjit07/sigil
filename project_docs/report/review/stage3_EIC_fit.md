# Peer Review Report

## Manuscript Information
- **Title**: Parallelizing AG-IR with Effect Inference (CSE 583 Advanced Compilers, Final Project Report, Group 2)
- **Manuscript ID**: project_docs/report/main.tex (build: main.pdf, 6 pages)
- **Review Date**: 2026-12-10
- **Review Round**: Round 1 (Stage 3 panel, seat EIC)

---

## Reviewer Information

### Reviewer Role *
Journal-Fit Reviewer (Card #1, serialized ID EIC)

### Reviewer Identity *
The instructor of CSE 583 (Advanced Compilers, University of Michigan). Grades final project reports against the approved proposal and the course requirements, and has written many program-analysis papers in the ACM format.

### Review Focus *
Whether each required section (Introduction, Background, Methodology, Implementation, Results, Conclusion) is present and does its job; which proposal deliverables and success metrics (slides 4 and 5) are claimed as delivered or not delivered, and whether that accounting is complete; and whether the report fits about 5 pages of body in ACM sigconf, with the appendices holding only supporting material. Throughout, whether a compilers reader can see the compiler contribution (analysis, dependences, lowering) apart from the agent-system setting, and whether every claim made to the grader has a measured number behind it. Statistical adequacy and soundness details are left to other seats.

---

## Overall Assessment *

### Recommendation *
- [ ] **Accept**
- [x] **Minor Revision**
- [ ] **Major Revision**
- [ ] **Reject**

### Confidence Score *
4. Course requirements, the proposal, the ACM format and the compiler content are my core area. I checked the manuscript's numbers against `experiments/final_eval/results/*.md`, `project_docs/FINAL_EVALUATION.md`, the test files and `git diff c62f8b4` of the mechanical back end. I did not re-run any experiment.

### Summary Assessment *
The report extends Sigil's deterministic back end with static effect inference over Python ASTs, shell strings and built-in tools (unknown code becomes top). It merges carry RAW/WAR/WAW dependences with effect conflicts, adds a runtime alias guard, and lowers contiguous independent stages to Jac `flow`/`wait`. Against upstream commit `c62f8b4` and a carries-only ablation, the effect-aware lowering is correct in 310/310 replayed runs, while carries-only is wrong in 81/310. Speedups reach up to 2.79x on model fan-out tasks.

As a course report it fits the brief well. All six required sections are present and do their jobs. The body is about 5.3 sigconf pages, and the appendices hold only a probe table and an artifact list. The compiler contribution sits cleanly in sections 3 and 4, apart from the agent setting. The numbers I spot-checked match the artifacts.

The main weaknesses are in how the work is accounted for and framed, not in the work itself. The "Not delivered" list leaves out a proposal deliverable (idempotence). The abstract and conclusion lead with numbers driven by variants the team built (a stress variant, a labelled mutation, synthetic fan-out skills), and they leave out the result on the one real skill (1.05 to 1.09x replayed, 0.92 to 1.01x live). One absolute claim ("every task is within 0.02x of its ideal") is contradicted by the team's own table. All of these can be fixed in the text with data the team already has, so I recommend Minor Revision.

---

## Strengths *

### S1: Every required section is present and does its job, within the page budget
Introduction (motivation, gap, three contributions), Background (AIS/AG-IR, the lowering, the upstream pass, related work), Methodology (effect domain, dependences, packing), Implementation (files, stage lowering, two bugs, switches and tests), Results (setup, static, probes, whole skills, no-regression, limitations) and Conclusion are all there, in that order. The body ends in the top third of page 6, so it is about 5.3 pages. References and two short appendices follow. Appendix A (the probe table) and Appendix B (artifacts) are purely supporting: section 5.3 already states the probe results in full, so no needed claim lives only in an appendix.
**Evidence Anchor**: `figure: main.pdf pages 1-6 rendered at 80 dpi — section 6 Conclusion ends in the top third of page 6; Appendices A-B follow the references on page 6`

### S2: The compiler contribution is separated cleanly from the agent setting
Section 3 is a self-contained analysis: an effect domain (kind, mode, target, plus `pure` and top), Python and shell transfer rules with "sound by refusal" fallbacks, a dependence test stated as Bernstein's conditions over carries and resources, and a packing rule. Section 4 is the lowering: the whole sequential body moves into `_stg_<id>`, plus a guarded head (Listing 1) and a judgment-free constraint ("no model call is added to compilation"). A compilers reader can follow analysis, then dependences, then lowering without knowing anything about LLM agents. The late-binding bug in `flow` is a real code-generation lesson and is reported as one.
**Evidence Anchor**: `text: §3.2 "These are Bernstein's conditions applied to carries and to external resources."`

### S3: The baseline and the ablation map directly onto the proposal's metrics
The proposal asked for wall-clock time, a pass rate over 5+ runs against sequential runs under random stage orders, and an ablation of carries only against carries plus effects. The setup provides all three. `upstream` is the real pre-project commit in its own worktree; `carries` is the ablation, defined so that its stages are exactly upstream's advisory stages; launch order is shuffled; every task gets 5 to 20 runs. Record and replay holds the answers and latencies fixed, so an output difference can only be a race and a time difference can only be scheduling. That is the right design for isolating what a compiler change does.
**Evidence Anchor**: `text: §5.1 "A difference in output is therefore a race, and a difference in time comes from scheduling alone."`

### S4: The dependence analysis is scored statically against a pre-registered oracle
Table 1 scores co-staged step pairs against an oracle written before any IR existed: true-conflict pairs together 21/26 (carries) vs 0/26 (effects), independent pairs kept 25 vs 22, ordering constraints broken 3 vs 0. This evaluates the analysis as an analysis, separately from runtime luck, which is what a compilers reader wants. The three lost pairs (S03, from `os.makedirs`) are explained, and so is their cost. I checked the coverage claim (12 stages, 29/103 steps) against `results/static.md`, and it is right.
**Evidence Anchor**: `table: Table 1 — Conflicting pairs together (of 26): upstream 21, carries 21, effects 0`

### S5: Declared effects are verified, and the verification is tested
The report does not trust author declarations. Inferred effects are unioned in, a false `pure` is overridden, and only unreadable code keeps a declaration, marked `unverified`. M1 (all ledger tools falsely declared `pure`) and the strip-all-declarations experiment ("identical stages on all 13 authored IRs") show that inference alone carries the result. This answers the obvious objection to an effect system fed by a model-written front end.
**Evidence Anchor**: `text: §5.2 "With all declarations stripped, effects produces identical stages on all 13 authored IRs."`

### S6: The limitations are concrete, and most numbers match the artifacts
Section 5.6 names contiguous-only packing (with the S06 example), the precision losses, constraints that are not edges, the four pre-registered hazards that were not realized, replay-only latency and the one-input tracer. I checked Tables 2 and 3 against `results/replay.md`, the live runs against `results/live.md` (16 runs, 64 calls), and the test counts against the test files (14, 9, 30 up from 8, 65 up from 60, 60 up from 58). All of them match.
**Evidence Anchor**: `text: §5.6 "Four of the pre-registered hazards were not realized in the IRs (S06, S08, S09 and S10)"`

---

## Weaknesses *

### W1: The "Not delivered" list leaves out a proposal deliverable (idempotence), and step 5's tracer covers only part of what it claims
**Problem**: Proposal slide 5, deliverable 1, promises "an effects field per tool (paths read/written, subprocess, network, env, idempotence; unknown = top)". The report's only "Not delivered" item is the data-parallel map. Idempotence appears nowhere in the manuscript: not in the effect domain (§3.1), not in the contributions and not in the limitations. The project's own log records it as not done ("Idempotence is not inferred", PROJECT_LOG.md status tables). Second, proposal step 5 says "Check static effects against the tracer". The tracer ran on the 83 Python bodies only. Shell inference, a headline part of contribution 1, is checked only by the two probes p15 and p16, and the report does not say so. Third, "detected but not lowered" credits the detection to this project without saying so outright, but the map-candidate detection already exists in upstream `c62f8b4` (`concurrency.jac`, "item-parallel map candidate").
**Evidence Anchor**: `text: §5.6 "Not delivered. The data-parallel map from the proposal is detected but not lowered."`
**Why it matters**: The grader checks deliverables line by line against slides 4 and 5. A dropped deliverable that is not disclosed costs more credibility than one that is disclosed, and it casts doubt on the rest of the accounting, which is otherwise accurate.
**Suggestion**: Expand the "Not delivered" bullet to: (a) idempotence is not inferred (the grammar has no producer); (b) the data-parallel map is not lowered, and its detection is upstream's; (c) the tracer validates Python inference only, and shell inference is checked by probes p15 and p16 only. Also state that "subprocess" is covered by reading shell strings, with `proc:exec` as top, and not as a separate effect kind. One sentence each is enough.
**Severity**: Major
**Confidence**: 5 — core expertise: grading against the approved proposal; verified in the proposal PDF, the manuscript, PROJECT_LOG.md and `git show c62f8b4:src/compiler/mechanical/concurrency.jac`

### W2: The headline numbers rest on variants the team built, and the real-skill result is missing from the abstract and conclusion
**Problem**: The abstract's 81/310 includes 40 wrong runs from S05s, a stress variant with injected 50 ms sleeps. The conclusion calls the 41/100 subset "the naturally conflicting tasks", but 40 of those 100 runs are M1, a labelled mutation (false `pure` declarations, which carries-only ignores anyway, so for carries M1 is effectively S05 again). The truly natural conflicts (S05 and S07, tasks #1 and #2) give 28 wrong runs out of 60. The 1.44x and 2.79x speedups come from synthetic fan-out skills (S01, S02) designed to have parallel model calls. On the only real skill, hipaa, the gain is 1.05 to 1.09x replayed and 0.92x / 1.01x live, which is inside the run-to-run noise. The body reports all of this honestly (§5.4, live runs). The abstract and conclusion mention none of it.
**Evidence Anchor**: `text: §6 "and in 41 of 100 runs of the naturally conflicting tasks"`
**Why it matters**: The proposal's stated motivation is latency on real skills ("latency is the open gap"). A grader who reads only the abstract and conclusion will overestimate both how often the hazard occurs naturally and how much real skills gain. Every claim to the grader should carry its number, and here the decisive number (the real skill) is left out of the claims that matter most.
**Suggestion**: In the abstract and conclusion, (a) give the unstressed, unmutated figure alongside 81/310 (for example, "28 of 60 runs on the naturally conflicting S05 and S07 tasks; 81/310 including a labelled mutation and a stress variant"); (b) relabel the 41/100 as "unstressed" rather than "naturally"; (c) add one clause: "on the real hipaa skill the gain is 5 to 9% in replay and within noise live, because one long drafting call dominates its critical path." This changes no data, and it makes the contribution easier to defend.
**Severity**: Major
**Confidence**: 4 — core expertise: evaluation framing in program-analysis papers; numbers recomputed from `results/replay.md` and `results/live.md`

### W3: "Every task is within 0.02x of its ideal speedup" is contradicted by the team's own table
**Problem**: The abstract, §5.4 ("Near ideal") and the conclusion state this for every task. In `results/replay.md`, S09 #0 runs at 0.95x against an ideal of 1.08x, S09 #1 at 1.06x against 1.09x, and M1 #1 at 0.97x against 1.00x. S05s has no ideal at all. The claim holds for the model-stage tasks only. The same section also says code-only tasks run at 0.95 to 1.06x, which contradicts the claim within the paper itself. Separately, "ideal" is defined against the analysis's own stages, so this metric measures runtime overhead only. It cannot show the parallelism lost to contiguous packing, which is the limitation the report itself puts first (S06).
**Evidence Anchor**: `text: Abstract "every task is within 0.02× of its ideal speedup"`
**Why it matters**: The claim is absolute, it is in the abstract, and it is false as stated. That invites a grader to doubt claims that are actually right.
**Suggestion**: Scope it: "every task with a model call in a stage is within 0.02x of its ideal". Optionally, add a second ideal computed from the critical path of the full dependence DAG (no contiguity restriction), at least for S06, to put a number on what list scheduling would recover.
**Severity**: Minor
**Confidence**: 5 — directly checked against `experiments/final_eval/results/replay.md`

### W4: The report never maps its results onto the proposal's 5 steps, 3 deliverables and 3 metrics
**Problem**: The proposal is cited once, for Figure 1 ("after the project proposal, slide 2"), and once in "Not delivered". There is no place where a grader can see step 1 to 5 and deliverable 1 to 3, each with a status and its evidence. The content exists, but it is spread across §1, §3, §4 and §5.
**Evidence Anchor**: `absence: §1 contributions, §5.6 Limitations, §6 Conclusion, Appendices A-B — expected a proposal-vs-delivered mapping (steps 1-5, deliverables 1-3, metrics); checked whole manuscript text for "proposal", "step", "deliverable"`
**Why it matters**: The course grades against the approved proposal. Without a mapping, the grader has to rebuild it, and partial items such as W1 are easy to miss in both directions.
**Suggestion**: Add a compact 3-column table (proposal item, status, evidence and number), either in §5.6 or as Appendix C. The table at the end of this review could be used as a starting point.
**Severity**: Minor
**Confidence**: 5 — course requirement

### W5: The core analysis is given in bulleted prose rather than as a formal predicate and algorithm
**Problem**: The conflict test (§3.2) and stage packing (§3.3) are given only in words, and roughly 20 bullet lists break up the body. "Closes the open stage when the next step has a transitive edge to any member" leaves it open whether the transitivity runs through steps outside the stage. The effect domain is listed, but its ordering (top, `*` targets, `pure`) is not stated, so "sound by refusal" has no precise referent.
**Evidence Anchor**: `text: §3.3 "it closes the open stage when the next step has a transitive edge to any member"`
**Why it matters**: For a compilers audience, a one-line conflict predicate and an 8-line packing algorithm are the clearest statement of the contribution, and they are what a grader would check the implementation against. Turning the bullets into prose and an algorithm box would also free space for W2 to W4.
**Suggestion**: Add a displayed equation, for example conflict(e1, e2) ⇔ kind(e1) = kind(e2) ∧ (write ∈ {mode(e1), mode(e2)}) ∧ mayAlias(t1, t2), with mayAlias(t1, t2) ⇔ t1 = t2 ∨ * ∈ {t1, t2} and top conflicting with everything. Add a short `algorithm` float for packing that says which closure is meant. Fold the bullet lists in §2 to §4 into running prose.
**Severity**: Minor
**Confidence**: 4 — core expertise: presentation of program analyses

### W6: Workload counts do not add up
**Problem**: Table 1's caption and §5.2 say 18 IRs. The workload paragraph lists 17: S01 to S11, H00, H00r, R_grep, R_wp, M1 and S05s. The 18th (R_contact, or R_csv in `results/static.md`, whose `jac check` column shows "·") is never named in Setup. "13 authored IRs" silently counts M1, a mutation, as authored.
**Evidence Anchor**: `text: Table 1 caption "against the pre-registered oracle (18 IRs)"`
**Why it matters**: The reader cannot rebuild the population behind "72 modules (18 x 4)" or the oracle totals.
**Suggestion**: List all 18 IRs once in Setup, saying which are scored against the oracle, which are replayed (17), and why R_contact is compiled but not replayed. Write "12 authored IRs plus the M1 mutation".
**Severity**: Minor
**Confidence**: 4 — checked against `results/static.md` and `results/replay.md`

### W7: The setup says the IR authors were told nothing about effects analysis, but their instruction invites effect declarations
**Problem**: This project changed `author_direct.jac` (in `git diff c62f8b4`) so that the authoring instruction now reads "Optionally declare `effects: [...]` ... so concurrency analysis knows which side-effects are disjoint". `FINAL_EVALUATION.md` also says every author declared effects because "the direct prompt allows it". The manuscript says the opposite.
**Evidence Anchor**: `text: §5.1 "Authors were told nothing about effects analysis or hazards, and no IR was edited by hand."`
**Why it matters**: This is a factual misstatement of the setup. The core result survives it, because the strip-declarations experiment shows identical stages, but a grader who finds the prompt diff will distrust the rest of the setup section.
**Suggestion**: Write: "Authors used Sigil's direct instruction as extended in this project to allow optional `effects:` declarations. They were told nothing about the hazards or the oracle. Stripping all declarations leaves the stages unchanged (§5.2)."
**Severity**: Minor
**Confidence**: 4 — verified in `git diff c62f8b4 HEAD -- src/compiler/ai/author_direct.jac` and FINAL_EVALUATION.md §2

### W8: Test counts in §4 and §5.5 look contradictory without an explanation
**Problem**: §4 says 65 compiler tests and 60 lowering-suite tests. §5.5 says 161 and 221. The difference is that importing a module also runs the annexes of what it imports, but the report never says so.
**Evidence Anchor**: `text: §4 "65 for the compiler (up from 60)"`
**Why it matters**: To a grader this reads as a numerical inconsistency.
**Suggestion**: Add one clause in §5.5: "counts include the annexes of imported modules (`concurrency`, `effects`), so they exceed the per-file counts in §4."
**Severity**: Minor
**Confidence**: 5 — test files counted directly

### W9: The population behind the geometric mean is not stated
**Problem**: "1.44x over tasks with a model call inside a stage" gives no n and no list. The 12 tasks shown in Table 3 have a geometric mean of 1.53x. The 1.44x evidently also includes tasks with a model stage but no gain (by the definition in `make_tables.py`, which appears to include S06 at 1.00x).
**Evidence Anchor**: `text: §5.4 "effects reaches 1.44× over tasks with a model call inside a stage"`
**Why it matters**: A grader who checks the geometric mean against Table 3 gets a different number.
**Suggestion**: State n and the tasks included, for example "(n = 14: Table 3 plus S06 #0 and #1 at 1.00x)", after checking the actual set.
**Severity**: Minor
**Confidence**: 3 — population reconstructed from the script's predicate, not confirmed task by task

### W10: The front-end cost paragraph is agent-system material in the Results section
**Problem**: "Front-end cost" compares a Claude Code subagent's tokens (60 to 79k) with raise2's 2.29M on hipaa. These are different pipelines, models and gate/repair loops, and nothing in it bears on the compiler contribution. It takes about 8 lines of Results that W2 to W4 need.
**Evidence Anchor**: `text: §5.4 "Generating AG-IR is therefore cheap enough to study lowering on many skills."`
**Why it matters**: It blurs the compiler and agent boundary that the rest of the report keeps clean, and it spends body space.
**Suggestion**: Keep one sentence in Setup (why IRs were authored by a subagent) and move the token comparison to Appendix B.
**Severity**: Minor
**Confidence**: 4 — core expertise: course scope

---

## Detailed Comments *

### Title & Abstract
- The title is accurate and specific. The subtitle correctly identifies the course and group.
- The abstract has the right structure (setting, gap, method, results), but see W2 and W3: it should carry the natural-only race number and the real-skill speedup, and it should scope the "within 0.02x" claim.

### Introduction
- The motivation is crisp, and the G6_PAR "advisory only" gap is exactly the right hook for a compilers audience. Figure 1 restates proposal slide 2 effectively.
- The contributions are stated with section pointers. Contribution 3 should name the undelivered items (W1) or point to them.

### Literature Review / Theoretical Framework
- A compact related-work paragraph (Bernstein, Lucassen and Gifford, DPJ, LLMCompiler) is appropriate for the length. It positions the work correctly: the graph is explicit, the tools are opaque, and effects are recovered from code and verified rather than trusted. Coverage depth is left to other seats.

### Methodology / Research Design
- The effect domain and transfer rules are clear, and their scope is honest. The "declared effects are checked" paragraph is a real design point. Formalization: see W5.
- The runtime alias guard is a nice hybrid static/dynamic design and should be stated as such in the contributions.

### Results / Findings
- The four-configuration design, the oracle scoring and record/replay are the strongest part of the report (S3, S4).
- Tables 1 to 3 match the artifacts. Table 1's `upstream` column duplicates `carries` by construction. It could become a footnote to save width, but this is optional.
- The probes in §5.3 are summarized in the body with their numbers, so Appendix A is genuinely supporting.

### Discussion
- §5.6 doubles as the discussion. It is candid about contiguity, precision and the workload. Add the items from W1.

### Conclusion
- It restates the results accurately, apart from the "naturally conflicting" label (W2) and the "within 0.02x of ideal" scope (W3). The next steps follow from the limitations.

### References
- 9 references, ACM-Reference-Format, all relevant. Adequate for a course report.

---

## Proposal-vs-delivered

| Proposal item (slides 4–5) | Report's claim | My reading of the evidence |
|---|---|---|
| Step 1 / Deliverable 1: infer effects (paths read/written, subprocess, network, env; unknown = top) | Delivered (§3.1, §4) | **Delivered.** Python AST, shell table and built-ins. Subprocess is handled by reading shell strings, with `proc:exec` as top. |
| Deliverable 1: idempotence | Not mentioned | **Not delivered, and not disclosed** (W1). |
| Step 2 / Deliverable 2: carries + read/write conflicts → one dependence graph | Delivered (§3.2) | **Delivered, and exceeded:** WAR/WAW carry edges and a runtime alias guard (20 guard decisions in replay, all correct). |
| Step 3: schedule into stages | Delivered (§3.3) | **Delivered, contiguous only.** 12 stages, 29/103 steps. Non-contiguous packing is disclosed as a limitation. |
| Step 4 / Deliverable 3a: `flow`/`wait` per stage | Delivered (§4, Listing 1) | **Delivered.** 72/72 modules pass `jac check`. |
| Step 4 / Deliverable 3b: parallel map for data-parallel candidates | Not delivered (§5.6) | **Not delivered, disclosed.** The detection credited to the project is upstream's (W1). |
| Step 5: check static effects against the tracer | Delivered (§5.2) | **Partial.** 0/83 missed effects on Python bodies. Shell inference is not traced, only probed (p15, p16). |
| Metric: wall-clock speed | Delivered | **Delivered.** Replay and live. Up to 2.79x on synthetic fan-out; 1.05 to 1.09x on the real skill (W2). |
| Metric: correctness over 5+ runs vs sequential, random stage orders | Delivered | **Delivered.** 5 to 20 shuffled runs per task. effects 310/310. |
| Metric: ablation, carries vs carries + effects | Delivered | **Delivered.** carries 229/310, effects 310/310. Table 1: 21/26 vs 0/26 conflicting pairs co-staged. |

---

## Questions for Authors *

1. Which exact tasks make up the 1.44x geometric-mean population, and what is its n? Does it include S06 or R_wp at 1.00x?
2. Was the authoring instruction given to the blind subagents upstream's `author_direct` or this project's extended version (which invites `effects:` declarations)? If it was the extended one, why does §5.1 say the authors were told nothing about effects analysis?
3. Is anything in the tree an idempotence effect (produced or consumed), or should it be listed as not delivered?
4. For S06, what speedup would a schedule over the full dependence DAG (no contiguity restriction) predict? That number would show the value of the next step you propose.

---

## Minor Issues

### Language / Grammar
- §2 "Lowering": "\texttt{by llm()}" renders as "by llm()". Check that this matches Jac's actual spelling (`by llm()` vs `by llm`).
- Section 4, "Two bugs we hit": the heading is informal for ACM style. Consider "Lowering pitfalls".

### Citation Format
- The Sigil repository reference [9] names a specific commit, which is good. The arXiv reference [3] appears with both "arXiv:2607.27309v3" and "arXiv:2607.27309 [cs.SE]". Deduplicate.

### Figures and Tables
- Table 3 merges S07 #0 to #2 into ranges. Since S07 #1 and #2 are the tasks where carries fails, consider listing them separately, to show that effects keeps the speed on exactly the tasks where carries races.
- Appendix A's table has no caption or number. Add `\caption`.

### Layout
- About 20 itemize environments in about 5 pages make the body read like slides. Converting them to prose (W5) would recover roughly a third of a column.

---

## Criterion-Bound Judgements *

Calibration status: `NOT_CALIBRATED`

| Dimension | Criterion source | Judgement | Evidence anchor(s) | Rationale | Uncertainty / scope limit | Decision bearing? |
|---|---|---|---|---|---|---|
| Originality | course rubric: non-trivial compiler extension beyond the proposal baseline | MEETS | §3, §4 | Effect inference with declared-vs-code checking and a runtime alias guard, lowered in a real back end, goes beyond "turn on advisory stages". | Novelty against the effect-system literature is not assessed (other seats). | No |
| Methodological Rigor | proposal slide 5 metrics | MEETS | §5.1, Table 1 | Real upstream baseline, an ablation, record/replay, a pre-registered oracle and a tracer. | Statistics are left to other seats. | No |
| Evidence Sufficiency | "every claim to the grader has a number" | PARTLY_MEETS | W2, W3, W9 | The numbers exist and match the artifacts, but the headline claims mis-scope or omit some of them. | Fixable in text. | Yes (repairable) |
| Argument Coherence | required sections do their jobs | MEETS | S1, S2 | Clear chain from the gap to the analysis, the lowering and the evaluation. | — | No |
| Writing Quality | ACM sigconf, about 5 pp body | MEETS | S1, W5 | Fits the budget. Bullet-heavy style. | — | No |
| Literature Integration | course expectation for a 5-page report | MEETS | §2 Related work | Adequate positioning in a small space. | Depth is for other seats. | No |
| Significance & Impact | proposal motivation (latency on real skills) | PARTLY_MEETS | Table 3, live runs | Large gains on synthetic fan-out, about 5% on the real skill. This is honestly in the body but not in the abstract. | A small real-skill corpus, as acknowledged. | Yes (framing only) |

**Recommendation rationale.** The decision-bearing items are Evidence Sufficiency (W2, W3, W9) and the completeness of the deliverables accounting (W1). Both can be repaired in the text with data already in the artifacts. Nothing requires new experiments. The required structure, the page fit and the visibility of the compiler contribution all meet the course standard. Minor Revision.
