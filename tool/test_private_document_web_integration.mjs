import assert from "node:assert/strict";
import {createServer} from "node:http";
import {readFile} from "node:fs/promises";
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
  for(const text of ["First algebra page.",null,"Third ecology page."]){
    const stream=text===null?"":"BT /F1 12 Tf 20 100 Td ("+text+") Tj ET";
    const contentId=objects.length+2;
    objects.push("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 260 220] /Resources << /Font << /F1 3 0 R >> >> /Contents "+contentId+" 0 R >>");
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
  await page.waitForFunction(()=>JSON.parse(globalThis.privateDocumentFixture||"{}").phase==="ready");
  assert(!requests.some(([,path])=>path.includes("/private_pdf/vendor/")),"PDF library not fetched before selection");
  const chooser=page.waitForEvent("filechooser");
  await page.getByRole("button",{name:"Choose fixture"}).click();
  await (await chooser).setFiles({name:"lesson.pdf",mimeType:"application/pdf",buffer:fixturePdf()});
  await page.waitForFunction(()=>["passed","rejected","failed"].includes(JSON.parse(globalThis.privateDocumentFixture||"{}").phase));
  const result=JSON.parse(await page.evaluate(()=>globalThis.privateDocumentFixture));
  assert.deepEqual(result,{phase:"passed",filename:"lesson.pdf",matches:[{locator:"Trang 3",excerpt:"Third ecology page."}],crossPageMatches:0});
  assert(requests.some(([,path])=>path===workerPath),"real worker fetched from same origin");
  assert.deepEqual(external,[],"no external HTTP requests");
  assert(requests.every(([method])=>method==="GET"),"no upload or provider request");
  const invalid=page.waitForEvent("filechooser");
  await page.getByRole("button",{name:"Choose fixture"}).click();
  await (await invalid).setFiles({name:"broken.pdf",mimeType:"application/pdf",buffer:Buffer.from("not a PDF")});
  await page.waitForFunction(()=>JSON.parse(globalThis.privateDocumentFixture||"{}").phase==="rejected");
  const rejected=JSON.parse(await page.evaluate(()=>globalThis.privateDocumentFixture));
  assert.deepEqual(rejected,{phase:"rejected",kind:"invalidDocument"});
  await context.close();
  console.log("PASS real Flutter Web file chooser → PDF.js local worker → app parser → page-3 citation, cross-page abstention, malformed rejection and zero external requests.");
}finally{
  await browser.close();await new Promise(resolve=>server.close(resolve));
}
