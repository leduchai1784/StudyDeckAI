import { createSharedCatalogRetriever, sha256Utf8, vocabularyPayloadSha256, type CurrentSharedChunk, type ApprovedSharedChunk } from "./shared_catalog_rag.ts";
import { createSharedProviderRuntime, type SharedProviderReservationBinding, type SharedProviderPermit } from "./shared_catalog_rag_provider_runtime.ts";
import { REQUESTED_SHARED_SYNTHESIS_MODEL as MODEL, type SharedProviderAuthorizationRequest } from "./shared_catalog_rag_synthesis.ts";
function eq(a:unknown,b:unknown){if(JSON.stringify(a)!==JSON.stringify(b))throw Error("unexpected value "+JSON.stringify(a));}
const row0:CurrentSharedChunk={
 namespace:"studydeck.catalog.v1.cefr",courseId:"a2000000-0000-4000-8000-000000000001",
 lessonId:"a3000000-0000-4000-8000-000000000001",vocabularyId:"a4000000-0000-4000-8000-000000000001",
 sourceId:"test-only",sourceRevision:"rev1",releaseSha256:"a".repeat(64),
 chunkId:"a5000000-0000-4000-8000-000000000001",term:"fixture",meaning:"Synthetic meaning",
 example:"Synthetic example.",pronunciation:"/fixture/",partOfSpeech:"noun",
 courseReviewStatus:"approved",lessonReviewStatus:"approved",vocabularyReviewStatus:"approved",
 releaseState:"ready",active:true,withdrawn:false,checkedForRequest:true,accessAllowed:true
};

const invocation={invocationId:"a7000000-0000-4000-8000-000000000001",expiresAtMs:1010000};
async function harness({deny="",alias=false,revokeAt=0,drift=false}:{deny?:string;alias?:boolean;revokeAt?:number;drift?:boolean}={}){
 let row={...row0};
 const manifest:ApprovedSharedChunk[]=[{
  namespace:row.namespace,courseId:row.courseId,lessonId:row.lessonId,vocabularyId:row.vocabularyId,
  sourceId:row.sourceId,sourceRevision:row.sourceRevision,releaseSha256:row.releaseSha256,chunkId:row.chunkId,
  locator:"meaning",payloadSha256:await vocabularyPayloadSha256(row),excerptSha256:await sha256Utf8(row.meaning!),
  reviewStatus:"approved",rightsStatus:"allowed",rightsScope:"shared_learning_extract_v1",active:true,withdrawn:false,
  sourceUrl:"https://example.test/source",licenseUrl:"https://example.test/license",licenseId:"TEST_ONLY",
  attribution:"Fixture author",rightsReference:"fixture-right",reviewReference:"fixture-review",
 }];
 const events:string[]=[];let authCount=0;let loads=0;let charges=0;
 const used=new Set<string>();
 const retriever=createSharedCatalogRetriever({loadApproved:async()=>{loads++;return manifest.map(c=>({...c}));},
 readExact:async bindings=>bindings.map(b=>({...row,chunkId:b.chunkId}))});
 const authorizeProvider=async(request:SharedProviderAuthorizationRequest)=>{
  events.push("auth");authCount++;
  return {model:MODEL,rightsScope:"shared_catalog_deepseek_extract_v2",accountEpoch:"epoch-A",consentVersion:"v1",consentCurrent:!revokeAt||authCount<revokeAt,
  grants:request.references.map(reference=>({reference:{...reference},rightsReference:"test-provider-right",rightsRevision:"g1",allowed:true}))};
 };
 const permit=(b:SharedProviderReservationBinding,state:SharedProviderPermit["state"])=>({reservationId:"a8000000-0000-4000-8000-000000000001",invocationId:b.invocationId,expiresAtMs:b.expiresAtMs,bindingSha256:b.bindingSha256,state});
 const reservations={
  reserve:async(b:SharedProviderReservationBinding)=>{events.push("reserve");if(deny==="reserve"||used.has(b.invocationId))return undefined;used.add(b.invocationId);eq(b.bindingSha256.length,64);return permit(b,"reserved");},
  consume:async(b:SharedProviderReservationBinding,id:string)=>{events.push("consume");eq(id,permit(b,"consumed").reservationId);if(deny==="consume")return undefined;charges++;return permit(b,"consumed");},
  settle:async(b:SharedProviderReservationBinding,id:string,observed:boolean)=>{events.push("settle:"+observed);eq(id,permit(b,"settled").reservationId);return deny==="settle"?undefined:permit(b,"settled");}
 };
 const fetcher:typeof fetch=async(input,init)=>{
  events.push(init?.method??"");
  if(String(input).endsWith("/models"))return new Response(JSON.stringify({object:"list",data:[{id:alias?"DeepSeek-V4.1-Flash-1017":MODEL,object:"model"}]}));
  if(drift)row={...row,meaning:"changed"};
  return new Response(JSON.stringify({model:MODEL,choices:[{finish_reason:"stop",message:{role:"assistant",content:'{"selected":[1]}'}}]}));
 };
 return {events,options:{enabled:true,configuredModel:MODEL,providerKey:"fixture-key",retriever,authorizeProvider,reservations,fetcher,now:()=>1000000},get loads(){return loads;},get charges(){return charges;}};
}
Deno.test("runtime exact source-free metadata, renewed provider proof, durable admission, consume, settle, final proof",async()=>{
 const h=await harness();
 const runtime=createSharedProviderRuntime(h.options);
 const result=await runtime.synthesize("fixture",invocation);
 eq(result.grounding,"reference_used");eq(h.events,["auth","GET","auth","reserve","consume","POST","settle:true","auth"]);eq(h.charges,1);
 eq((await runtime.synthesize("fixture",invocation)).grounding,"insufficient_evidence");eq(h.events.filter(x=>x==="POST").length,1);eq(h.charges,1);
});
Deno.test("runtime defaults off, wrong alias, missing ports and expiry never read source",async()=>{
 for(const patch of [{enabled:false},{configuredModel:"DeepSeek-V4.1-Flash-1017"},{reservations:undefined},{authorizeProvider:undefined}]){
  const h=await harness();eq((await createSharedProviderRuntime({...h.options,...patch}).synthesize("fixture",invocation)).grounding,"insufficient_evidence");eq(h.loads,0);eq(h.events,[]);
 }
 const h=await harness();eq((await createSharedProviderRuntime(h.options).synthesize("fixture",{...invocation,expiresAtMs:999999})).grounding,"insufficient_evidence");eq(h.loads,0);
});
Deno.test("runtime denies before POST on metadata mismatch, fresh consent revoked, quota or consume failure",async()=>{
 for(const config of [{alias:true},{revokeAt:2},{deny:"reserve"},{deny:"consume"}]){
  const h=await harness(config);
  const result=await createSharedProviderRuntime(h.options).synthesize("fixture",invocation);
  eq(result.grounding,"insufficient_evidence");eq(h.events.includes("POST"),false);eq(h.charges,0);
 }
});
Deno.test("revoked final consent, drift or invalid settlement abstains without refund",async()=>{
 for(const config of [{revokeAt:3},{drift:true},{deny:"settle"}]){
  const h=await harness(config);const result=await createSharedProviderRuntime(h.options).synthesize("fixture",invocation);
  eq(result.grounding,"insufficient_evidence");eq(h.charges,1);eq(h.events.filter(x=>x==="POST").length,1);
 }
});
Deno.test("concurrent same invocation has only one dispatch",async()=>{
 const h=await harness();const runtime=createSharedProviderRuntime(h.options);
 const results=await Promise.all([runtime.synthesize("fixture",invocation),runtime.synthesize("fixture",invocation)]);
 eq(results.map(r=>r.grounding).sort(),["insufficient_evidence","reference_used"]);eq(h.charges,1);eq(h.events.filter(x=>x==="POST").length,1);
});
