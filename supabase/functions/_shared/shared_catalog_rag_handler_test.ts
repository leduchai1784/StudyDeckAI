import {createSharedCatalogLookupHandler} from "./shared_catalog_rag_handler.ts";
import {type ApprovedSharedChunk,type CurrentSharedChunk,sha256Utf8,vocabularyPayloadSha256} from "./shared_catalog_rag.ts";
const PROJECT="https://sxrbxlsuuqidjrpgzxwb.supabase.co";
const WEB="https://studydeck-ai-omega.vercel.app";
const uid="a1000000-0000-4000-8000-000000000001";
// Synthetic token, same short noncredential fixture used by existing gateway tests.
const auth="Bearer test-session";
const anon="fixture-public-anon-key";
const env=(name:string)=>({ENABLE_SHARED_RAG_RETRIEVAL:"true",SUPABASE_URL:PROJECT,SUPABASE_ANON_KEY:anon,SHARED_RAG_QA_USER_ID:uid,SHARED_RAG_QA_ISSUED_AT:"2026-12-29T00:00:00Z",SHARED_RAG_QA_EXPIRES_AT:"2026-12-30T00:00:00Z"} as Record<string,string>)[name];
function eq(a:unknown,b:unknown){if(JSON.stringify(a)!==JSON.stringify(b))throw Error("Expected "+JSON.stringify(b)+" got "+JSON.stringify(a));}
const json=(x:unknown,status=200)=>new Response(JSON.stringify(x),{status,headers:{"Content-Type":"application/json"}});
function request(body:unknown,{origin=WEB,authorization=auth,method="POST"}:{origin?:string|null;authorization?:string|null;method?:string}={}){
 const headers=new Headers({"Content-Type":"application/json"});
 if(origin!==null)headers.set("Origin",origin);
 if(authorization!==null)headers.set("Authorization",authorization);
 return new Request(PROJECT+"/functions/v1/shared-rag-lookup",{method,headers,body:method==="POST"?JSON.stringify(body):undefined});
}
async function fixture(){
 const row:CurrentSharedChunk={
 namespace:"studydeck.catalog.v1.cefr",courseId:"a2000000-0000-4000-8000-000000000001",
 lessonId:"a3000000-0000-4000-8000-000000000001",vocabularyId:"a4000000-0000-4000-8000-000000000001",
 sourceId:"test-only",sourceRevision:"rev1",releaseSha256:"a".repeat(64),
 chunkId:"a5000000-0000-4000-8000-000000000001",term:"fixture",meaning:"Synthetic meaning",
 example:null,pronunciation:null,partOfSpeech:"noun",courseReviewStatus:"approved",
 lessonReviewStatus:"approved",vocabularyReviewStatus:"approved",releaseState:"ready",active:true,
 withdrawn:false,checkedForRequest:true,accessAllowed:true};
 const manifest:ApprovedSharedChunk={
 namespace:row.namespace,courseId:row.courseId,lessonId:row.lessonId,vocabularyId:row.vocabularyId,
 sourceId:row.sourceId,sourceRevision:row.sourceRevision,releaseSha256:row.releaseSha256,chunkId:row.chunkId,
 locator:"meaning",payloadSha256:await vocabularyPayloadSha256(row),excerptSha256:await sha256Utf8(row.meaning),
 reviewStatus:"approved",rightsStatus:"allowed",rightsScope:"shared_learning_extract_v1",active:true,withdrawn:false,
 sourceUrl:"https://example.test/source",licenseUrl:"https://example.test/license",licenseId:"FAKE_TEST_ONLY",
 attribution:"Fixture author",rightsReference:"fixture-right",reviewReference:"fixture-review"};
 const reference={chunkId:manifest.chunkId,sourceId:manifest.sourceId,sourceRevision:manifest.sourceRevision,
 payloadSha256:manifest.payloadSha256,excerptSha256:manifest.excerptSha256};
 return {row,manifest,reference};
}
const now=()=>Date.parse("2026-12-29T12:00:00Z");
type Stage="wrongCaller"|"normal"|"empty"|"partial"|"drift"|"revoked"|"rpcError"|"anonymous"|"unauthorized"|"badRole"|"tooLarge";
async function harness(stage:Stage="normal"){
 const {row,manifest,reference}=await fixture();let loads=0;const calls:{path:string;body?:unknown}[]=[];
 const fetcher:typeof fetch=async(input,init)=>{
  const url=new URL(String(input));eq(url.origin,PROJECT);eq(init?.redirect,"error");
  const headers=new Headers(init?.headers);eq(headers.get("Authorization"),auth);eq(headers.get("apikey"),anon);
  const body=init?.body?JSON.parse(String(init.body)):undefined;calls.push({path:url.pathname,body});
  if(url.pathname==="/auth/v1/user"){
    if(stage==="unauthorized")return json({private:"DO_NOT_LEAK"},401);
    return json({id:stage==="wrongCaller"?"a1000000-0000-4000-8000-000000000002":uid,role:stage==="badRole"?"anon":"authenticated",is_anonymous:stage==="anonymous"});
  }
  if(!["/rest/v1/rpc/shared_rag_manifest_v1","/rest/v1/rpc/shared_rag_read_exact_v1"].includes(url.pathname))throw Error("Unauthorized transport");
  eq(init?.method,"POST");
  if(url.pathname.endsWith("manifest_v1")){
    eq(body,{});loads++;
    if(stage==="tooLarge")return new Response("x".repeat(524289));
    if(stage==="rpcError")return json({private:"DO_NOT_LEAK"},403);
    return json(stage==="empty"||stage==="revoked"&&loads>1?[]:[manifest]);
  }
  const expected={namespace:manifest.namespace,courseId:manifest.courseId,lessonId:manifest.lessonId,vocabularyId:manifest.vocabularyId,
   sourceId:manifest.sourceId,sourceRevision:manifest.sourceRevision,releaseSha256:manifest.releaseSha256,chunkId:manifest.chunkId,
   locator:manifest.locator,payloadSha256:manifest.payloadSha256,excerptSha256:manifest.excerptSha256};
  eq(body,{p_bindings:[expected]});
  return json(stage==="partial"?[]:[stage==="drift"?{...row,meaning:"changed"}:row]);
 };
 return {handler:createSharedCatalogLookupHandler({env,fetcher,now}),calls,reference,row};
}
Deno.test("default-off and wrong project never call auth or any network",async()=>{
 let calls=0;const fetcher:typeof fetch=async()=>{calls++;throw Error("network forbidden")};
 const disabled=createSharedCatalogLookupHandler({fetcher,env:()=>undefined});
 eq((await disabled(request({operation:"availability"}))).status,503);
 const wrong=createSharedCatalogLookupHandler({fetcher,now,env:n=>n==="SUPABASE_URL"?"https://other.supabase.co":env(n)});
 eq((await wrong(request({operation:"availability"}))).status,503);eq(calls,0);
});
Deno.test("canonical preflight, forbidden preview, unsupported method, no wildcard",async()=>{
 const {handler,calls}=await harness();
 const pre=await handler(request(null,{method:"OPTIONS"}));eq(pre.status,204);eq(pre.headers.get("Access-Control-Allow-Origin"),WEB);
 eq((await handler(request(null,{method:"GET"}))).status,405);
 const reject=await handler(request({operation:"availability"},{origin:"https://preview.example.test"}));
 eq(reject.status,403);eq(reject.headers.get("Access-Control-Allow-Origin"),null);eq(calls,[]);
});
Deno.test("strict operation/body: no history, user ID, service URL, arbitrary RPC or extra reference field",async()=>{
 const {handler,calls,reference}=await harness();
 for(const input of [{operation:"chat"},{operation:"availability",owner:uid},{operation:"lookup",query:"fixture",history:[]},
   {operation:"lookup",query:""},{operation:"open_citation",reference:{...reference,sourceUrl:"https://bad.test"}},
   {operation:"lookup",query:"x".repeat(301)},{operation:"rpc",name:"documents"}])
   eq((await handler(request(input))).status,422);
 eq((await handler(request({operation:"lookup",query:"x".repeat(10000)}))).status,413);eq(calls,[]);
});
Deno.test("missing bearer and invalid authenticated accounts fail without RPC",async()=>{
 const {handler,calls}=await harness();eq((await handler(request({operation:"availability"},{authorization:null}))).status,401);eq(calls,[]);
 for(const [stage,status] of [["wrongCaller",403],["anonymous",403],["badRole",403],["unauthorized",401]] as const){
   const h=await harness(stage);const response=await h.handler(request({operation:"availability"}));
   eq(response.status,status);eq(h.calls.length,1);
   if((await response.text()).includes("DO_NOT_LEAK"))throw Error("Upstream detail leaked");
 }
});
Deno.test("availability proves exact current grant and reader, native bearer route same",async()=>{
 const {handler,calls}=await harness();
 const response=await handler(request({operation:"availability"},{origin:null}));
 eq(response.status,200);eq(await response.json(),{output:{available:true}});
 eq(response.headers.get("Cache-Control"),"no-store");eq(response.headers.get("Access-Control-Allow-Origin"),null);
 eq(calls.map(c=>c.path),["/auth/v1/user","/rest/v1/rpc/shared_rag_manifest_v1","/rest/v1/rpc/shared_rag_read_exact_v1","/rest/v1/rpc/shared_rag_manifest_v1"]);
});
for(const stage of ["empty","partial","drift","revoked","rpcError","tooLarge"] as const)Deno.test("availability fails closed: "+stage,async()=>{
 const h=await harness(stage);const rsp=await h.handler(request({operation:"availability"}));
 eq(rsp.status,200);eq(await rsp.json(),{output:{available:false}});
});
Deno.test("lookup only exact quote, no provider/history/user question in RPC, fresh source recheck",async()=>{
 const {handler,calls,row}=await harness();
 const rsp=await handler(request({operation:"lookup",query:"meaning of fixture"}));eq(rsp.status,200);
 const result=await rsp.json();eq(result.output.grounding,"reference_used");eq(result.output.citations[0].excerpt,row.meaning);
 if(JSON.stringify(calls).includes("meaning of fixture")||JSON.stringify(result).includes(auth)||JSON.stringify(result).includes(uid))throw Error("Leaked caller input/identity");
 eq(calls.length,6);
});
Deno.test("missing consent/grant and revoked source abstain; opening revoked citation returns null",async()=>{
 const no=await harness("empty");const reply=await no.handler(request({operation:"lookup",query:"fixture"}));
 const out=await reply.json();eq(out.output.grounding,"insufficient_evidence");eq(out.output.citations,[]);
 const revoked=await harness("revoked");
 const opened=await revoked.handler(request({operation:"open_citation",reference:revoked.reference}));
 eq(await opened.json(),{output:{citation:null}});
});
Deno.test("citation exact UUID/hash opened, forged revision denied without reader",async()=>{
 const h=await harness();
 const rsp=await h.handler(request({operation:"open_citation",reference:h.reference}));
 const value=await rsp.json();eq(value.output.citation.excerpt,h.row.meaning);eq(h.calls.length,4);
 const bad=await harness();const denied=await bad.handler(request({operation:"open_citation",reference:{...bad.reference,sourceRevision:"wrong"}}));
 eq(await denied.json(),{output:{citation:null}});eq(bad.calls.length,2);
});

Deno.test("bounded QA config mandatory and fails before network",async()=>{
 const failCases:Record<string,string|undefined>[]=[
  {SHARED_RAG_QA_USER_ID:undefined},{SHARED_RAG_QA_USER_ID:"*"},
  {SHARED_RAG_QA_ISSUED_AT:undefined},{SHARED_RAG_QA_EXPIRES_AT:undefined},
  {SHARED_RAG_QA_EXPIRES_AT:"2026-12-29T00:00:00Z"},
  {SHARED_RAG_QA_EXPIRES_AT:"2026-12-31T00:00:00Z"},
  {SHARED_RAG_QA_ISSUED_AT:"2026-12-32T00:00:00Z"},
 ];
 for(const overrides of failCases){
  let calls=0;
  const handler=createSharedCatalogLookupHandler({now,env:n=>Object.hasOwn(overrides,n)?overrides[n]:env(n),fetcher:async()=>{calls++;throw Error("network forbidden")}});
  eq((await handler(request({operation:"availability"}))).status,503);eq(calls,0);
 }
});

Deno.test("audience expires during auth before any source RPC",async()=>{
 let ms=now();let calls=0;
 const handler=createSharedCatalogLookupHandler({env,now:()=>ms,fetcher:async()=>{calls++;ms=Date.parse("2026-12-30T00:00:00Z");return json({id:uid,role:"authenticated",is_anonymous:false});}});
 eq((await handler(request({operation:"availability"}))).status,503);eq(calls,1);
});
