// Standalone same-origin extraction prototype. No viewer, forms, links, OCR,
// provider, server upload, persistence or user-derived URLs.
const MAX_BYTES=5*1024*1024;
const MAX_PAGES=24;
const MAX_PAGE_UNITS=32*1024;
const MAX_TOTAL_UNITS=256*1024;
const MAX_ITEMS=10000;
const MAX_MS=10000;
const VERSION="6.4.299";
class Failure extends Error {constructor(code){super(code);this.code=code}}
const fail=code=>{throw new Failure(code)};
function pdfHeader(data){
  if(!(data instanceof Uint8Array)||data.length<12)return false;
  // Strict PDF magic. No prefix, zip, object or image masquerading as PDF.
  return data[0]===37&&data[1]===80&&data[2]===68&&data[3]===70&&data[4]===45&&
    (data[5]===49||data[5]===50)&&data[6]===46&&data[7]>=48&&data[7]<=57;
}
export async function extractPrivatePdf(bytes){
  if(!(bytes instanceof Uint8Array))return {status:"invalid"};
  if(bytes.length>MAX_BYTES)return {status:"too_large"};
  if(!pdfHeader(bytes))return {status:"invalid"};
  let stopped=false,worker=null,task=null,wrapper=null,reader=null,timer=null;
  let parsing=false;
  let rejectDeadline;
  const deadline=new Promise((_,reject)=>{rejectDeadline=reject});
  timer=setTimeout(()=>{stopped=true;worker?.terminate();rejectDeadline(new Failure("timeout"))},MAX_MS);
  const guard=()=>{if(stopped)fail("timeout")};
  const bounded=promise=>Promise.race([promise,deadline]);
  const onWorkerError=()=>{if(!stopped){stopped=true;worker?.terminate();rejectDeadline(new Failure("unavailable"))}};
  try{
    // Both assets are supplied by the exact integrity-checked local package step.
    const library=await bounded(import("./vendor/pdf.mjs"));
    guard();
    if(library.version!==VERSION)fail("unavailable");
    const workerUrl=new URL("./vendor/pdf.worker.mjs",import.meta.url);
    if(workerUrl.origin!==location.origin)fail("unavailable");
    worker=new Worker(workerUrl,{type:"module",credentials:"same-origin"});
    worker.addEventListener("error",onWorkerError,{once:true});
    worker.addEventListener("messageerror",onWorkerError,{once:true});
    // Explicit port: never permit automatic fake-worker fallback on main thread.
    wrapper=new library.PDFWorker({port:worker,verbosity:0});
    // Byte copy, not a URL. No cMap/font/ICC/wasm resource URL, no network PDF
    // source and no viewer scripting. Worker data transfer remains in this tab.
    parsing=true;
    task=library.getDocument({data:bytes.slice(),worker:wrapper,
      stopAtErrors:true,enableXfa:false,useWasm:false,useWorkerFetch:false,
      useSystemFonts:false,disableFontFace:true,disableAutoFetch:true,
      disableRange:true,disableStream:true,maxImageSize:1024*1024,verbosity:0});
    // A password prompt is not a supported document; never solicit its password.
    task.onPassword=()=>{stopped=true;worker?.terminate();rejectDeadline(new Failure("encrypted"))};
    const doc=await bounded(task.promise);
    guard();
    if(!Number.isInteger(doc.numPages)||doc.numPages<1||doc.numPages>MAX_PAGES)fail("too_complex");
    // getPermissions() non-null indicates even an empty-password encryption.
    const permissions=await bounded(doc.getPermissions());
    guard();
    if(permissions!==null)fail("encrypted");
    if(doc.isPureXfa||await bounded(doc.hasJSActions()))fail("unsupported");
    const pages=[];
    let total=0,items=0;
    for(let n=1;n<=doc.numPages;n++){
      const page=await bounded(doc.getPage(n));guard();
      const chunks=[];let length=0;
      // Pull the page text incrementally rather than materializing all page items.
      reader=page.streamTextContent({includeMarkedContent:false,disableNormalization:true}).getReader();
      for(;;){
        const step=await bounded(reader.read());guard();
        if(step.done)break;
        if(!Array.isArray(step.value?.items))fail("invalid");
        for(const item of step.value.items){
          if(typeof item?.str!=="string"||typeof item.hasEOL!=="boolean")fail("invalid");
          if(++items>MAX_ITEMS)fail("too_complex");
          const separator=item.hasEOL?"\n":" ";
          if(item.str.length+separator.length>MAX_PAGE_UNITS-length||
             item.str.length+separator.length>MAX_TOTAL_UNITS-total)fail("too_complex");
          // Separate parser text items conservatively; never concatenate fragments
          // into a fabricated token. Citation is extracted page text, not layout.
          chunks.push(item.str,separator);
          length+=item.str.length+separator.length;
          total+=item.str.length+separator.length;
        }
      }
      reader.releaseLock();reader=null;
      pages.push(chunks.join("").trim());
      page.cleanup();
    }
    if(!pages.some(page=>page.trim().length>0))fail("no_text");
    guard();
    return {status:"ok",pages};
  }catch(error){
    // No exception text, PDF bytes, page contents or identity in errors.
    const code=error instanceof Failure?error.code:
      error?.name==="PasswordException"?"encrypted":parsing?"invalid":"unavailable";
    return {status:code};
  }finally{
    stopped=true;clearTimeout(timer);
    // Terminate the real worker immediately even if a malformed file stalls.
    // No await on cleanup so a dead worker cannot extend the deadline.
    if(reader){void reader.cancel().catch(()=>{});try{reader.releaseLock()}catch{}}
    if(task){void task.destroy().catch(()=>{})}
    if(wrapper){try{wrapper.destroy()}catch{}}
    if(worker){worker.removeEventListener("error",onWorkerError);
      worker.removeEventListener("messageerror",onWorkerError);worker.terminate()}
  }
}
// Dart interop uses only bounded JSON DTO; no exception stack/raw parser output.
globalThis.studyDeckParsePrivatePdf=async bytes=>JSON.stringify(await extractPrivatePdf(bytes));
