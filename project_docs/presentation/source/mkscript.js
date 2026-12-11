const N=require("./notes.js"),fs=require("fs");
const T=["Title","Sigil runs every step in order","Steps that share no data can still clash","Our idea","Effects come from the code","Two names can mean one file","Only the start changes","Demo","How we measured","Is it correct?","Is it faster?","Summary","References"];
let o=`# Presentation script

Total: about 11:45 (limit 10 to 12 minutes). Slides take about 7:55 and the demo video about 3:50.
Speak at a relaxed pace, about 135 words a minute. The same text is in the notes pane of each slide.

| Speaker | Part | Time |
|---|---|---|
| Adithyan | Problem, slides 1 to 3 | 0:00 to 2:00 |
| Abhayjit | Method, slides 4 to 7 | 2:00 to 4:50 |
| Vinay | Demo, slide 8 and the video | 4:50 to 8:55 |
| Shankhanil | Results and summary, slides 9 to 12 | 8:55 to 11:45 |

`;
// the demo part comes from the video itself: demo/source/timeline.json, written by experiments/demo/render.py
const TL=JSON.parse(fs.readFileSync(require("path").join(__dirname,"../demo/source/timeline.json"),"utf8"));
const ms=t=>{t=Math.round(t);return Math.floor(t/60)+":"+String(t%60).padStart(2,"0");};
const ON={setup:"Slide: setup",recap:"Slide: recap","analyze:skill":"The five steps","analyze:effects":"What each step touches","analyze:groups":"Which steps start together","race:start":"The runs begin","race:firstloss":"First wrong run, then the rest at 2x speed","race:tally":"Final count","race:logs":"The two logs side by side","speed:go":"Both timers running","speed:done":"Both timers stopped","names:run1":"Run 1, two files","names:check1":"The check says different files","names:run2":"Run 2, one file","names:check2":"The check says same file","live:go":"Sigil today, live","live:go2":"Ours, live","live:done":"Both done"};
const demo=`
### Demo video (${ms(TL.at(-1).end)})

The video is \`demo/demo.mp4\`. It has no sound: speak over it, using the lines below. Times are from the start of the video. The same lines, timed, are in \`demo/demo.srt\`, which most players and editors can show under the video while you record.

| Time | On screen | Say |
|---|---|---|
${TL.map(e=>`| ${ms(e.start)} | ${ON[e.id]||(e.id.startsWith("card")?"Slide: what we run, demo "+e.id.slice(-1):"Slide: result, demo "+e.id.slice(-1))} | ${e.say} |`).join("\n")}

The lines leave pauses, so there is no need to rush. Two parts are long and quiet on purpose: the timers in demo 3 and the live calls in demo 5.

What is real in the video: every line in the terminal was printed by the program, at the time shown, and each scene is the first take made with the finished demo program. It was drawn from that output in the style of our slides, so it is not a screen capture. Waits for programs to start are cut, some screens are held longer so they can be read, and the ten runs in demo 2 play at 2x speed (marked on screen). The timers in demos 3 and 5 play at normal speed.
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
