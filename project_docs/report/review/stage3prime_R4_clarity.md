# Clarity review, Reviewer 4 (second round)

- **Report:** "Parallelizing AG-IR with Effect Inference", `main.pdf`, 6 pages. The body ends on p. 5.
- **Read for Part A:** the Sigil paper and the report PDF (text and page images). `main.tex` was used only to check one figure axis.
- **Order:** sections 1–5 and 7 were written before I read the findings of the previous review. Section 6 was added afterwards, along with C18 and a few small wording fixes.

## 1. Recommendation

**Minor revision** (clarity only). **Confidence: 4/5.**

I could follow the idea and the method after one reading. What slowed me down was mostly in §5: configuration names that read like ordinary words, counts that do not obviously add up, and two places where the report seems to contradict itself. Everything below can be fixed by changing words, tables or one figure axis. Nothing needs new data. I cannot check whether the numbers are right, only whether I can understand them.

## 2. The main idea and results in my own words

Sigil turns a written agent skill into a program that runs its steps one after another. Sigil can already tell which neighbouring steps pass no data to each other, but it only prints this as advice, because two such steps may still write the same file. The authors read each tool's Python or shell code to work out which files, URLs and environment variables it touches. Steps that share no data and no conflicting resource are grouped into a "stage" and run at the same time. If two paths might turn out to be the same file, a check just before the stage runs decides between parallel and sequential. They recorded the model's answers once and replayed them, so any difference in output is a race. Their version was correct in all 310 of its runs. The same grouping without reading tool code was wrong in 81 of 310. Average speedup on the tasks where a stage contains a model call is 1.44×, but only 5–9% on the one real skill.

**Where I was unsure:** what effect inference itself buys. All the measured speedup comes from model calls that need no code reading, and the report says a simple rule ("run tool-free model steps in parallel, everything else in order") would have done as well on this workload. I think the claim is that inference lets *tool* steps run in parallel safely, which matters when tools are slow, and that this is shown only with 1-second probes. I had to put that together from p. 1, p. 4 and p. 5 (see C2).

## 3. Findings from the fresh read

### Section by section

| Section | Easy | Where I stumbled |
|---|---|---|
| Abstract (p1) | Problem, method and the one honest limit | "Over 1,240 replayed runs … correct in all 310 of its runs" (C3); "replayed" is not explained |
| §1 (p1) | The `output.json` example with Figure 1 is the best explanation in the report | The contributions do not say what was found; "skill adherence" is not needed |
| §2 (p1–2) | AIS groups, what a stage is | Five Jac words (`visit`, `disengage`, `spawn`, `flow`, `wait`) in two sentences; "Upstream AG-IR" before "upstream" is defined |
| §3.1 (p2) | κ:μ(t) and Table 1 | Two meanings of "unknown" (C7); the "known gaps" block uses "the guard" and "the tracer" before either is introduced (C8) |
| §3.2–3.3 (p2–3) | The clearest part of the method: edge, guard pair, fallback | Little |
| §4 (p3) | Lowering a stage; exception behaviour | The second bug adds little |
| §5.1 (p3) | Record and replay | Who wrote what, and how many IRs (C5, C6) |
| §5.2 (p4) | The S03 explanation | "keeps 22 of the 25 independent pairs carries runs in parallel" (C1) |
| §5.3 (p4–5) | The split of 310 runs; the honest "modest evidence" | The same names problem; "28 of 60" (C11); probes cited before they are introduced (C12) |
| §5.4 (p5) | The story of S07 is concrete and useful | "three stages … then each append on its own" (C10) |
| §5.5 (p5) | Short and plain | "The data-parallel map from the proposal"; S09 as a hazard (C5) |
| §6 (p5) | First sentence | "Speed was unchanged … up to 2.79×" (C9) |

### Findings, most harmful first

**C1. Configuration names look like ordinary words.** (§5 throughout, p3–5)
- "effects puts none of them together and keeps 22 of the 25 independent pairs carries runs in parallel" (p4)
- "upstream and seq, which run every step in order, and effects are correct in all 310 of their runs" (p4)

The names are set in a sans font that is hard to tell from the body text at print size. Because "effects" and "carries" are also the report's two main ideas, sentences become garden paths.

*Rewrite:* use names that cannot be mistaken for nouns, e.g. **Sigil**, **Sequential**, **Carries-only**, **Full**. For example: "Full puts none of these pairs together. It still runs 22 of the 25 independent pairs that Carries-only runs in parallel." Also: "Sigil, Sequential and Full were correct in all 310 of their runs. Carries-only failed 81 times."

**C2. What effect inference buys is clear only on page 5.** (Abstract p1, §1 p1, §5.3 p5)
"A much simpler policy … would therefore match effects on this workload, in both speed and correctness." This is the most important thing for judging the work, and the introduction never says it. The abstract comes close ("all of the speedup comes from model calls") but does not draw the conclusion.

*Rewrite* (end of §1): "On our workload the speedup comes from model calls, and a simpler rule that runs only model calls in parallel would match it. What effect inference adds is the ability to run tool steps in parallel safely. Our tools are too fast to show this as a speedup, so we show it with small probes whose steps take 1 s." In the abstract, change "reading tool code pays off when tools themselves are slow" to "reading tool code pays off when tools are slow, which we show with 1 s probes."

**C3. 1,240 and 310 are not connected.** (Abstract p1, §6 p5)
- "Over 1,240 replayed runs with random launch orders, our lowering was correct in all 310 of its runs."
- "In 1,240 replayed runs, our lowering was never wrong" (p5)

A first-time reader does not know there are four configurations, so 310 of 1,240 looks like a 25% success rate. "Replayed" is not explained either.

*Rewrite:* "We recorded the model's answers once, then ran four versions of the compiler 310 times each on the recorded answers, starting each stage's steps in random order. Ours was correct in all 310 runs."

**C4. Appendix A contradicts itself about model calls.** (App. A p6, §5.3 p5)
"Probes make no model calls" is followed by p7 "two model calls" and p13 "three model calls". §5.3 also uses them: "2.91× for three".

*Rewrite:* "Probes call no real model. In p7 and p13 a model step is simulated by a 1 s sleep." (If that is right; only the authors can say.)

**C5. "Hazard" means three different things.** (§5.1 p3, §5.3 p4, §5.5 p5, App. C p6)
- §5.1 defines it per task: "Tasks whose oracle lists a true conflict are hazard tasks." But oracles are per skill, so is S07 task #0, whose two files differ, a hazard task?
- §5.3 lists "the hazard tasks S05, M1 and S05s", leaving out S07.
- App. C marks S05, S06, S07, S08 and S10 "(hazard)".
- §5.5 says "four of its pre-registered hazards never appeared in the IRs (S06, S08, S09, S10)". S09 is not marked as a hazard in App. C.

*Rewrite:* use one word per idea. Put in App. C a column "Conflict in the skill text" (yes/no) and another "Conflict in the IR" (yes/no). In §5.3 say "the tasks whose IR really conflicts". In §5.5 say "In four skills (…) the conflict we planned did not survive into the IR, because the agent ordered those steps itself." Check whether S09 belongs in that list.

**C6. The workload description is out of order and hard to count.** (§5.1 p3)
Facts about the oracles come in three places (before the list of extra IRs, after the agents, and in "We wrote the 11 synthetic skills …"). The counts 12, 13, 17 and 18 IRs appear in different places. "No IR was edited by hand" sits next to M1 ("every tool falsely declared pure") and S05s ("a 50 ms sleep inside each update"), which sound like hand edits, and M1 is then counted as "agent-authored".

*Rewrite:* (1) Skills and IRs: "We use 18 IRs. Twelve were written by fresh Claude Code agents from the skill text (S01–S11 and H00). Two are modified copies of S05: M1 … and S05s …. H00r is Sigil's own IR of the hipaa skill, and three are examples shipped with Sigil (R_grep, R_wp and, if this is right, R_contact, which is not replayed)." (2) Oracles: how they were written, mapped and extended, all in one paragraph, including that no person reviewed them. (3) Say plainly who made M1 and S05s.

**C7. "Unknown" and "unreadable" each cover two cases.** (§3.1 p2, §5.2 p4)
"∗ means unknown" is an unknown *target*. "It answers 'unknown'" and "Unlisted commands … are unknown" mean the whole tool is *top*. "Seven are inferred unknown" is again top. "Code that cannot be read" sounds like missing code, but S09's PyYAML tool seems to count as unreadable only because of the library it imports.

*Rewrite:* keep ∗ for targets and always say "top" for the whole tool: "The pass gives top when it sees any of the following." For declarations: "If inference gives top, the pass uses the declaration if there is one and flags it unverified; otherwise the step stays top." §5.2: "Seven tools come out as top."

**C8. "What we trust, and known gaps" comes too early and its first bullet is hard to parse.** (§3.1 p2)
- It uses "the guard" before §3.2 defines it.
- It calls the §5.2 sandbox run "the tracer"; §5.2 never uses that word.
- "a method called on a value that is not a parameter is assumed to have no outside effect, even when that value is part of a parameter" took me three readings.
- "which a reviewer found by probing our code after the evaluation" leaves me asking which reviewer.

*Rewrite:* move the gaps into §5.5, which already points back here ("the inference has known gaps (§3.1)"). Keep one sentence in §3.1. First bullet: "a call on something taken out of a parameter, such as `f = p.file; f.write(x)`, is missed." "We found these after the evaluation by testing small examples."

**C9. The conclusion's key sentences are stacked, and one reads as a contradiction.** (§6 p5)
- "Speed was unchanged where parallelism is safe: up to 2.79× on a synthetic skill …" "Unchanged" followed by speedups made me stop. It means unchanged compared with carries.
- "In 1,240 replayed runs, our lowering was never wrong, including all 55 runs …, while the same stages without effects were wrong in 81 of 310 runs, 28 of 60 of them on skills that conflict as written" holds five numbers in one sentence.

*Rewrite:* "Our lowering was correct in all 310 of its runs. Without effects, 81 of 310 runs were wrong. Where parallel running is safe, ours is as fast as the version without effects: 1.44× on average over tasks with a model call in a stage, and up to 2.79×. The real hipaa skill gains only 5–9%."

**C10. The S07 stage count is ambiguous.** (§5.4 p5)
"So effects has three stages: the article read with the two path lookups, then the two model calls, then each append on its own." I count four groups. "The speedup was the same" does not say the same as what. "The article read with the two path lookups" also made me wonder whether the read depends on a path lookup.

*Rewrite:* "So Full runs two parallel stages, first the article read with the two path lookups, then the two model calls, and then the two appends one after the other." and "The speedup was the same as under Carries-only (1.59–1.79×)."

**C11. "28 of 60 runs of S05 and S07" does not match the workload table.** (§5.3 p4; repeated in §6)
By App. C, S05 has 40 runs and S07 has 30, which is 70. The 60 leaves out S07's first task, whose files differ. Only Table 4 hints at this.

*Rewrite:* "28 of the 60 runs of the tasks that conflict as written: both S05 tasks and the two S07 tasks that write one file."

**C12. The speedup paragraph uses probe results before the probes are described.** (§5.3 p5)
The probes get one sentence on p. 4. Then "(p6) … (p10) … (p15)" appear one paragraph before "Thirteen one-mechanism probes (Appendix A)". "Skills whose tools call networks or run builds would show this" is a guess written as a fact.

*Rewrite:* put the probes paragraph first, then "Where the speedup comes from". End with: "Skills whose tools call networks or run builds could gain from this; our workload has none."

**C13. The speedup text and Table 5 do not quite cover the claim.** (§5.3 p4, Table 5 p5)
The text speaks of "all 14 tasks" and a 1.44× mean, but Table 5 shows 12 tasks (no S06). The caption "All rows are model-stage tasks" made me think the table was complete. "2.79× for three review passes (S01)" is only task #0; task #1 is 2.03×.

*Rewrite:* add an S06 row (about 1.0×), or add to the caption "S06 (two tasks, no speedup) is left out". In the text: "2.03–2.79× for three review passes (S01)".

**C14. The "stage bound" definition is hard to picture.** (§5.3 p4)
"the sum of step times divided by the longest path through our stages". A path through stages is not defined.

*Rewrite:* "the time of all steps run in order, divided by the time when each stage takes only as long as its slowest step."

**C15. Project words used as if the reader knew the project.**
- "Upstream AG-IR" (p1) and "the upstream greedy pass" (p3), before "upstream" is defined in §5.1. Say "unmodified Sigil".
- "The data-parallel map from the proposal is not lowered" (p5). The reader has not seen the proposal. Say: "We planned to run the iterations of a loop in parallel and did not."
- "pre-registered hazards" (p5). Say "conflicts we planned".
- "All test suites pass on the final tree" (p5). Say "on the final code". App. B also reports "one known worker crash", so "all pass" needs "apart from one crash that the unmodified version has too".
- "Our test switch" (p3). Say "For testing, we shuffle the launch order".
- "Probe numbers follow the benchmark's history; p9, p12 and p14 are not part of it." (p6) Just renumber the probes, or cut the sentence.
- The commit hash in §5.1 and reference [9] adds nothing in the body; the version number is enough.
- `_ilp_` in Listing 1 is never explained. Say in the caption what the two helper functions do.

**C16. Figure 2's bars start at 0.9, not at 1.** (p4)
A task with no speedup (S06) still shows a visible bar. The legend also draws two bars and two ticks. *Fix:* start the axis at 1.0, or draw a line at 1 labelled "same as Sigil". Say in the caption that the ticks nearly touch the bars because the measured speedup is within 0.02× of the bound.

**C17. Table 1's "carry" row is unexplained.** (p2)
Why is appending to a parameter a "carry" write? The missing step is that the tool is handed the carry's own object. *Fix:* add to the caption "Changing an argument in place changes the carry passed in, so it counts as a write to that carry." The headers "read from" / "write from" would be clearer as "example read" / "example write".

**C18. Who added the `effects` field?** (§2 p1, §5.1 p3; noticed while checking W5)
§2 says "This project adds an optional effects list on a step or a tool". §5.1 says "Sigil's authoring instructions do let an author declare effects, and the agents often did", right after "The agents were told nothing about our analysis". If the field is new, the agents must have seen instructions that this project changed.

*Rewrite:* say which it is. For example, if this is true: "We added a short description of the effects field to Sigil's authoring instructions; it says nothing about our analysis or the hazards."

**Small points**
- §2: the control nodes that cut segments are "(BRANCH, LOOP, PARALLEL, RETURN)", but the AIS list also has CALL. Say whether CALL cuts a segment.
- §1: "Sigil reports up to 100% measured skill adherence" is undefined and not needed. Cut it.
- §1: the contributions name `flow`/`wait` before §2 explains them, and the list is split around Figure 1. Say "a parallel lowering to Jac".
- §5.2: "Sigil does attach a manual … caution" means a note asking a person to check. "Across those 13 IRs there are 12 stages" should say these are the stages with effects on.
- §4: "Two bugs we hit". Late binding explains why Listing 1 picks methods by index; the shuffled fallback could be cut.
- Table 3 says "of 30" independent pairs, but the text speaks of "the 25 independent pairs". Say once that the other 5 are never grouped by any version.
- Table 3's last row shows 3 `require_before` pairs in one stage under carries. Say whether these caused any of the failures.
- §5.1: "when its report and every file it wrote are byte-equal". Say that the report is the agent's final answer.
- Task numbering (#0, #1) is never explained. Add "#0 is the skill's first task" to Table 4's caption.

### Can each figure, listing and table be read alone?

| Item | Verdict |
|---|---|
| Figure 1 | Mostly. Add to the caption "Carries are Sigil's typed variables", because the figure is read before the text defines them. |
| Listing 1 | Yes for someone who knows futures, once `_ilp_distinct` and `_ilp_order` are named in the caption. The comments help a lot. |
| Figure 2 | Yes, apart from the axis start and legend (C16). |
| Table 1 | Not the carry row (C17). |
| Table 2 | Nearly. Top is missing: add a row "either effect is top → static edge". |
| Table 3 | Yes. The "advice" and "carries" columns are identical, and the caption says why. |
| Table 4 | Yes, once "#0" is explained. |
| Table 5 | The caption should say S06 is missing (C13). |
| App. A | No: "make no model calls" contradicts p7 and p13 (C4). |
| App. C | Mostly, but see "hazard" (C5). "SIGIL example IR" for R_grep and R_wp says nothing about what they do. |

## 4. The new additions

| Addition | Clearer or just longer? | Verdict |
|---|---|---|
| "Where the speedup comes from" (§5.3, p5) | Clearer. It is the most honest and most useful paragraph in §5. | **Keep**, shorten the list of five sources, move after the probes (C12), and repeat its one-line point in §1 (C2). |
| "What we trust, and known gaps" (§3.1, p2) | The content is valuable; the place and the first bullet hurt. | **Shorten and move** to §5.5. Leave one sentence in §3.1 (C8). |
| Split of the 310 correct runs (§5.3, p4) | Clearer. It says that only 55 runs really test running a writing step beside another step. The numbers add up. | **Keep.** Optionally make it a 4-row table and cut the item list. |
| How the workload was made (§5.1, p3) | Needed for trust, but longer than it needs to be because it is out of order. | **Shorten and reorder** (C6). |
| Figure 2 (p4) | Clearer. One look shows that model calls give all the gain. It repeats Table 5. | **Keep**, fix the axis (C16). If space is short, move Table 5 to the appendix rather than cutting the figure. |
| Worked example S07 (§5.4, p5) | Clearer. It is the only place where a declaration, ∗, a static edge, the guard and a real failure appear together. | **Keep**, fix the two unclear sentences (C10). |

Overall the additions make the report clearer, not just longer. Two of them (gaps, workload) need moving or tightening.

## 5. Terms

| Term | First use | Defined where | Comment |
|---|---|---|---|
| carries | Fig. 1 caption, p1 | §1, p1 | Figure is read first; add a few words to the caption |
| upstream | §2, p1 | §5.1, p3 | Used twice before definition (C15) |
| semantic instruction | §1, p1 | §2, p1 | Fine |
| skill adherence | §1, p1 | never | Cut |
| harness | §1, p1 | never | Say "program" |
| `flow`, `wait` | §1, p1 | §2, p1 | Late; say "parallel lowering" in §1 |
| replayed runs | Abstract, p1 | §5.1, p3 | Add a few words in the abstract (C3) |
| unknown | §3.1, p2 | two meanings | C7 |
| unreadable code | §3.1, p2 | only by example | C7 |
| the guard | §3.1 gaps bullet, p2 | §3.2, p2 | Forward use (C8) |
| the tracer | §3.1, p2 | never under that name | Say "the sandbox run (§5.2)" |
| carry effect kind | Table 1, p2 | never explained | C17 |
| hazard task | §5.1, p3 | §5.1 | Used in three ways (C5) |
| oracle | §5.1, p3 | §5.1 | Good |
| task, correct run | §5.1, p3 | §5.1 | Good |
| carries / effects (configurations) | §5.1, p3 | §5.1 | Defined, but clash with ordinary words (C1) |
| stage bound | Fig. 2 caption, p4 | §5.3, p4 | Definition hard to picture (C14) |
| model-stage task | Table 5 caption, p5 | §5.3 (as "tasks with a model call in a stage") | Use one form |
| probe | §5.3, p4 ("The probes (Appendix A)") | App. A | Fine, but p6/p10/p15 come early (C12) |
| pre-registered | §5.5, p5 | never | C15 |
| the proposal, data-parallel map | §5.5, p5 | never | C15 |
| R_grep, R_wp | §5.1, p3 | never (what they do) | One phrase each in App. C |
| `_ilp_`, `_stg_` | Listing 1, p3 | `_stg_` in §4; `_ilp_` never | Explain in caption |

## 6. Check against the previous clarity review

| ID | Issue then | Now | Where, and what is left |
|---|---|---|---|
| W1 | Rule for unreadable code stated two ways | **Resolved** | Abstract p1, §3.1 p2 and §6 p5 now agree; S09 is named as the one case. Left: "unreadable" is a loose word (C7). |
| W2 | When the alias guard fires | **Resolved** | Table 2 p3; "concrete" defined §3.1 p2; what is compared, and that the whole stage falls back, §3.2 p2. |
| W3 | Workload cannot be rebuilt | **Partly** | App. C p6 gives 17 + 1 IRs, 33 tasks and the 14 tasks in the mean; "task" is defined §5.1 p3. Left: who made M1 and S05s, what R_grep and R_wp do, which conflicts appeared in the IR (C5, C6). |
| W4 | Jac execution model missing | **Resolved** | §2 "Lowering to Jac" p1. |
| W5 | AG-IR syntax never shown | **Resolved** | Figure 1 p1; `require_before` explained §2 p1. Left: who added `effects` (C18). |
| W6 | Repository names used as explanations | **Resolved** | `G6_PAR`, `raise2`, `_ilp_same` and file names are gone from the body; test counts explained in App. B p6. Left: `_ilp_` in Listing 1 and some project words (C15). |
| W7 | "Ideal speedup" reads as optimal | **Resolved** | Now "stage bound", with the caveat, §5.3 p4. Left: the definition is hard to picture (C14). |
| W8 | Effect targets and top unexplained | **Resolved** | Table 1 p2; `proc:exec` and open modes §3.1 p2; `write_file` §5.2 p4. Left: the carry row (C17). |
| W9 | M1 counted as "natural" | **Resolved** | "28 of 60 … as written", M1 listed separately, §5.3 p4. Left: the 60 needs one more word (C11). |
| W10 | Small gaps in the setup | **Partly** | WAR/WAW in carries, H00 "an IR of" and hazard tasks are now stated, §5.1 p3. App. A still uses the first seq run, now with a reason given. Left: "hazard" is used inconsistently (C5). |
| W11 | Figure 1 and Listing 1 cannot stand alone | **Resolved** | Figure 1 shows the tool body; Listing 1 shows both fallback calls and explains `a_path`/`b_path`; exceptions are covered in §4 p3. |
| W12 | "Stage" never defined | **Resolved** | §1 p1. |

**Count:** 10 resolved, 2 partly, 0 not resolved.

| Minor issue | Now |
|---|---|
| 1,240 versus 310 in the abstract | **Not resolved** (C3); it is now in the conclusion too |
| "of 30" versus the text's 25 in the pair table | **Partly**: the text says which 25, the caption does not explain the gap |
| Two names for conflicting pairs | Resolved, Table 3 p4 |
| Which tasks enter the 1.44× mean | Resolved, App. C p6, but Table 5 leaves out S06 (C13) |
| Gaps in probe numbers | Partly: explained p6, but by "the benchmark's history" (C15) |
| Listing 1 print size | Not resolved, still very small, p3 |
| Language fixes ("carries" as a verb, double period, "None of the 7 was quiet", YAML keys followed by a period) | Resolved |
| "Shuffled fallback" as a fragment | Resolved, now its own bullet, p3 |
| Subprocess sentence and `contact_to_csv` | Resolved, removed or explained (App. C) |
| "Core" and "AI suites" undefined | Resolved, App. B p6 |
| S09 shows guard decisions but is listed as an unrealised hazard | Not resolved (C5) |

## 7. Changes that would help most, in order

1. **Rename the configurations** so no sentence reads "effects are correct" or "pairs carries runs" (C1).
2. **Say in §1 what effect inference adds and what it does not**: the measured speedup comes from model calls, a simpler rule would match it on this workload, and the gain from reading tool code is shown only with 1 s probes (C2).
3. **Fix the numbers a first reader trips on**: 1,240 versus 310 in the abstract and conclusion (C3, C9), 28 of 60 (C11), and 14 tasks versus 12 in Table 5 (C13).
4. **Remove the apparent contradictions**: "no model calls" versus p7 and p13 (C4), the uses of "hazard", including S09 (C5), and who added the `effects` field (C18).
5. **Tidy §3.1 and §5.1**: one word for top (C7), known gaps moved to §5.5 (C8), and one ordered account of who wrote the skills, IRs and oracles, including M1 and S05s (C6).
