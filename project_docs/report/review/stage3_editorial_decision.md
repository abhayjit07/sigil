# Editorial Decision and Revision Roadmap (Stage 3, Round 1)

**Manuscript:** "Parallelizing AG-IR with Effect Inference", `project_docs/report/main.tex`, 2026-12-10.

**Panel:** six seats, each written by a separate subagent with a fresh context and without seeing the other reports:

| Seat | Report | Recommendation | Confidence |
|---|---|---|---|
| R4 Clarity (Vinay: most important) | `stage3_R4_clarity.md` | Minor | 4 |
| EIC Journal-fit (course instructor) | `stage3_EIC_fit.md` | Minor | 4 |
| R1 Methodology (evaluation, concurrency testing) | `stage3_R1_methodology.md` | **Major** | 4 |
| R2 Domain (dependence analysis, effect systems) | `stage3_R2_domain.md` | **Major** (1 Critical, repairable) | 4 |
| R3 Perspective (agent infrastructure) | `stage3_R3_perspective.md` | Minor | 4 |
| Devil's Advocate | `stage3_DA.md` | 0 Critical, 7 Major, 8 Minor | — |

**Panel provenance.** All seats ran on the same model family. They are separated by role and by fresh context, which does **not** make them independent. The skill's sprint-contract two-call protocol, its provenance artifact and its checker scripts were not run; this deviation is logged in `PROJECT_LOG.md`.

---

## Decision: **Major Revision**

**Rationale.**
- No seat disputes the core results. R1 recomputed Tables 1–3, 229/310, 310/310, 41/100 and 1.436× from the raw rows. EIC and DA checked the headline numbers against the result files. R1 found upstream and seq byte-identical in 620/620 runs.
- What fails is how far the claims reach, and the reader's ability to follow the setup:
  1. The soundness and safety wording is stronger than the mechanism (R2, DA, R4).
  2. Two headline phrases are false or circular: "within 0.02× of ideal on every task", and "naturally conflicting" for a set that includes the M1 mutation (EIC, R1, R2, R4, DA).
  3. The headline speedup comes from synthetic fan-out skills, while the real skill gains 5–9% (R3, EIC, DA).
  4. The workload and the terms cannot be reconstructed by a reader who has only the Sigil paper (R4).
- Nearly every fix is a rewording, a scoping change or a disclosure, using data the team already has. R1 and DA each suggest one optional derived analysis, and no new experiment is required.

**DA CRITICAL adjudication.** The Devil's Advocate filed no CRITICAL. R2's W1 (CRITICAL, repairable) is **validated as an overclaim in the paper**: R2 reproduced it with probes on the authors' own code. It blocks Accept until the "sound by refusal" claim is scoped (roadmap item A3). Whether to also *fix the code* is a separate decision (see "Implementation findings" at the end).

---

## Consensus map

| # | Issue | Raised by |
|---|---|---|
| C1 | "Unreadable code is top" conflicts with trusted declarations; "sound by refusal" and "safe" overstated | R4 W1, R2 W1/W2/W6, DA M4/M5 |
| C2 | "Within 0.02× of ideal" is false on S09 and M1 #1, and "ideal" is measured against our own stages | EIC W3, R1 W5, R2 W4, DA M7, R4 W7 |
| C3 | Headline numbers come from synthetic or constructed cases; the real skill (hipaa) gains 1.05–1.09× in replay and 0.92×/1.01× live | R3 W1, EIC W2, DA M3/M6 |
| C4 | 81/310 mixes natural conflicts (28/60), the M1 mutation (13) and stress (40); "naturally conflicting" includes M1 | EIC W2, DA M3, R4 W9, R1 |
| C5 | The workload is not reconstructable: 18 vs 17 IRs listed, the "13 authored" set unnamed, the 33 tasks unlisted, the 14 geomean tasks unnamed | R4 W3, EIC, R1 W8 |
| C6 | Terms used before definition (walker, ability, stage, G6_PAR, raise2, `c62f8b4` as a name, YAML fields, `_ilp_same`, …) | R4 W4–W6/W12 |
| C7 | The alias-guard rule is unclear ("concrete", may vs must alias, net/env, whole-stage fallback), with holes for case-insensitive filesystems, hard links and check-then-use | R4 W2, R2 W3 |
| C8 | Effects-mode "never wrong" has weak power: only 55 runs put a writer beside another step, and launch-order shuffle is the only perturbation | R1 W1/W2 |
| C9 | A parallel step does not do "exactly" what the sequential step did when a step raises (the other members still run) | R3 W2 |
| C10 | Every speedup comes from stages of tool-less model steps, so a "model-only" policy would match the speed; the value of effects is correctness on code steps | DA M1/M2 |
| C11 | Disclosure: the authoring instruction invites `effects:`; the oracles and skills were written by Claude Code; 8 of 26 conflict pairs were added after pre-registration | EIC, R1 W4, DA M3 |
| C12 | Proposal coverage: idempotence never mentioned; the tracer covers Python only; data-parallel detection already exists upstream | EIC W1 |
| C13 | Smaller factual fixes: test counts (65/60 vs 161/221); "top conflicts with everything" (it does not conflict with pure); carries keeps WAR/WAW, so it is stricter than upstream; the live-run "3 s saving" is the replay figure; "services" untested; "seq matched times" (S09 seq 0.79×, 0.11 s vs 0.14 s) | EIC, R4, R2 W7, R3, R1 W5 |
| C14 | Front-end cost reads as a result and compares unlike setups; move it to an appendix | EIC, R3 W6, DA |
| C15 | Related work gaps: list scheduling, PaSh/POSH-style shell parallelization, runtime alias tests (LRPD) | R2 W10 |
| C16 | Operational costs (calls equal, at most 3 concurrent, the claude-cc CLI) not stated | R3 W3 |

**Disagreement.** R4, EIC and R3 recommend Minor, and R1 and R2 recommend Major. The disagreement is about severity, not substance: the Minor seats raise the same overclaims (C2, C3, C4) and treat them as wording. Major is chosen because C1 and C8 change what the paper may claim, not just how it says it.

---

## Revision Roadmap (immutable core; ordered by priority, clarity first per Vinay)

### A. Required

**A1. Readability for a reader of the Sigil paper (R4; Vinay's priority)**
- **A1.1.** Define, at first use, "stage", "chain segment", walker/ability/`spawn` (one sentence on Jac's object-spatial model), and the `effects:`, `command:` and `constraints:`/`require_before` fields. Show a 6–8 line AG-IR YAML fragment of one step with a tool and its effects.
- **A1.2.** Remove or explain identifiers that work only as repository names: `c62f8b4` (say "upstream Sigil v0.7.16, commit c62f8b4"), raise2 ("Sigil's default model-driven front end"), `G6_PAR` (say "Sigil's concurrency advisory check" and avoid clashing with the paper's G6), `_ilp_same`, "fence stripping" and "empty-answer retry".
- **A1.3.** Add a workload table (appendix if needed) listing all IRs (fix 18 vs 17), which ones are the 13 authored IRs, the 33 tasks per IR, which 14 tasks make up the model-stage geometric mean, and what each S-skill tests.
- **A1.4.** Replace the alias-guard prose with a 3-row decision table: same target or `*` → edge; distinct concrete targets of the same kind, one a write → guard; otherwise → no edge. Say what "concrete" means, that one aliased pair sends the whole stage to authored order, and which kinds get guards.
- **A1.5.** Figure 1: say that the `fs:write` effect is inferred from the tool's code, and drop the proposal-slide citation, or make it self-explanatory. Listing 1: tie `a_path`/`b_path` to carries, and show both calls in the else branch.

**A2. Fix false or circular headline claims (EIC, R1, R2, R4, DA)**
- **A2.1.** "Within 0.02× of ideal": restrict it to the 14 tasks with a model call in a stage. Rename "ideal" to "stage bound" and define it as the critical path through our chosen stages. Note that S09 #0 runs at 0.95× against 1.08× (sub-second noise).
- **A2.2.** Split the 81 failures into 28/60 natural conflicts (S05, S07), 13/40 for the M1 mutation, and 40/40 under stress (S05s). Drop "naturally" from 41/100, or use 28/60.
- **A2.3.** The abstract and the conclusion must state the real-skill result: hipaa 1.05–1.09× in replay, 0.92×/1.01× live. Present 1.44× as the mean over the 14 model-stage tasks, and 2.79× as synthetic.

**A3. Scope the soundness and safety wording (R2, DA, R4)**
- **A3.1.** Reword "treats code it cannot read as touching everything" to cover the exception: a declaration on unreadable code is kept and marked `unverified`. List every trusted surface: declarations on unreadable code; declarations on model and DELEGATE steps; the built-in effects table; steps with no code.
- **A3.2.** Scope "sound by refusal" to the constructs the pass models. Add one sentence of known gaps reported by R2: method calls on non-parameter objects, reassigned parameters, functions passed as values, process-wide state in "pure" modules, and shell options outside an allow-list. Say that the tracer found no miss on the 83 tools here, but that this is not a proof.
- **A3.3.** Fix "top conflicts with everything" to say it conflicts with every non-pure effect.

**A4. Evaluation power and failure semantics (R1, R3)**
- **A4.1.** Split Table 2's effects denominator by run type: runs with no parallel stage, runs on hazard tasks where effects serializes, and the 55 runs that put a writer beside another step. Scope "never wrong" accordingly. Note that launch-order shuffle is the only perturbation.
- **A4.2.** Qualify "a parallel step does exactly what the sequential step did": in success runs, yes; when a member raises, the others still run before the error is re-raised. Add this as a limitation.

**A5. Disclosures (EIC, R1, DA)**
- **A5.1.** Correct "authors were told nothing about effects analysis": the direct-front-end instruction allows `effects:`, but the authors were told nothing about the hazards or our analysis, and stripping every declaration leaves the stages unchanged.
- **A5.2.** State that Claude Code wrote the synthetic skills and oracles, without human review before the runs, and that 8 of the 26 conflict pairs (`report_keys` in S05 and M1) were added when the oracle was mapped onto the IRs.

### B. Recommended
- **B1.** Answer DA M1/M2 in the text: every speedup comes from stages of tool-less model steps, and the value of effect inference is that it keeps code steps correct (and parallelizes them where probes p6, p10 and p15 show it). Optionally add a derived "model-only policy" row and an "upstream caution honoured" row (C10).
- **B2.** Proposal coverage: say that idempotence was not inferred, that the tracer covers Python only (shell is covered by probes p15/p16 and unit tests), and that data-parallel candidate detection already exists upstream (C12).
- **B3.** Small factual fixes (C13): explain the test counts (unit-test counts vs `jac test` totals, which include imported annexes); say that carries keeps WAR/WAW, so it is stricter than upstream advice but gave identical stages here; fix the live "3 s saving"; drop "services"; soften "matched times".
- **B4.** Move the front-end cost comparison to the appendix (C14).
- **B5.** Unbold "0" for the `require_before` constraints and say it held because data or effects already ordered those steps (R2 W5).
- **B6.** One sentence on operational cost: calls were equal across configurations, at most 3 ran concurrently, through the claude-cc CLI (C16).

### C. Optional
- **C1.** Add 1–2 verified related-work citations (list scheduling; shell-script parallelization) (C15). Check every reference before adding it.
- **C2.** Optional new experiment (R1): log the start and end times of stage members, and re-run the 5 writer stages with S05s-style jitter. Not needed for the course report.

**Page budget.** Items A1.1, A1.3 and A1.4 add text. To stay near 5 pages, move the front-end cost (B4) and the workload table to the appendix, and compress the probe bullets.

---

## Implementation findings (outside the manuscript; for Vinay to decide)

R2 reports, and reproduced with probes, behaviours of **our code** that a paper revision can disclose but cannot fix:
1. **Python inference misses** (`effects.jac`):
   - method calls on non-parameter objects are taken as pure (around lines 480–481);
   - reassigned parameters are not tracked (around line 248);
   - nine one-line bodies were inferred as pure, e.g. `for it in items: it['done']=True` and `list(map(os.remove, …))`.
2. **The built-in table is incomplete** (`toolib.jac`): `send_message` omits an env read-modify-write and a subprocess; `write_file` omits its `.out`/`.txt` variants and a parent `makedirs`.
3. **The alias guard** (`_ilp_same`) reports "distinct" for case-variant paths on case-insensitive filesystems (macOS default), and for hard links.
4. **The shell reader** ignores unknown options (`xxd in out`, `curl -D`, `zip -m`, …).
5. **Declarations on model and DELEGATE steps** skip the tool-driving check (`concurrency.jac` around line 356).

None of these is exercised by the evaluated workload, so every measured result stands. Fixing them changes the compiler and would need the affected tests and evaluation to be re-run.
