# Presentation script

Total: about 11:45 (limit 10 to 12 minutes). Slides take about 7:55 and the demo video about 3:50.
Speak at a relaxed pace, about 135 words a minute. The same text is in the notes pane of each slide.

| Speaker | Part | Time |
|---|---|---|
| Adithyan | Problem, slides 1 to 3 | 0:00 to 2:00 |
| Abhayjit | Method, slides 4 to 7 | 2:00 to 4:50 |
| Vinay | Demo, slide 8 and the video | 4:50 to 8:55 |
| Shankhanil | Results and summary, slides 9 to 12 | 8:55 to 11:45 |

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

**Vinay**, 4:50 to 5:05 on this slide, then the demo video to 8:55

> Thanks. I'll show three things. Is it safe? Is it faster? And what happens when two names are really one file? At the end, I'll run it once with a live model.

### Demo video (3:48)

The video is `demo/demo.mp4`. It has no sound: speak over it, using the lines below. Times are from the start of the video. The same lines, timed, are in `demo/demo.srt`, which most players and editors can show under the video while you record.

| Time | On screen | Say |
|---|---|---|
| 0:00 | Slide: setup | Everything here really runs, on one laptop. We compare three versions: Sigil today, a version that looks only at data, and ours. |
| 0:12 | Slide: what we run, demo 1 | First, what does the compiler see? This skill audits one data file. |
| 0:18 | The five steps | It has five steps. The first four each save a result in the same log file. The last one reads that log. |
| 0:28 | What each step touches | Now the compiler reads each step's code. It finds that four of them read and write audit dot json. |
| 0:38 | Which steps start together | Looking only at data, all five would start at once. |
| 0:45 | Slide: result, demo 1 | Ours sees the shared file, and keeps them in order. This took three milliseconds. |
| 0:52 | Slide: what we run, demo 2 | So does that matter? We run both versions ten times. |
| 0:58 | The runs begin | Data only is on the left. Ours is on the right. |
| 1:05 | First wrong run, then the rest at 2x speed | The first run on the left is already wrong. Two steps read the log and both save, so the second save wipes out the first. Some runs even crash on a half-written log. |
| 1:20 | Final count | The left got seven of ten right. Ours got all ten. |
| 1:26 | The two logs side by side | Here is the log from run one. The row count is missing, and no error was shown. |
| 1:35 | Slide: result, demo 2 | Three of ten runs went wrong, and only the timing was different. |
| 1:42 | Slide: what we run, demo 3 | Now speed. This skill reviews one code change from three angles. |
| 1:48 | Both timers running | The model's answers were recorded earlier, and play back at their real speed. Sigil today asks one question at a time. Ours asks all three at once, so it only waits for the slowest one. |
| 2:09 | Both timers stopped | Sigil today needed seventeen seconds. Ours needed six. |
| 2:15 | Slide: result, demo 3 | That is almost three times faster, and both saved reviews are identical. |
| 2:22 | Slide: what we run, demo 4 | Next, what if two names are really one file? |
| 2:28 | Run 1, two files | This small program was compiled once. In run one, the steps get two different files. |
| 2:35 | The check says different files | The check says they are different, so they run together. |
| 2:41 | Run 2, one file | In run two, both names lead to the same file. |
| 2:45 | The check says same file | The check sees that, and keeps them in order. Nothing is lost. |
| 2:52 | Slide: result, demo 4 | The same program made the right choice both times. |
| 2:58 | Slide: what we run, demo 5 | Last, the same review with a live model. |
| 3:03 | Sigil today, live | This time, nothing is replayed. Claude Sonnet writes every answer while the program waits. First comes Sigil today, one question after another. |
| 3:23 | Ours, live | Then ours, all three together. |
| 3:28 | Both done | Five seconds, instead of fifteen. |
| 3:33 | Slide: result, demo 5 | This is one run, and live times vary. That is why we measured with recorded answers. |
| 3:40 | Slide: recap | So ours kept the result right, it was faster, and it checks the real files. |

The lines leave pauses, so there is no need to rush. Two parts are long and quiet on purpose: the timers in demo 3 and the live calls in demo 5.

What is real in the video: every line in the terminal was printed by the program, at the time shown, and each scene is the first take made with the finished demo program. It was drawn from that output in the style of our slides, so it is not a screen capture. Waits for programs to start are cut, some screens are held longer so they can be read, and the ten runs in demo 2 play at 2x speed (marked on screen). The timers in demos 3 and 5 play at normal speed.

**Hand off:** (After the video) Shankhanil will show what we measured.

## Slide 9: How we measured

**Shankhanil**, 8:55 to 9:30

> The demo was a few runs. To measure this properly, we had to remove luck. A model can give a different answer every time, so we recorded its answers once, along with how long each one took.
>
> Then four versions replay the same answers: Sigil today, ours with parallel turned off, a version that looks only at shared data, and ours. The answers and delays never change. So if the output is different, it is a race. We ran each version 310 times, over 33 tasks.

**Point at:** Record, then replay, then compare.

## Slide 10: Is it correct?

**Shankhanil**, 9:30 to 10:15

> First, is it correct? Sigil today runs everything in order, so it is always right. If we run steps together by looking only at the data they share, 81 of 310 runs go wrong. With our analysis, all 310 runs are correct.
>
> To be fair about the 81: 28 come from skills exactly as they were written. 13 come from a version where we gave the tools false declarations on purpose. And 40 come from a stress test, where we slowed the tools down to make the race easier to hit.
>
> This is strong evidence for these tasks. It is not a proof.

**Point at:** The middle bar, then the three numbers on the right.

## Slide 11: Is it faster?

**Shankhanil**, 10:15 to 11:05

> Second, is it faster? Yes, when the model calls are independent. Our best case is the code review from the start, at 2.79 times faster. That is a skill we wrote ourselves. On the real HIPAA skill, we gain only five to nine percent, because one long model call takes most of the time.
>
> Across the 14 tasks that run a model call inside a stage, the average is 1.44 times.
>
> All of this speedup comes from model calls, because our tools finish in milliseconds. When tools are slow, reading their code pays off too. In small tests with one-second tools, two steps ran almost twice as fast.

**Point at:** The tall bars on the left, then the HIPAA bars.

## Slide 12: Summary

**Shankhanil**, 11:05 to 11:45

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
