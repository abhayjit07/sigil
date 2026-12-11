// Slides for the demo video: setup, per-scene cards, recording frames (title bar, empty
// terminal, sidebar) and result slides. Numbers come from the takes' results file.
const RES={}; for(const l of fs.readFileSync(process.env.RESULTS,"utf8").trim().split("\n")){const r=JSON.parse(l); (RES[r.scene]??=[]).push(r);}
const race=RES.race[0],sp=RES.speed[0],lv=RES.live[0],nmR=RES.names; const f1=x=>x.toFixed(1),f2=x=>x.toFixed(2);
const ids=[]; const mk=(id,eyebrow,title,note)=>{ids.push(id); return slide("CONTENT","Demo",eyebrow,title,note);};
pres.addSection({title:"Demo"});
const TX=L,TY=1.7,TW=7.95,TH=4.85,SX=9.09,SW=3.35,IX=SX+0.24,IW=SW-0.48;
// title bar + empty terminal + sidebar, all on the deck's content layout
function rec(id,k,title,note,head,diagram,text){
 mk(id,`DEMO ${k} OF 5`,title,note);
 S.addShape("roundRect",{x:TX,y:TY,w:TW,h:TH,rectRadius:0.07,fill:{color:INK},objectName:"Terminal"});
 card(SX,TY,SW,TH,{line:INK,lw:1.75});
 T("WHAT'S HAPPENING",IX,TY+0.2,IW,0.25,{bold:true,fontSize:12,color:MUT});
 T(head,IX,TY+0.5,IW,0.62,{bold:true,fontSize:18});
 diagram(TY+1.22); T(text,IX,TY+3.3,IW,1.4,{fontSize:14.5});
}
const chip=(t,x,y,w,c,tc=CARD,h=0.36)=>box(t,x,y,w,h,{fill:{color:c},color:tc,fontSize:13});
const file=(t,x,y,w,col=SAND)=>outline(t,x,y,w,0.42,{fontFace:MONO,fontSize:13,line:{color:col,width:1.5},fill:{color:BG}});
// "what we run" card: label/value rows, the command, and what to watch for
function setup(id,k,title,rows,cmd,watch,note){
 mk(id,`DEMO ${k} OF 5: WHAT WE RUN`,title,note);
 rows.forEach(([a,b],i)=>{const y=2.2+i*0.78; S.addShape("line",{x:L,y,w:7.4,h:0,line:{color:SAND,width:1},objectName:nm("Rule")}); T(a,L,y,1.75,0.78,{color:MUT,valign:"middle"}); T(b,L+1.85,y,5.5,0.78,{bold:true,fontSize:17,valign:"middle"});});
 S.addShape("line",{x:L,y:2.2+rows.length*0.78,w:7.4,h:0,line:{color:SAND,width:1},objectName:nm("Rule")});
 card(8.75,2.2,3.69,1.56,{line:INK,lw:1.75}); T("Watch for",9.03,2.42,3.1,0.3,{bold:true,color:OURS}); T(watch,9.03,2.78,3.15,0.8,{bold:true,fontSize:19});
 S.addShape("roundRect",{rectRadius:0.06,x:L,y:5.75,w:W,h:0.68,fill:{color:INK},objectName:"Command bar"});
 T([{text:"$ ",options:{color:GREY}},{text:cmd,options:{color:CARD}}],L+0.28,5.75,W-0.56,0.68,{fontFace:MONO,fontSize:18,bold:true,valign:"middle"});
}
const REAL="Real program output. Waits for programs to start are cut.";

// ---- setup
mk("setup","DEMO: SETUP","One computer, three versions of the compiler.","Steps that may run together start in random order, as in our evaluation. Version names in our report: upstream, carries, effects.");
card(L,2.2,5.6,3.35); T("Versions",L+0.28,2.4,5,0.3,{bold:true,fontSize:18});
[["Sigil today",GREY,INK,"unmodified, v0.7.16"],["Data only",DATA,CARD,"our compiler with effects off"],["Ours",OURS,CARD,"our compiler, as shipped"]].forEach(([a,c,t,b],i)=>{const y=2.95+i*0.82; box(a,L+0.28,y,1.5,0.5,{fill:{color:c},color:t,fontSize:15}); T(b,L+2.0,y,3.4,0.5,{valign:"middle",fontSize:16});});
[["Model","Claude Sonnet. Answers recorded once, then replayed at their real speed. The last scene is live."],["Machine","Apple M4, 16 GB, macOS. Jac 0.37.25."]].forEach(([a,b],i)=>{const y=2.2+i*1.8,h=i?1.55:1.6; card(6.79,y,5.65,h); T(a,7.07,y+0.2,5,0.3,{bold:true,fontSize:18}); T(b,7.07,y+0.62,5.1,0.9,{color:MUT});});
box("Every scene runs the real compiled programs.",L,5.87,W,0.62,{fill:{color:SAND},color:INK,fontSize:17});

// ---- 1 analyze
setup("card1",1,"What does the compiler see?",[["Skill","Audit a data file, then report what was saved"],["Steps","5, and four of them update one log file"],["Declarations","Removed, so only the code counts"]],"python3 demo.py analyze","Which steps touch audit.json");
const A="What does the compiler see?";
rec("analyze:skill",1,A,REAL,"Five steps, one log file",y=>{["1","2","3","4"].forEach((t,i)=>{chip(t,IX+i*0.74,y,0.62,DATA);arrow(IX+0.31+i*0.74,y+0.4,IX+0.9+i*0.36,y+0.82);});file("audit.json",IX+0.5,y+0.9,1.87);arrow(IX+1.43,y+1.36,IX+1.43,y+1.56);chip("5",IX+1.12,y+1.6,0.62,SKY,INK);},"Steps 1 to 4 each save a result in the same log. Step 5 reads it.");
rec("analyze:effects",1,A,REAL,"Effects come from the code",y=>{card(IX,y,IW,0.95,{fill:BG});T([{text:"open(audit_path,",options:{breakLine:true}},{text:'     "w")',options:{color:DATA,bold:true}}],IX+0.15,y,IW-0.2,0.95,{fontFace:MONO,fontSize:14,valign:"middle"});arrow(IX+IW/2,y+1.0,IX+IW/2,y+1.28);chip("write audit.json",IX+0.4,y+1.36,IW-0.8,DATA,CARD,0.42);},"Nobody told the compiler this. It read the Python code of each tool.");
rec("analyze:groups",1,A,REAL,"Now it can group the steps",y=>{T("Data only",IX,y,1.3,0.28,{bold:true,fontSize:13,color:DATA});for(let i=0;i<5;i++)chip(""+(i+1),IX,y+0.3+i*0.31,1.2,DATA,CARD,0.27);T("Ours",IX+1.5,y,1.3,0.28,{bold:true,fontSize:13,color:OURS});for(let i=0;i<5;i++)chip(""+(i+1),IX+1.5+i*0.28,y+0.3+i*0.31,0.26,OURS,CARD,0.27);},"The steps pass no data to each other, so Data only starts them all at once. Ours sees the shared log and keeps the order.");

{const an=RES.analyze[0];
mk("result1","DEMO 1 OF 5: RESULT","Ours found the shared file by reading the code.","We removed the skill's own effect declarations for this test.");
T("Data only",L,2.35,1.7,0.75,{bold:true,fontSize:20,valign:"middle",color:DATA}); S.addShape("roundRect",{x:L+1.75,y:2.2,w:5.2,h:1.05,rectRadius:0.06,fill:{color:CARD},line:{color:DATA,width:2},objectName:"Group"});
for(let i=0;i<5;i++)box(""+(i+1),L+1.94+i*0.98,2.4,0.9,0.65,{fill:{color:DATA},fontSize:18}); T("1 group: all at once",L+7.3,2.35,4.2,0.75,{fontSize:18,valign:"middle"});
T("Ours",L,3.8,1.7,0.75,{bold:true,fontSize:20,valign:"middle",color:OURS});
for(let i=0;i<5;i++){box(""+(i+1),L+1.94+i*1.07,3.85,0.62,0.65,{fill:{color:OURS},fontSize:18}); if(i<4)arrow(L+2.61+i*1.07,4.175,L+2.96+i*1.07,4.175);} T("5 groups: one after another",L+7.3,3.8,4.2,0.75,{fontSize:18,valign:"middle"});
box(`The analysis took ${f2(an.ms)} ms, with no model call.`,L,5.3,W,0.8,{fill:{color:SAND},color:INK,fontSize:18});}

// ---- 2 race
setup("card2",2,"Is it safe?",[["Skill","The same audit, with the same five steps"],["Input","sales.csv, 150,000 rows"],["Versions","Data only and Ours, 10 runs each"],["A run is right if","its log matches Sigil today, byte for byte"]],"python3 demo.py race","A run on the left that isn't right","This skill makes no model calls.");
const R="Is it safe?";
rec("race:start",2,R,REAL+" The ten runs play at 2× speed.","Same skill, two versions",y=>{T("Data only: all at once",IX,y,IW,0.28,{bold:true,fontSize:13,color:DATA});for(let i=0;i<5;i++)chip(""+(i+1),IX+i*0.58,y+0.32,0.52,DATA);T("Ours: one after another",IX,y+1.0,IW,0.28,{bold:true,fontSize:13,color:OURS});for(let i=0;i<5;i++){chip(""+(i+1),IX+i*0.61,y+1.32,0.4,OURS);if(i<4)arrow(IX+0.42+i*0.61,y+1.5,IX+0.6+i*0.61,y+1.5,{width:1.25});}},"Each run starts from an empty log. Steps 1 to 4 must each leave an entry in it.");
rec("race:firstloss",2,R,REAL+" The ten runs play at 2× speed.","How an entry gets lost",y=>{[["1","Two steps read the log",SKY,INK],["2","One step saves its entry",DATA,CARD],["3","The other saves its old copy",RED,CARD]].forEach(([n,t,c,tc],i)=>{const yy=y+0.02+i*0.64;chip(n,IX,yy,0.38,c,tc,0.42);T(t,IX+0.5,yy,IW-0.5,0.42,{valign:"middle",fontSize:14});});},"The second save wipes out the first. Sometimes a step even reads a half-written log, and crashes.");
rec("race:tally",2,R,REAL,"It depends on luck",y=>{T(`${race.right[0]} of ${race.runs}`,IX,y,IW,0.6,{fontFace:HEAD,bold:true,fontSize:32,color:DATA});T("Data only",IX,y+0.58,IW,0.28,{color:MUT,fontSize:14});T(`${race.right[1]} of ${race.runs}`,IX,y+1.02,IW,0.6,{fontFace:HEAD,bold:true,fontSize:32,color:OURS});T("Ours",IX,y+1.6,IW,0.28,{color:MUT,fontSize:14});},"Same program and same input every time. Only the timing of the steps changes.");
rec("race:logs",2,R,REAL,"The entry is just gone",y=>{file("audit.json",IX+0.5,y+0.05,1.87,RED);["columns","empty_cells","rows","sha256"].forEach((k,i)=>{const lost=race.lost.includes(k);T((lost?"✗  ":"✓  ")+k,IX+0.5,y+0.6+i*0.33,2.3,0.3,{fontSize:14,bold:lost,color:lost?RED:INK});});},"The step that counts rows did its work. Then another step wrote over its entry, and nobody was told.");
mk("result2","DEMO 2 OF 5: RESULT",`Data only: ${race.right[0]} of ${race.runs} right. Ours: ${race.right[1]} of ${race.runs}.`,"In the full evaluation, on this skill: Data only 25 of 40 runs right, Ours 40 of 40.");
[["Data only",0,DATA],["Ours",1,OURS]].forEach(([t,i,c],r)=>{const y=2.45+r*1.35; T(t,L,y,1.7,0.75,{bold:true,fontSize:20,valign:"middle",color:c}); race.kinds.forEach((k,j)=>{const ok=k[i]=="ok"; box(ok?"✓":"✗",L+1.9+j*0.97,y,0.82,0.75,{fill:{color:ok?c:CARD},color:ok?CARD:RED,line:{color:ok?c:RED,width:2},fontSize:22});});});
{const n=k=>race.kinds.filter(x=>x[0]==k).length; box(`${n("lost")} run lost an entry without any warning, and ${n("crash")} crashed on a half-written log.`,L,5.3,W,0.8,{fill:{color:SAND},color:INK,fontSize:18});}

// ---- 3 speed
setup("card3",3,"Is it faster?",[["Skill","Review a code change from three angles"],["Input","change.diff, one small code change"],["Versions","Sigil today and Ours, started together"],["Model answers","Recorded, replayed at their real speed"]],"python3 demo.py speed","The two timers","The timers leave out program start-up, which is the same for both.");
const V="Is it faster?";
const bars=(y,c1,c2)=>{T("Sigil today",IX,y,IW,0.26,{bold:true,fontSize:13,color:MUT});[0,1,2].forEach(i=>box("",IX+i*0.96,y+0.3,0.92,0.3,{fill:{color:c1}}));T("Ours",IX,y+0.85,IW,0.26,{bold:true,fontSize:13,color:OURS});[0.83,0.92,0.84].forEach((w,i)=>box("",IX,y+1.15+i*0.28,w,0.24,{fill:{color:c2}}));};
rec("speed:go",3,V,"Recorded model answers, real timing. This part plays at normal speed.","Three separate reviews",y=>bars(y,GREY,OURS),"No review needs another one's answer. Sigil today still waits for each. Ours asks all three at once.");
rec("speed:done",3,V,"Recorded model answers, real timing.",`${f2(sp.speedup)}× faster, same review`,y=>bars(y,GREY,OURS),"Ours takes as long as the slowest review. The saved file is the same in both versions, byte for byte.");
function two(y,a,b,lab){const m=8.2,k=m/a; [["Sigil today",a,GREY],["Ours",b,OURS]].forEach(([t,v,c],i)=>{const yy=y+i*0.95; T(t,L,yy,1.6,0.68,{bold:true,fontSize:18,valign:"middle"}); box("",L+1.7,yy,v*k,0.68,{fill:{color:c}}); T(f1(v)+" s",L+1.7+v*k+0.18,yy,1.4,0.68,{fontFace:HEAD,bold:true,fontSize:24,valign:"middle"});});}
mk("result3","DEMO 3 OF 5: RESULT",`Ours was ${f2(sp.speedup)}× faster, with the same review.`,"We wrote this skill, and it is our best case. The real HIPAA skill gains 5–9%.");
two(2.45,sp.today,sp.ours); box("Both saved reviews are identical, byte for byte.",L,5.3,W,0.8,{fill:{color:SAND},color:INK,fontSize:18});

// ---- 4 names
setup("card4",4,"What if two names are one file?",[["Program","Two steps, each adds an entry to a file"],["Compiled","Once. The file names come later"],["Run 1","a.json and b.json"],["Run 2","a.json and ./a.json, the same file"]],"python3 demo.py names","The check changing its answer","A small program made for this demo. It is not part of our evaluation.");
const N="What if two names are one file?",NN="A small demo program, not part of our evaluation. Waits for programs to start are cut.";
const two1=y=>{chip("A",IX,y+0.1,0.6,DATA);arrow(IX+0.65,y+0.28,IX+1.25,y+0.28);file("a.json",IX+1.32,y+0.07,1.5);chip("B",IX,y+0.95,0.6,DATA);arrow(IX+0.65,y+1.13,IX+1.25,y+1.13);file("b.json",IX+1.32,y+0.92,1.5);};
const one1=y=>{chip("A",IX,y+0.1,0.6,DATA);chip("B",IX,y+0.95,0.6,DATA);arrow(IX+0.65,y+0.28,IX+1.25,y+0.58);arrow(IX+0.65,y+1.13,IX+1.25,y+0.82);file("a.json",IX+1.32,y+0.49,1.5,RED);};
rec("names:run1",4,N,NN,"Run 1: two different files",two1,"The compiler only knew two names, so it added a check that runs just before the steps start.");
rec("names:check1",4,N,NN,"Different files",y=>{two1(y);box("Run together",IX,y+1.52,IW,0.4,{fill:{color:OURS}});},"Nothing can clash, so both one-second steps run at the same time. Total: about one second.");
rec("names:run2",4,N,NN,"Run 2: one file, two spellings",one1,"The text ./a.json looks different, but it leads to the same file. Comparing the names alone would miss it.");
rec("names:check2",4,N,NN,"Same file",y=>{one1(y);box("Keep in order",IX,y+1.52,IW,0.4,{fill:{color:GREY},color:INK});},"The check compares the real files. The steps take turns, about two seconds, and both entries are saved.");
mk("result4","DEMO 4 OF 5: RESULT","One program made the right choice both times.","A small program made for this demo. It is not part of our evaluation.");
nmR.forEach((r,i)=>{const x=L+i*5.9,par=r.check=="parallel"; card(x,2.2,5.65,2.85); T(`Run ${r.run}`,x+0.28,2.42,2,0.3,{bold:true,fontSize:18}); T(r.files.join("  and  "),x+0.28,2.85,5,0.35,{fontFace:MONO,fontSize:16,bold:true}); box(par?"Run together":"Keep in order",x+0.28,3.45,2.5,0.6,{fill:{color:par?OURS:GREY},color:par?CARD:INK,fontSize:17}); T(f1(r.secs)+" s",x+3.1,3.4,2.2,0.7,{fontFace:HEAD,bold:true,fontSize:32,valign:"middle"}); T("Both entries saved",x+0.28,4.4,5,0.35,{color:MUT});});
box("The same compiled program. Only the file names changed.",L,5.3,W,0.8,{fill:{color:SAND},color:INK,fontSize:18});

// ---- 5 live
setup("card5",5,"Does it hold with a live model?",[["Skill","The same code review"],["Model","Claude Sonnet, called now"],["Versions","Sigil today first, then Ours"],["Runs","One each, first take"]],"python3 demo.py live","Three calls starting together","Live times change from run to run.");
const Z="Does it hold with a live model?",ZN="Live model calls, one run each. This part plays at normal speed.";
rec("live:go",5,Z,ZN,"First, Sigil today",y=>{["security","readability","tests"].forEach((t,i)=>{chip(t,IX,y+i*0.66,IW,GREY,INK,0.4);if(i<2)arrow(IX+IW/2,y+0.42+i*0.66,IX+IW/2,y+0.64+i*0.66,{width:1.25});});},"Nothing is replayed here. Claude Sonnet writes each answer now, one after another.");
rec("live:go2",5,Z,ZN,"Now ours",y=>{["security","readability","tests"].forEach((t,i)=>chip(t,IX,y+i*0.5,IW,OURS,CARD,0.4));},"The same three questions go to the model at the same moment.");
rec("live:done",5,Z,ZN,"It holds live, too",y=>{T(`${f2(lv.speedup)}×`,IX,y,IW,0.85,{fontFace:HEAD,bold:true,fontSize:44,color:OURS});T("faster in this one run",IX,y+0.85,IW,0.3,{color:MUT,fontSize:14});},"Both versions made three model calls. The wording differs, because a live model words each answer differently.");
mk("result5","DEMO 5 OF 5: RESULT",`Live, ours took ${f1(lv.ours)} s instead of ${f1(lv.today)} s.`,"One run each. In our evaluation, live runs of this task were 2.62× faster (median of 2 runs). The live HIPAA skill showed no clear gain.");
two(2.45,lv.today,lv.ours); box(`${f2(lv.speedup)}× faster in this run. Live times vary, so we measured with replay.`,L,5.3,W,0.8,{fill:{color:SAND},color:INK,fontSize:18});

// ---- recap
mk("recap","DEMO: RECAP","What the demo showed.","Results from this recording. The full evaluation comes next.");
[["Safe",`${race.right[1]} of ${race.runs} runs right`,`Data only, on the same skill: ${race.right[0]} of ${race.runs}.`],["Faster",`${f2(sp.speedup)}× with recorded answers`,`${f2(lv.speedup)}× in one live run, on our best-case skill.`],["Careful","Checks the real file","Two spellings of one file were kept in order."]].forEach(([c,a,b],i)=>{const y=2.2+i*1.2; S.addShape("line",{x:L,y,w:W,h:0,line:{color:SAND,width:1},objectName:nm("Rule")}); box(c,L,y+0.38,1.25,0.44,{fill:{color:OURS},fontSize:15}); T(a,2.5,y+0.1,4.5,1.0,{bold:true,fontSize:20,valign:"middle"}); T(b,7.1,y+0.1,5.3,1.0,{fontSize:17,valign:"middle",color:MUT});});
S.addShape("line",{x:L,y:5.8,w:W,h:0,line:{color:SAND,width:1},objectName:nm("Rule")});
fs.writeFileSync(process.env.IDS,JSON.stringify({ids,term:[TX,TY,TW,TH]}));
