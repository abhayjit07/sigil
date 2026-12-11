# Field Analysis Report (Stage 3, Phase 0)

> 2026-12-10: Vinay added Card #5 (a clarity reviewer). That makes a sixth seat alongside the skill's fixed five (4 cards plus the Devil's Advocate).

Manuscript reviewed: `project_docs/report/main.tex` and its build `main.pdf`, as of 2026-12-10, after the Stage 2.5 integrity check.

## Paper Basic Information
- **Title:** Parallelizing AG-IR with Effect Inference
- **Abstract length:** 225 words (counted from the LaTeX source)
- **Full text length:** about 4,900 words in the PDF, including tables, references and appendices
- **Number of references:** 9

## Field Analysis

| Dimension | Analysis result |
|---|---|
| Primary discipline | Compilers and programming languages: dependence analysis and automatic parallelization |
| Secondary disciplines | LLM agent systems; static program analysis (effect systems); experimental systems evaluation |
| Research paradigm | Quantitative (an implemented system with an empirical evaluation) |
| Methodology type | Experimental: systems implementation, benchmarking, ablation, and record/replay correctness testing |
| Target journal tier | The target is the one the user set: the CSE 583 final project report in the ACM conference-proceedings template (acmart `sigconf`), about 5 pages. Track: none given. Article type: course final project report. |
| Paper maturity | Pre-submission. The structure is complete, all required sections are present, the PDF builds, and the citations are formatted. |

## Target Journal
- **Venue:** CSE 583 (Advanced Compilers, University of Michigan), final project report. The user requires an ACM conference-proceedings template.
- **Track:** none given.
- **Article type:** final project report, about 5 pages. The user requires Introduction, Background, Methodology, Implementation, Results and Conclusion; references and appendices may be separate.

## Coverage

| Part | Status |
|---|---|
| Abstract, keywords | read |
| §1 Introduction | read |
| §2 Background | read |
| §3 Methodology (§3.1–3.3) | read |
| §4 Implementation | read |
| §5 Results (§5.1–5.6, including Limitations) | read |
| §6 Conclusion | read |
| Figure 1 (TikZ drawing, source and render) | read |
| Listing 1 (the generated stage head) | read |
| Tables 1–3 | read |
| Appendix A (the probe table) | read |
| Appendix B (artifacts) | read |
| References (9) | read |
| Embedded images | none |

Every part was read from the LaTeX source, and the built PDF was viewed page by page. No part is unread or unreadable.

## Reviewer Configuration Cards

### Reviewer Configuration Card #1

**Role:** EIC
**Display role:** Journal-Fit Reviewer
**Identity description:** The instructor of a graduate advanced-compilers course, CSE 583. Grades final project reports against the approved proposal and the course's report requirements, and has written many program-analysis papers in the ACM format.
**Review focus:**
1. Check that each required section (Introduction, Background, Methodology, Implementation, Results, Conclusion) is present and does its job [§1–§6].
2. Check which of the proposal's deliverables and success metrics the report claims as delivered, and which it says were not delivered [§1 contributions; §5.6 "Not delivered"; Appendix A].
3. Check whether the report fits about 5 pages of body in the ACM `sigconf` template, and whether the appendices hold only supporting material [whole document; Appendices A–B].

**Will particularly care about:** whether a compilers reader can see the compiler contribution (analysis, dependences, lowering) apart from the agent-system setting, and whether every claim made to the grader is backed by a measured number.
**Possible blind spots:** may not probe the statistical adequacy of the run counts, or the details of soundness.

### Reviewer Configuration Card #2

**Role:** Peer Reviewer 1
**Display role:** Peer Reviewer 1
**Identity description:** An experimental systems researcher who specializes in performance evaluation and testing of concurrency bugs: record/replay, schedule perturbation, and detecting flaky tests and races.
**Review focus:**
1. Check whether the record/replay design supports the claims that "a difference in output is a race" and that "a difference in time comes from scheduling alone" [§5.1, "Record and replay"].
2. Check the correctness criterion (byte-equality with the first upstream replay) and whether 5–20 runs per task, under random launch order, is enough to back the reported race rates and the "never wrong" claim [§5.1; Table 2; §6].
3. Check how speed is summarized: medians without a spread, the definition of "ideal", the geometric-mean grouping, and the live runs (2 per configuration) [§5.4; Table 3; "Live runs"].
4. Check the threats from agent-authored IRs and oracles written by the authors, and whether these are disclosed [§5.1 "Workload", "Front end"; §5.6].

**Will particularly care about:** whether the evaluation could produce a false "0 races" for effects mode (by the design of the schedule perturbation), and whether any claim is stated more strongly than its number of runs allows.
**Possible blind spots:** may not assess whether the static analysis itself is sound.

### Reviewer Configuration Card #3

**Role:** Peer Reviewer 2
**Display role:** Peer Reviewer 2
**Identity description:** A compiler researcher in dependence analysis, type-and-effect systems and automatic parallelization (Bernstein conditions, region and effect systems, list scheduling).
**Review focus:**
1. Check the "sound by refusal" argument for the Python and shell inference, and what it rests on (modelled versus refused constructs, target resolution, and `*`) [§3.1].
2. Check the dependence conditions (carry RAW/WAR/WAW and effect conflicts) and the runtime alias guard, including what realpath comparison does and does not cover (symlinks, races between the check and the use, containment) [§3.2; Listing 1].
3. Check how contiguous greedy packing is placed against standard scheduling over a dependence DAG, and how the limitation is disclosed [§3.3; §5.6].
4. Check whether the related work positions the contribution accurately against effect systems, DPJ and LLMCompiler [§2 "Related work"; References].

**Will particularly care about:** whether a "sound" or "safe" claim is made beyond what the mechanism guarantees, for example trust in `unverified` declarations, built-in tables, and the model step taken as `pure`.
**Possible blind spots:** may underweight the practical speedup and the cost of the front end.

### Reviewer Configuration Card #4

**Role:** Peer Reviewer 3
**Display role:** Peer Reviewer 3
**Identity description:** A practitioner of LLM agent infrastructure who builds and operates tool-using agent runtimes, with a focus on latency, cost and the reliability of production agent workflows.
**Review focus:**
1. Check what speedups the paper shows on real skills against synthetic ones, and how the report states their practical significance [Table 3; §5.4 "Live runs"; abstract].
2. Check whether running model calls at the same time raises operational costs (provider rate limits, tokens, cost per run) that the report does or does not discuss [§5.4; §5.5].
3. Check who the design assumes will benefit (skill authors, agent operators, end users), who bears the cost of conservative serialization or of declaring effects, and whose files are exposed when races occur [§1; §3.1 "Declared effects are checked"; §5.6].
4. Check the front-end comparison (Claude Code authoring vs raise2) and whether it is used only as setup or as a claim [§5.1 "Front end"; §5.4 "Front-end cost"].

**Will particularly care about:** whether the gains matter for real deployments, where one long model call often dominates.
**Possible blind spots:** may not check the compiler-theoretic details.

### Reviewer Configuration Card #5 (added by Vinay, 2026-12-10)

**Role:** Peer Reviewer 4, Clarity for the intended reader
**Display role:** Peer Reviewer 4
**Identity description:** A graduate student with intermediate compilers knowledge: data-flow analysis, dependences, basic scheduling. Has read the Sigil paper (arXiv:2607.27309) but has never seen Sigil's source code, the AG-IR YAML, Jac, or this project's repository.
**Review focus:**
1. Check whether each Sigil or Jac term the report uses is defined in the report or in the Sigil paper, before or where it is first used. Terms include carries, AIS opcodes, raise2, byLLM, `flow`/`wait`, walker, `_stg_<id>`, G6_PAR, `extract_concurrency`, chain segment, and stage [§1–§4; Listing 1].
2. Check whether the method can be followed without the code: the effect domain, how a target is resolved, what "sound by refusal" means, how parameters bind to carries, and when the alias guard fires [§3.1–§3.2].
3. Check whether the evaluation setup can be understood without the repository: the four configurations, what record/replay is, what "correct" means, what the oracle is, and how the S01–S11, H00/H00r, M1 and S05s names map to what they test [§5.1; Tables 1–3; Appendix A].
4. Check whether Figure 1 and Listing 1 make the idea clear on their own, and whether the main claim and its numbers can be restated after one reading [Figure 1; Listing 1; abstract; §6].

**Will particularly care about:** any place where the report relies on knowledge of the repository: file names, environment switches, code identifiers, or commit hashes used as if they explained something.
**Possible blind spots:** cannot judge whether the code claims or the numbers are correct, only whether they are understandable.
**Priority:** Vinay rates this the most important review. Its findings are ranked first in the synthesis and the roadmap.

## Stakeholder Coverage
- **Seat:** Card #4 (Peer Reviewer 3), Review Focus item 3.
- **Check:** who the design assumes will benefit, who bears the cost of conservative serialization or of declaring effects, and whose files are exposed when races occur [§1; §3.1; §5.6].
- **Competence basis:** builds and operates tool-using agent runtimes, the setting where skill authors, operators and end users meet.

## Review Strategy Recommendations
- The paper's main claims are the races found in the ablation and the speedup. R1 (evaluation) and R2 (soundness) should together test whether "never wrong" is supported, R1 by testing coverage and R2 by mechanism.
- R2 and R3 may disagree on contiguous packing: R2 may see it as a methodological gap, and R3 as acceptable for practical gains.
- **Venue context.** This is a course report of about 5 pages, so a missing large-scale evaluation should be weighed against the course scope, not against a top-venue bar.
- **No embedded instructions** aimed at reviewers were found in the manuscript.
