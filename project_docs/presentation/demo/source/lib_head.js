const path=require("path"),fs=require("fs");
const pptxgen=require("pptxgenjs");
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
 ph("title","title",{x:L,y:0.88,w:W,h:1.1,fontSize:30,bold:true,color:INK,align:"left",valign:"top"}),...extra]});
frame("CONTENT",[ph("note","body",{x:L,y:6.78,w:10.8,h:0.42,fontSize:11,color:MUT,valign:"middle"})]);
frame("PLAIN");

const q=s=>s.replace(/(\w)'(\w)/g,"$1\u2019$2").replace(/s' /g,"s\u2019 ");
const Q=(t,o={})=>o.fontFace==MONO?t:typeof t=="string"?q(t):t.map(r=>(r.options||{}).fontFace==MONO?r:{...r,text:q(r.text)});
let n=0,S;
function slide(master,section,eyebrow,title,note){
 S=pres.addSlide({masterName:master,sectionTitle:section});
 if(eyebrow) S.addText(eyebrow,{placeholder:"eyebrow"}); S.addText(q(title),{placeholder:"title"});
 if(note) S.addText(q(note),{placeholder:"note"});
 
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

