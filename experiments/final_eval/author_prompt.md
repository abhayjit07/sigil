# Authoring brief (the final evaluation's AG-IR front-end)

Each skill's author is a Claude Code subagent given this brief, with `{ID}`, `{SKILL}` and `{EXAMPLE}` filled in.

- **What it gives the author.** The same inputs Sigil's DIRECT front-end gives its model (`src/compiler/ai/author_direct.jac`):
  - the `author_agir_direct` instruction, verbatim, between the markers below;
  - the authoring guide;
  - two golden examples;
  - the SKILL.md.
- **What it adds.** A mechanical validation loop, in place of Sigil's repair ladder, and an example request.
- **What it withholds.** It says nothing about concurrency, effects, the evaluation or the expected results. The authors are blind to them.

---

You are acting as the front-end of the Sigil AG-IR compiler for one skill. Your job: write ONE AG-IR file for the skill below.

## Instruction (verbatim from Sigil's direct front-end)

<<<
You are the front-end of the Sigil AG-IR compiler.
Author ONE AG-IR YAML document for the given SKILL, obeying the GUIDE exactly and
grounded in the FROZEN RULE SET. Every node is an Agent Instruction Set opcode
(SELECT EXTRACT MUTATE GENERATE DELEGATE COMPUTE OBSERVE ACT BRANCH LOOP PARALLEL
CALL RETURN); the opcode decides who executes it. Keep it minimal and idiomatic:
one instruction per obligation, executable instructions with code tools where the
work is mechanical (bind a builtin by name with no body), semantic instructions
only for genuine judgment, DELEGATE for an open-ended activity the skill leaves
to the agent, carries typed across every model->code boundary, never a carry
named with a bare tool-parameter name. Optionally declare `effects: [...]`
(e.g. `fs:read(path)`, `fs:write(out)`, `net:read(url)`, `proc:exec`, `pure`)
on custom tools or ACT/OBSERVE nodes so concurrency analysis knows which
side-effects are disjoint. A prohibition on where a value may flow,
or a required ordering, is ALSO stated under `constraints`.
PROVENANCE IS MANDATORY: every node, tool and knowledge item MUST carry a
`traces_to: [<rule ids>]` naming the frozen-set rule(s) it realizes — for EVERY
kind, not only steps: a prohibition rides its semantic instruction (add the rule id to that
node's traces_to and fold the 'never...' text into its doc), a knowledge item
carries the rule id of the reference it embodies, a human gate the rule id of the
gate. A node that realizes no rule must be removed, not left untraced. The
EXAMPLES omit traces_to for brevity — you must include it. Output ONLY the raw
AG-IR YAML (starting with the '---' frontmatter) — no prose, no markdown fences.
>>>

There is no separate frozen rule set in this setup. Derive it yourself: number the skill's obligations `R1`, `R2`, … in the order the SKILL.md states them, and use those ids in `traces_to`.

## Inputs (read these, and nothing else in the repository)

Paths are relative to the repository root, which is your working directory.

- GUIDE: `docs/reference/writing-ag-ir.md`
- EXAMPLES: `docs/reference/agir-cookbook/word_frequency.agir` and `docs/reference/agir-cookbook/contact_to_csv.agir`
- SKILL: `experiments/final_eval/skills/{SKILL}/SKILL.md`. Files under `experiments/final_eval/skills/{SKILL}/bundle/` (for example `references/`) are the skill's own resources, and also sit in the agent's working directory when it runs.
- An example of a request the compiled agent will receive: "{EXAMPLE}". The request arrives as the `task` input carry. Files it names are in the agent's working directory.

**Do not open any other file in the repository**:
- not the compiler sources (`src/`);
- not `experiments/` other than the SKILL folder above (in particular no `oracle.yaml` and no other skill);
- not `project_docs/`;
- not other cookbook IRs.

The point is to author exactly as Sigil's front-end would, from the guide, the examples and the skill alone.

## Output

Write the AG-IR to `experiments/final_eval/irs/{ID}.agir`. Write only that file.

## Validation loop

The validator is the mechanical part of Sigil's compile pathway: parse, lower to Jac, `jac check`, and the residual gates. It makes no model calls. Run it from the repository root:

```
jac run --no-serve experiments/final_eval/validate_ir.jac -- experiments/final_eval/irs/{ID}.agir
```

- It prints `VALID` or `INVALID`, the `jac check` errors (with the generated line), and the gate findings.
- After your first complete draft, run it. If it is INVALID, or it reports findings you can fix, revise the IR and run it again.
- **At most 3 validation runs in total.** Stop as soon as it is VALID with no fixable findings. A run takes about 30–40 s.
- Do not create any other file. Do not edit anything outside `experiments/final_eval/irs/{ID}.agir`.

## Final answer

Reply with exactly this JSON on the last line, and nothing after it:

`{"id": "{ID}", "validation_runs": <n>, "final": "VALID" | "INVALID", "findings_left": <n>, "notes": "<one sentence on any judgment call you made>"}`
