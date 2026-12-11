const N=require("./notes.js"),fs=require("fs");
const T=["Title","Sigil runs every step in order","Steps that share no data can still clash","Our idea","Effects come from the code","Two names can mean one file","Only the start changes","Demo","How we measured","Is it correct?","Is it faster?","Summary","References"];
let o=`# Presentation script

Total: about 11:35 (limit 10 to 12 minutes). Slides take about 7:55 and the demo video about 3:40.
Speak at a relaxed pace, about 135 words a minute. The same text is in the notes pane of each slide.

| Speaker | Part | Time |
|---|---|---|
| Adithyan | Problem, slides 1 to 3 | 0:00 to 2:00 |
| Abhayjit | Method, slides 4 to 7 | 2:00 to 4:50 |
| Vinay | Demo, slide 8 and the video | 4:50 to 8:45 |
| Shankhanil | Results and summary, slides 9 to 12 | 8:45 to 11:35 |

`;
const demo=`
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
`;
N.forEach((n,i)=>{o+=`## Slide ${i+1}: ${T[i]}\n\n**${n.who}**, ${n.time}\n\n`+n.say.split("\n\n").map(p=>"> "+p).join("\n>\n")+"\n"; if(n.point)o+=`\n**Point at:** ${n.point}\n`; if(i==7)o+=demo; if(n.hand)o+=`\n**Hand off:** ${n.hand}\n`; o+="\n";});
o+=`## If someone asks

- **Is it proven safe?** No. It was correct in all 310 of our runs, but the analysis has known gaps, such as a method called on a value that isn't a parameter, and shell options it doesn't know.
- **Why not just run the model calls in parallel?** On our tasks, that would match us in speed and correctness. Reading code matters when tools are slow.
- **Were the live runs also faster?** The code review was, at 2.62 and 2.21 times. The HIPAA skill was not (0.92 and 1.01 times), because the time of its one long call varies more than the few seconds we save.
- **What from the proposal is missing?** The parallel map over lists. We find candidates, but don't compile them to run in parallel.
- **Who wrote the test skills?** We did, with Claude Code's help, and Claude Code wrote the step graphs. We list this as a limit.
`;
fs.writeFileSync(process.argv[2],o);
