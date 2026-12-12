# Demo script

👉 = what to point at. 🎤 = what to say.

---

## Opening

👉 The top of the terminal.

🎤
> Everything on this terminal is real output, run just before this video.
>
> The demo command is a small driver script. Behind it is our actual compiler, which compiled each
> skill's step graph, the AG-IR, into a Jac program in three versions.
>
> Sigil today is unmodified Sigil: every step in order, no parallelism.
>
> Data only is our compiler with data dependency inference: steps that pass no data to each other run in
> parallel.
>
> Ours is our compiler with data dependency inference plus effect inference: steps run in parallel only
> if they also touch nothing in common.

---

## Scene 1: `demo analyze`

👉 The `demo analyze` line, then the five steps.

🎤
> Demo analyze runs only the compiler's analysis. Nothing executes. The input is an audit skill with the
> author's effect declarations removed, so everything comes from the code. It has five steps, and four
> of them save a result into one log file.

👉 "What each step touches, read from its code".

🎤
> This is effect inference: it read each step's Python code and found that four steps read audit dot
> json and write it back.

👉 "Which steps start together?": Data only, then Ours.

🎤
> So Data only would run all five in parallel. Ours keeps them in order. The analysis took about three
> milliseconds, with no model call.

---

## Scene 2: `demo race`

👉 The `demo race` line and its header.

🎤
> Demo race runs the compiled programs for real. Sigil today runs once for the correct log. Then Data
> only and Ours run ten times each, with parallel steps launched in random order, and each log is
> compared byte for byte.

👉 The red ✗ rows in the Data only column, then "right 5 of 10 / 10 of 10".

🎤
> Data only got only five right. In runs three, six, eight and nine, two steps saved at once and one
> save erased the other. Run one broke the log mid-write. Ours got all ten right.

👉 "audit.json after run 3": the ✗ lines on the left.

🎤
> Here's run three's log: the column names and the row count are gone, and no error was raised.

---

## Scene 3: `demo speed`

👉 The `demo speed` line.

🎤
> Demo speed runs a code-review skill, compiled by Sigil today and by us. It asks a model three
> independent questions: security, readability and tests. For a fair timing, it replays answers we
> recorded from Claude Sonnet, each after its real delay.

👉 The bars: Sigil today's three in a row, then Ours' three stacked.

🎤
> Each bar is one model call. Sigil today asks one after another. Ours asks all three at once.

👉 The two times and "2.78× faster".

🎤
> 17.4 seconds against 6.3: 2.78 times faster, and the two reviews are identical.

---

## Scene 4: `demo names`

👉 The `demo names` line and "Step A and step B each add an entry to a file".

🎤
> Demo names runs a small program our compiler built once. Steps A and B each add an entry to a file
> whose name only arrives at run time. They share no data, so Data only would always run them in
> parallel. Ours inserted a check that compares the real paths.

👉 Run 1 and its "check" line.

🎤
> Run one: a dot json and b dot json. Different files, so they ran together, in 1.1 seconds.

👉 Run 2 and its "check" line.

🎤
> Run two: a dot json and dot slash a dot json. Same file, so they ran in order, in 2.1 seconds, and
> both entries were saved.

---

## Scene 5: `demo live`

👉 The `demo live` line, then the two times and "2.06× faster".

🎤
> Demo live is the same review, but now every question goes to Claude Sonnet live, through the Claude
> Code command line. Sigil today took 15.1 seconds, Ours 7.3: about twice as fast. Live times vary,
> which is why our measurements use recorded answers.


---

## Wrap-up

🎤
> So: Sigil today is correct but slow. Data dependency inference alone is fast, but it loses data. With
> effect inference added, every run was correct, and it still ran in parallel.
