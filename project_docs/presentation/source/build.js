const path=require("path"),fs=require("fs");
const pptxgen=require("pptxgenjs");
const NOTES=require("./notes.js");
const {applyTheme}=require(process.env.SKILL+"/scripts/apply_theme.js");
const THEME={name:"Sigil Effects",headFontFace:"Space Grotesk",bodyFontFace:"Inter",colors:{
 dk1:"1B2230",lt1:"F7F7F4",dk2:"4A5263",lt2:"E4E1D8",accent1:"1F5FA8",accent2:"B8530F",accent3:"8A93A3",
 accent4:"80B1E6",accent5:"C8312B",accent6:"FDFDFB",hlink:"1F5FA8",folHlink:"4A5263"}};
const pres=new pptxgen(); pres.layout="LAYOUT_WIDE"; pres.theme={headFontFace:THEME.headFontFace,bodyFontFace:THEME.bodyFontFace};
pres.title="Parallelizing AG-IR with Effect Inference"; pres.author="Group 2";
const C=pres.SchemeColor, K=THEME.colors;
const INK=C.text1,MUT=C.text2,BG=C.background1,SAND=C.background2,OURS=C.accent1,DATA=C.accent2,GREY=C.accent3,SKY=C.accent4,RED=C.accent5,CARD=C.accent6;
const MONO="JetBrains Mono", HEAD="+mj-lt";
const L=0.89,W=11.55;
const ph=(name,type,o,text="")=>({placeholder:{options:{name,type,margin:0,...o},text}});
pres.defineSlideMaster({title:"TITLE",background:{color:BG},objects:[
 ph("eyebrow","body",{x:L,y:0.82,w:9,h:0.35,fontSize:14,bold:true,color:MUT}),
 ph("title","title",{x:L,y:3.2,w:11.5,h:0.8,fontSize:40,bold:true,color:INK,align:"left",valign:"top"}),
 ph("sub","body",{x:L,y:4.1,w:11,h:0.5,fontSize:20,color:MUT}),
 ph("names","body",{x:L,y:5.95,w:9.4,h:0.4,fontSize:16,color:INK,valign:"middle"})]});
const frame=(title,extra=[])=>pres.defineSlideMaster({title,background:{color:BG},objects:[
 ph("eyebrow","body",{x:L,y:0.55,w:W,h:0.3,fontSize:13,bold:true,color:MUT}),
 ph("title","title",{x:L,y:0.88,w:W,h:1.1,fontSize:30,bold:true,color:INK,align:"left",valign:"top"}),...extra],
 slideNumber:{x:11.94,y:6.88,w:0.5,h:0.28,fontSize:11,color:MUT,align:"right",margin:0}});
frame("CONTENT",[ph("note","body",{x:L,y:6.78,w:10.8,h:0.42,fontSize:11,color:MUT,valign:"middle"})]);
frame("PLAIN");

const q=s=>s.replace(/(\w)'(\w)/g,"$1\u2019$2").replace(/s' /g,"s\u2019 ");
const Q=(t,o={})=>o.fontFace==MONO?t:typeof t=="string"?q(t):t.map(r=>(r.options||{}).fontFace==MONO?r:{...r,text:q(r.text)});
let n=0,S;
function slide(master,section,eyebrow,title,note){
 S=pres.addSlide({masterName:master,sectionTitle:section});
 if(eyebrow) S.addText(eyebrow,{placeholder:"eyebrow"}); S.addText(q(title),{placeholder:"title"});
 if(note) S.addText(q(note),{placeholder:"note"});
 const t=NOTES[n++]; S.addNotes(`SPEAKER: ${t.who}\nTIME: ${t.time}\n\nSAY:\n${t.say}`+(t.point?`\n\nPOINT AT: ${t.point}`:"")+(t.hand?`\n\nHAND OFF: ${t.hand}`:""));
 return S;}
let id=0; const nm=s=>`${s} ${++id}`;
const T=(text,x,y,w,h,o={})=>S.addText(Q(text,o),{x,y,w,h,margin:0,isTextBox:true,fontSize:16,color:INK,valign:"top",align:"left",objectName:nm("Text"),...o});
const card=(x,y,w,h,o={})=>S.addShape("roundRect",{x,y,w,h,rectRadius:0.07,fill:{color:o.fill||CARD},line:{color:o.line||SAND,width:o.lw||1},objectName:nm("Card")});
// a labelled box: one shape that carries its own text
const box=(text,x,y,w,h,o={})=>S.addText(Q(text,o),{shape:"roundRect",rectRadius:0.06,x,y,w,h,margin:0,align:"center",valign:"middle",fontSize:14,bold:true,color:CARD,fill:{color:INK},objectName:nm("Box"),...o});
const outline=(text,x,y,w,h,o={})=>box(text,x,y,w,h,{color:INK,fill:{color:CARD},line:{color:INK,width:1.5},...o});
const arrow=(x1,y1,x2,y2,o={})=>S.addShape("line",{x:Math.min(x1,x2),y:Math.min(y1,y2),w:Math.abs(x2-x1),h:Math.abs(y2-y1),flipV:(y2<y1)!==(x2<x1),flipH:false,line:{color:o.color||MUT,width:o.width||1.75,...(x2<x1?{beginArrowType:"triangle"}:{endArrowType:"triangle"})},objectName:nm("Arrow")});
const dot=(t,x,y,d=0.38)=>S.addText(t,{shape:"ellipse",x,y,w:d,h:d,margin:0,align:"center",valign:"middle",fontSize:14,bold:true,color:CARD,fill:{color:INK},objectName:nm("Number")});
const code=(lines,x,y,w,h,fs=14)=>T(lines.map(([t,c,b],i)=>({text:t,options:{color:c||INK,bold:!!b,breakLine:i<lines.length-1}})),x,y,w,h,{fontFace:MONO,fontSize:fs,lineSpacingMultiple:1.25});

// 1 -------------------------------------------------------------------- title
pres.addSection({title:"Problem"});
slide("TITLE","Problem","CSE 583 ADVANCED COMPILERS, FALL 2026","Parallelizing AG-IR with Effect Inference");
S.addText("Running an agent’s steps together, without breaking the result",{placeholder:"sub"});
S.addText("Abhayjit Singh Gulati · Adithyan Raja · Shankhanil Borthakur · Sri Satya Vinay Venneti",{placeholder:"names"});
card(L,1.55,6.78,1.2,{fill:SAND});
["A","B","C"].forEach((t,i)=>box(t,L+0.22+i*1.35,1.97,1.25,0.36,{fill:{color:GREY},color:INK,fontSize:13}));
arrow(5.2,2.15,5.85,2.15);
["A","B","C"].forEach((t,i)=>box(t,6.2,1.67+i*0.34,1.25,0.3,{fill:{color:OURS},fontSize:12}));
box("Group 2",11.04,5.9,1.4,0.5,{fontSize:18,fontFace:HEAD});

// 2 -------------------------------------------------------------------- sequential
slide("CONTENT","Problem","THE PROBLEM","Sigil runs every step in order,\neven when steps don't need each other.",
 "Code review skill (S01, written by us), task 0. Step times from one replayed run of recorded Claude Sonnet answers.");
[["SKILL.md","written instructions"],["AG-IR","a graph of typed steps"],["Jac program","runs the steps"]].forEach(([a,b],i)=>{
 const x=L+i*4.15; outline([{text:a,options:{bold:true,fontSize:18,breakLine:true}},{text:b,options:{bold:false,fontSize:14,color:MUT}}],x,2.2,3.25,0.85,{bold:false,line:{color:SAND,width:1}});
 if(i<2) arrow(x+3.35,2.63,x+4.05,2.63);});
{const x0=L,sc=0.515; // inches per second
 T("Sigil today: three reviews, one after another",x0,3.4,8,0.3,{bold:true});
 let x=x0; [["Security",5.53],["Readability",6.16],["Tests",5.61]].forEach(([t,s])=>{box(t,x,3.78,s*sc-0.05,0.5,{fill:{color:GREY},color:INK});x+=s*sc;});
 T("17.3 s",x+0.15,3.78,1.9,0.5,{bold:true,fontSize:26,fontFace:HEAD,valign:"middle"});
 T("If they could overlap",x0,4.65,8,0.3,{bold:true});
 [["Security",5.53],["Readability",6.16],["Tests",5.61]].forEach(([t,s],i)=>box(t,x0,5.03+i*0.5,s*sc,0.43,{fill:{color:OURS}}));
 T("about 6.2 s",x0+6.16*sc+0.2,5.03,3,1.43,{bold:true,fontSize:26,fontFace:HEAD,valign:"middle",color:OURS});
 T("Each review reads only the code change. No review uses another one's answer.",7.6,5.03,4.8,1.43,{color:MUT,valign:"middle"});}

// 3 -------------------------------------------------------------------- race
slide("CONTENT","Problem","THE PROBLEM","Steps that share no data can still clash.",
 "The example from our report. Both tools read the file, add one entry, and write it back. Sigil already finds such pairs, but only prints them as advice.");
card(L,2.2,4.7,4.3);
T("What Sigil checks: data",L+0.28,2.42,4.2,0.3,{bold:true,fontSize:18});
[["Step B","summary","save_status"],["Step C","metadata","metadata_status"]].forEach(([a,r,w],i)=>{
 const y=2.95+i*1.22; outline([{text:a,options:{bold:true,fontSize:16,breakLine:true}},{text:"reads "+r,options:{bold:false,breakLine:true}},{text:"writes "+w,options:{bold:false}}],L+0.28,y,4.14,1.07,{bold:false,line:{color:SAND,width:1},fill:{color:BG}});});
box("Nothing shared: looks independent",L+0.28,5.65,4.14,0.5,{fill:{color:SAND},color:INK});
card(5.85,2.2,6.59,4.3,{line:INK,lw:1.75});
T("What really happens: both use output.json",6.13,2.42,6.1,0.3,{bold:true,fontSize:18});
T("Step B",6.13,2.95,1.7,0.28,{bold:true,align:"center"}); T("output.json",8.2,2.95,1.9,0.28,{bold:true,align:"center"}); T("Step C",10.47,2.95,1.7,0.28,{bold:true,align:"center"});
{const c=[["{ }",MUT],["{ summary }",INK],["{ metadata }",RED]],ys=[3.35,4.1,4.85];
 c.forEach(([t,co],i)=>outline(t,8.2,ys[i],1.9,0.5,{fontFace:MONO,fontSize:13,color:co,line:{color:i==2?RED:SAND,width:1.5},fill:{color:BG}}));
 box("read",6.13,3.35,1.7,0.5,{fill:{color:SKY},color:INK}); arrow(8.12,3.6,7.9,3.6); 
 box("read",10.47,3.35,1.7,0.5,{fill:{color:SKY},color:INK}); arrow(10.17,3.6,10.4,3.6);
 box("write",6.13,4.1,1.7,0.5,{fill:{color:DATA}}); arrow(7.88,4.35,8.14,4.35);
 box("write",10.47,4.85,1.7,0.5,{fill:{color:DATA}}); arrow(10.42,5.1,10.16,5.1);}
box("The summary is lost, with no error message",6.13,5.65,6.04,0.5,{fill:{color:RED},fontSize:16});

// 4 -------------------------------------------------------------------- idea
pres.addSection({title:"Method"});
slide("CONTENT","Method","OUR IDEA","Read what each tool touches,\nthen overlap only steps that can't clash.",
 "An effect is one thing a step does to the outside world, such as reading or writing a file.");
[["1","Read the code","What does each tool read and write?"],["2","Find conflicts","Same file, and at least one writes."],["3","Group steps","Neighbours with no conflict form a stage."],["4","Run in parallel","Start a stage together, then wait for all of it."]].forEach(([k,a,b],i)=>{
 const w=2.67,x=L+i*2.96; card(x,2.2,w,3.35); dot(k,x+0.22,2.42); T(a,x+0.7,2.42,w-0.8,0.38,{bold:true,fontSize:17,valign:"middle"}); T(b,x+0.22,4.5,w-0.4,0.9,{color:MUT});
 const gx=x+0.22,gw=w-0.44;
 if(i==0){card(gx,3.1,gw,1.1,{fill:BG}); T([{text:"open(",options:{}},{text:'"log.json"',options:{color:DATA,bold:true}},{text:",",options:{breakLine:true}},{text:'     "w"',options:{color:DATA,bold:true}},{text:")",options:{}}],gx+0.15,3.1,gw-0.2,1.1,{fontFace:MONO,fontSize:14,valign:"middle"});}
 if(i==1){box("B",gx,3.1,0.55,0.45,{fill:{color:DATA}});box("C",gx+gw-0.55,3.1,0.55,0.45,{fill:{color:DATA}});outline("log.json",gx+0.4,3.77,gw-0.8,0.43,{fontFace:MONO,fontSize:13,line:{color:RED,width:1.5}});arrow(gx+0.28,3.55,gx+0.7,3.75,{color:RED});arrow(gx+gw-0.28,3.55,gx+gw-0.7,3.75,{color:RED});}
 if(i==2){card(gx,3.1,1.35,1.1,{fill:BG,line:OURS,lw:1.75});box("A",gx+0.12,3.42,0.5,0.45,{fill:{color:OURS}});box("B",gx+0.73,3.42,0.5,0.45,{fill:{color:OURS}});box("C",gx+1.62,3.42,0.5,0.45,{fill:{color:GREY},color:INK});}
 if(i==3){box("A",gx,3.14,1.25,0.45,{fill:{color:OURS}});box("B",gx,3.71,1.25,0.45,{fill:{color:OURS}});arrow(gx+1.32,3.65,gx+1.6,3.65);box("C",gx+1.68,3.42,0.55,0.45,{fill:{color:GREY},color:INK});}
});
box("Ordinary compiler analysis inside Sigil's back end. No extra model calls.",L,5.87,W,0.62,{fill:{color:SAND},color:INK,fontSize:17});

// 5 -------------------------------------------------------------------- inference
slide("CONTENT","Method","STEP 1: READ THE CODE","Effects come from the code, not the description.",
 "Works on Python and shell. Tracks files, network, environment variables, and data changed in place.");
card(L,2.2,6.3,2.35);
T("The tool's code",L+0.28,2.36,5,0.28,{bold:true,fontSize:14,color:MUT});
code([["def save_summary(summary):"],['    d = json.load(open("output.json"))',OURS,1],['    d["summary"] = summary'],['    json.dump(d, open("output.json", "w"))',DATA,1],['    return "saved"']],L+0.28,2.75,5.9,1.7,14);
arrow(7.3,3.38,7.85,3.38);
card(7.98,2.2,4.46,2.35,{line:INK,lw:1.75});
T("Its effects",8.26,2.36,4,0.28,{bold:true,fontSize:14,color:MUT});
box("fs:read(output.json)",8.26,2.82,3.9,0.55,{fill:{color:OURS},fontFace:MONO,fontSize:15});
box("fs:write(output.json)",8.26,3.58,3.9,0.55,{fill:{color:DATA},fontFace:MONO,fontSize:15});
T("What if the author also declares effects?",L,4.85,W,0.3,{bold:true,fontSize:18});
{const h=o=>({bold:true,color:MUT,fontSize:13,...o}); const c=(t,o={})=>({text:q(t),options:{fontSize:15,color:INK,...o}});
 const bd=[{type:"solid",pt:0.75,color:K.lt2},{type:"none"},{type:"solid",pt:0.75,color:K.lt2},{type:"none"}];
 S.addTable([[c("",h()),c("No declaration",h()),c("With a declaration",h())],
  [c("We can read the code",{bold:true}),c("Use what the code shows"),c("Check it, and add anything it missed")],
  [c("We can't read the code",{bold:true}),c("Assume it may touch everything"),c("Trust the author, and flag it")]],
  {x:L,y:5.22,w:W,colW:[3.35,3.9,4.3],rowH:[0.36,0.5,0.5],border:bd.length?{type:"solid",pt:0.75,color:K.lt2}:undefined,fill:{color:CARD},valign:"middle",margin:[0.03,0.12,0.03,0.12],objectName:"Declaration table"});}

// 6 -------------------------------------------------------------------- cases
slide("CONTENT","Method","STEP 2: FIND CONFLICTS","Two names can mean one file,\nso some pairs are checked at run time.",
 "A target we can't work out from the code counts as a conflict, so the steps stay in order.");
[["Same file, one writes",["log.json","log.json"],"write","write","Keep in order","decided when compiling",GREY,INK],
 ["Nothing clashes",["data.csv","data.csv"],"read","read","Run together","decided when compiling",OURS,CARD],
 ["Different names",["path_a","path_b"],"write","write","Check, then decide","decided just before running",INK,CARD]].forEach(([t,f,m1,m2,v,sub,fc,tc],i)=>{
 const w=i<2?3.4:4.15,x=[L,L+3.7,L+7.4][i]; card(x,2.2,w,4.3,i==2?{line:INK,lw:1.75}:{});
 T(t,x+0.26,2.42,w-0.5,0.35,{bold:true,fontSize:18});
 f.forEach((p,j)=>{const y=2.98+j*0.6; T("Step "+(j?"B":"A"),x+0.26,y,0.75,0.45,{valign:"middle",fontSize:14,color:MUT}); box(j?m2:m1,x+1.0,y,0.72,0.45,{fontSize:13,fill:{color:m1=="read"?SKY:DATA},color:m1=="read"?INK:CARD}); outline(p,x+1.8,y,w-2.06,0.45,{fontFace:MONO,fontSize:13,line:{color:SAND,width:1},fill:{color:BG}});});
 if(i<2){box(v,x+0.26,5.08,w-0.52,0.55,{fill:{color:fc},color:tc,fontSize:17}); T(sub,x+0.26,6.0,w-0.52,0.3,{fontSize:14,color:MUT,align:"center"});}
 else{ T("Same real file?",x+0.26,4.3,w-0.52,0.3,{fontSize:15,bold:true});
  [["No","Run together",OURS,CARD],["Yes","Keep in order",GREY,INK]].forEach(([a,b,fc2,tc2],j)=>{const y=4.75+j*0.6; T(a,x+0.26,y,0.5,0.46,{bold:true,valign:"middle"}); arrow(x+0.78,y+0.23,x+1.12,y+0.23); box(b,x+1.22,y,w-1.48,0.46,{fill:{color:fc2},color:tc2,fontSize:16});});
  T(sub,x+0.26,6.0,w-0.52,0.3,{fontSize:14,color:MUT,align:"center"});}
});

// 7 -------------------------------------------------------------------- lowering
slide("CONTENT","Method","STEPS 3 AND 4: RUN IN PARALLEL","The steps stay the same. Only the start changes.",
 "Generated Jac, simplified. If one step fails, the others still finish, and then the error is raised.");
card(L,2.2,6.5,4.3);
T("What the compiler writes for a stage",L+0.28,2.4,6,0.3,{bold:true,fontSize:14,color:MUT});
code([["if files_are_distinct(a_path, b_path) {",INK,1],["    a = flow self.write_a();",OURS,1],["    b = flow self.write_b();",OURS,1],["    wait a;",OURS,1],["    wait b;",OURS,1],["} else {",INK,1],["    self.write_a();",MUT,1],["    self.write_b();",MUT,1],["}",INK,1]],L+0.28,2.95,6,3.3,16);
{const x=7.75; outline("Different files?",x+1.25,2.2,2.2,0.6);
 arrow(x+1.7,2.85,x+1.0,3.4); arrow(x+3.0,2.85,x+3.7,3.4); T("yes",x+0.75,2.93,0.5,0.3,{bold:true,fontSize:14}); T("no",x+3.55,2.93,0.5,0.3,{bold:true,fontSize:14});
 card(x,3.5,2.15,3.0); card(x+2.54,3.5,2.15,3.0);
 T("Together",x,3.64,2.15,0.3,{bold:true,align:"center"}); T("In order",x+2.54,3.64,2.15,0.3,{bold:true,align:"center"});
 box("A",x+0.2,4.15,0.8,0.95,{fill:{color:OURS}}); box("B",x+1.15,4.15,0.8,0.95,{fill:{color:OURS}});
 box("A",x+3.21,4.15,0.8,0.75,{fill:{color:GREY},color:INK}); arrow(x+3.61,4.93,x+3.61,5.15); box("B",x+3.21,5.2,0.8,0.75,{fill:{color:GREY},color:INK});
 T("wait for both",x,5.25,2.15,0.3,{align:"center",fontSize:14,color:MUT}); T("as Sigil does today",x+2.54,6.08,2.15,0.3,{align:"center",fontSize:14,color:MUT});}

// 8 -------------------------------------------------------------------- demo
pres.addSection({title:"Demo"});
slide("CONTENT","Demo","DEMO","Three questions, then one live run.",
 "Where a step calls the model, scenes 1 to 3 replay its recorded answer at its real speed. Only the last clip calls the model live.");
[["1","Is it safe?","A skill that audits a data file. Several steps write to one log.","Watch for: an entry missing from the log."],["2","Is it faster?","The code review skill, Sigil today beside ours.","Watch for: the two timers."],["3","What if two names are one file?","One compiled program, run on two different files, then on one file written two ways.","Watch for: the check changing its decision."]].forEach(([k,q,d,w],i)=>{
 const x=L+i*3.95; card(x,2.2,3.65,3.35); dot(k,x+0.28,2.48,0.46); T(q,x+0.28,3.1,3.1,0.75,{bold:true,fontSize:21,fontFace:HEAD}); T(d,x+0.28,3.9,3.1,0.85); T(w,x+0.28,4.82,3.1,0.6,{color:OURS,bold:true,fontSize:14});});
box("Then: the code review once more, with a live model",L,5.87,W,0.62,{fontSize:17});

// 9 -------------------------------------------------------------------- setup
pres.addSection({title:"Results"});
slide("CONTENT","Results","HOW WE MEASURED","If the output differs, it's a race.",
 "11 skills we wrote, 2 variants of one of them, a real HIPAA skill compiled two ways, and 2 Sigil examples. Version names in our report: upstream, seq, carries, effects.");
card(L,2.2,3.1,2.75); T("Record once",L+0.28,2.42,2.6,0.35,{bold:true,fontSize:18}); T("Run each task once with Claude Sonnet. Save every answer and how long it took.",L+0.28,2.9,2.6,1.9,{color:MUT});
arrow(4.08,3.57,4.5,3.57);
card(4.6,2.2,4.15,2.75,{line:INK,lw:1.75}); T("Replay in four versions",4.88,2.42,3.7,0.35,{bold:true,fontSize:18});
[["Sigil today",GREY],["Ours, parallel off",SKY],["Data only (no effects)",DATA],["Ours",OURS]].forEach(([t,c],i)=>{const y=2.95+i*0.46; S.addShape("roundRect",{x:4.88,y:y+0.05,w:0.24,h:0.24,rectRadius:0.04,fill:{color:c},objectName:nm("Key")}); T(t,5.24,y,3.4,0.34,{valign:"middle",bold:t=="Ours"});});
arrow(8.83,3.57,9.25,3.57);
card(9.35,2.2,3.09,2.75); T("Compare",9.63,2.42,2.6,0.35,{bold:true,fontSize:18}); T("The report and every file must match Sigil today, byte for byte.",9.63,2.9,2.6,1.9,{color:MUT});
[["33","tasks"],["310","runs per version"],["17","compiled skills"]].forEach(([a,b],i)=>{const x=L+i*3.95; T([{text:a,options:{fontFace:HEAD,fontSize:44,bold:true}},{text:"  "+b,options:{fontSize:18,color:MUT}}],x,5.35,3.8,0.95,{valign:"middle"});});

// 10 ------------------------------------------------------------------- correctness
const chartBase={catAxisLabelFontFace:"Inter",valAxisLabelFontFace:"Inter",dataLabelFontFace:"Inter",catAxisLabelColor:INK,dataLabelColor:INK,catAxisLabelFontSize:14,dataLabelFontSize:14,dataLabelFontBold:true,valAxisHidden:true,valGridLine:{style:"none"},catGridLine:{style:"none"},showLegend:false,showValue:true,dataLabelPosition:"outEnd",catAxisLineColor:K.accent3};
slide("CONTENT","Results","IS IT CORRECT?","Without effects, 81 of 310 runs went wrong.\nWith effects, none did.",
 "“Ours, parallel off” was also 310 of 310. In 55 of our 310 runs, a step that writes a file ran beside another step. This is evidence, not a proof.");
T("Correct runs, out of 310",L,2.2,6.3,0.3,{bold:true,fontSize:16});
S.addChart(pres.charts.BAR,[{name:"Correct runs",labels:["Sigil today","Data only","Ours"],values:[310,229,310]}],{x:L,y:2.6,w:6.3,h:3.35,layout:{x:0,y:0.02,w:1,h:0.96},catAxisHidden:true,barDir:"col",barGapWidthPct:45,chartColors:[K.accent3,K.accent2,K.accent1],...chartBase,dataLabelFontSize:24,catAxisLabelFontSize:16,catAxisLabelFontBold:true,valAxisMinVal:0,valAxisMaxVal:375,altText:"Column chart of correct runs out of 310. Sigil today 310, data only 229, ours 310.",objectName:"Correct runs chart"});
["Sigil today","Data only","Ours"].forEach((t,i)=>T(t,L+i*2.1,6.03,2.1,0.35,{align:"center",bold:true,fontSize:17}));
card(7.55,2.2,4.89,4.3); T("Where the 81 failures came from",7.83,2.42,4.4,0.35,{bold:true,fontSize:18});
[["28 of 60","skills as we wrote them"],["13 of 40","one skill, tools falsely declared harmless"],["40 of 40","one skill, slowed to make the race easy to hit"]].forEach(([a,b],i)=>{const y=2.98+i*0.83; T(a,7.83,y,1.75,0.68,{fontFace:HEAD,bold:true,fontSize:23,color:DATA,valign:"middle"}); T(b,9.68,y,2.55,0.68,{fontSize:15,valign:"middle"});});
box("Lost updates, crashes,\nor scrambled sections",7.83,5.58,4.33,0.68,{fill:{color:SAND},color:INK,fontSize:14});

// 11 ------------------------------------------------------------------- speed
slide("CONTENT","Results","IS IT FASTER?","Independent model calls run up to 2.8× faster.\nThe real HIPAA skill gains 5–9%.",
 "The 14 tasks with a model call inside a stage. HIPAA: (a) compiled by Sigil, (b) by Claude Code. Average over all 33 tasks: 1.16×.");
T("Speedup per task (1.0 = same speed as Sigil today)",L,2.2,8,0.3,{bold:true,fontSize:16});
{const G=[["Code review",[2.79,2.03]],["Release notes",[1.91,1.84]],["Article digest",[1.59,1.79,1.74]],["Search summary",[1.28]],["HIPAA (a)",[1.09,1.05]],["HIPAA (b)",[1.06,1.05]],["Report sections",[1.00,1.00]]];
 const labels=[],values=[],mid=[]; G.forEach(([g,v],i)=>{if(i){labels.push(" ".repeat(i));values.push(null);} mid.push(values.length+v.length/2); v.forEach((z,j)=>{labels.push(g+" "+(j+1));values.push(z);});});
 const cx=L-0.05,cw=8.0,sw=cw/values.length;
 S.addChart(pres.charts.BAR,[{name:"Speedup",labels,values}],{x:cx,y:2.6,w:cw,h:3.3,layout:{x:0,y:0.02,w:1,h:0.96},barDir:"col",barGapWidthPct:14,chartColors:[K.accent1],...chartBase,catAxisHidden:true,dataLabelFormatCode:"0.00",dataLabelFontSize:12,valAxisMinVal:0,valAxisMaxVal:3.1,altText:"Column chart of speedups per task. Code review 2.79 and 2.03, release notes 1.91 and 1.84, article digest 1.59, 1.79 and 1.74, search summary 1.28, HIPAA 1.09, 1.05, 1.06 and 1.05, report sections 1.00 and 1.00.",objectName:"Speedup chart"});
 G.forEach(([g],i)=>T(g.replace(/ (?=\S+$)/,"\n"),cx+mid[i]*sw-0.55,5.95,1.1,0.5,{align:"center",fontSize:14,bold:g.startsWith("HIPAA")}));}
T("1.44×",9.2,2.2,3.24,0.8,{fontFace:HEAD,bold:true,fontSize:48,color:OURS,valign:"middle"});
T("average over these 14 tasks",9.2,3.02,3.24,0.35,{color:MUT});
card(9.2,3.65,3.24,2.85); T("Where it comes from",9.42,3.83,2.85,0.3,{bold:true});
T([{text:"Here, all from model calls. Our tools take only milliseconds.",options:{breakLine:true}},{text:"With 1-second tools, two steps ran "},{text:"1.96×",options:{bold:true,color:OURS}},{text:" faster in small tests."}],9.42,4.22,2.85,2.15,{fontSize:15,paraSpaceAfter:8});

// 12 ------------------------------------------------------------------- summary
slide("PLAIN","Results","SUMMARY","Sigil could see shared data.\nNow it can also see shared files.");
{const rows=[["Idea",INK,"Read what each tool touches","Sigil's advice becomes something it can safely act on."],["Correct",OURS,"310 of 310 runs","The same approach without effects: 229 of 310."],["Faster",OURS,"Up to 2.79×, 1.44× on average","Only 5–9% on the real HIPAA skill, where one long call dominates."],["Limits",DATA,"Few skills, mostly our own","The analysis has known gaps. Here, overlapping only model calls would do as well."],["Next",INK,"Real skills with slow tools","Also: group steps that aren't neighbours, and run one step over a list in parallel."]];
 rows.forEach(([c,f,a,b],i)=>{const y=2.2+i*0.9; S.addShape("line",{x:L,y,w:W,h:0,line:{color:SAND,width:1},objectName:nm("Rule")}); box(c,L,y+0.26,1.15,0.38,{fill:{color:f}}); T(a,2.35,y+0.05,4.0,0.8,{bold:true,fontSize:17,valign:"middle"}); T(b,6.55,y+0.05,5.89,0.8,{valign:"middle",color:MUT});});
 S.addShape("line",{x:L,y:2.2+5*0.9,w:W,h:0,line:{color:SAND,width:1},objectName:nm("Rule")});}

// 13 ------------------------------------------------------------------- references
slide("PLAIN","Results","SOURCES","References");
T(["J. Dantanarayana, S. Kashmira, L. Tang, J. Mars. SIGIL: Skill Compilation for Reliable and Efficient Agent Execution. arXiv:2607.27309, 2026.",
"Sigil: the skill compiler. GitHub repository, github.com/sigilagent/sigil. We compare against v0.7.16.",
"A. J. Bernstein. Analysis of Programs for Parallel Processing. IEEE Transactions on Electronic Computers, 1966.",
"J. M. Lucassen, D. K. Gifford. Polymorphic Effect Systems. POPL 1988.",
"R. L. Bocchino Jr. et al. A Type and Effect System for Deterministic Parallel Java. OOPSLA 2009.",
"S. Kim et al. An LLM Compiler for Parallel Function Calling. ICML 2024.",
"J. L. Dantanarayana et al. MTP: A Meaning-Typed Language Abstraction for AI-Integrated Programming. PACMPL, 2025.",
"Jaseci Labs. The Jac Programming Language and Jaseci Stack. jac-lang.org."].map((t,i,a)=>({text:t,options:{bullet:{type:"number"},breakLine:i<a.length-1}})),L,1.85,W,4.8,{fontSize:15,paraSpaceAfter:9});

const JSZip=require("jszip");
(async()=>{const out=process.argv[2]; await pres.writeFile({fileName:out}); await applyTheme(out,THEME);
 // embed the three font families, so the deck looks the same on machines without them
 const z=await JSZip.loadAsync(fs.readFileSync(out)); let P=await z.file("ppt/presentation.xml").async("string"),R=await z.file("ppt/_rels/presentation.xml.rels").async("string"),T_=await z.file("[Content_Types].xml").async("string");
 let k=0,lst=""; for(const fam of ["Space Grotesk","Inter","JetBrains Mono"]){lst+=`<p:embeddedFont><p:font typeface="${fam}"/>`; for(const st of ["Regular","Bold"]){k++; z.file(`ppt/fonts/font${k}.fntdata`,fs.readFileSync(path.join(process.env.FONTS,`${fam.replace(/ /g,"")}-${st}.fntdata`))); R=R.replace("</Relationships>",`<Relationship Id="rIdF${k}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/font" Target="fonts/font${k}.fntdata"/></Relationships>`); lst+=`<p:${st.toLowerCase()} r:id="rIdF${k}"/>`;} lst+="</p:embeddedFont>";}
 P=P.replace('<p:presentation ','<p:presentation embedTrueTypeFonts="1" '); P=P.replace(/(<p:notesSz[^>]*\/>)/,`$1<p:embeddedFontLst>${lst}</p:embeddedFontLst>`); T_=T_.replace(/(<Types[^>]*>)/,'$1<Default Extension="fntdata" ContentType="application/x-fontdata"/>');
 z.file("ppt/presentation.xml",P);z.file("ppt/_rels/presentation.xml.rels",R);z.file("[Content_Types].xml",T_);
 for(const f of Object.keys(z.files)) if(z.files[f].dir) delete z.files[f];
 fs.writeFileSync(out,await z.generateAsync({type:"nodebuffer",compression:"DEFLATE"}));
 const wc=NOTES.map(t=>t.say.split(/\s+/).length); console.log("words",wc.join(" "),"total",wc.reduce((a,b)=>a+b));
})().catch(e=>{console.error(e);process.exit(1)});
