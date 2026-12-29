import { createSharedCatalogSynthesisHandler } from "./shared_catalog_rag_synthesis_handler.ts";
import { DEEPSEEK_PREFLIGHT_MODEL, DEEPSEEK_PREFLIGHT_DOCUMENTED_VERSION } from "./shared_catalog_rag_deepseek.ts";
import { sha256Utf8 } from "./shared_catalog_rag.ts";
import { REQUESTED_SHARED_SYNTHESIS_MODEL as MODEL } from "./shared_catalog_rag_synthesis.ts";
function eq(a:unknown,b:unknown){if(JSON.stringify(a)!==JSON.stringify(b))throw Error("unexpected result "+JSON.stringify(a));}
const OWNER="a1000000-0000-4000-8000-000000000001", TICKET="a7000000-0000-4000-8000-000000000001";
const SITE="https://studydeck-ai-omega.vercel.app",PROJECT="https://sxrbxlsuuqidjrpgzxwb.supabase.co";
const epoch=Date.parse("2026-12-29T12:00:00Z");
// Pure synthetic credential used only by injected fetch; never a real key.
const fixtureProviderKey="fixture-provider-key";
const sourceId="word_atlas_cc_by_4",sourceRevision="c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5",releaseSha256="4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb";
const excerpt="Multiply the price by three to find the total.";
async function harness({badOwner=false,disabled=false,deny="",model,preflight=false,expired=false,missingKey=false,brokenMetadata=false,wrongConfig=false,preflightConfig=DEEPSEEK_PREFLIGHT_MODEL,diagnosticFlag=""}:{badOwner?:boolean;disabled?:boolean;deny?:string;model?:string;preflight?:boolean;expired?:boolean;missingKey?:boolean;brokenMetadata?:boolean;wrongConfig?:boolean;preflightConfig?:string;diagnosticFlag?:string}={}){
 const identity={namespace:"studydeck.catalog.v1.ielts_open",courseId:"a2000000-0000-4000-8000-000000000002",
 lessonId:"a3000000-0000-4000-8000-000000000002",vocabularyId:"a4000000-0000-4000-8000-000000000002",
 sourceId,sourceRevision,releaseSha256,chunkId:"a5000000-0000-4000-8000-000000000002"};
 const payloadSha256=await sha256Utf8(JSON.stringify(["studydeck.shared.vocabulary.extract.v1",identity.namespace,identity.courseId,identity.lessonId,identity.vocabularyId,sourceId,sourceRevision,releaseSha256,"multiply","example",excerpt]));
 const excerptSha256=await sha256Utf8(excerpt);
 const manifest={...identity,locator:"example",payloadSha256,excerptSha256,reviewStatus:"approved",rightsStatus:"allowed",
 rightsScope:"shared_learning_single_field_v1",active:true,withdrawn:false,sourceUrl:"https://github.com/designfuchen/word-atlas",licenseUrl:"https://creativecommons.org/licenses/by/4.0/",licenseId:"CC-BY-4.0",attribution:"Word Atlas contributors — CC BY 4.0; English example unchanged, selected ex[0].",rightsReference:"fixture-display",reviewReference:"fixture-review"};
 const row={...identity,term:"multiply",locator:"example",excerpt,fieldReviewStatus:"approved",releaseState:"ready",active:true,withdrawn:false,checkedForRequest:true,accessAllowed:true};
 const diagnostics:string[]=[];const events:string[]=[];let claimed=false;let consented=false;let count=0;let proofCount=0;let preflightCount=0;let providerBody:string|undefined;
 const env=(name:string)=>({
  SUPABASE_URL:PROJECT,SUPABASE_ANON_KEY:"fixture-anon",ENABLE_SHARED_RAG_RETRIEVAL:disabled?"false":"true",
  ENABLE_SHARED_RAG_MODEL_PREFLIGHT:preflight?"true":"false",
  SHARED_RAG_PREFLIGHT_MODEL:wrongConfig?"DeepSeek-V4.1-Flash-1017":preflightConfig,
  ENABLE_SHARED_RAG_SYNTHESIS_DIAGNOSTICS:diagnosticFlag,ENABLE_SHARED_RAG_SYNTHESIS:disabled?"false":"true",SHARED_RAG_SYNTHESIS_MODEL:disabled?"":wrongConfig?"DeepSeek-V4.1-Flash-1017":MODEL,
  SHARED_RAG_QA_USER_ID:OWNER,SHARED_RAG_QA_ISSUED_AT:"2026-12-29T00:00:00Z",SHARED_RAG_QA_EXPIRES_AT:expired?"2026-12-29T11:00:00Z":"2026-12-30T00:00:00Z",
  API_TUTOR:missingKey?"":fixtureProviderKey,
 } as Record<string,string>)[name];
 const json=(value:unknown)=>new Response(JSON.stringify(value));
 const fetcher:typeof fetch=async(request,init)=>{
  const url=String(request);
  if(url===PROJECT+"/auth/v1/user"){events.push("auth");return json({id:badOwner?"a1000000-0000-4000-8000-000000000002":OWNER,role:"authenticated"});}
  if(url==="https://api.deepseek.com/models"){
   events.push("GET");eq(init?.method,"GET");eq(init?.body,undefined);eq(init?.redirect,"error");
   eq([...new Headers(init?.headers).entries()],[["authorization","Bearer "+fixtureProviderKey]]);
   return brokenMetadata?new Response("secret-provider-error",{status:503}):json({object:"list",data:[{id:model??(preflight?DEEPSEEK_PREFLIGHT_MODEL:MODEL),object:"model"}]});
  }
  if(url==="https://api.deepseek.com/chat/completions"){events.push("POST");providerBody=String(init?.body);return json({model:MODEL,choices:[{finish_reason:"stop",message:{role:"assistant",content:'{"selected":[1]}'}}]});}
  if(url.endsWith("/shared_rag_manifest_v1")){events.push("manifest");return json([manifest]);}
  if(url.endsWith("/shared_rag_read_exact_v1")){events.push("read");return json([row]);}
  if(!url.endsWith("/shared_rag_provider_control_v1"))throw Error("unexpected URL");
  const data=JSON.parse(String(init?.body));const op=data.p_operation;const p=data.p_payload;events.push(op);
  if(JSON.stringify(p).includes("example of multiply"))throw Error("raw query leaked to RPC");
  if(op==="preflight_authorized"){preflightCount++;eq(p,{});return json(deny==="preflight_authorized"||deny==="preflight_revoked"&&preflightCount===2?null:{authorized:true});}
  if(op==="availability")return json({available:true});
  if(op==="consent_status")return json({consented,policyVersion:"shared-deepseek-v2"});
  if(op==="accept_consent"){consented=true;return json({consented,policyVersion:"shared-deepseek-v2"});}
  if(op==="revoke_consent"){consented=false;return json({consented,policyVersion:"shared-deepseek-v2"});}
  if(!consented)return json(null);
  if(op==="prepare")return json({invocationId:TICKET,expiresAtMs:epoch+12000});
  if(op==="claim"){if(claimed)return json(null);claimed=true;return json({invocationId:TICKET,expiresAtMs:epoch+12000});}
  if(op==="proof"){proofCount++;return json(deny==="proof"||deny==="last-proof"&&proofCount>=4?null:{model:MODEL,rightsScope:"shared_catalog_deepseek_extract_v2",accountEpoch:"session-1",
    consentVersion:"consent-1",consentCurrent:true,grants:[{reference:p.references[0],rightsReference:"provider-fixture",rightsRevision:"1",allowed:true}]});}
  if(deny===op)return json(null);
  if(op==="consume")count++;
  if(["reserve","consume","settle"].includes(op))return json({reservationId:TICKET,invocationId:TICKET,expiresAtMs:p.binding.expiresAtMs,
    bindingSha256:p.binding.bindingSha256,state:{reserve:"reserved",consume:"consumed",settle:"settled"}[op as "reserve"|"consume"|"settle"]});
  return json(null);
 };
 const handler=createSharedCatalogSynthesisHandler({env,fetcher,now:()=>epoch,diagnostic:c=>diagnostics.push(c)});
 async function invoke(body:unknown,origin=SITE){const result=await handler(new Request(SITE,{method:"POST",headers:{Origin:origin,Authorization:"Bearer test-session"},body:JSON.stringify(body)}));return {status:result.status,body:await result.json()};}
 return {invoke,events,diagnostics,disable:()=>{disabled=true;},get count(){return count;},get providerBody(){return providerBody;}};
}
const accept={operation:"accept_consent",policyVersion:"shared-deepseek-v2"},synth={operation:"synthesize",query:"example of multiply",invocationId:TICKET};
Deno.test("synthesis endpoint defaults off rejects wrong account and noncanonical origin",async()=>{
 for(const opts of [{disabled:true},{badOwner:true}]){
  const h=await harness(opts);const result=await h.invoke({operation:"availability"});eq(result.status,opts.disabled?503:403);eq(h.events.includes("GET"),false);
 }
 const h=await harness();eq((await h.invoke({operation:"availability"},"https://untrusted.test")).status,403);eq(h.events,[]);
 eq((await h.invoke({...synth,model:MODEL})).status,422);eq(h.events,[]);
});
Deno.test("synthesis endpoint separate consent and ticket, only exact source then one dispatch",async()=>{
 const h=await harness();
 eq((await h.invoke({operation:"availability"})).body,{output:{available:true}});
 eq((await h.invoke({operation:"prepare"})).status,403);
 eq((await h.invoke(accept)).body,{output:{consented:true,policyVersion:"shared-deepseek-v2"}});
 eq((await h.invoke({operation:"prepare"})).body,{output:{invocationId:TICKET,expiresAtMs:epoch+12000}});
 const result=await h.invoke(synth);
 eq(result.status,200);eq(result.body.output.grounding,"reference_used");
 eq(result.body.output.text,"Trích nguyên văn học liệu được chọn:\n\nVí dụ: "+excerpt);
 eq(result.body.output.requestedModel,MODEL);
 eq(h.count,1);
 if(!h.providerBody?.includes(excerpt)||h.providerBody.includes(OWNER)||h.providerBody.includes("example of multiply")||h.providerBody.includes(sourceRevision))throw Error("bad provider payload");
 eq((await h.invoke(synth)).status,403);eq(h.count,1);
});
Deno.test("synthesis endpoint alias, rights, reserve and consume deny before excerpt",async()=>{
 for(const options of [{model:"DeepSeek-V4.1-Flash-1017"},{deny:"proof"},{deny:"reserve"},{deny:"consume"}]){
  const h=await harness(options);await h.invoke(accept);await h.invoke({operation:"prepare"});
  const result=await h.invoke(synth);eq(result.body.output.grounding,"insufficient_evidence");eq(h.events.includes("POST"),false);eq(h.count,0);
 }
});
Deno.test("unsupported query burns ticket; revocation requires no provider call",async()=>{
 const h=await harness();await h.invoke(accept);await h.invoke({operation:"prepare"});
 eq((await h.invoke({...synth,query:"private personal question"})).body.output.grounding,"insufficient_evidence");
 eq((await h.invoke(synth)).status,403);eq(h.events.includes("GET"),false);
 eq((await h.invoke({operation:"revoke_consent",policyVersion:"shared-deepseek-v2"})).body,{output:{consented:false,policyVersion:"shared-deepseek-v2"}});
});

Deno.test("last response proof catches consent revocation after charged selection, no refund",async()=>{
 const h=await harness({deny:"last-proof"});await h.invoke(accept);await h.invoke({operation:"prepare"});
 const result=await h.invoke(synth);eq(result.body.output.grounding,"insufficient_evidence");eq(h.count,1);eq(h.events.filter(e=>e==="POST").length,1);
});
Deno.test("own consent status/revocation works after pilot off without provider access",async()=>{
 const h=await harness();await h.invoke(accept);h.disable();
 eq((await h.invoke({operation:"consent_status"})).body,{output:{consented:true,policyVersion:"shared-deepseek-v2"}});
 eq((await h.invoke({operation:"availability"})).status,503);
 eq((await h.invoke({operation:"revoke_consent",policyVersion:"shared-deepseek-v2"})).body,{output:{consented:false,policyVersion:"shared-deepseek-v2"}});
 eq(h.events.includes("GET"),false);
});

const preflightRequest={operation:"metadata_preflight"};
Deno.test("metadata preflight is independent of stopped synthesis/retrieval and consent, redacted, no source or charge",async()=>{
 const h=await harness({disabled:true,preflight:true});
 eq((await h.invoke(preflightRequest)).body,{output:{model:DEEPSEEK_PREFLIGHT_MODEL,documentedServedVersion:DEEPSEEK_PREFLIGHT_DOCUMENTED_VERSION,status:"listed"}});
 eq(h.events,["auth","preflight_authorized","GET","auth","preflight_authorized"]);
 eq(h.count,0);eq(h.providerBody,undefined);
 eq((await h.invoke({operation:"availability"})).status,503);
});
Deno.test("metadata preflight distinguishes exact absent vs provider unavailable and never exposes list/key",async()=>{
 for(const [options,status] of [[{model:"DeepSeek-V4.1-Flash-1017"},"not_listed"],[{model:DEEPSEEK_PREFLIGHT_DOCUMENTED_VERSION},"not_listed"],[{model:"deepseek-v4-pro"},"not_listed"],[{missingKey:true},"unavailable"],[{brokenMetadata:true},"unavailable"]] as const){
  const h=await harness({disabled:true,preflight:true,...options});const result=await h.invoke(preflightRequest);
  eq(result.status,200);eq(result.body,{output:{model:DEEPSEEK_PREFLIGHT_MODEL,documentedServedVersion:DEEPSEEK_PREFLIGHT_DOCUMENTED_VERSION,status}});
  eq(h.count,0);eq(h.providerBody,undefined);
  eq(h.events.includes("GET"),!("missingKey" in options));
 }
});
Deno.test("metadata preflight disabled, wrong model config, expired QA, nonpilot, denied DB session, malformed input prevent GET",async()=>{
 for(const opts of [{disabled:true},{preflight:true,expired:true},{preflight:true,badOwner:true},{preflight:true,wrongConfig:true},{preflight:true,preflightConfig:""},{preflight:true,preflightConfig:DEEPSEEK_PREFLIGHT_DOCUMENTED_VERSION},{preflight:true,preflightConfig:"deepseek-v4-pro"},{preflight:true,deny:"preflight_authorized"}]){
  const h=await harness(opts);const result=await h.invoke(preflightRequest);eq(result.status>=400,true);eq(h.events.includes("GET"),false);eq(h.count,0);
 }
 const h=await harness({preflight:true});eq((await h.invoke({...preflightRequest,query:"private"})).status,422);eq(h.events,[]);
});
Deno.test("metadata preflight redacts status if QA authorization revoked during call",async()=>{
 const h=await harness({disabled:true,preflight:true,deny:"preflight_revoked"});
 const result=await h.invoke(preflightRequest);eq(result.status,403);eq(result.body,{error:"forbidden"});eq(h.count,0);eq(h.events.filter(e=>e==="GET").length,1);eq(h.providerBody,undefined);
});

Deno.test("operator diagnostics default off, exact flag, no preflight/unsupported/unauthorized logging or response changes",async()=>{
 let baseline:unknown;
 for(const diagnosticFlag of ["","TRUE","true"]){
  const h=await harness({diagnosticFlag});
  await h.invoke(accept);await h.invoke({operation:"prepare"});
  const result=await h.invoke(synth);
  if(diagnosticFlag==="")baseline=result;
  eq(result,baseline);eq(h.count,1);
  eq(h.diagnostics,diagnosticFlag==="true"?["selected"]:[]);
 }
 for(const opts of [{badOwner:true},{disabled:true},{preflight:true}]){
  const h=await harness({...opts,diagnosticFlag:"true"});
  await h.invoke(opts.preflight?preflightRequest:synth);
  eq(h.diagnostics,[]);
 }
 const h=await harness({diagnosticFlag:"true"});
 await h.invoke(accept);await h.invoke({operation:"prepare"});await h.invoke({...synth,query:"private"});
 eq(h.diagnostics,[]);eq(h.count,0);
});
