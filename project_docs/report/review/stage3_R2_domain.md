# Peer Review Report

## Manuscript Information
- **Title**: Parallelizing AG-IR with Effect Inference (CSE 583 Advanced Compilers, Final Project Report, Group 2)
- **Manuscript ID**: project_docs/report/main.tex (built as main.pdf)
- **Review Date**: 2026-12-10
- **Review Round**: Round 1 review (stage 3 panel)

---

## Reviewer Information

### Reviewer Role *
Peer Reviewer 2 (Domain)

### Reviewer Identity *
A compiler researcher who works on dependence analysis, type-and-effect systems and automatic parallelization (Bernstein conditions, region and effect systems, list scheduling).

### Review Focus *
I checked whether the "sound" and "safe" claims hold for the mechanism as implemented: the refusal argument for Python and shell inference (§3.1), the dependence conditions and the runtime alias guard (§3.2, Listing 1), how stage packing relates to standard DAG scheduling (§3.3, §5.6), and how the work is positioned against effect systems, DPJ and LLMCompiler (§2). I checked the report's description against `effects.jac`, `shell_effects.jac`, `concurrency.jac`, `toolib.jac`, the stage emitter in `compiler.jac` and `osp_runtime.py.txt`. I also ran small probes against copies of these modules, made in a scratch directory (jac 0.37.25); no repository file was changed. Practical speedup and front-end cost are outside my focus.

---

## Overall Assessment *

### Recommendation *
- [ ] **Accept**
- [ ] **Minor Revision**
- [x] **Major Revision** — the soundness narrative has to be rewritten to match the mechanism, and a few small code fixes would close the most common holes
- [ ] **Reject**

### Confidence Score *
4. Dependence analysis, effect inference and scheduling are my core area. I verified most findings by running the authors' own inference code on small inputs. I am less certain about Jac runtime details, such as byLLM's thread safety.

### Summary Assessment *
The report extends Sigil's mechanical back end with static effect inference over the Python and shell code of tools, plus a built-in effects table. It combines these effects with carry RAW/WAR/WAW dependences, packs independent contiguous chain steps into stages, protects stages whose targets may alias with a runtime realpath guard, and lowers each stage to Jac `flow`/`wait`. In 1,240 replayed runs the effect-aware lowering was always correct, while the carries-only ablation raced in 81 of its 310 runs. The engineering is careful and the evaluation strong: a pre-registered oracle, an ablation, shuffled launch order, record/replay and an audit-hook tracer.

From a domain view, the main problem is that the report claims more soundness than the mechanism gives. "Sound by refusal" does not hold as stated. The Python pass assumes that method calls on non-parameter receivers are side-effect free. It also misses parameter reassignment, higher-order calls, module-attribute stores, and "pure" modules that change process-wide state. Ten one-line probes come back pure or with the wrong target. Declarations are trusted in more places than the "one place" the report names, and the built-in table entry for `send_message` is wrong. The alias guard misses case-insensitive paths and hard links. `require_before` constraints are not edges. The "ideal" speedup is measured against the pass's own stages rather than the dependence DAG. The empirical results survive; the soundness claims, as written, do not. Narrower claims, a paragraph of assumptions and about five small code fixes would repair this within the page budget. Hence Major Revision.

---

## Strengths *

### S1: Default-deny for free functions, modules and imports, with the reason recorded
The Python pass gives up on any unmodelled import, star or relative import, `global`/`nonlocal`, dynamic builtin, indirect call, `getattr` on a module, or call to an unseen local name. It records *why* (`effects.jac` lines 297–431, 516–563), and that reason is passed into the G6_PAR notes. For calls that go through modules and free names, this is a real conservative fallback. It is more than most "effect inference for agents" work attempts.
**Evidence Anchor**: `text: §3.1 "an import outside the modelled and known-pure modules; a call to a name it cannot see"`

### S2: WAR and WAW carry dependences are added, not just RAW
The report correctly sees that upstream's RAW-only producer map is not enough once stage members run on threads, and adds WAR/WAW (`concurrency.jac` line 626). It also treats every non-scalar carry handed to unknown (top) code as possibly mutated in place (`_mutated_carries`, lines 473–492). These are the standard Bernstein conditions over the carry name space, and the probe p11 result supports them.
**Evidence Anchor**: `text: §3.2 "Upstream tracks only RAW. Once stage members run on threads, WAR and WAW pairs race too."`

### S3: The runtime guard is versioning with a sequential fallback, and binds the real argument expressions
The guard is the standard runtime-alias-check/multiversioning pattern: a fast parallel path and the authored sequential order as the fallback. Its targets are the exact argument expressions the lowering emits (`_bind_args_rec`, `_ilp_target_expr`), not parameter names. Keeping the fallback unshuffled under `SIGIL_ILP_SHUFFLE` is right, since aliased targets admit only the authored order. The report explains this candidly (§4).
**Evidence Anchor**: `text: §4 "That fallback runs exactly when the targets alias, so the only correct order there is the authored one."`

### S4: Checking declarations against code for readable code steps, with a mutation experiment
For code the inference can read, declared effects are checked rather than trusted. Missed effects are added and marked `declared≠code` (`_checked_declared`, lines 305–339). M1, with false `pure` declarations, shows that this matters: the carries-only lowering placed 10 conflicting pairs in one stage, and the effects lowering placed none.
**Evidence Anchor**: `table: Table 1 — "Conflicting pairs together (of 26)", carries 21 vs effects 0; M1 contributes 10 of the 21 (§5.2)`

### S5: Validation design that isolates races
Replaying recorded answers *and latencies*, under random launch orders, against a pre-registered oracle and a carries-only ablation means that a difference in output can only come from scheduling. This is the right experimental design for a parallelization-correctness claim. Adding an audit-hook tracer is a good independent check of the inference.
**Evidence Anchor**: `text: §5.1 "A difference in output is therefore a race, and a difference in time comes from scheduling alone."`

### S6: Accurate implementation description and honest limitations
The line counts (600/450/789), the shape of Listing 1, the late-binding `flow` bug and the guard semantics all match the code. §5.6 openly reports that four pre-registered hazards were not realized and that constraints are not edges.
**Evidence Anchor**: `text: §5.6 "Four of the pre-registered hazards were not realized in the IRs (S06, S08, S09 and S10)"`

---

## Weaknesses *

### W1: "Sound by refusal" does not hold for the Python inference: several common idioms are inferred pure or get the wrong target
**Problem**: The refusal list covers free functions, imports and module calls, but it is *default-allow* in other places:
- (a) Any method call on a receiver that is not a parameter is assumed local and side-effect free (`effects.jac` lines 480–481: "a method on a value built in this body … no outside effect"), even when the receiver is an alias of part of a parameter.
- (b) A parameter-named target is returned before the pass checks whether the parameter is reassigned (`target()`, line 248).
- (c) Effectful functions passed as values are never seen, because only `ast.Call` nodes are visited.
- (d) Stores to module attributes are ignored (`visit_store` handles only `os.environ` and parameters).
- (e) `_PURE_MODS` includes modules that change process-wide state: `contextlib`, `logging`, `tempfile`, `random`.

I ran `infer_effects_explained` on one-line bodies. Each of the following returned `{'effects': [], 'why': ''}`, that is **pure**:
- `for it in items: it['done'] = True`
- `items += ['x']`
- `d = cfg['sub']; d.update(...)`
- `list.append(items, 1)`
- `list(map(os.remove, paths))`
- `with contextlib.chdir('/tmp')`
- `sys.stdout = io.StringIO()`
- `logging.basicConfig(filename='app.log')`
- `tempfile.NamedTemporaryFile(...).write(...)`

`path = path + '.bak'; open(path,'w')` returned `fs:write(path)`. That target is then bound to the carry's value, so the alias guard compares the wrong file name. Because stage members are threads in one process, process-wide state such as the working directory, `sys.stdout` and module globals is shared. Yet the effect domain has no kind for it: it is modelled only when `os.chdir` falls to top.

**Evidence Anchor**: `text: §3.1 "The pass is sound by refusal: it answers “unknown” for any of the following"`

**Why it matters**: This is the report's central methodological claim, and it is repeated in the abstract ("treats code it cannot read as touching everything") and the contributions. Element mutation inside a loop over a list carry (`for row in rows: row[k] = v`) is an everyday tool idiom. Placed in a stage next to a reader of the same carry, it races, and no edge or guard is produced. The tracer (W8) cannot see in-memory mutation, so the evaluation could not have caught this.

**Suggestion**: Either fix the holes or narrow the claim; both fit in the page budget.
- *Fixes* (each a few lines):
  - Treat any store or mutator on a receiver not *proven* local (built from a literal or constructor in this body) as `carry:write` of every non-scalar parameter, or give up.
  - Have `target()` check `assign_count` for parameters too.
  - Give up when a modelled or effectful function name appears as a non-call `Name`/`Attribute` load.
  - Treat stores to module attributes as top.
  - Move `contextlib`, `logging` and `tempfile` out of `_PURE_MODS` into the modelled set, or give up on them.
- *Wording*: Replace "sound by refusal" with "conservative over a stated fragment". Add one sentence listing what the fragment assumes: no aliasing of parameter substructure through locals, no higher-order use of effectful functions, no process-global interpreter state. Add a probe like P3 to the appendix.

**Severity**: Critical. As worded, the soundness claim is false for ordinary code, and it is the core claim. The fix is cheap, so the problem is repairable.
**Confidence**: 5 — core expertise: effect inference; verified by running the authors' `effects.jac` on the inputs above.

### W2: Declarations and tables are trusted in more places than the "one place" the report names
**Problem**: §3.1 says a declaration is trusted only when the code cannot be read, and is then marked `unverified`. In `concurrency.jac`, three further paths trust declarations silently, with no `unverified` note:

- **(i) Model steps.** A declared `effects:` on any SELECT/EXTRACT/MUTATE/GENERATE/DELEGATE node is returned unchecked (line 356, "a model step runs no code of its own to check the declaration against"). This includes a DELEGATE that drives tools. Probe: a DELEGATE with `autonomy.tools: [write_file, run_command]` and `effects: [pure]` came out `pure`. It was staged together with a `write_file` ACT (`stages = [['agent','w']]`), and no note was emitted. This contradicts "A semantic step that drives tools is top".
- **(ii) Executable steps with no code.** When `_node_code_meta` is empty, line 313 returns the declaration as written. Probe: a tool-less ACT declared `pure` was staged with another tool-less ACT, whose default is `fs:write(*)`, again with no note. This contradicts "Executable steps with no code get conservative defaults".
- **(iii) The built-in table** (`toolib.jac`) is trusted rather than checked (`_mark_builtin`). Its `send_message` entry says only `net:write(channel)`. The body, however:
  - does a read-modify-write of the process-wide `os.environ["SIGIL_SENT_COUNT"]`, which enforces the send cap;
  - starts a subprocess;
  - lowercases `channel` before matching.

  Two `send_message` steps on different channel carries therefore form a stage with only a string-compare guard (probe: `guards={'s1': [['s1','s2','net','ch1','channel','ch2','channel']]}`). They can lose the counter update, exceed the cap, and reorder messages to one channel (`"slack"` vs `"Slack"`). `write_file`'s `fs:write(path)` also leaves out its writes to `path+".out"`/`path+".txt"` and its `makedirs` of the parent directory. The parent-directory write is exactly the effect that serialized S03 when it appeared in authored code.

**Evidence Anchor**: `text: §3.1 "Only when the code cannot be read is the declaration kept, marked unverified. This is the one place where we must trust the author"`

**Why it matters**: The contrast with LLMCompiler in §2 ("effects must be recovered from code and verified, not trusted") and the first contribution ("Declared effects are checked against the code, not trusted") depend on this. A front-end model writes the IR, so a wrong declaration on a tool-driving model step is a realistic failure. M1 tests exactly that kind of failure, but only on code steps.

**Suggestion**: In code:
- Ignore declarations on model steps that have `autonomy.tools`, which stay top. Otherwise mark model-step and code-less declarations `unverified`, as for unreadable code. Both are one-line changes at lines 356 and 313.
- Correct the `send_message` entry to add `env:write(SIGIL_SENT_COUNT)` and either `proc:exec` or `net:write(*)`.
- Correct `write_file` to cover its alternate paths and parent directory.

In the text, list the trust base explicitly: unverified declarations, model-step declarations, and the built-in table. Then validate the table with the tracer (see W8).

**Severity**: Major
**Confidence**: 5 — core expertise; verified by reading the code and by running `extract_concurrency` on the three IRs described.

### W3: The runtime alias guard returns "distinct" for paths that name one file, and its assumptions are not stated
**Problem**: `_ilp_same` compares `os.path.realpath` strings plus a prefix test for directory containment. On this machine (macOS, default case-insensitive APFS), I ran the helper copied verbatim:
- `Report.md` vs `report.md`: `os.path.samefile` is True, but `_ilp_same` returned False.
- A hard link to `Report.md`: `samefile` is True, but `_ilp_same` returned False.

Targets that are not files or carries are compared as strings, so `https://api.x.org/items` and `…/items/` are "distinct". Two different URLs of one stateful service (POST then GET) are distinct too. The carry identity test (`a is b`) passes shallow copies that share mutable elements. The guard also evaluates each argument expression separately from, and before, the member that uses it. It is therefore a time-of-check-to-time-of-use check, which assumes that no member, and no other process, creates or retargets a symlink or file in that namespace during the stage. The report mentions none of these limits.

**Evidence Anchor**: `text: §3.2 "For files the check compares realpaths and directory containment; for carries it compares object identity."`

**Why it matters**: The guard is what makes the guard-pair rule (concrete but different names lead to no static edge) safe. S07's model-chosen output paths are the realistic case: a model picking `Report.md` and `report.md` is plausible.

**Suggestion**:
- When both paths exist, compare `(st_dev, st_ino)`. Otherwise compare `os.path.normcase` and case-folded forms, conservatively; this costs one line.
- Treat `net:write` as aliasing every `net` target with the same host, or every `net` target at all.
- Add one sentence of assumptions: no concurrent mutation of the namespace, and argument expressions are pure and idempotent. `_outname` depends on `_INPUT_PATHS`.
- Say that carry identity is not disjointness.

**Severity**: Major
**Confidence**: 4 — core expertise: alias analysis and runtime dependence tests; case and hard-link behaviour verified on this machine; the URL and shallow-copy cases come from reading the code.

### W4: The scheduling discussion is placed too narrowly, and "ideal" is measured against the pass's own stages
**Problem**: The packer is greedy, contiguous and stage-synchronous: every member of a stage joins before the next stage starts. That differs from list scheduling over the dependence DAG in two ways, and §5.6 names only the first (contiguity, S06):
- (a) **Barriers.** A successor of a short stage member must wait for the longest member.
- (b) **Greedy is not makespan-optimal even among contiguous partitions.** Take A=1 s, B=10 s, C=10 s, with A∥B, B∥C and A→C. Greedy packing gives {A,B},{C} = 20 s, whereas {A},{B,C} = 11 s.

Separately, the "ideal" speedup is defined as the sum of step times over "the critical path through effects' stages". This measures stage overhead, not distance from the parallelism the dependence graph allows. Yet the abstract and conclusion present "within 0.02× of ideal" as a headline.

**Evidence Anchor**: `text: §5.4 "Here “ideal” is the sum of step times divided by the critical path through effects’ stages."`

**Why it matters**: A compiler audience will read "ideal" as the DAG bound. As defined, the number cannot reveal what is lost to contiguity and barriers, which is exactly the limitation the report admits.

**Suggestion**:
- Rename the metric "stage-bound speedup".
- Add a column with the DAG critical-path bound computed from the recorded latencies, using the same dependence edges. This is cheap, since the latencies are already recorded.
- In §3.3, add a sentence that places the packer as a restricted, barrier-synchronous form of list scheduling, citing Graham 1969 and Kwok & Ahmad 1999 (below).
- Change "within 0.02× of ideal" in the abstract and conclusion to "adds no measurable overhead".

**Severity**: Major
**Confidence**: 4 — core expertise: scheduling; the measurement point needs no new runs beyond the critical-path computation.

### W5: Explicit `require_before` constraints are not dependence edges, so the pass can break IR-level ordering
**Problem**: `extract_concurrency` never reads `constraints:`. Probe: two independent GENERATE steps with `require_before: {before: x, after: y}` packed as `[['x','y']]`. The sequential lowering satisfies such constraints by authored order, so this is a regression the parallel lowering introduces. Table 1 shows "require_before broken: 0 (of 17)" in bold, but §5.6 concedes the 17 held only because other edges happened to order them. Hazard S10, which was designed to test this case, was not realized.

**Evidence Anchor**: `table: Table 1 — row "require_before broken (of 17)", effects = 0 shown in bold`

**Why it matters**: A pass that claims to make stages "safe to lower" must respect every ordering the IR states. Ignoring the constraints is a correctness hole, not only a precision loss.

**Suggestion**: Add each `require_before` (before, after) pair inside a chain segment to `deps`; this takes about five lines at `concurrency.jac` line 642. Remove the bold from Table 1 or add a footnote. Move this item from "Limitations" to "fixed".

**Severity**: Major
**Confidence**: 5 — verified by probe.

### W6: The shell reader allows options by default, so some options that run code or write files are read as plain reads
**Problem**: The report lists refused options (`find -exec`, `sed -f`, `cp -t`), but per-command options outside the value list are silently ignored by `_opts_and_operands`, and their arguments are treated as operands. With `command_effects` I got:
- `xxd in.bin out.hex`: `fs:read(out.hex)`, but it writes `out.hex`.
- `curl -D headers.txt URL`: `net:read(headers.txt)`; no file write is recorded.
- `pandoc --filter ./f.py …`: `fs:read(./f.py)`, but it runs arbitrary code.
- `zip -m a.zip f.txt`: no write of `f.txt`, which it deletes.
- `rg --pre ./sh …`: read effects only, but it runs a command.

**Evidence Anchor**: `text: §3.1 "operand-changing options (find -exec, sed -f, cp -t)"`

**Why it matters**: For a table-driven command model, refusal is sound only if the options are an allow-list. A deny-list of known-bad options cannot support a soundness claim.

**Suggestion**: Make the options of each command an allow-list (known flags and value options), and refuse any other option. Fix the `xxd` operand roles. Say in §3.1 that the table is trusted in the same way as the built-in table. Cite PaSh's command-annotation approach (below), which faces the same design choice.

**Severity**: Major
**Confidence**: 4 — core expertise; verified by probe. These options are less common in real skills than the Python idioms in W1.

### W7: Two descriptions do not match the code: top versus pure, and "carries equals upstream"
**Problem**:
- (a) §3.2 says "Top conflicts with everything". `_effect_pair_conflicts` returns *no conflict* when either side is `pure` (line 408 runs before the `proc` check at line 409). This is defensible: a pure step can only observe carries, which `_mutated_carries` covers. But the text is wrong, and an inferred, non-default `proc:exec` does not trigger the carry-mutation rule.
- (b) §5.1 says the `carries` stages "are exactly upstream's advisory stages". With `SIGIL_EFFECTS=0`, however, the WAR/WAW carry edges stay on (line 626 is not gated), so `carries` is stricter than upstream's RAW-only advice. Appendix probe p11 (carry WAR) shows this: `carries` is 5/5 correct, where upstream's advice would have staged the pair.

**Evidence Anchor**: `text: §5.1 "Its stages are exactly upstream's advisory stages, so it shows what acting on upstream's advice would do."`

**Why it matters**: (a) misstates the conflict relation. (b) makes the 81/310 figure a *lower* bound on what upstream's advice would cause. That direction is favourable to the authors, but the claim should be accurate.

**Suggestion**:
- Write "Top conflicts with every non-pure effect; a pure step can only observe carries, which unknown code is assumed to mutate."
- Write "equal to upstream's advice on all 18 IRs (verified), and stricter in general because WAR/WAW stay on". Alternatively, gate WAR/WAW under `SIGIL_EFFECTS=0`.

**Severity**: Minor
**Confidence**: 5 — read directly from the code.

### W8: The tracer result does not test the effects the lowering actually uses
**Problem**:
- The tracer counts `write_file` as "inferred as top" six times. In the pipeline, though, `write_file` takes its table effect `fs:write(path)`, not top (`_mark_builtin`). So the most-used built-in was checked against top, which covers everything, and its real entry was never checked (W2-iii).
- Audit hooks cannot observe in-memory carry mutation or Python-level global state, which is where W1's holes are.
- The report does not say whether the tracer compared *targets* after binding, or only kinds. A target comparison is what would catch the parameter-reassignment case.

**Evidence Anchor**: `text: §5.2 "No tool showed an effect the inference missed (0 of 83)."`

**Why it matters**: This bolded result is the only empirical support for soundness, and its scope is narrower than the sentence suggests.

**Suggestion**: Trace against the post-table, post-binding effect set the lowering uses. State that the tracer only sees operating-system-level events. Add the `toolib` built-in bodies to the traced set.

**Severity**: Minor
**Confidence**: 4 — inferred from §5.2 together with `concurrency.jac`; I did not open the tracer script.

### W9: The equivalence criterion and its runtime assumptions are not stated
**Problem**: Bernstein-style reasoning gives equivalence only for executions that do not fail, over the modelled state. Three things in the generated stage head fall outside that:
- **Exceptions.** The stage head runs every member and then re-raises the first error (`compiler.jac`, `_ilp_errs`). If an earlier member raises, later members have already performed their writes, which sequential execution would never have done.
- **Order of external writes.** Network writes and channel messages to different targets are observable in their order, but the order is not preserved.
- **Shared harness state.** The safety argument also assumes that the harness code inside each body is thread-safe: `_tui_*`, `_progress`, byLLM and the retry machinery. The authors already found and fixed one violation of that assumption (`_nothink_push` moved to thread-local storage, `osp_runtime.py.txt` around line 1199).

**Evidence Anchor**: `absence: §3.2–§4 — expected a statement of the correctness criterion and its assumptions (exception-free runs, thread-safe harness, unobserved order of external writes); checked §3, §4, §5.1, §5.6, Conclusion`

**Why it matters**: "Correct" in §5.1 means byte-equal files and report on successful runs. Readers will take "safe" to mean more than that.

**Suggestion**: Add a three-sentence "Correctness criterion and assumptions" paragraph to §3.2. Optionally, make a stage sequential when more than one member has an externally visible write (`net:write` or top).

**Severity**: Minor
**Confidence**: 4 — core expertise; the exception behaviour was read from the emitter.

### W10: Related work leaves out the closest prior art, and the DPJ and LLMCompiler contrasts are slightly overstated
**Problem**: Related work is one paragraph with four citations. It leaves out:
- **PaSh/POSH**, which annotate shell commands with parallelizability and I/O classes. This is directly analogous to the shell table.
- **Rehearsal**, which checks whether file-system effects of configuration resources commute. This is analogous to the fs effect conflicts.
- **Runtime dependence testing and loop versioning** (LRPD, inspector-executor), which the alias guard is an instance of.
- **List scheduling** (Graham 1969; Kwok & Ahmad 1999).
- **Purity/side-effect analysis** (Sălcianu & Rinard 2005).
- **SkillRT**, which the `concurrency.jac` header credits for the DLP/ILP/TLP framing of skill parallelism.

The DPJ sentence omits the key difference: DPJ *proves* non-interference by type checking region-path lists, whereas this work combines conservative inference, trusted declarations and a runtime test. The LLMCompiler contrast ("verified, not trusted") overstates the case, given W2.

**Evidence Anchor**: `absence: §2 "Related work" and references.bib — expected shell-parallelization, runtime alias-test, list-scheduling and file-effect-commutativity prior work; checked §2, §3, §5.6, references.bib (8 entries)`

**Why it matters**: Without these, readers cannot see which parts are new (applying effects to model-generated agent IR, with replay-based race validation) and which are standard (versioning with an alias check, command annotation tables).

**Suggestion**: Add two or three sentences and four to six citations (list below). Describe DPJ as "statically proven non-interference" and this work as "conservative inference plus runtime versioning, with an explicit trust base".

**Severity**: Minor
**Confidence**: 4 — core expertise in the literature; bibliographic details below, with uncertainty flagged.

---

## Detailed Comments *

### Title & Abstract
- The title is accurate. The abstract's "treats code it cannot read as touching everything" contradicts §3.1, where an unreadable tool with a declaration keeps that declaration. Write "…as touching everything unless it declares its effects (then trusted and flagged)".
- "Every task is within 0.02× of its ideal speedup": see W4.

### Introduction
- The motivation (Figure 1) is clear and correct: carries do not capture external state. The second contribution bullet should name the trust base and the alias-guard assumptions.

### Literature Review / Theoretical Framework
- Framing the conflict rule as Bernstein's conditions over two name spaces (carries and external resources) is right. It is valid only when effect sets *over*-approximate the true read/write sets, which is the property W1, W2 and W6 show to fail in places. State it as a conditional: "if inferred effects over-approximate, stages are Bernstein-independent".
- Positioning and missing work: W10.

### Methodology / Research Design
- §3.1 Python: W1. Target resolution is a single-assignment, constant/parameter propagation. It is sound only if parameters are also checked for reassignment.
- §3.1 shell: W6. Treating `cd` as making later relative paths `*` is good. Tracking a quoted separator such as `";"` as an operator only adds effects, so it is sound.
- §3.1 built-ins and model steps: W2. "A semantic step with no tools is pure" is reasonable at the IR level. It does assume byLLM calls and the harness wrappers are thread-safe (W9).
- §3.2 static edges: correct as implemented. Parameter binding through `_bind_args_rec` is a real improvement over name matching. The single-read heuristic is handled safely, because the `"?"` parameter keeps the stage sequential.
- §3.2 alias guard: W3.
- §3.3: Packing is limited to members whose bodies are free of `visit`/`return`/`spawn`/`flow`/`wait`/`report` (`_stage_safe`), and chains break at BRANCH/LOOP/PARALLEL/RETURN, guarded edges and human gates. That treatment of control flow is sound. Exceptions are the remaining control-flow interaction (W9).

### Results / Findings
- The static oracle results and the replay correctness tables are convincing *for this workload*. As §5.6 notes, the races measured come from S05 and S07 and their variants. None of the W1/W2/W6 holes is exercised by the workload, so 310/310 should not be read as evidence of soundness in general.
- "Inference alone suffices" (declarations stripped give identical stages on 13 IRs) is a nice result. Consider making it the default: ignore declarations wherever code exists.

### Discussion
- §5.6 is honest. Add the trust base (W2), the guard assumptions (W3) and the correctness criterion (W9). Move `require_before` from a limitation to a fix (W5).

### Conclusion
- "Our lowering was never wrong" is accurate for the runs. "Without effects … wrong in 81 of 310" is a lower bound on upstream's advice (W7b). Drop "within 0.02× of ideal" or redefine it (W4).

### References
- The 8 entries are correctly formatted for what they cite. Bernstein 1966 lacks a DOI; I believe it is 10.1109/PGEC.1966.264565, but please check it. `sigil2026` duplicates arXiv information in both `eprint` and `howpublished`.
- Suggested additions. I am confident these works exist; where I am unsure of pages or DOI, I say so.
  1. Nikos Vasilakis, Konstantinos Kallas, Konstantinos Mamouras, Achilles Benetopoulos, Lazar Cvetković. "PaSh: Light-touch Data-Parallel Shell Processing." *EuroSys 2021*, ACM, pp. 49–66. DOI 10.1145/3447786.3456228. (Pages and DOI from memory; please check.)
  2. Rian Shambaugh, Aaron Weiss, Arjun Guha. "Rehearsal: A Configuration Verification Tool for Puppet." *PLDI 2016*, ACM, pp. 416–430. (DOI not recalled with confidence.)
  3. Lawrence Rauchwerger, David Padua. "The LRPD Test: Speculative Run-Time Parallelization of Loops with Privatization and Reduction Parallelization." *PLDI 1995*, ACM, pp. 218–232.
  4. R. L. Graham. "Bounds on Multiprocessing Timing Anomalies." *SIAM Journal on Applied Mathematics* 17(2):416–429, 1969.
  5. Yu-Kwong Kwok, Ishfaq Ahmad. "Static Scheduling Algorithms for Allocating Directed Task Graphs to Multiprocessors." *ACM Computing Surveys* 31(4):406–471, 1999.
  6. Alexandru Sălcianu, Martin Rinard. "Purity and Side Effect Analysis for Java Programs." *VMCAI 2005*, LNCS 3385, Springer, pp. 199–215.
  7. Jean-Pierre Talpin, Pierre Jouvelot. "Polymorphic Type, Region and Effect Inference." *Journal of Functional Programming* 2(3):245–271, 1992. (Optional: places Lucassen–Gifford in a line of *inference* work.)
  8. Randy Allen, Ken Kennedy. *Optimizing Compilers for Modern Architectures: A Dependence-based Approach.* Morgan Kaufmann, 2001/2002. (A standard reference for dependence-based parallelization and versioning.)
  9. SkillRT: credited in `concurrency.jac` for the DLP/ILP/TLP framing of skill parallelism. I cannot supply verified bibliographic details, so please cite the source the code comment refers to.

---

## Questions for Authors *

1. Did the audit-hook tracer compare the inferred effects or the effects the lowering actually uses (after the built-in table and parameter binding)? Did it compare *targets*, such as resolved paths, or only effect kinds?
2. How was thread safety of the harness code inside stage bodies established, beyond the `_nothink` fix: byLLM client calls, `_tui_*`, `_progress`, retry and call-cap counters?
3. When a stage member raises, the head still lets the other members finish and then re-raises the first error. Does any IR in the corpus rely on a failing step stopping later side effects? Would you accept a rule that a stage holds at most one externally visible write?
4. Of the 30 − 22 = 8 independent oracle pairs that `effects` does not co-stage, how many are lost to contiguity or barriers and how many to precision? What is the DAG critical-path bound for S01, S02 and H00 from the recorded latencies?

---

## Minor Issues

### Language / Grammar
- Figure 1 caption: "(after the project proposal, slide 2)" reads like an internal note; drop it or cite the proposal properly.
- §3.1 "Unknown becomes top." stands alone after a list; merge it into the sentence above.

### Citation Format
- `sigil2026`: arXiv information is duplicated in `eprint` and `howpublished`.
- `bernstein1966`: add the DOI, after checking it.

### Figures and Tables
- Table 1: footnote the `require_before` row (W5); give the oracle's denominators per IR in the artifact.
- Table 3: replace "(same)" with numbers; add a DAG-bound column (W4).
- Listing 1: show the `_ilp_errs` re-raise, which is relevant to W9, instead of `...`.

### Layout
- Related work sits inside "Background" as one paragraph. A separate short section would make the positioning (W10) easier to read.

---

## Criterion-Bound Judgements *

Calibration status: `NOT_CALIBRATED`

| Dimension | Criterion source | Judgement | Evidence anchor(s) | Rationale | Uncertainty / scope limit | Decision bearing? |
|---|---|---|---|---|---|---|
| Originality | quality_rubrics.md (Originality) | MEETS | §1 contributions; §2 | Applying conservative effect inference and versioned stage lowering to a model-authored agent IR is new in this setting. The pieces are standard. | Novelty relative to SkillRT not assessable without the citation | No |
| Methodological Rigor | quality_rubrics.md (Methodological Rigor) | PARTLY_MEETS | W1, W2, W3, W5, W6 | The evaluation design is rigorous. The static analysis's soundness claims exceed the mechanism, as several probes show. | Probes run on copies of the authors' modules in a scratch directory | Yes |
| Evidence Sufficiency | quality_rubrics.md (Evidence Sufficiency) | PARTLY_MEETS | Tables 1–2; W8 | Strong for the workload's races. The tracer does not cover the effects actually used or in-memory state. | Did not rerun the evaluation | Yes |
| Argument Coherence | quality_rubrics.md (Argument Coherence) | PARTLY_MEETS | Abstract vs §3.1 (W2); §5.4 "ideal" (W4) | The abstract contradicts §3.1 on unreadable code. "Ideal" does not mean what readers will assume. | — | Yes |
| Writing Quality | quality_rubrics.md (Writing Quality) | MEETS | whole manuscript | Clear and precise, with an accurate code description apart from W7. | — | No |
| Literature Integration | quality_rubrics.md (Literature Integration) | PARTLY_MEETS | W10 | The core citations are right, but the closest prior art (PaSh, Rehearsal, runtime alias tests, list scheduling) is missing. | — | No |
| Significance & Impact | quality_rubrics.md (Significance) | MEETS | §5.4 (outside my focus) | Shows that effect information is necessary for acting on G6_PAR advice. | Speedup is outside my focus | No |

**Recommendation rationale**: Three criteria bear on the decision: methodological rigor (W1, W2, W3, W5, W6), evidence sufficiency (W8), and argument coherence (W2, W4). Each is repairable within the page budget:
- narrow "sound by refusal" to a stated fragment, and name the trust base;
- make about five small code changes: alias-aware `carry:write` and parameter reassignment in `effects.jac`; trusting declarations at lines 313 and 356 of `concurrency.jac`; `require_before` edges; and the `send_message`/`write_file` table entries;
- add inode and case checks to the guard;
- rename "ideal" or add the DAG bound.

The empirical results do not need new runs, beyond recomputing the DAG bound and, ideally, adding probes P3 and C1. Hence Major Revision rather than Reject.
