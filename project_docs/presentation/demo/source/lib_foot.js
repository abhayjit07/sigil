const JSZip=require("jszip");
(async()=>{const out=process.argv[2]; await pres.writeFile({fileName:out}); await applyTheme(out,THEME);
 // embed the three font families, so the deck looks the same on machines without them
 const z=await JSZip.loadAsync(fs.readFileSync(out)); let P=await z.file("ppt/presentation.xml").async("string"),R=await z.file("ppt/_rels/presentation.xml.rels").async("string"),T_=await z.file("[Content_Types].xml").async("string");
 let k=0,lst=""; for(const fam of ["Space Grotesk","Inter","JetBrains Mono"]){lst+=`<p:embeddedFont><p:font typeface="${fam}"/>`; for(const st of ["Regular","Bold"]){k++; z.file(`ppt/fonts/font${k}.fntdata`,fs.readFileSync(path.join(process.env.FONTS,`${fam.replace(/ /g,"")}-${st}.fntdata`))); R=R.replace("</Relationships>",`<Relationship Id="rIdF${k}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/font" Target="fonts/font${k}.fntdata"/></Relationships>`); lst+=`<p:${st.toLowerCase()} r:id="rIdF${k}"/>`;} lst+="</p:embeddedFont>";}
 P=P.replace('<p:presentation ','<p:presentation embedTrueTypeFonts="1" '); P=P.replace(/(<p:notesSz[^>]*\/>)/,`$1<p:embeddedFontLst>${lst}</p:embeddedFontLst>`); T_=T_.replace(/(<Types[^>]*>)/,'$1<Default Extension="fntdata" ContentType="application/x-fontdata"/>');
 z.file("ppt/presentation.xml",P);z.file("ppt/_rels/presentation.xml.rels",R);z.file("[Content_Types].xml",T_);
 for(const f of Object.keys(z.files)) if(z.files[f].dir) delete z.files[f];
 fs.writeFileSync(out,await z.generateAsync({type:"nodebuffer",compression:"DEFLATE"}));
})().catch(e=>{console.error(e);process.exit(1)});
