// Presenter notes, one entry per slide. Plain text; also written out to script.md.
module.exports = [
{ who:"Adithyan", time:"0:00 to 0:15", say:
`Hi, we are Group 2. I'm Adithyan, with Abhayjit, Vinay and Shankhanil. Our project takes AI agents that run one step at a time, and lets some of those steps run together, without breaking the result.` },
{ who:"Adithyan", time:"0:15 to 1:05", say:
`We build on Sigil. Sigil takes a skill, which is a set of written instructions for an agent, and compiles it. First into a graph of steps, called AG-IR. Then into a real program in a language called Jac.

This makes agents reliable. But the program runs every step in the order it was written, even when it doesn't have to.

Here is a code review skill. It does three reviews: security, readability and tests. None of them needs the others' answer. But each one waits for the one before it, so we wait over seventeen seconds. If they overlapped, we would wait only for the longest one, about six seconds.`,
  point:`The three bars in a row, then the three stacked bars.` },
{ who:"Adithyan", time:"1:05 to 2:00", say:
`So why not just run the independent steps together? Because "independent" is tricky.

Look at these two steps. One saves a summary, the other saves metadata. They pass no data to each other, so they look independent. But both of them open the same file, add their part, and write it back.

If they run at the same time, both read the old file. Then one writes, and the other writes over it. The summary is gone, and there is no error message.

Sigil can already find pairs like this, but it can't tell if they are safe. So it only prints advice, and never runs them together. Our project makes it safe to act on that advice.`,
  point:`The shared file in the middle, then the red line at the bottom.`,
  hand:`Abhayjit will show how we do that.` },
{ who:"Abhayjit", time:"2:00 to 2:30", say:
`Thanks. Our idea has four parts. First, we read the code of each tool, and work out what it touches. Second, we look for conflicts: two steps that touch the same thing, where at least one of them writes. Third, we group neighbouring steps that don't conflict into a stage. Fourth, we run each stage in parallel.

All of this is normal compiler analysis. It makes no extra model calls.`,
  point:`The four cards, left to right.` },
{ who:"Abhayjit", time:"2:30 to 3:30", say:
`Let's start with reading the code. On the left is a tool from the example you just saw. We go through it and see that it opens output dot json to read, and opens it again to write. So we record two effects: a file read and a file write.

We do this for Python code and for shell commands. We track files, network calls, environment variables, and data that a tool changes in place.

What about code we can't understand? Then we play it safe, and assume it may touch everything. An author can also declare effects by hand. If we can read the code, we check that declaration, and add anything it missed. If we can't read the code, we trust the author, but we flag it.`,
  point:`The blue line and the orange line of code, then the matching effects on the right.` },
{ who:"Abhayjit", time:"3:30 to 4:20", say:
`Now we compare two steps, and there are three cases.

Case one: they use the same file, and one of them writes. They must stay in order. We know this at compile time.

Case two: nothing clashes. For example, both only read. They can run together.

Case three is the interesting one. The steps use two different names, like path A and path B. But two names can still point to one file, and we only find out when the program runs. So we add a small check just before the stage starts. It compares the real file paths. If the files are different, the steps run together. If they are the same, the steps run in order.`,
  point:`Each card in turn. Spend the most time on the third.` },
{ who:"Abhayjit", time:"4:20 to 4:50", say:
`Here is what the compiler writes for such a stage, slightly simplified. First the check. If the paths are different, "flow" starts both steps, and "wait" waits for both to finish. If not, they run one after the other.

The code inside each step doesn't change. Only the moment it starts changes.`,
  point:`The word flow, then wait, then the else branch.`,
  hand:`Now Vinay will show it running.` },
{ who:"Vinay", time:"4:50 to 5:05 on this slide, then the demo video to 8:55", say:
`Thanks. I'll show three things. Is it safe? Is it faster? And what happens when two names are really one file? At the end, I'll run it once with a live model.`,
  hand:`(After the video) Shankhanil will show what we measured.` },
{ who:"Shankhanil", time:"8:55 to 9:30", say:
`The demo was a few runs. To measure this properly, we had to remove luck. A model can give a different answer every time, so we recorded its answers once, along with how long each one took.

Then four versions replay the same answers: Sigil today, ours with parallel turned off, a version that looks only at shared data, and ours. The answers and delays never change. So if the output is different, it is a race. We ran each version 310 times, over 33 tasks.`,
  point:`Record, then replay, then compare.` },
{ who:"Shankhanil", time:"9:30 to 10:15", say:
`First, is it correct? Sigil today runs everything in order, so it is always right. If we run steps together by looking only at the data they share, 81 of 310 runs go wrong. With our analysis, all 310 runs are correct.

To be fair about the 81: 28 come from skills exactly as they were written. 13 come from a version where we gave the tools false declarations on purpose. And 40 come from a stress test, where we slowed the tools down to make the race easier to hit.

This is strong evidence for these tasks. It is not a proof.`,
  point:`The middle bar, then the three numbers on the right.` },
{ who:"Shankhanil", time:"10:15 to 11:05", say:
`Second, is it faster? Yes, when the model calls are independent. Our best case is the code review from the start, at 2.79 times faster. That is a skill we wrote ourselves. On the real HIPAA skill, we gain only five to nine percent, because one long model call takes most of the time.

Across the 14 tasks that run a model call inside a stage, the average is 1.44 times.

All of this speedup comes from model calls, because our tools finish in milliseconds. When tools are slow, reading their code pays off too. In small tests with one-second tools, two steps ran almost twice as fast.`,
  point:`The tall bars on the left, then the HIPAA bars.` },
{ who:"Shankhanil", time:"11:05 to 11:45", say:
`To sum up: Sigil could already see which steps share no data. We added what it was missing, which files and resources each step touches. Now it can run steps together, and in our tests the result was always right.

There are limits. Our workload is small, and mostly skills we wrote. Our analysis still has known gaps. And on these tasks, a simpler rule, to overlap only the model calls, would do just as well. Next, we want to try real skills with slow tools.

Thank you for watching.`,
  point:`One row at a time.` },
{ who:"Not narrated", time:"Show for 2 to 3 seconds at the end", say:`(No narration. Leave this slide up briefly.)` },
];
