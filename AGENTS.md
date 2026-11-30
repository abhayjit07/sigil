# AGENTS.md

For how to build, test and navigate this repository, read [CLAUDE.md](CLAUDE.md). It applies to every coding agent, not only Claude Code.

## Course project: effect inference for AG-IR

This fork extends Sigil with effect inference, so that compiled AG-IR programs can run independent steps in parallel without races. This is a CSE 583 (Advanced Compilers) project.

The project's documents are in [project_docs/](project_docs/):

- **[project_docs/PROJECT_LOG.md](project_docs/PROJECT_LOG.md): read this first.** It is the running record of the project:
  - what each commit added;
  - the test baseline on `main`;
  - the latest review against the proposal, with its known bugs and the agreed order of fixes.

- [project_docs/Project Proposal.pdf](project_docs/Project%20Proposal.pdf): the plan the work is measured against. It covers the five implementation steps, the deliverables and the success metrics.

## IMPORTANT: always update the project log

Record everything you do in `project_docs/`, and especially in `PROJECT_LOG.md`. That includes code changes, fixes, experiments, reviews, environment and setup changes, and test runs. Follow the log's existing pattern:
- **Add an entry** under `## Entries`, in chronological order, headed `### YYYY-MM-DD: <what was done> (<who>)`. For commits, add `` (`<short sha>`, <who>) ``. Use absolute dates.
- **In the entry, say:**
  - what changed and where, grouped by area and naming the files and functions;
  - how it was verified: the exact commands, the pass/fail counts, and any timings;
  - what is still broken or missing.
  
  Put findings in order of severity, each with its evidence, such as a failing test or a probe and its result. Keep facts separate from opinions.
- **Refer to the proposal's 5 steps** when the work moves one of them, and update the status table in the latest review when a status changes.
- **Update `## Files touched so far`** when the work touches new files.
- **Never rewrite earlier entries to hide what happened.** If something they say is now out of date, add a new entry that corrects it.
