/** Separate narrowly scoped, default-off synthesis endpoint. No deployment or
 * provider key access during tests. Source retrieval stays on the existing
 * invoker RPC adapter; all provider state is confined to a distinct private RPC.
 */
import { createSupabaseSharedCatalogRetriever, type SharedCatalogCallerRpc } from "./shared_catalog_rag_supabase.ts";
import { createSharedProviderRuntime, type SharedProviderReservationBinding } from "./shared_catalog_rag_provider_runtime.ts";
import { withinSignal, probeExactDeepSeekModel, DEEPSEEK_PREFLIGHT_MODEL, DEEPSEEK_PREFLIGHT_DOCUMENTED_VERSION, type SharedDeepSeekDiagnostic } from "./shared_catalog_rag_deepseek.ts";
import { REQUESTED_SHARED_SYNTHESIS_MODEL as MODEL } from "./shared_catalog_rag_synthesis.ts";
const PROJECT="https://sxrbxlsuuqidjrpgzxwb.supabase.co";
const WEB="https://studydeck-ai-omega.vercel.app";
const POLICY="shared-deepseek-v2";
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const object=(x:unknown):x is Record<string,unknown>=>!!x&&typeof x==="object"&&!Array.isArray(x);
const exact=(x:Record<string,unknown>,keys:readonly string[])=>Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k));
type Options={fetcher?:typeof fetch;env?:(name:string)=>string|undefined;now?:()=>number;diagnostic?:(category:SharedDeepSeekDiagnostic)=>void};
class Failure extends Error {
  constructor(public status:number,public code:string){super(code);}
}
/** Bounded streaming JSON, including slow body cancellation on timeout. */
async function readJson(body:ReadableStream<Uint8Array>|null, limit:number, signal:AbortSignal):Promise<unknown>{
  if(!body) throw new Failure(422,"invalid_input");
  const reader=body.getReader();
  const cancel=()=>{void reader.cancel().catch(()=>undefined);};
  signal.addEventListener("abort",cancel,{once:true});
  const chunks:Uint8Array[]=[];let size=0;
  try{
    while(true){
      if(signal.aborted)throw new Failure(504,"timeout");
      const part=await reader.read();
      if(signal.aborted)throw new Failure(504,"timeout");
      if(part.done)break;
      size+=part.value.length;
      if(size>limit){cancel();throw new Failure(413,"input_too_large");}
      chunks.push(part.value);
    }
    const data=new Uint8Array(size);let offset=0;
    for(const part of chunks){data.set(part,offset);offset+=part.length;}
    try{return JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(data));}
    catch{throw new Failure(422,"invalid_input");}
  }finally{signal.removeEventListener("abort",cancel);reader.releaseLock();}
}


function instant(value:string|undefined):number{
 if(!value||!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?Z$/.test(value))return NaN;
 const d=Date.parse(value);
 return Number.isFinite(d)&&new Date(d).toISOString()===(value.includes(".")?value:value.slice(0,-1)+".000Z")?d:NaN;
}
function audience(env:NonNullable<Options["env"]>,now:()=>number,preflight=false):string|null{
 if(preflight ? env("ENABLE_SHARED_RAG_MODEL_PREFLIGHT")!=="true" ||
   env("SHARED_RAG_PREFLIGHT_MODEL")!==DEEPSEEK_PREFLIGHT_MODEL :
   env("SHARED_RAG_SYNTHESIS_MODEL")!==MODEL ||
   env("ENABLE_SHARED_RAG_SYNTHESIS")!=="true" || env("ENABLE_SHARED_RAG_RETRIEVAL")!=="true")return null;
 const uid=env("SHARED_RAG_QA_USER_ID"),start=instant(env("SHARED_RAG_QA_ISSUED_AT")),end=instant(env("SHARED_RAG_QA_EXPIRES_AT")),ts=now();
 return uid&&UUID.test(uid)&&start<=ts&&ts<end&&end-start<=86400000?uid:null;
}
function ticket(raw:unknown,now:()=>number){
 if(!object(raw)||!exact(raw,["invocationId","expiresAtMs"])||typeof raw.invocationId!=="string"||
    !UUID.test(raw.invocationId)||typeof raw.expiresAtMs!=="number"||!Number.isSafeInteger(raw.expiresAtMs)||
    raw.expiresAtMs<=now()||raw.expiresAtMs>now()+12000)return undefined;
 return {invocationId:raw.invocationId,expiresAtMs:raw.expiresAtMs};
}
const missing=()=>({grounding:"insufficient_evidence",text:"Chưa đủ nguồn được phép để tổng hợp câu trả lời.",citations:[]});
function supportedQuery(raw:string){
 const query=raw.toLowerCase().normalize("NFD").replace(/\p{M}/gu,"").replace(/đ/g,"d").replace(/[^a-z0-9]+/g," ").trim().replace(/\s+/g," ");
 return ["example of multiply","vi du cua multiply","vi du multiply"].includes(query);
}
export function createSharedCatalogSynthesisHandler({fetcher=fetch,env=name=>Deno.env.get(name),now=Date.now,diagnostic=category=>console.info("shared_rag_selection:"+category)}:Options={}){
 return async(request:Request):Promise<Response>=>{
  const origin=request.headers.get("Origin");
  const headers:Record<string,string>={"Content-Type":"application/json","Cache-Control":"no-store","Vary":"Origin",
   "Access-Control-Allow-Headers":"authorization, apikey, content-type, x-client-info","Access-Control-Allow-Methods":"POST, OPTIONS"};
  if(origin===WEB)headers["Access-Control-Allow-Origin"]=WEB;
  const reply=(status:number,value:unknown)=>new Response(JSON.stringify(value),{status,headers});
  if(origin!==null&&origin!==WEB)return reply(403,{error:"forbidden_origin"});
  if(request.method==="OPTIONS")return new Response(null,{status:204,headers});
  if(request.method!=="POST")return reply(405,{error:"method_not_allowed"});
  const auth=request.headers.get("Authorization")??"";
  if(auth.length>8192||!/^Bearer [A-Za-z0-9_.-]+$/.test(auth))return reply(401,{error:"invalid_session"});
  const signal=AbortSignal.any([request.signal,AbortSignal.timeout(12000)]);
  try{
   const input=await readJson(request.body,4096,signal);
   if(!object(input))throw new Failure(422,"invalid_input");
   const op=input.operation;
   if(!((op==="availability"||op==="consent_status"||op==="prepare"||op==="metadata_preflight")&&exact(input,["operation"])||
    (op==="accept_consent"||op==="revoke_consent")&&exact(input,["operation","policyVersion"])&&input.policyVersion===POLICY||
    op==="synthesize"&&exact(input,["operation","query","invocationId"])&&typeof input.query==="string"&&input.query.trim().length>0&&input.query.length<=300&&
      typeof input.invocationId==="string"&&UUID.test(input.invocationId)))throw new Failure(422,"invalid_input");
   const metadataOnly=op==="metadata_preflight";
   const allowed=audience(env,now,metadataOnly);
   const ownConsentOnly=op==="revoke_consent"||op==="consent_status";
   // Only own consent revocation survives a stopped pilot; it sends no source.
   if(!ownConsentOnly&&!allowed)throw new Failure(503,"service_unavailable");
   const anon=env("SUPABASE_ANON_KEY");
   if(env("SUPABASE_URL")!==PROJECT||!anon?.trim())throw new Failure(503,"configuration_unavailable");
   const callerHeaders={apikey:anon,Authorization:auth};
   let owner:string|undefined;
   const authenticate=async(s:AbortSignal)=>{
    const response=await withinSignal(()=>fetcher(PROJECT+"/auth/v1/user",{headers:callerHeaders,signal:s,redirect:"error"}),s);
    if(!response?.ok){void response?.body?.cancel().catch(()=>undefined);return false;}
    const raw=await withinSignal(()=>readJson(response.body,65536,s),s);
    if(!object(raw)||typeof raw.id!=="string"||!UUID.test(raw.id)||raw.role!=="authenticated"||raw.is_anonymous===true||
      (owner!==undefined&&owner!==raw.id)||(!ownConsentOnly&&raw.id!==allowed))return false;
    owner=raw.id;return !s.aborted;
   };
   if(!await authenticate(signal))throw new Failure(403,"forbidden");
   const assertAudience=()=>{
    if(signal.aborted||!ownConsentOnly&&audience(env,now,metadataOnly)!==allowed)throw new Failure(503,"service_unavailable");
   };
   assertAudience();
   const rpc=async(name:string,args:Record<string,unknown>,s:AbortSignal)=>{
    assertAudience();
    if(!["shared_rag_manifest_v1","shared_rag_read_exact_v1","shared_rag_provider_control_v1"].includes(name))return undefined;
    const response=await withinSignal(()=>fetcher(PROJECT+"/rest/v1/rpc/"+name,{method:"POST",headers:{...callerHeaders,"Content-Type":"application/json"},
      body:JSON.stringify(args),redirect:"error",signal:s}),s);
    if(!response?.ok){void response?.body?.cancel().catch(()=>undefined);return undefined;}
    return await withinSignal(()=>readJson(response.body,524288,s),s);
   };
   const control=(operation:string,payload:Record<string,unknown>={},s=signal)=>
      rpc("shared_rag_provider_control_v1",{p_operation:operation,p_payload:payload},s);
   if(metadataOnly){
    const permit=async()=>{
      const value=await control("preflight_authorized");
      return object(value)&&exact(value,["authorized"])&&value.authorized===true;
    };
    // No provider or source contact until the current QA session is proven.
    if(!await permit())throw new Failure(403,"not_available");
    const status=await probeExactDeepSeekModel({enabled:true,configuredModel:DEEPSEEK_PREFLIGHT_MODEL,key:env("API_TUTOR"),fetcher},signal);
    assertAudience();
    if(!await authenticate(signal)||!await permit())throw new Failure(403,"forbidden");
    assertAudience();
    return reply(200,{output:{model:DEEPSEEK_PREFLIGHT_MODEL,documentedServedVersion:DEEPSEEK_PREFLIGHT_DOCUMENTED_VERSION,status}});
   }
   const providerKey=ownConsentOnly?undefined:env("API_TUTOR");
   if(!ownConsentOnly&&(!providerKey||providerKey.length>4096||/\s/.test(providerKey)))throw new Failure(503,"service_unavailable");
   if(op!=="synthesize"){
    const output=await control(op as string,op==="accept_consent"||op==="revoke_consent"?{policyVersion:POLICY}:{});
    assertAudience();
    if(op==="availability")return reply(200,{output:{available:object(output)&&exact(output,["available"])&&output.available===true}});
    if(op==="prepare"){
      const prepared=ticket(output,now);
      if(!prepared)throw new Failure(403,"not_available");
      return reply(200,{output:prepared});
    }
    if(!object(output)||!exact(output,["consented","policyVersion"])||typeof output.consented!=="boolean"||output.policyVersion!==POLICY)
      throw new Failure(403,"not_available");
    return reply(200,{output});
   }
   const claimed=ticket(await control("claim",{invocationId:input.invocationId}),now);
   if(!claimed||claimed.invocationId!==input.invocationId)throw new Failure(403,"not_available");
   if(!supportedQuery(input.query as string))return reply(200,{output:missing()});
   const caller:SharedCatalogCallerRpc={rpc:async(name,args)=>{
    const result=await rpc(name,args??{},signal);
    return {data:result,error:result===undefined};
   }};
   let lastProof:unknown;
   const runtime=createSharedProviderRuntime({
    enabled:true,configuredModel:MODEL,providerKey,retriever:createSupabaseSharedCatalogRetriever(caller),fetcher,now,
    // Explicit temporary operator opt-in, reachable only after authenticated QA claim.
    diagnostic:env("ENABLE_SHARED_RAG_SYNTHESIS_DIAGNOSTICS")==="true" ?
      diagnostic : undefined,
    authorizeProvider:async(proof,s)=>{
      if(!await authenticate(s))return undefined;
      // Proof payload excludes the learner question and allows singular source.
      if(proof.references.length!==1||proof.references[0].sourceId!=="word_atlas_cc_by_4"||
       proof.references[0].sourceRevision!=="c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5"||
       proof.references[0].excerptSha256!=="0f7ce1f1633fcc16410814a78ea13e9e00455e0f3fe89b7404a59818ece2c1ad")return undefined;
      const currentProof=await control("proof",{references:proof.references},s);
      lastProof=structuredClone(currentProof);
      return currentProof;
    },
    reservations:{
      reserve:(binding:SharedProviderReservationBinding,s:AbortSignal)=>control("reserve",{binding},s),
      consume:(binding:SharedProviderReservationBinding,reservationId:string,s:AbortSignal)=>control("consume",{binding,reservationId},s),
      settle:(binding:SharedProviderReservationBinding,reservationId:string,observedSelection:boolean,s:AbortSignal)=>
        control("settle",{binding,reservationId,observedSelection},s),
    },
   });
   const result=await runtime.synthesize(input.query,{...claimed,signal});
   assertAudience();
   if(!await authenticate(signal))return reply(403,{error:"forbidden"});
   // The actual approved source grant is enforced by the SQL proof, and the
   // DTO may never claim another source, field or model.
   if(result.grounding==="reference_used"&&(result.citations.length!==1||result.citations[0].locator!=="example"||
    result.citations[0].sourceId!=="word_atlas_cc_by_4"||result.citations[0].sourceRevision!=="c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5"||result.citations[0].excerptSha256!=="0f7ce1f1633fcc16410814a78ea13e9e00455e0f3fe89b7404a59818ece2c1ad"))return reply(200,{output:missing()});
   if(result.grounding==="reference_used"){
      const references=result.citations.map(c=>({
        chunkId:c.chunkId,sourceId:c.sourceId,sourceRevision:c.sourceRevision,
        payloadSha256:c.payloadSha256,excerptSha256:c.excerptSha256,
      }));
      // Last operation before returning: the same exact consent epoch and
      // current source/provider grant after the final online Auth check.
      const fresh=await control("proof",{references},signal);
      assertAudience();
      if(!fresh||!lastProof||JSON.stringify(fresh)!==JSON.stringify(lastProof))return reply(200,{output:missing()});
   }
   return reply(200,{output:result});
  }catch(error){
   const failure=error instanceof Failure?error:new Failure(signal.aborted?504:503,signal.aborted?"timeout":"service_unavailable");
   return reply(failure.status,{error:failure.code});
  }
 };
}
