import { createExactDeepSeekSelectionTransport, probeExactDeepSeekModel, DEEPSEEK_PREFLIGHT_MODEL } from "./shared_catalog_rag_deepseek.ts";
import { sha256Utf8 } from "./shared_catalog_rag.ts";
import { REQUESTED_SHARED_SYNTHESIS_MODEL as MODEL, type SharedSelectionRequest } from "./shared_catalog_rag_synthesis.ts";
function eq(a:unknown,b:unknown){if(JSON.stringify(a)!==JSON.stringify(b))throw Error("unexpected value "+JSON.stringify(a));}
async function request():Promise<SharedSelectionRequest>{
 const excerpts=await Promise.all(["Synthetic meaning","Synthetic example."].map(async(excerpt,i)=>({
  locator:(i===0?"meaning":"example") as "meaning"|"example",
  reference:{chunkId:"a5000000-0000-4000-8000-00000000000"+(i+1),sourceId:"private_ref",sourceRevision:"r1",payloadSha256:"a".repeat(64),excerptSha256:await sha256Utf8(excerpt)},excerpt,
 })));
 return {protocol:"shared_catalog_extract_selection_v1",model:MODEL,instruction:"PRIVATE_MARKER",wantedLocators:["meaning","example"],excerpts};
}
const metadata={object:"list",data:[{id:MODEL,object:"model"}]};
const selection=(content='{"selected":[2,1]}',model:unknown=MODEL)=>({model,choices:[{finish_reason:"stop",message:{role:"assistant",content}}]});
function harness(meta:unknown=metadata,result:unknown=selection()){
 const calls:{url:string;init:RequestInit|undefined}[]=[];
 let admissions=0;
 const fetcher:typeof fetch=async(input,init)=>{calls.push({url:String(input),init});return new Response(JSON.stringify(calls.length===1?meta:result));};
 const options={enabled:true,configuredModel:MODEL,key:"synthetic-key",fetcher};
 const admit=async()=>{admissions++;return true;};
 return {calls,options,admit,get admissions(){return admissions;}};
}
Deno.test("exact provider metadata before one admitted bounded request; no caller metadata on wire",async()=>{
 const h=harness();const r=await request();
 const got=await createExactDeepSeekSelectionTransport(h.options).selectExtracts(r,new AbortController().signal,h.admit);
 eq(got,{reportedModel:MODEL,selection:{selected:[r.excerpts[1].reference,r.excerpts[0].reference]}});
 eq(h.calls.map(c=>[c.url,c.init?.method,c.init?.redirect]),[["https://api.deepseek.com/models","GET","error"],["https://api.deepseek.com/chat/completions","POST","error"]]);
 eq(h.calls[0].init?.body,undefined);eq(h.admissions,1);
 const body=JSON.parse(String(h.calls[1].init?.body));
 eq(body.model,MODEL);eq(body.thinking,{type:"disabled"});eq(body.max_tokens,96);eq(Object.hasOwn(body,"tools"),false);eq(JSON.parse(body.messages[1].content),{wantedLocators:r.wantedLocators,excerpts:r.excerpts.map((e,i)=>({index:i+1,locator:e.locator,excerpt:e.excerpt}))});
 for(const forbidden of ["PRIVATE_MARKER","private_ref","a5000000",r.excerpts[0].reference.excerptSha256])if(JSON.stringify(body).includes(forbidden))throw Error("metadata leaked");
});
Deno.test("disabled, bad key, alias, digest mismatch, injected input fields deny even metadata",async()=>{
 const r=await request();
 for(const patch of [{enabled:false},{configuredModel:"DeepSeek-V4.1-Flash-1017"},{key:""},{key:"bad key"}]){
  const h=harness();eq(await createExactDeepSeekSelectionTransport({...h.options,...patch}).selectExtracts(r,new AbortController().signal,h.admit),undefined);eq(h.calls.length,0);
 }
 for(const bad of [{...r,query:"private"},{...r,excerpts:r.excerpts.map(e=>({...e,excerpt:"tampered"}))}]){
  const h=harness();eq(await createExactDeepSeekSelectionTransport(h.options).selectExtracts(bad,new AbortController().signal,h.admit),undefined);eq(h.calls.length,0);
 }
});
Deno.test("metadata alias absent duplicate or malformed prevents admission and excerpt request",async()=>{
 for(const meta of [{object:"list",data:[{id:"DeepSeek-V4.1-Flash-1017",object:"model"}]},{object:"list",data:[...metadata.data,...metadata.data]}, {object:"list",data:[{id:MODEL}]},{model:MODEL}]){
  const h=harness(meta);eq(await createExactDeepSeekSelectionTransport(h.options).selectExtracts(await request(),new AbortController().signal,h.admit),undefined);eq(h.calls.length,1);eq(h.admissions,0);
 }
});
Deno.test("admission false or cancellation prevents POST",async()=>{
 for(const abort of [false,true]){
  const h=harness();const controller=new AbortController();
  eq(await createExactDeepSeekSelectionTransport(h.options).selectExtracts(await request(),controller.signal,async()=>{if(abort)controller.abort();return abort;}),undefined);eq(h.calls.length,1);
 }
});
Deno.test("provider metadata mismatch, freeform, invalid indexes and extra prose fail closed",async()=>{
 for(const result of [selection('{"selected":[2,1]}',"DeepSeek-V4.1-Flash-1017"), selection('{"selected":[2,1],"model":"Claim"}'),selection('{"selected":[1,1]}'),selection('{"selected":[1,3]}'),selection('{"selected":[1,2.1]}'),selection('{"selected":[1]}'), selection("raw prose"),selection("X".repeat(20000)),{model:MODEL,choices:[{finish_reason:"length",message:{role:"assistant",content:'{"selected":[2,1]}'}}]}, {model:MODEL,choices:[{finish_reason:"stop",message:{role:"assistant",refusal:"no",content:'{"selected":[2,1]}'}}]}]){
  const h=harness(metadata,result);eq(await createExactDeepSeekSelectionTransport(h.options).selectExtracts(await request(),new AbortController().signal,h.admit),undefined);eq(h.calls.length,2);eq(h.admissions,1);
 }
});
Deno.test("stalled fake metadata is bounded by invocation cancellation",async()=>{
 const controller=new AbortController();
 const h=harness();
 const fetcher:typeof fetch=()=>{controller.abort();return new Promise(()=>{});};
 eq(await createExactDeepSeekSelectionTransport({...h.options,fetcher}).selectExtracts(await request(),controller.signal,h.admit),undefined);
 eq(h.admissions,0);
});

Deno.test("source-free model probe returns only exact listed vs not-listed status, fixed GET/no body",async()=>{
 for(const [meta,status] of [[{object:"list",data:[{id:DEEPSEEK_PREFLIGHT_MODEL,object:"model"}]},"listed"],[{object:"list",data:[{id:"DeepSeek-V4.1-Flash-1017",object:"model"}]},"not_listed"],[{object:"list",data:[{id:"DeepSeek-V4.1-Flash-1214",object:"model"},{id:"deepseek-v4-pro",object:"model"}]},"not_listed"],[{object:"list",data:[]},"not_listed"]] as const){
  const h=harness(meta);
  eq(await probeExactDeepSeekModel({...h.options,configuredModel:DEEPSEEK_PREFLIGHT_MODEL},new AbortController().signal),status);
  eq(h.calls.length,1);eq(h.calls[0].url,"https://api.deepseek.com/models");
  eq(h.calls[0].init?.method,"GET");eq(h.calls[0].init?.body,undefined);eq(h.calls[0].init?.redirect,"error");
  eq([...new Headers(h.calls[0].init?.headers).entries()],[["authorization","Bearer synthetic-key"]]);
 }
});
Deno.test("source-free model probe rejects disabled/malformed/duplicate/oversized/redirected/unavailable metadata",async()=>{
 for(const patch of [{enabled:false},{configuredModel:"DeepSeek-V4.1-Flash-1017"},{configuredModel:"DeepSeek-V4.1-Flash-1214"},{configuredModel:"deepseek-v4-pro"},{configuredModel:undefined},{key:""}]){
  const h=harness();eq(await probeExactDeepSeekModel({...h.options,configuredModel:DEEPSEEK_PREFLIGHT_MODEL,...patch},new AbortController().signal),"unavailable");eq(h.calls.length,0);
 }
 for(const meta of [{model:MODEL},{object:"list",data:[{id:MODEL,object:"alias"}]},{object:"list",data:[{id:DEEPSEEK_PREFLIGHT_MODEL,object:"model"},{id:DEEPSEEK_PREFLIGHT_MODEL,object:"model"}]},
  {object:"list",data:[{id:"a",object:"model",description:"x".repeat(33000)}]}]){
  const h=harness(meta);eq(await probeExactDeepSeekModel({...h.options,configuredModel:DEEPSEEK_PREFLIGHT_MODEL},new AbortController().signal),"unavailable");eq(h.calls.length,1);
 }
 for(const fetcher of [async()=>new Response("error",{status:401}),async()=>Response.redirect("https://example.test/redirect"),async()=>{throw Error("failure");}]){
  const h=harness();eq(await probeExactDeepSeekModel({...h.options,configuredModel:DEEPSEEK_PREFLIGHT_MODEL,fetcher},new AbortController().signal),"unavailable");
 }
});
Deno.test("aborted source-free metadata probe gives unavailable and never retries",async()=>{
 const h=harness();const c=new AbortController();let calls=0;
 const fetcher:typeof fetch=()=>{calls++;c.abort();return new Promise(()=>{});};
 eq(await probeExactDeepSeekModel({...h.options,configuredModel:DEEPSEEK_PREFLIGHT_MODEL,fetcher},c.signal),"unavailable");eq(calls,1);
});

Deno.test("optional diagnostics emit exactly one finite terminal category and preserve fail-closed behavior",async()=>{
 const r=await request();
 const cases=[
  {cat:"metadata_invalid",meta:{object:"list",data:[]}},
  {cat:"envelope_invalid",result:"INVALID_SECRET_SENTINEL"},
  {cat:"model_mismatch",result:selection('{"selected":[2,1]}',"PRIVATE_MODEL_SENTINEL")},
  {cat:"finish_invalid",result:{model:MODEL,choices:[{finish_reason:"PRIVATE_FINISH_SENTINEL"}]}},
  {cat:"selector_blank",result:selection("   ")},
  {cat:"selector_invalid",result:selection("PRIVATE_BODY_SENTINEL")},
  {cat:"selector_invalid",result:selection('{"selected":[1]}')},
  {cat:"explicit_abstain",result:selection('{"selected":[]}')},
  {cat:"selected",result:selection()},
 ] as const;
 for(const item of cases){
  const h=harness("meta" in item?item.meta:metadata,"result" in item?item.result:selection());
  const seen:string[]=[];
  const got=await createExactDeepSeekSelectionTransport({...h.options,diagnostic:c=>seen.push(c)}).selectExtracts(r,new AbortController().signal,h.admit);
  eq(seen,[item.cat]);eq(!!got,item.cat==="selected");eq(h.admissions,item.cat==="metadata_invalid"?0:1);
 }
 for(const phase of ["metadata","chat"] as const){
  for(const [status,family] of [[302,"3xx"],[401,"4xx"],[503,"5xx"],[200,"other"]] as const){
   const h=harness();const seen:string[]=[];let attempts=0;
   const fetcher:typeof fetch=async()=>{attempts++;if(phase==="metadata"||attempts===2){const response=new Response("PRIVATE_SENTINEL",{status}); if(status===200)Object.defineProperty(response,"url",{value:"https://untrusted.test/"}); return response;}return new Response(JSON.stringify(metadata));};
   eq(await createExactDeepSeekSelectionTransport({...h.options,fetcher,diagnostic:c=>seen.push(c)}).selectExtracts(r,new AbortController().signal,h.admit),undefined);
   eq(seen,[phase+"_http_"+family]);eq(attempts,phase==="metadata"?1:2);eq(h.admissions,phase==="metadata"?0:1);
  }
 }
 const h=harness();const seen:string[]=[];
 eq(await createExactDeepSeekSelectionTransport({...h.options,diagnostic:c=>seen.push(c)}).selectExtracts(r,new AbortController().signal,async()=>false),undefined);
 eq(seen,["admission_denied"]);eq(h.calls.length,1);
 for(const mode of ["abort","exception","malformedInput","badDigest","disabled"] as const){
  const h=harness();const c=new AbortController();const seen:string[]=[];
  const fetcher:typeof fetch=async(input,init)=>{if(mode==="abort")c.abort();if(mode==="exception")throw Error("PRIVATE_EXCEPTION_SENTINEL");return h.options.fetcher(input,init);};
  const raw=mode==="malformedInput"?{...r,query:"PRIVATE_QUERY_SENTINEL"}:mode==="badDigest"?{...r,excerpts:r.excerpts.map(e=>({...e,excerpt:"PRIVATE_TAMPER_SENTINEL"}))}:r;
  eq(await createExactDeepSeekSelectionTransport({...h.options,enabled:mode!=="disabled",fetcher,diagnostic:k=>seen.push(k)}).selectExtracts(raw,c.signal,h.admit),undefined);
  eq(seen,[{abort:"aborted",exception:"transport_failed",malformedInput:"input_denied",badDigest:"digest_denied",disabled:"configuration_denied"}[mode]]);
  eq(h.admissions,0);
 }
 const safe=harness();const result=await createExactDeepSeekSelectionTransport({...safe.options,diagnostic:()=>{throw Error("PRIVATE_CALLBACK_SENTINEL");}}).selectExtracts(r,new AbortController().signal,safe.admit);
 eq(!!result,true);eq(safe.admissions,1);
});
