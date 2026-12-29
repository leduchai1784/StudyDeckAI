import {createSharedCatalogLookupHandler} from "./shared_catalog_rag_handler.ts";
import {type ApprovedSharedChunk,type CurrentSingleField,sha256Utf8,singleFieldSha256,createSharedCatalogRetriever} from "./shared_catalog_rag.ts";
function eq(a:unknown,b:unknown){if(JSON.stringify(a)!==JSON.stringify(b))throw Error("unexpected fixture result");}
const PROJECT="https://sxrbxlsuuqidjrpgzxwb.supabase.co",WEB="https://studydeck-ai-omega.vercel.app";
const OWNER="a1000000-0000-4000-8000-000000000002";
const env=(name:string)=>({ENABLE_SHARED_RAG_PUBLIC_EXAMPLES:"true",SUPABASE_URL:PROJECT,SUPABASE_ANON_KEY:"fixture-anon"} as Record<string,string>)[name];
const json=(x:unknown,status=200)=>new Response(JSON.stringify(x),{status});
const request=(body:unknown)=>new Request(WEB,{method:"POST",headers:{Origin:WEB,Authorization:"Bearer "+"test-session"},body:JSON.stringify(body)});
async function fixture(){
 const row:CurrentSingleField={namespace:"studydeck.catalog.v1.ielts_open",courseId:"a2000000-0000-4000-8000-000000000002",
 lessonId:"a3000000-0000-4000-8000-000000000002",vocabularyId:"a4000000-0000-4000-8000-000000000002",
 sourceId:"word_atlas_cc_by_4",sourceRevision:"c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5",
 releaseSha256:"4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb",chunkId:"a5000000-0000-4000-8000-000000000003",
 term:"fixture",locator:"example",excerpt:"Synthetic fixed example.",fieldReviewStatus:"approved",releaseState:"ready",active:true,withdrawn:false,checkedForRequest:true,accessAllowed:true};
 const binding={namespace:row.namespace,courseId:row.courseId,lessonId:row.lessonId,vocabularyId:row.vocabularyId,sourceId:row.sourceId,sourceRevision:row.sourceRevision,
 releaseSha256:row.releaseSha256,chunkId:row.chunkId,locator:row.locator,payloadSha256:await singleFieldSha256(row),excerptSha256:await sha256Utf8(row.excerpt)};
 const manifest:ApprovedSharedChunk={...binding,reviewStatus:"approved",rightsStatus:"allowed",rightsScope:"shared_learning_public_examples_v2",active:true,
 withdrawn:false,sourceUrl:"https://github.com/designfuchen/word-atlas",licenseId:"CC-BY-4.0",licenseUrl:"https://creativecommons.org/licenses/by/4.0/",
 attribution:"Word Atlas contributors — CC BY 4.0; English example unchanged.",rightsReference:"synthetic-public-right",reviewReference:"synthetic-public-review"};
 const ref={chunkId:binding.chunkId,sourceId:binding.sourceId,sourceRevision:binding.sourceRevision,payloadSha256:binding.payloadSha256,excerptSha256:binding.excerptSha256};
 return {row,binding,manifest,ref};
}
async function harness(mode="normal"){
 const f=await fixture();const calls:string[]=[];let authCalls=0;let manifestCalls=0;
 const fetcher:typeof fetch=async(input,init)=>{
  const u=new URL(String(input));eq(u.origin,PROJECT);if(init?.body&&String(init.body).includes("PRIVATE_QUERY"))throw Error("query leaked");
  calls.push(u.pathname);
  if(u.pathname==="/auth/v1/user"){
   authCalls++;return json({id:mode==="changedOwner"&&authCalls>1?"a1000000-0000-4000-8000-000000000001":OWNER,
   role:"authenticated",is_anonymous:mode==="anonymous"});
  }
  if(u.pathname.endsWith("/shared_rag_public_examples_manifest_v2")){
   eq(JSON.parse(String(init?.body)),{});manifestCalls++;
   if(mode==="rateLimited"||mode==="lateRateLimited"&&manifestCalls>3)return json({secret:"DO_NOT_LEAK"},429);
   return json(mode==="noConsent"||mode==="revoked"&&manifestCalls>3?[]:[mode==="pilotScope"?{...f.manifest,rightsScope:"shared_learning_single_field_v1"}:f.manifest]);
  }
  if(u.pathname.endsWith("/shared_rag_public_examples_read_v2")){
   eq(JSON.parse(String(init?.body)),{p_bindings:[f.binding]});
   return json([mode==="drift"?{...f.row,excerpt:"Changed"}:f.row]);
  }
  throw Error("unexpected provider/QA RPC path");
 };
 return {f,calls,handler:createSharedCatalogLookupHandler({publicExamples:true,env:n=>mode==="off"&&n==="ENABLE_SHARED_RAG_PUBLIC_EXAMPLES"?undefined:env(n),fetcher})};
}
Deno.test("public source-only default off; anonymous and QA routes isolated",async()=>{
 for(const mode of ["off","anonymous"]){
  const h=await harness(mode);eq((await h.handler(request({operation:"availability"}))).status,mode==="off"?503:403);
  eq(h.calls,mode==="off"?[]:["/auth/v1/user"]);
 }
 const f=await fixture();
 const qa=createSharedCatalogRetriever({loadApproved:async()=>[f.manifest],readExact:async()=>[f.row]});
 eq(await qa.isAvailable(),false);
});
Deno.test("public normal account no QA ID; exact approved example quote, citation reopen and no provider/raw query forwarding",async()=>{
 const h=await harness();eq(await (await h.handler(request({operation:"availability"}))).json(),{output:{available:true}});
 const answer=await (await h.handler(request({operation:"lookup",query:"example of fixture PRIVATE_QUERY"}))).json();
 eq(answer.output.grounding,"reference_used");eq(answer.output.citations.length,1);eq(answer.output.citations[0].excerpt,h.f.row.excerpt);
 const opened=await (await h.handler(request({operation:"open_citation",reference:h.f.ref}))).json();
 eq(opened.output.citation,answer.output.citations[0]);
 for(const query of ["meaning of fixture","pronunciation of fixture","compare example of fixture","unrelated"]){
  const answer=await (await h.handler(request({operation:"lookup",query}))).json();
  eq(answer.output.grounding,"insufficient_evidence");eq(answer.output.citations,[]);
 }
});
Deno.test("public wrong scope, consent, stale source, late grant and account changes fail closed",async()=>{
 for(const mode of ["pilotScope","noConsent","drift","revoked","changedOwner"]){
  const h=await harness(mode);const response=await h.handler(request({operation:"lookup",query:"example of fixture"}));
  if(mode==="changedOwner"){eq(response.status,403);continue;}
  const result=await response.json();eq(result.output.grounding,"insufficient_evidence");eq(result.output.citations,[]);
 }
});

Deno.test("public registry is bounded and refuses duplicate or ambiguous vocabulary",async()=>{
 const f=await fixture();
 for(const manifest of [Array(33).fill(f.manifest),[f.manifest,f.manifest]]){
  const retriever=createSharedCatalogRetriever({publicExamples:true,loadApproved:async()=>manifest,readExact:async()=>{throw Error("invalid manifest read");}});
  eq(await retriever.isAvailable(),false);
 }
 const secondRow={...f.row,vocabularyId:"a4000000-0000-4000-8000-000000000003",chunkId:"a5000000-0000-4000-8000-000000000004"};
 const second={...f.manifest,vocabularyId:secondRow.vocabularyId,chunkId:secondRow.chunkId,payloadSha256:await singleFieldSha256(secondRow)};
 const retriever=createSharedCatalogRetriever({publicExamples:true,loadApproved:async()=>[f.manifest,second],readExact:async()=>[f.row,secondRow]});
 eq((await retriever.retrieve("example of fixture")).grounding,"insufficient_evidence");
});

Deno.test("public RPC rate exhaustion returns redacted 429 including late citation revalidation",async()=>{
 for(const mode of ["rateLimited","lateRateLimited"]){
  const h=await harness(mode);const response=await h.handler(request({operation:"lookup",query:"example of fixture"}));
  eq(response.status,429);eq(await response.json(),{error:"rate_limited"});
  eq(h.calls.filter(p=>p.endsWith("shared_rag_public_examples_manifest_v2")).length,mode==="rateLimited"?1:4);
 }
});
