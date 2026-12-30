import assert from "node:assert/strict";
import {createServer} from "node:http";
import {readFile,writeFile,mkdtemp,rm} from "node:fs/promises";
import {tmpdir} from "node:os";
import {join,resolve} from "node:path";
import {execFileSync} from "node:child_process";
import {pathToFileURL} from "node:url";

const root=resolve(process.argv[2]||"");
const {chromium}=await import(pathToFileURL(resolve("scratch/private-pdf-test/node_modules/playwright/index.mjs")).href);
// Actual generated PDFs, no internet corpus, no user documents.
function pdf(pageSpecs,{action=""}={}){
  const objects=new Map();
  const pageIds=pageSpecs.map((_,i)=>4+2*i);
  objects.set(1,"<< /Type /Catalog /Pages 2 0 R "+action+" >>");
  objects.set(2,"<< /Type /Pages /Count "+pageIds.length+" /Kids ["+pageIds.map(id=>id+" 0 R").join(" ")+"] >>");
  objects.set(3,"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>");
  const imageId=4+pageSpecs.length*2;
  let imageResource=false;
  for(let i=0;i<pageSpecs.length;i++){
    const id=pageIds[i],spec=pageSpecs[i];
    const image=spec==="__image__";
    if(image)imageResource=true;
    const multiline=spec!==null&&typeof spec==="object"&&Array.isArray(spec.lines);
    const content=multiline?"BT /F1 8 Tf 20 4980 Td "+spec.lines.map((line,i)=>(i?"0 -10 Td ":"")+"("+line+") Tj").join(" ")+" ET":image?"q 20 0 0 20 10 10 cm /Im0 Do Q":spec===null?"":"BT /F1 12 Tf 20 100 Td ("+spec+") Tj ET";
    objects.set(id,"<< /Type /Page /Parent 2 0 R /MediaBox "+(multiline?"[0 0 1000 5000]":"[0 0 200 200]")+" "+
      "/Resources << /Font << /F1 3 0 R >> "+(image?"/XObject << /Im0 "+imageId+" 0 R >>":"")+" >> /Contents "+(id+1)+" 0 R >>");
    objects.set(id+1,"<< /Length "+Buffer.byteLength(content)+" >>\nstream\n"+content+"\nendstream");
  }
  if(imageResource){
    const rgb="FF0000>";
    objects.set(imageId,"<< /Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /ASCIIHexDecode /Length "+rgb.length+" >>\nstream\n"+rgb+"\nendstream");
  }
  let text="%PDF-1.7\n";
  const offsets=[0];
  for(let i=1;i<=objects.size;i++){
    assert(objects.has(i));offsets.push(Buffer.byteLength(text));text+=i+" 0 obj\n"+objects.get(i)+"\nendobj\n";
  }
  const xref=Buffer.byteLength(text);
  text+="xref\n0 "+offsets.length+"\n0000000000 65535 f \n";
  for(const p of offsets.slice(1))text+=String(p).padStart(10,"0")+" 00000 n \n";
  text+="trailer\n<< /Size "+offsets.length+" /Root 1 0 R >>\nstartxref\n"+xref+"\n%%EOF\n";
  return Buffer.from(text);
}
const files=await mkdtemp(join(tmpdir(),"private-pdf-fixture-"));
const base=pdf(["First source page.",null,"Third source page."]);
await writeFile(join(files,"text.pdf"),base);
execFileSync("qpdf",["--encrypt","fixture-password","fixture-owner", "256","--",join(files,"text.pdf"),join(files,"encrypted.pdf")]);
execFileSync("qpdf",["--encrypt","","fixture-owner","256","--",join(files,"text.pdf"),join(files,"empty-password.pdf")]);
const allowed=new Map([["/bridge.mjs","bridge.mjs"],["/vendor/pdf.mjs","vendor/pdf.mjs"],["/vendor/pdf.worker.mjs","vendor/pdf.worker.mjs"]]);
const requested=[];
const server=createServer(async(req,res)=>{
  requested.push([req.method,req.url]);
  const pageCsp="default-src 'none'; script-src 'self'; worker-src 'self'; connect-src 'none'; img-src 'none'; font-src 'none'";
  if(req.url==="/"&&req.method==="GET"){
    res.writeHead(200,{"Content-Type":"text/html;charset=utf-8","Content-Security-Policy":pageCsp,"Cache-Control":"no-store"});
    res.end('<!doctype html><meta charset="utf-8"><title>Private PDF fixture</title><script type="module" src="/bridge.mjs"></script>');return;
  }
  if(req.method==="GET"&&allowed.has(req.url)){
    res.writeHead(200,{"Content-Type":"text/javascript;charset=utf-8","Cache-Control":"no-store","Content-Security-Policy":pageCsp});
    res.end(await readFile(join(root,allowed.get(req.url))));return;
  }
  res.writeHead(404);res.end();
});
await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
const origin="http://127.0.0.1:"+server.address().port;
const browser=await chromium.launch({headless:true,executablePath:process.env.CHROME_BIN});
try{
  const context=await browser.newContext({serviceWorkers:"block"});
  const external=[],pageErrors=[];
  await context.route("**/*",async route=>{
    if(!route.request().url().startsWith(origin+"/")){
      external.push(route.request().url().slice(0,80));await route.abort();return;
    }
    await route.continue();
  });
  const page=await context.newPage();
  page.on("pageerror",e=>pageErrors.push(e.name));
  await page.goto(origin+"/");
  await page.waitForFunction(()=>typeof globalThis.studyDeckParsePrivatePdf==="function");
  const run=async data=>JSON.parse(await page.evaluate(async bytes=>
    globalThis.studyDeckParsePrivatePdf(Uint8Array.from(bytes)),Array.from(data)));
  assert.deepEqual(await run(base),{status:"ok",pages:["First source page.","","Third source page."]});
  assert.deepEqual(await run(pdf(["__image__"])),{status:"no_text"});
  assert.deepEqual(await run(await readFile(join(files,"encrypted.pdf"))),{status:"encrypted"});
  assert.deepEqual(await run(await readFile(join(files,"empty-password.pdf"))),{status:"encrypted"});
  assert.deepEqual(await run(pdf(Array(25).fill("page"))),{status:"too_complex"});
  // Contain every glyph inside the declared page; an off-page long Tj is
  // correctly clipped by PDF.js and would not exercise the extraction cap.
  const longPage={lines:Array.from({length:350},(_,i)=>String(i).padStart(3,"0")+" "+"word ".repeat(20))};
  assert.deepEqual(await run(pdf([longPage])),{status:"too_complex"});
  assert.deepEqual(await run(Buffer.alloc(5*1024*1024+1)),{status:"too_large"});
  assert.deepEqual(await run(Buffer.from("not a PDF at all")),{status:"invalid"});
  assert.deepEqual(await run(Buffer.from("%PDF-1.7\nmalformed non-document\n%%EOF")),{status:"invalid"});
  // Script action is never executed, and active document is outside subset.
  const active=await run(pdf(["Unsafe action fixture."],{action:"/OpenAction << /S /JavaScript /JS (app.alert) >>"}));
  assert.deepEqual(active,{status:"unsupported"});
  const waitWorkerRelease=async()=>{for(let i=0;i<20&&page.workers().length>0;i++){await new Promise(resolve=>setTimeout(resolve,50))}};
  await waitWorkerRelease();
  assert.equal(page.workers().length,0,"worker released after completed/failed extraction");
  // Real worker starts but never responds; injected worker transport exception,
  // not false evidence that a malicious PDF itself has triggered timeout.
  await page.route("**/vendor/pdf.worker.mjs",route=>route.fulfill({
    status:200,contentType:"text/javascript",
    body:"self.onmessage = () => {};"
  }));
  const start=Date.now();
  assert.deepEqual(await run(base),{status:"timeout"});
  assert(Date.now()-start>=9500&&Date.now()-start<12500,"absolute worker deadline");
  await waitWorkerRelease();
  assert.equal(page.workers().length,0,"stalled worker terminated");
  assert.deepEqual(external,[],"no external requests");
  assert.deepEqual(pageErrors,[],"no unexpected page error");
  assert(requested.every(([method,url])=>method==="GET"&&(url==="/"||allowed.has(url))),"local static assets only");
  assert(requested.some(([,url])=>url==="/vendor/pdf.worker.mjs"),"actual worker fetched");
  await context.close();
  console.log("PASS real Chromium PDFs: pages, scan, passwords, malformed, complexity, oversized, scripts, bounded worker and no external requests.");
}finally{
  await browser.close();
  await new Promise(resolve=>server.close(resolve));
  await rm(files,{recursive:true,force:true});
}
