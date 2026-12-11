# Peer Review Report

## Manuscript Information
- **Title**: Parallelizing AG-IR with Effect Inference (CSE 583 Advanced Compilers, Final Project Report, Group 2)
- **Manuscript ID**: main.pdf (6 pages, built 2026-12-10 18:40)
- **Review Date**: 2026-12-10
- **Review Round**: Stage 3, Round 1

---

## Reviewer Information

### Reviewer Role *
Peer Reviewer 4 (Clarity for the intended reader), Reviewer Configuration Card #5

### Reviewer Identity *
A graduate student with intermediate compilers knowledge (data-flow analysis, dependences, basic scheduling). I have read the Sigil paper (arXiv:2607.27309v3) but have never seen Sigil's source code, its AG-IR YAML, Jac, or this project's repository. For this review I read only the Sigil paper and the report PDF, as text and as page images at 80 dpi, plus a 200 dpi crop of Listing 1.

### Review Focus *
Can this reader follow the report without the repository? I checked whether each Sigil or Jac term is defined before or where it is first used, whether the method (effect domain, target resolution, parameter binding, the alias guard) can be restated without code, whether the evaluation setup (configurations, record/replay, correctness, oracle, workload) can be understood, and whether Figure 1, Listing 1, the abstract and §6 let me restate the main claim and its numbers. I cannot judge whether the numbers or the code claims are correct, only whether I can understand them.

---

## Overall Assessment *

### Recommendation *
- [ ] **Accept**
- [x] **Minor Revision**: every fix below is a change to the text, a table or a figure. None needs new data or re-analysis.
- [ ] **Major Revision**
- [ ] **Reject**

### Confidence Score *
4. Clarity for this reader is exactly my seat. I cannot verify any number or code claim.

### Summary Assessment *
The report extends Sigil's deterministic back end with static effect inference. It reads each tool's Python AST, shell string or built-in table entry and produces read/write effects on named targets. It builds dependence edges from carries (RAW/WAR/WAW) and effect conflicts, adds a runtime realpath guard for targets that may alias, and lowers contiguous independent steps to Jac `flow`/`wait`. In record/replay with random launch orders, the effect-aware lowering is correct in 310 of 310 runs, while lowering the carries-only stages fails 81 of 310. It reaches a 1.44x geometric-mean speedup on tasks with model calls inside stages.

The writing is clearly above average. The motivation (Figure 1 and "Carries track the data a step passes on, not the world it changes") lands in one reading, the four configurations are crisply defined, and "correct" is defined operationally (byte-equal output). I could restate the main result after one pass.

Three places weaken how well I can restate the soundness and evaluation claims. First, the abstract says unreadable code is treated as touching everything, but §3.1 keeps an author's declaration for unreadable code. Second, I cannot fully state when the alias guard fires, because "concrete" is undefined and "may alias" is used in a non-standard sense. Third, the workload cannot be reconstructed: I count 17 IRs where the report says 18, "13 authored IRs" is never identified, and the 33 tasks are never listed. Several Jac and repository terms (walker, spawn, `G6_PAR`, `raise2`, YAML keys) are also undefined. Minor Revision: all are text fixes.

---

## Strengths *

### S1: The motivating gap is stated precisely and illustrated well
The report explains in one sentence why carries-only stages are unsafe, and Figure 1 makes it concrete with two steps that share no carry but both write `output.json`. Before §3 I already knew what problem was being solved and why upstream's advice is unsafe.
**Evidence Anchor**: `text: §1 p.1 "Carries track the data a step passes on, not the world it changes."`

### S2: The AIS/AG-IR background matches the Sigil paper exactly
§2 reproduces the paper's instruction tuple ⟨o, R, W, θ⟩, the four opcode groups, and the program tuple ⟨I, E, C, K, B, P⟩ with "carries" defined, and it adds the one fact the paper omits: Jac's `flow` returns a future and `wait` joins it. Coming from the paper, I met no notational friction here.
**Evidence Anchor**: `text: §2 p.2 "Jac's flow starts an expression on a thread pool and returns a future, and wait joins it."`

### S3: The four configurations isolate one variable each
upstream, seq, carries and effects are defined in one bullet list. The carries configuration is explicitly tied to "what acting on upstream's advice would do", so the 81-of-310 contrast reads as a controlled ablation rather than a straw man.
**Evidence Anchor**: `text: §5.1 p.3 "Its stages are exactly upstream's advisory stages, so it shows what acting on upstream's advice would do."`

### S4: Correctness and record/replay are defined operationally
The report tells me what "correct" means (byte-equal report and files) and why replay isolates races ("A difference in output is therefore a race, and a difference in time comes from scheduling alone"). I could explain the experimental logic to a classmate without the repository.
**Evidence Anchor**: `text: §5.1 p.4 "A run is correct when its report and every file it wrote are byte-equal to the first upstream replay."`

### S5: "Sound by refusal" is defined in place with a concrete list
The refusal cases (dynamic code, unknown imports, unseen names, unknown methods on parameters, and the unhandled shell constructs) are enumerated where the term is introduced. For a compilers reader this is the right level of detail.
**Evidence Anchor**: `text: §3.1 p.2 "The pass is sound by refusal: it answers "unknown" for any of the following"`

### S6: The two implementation bugs are explained as transferable lessons
The late-binding bug in `flow` (the classic closure-capture problem) and the shuffled-fallback bug are each described in two or three sentences with the symptom and the fix. I understood them with no Jac background, and Listing 1's `if _k == 0 / elif _k == 1` shape becomes motivated in hindsight.
**Evidence Anchor**: `text: §4 p.3 "A head of the form [flow f() for f in fns] sometimes ran the last step twice and another not at all."`

### S7: Limitations are specific and tied to named tasks
§5.6 says which pre-registered hazards were not realized (S06, S08, S09, S10) and that the measured races come only from S05, S07 and their variants. That helped me calibrate how far the headline generalizes.
**Evidence Anchor**: `text: §5.6 p.5 "So the measured races come from S05 and S07 and their labelled variants."`

---

## Weaknesses *

### W1: The soundness rule for unreadable code is stated two incompatible ways
**Problem**: The abstract and the conclusion say that code the analysis cannot read is treated as top ("touching everything"). §3.1 then says that when the code cannot be read, an author's declaration is kept (marked unverified) and trusted, "as for third-party libraries". So unreadable code is top only if nobody declared its effects. As a reader I cannot tell which rule governed S09 ("an unmodelled library"), the PyYAML tool, or H00r. The guard firing at run time on S09 (§5.4) suggests S09 used a trusted declaration with concrete targets, which is the opposite of the abstract's rule.
**Evidence Anchor**: `text: §3.1 p.2 "Only when the code cannot be read is the declaration kept, marked unverified. This is the one place where we must trust the author"`
**Why it matters**: Soundness is the central claim ("correct in all 310 of its runs"). A reader restating the work from the abstract would state a stronger guarantee than the method provides.
**Suggestion**: In the abstract and §6, qualify the claim (for example, "treats code it cannot read as touching everything unless the author declares its effects, which are then trusted"). In §5.1 or §5.4, say which IRs or tools rely on unverified declarations; S09 at least.
**Severity**: Major
**Confidence**: 4 (core of my seat: internal consistency of the text)

### W2: When the runtime alias guard fires cannot be fully restated
**Problem**: §3.2 defines an effect conflict as targets that "may alias (equal, or either is ∗)". The next paragraph then says that "distinct names may still hold one path at run time", so differing "concrete" targets become a guard pair. For a compilers reader, "may alias" normally includes distinct names that might point to the same object, which is exactly the guard case. The static definition is really "must-alias or unknown". "Concrete" is never defined. I could not answer these questions:
- Are two different string literals (`a.json`, `b.json`) guarded or treated as independent?
- Is a literal paired with a carry-bound parameter guarded?
- Do guards exist for `net` and `env`, or only for `fs` and carries?
- If one pair in a three-step stage is guarded and aliases, does the whole stage fall back to sequential order?

The appendix probes p10 and p15 suggest that disjoint literal shell files are also guarded, but I had to infer that.
**Evidence Anchor**: `text: §3.2 p.3 "Effects of the same kind with concrete but different targets, at least one a write, are therefore not treated as an edge; they become a guard pair."`
**Why it matters**: Focus question 2 asks when the alias guard fires. The guard is the second half of the soundness argument, so a reader who cannot state its trigger cannot restate why the lowering is safe.
**Suggestion**: Replace "may alias" in item (2) with "must alias or unknown". Then add a three-row decision table: same target or ∗ gives an edge; different concrete targets give a guard pair; different kinds give nothing. Define "concrete" (a literal, or a parameter bound to a carry or literal). State which kinds get guards and that one aliased pair serializes the whole stage.
**Severity**: Major
**Confidence**: 4 (core of my seat; I know the may/must alias distinction well)

### W3: The workload cannot be reconstructed from the report
**Problem**:
- **IR count.** §5.1 lists 11 synthetic skills plus H00 (12) and "five further IRs" (H00r, R_grep, R_wp, M1, S05s), which makes 17. Table 1, §5.2 ("72 lowered modules (18 IRs × 4 configurations)") and §1 all say 18.
- **Authored IRs.** §5.2 refers to "13 authored IRs" but §5.1 says 12 IRs were written by the Claude Code subagent, and the 13th is never identified.
- **Tasks.** The 33 tasks are never listed or defined. I inferred that a "task" is one input to an IR, as in the Sigil paper's "three tasks per skill", from labels like "S05 #1". Only about 20 tasks appear in Tables 2 and 3.
- **Oracles.** The oracle "lists the step pairs that truly conflict" but was written "before any IR existed", and the report never says how skill-level pairs were mapped onto IR step IDs.
- **Opaque IRs.** R_grep and R_wp are described only as "two IRs from the repository".
- **Geometric-mean set.** I cannot tell which tasks make up the "tasks with a model call inside a stage" behind the 1.44x figure.
**Evidence Anchor**: `text: §5.2 p.4 "All 72 lowered modules (18 IRs × 4 configurations) pass jac check."`
**Why it matters**: Focus question 3 asks whether the evaluation can be understood without the repository. Every headline denominator (310 runs, 33 tasks, 18 IRs, 26/30 oracle pairs) depends on a workload I cannot list. The 17-vs-18 mismatch also makes me doubt the counts, even though I cannot check them.
**Suggestion**: Add a workload table (it fits in Appendix A beside the probes) with one row per IR. Columns: origin (synthetic, real, Sigil front end, repository, mutation, stress), the pattern it tests, step count, number of tasks, runs per configuration, whether its hazard was realized, and whether it is in the model-stage geometric mean. Reconcile 17 vs 18, identify the 13 "authored" IRs, and add one sentence on how oracle pairs were mapped to IR steps.
**Severity**: Major
**Confidence**: 4 (I can count, but I cannot check which number is right)

### W4: The Jac execution model that stage lowering depends on is never explained
**Problem**: §2 says that executable instructions become "code inside walker abilities" and carries become "typed walker state", and it stops there. Later text depends on walker semantics:
- §3.3 excludes steps with "walker control" and "nested spawn".
- §4 says that "later members are marked done, so the walker skips them when it reaches them in order".
- §5.5 reports "a 20-run probe of nested walker spawns".

The Sigil paper's Table 3 mentions walkers, abilities, `visit`, `spawn` and `disengage` but never defines them. A reader without Jac cannot tell why a step with a `visit` or early return cannot move into a method, where the stage head is placed, or why walker state is safe to touch from pool threads.
**Evidence Anchor**: `absence: §2 Lowering (p.2) — expected a definition of walker, ability, visit/disengage and spawn; checked §2, §3.3, §4, Listing 1, and the Sigil paper §3.4 and Table 3`
**Why it matters**: §3.3's eligibility test and §4's lowering are the core of the "safe to lower" contribution, and both are phrased in these terms.
**Suggestion**: Add three sentences to §2. For example: "A Jac walker traverses the graph of step nodes in authored order; at each node it runs that node's ability (a method). `visit` moves it to the next node, `disengage` stops it, and `spawn` starts a nested walker. A stage's head runs at its first member's node." Then rephrase "walker control" in §3.3 as "`visit`, `disengage` or early `return`".
**Severity**: Minor
**Confidence**: 5 (I am exactly the reader without Jac)

### W5: AG-IR concrete syntax is never shown, yet YAML keys are used as prose
**Problem**:
- **Keys used as words.** The report uses `command:`, `effects:`, `constraints:` and `require_before` as if the reader had seen AG-IR YAML. This produces sentences like "either a Python body or a shell command:." and "The pass does not read constraints:.". The Sigil paper shows AG-IR only as math (⟨I, E, C, K, B, P⟩), never as YAML.
- **Origin of `effects:` unclear.** The reader cannot tell whether the `effects:` field and its "grammar" already existed upstream or were added by this project. That matters for which half of "Declared effects are checked" is new.
- **`require_before` undefined.** It first appears in Table 1 and is only defined by usage in §5.2.
**Evidence Anchor**: `text: §3.1 p.2 "This matches the AG-IR effects: grammar, so declared and inferred effects can be compared."`
**Why it matters**: A small piece of the IR would anchor every later reference (declarations, `require_before`, parameter binding) and would let Listing 1's `a_path`/`b_path` be traced back to a carry.
**Suggestion**: Add a 6–8 line AG-IR fragment in §2. It should show two steps with `reads`/`writes` carries, one tool binding with a Python body and an `effects:` declaration, and one `require_before` constraint. Say whether `effects:` and `constraints:` are upstream fields or additions of this project.
**Severity**: Minor
**Confidence**: 4

### W6: Repository identifiers are used as if they explained something
**Problem**:
- **`G6_PAR`.** It is introduced in §1 as Sigil's "missed parallelism" note, but in the Sigil paper's Table 2, G6 is "Binding and control-flow validity". A paper reader is left wondering whether parallelism advice is part of that check.
- **Other identifiers.** These never explain anything: `extract_concurrency`; `raise2` and the "direct front end" (neither appears in the paper); the commit hash `c62f8b4`, used as the name of the baseline; the file names with line counts; `_ilp_same` (never explained); the `ilp` prefix (never expanded); and the environment switches.
- **§4 lowering details.** The step body is said to include "fence stripping, the empty-answer retry and the bound tool call with its real destination". None of these three is defined.
- **Test counts.** §4 says the "lowering regression suite" has 60 tests and the compiler 65, while §5.5 says 221 and 161. A reader cannot reconcile them without knowing how the repository counts imported annex tests.
**Evidence Anchor**: `text: §1 p.1 "These stages become advisory notes (G6_PAR "missed parallelism") and are never lowered"`
**Why it matters**: Each of these is a small stumble, but together they make §4–§5 read like project notes. The `G6_PAR` clash also gives a wrong impression to exactly the reader who knows the paper.
**Suggestion**:
- Call `G6_PAR` "Sigil's validation pass emits an advisory 'missed parallelism' note", and footnote the identifier if needed.
- Replace `raise2` with "Sigil's default (paper) front end" and `c62f8b4` with "unmodified Sigil v0.7.16".
- Move file names, line counts and switch names to Appendix B.
- Gloss the three body details in one clause (for example, "post-processing of model output and retries"), or drop them.
- Explain or remove `_ilp_same`.
- State why the §4 and §5.5 test counts differ.
**Severity**: Minor
**Confidence**: 5

### W7: "Ideal speedup" in the abstract and conclusion reads as optimal
**Problem**: The abstract and §6 say that every task is within 0.02x of its "ideal speedup". Only §5.4 reveals that "ideal" is the sum of step times divided by the critical path through effects' own stages. That is a bound given the chosen staging, not the parallelism available in the dependence DAG. §5.6 admits that contiguous packing misses available parallelism (S06). A compilers reader of the abstract will read "ideal" as the DAG critical-path bound and overestimate the result.
**Evidence Anchor**: `text: Abstract p.1 "every task is within 0.02× of its ideal speedup."`
**Why it matters**: It is a headline number. As written it supports "the stage machinery adds no overhead" (the §5.4 reading), not "the schedule is near-optimal".
**Suggestion**: In the abstract and §6, write "within 0.02x of the speedup its stages allow (the stage machinery adds no measurable overhead)".
**Severity**: Minor
**Confidence**: 4

### W8: The effect domain leaves several targets and the top encoding unexplained
**Problem**:
- **Top encoding.** Top is "written proc:exec", but `proc` is not one of the four listed kinds (fs, net, env, carry).
- **Targets and modes per kind.** The report never says what the target is for `net` (host? always ∗?), for `env` (the variable name?) or for `carry`. It also never says what a network "read" versus "write" means, so I cannot say whether two HTTP calls conflict.
- **`open` modes.** "`open` with a constant or parameter mode" does not say what mode is assumed when the mode is a parameter.
- **Built-in contradiction.** Built-ins take their effects "from Sigil's tool table", yet §5.2 reports `write_file` as top six times and counts it among the "83 Python tool bodies". Is it a Python body or a table entry, and why is a table entry top?
**Evidence Anchor**: `text: §3.1 p.2 "Two special effects complete the domain: pure, which conflicts with nothing, and top, written proc:exec, which conflicts with everything."`
**Why it matters**: Focus question 2 asks whether the effect domain can be followed. Each item is small, but I cannot write the conflict relation down completely.
**Suggestion**: Add a compact table: kind | target | what read and write mean | example source construct. Explain that top is encoded as `proc:exec` because spawning a process may do anything. Say that `write_file` is top because its path is chosen at run time (if that is the reason), and say whether it belongs among the 83 traced bodies.
**Severity**: Minor
**Confidence**: 4

### W9: "Naturally conflicting tasks" counts the M1 mutation
**Problem**: §5.1 defines M1 as "a labelled mutation" of S05 with false pure declarations. Because carries ignores effects, M1 under carries is S05 again. Yet §5.4 counts "two each of S05, M1 and S07" in the 41-of-100 figure, and §6 calls these "the naturally conflicting tasks". Restating the conclusion, I would say "six natural tasks", when really there are four natural tasks and two that duplicate S05 for carries.
**Evidence Anchor**: `text: §6 p.6 "and in 41 of 100 runs of the naturally conflicting tasks."`
**Why it matters**: It is a conclusion-level number whose description contradicts the report's own labelling.
**Suggestion**: Either drop "naturally", or report S05+S07 alone (by my arithmetic from Table 2, 8+7+7+6 = 28 of 60) and note that M1 tests the declared-versus-code check in effects, not carries.
**Severity**: Minor
**Confidence**: 4

### W10: Small inconsistencies in definitions of the evaluation setup
**Problem**:
- **Reference run.** §5.1 defines correct as byte-equal to "the first upstream replay", while Appendix A says "byte-equal to the first seq run".
- **WAR/WAW in carries.** §3.2 says the new carry edges add WAR/WAW and that "upstream tracks only RAW". It is never stated whether the carries ablation keeps WAR/WAW. If it does, its stages need not equal upstream's RAW-only stages, and Table 1's "Upstream's advisory stages equal carries" becomes an empirical coincidence. Probe p11 ("carry WAR") shows carries at 5/5 with no "serialized" note, which leaves the question open.
- **"The authors".** In §5.2 ("The authors added 17 require_before constraints"), "the authors" means the Claude Code IR authors, not the paper's authors.
- **H00.** H00 is called "the real 9 KB hipaa-compliance skill" when it is an IR of that skill.
- **"Hazard tasks".** §5.1 uses this term without defining it.
**Evidence Anchor**: `text: Appendix A p.6 ""Correct" means byte-equal to the first seq run."`
**Why it matters**: Each is a small trip, but together they make the setup harder to restate exactly.
**Suggestion**: Use one reference run throughout. State explicitly whether the carries configuration includes WAR/WAW edges. Write "the IR authors". Write "H00, an IR of the real 9 KB hipaa-compliance skill". Define hazard tasks as "tasks whose oracle lists a true conflict".
**Severity**: Minor
**Confidence**: 4

### W11: Figure 1 and Listing 1 each need a small addition to stand alone
**Problem**:
- **Figure 1** explains the motivation on its own. However:
  - it does not show where `fs:write(output.json)` comes from (inferred from tool code, the contribution);
  - it does not show what happens to a stage (the guard and flow/wait);
  - its caption cites "the project proposal, slide 2", which the reader cannot see.
- **Listing 1** gets the idea across (check distinctness, launch in shuffled order with `flow`, join with `wait`, else run in order), but at 80 dpi it is small, and three details confuse:
  - `a_path`/`b_path` are never connected to carries or parameters;
  - the `else` branch loops `for _k in [0, 1]` but shows only `_stg_write_a`;
  - the `except Exception as _e { ... }` elides what happens when one member fails. Sequential code would stop at the first failure, but here the other member has already run. Is that a semantic difference?
**Evidence Anchor**: `figure: Listing 1 p.3, the else branch and the elided except body`
**Why it matters**: Focus question 4 asks whether the figure and listing carry the idea on their own. They nearly do.
**Suggestion**:
- In Figure 1, add a one-line tool snippet under B (for example, `json.dump(x, open("output.json","w"))`) with an arrow labelled "inferred", and drop or replace the slide reference.
- In Listing 1, add a comment like `# a_path, b_path: carries bound to each tool's path parameter` and show both calls in the `else` branch.
- In one sentence of §4, state the exception policy (for example, "all members run to completion; the first exception is re-raised after the join").
**Severity**: Minor
**Confidence**: 4

### W12: "Stage" is never defined
**Problem**: "Stage" is the central unit of the paper. It is first used in the abstract and Figure 1 and is only ever defined by implication, through the upstream packer in §2. The Sigil paper does not use the term.
**Evidence Anchor**: `absence: Abstract and §1–§2 — expected an explicit definition of "stage"; checked the abstract, Figure 1, §1, §2, §3.3, and the Sigil paper`
**Why it matters**: A reader can infer the meaning, but one sentence saves a forward search.
**Suggestion**: At first use in §1, add: "a stage is a maximal run of consecutive steps within one chain segment that have no dependence among them and can be launched together".
**Severity**: Minor
**Confidence**: 5

---

## Detailed Comments *

### Title & Abstract
- The title is accurate. The abstract follows the arc problem, gap, method, result, which is good.
- The abstract says "33 tasks replayed 1,240 times" and then "correct in all 310 of its runs". The reader must infer 1,240 = 4 × 310 configurations. Say "310 runs per configuration".
- "Ideal speedup" (W7) and the soundness rule (W1) are the two abstract phrases that need qualifying.

### Introduction
- Well motivated. The paper's adherence numbers are cited correctly, and "Latency is the gap left open" is a crisp framing.
- `extract_concurrency` and `G6_PAR` (W6) are the first repository identifiers, and they arrive in paragraph 2.

### Background / Related Work
- The AIS/AG-IR summary is faithful to the paper (S2). "A tool binding carries the tool's code" uses "carries" as a verb two sentences after it is defined as a technical noun. Use "holds".
- The sentence "The compiled skill runs in its own subprocess, so its scratch graph does not touch Sigil's persistent store" has no stated relevance to parallelization. Either say why it matters (no cross-process races on the graph?) or drop it.
- Related work is short and well chosen (Bernstein, effect systems, DPJ, LLMCompiler) and positions the work clearly.

### Methodology
- §3.1 is readable but incomplete (W8). "Sound by refusal" is good (S5). The declared-effects paragraph contains the W1 exception.
- §3.2: the parameter-binding sentence is understandable on a second read. "Two steps that write "path" through different carries" would be clearer as "two tools that both write their `path` parameter, called with different carries". The alias guard has the W2 gaps.
- §3.3: "A stage keeps only steps whose lowered body can move into a method" followed by "A stage that fails this test runs sequentially" is ambiguous. Are ineligible steps dropped from the stage, or is the whole stage serialized? "Transitive edge" is fine, but with contiguous packing it is unclear when transitivity adds anything over direct edges.

### Implementation
- Mostly repository detail (W6). The two-bugs paragraph is the most useful part (S6).
- The run-in heading "Shuffled fallback." sits mid-paragraph right after "as in Listing 1", and at first I read it as a sentence fragment. Start a new paragraph.

### Results
- §5.1: the configurations (S3) and record/replay (S4) are clear. The workload is not (W3), and the front-end paragraph uses `raise2`, "direct front end", "AG-IR guide" and "golden IRs" without definition.
- §5.2: Table 1 is clear once you know that "of 30" counts all oracle-independent pairs, while the text's "22 of the 25" counts only those that carries grouped. Say so in the caption. The caption defines "unsafe pair", but the rows say "Conflicting pairs together", so use one term.
- §5.2 tracer: "None of the 7 was quiet when traced" means that every top tool did have some effect. Say it that way.
- §5.3 and Appendix A: clear. The probe numbering skips p9, p12 and p14, so a reader wonders whether probes were dropped. Explain or renumber.
- §5.4: Tables 2 and 3 are readable. "The runtime guard decided at run time in 20 runs (S09 and H00r)" puzzles a reader, because S09 is listed in §5.6 as a hazard that was not realized and appears in neither table.
- §5.5: the test counts conflict with §4 (W6). "Core" and "AI suites" are undefined.

### Discussion / Limitations
- Honest and specific (S7). The byLLM bug paragraph is useful, but `contact_to_csv` appears from nowhere: which IR is it in?

### Conclusion
- It restates the result faithfully, apart from "naturally conflicting" (W9) and "ideal" (W7).

### References
- Adequate for a course report. Reference [9] identifies the baseline by commit hash. That is fine as a citation but should not be the baseline's name in the prose.

---

## Comprehension walk-through

| Section | What I understood | Where I got lost |
|---|---|---|
| Abstract | Sigil runs AG-IR steps sequentially. Carries cannot see file or service effects. The work infers effects, groups safe steps into stages, guards possible aliases, and is correct 310/310 versus 81/310 wrong, with a 1.44x geometric mean. | "Stage" and "ideal speedup" are undefined. 1,240 versus 310 needs arithmetic. "Treats code it cannot read as touching everything" is later contradicted (W1). |
| Figure 1 | Fully: no shared carry, both write `output.json`, so they must be in separate stages. | I could not tell where the fs:write effects come from (declared or inferred). The proposal-slide citation points to nothing I can see. |
| §1 Introduction | Motivation, Sigil recap, three contributions. | `extract_concurrency` and `G6_PAR`: I tried to map `G6_PAR` to the paper's G6 (binding/control-flow validity) and could not. |
| §2 Background | AIS/AG-IR (matches the paper), flow/wait semantics, the upstream greedy packer over chain segments (basic-block-like). | Walker, ability and walker state are undefined. `command:.` and `effects:` look like syntax I have never seen. The subprocess/persistent-store sentence has no stated purpose. |
| §3.1 Effects | Effects are kind:mode(target), with pure, top, ∗ targets, Python and shell modelling, and refusal leading to top. | proc:exec is not a listed kind. net, env and carry targets are unspecified. `write_file` is from the table yet top. Unreadable code plus a declaration is trusted (W1). |
| §3.2 Dependences | Carry RAW/WAR/WAW plus Bernstein-style effect conflicts. Parameter targets are substituted with call-site expressions. | "May alias" used as must-alias. "Concrete" is undefined. I could not state exactly when a guard pair forms or what it covers (W2). |
| §3.3 Packing | A contiguous greedy packer per chain segment; eligibility excludes control-heavy steps. | "Walker control" and "nested spawn" are undefined. It is unclear whether an ineligible step leaves the stage or serializes the whole stage. |
| §4 Implementation | Bodies move into `_stg_<id>` methods; the head launches and joins them; two instructive bugs. | Fence stripping, empty-answer retry, "real destination", `_ilp_same`, and "marked done so the walker skips them" (W4, W6). |
| Listing 1 | The distinctness check, shuffled flow launches via constant callees, wait joins, and in-order fallback otherwise. | The origin of `a_path`/`b_path`, the else branch showing only `write_a`, and the elided exception handling (W11). |
| §5.1 Setup | Four configurations; record/replay; byte-equal correctness; synthetic skills with pre-registered oracles; Claude Code wrote the IRs. | `raise2`, "direct front end" and "golden IRs". I count 17 IRs, not 18. "Task" is undefined. How oracle pairs could exist before IR step IDs did (W3). |
| §5.2 Static | Carries puts 21/26 true conflicts together; effects puts 0. It loses 3 safe pairs to makedirs. The tracer finds 0/83 misses. | "13 authored IRs" is never identified. `write_file` is counted among Python bodies. |
| §5.3 Probes | Each probe isolates one mechanism; carries fails all 7 shared-file probes; effects is 65/65. | Gaps in probe numbering; whether carries serialized p11 (carry WAR). |
| §5.4 Whole skills | Table 2 failures are all S05/M1/S07/S05s; Table 3 gives up to 2.79x; hipaa only 5–9%; live runs agree for S01 and are noise for H00. | Which tasks enter the 1.44x mean; why S09 shows guard decisions; M1 counted as "naturally" conflicting (W9). |
| §5.5 No regression | All suites pass; seq equals upstream code apart from the helpers. | 221/161 here versus 60/65 in §4; "core" and "AI suites" undefined. |
| §5.6 Limitations | Contiguity, precision, constraints not edges, no data-parallel map, small agent-authored workload. | `contact_to_csv` is unexplained. |
| §6 Conclusion | Restates the result. | The "naturally conflicting" and "ideal" qualifiers. |
| Appendices | Appendix A's probe table is self-contained. | Appendix B lists repository paths, which is fine for artifacts but no substitute for the workload table the main text needs. |

---

## Terms used before definition

| Term | First use (section / page) | Defined where |
|---|---|---|
| carries | Abstract, p.1 | Sigil paper §3.2; report §2 p.2 (after first use, but the paper covers it) |
| AG-IR | Abstract, p.1 | Report abstract (gloss), §1, §2; Sigil paper §3.2 |
| AIS / opcodes | §1, p.1 | Report §2 p.2; Sigil paper Table 1 |
| Jac | Abstract, p.1 | Language only (cite [6]); semantics nowhere in report; paper only names it |
| flow / wait | Abstract, p.1 | Report §2 p.2; Sigil paper Table 3 (one line) |
| stage | Abstract, p.1; Figure 1 | Nowhere explicitly (inferable from §2's packer) |
| upstream Sigil | Abstract, p.1 | Report §5.1 p.3 (as commit c62f8b4); implicit before that |
| top | Abstract ("touching everything"); §1 | Report §1 contributions, §3.1 |
| correct (run) | Abstract, p.1 | Report §5.1 p.4 |
| ideal speedup | Abstract, p.1 | Report §5.4 p.4 |
| task | Abstract ("33 tasks") | Nowhere in report; Sigil paper §4 ("three tasks per skill") |
| extract_concurrency | §1, p.1 | Nowhere (§2 describes the pass without naming it) |
| G6_PAR | §1, p.1 | Nowhere; conflicts with paper Table 2 (G6 = binding/control-flow validity) |
| RAW / WAR / WAW | §1, p.1 | Report §3.2 (standard compilers terms) |
| oracle (pre-registered) | §1, p.1 | Report §5.1 p.3 |
| byLLM / `by llm()` | §2, p.2 | Report §2 (cite [4]); Sigil paper §3.4 |
| walker, walker ability, walker state | §2, p.2 | Nowhere (paper Table 3 uses them undefined) |
| `command:` / `effects:` (YAML keys) | §2, p.2 | Nowhere (AG-IR YAML never shown in report or paper) |
| scratch graph / persistent store | §2, p.2 | Nowhere |
| chain segment | §2, p.2 | Report §2 (in place, briefly) |
| c62f8b4 | §2, p.2 | Ref [9] (commit hash only) |
| proc:exec | §3.1, p.2 | Nowhere (`proc` is not a listed kind) |
| sound by refusal | §3.1, p.2 | Report §3.1 (in place) |
| declared≠code, unverified | §3.1, p.2 | Report §3.1 (in place) |
| concrete (target) | §3.2, p.3 | Nowhere |
| guard pair | §3.2, p.3 | Report §3.2 (in place) |
| walker control, nested spawn | §3.3, p.3 | Nowhere (paper Table 3 mentions spawn) |
| judgment-free / "Sigil's split" | §4, p.3 | Nowhere in report; paper §3.4 (deterministic lowering) |
| `_stg_<id>` | §4, p.3 | Report §4 (as a walker method) |
| fence stripping, empty-answer retry, real destination | §4, p.3 | Nowhere |
| `_ilp_same` | §4, p.3 | Nowhere |
| `_ilp_distinct`, `_ilp_order` | §4, p.3 | Report Listing 1 (by example only) |
| `ilp` prefix | §4, p.3 | Nowhere |
| SIGIL_ILP, SIGIL_EFFECTS, SIGIL_ILP_SHUFFLE | §4, p.3 | Report §4 (in place) |
| raise2 | §5.1, p.4 | Nowhere (the paper does not name front ends) |
| direct front end, AG-IR guide, golden IRs | §5.1, p.4 | Nowhere |
| hazard tasks | §5.1, p.4 | Nowhere |
| replay miss | §5.1, p.4 | Nowhere (inferable) |
| report (a run's output) | §5.1, p.4 | Nowhere in report; paper Fig. 3 / Table 3 (`report` statement) |
| R_grep, R_wp | §5.1, p.4 | "Two IRs from the repository" only |
| require_before | Table 1, p.4 | Only by usage in §5.2; never defined |
| jac check | §5.2, p.4 | Nowhere (inferable as a type checker) |
| "13 authored IRs" | §5.2, p.4 | Nowhere (§5.1 names 12) |
| core / AI suites | §5.5, p.5 | Nowhere |
| contact_to_csv | §5.6, p.5 | Nowhere |

---

## Questions for Authors *

1. For tools whose code cannot be read but which carry an author declaration, is the declaration trusted in place of top? Which IRs in the evaluation (S09? H00r? the PyYAML tool?) depend on such trusted declarations?
2. Are two different string-literal file targets guarded at run time or treated as statically independent? Do `net` and `env` effects ever produce guard pairs?
3. Which 18 IRs make up the evaluation (I count 17 in §5.1), which 13 are "authored", and what are the 33 tasks?
4. Does the carries configuration include WAR/WAW carry edges? If it does, is "Upstream's advisory stages equal carries" true by construction or only observed on this workload?

---

## Minor Issues

### Language / Grammar
- §2 p.2: "AIS and AG-IR.." has a double period.
- §2 p.2: "a shell command:." and §5.6 p.5 "does not read constraints:." are YAML keys followed by a period. Rephrase as "a shell `command` field".
- §2 p.2: "A tool binding carries the tool's code" uses "carries" as a verb right after defining it as a technical noun. Use "holds".
- §5.2 p.4: "None of the 7 was quiet when traced" should read "each of the 7 did show effects when traced".

### Figures and Tables
- Listing 1 is small at screen resolution. Consider a full-width listing or a larger font.
- Table 1: the caption uses "unsafe pair" but the rows use "Conflicting pairs together". Pick one term, and note that "of 30" covers all independent pairs while the text's 25 counts those that carries grouped.
- Table 3: mark which rows enter the 1.44x model-stage geometric mean.
- Appendix A: explain the gaps in probe numbering (no p9, p12 or p14).

### Layout
- §4 p.3: start the run-in heading "Shuffled fallback." as a new paragraph. It currently reads as a fragment after "as in Listing 1".

---

## Criterion-Bound Judgements *

Calibration status: `NOT_CALIBRATED`

| Dimension | Criterion source | Judgement | Evidence anchor(s) | Rationale | Uncertainty / scope limit | Decision bearing? |
|---|---|---|---|---|---|---|
| Originality | quality_rubrics.md | NOT_ASSESSED | n/a | Outside the clarity seat | n/a | No |
| Methodological Rigor | quality_rubrics.md | NOT_ASSESSED | n/a | Outside the clarity seat; I only judged whether the method can be restated (see Argument Coherence) | n/a | No |
| Evidence Sufficiency | quality_rubrics.md | NOT_ASSESSED | n/a | I cannot judge whether the numbers are correct | n/a | No |
| Argument Coherence | quality_rubrics.md | PARTLY_MEETS | W1, W2, W9 | The core argument is coherent, but the soundness rule is stated two ways and the guard trigger is underspecified | A text-level fix resolves it | Yes |
| Writing Quality | quality_rubrics.md | PARTLY_MEETS | S1–S7; W3–W8, W10–W12 | Prose and motivation are strong, but repository identifiers and undefined Jac terms intrude in §2, §4 and §5 | Judged for a reader without the repository | Yes |
| Literature Integration | quality_rubrics.md | MEETS | §2 Related work | Short but correctly positions the work against Bernstein, effect systems, DPJ and LLMCompiler | Light coverage, appropriate for 6 pages | No |
| Significance & Impact | quality_rubrics.md | NOT_ASSESSED | n/a | Outside the clarity seat | n/a | No |

Recommendation rationale: two decision-bearing criteria (Argument Coherence, Writing Quality) are only partly met, and both can be repaired with text, a workload table, and small edits to Figure 1 and Listing 1. No criterion fails outright. Hence Minor Revision, with W1–W3 to be fixed before submission.

---

## Can I restate the main result?

Mostly, yes, after one reading. In my own words:

Sigil compiles a skill into AG-IR and lowers it to a Jac program that runs every step in authored order. Sigil already notices adjacent steps that share no carry (no RAW through its typed variables) and groups them into "stages", but it only reports them, because two such steps can still collide through files, environment variables or the network. This project infers each step's external effects from its tool code: a Python AST walk, a table-driven shell parser, and a table for built-in tools. Each effect is a read or write on a named target, with ∗ for an unknown target and top when the code cannot be modelled. Author declarations are checked against the code. Two steps get a dependence edge if they have a carry RAW, WAR or WAW, or effects of the same kind with at least one write on equal or unknown targets. If their targets differ by name but might be the same file, a runtime realpath check decides between parallel and authored order. Contiguous runs of steps with no edges become stages, lowered to `flow` (launch on a thread pool) and `wait` (join).

The evaluation uses 33 tasks over (I count) 17–18 IRs, mostly synthetic skills written by a Claude Code agent plus the real hipaa skill. Recorded model answers are replayed with recorded latencies, and stage members launch in random order, for 310 runs per configuration. The effect-aware lowering produced byte-identical output in all 310 of its runs. Lowering the same stages using carries only, which is what acting on upstream's advice amounts to, was wrong in 81 of 310. All of those failures are lost updates or crashes on a shared JSON log (S05, its mutation M1, its stress variant S05s) or lost lines in a shared append (S07). Speed: a 1.44x geometric mean over tasks whose stages contain model calls (best 2.79x for three parallel review calls) and 1.16x over all 33 tasks. The real hipaa skill gains only 5–9% in replay and is within noise live, because one long call dominates. Stage overhead is negligible: speedups are within 0.02x of what the chosen stages allow. Analysis costs milliseconds and adds no model call to compilation.

Where I am unsure of my restatement:
- whether "ideal" means the stage-bounded figure (I believe so, from §5.4);
- whether unreadable code with a declaration is trusted rather than top (§3.1 says trusted; the abstract says top);
- the exact IR count and which tasks enter the 1.44x mean.
