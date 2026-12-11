# Presentation script

Total: about 11:35 (limit 10 to 12 minutes). Slides take about 7:55 and the demo video about 3:40.
Speak at a relaxed pace, about 135 words a minute. The same text is in the notes pane of each slide.

| Speaker | Part | Time |
|---|---|---|
| Adithyan | Problem, slides 1 to 3 | 0:00 to 2:00 |
| Abhayjit | Method, slides 4 to 7 | 2:00 to 4:50 |
| Vinay | Demo, slide 8 and the video | 4:50 to 8:45 |
| Shankhanil | Results and summary, slides 9 to 12 | 8:45 to 11:35 |

## Slide 1: Title

**Adithyan**, 0:00 to 0:15

> Hi, we are Group 2. I'm Adithyan, with Abhayjit, Vinay and Shankhanil. Our project takes AI agents that run one step at a time, and lets some of those steps run together, without breaking the result.

## Slide 2: Sigil runs every step in order

**Adithyan**, 0:15 to 1:05

> We build on Sigil. Sigil takes a skill, which is a set of written instructions for an agent, and compiles it. First into a graph of steps, called AG-IR. Then into a real program in a language called Jac.
>
> This makes agents reliable. But the program runs every step in the order it was written, even when it doesn't have to.
>
> Here is a code review skill. It does three reviews: security, readability and tests. None of them needs the others' answer. But each one waits for the one before it, so we wait over seventeen seconds. If they overlapped, we would wait only for the longest one, about six seconds.

**Point at:** The three bars in a row, then the three stacked bars.

## Slide 3: Steps that share no data can still clash

**Adithyan**, 1:05 to 2:00

> So why not just run the independent steps together? Because "independent" is tricky.
>
> Look at these two steps. One saves a summary, the other saves metadata. They pass no data to each other, so they look independent. But both of them open the same file, add their part, and write it back.
>
> If they run at the same time, both read the old file. Then one writes, and the other writes over it. The summary is gone, and there is no error message.
>
> Sigil can already find pairs like this, but it can't tell if they are safe. So it only prints advice, and never runs them together. Our project makes it safe to act on that advice.

**Point at:** The shared file in the middle, then the red line at the bottom.

**Hand off:** Abhayjit will show how we do that.

## Slide 4: Our idea

**Abhayjit**, 2:00 to 2:30

> Thanks. Our idea has four parts. First, we read the code of each tool, and work out what it touches. Second, we look for conflicts: two steps that touch the same thing, where at least one of them writes. Third, we group neighbouring steps that don't conflict into a stage. Fourth, we run each stage in parallel.
>
> All of this is normal compiler analysis. It makes no extra model calls.

**Point at:** The four cards, left to right.

## Slide 5: Effects come from the code

**Abhayjit**, 2:30 to 3:30

> Let's start with reading the code. On the left is a tool from the example you just saw. We go through it and see that it opens output dot json to read, and opens it again to write. So we record two effects: a file read and a file write.
>
> We do this for Python code and for shell commands. We track files, network calls, environment variables, and data that a tool changes in place.
>
> What about code we can't understand? Then we play it safe, and assume it may touch everything. An author can also declare effects by hand. If we can read the code, we check that declaration, and add anything it missed. If we can't read the code, we trust the author, but we flag it.

**Point at:** The blue line and the orange line of code, then the matching effects on the right.

## Slide 6: Two names can mean one file

**Abhayjit**, 3:30 to 4:20

> Now we compare two steps, and there are three cases.
>
> Case one: they use the same file, and one of them writes. They must stay in order. We know this at compile time.
>
> Case two: nothing clashes. For example, both only read. They can run together.
>
> Case three is the interesting one. The steps use two different names, like path A and path B. But two names can still point to one file, and we only find out when the program runs. So we add a small check just before the stage starts. It compares the real file paths. If the files are different, the steps run together. If they are the same, the steps run in order.

**Point at:** Each card in turn. Spend the most time on the third.

## Slide 7: Only the start changes

**Abhayjit**, 4:20 to 4:50

> Here is what the compiler writes for such a stage, slightly simplified. First the check. If the paths are different, "flow" starts both steps, and "wait" waits for both to finish. If not, they run one after the other.
>
> The code inside each step doesn't change. Only the moment it starts changes.

**Point at:** The word flow, then wait, then the else branch.

**Hand off:** Now Vinay will show it running.

## Slide 8: Demo

**Vinay**, 4:50 to 5:05 on this slide, then the demo video to 8:45

> Thanks. I'll show three things. Is it safe? Is it faster? And what happens when two names are really one file? At the end, I'll run it once with a live model.

### Demo video (3:40)

| Scene | Time | On screen |
|---|---|---|
| 1. What the compiler sees | 0:45 | The audit-log skill in plain English, then each step's effects, then the stages |
| 2. The race | 1:00 | The skill run 10 times, "Data only" beside "Ours", with a count of right and wrong. Then a broken log next to a good one |
| 3. The speedup | 0:55 | The code review skill, "Sigil today" beside "Ours", each with a timer |
| 4. Two names, one file | 0:35 | One compiled program, run on two files, then on one file written two ways |
| 5. Live | 0:25 | The code review once more, with real Claude Sonnet calls |

Labels to keep on screen:
- Scene 3: "recorded model answers, real timing".
- Scene 4: "small demo program, not part of our evaluation".
- Scene 5: "live, one run each".
- Anywhere the video is sped up: "2x speed".

**Scene 1.**
> This skill audits a data file. It computes a fingerprint, counts the rows, lists the columns, and counts the empty cells. Each step saves its result into the same log file.
>
> This is what our compiler sees. Each of these four steps reads the log, and writes the log. If we look only at shared data, all of them, and the final report step, would start at the same time. With effects, the compiler sees the shared file, and keeps them in order.

**Scene 2.**
> Let's see if that matters. On the left, we look only at shared data. On the right is our version. We run each one ten times.
>
> (Let the runs play.)
>
> On the left, some runs are wrong. Here is one of those logs. This entry is missing. The step ran, but another step wrote over its result. Nothing crashed, so you would never know. On the right, every run is correct.

**Scene 3.**
> Now speed. This is the code review with three separate reviews. The model's answers were recorded earlier, and play back at their real speed. Both versions start now.
>
> (Let the timers run.)
>
> Ours finishes in about six seconds. Sigil today takes about seventeen. Both reviews are identical.

**Scene 4.**
> What if the file names come from the user? This program saves to two paths. First, I give it two different files. The check says they are different, so both steps run together, in about one second.
>
> Now I give it the same file, written in two ways. The check sees it is one file, and runs the steps in order. It takes two seconds, and nothing is lost.

**Scene 5.**
> Last, the code review again, but now the model is called live. The exact times change from run to run, but ours still finishes first.

Read the numbers from your own recording. If scene 2 shows no wrong run, record it again: in our tests about 4 in 10 runs went wrong (15 of 40).
In scene 5, say what you actually see. Earlier live runs took 14 to 15 seconds against 5 to 6.

**Hand off:** (After the video) Shankhanil will show what we measured.

## Slide 9: How we measured

**Shankhanil**, 8:45 to 9:20

> The demo was a few runs. To measure this properly, we had to remove luck. A model can give a different answer every time, so we recorded its answers once, along with how long each one took.
>
> Then four versions replay the same answers: Sigil today, ours with parallel turned off, a version that looks only at shared data, and ours. The answers and delays never change. So if the output is different, it is a race. We ran each version 310 times, over 33 tasks.

**Point at:** Record, then replay, then compare.

## Slide 10: Is it correct?

**Shankhanil**, 9:20 to 10:05

> First, is it correct? Sigil today runs everything in order, so it is always right. If we run steps together by looking only at the data they share, 81 of 310 runs go wrong. With our analysis, all 310 runs are correct.
>
> To be fair about the 81: 28 come from skills exactly as they were written. 13 come from a version where we gave the tools false declarations on purpose. And 40 come from a stress test, where we slowed the tools down to make the race easier to hit.
>
> This is strong evidence for these tasks. It is not a proof.

**Point at:** The middle bar, then the three numbers on the right.

## Slide 11: Is it faster?

**Shankhanil**, 10:05 to 10:55

> Second, is it faster? Yes, when the model calls are independent. Our best case is the code review from the start, at 2.79 times faster. That is a skill we wrote ourselves. On the real HIPAA skill, we gain only five to nine percent, because one long model call takes most of the time.
>
> Across the 14 tasks that run a model call inside a stage, the average is 1.44 times.
>
> All of this speedup comes from model calls, because our tools finish in milliseconds. When tools are slow, reading their code pays off too. In small tests with one-second tools, two steps ran almost twice as fast.

**Point at:** The tall bars on the left, then the HIPAA bars.

## Slide 12: Summary

**Shankhanil**, 10:55 to 11:35

> To sum up: Sigil could already see which steps share no data. We added what it was missing, which files and resources each step touches. Now it can run steps together, and in our tests the result was always right.
>
> There are limits. Our workload is small, and mostly skills we wrote. Our analysis still has known gaps. And on these tasks, a simpler rule, to overlap only the model calls, would do just as well. Next, we want to try real skills with slow tools.
>
> Thank you for watching.

**Point at:** One row at a time.

## Slide 13: References

**Not narrated**, Show for 2 to 3 seconds at the end

> (No narration. Leave this slide up briefly.)

## If someone asks

- **Is it proven safe?** No. It was correct in all 310 of our runs, but the analysis has known gaps, such as a method called on a value that isn't a parameter, and shell options it doesn't know.
- **Why not just run the model calls in parallel?** On our tasks, that would match us in speed and correctness. Reading code matters when tools are slow.
- **Were the live runs also faster?** The code review was, at 2.62 and 2.21 times. The HIPAA skill was not (0.92 and 1.01 times), because the time of its one long call varies more than the few seconds we save.
- **What from the proposal is missing?** The parallel map over lists. We find candidates, but don't compile them to run in parallel.
- **Who wrote the test skills?** We did, with Claude Code's help, and Claude Code wrote the step graphs. We list this as a limit.
