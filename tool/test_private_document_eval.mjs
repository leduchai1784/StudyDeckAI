import assert from "node:assert/strict";
import {createServer} from "node:http";
import {readFile,writeFile} from "node:fs/promises";
import {execFileSync} from "node:child_process";
import {resolve,extname,sep} from "node:path";
import {pathToFileURL} from "node:url";

const root=resolve(process.argv[2]||"");
const {chromium}=await import(pathToFileURL(resolve("scratch/private-pdf-test/node_modules/playwright/index.mjs")).href);
// Three actual PDF pages, including a blank second page. No external corpus.
function fixturePdf(){
  const objects=[
    "<< /Type /Catalog /Pages 2 0 R >>",
    "<< /Type /Pages /Count 3 /Kids [4 0 R 6 0 R 8 0 R] >>",
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"
  ];
  for(const text of ["Algebra uses symbols to represent numbers.",null,"Ecology studies relationships among living organisms."]){
    const stream=text===null?"":"BT /F1 12 Tf 20 100 Td ("+text+") Tj ET";
    const contentId=objects.length+2;
    objects.push("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 220] /Resources << /Font << /F1 3 0 R >> >> /Contents "+contentId+" 0 R >>");
    objects.push("<< /Length "+Buffer.byteLength(stream)+" >>\nstream\n"+stream+"\nendstream");
  }
  let data="%PDF-1.7\n",offsets=[];
  objects.forEach((object,i)=>{offsets.push(Buffer.byteLength(data));data+=(i+1)+" 0 obj\n"+object+"\nendobj\n"});
  const xref=Buffer.byteLength(data);
  data+="xref\n0 "+(objects.length+1)+"\n0000000000 65535 f \n";
  for(const offset of offsets)data+=String(offset).padStart(10,"0")+" 00000 n \n";
  data+="trailer\n<< /Size "+(objects.length+1)+" /Root 1 0 R >>\nstartxref\n"+xref+"\n%%EOF\n";
  return Buffer.from(data);
}
// ZIP is generated from three tiny synthetic OOXML parts. No real learner
// documents or external content; expected results fixed in checked-in JSON.
const docx=execFileSync("python3",["-c",`
import io,sys,zipfile
parts={
  '[Content_Types].xml':'<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>',
  '_rels/.rels':'<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="r1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>',
  'word/document.xml':'<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p><w:r><w:t>Past Simple describes completed events.</w:t></w:r></w:p><w:p/><w:p><w:r><w:t>Present Perfect links earlier actions to now.</w:t></w:r></w:p><w:p><w:r><w:t>Modal verbs express possibility.</w:t></w:r></w:p></w:body></w:document>'
}
out=io.BytesIO()
with zipfile.ZipFile(out,'w',compression=zipfile.ZIP_STORED) as z:
  for name,body in parts.items(): z.writestr(name,body)
sys.stdout.buffer.write(out.getvalue())
`]);
const documents={
  "learning.pdf":{mimeType:"application/pdf",buffer:fixturePdf()},
  "science.txt":{mimeType:"text/plain",buffer:Buffer.from("Photosynthesis converts light into chemical energy.\n\nMitochondria release usable energy.\n\nRoots absorb water from soil.")},
  "grammar.docx":{mimeType:"application/vnd.openxmlformats-officedocument.wordprocessingml.document",buffer:docx},
};
const cases=JSON.parse(await readFile("tool/private_document_eval_ground_truth.json","utf8"));
assert.equal(cases.length,24);
assert.equal(cases.filter(c=>c.expected.length>0).length,12);
assert.equal(cases.reduce((sum,c)=>sum+c.expected.length,0),13);
const workerPath="/private_pdf/vendor/pdf.worker.mjs";
const workerCsp="default-src 'none'; script-src 'self'; connect-src 'none'";
const vercel=JSON.parse(await readFile("vercel.json","utf8"));
assert(vercel.headers.some(entry=>entry.source===workerPath&&entry.headers.some(header=>
  header.key==="Content-Security-Policy"&&header.value===workerCsp)));
const mime={".html":"text/html",".js":"text/javascript",".mjs":"text/javascript",".wasm":"application/wasm",".json":"application/json",".otf":"font/otf",".ttf":"font/ttf",".png":"image/png",".woff2":"font/woff2"};
const requests=[];
const server=createServer(async(req,res)=>{
  const path=new URL(req.url,"http://localhost").pathname;
  requests.push([req.method,path]);
  if(req.method!=="GET"){res.writeHead(405);res.end();return;}
  const file=resolve(root,"."+ (path==="/"?"/index.html":path));
  if(!file.startsWith(root+sep)){res.writeHead(404);res.end();return;}
  try{
    const body=await readFile(file),headers={"Content-Type":mime[extname(file)]||"application/octet-stream","Cache-Control":"no-store"};
    if(path===workerPath)headers["Content-Security-Policy"]=workerCsp;
    res.writeHead(200,headers);res.end(body);
  }catch{res.writeHead(404);res.end();}
});
await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
const origin="http://127.0.0.1:"+server.address().port;
const browser=await chromium.launch({headless:true,executablePath:process.env.CHROME_BIN});
try{
  const context=await browser.newContext({serviceWorkers:"block"});
  const external=[];
  await context.route("**/*",async route=>{
    if(!route.request().url().startsWith(origin+"/")){external.push(route.request().url().slice(0,80));await route.abort();return;}
    await route.continue();
  });
  const page=await context.newPage();
  await page.goto(origin+"/");
  await page.waitForFunction(()=>JSON.parse(globalThis.privateDocumentEval||"{}").phase==="ready");
  assert(!requests.some(([,path])=>path.includes("/private_pdf/vendor/")),"PDF library not fetched before selection");
  let selected=null;
  const report=[];
  for(const c of cases){
    if(c.file!==selected){
      const chooser=page.waitForEvent("filechooser");
      await page.getByRole("button",{name:"Choose benchmark document"}).click();
      await (await chooser).setFiles({name:c.file,...documents[c.file]});
      await page.waitForFunction(name=>{const s=JSON.parse(globalThis.privateDocumentEval||"{}");return s.phase==="selected"&&s.filename===name||s.phase==="rejected"},c.file);
      const state=JSON.parse(await page.evaluate(()=>globalThis.privateDocumentEval));
      assert.deepEqual(state,{phase:"selected",filename:c.file});
      selected=c.file;
    }
    const input=page.getByRole("textbox",{name:"Benchmark question"});
    await input.fill(c.query);
    await page.getByRole("button",{name:"Search benchmark document"}).click();
    await page.waitForFunction(({file,query})=>{const s=JSON.parse(globalThis.privateDocumentEval||"{}");return s.phase==="searched"&&s.filename===file&&s.query===query},c);
    const actual=JSON.parse(await page.evaluate(()=>globalThis.privateDocumentEval));
    report.push({...c,actual:actual.matches,elapsed_us:actual.elapsed_us,case_pass:JSON.stringify(actual.matches)===JSON.stringify(c.expected)});
  }
  const positive=report.filter(c=>c.expected.length>0);
  const negative=report.filter(c=>c.expected.length===0);
  const exactCitationCount=report.reduce((total,c)=>total+c.actual.filter(hit=>c.expected.some(e=>JSON.stringify(e)===JSON.stringify(hit))).length,0);
  const returnedCount=report.reduce((n,c)=>n+c.actual.length,0);
  // Ground truth is fixed before running; exact quote+locator counts derive
  // from actual browser results, not from hand-entered measurements.
  const metrics={
    cases:report.length,case_pass:report.filter(c=>c.case_pass).length,
    positive:positive.length,hit_at_3:positive.filter(c=>c.actual.some(hit=>c.expected.some(e=>JSON.stringify(e)===JSON.stringify(hit)))).length,
    expected_citations:cases.reduce((n,c)=>n+c.expected.length,0),
    returned_citations:returnedCount,exact_citations:exactCitationCount,
    negative:negative.length,abstained:negative.filter(c=>c.actual.length===0).length,
    external_requests:external.length,
    elapsed_us:report.map(c=>c.elapsed_us),
  };
  await writeFile(process.argv[3]||"private-document-evaluation.json",JSON.stringify({metrics,cases:report},null,2)+"\n");
  console.log("PRIVATE DOCUMENT ACTUAL EVALUATION "+JSON.stringify(metrics));
  assert(requests.some(([,path])=>path===workerPath),"real PDF worker fetched");
  assert.deepEqual(external,[],"no external HTTP requests");
  assert(requests.every(([method])=>method==="GET"),"no upload or provider");
  assert.equal(metrics.case_pass,metrics.cases,"exact quote/locator and abstention expectations");
  await context.close();
}finally{
  await browser.close();await new Promise(resolve=>server.close(resolve));
}
