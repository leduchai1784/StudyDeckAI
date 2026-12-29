/** Isolated shared-learning retrieval handler (separate runtime route).
 * Default off. No provider, service role, learner row or history writes.
 * Caller JWT is authenticated by the existing project; invoker RPC RLS
 * checks current consent and exact grants on each request.
 */
import { createSupabaseSharedCatalogRetriever, type SharedCatalogCallerRpc } from "./shared_catalog_rag_supabase.ts";

const PROJECT = "https://sxrbxlsuuqidjrpgzxwb.supabase.co";
const WEB_ORIGIN = "https://studydeck-ai-omega.vercel.app";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const SHA = /^[0-9a-f]{64}$/;
const IDENT = /^[A-Za-z0-9._:-]{1,80}$/;
const object = (x:unknown):x is Record<string,unknown> => !!x && typeof x==="object" && !Array.isArray(x);
const exact = (x:Record<string,unknown>, keys:readonly string[]) =>
  Object.keys(x).length===keys.length && keys.every((key)=>Object.hasOwn(x,key));
type Options = {fetcher?:typeof fetch;env?:(name:string)=>string|undefined;now?:()=>number;publicExamples?:boolean};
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

function validReference(value:unknown):boolean {
  return object(value)&&exact(value,["chunkId","sourceId","sourceRevision","payloadSha256","excerptSha256"])&&
  typeof value.chunkId==="string"&&UUID.test(value.chunkId)&&typeof value.sourceId==="string"&&IDENT.test(value.sourceId)&&
  typeof value.sourceRevision==="string"&&IDENT.test(value.sourceRevision)&&
  typeof value.payloadSha256==="string"&&SHA.test(value.payloadSha256)&&
  typeof value.excerptSha256==="string"&&SHA.test(value.excerptSha256);
}

const DAY_MS=86400000;
function instant(value:string|undefined):number {
  if(!value||!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?Z$/.test(value))return NaN;
  const time=Date.parse(value);
  if(!Number.isFinite(time))return NaN;
  return new Date(time).toISOString()===(value.endsWith(".000Z")||value.includes(".")?value:value.slice(0,-1)+".000Z")?time:NaN;
}
function qaAudience(env:NonNullable<Options["env"]>,now:()=>number):string|null {
  if(env("ENABLE_SHARED_RAG_RETRIEVAL")!=="true")return null;
  const uid=env("SHARED_RAG_QA_USER_ID");
  const start=instant(env("SHARED_RAG_QA_ISSUED_AT")),end=instant(env("SHARED_RAG_QA_EXPIRES_AT"));
  const ts=now();
  return uid&&UUID.test(uid)&&start<=ts&&ts<end&&end-start<=DAY_MS?uid:null;
}
export function createSharedCatalogLookupHandler({
  fetcher=fetch,env=name=>Deno.env.get(name),now=Date.now,publicExamples=false,
}:Options={}){
 return async(request:Request):Promise<Response>=>{
  const origin=request.headers.get("Origin");
  const headers:Record<string,string>={
    "Content-Type":"application/json","Cache-Control":"no-store","Vary":"Origin",
    "Access-Control-Allow-Headers":"authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods":"POST, OPTIONS",
  };
  if(origin===WEB_ORIGIN)headers["Access-Control-Allow-Origin"]=WEB_ORIGIN;
  let rateLimited=false;
  const reply=(status:number,value:unknown)=>{
    if(publicExamples&&rateLimited&&status===200){status=429;value={error:"rate_limited"};}
    return new Response(JSON.stringify(value),{status,headers});
  };
  if(origin!==null&&origin!==WEB_ORIGIN)return reply(403,{error:"forbidden_origin"});
  if(request.method==="OPTIONS")return new Response(null,{status:204,headers});
  if(request.method!=="POST")return reply(405,{error:"method_not_allowed"});
  let audience:string|null;
  try { audience=publicExamples ? (env("ENABLE_SHARED_RAG_PUBLIC_EXAMPLES")==="true" ? "authenticated" : null) : qaAudience(env,now); } catch { audience=null; }
  if(!audience)return reply(503,{error:"service_unavailable"});
  const auth=request.headers.get("Authorization")??"";
  if(auth.length>8192||!/^Bearer [A-Za-z0-9_.-]+$/.test(auth))return reply(401,{error:"invalid_session"});
  const signal=publicExamples?AbortSignal.any([request.signal,AbortSignal.timeout(12000)]):AbortSignal.timeout(12000);
  try{
    const input=await readJson(request.body,4096,signal);
    if(!object(input))throw new Failure(422,"invalid_input");
    const op=input.operation;
    if(!(op==="availability"&&exact(input,["operation"])||
      op==="lookup"&&exact(input,["operation","query"])&&typeof input.query==="string"&&
        input.query.trim().length>0&&input.query.length<=300||
      op==="open_citation"&&exact(input,["operation","reference"])&&validReference(input.reference))){
      throw new Failure(422,"invalid_input");
    }
    // Exact existing project only. Never accept URL, key or caller ID from JSON.
    const url=env("SUPABASE_URL");
    const anon=env("SUPABASE_ANON_KEY");
    if(url!==PROJECT||!anon?.trim())throw new Failure(503,"configuration_unavailable");
    const callerHeaders={apikey:anon,Authorization:auth};
    const session=await fetcher(PROJECT+"/auth/v1/user",{headers:callerHeaders,signal,redirect:"error"});
    if(!session.ok){
      await session.body?.cancel();
      throw new Failure(session.status>=500?503:401,"invalid_session");
    }
    let user:unknown;
    try { user=await readJson(session.body,65536,signal); }
    catch { throw new Failure(signal.aborted?504:503,signal.aborted?"timeout":"service_unavailable"); }
    if(!object(user)||typeof user.id!=="string"||!UUID.test(user.id)||
      user.role!=="authenticated"||user.is_anonymous===true||(!publicExamples&&user.id!==audience))throw new Failure(403,"forbidden");
    const assertAudience=()=>{
      if(publicExamples?env("ENABLE_SHARED_RAG_PUBLIC_EXAMPLES")!=="true":qaAudience(env,now)!==audience)throw new Failure(503,"service_unavailable");
    };
    assertAudience();
    const transport:SharedCatalogCallerRpc={
      rpc:async(name,args)=>{
        assertAudience();
        if(rateLimited)return {data:null,error:true};
        // Fixed method names only; no provider or arbitrary RPC/table/query.
        if(name!=="shared_rag_manifest_v1"&&name!=="shared_rag_read_exact_v1")return {data:null,error:true};
        const rpcName=publicExamples ? (name==="shared_rag_manifest_v1" ? "shared_rag_public_examples_manifest_v2" : "shared_rag_public_examples_read_v2") : name;
        const rsp=await fetcher(PROJECT+"/rest/v1/rpc/"+rpcName,{
          method:"POST",headers:{...callerHeaders,"Content-Type":"application/json"},
          body:JSON.stringify(args??{}),signal,redirect:"error",
        });
        if(!rsp.ok){if(publicExamples&&rsp.status===429)rateLimited=true;await rsp.body?.cancel();return {data:null,error:true};}
        try{return {data:await readJson(rsp.body,524288,signal),error:null};}
        catch{return {data:null,error:true};}
      },
    };
    const retriever=createSupabaseSharedCatalogRetriever(transport,publicExamples);
    const output=op==="availability"?{available:await retriever.isAvailable()}:
      op==="lookup"?await retriever.retrieve(input.query):{citation:await retriever.openCitation(input.reference)};
    assertAudience();
    if(rateLimited)return reply(429,{error:"rate_limited"});
    // Public mode independently revalidates the same authenticated account before output.
    if(publicExamples){
      const fresh=await fetcher(PROJECT+"/auth/v1/user",{headers:callerHeaders,signal,redirect:"error"});
      if(!fresh.ok){await fresh.body?.cancel();throw new Failure(403,"forbidden");}
      const current=await readJson(fresh.body,65536,signal);
      if(!object(current)||current.id!==user.id||current.role!=="authenticated"||current.is_anonymous===true)throw new Failure(403,"forbidden");
      assertAudience();
      // No result can survive a late consent/grant/release change. Reopen every returned citation.
      if(op==="availability" && "available" in output && output.available===true&&!await retriever.isAvailable())return reply(200,{output:{available:false}});
      if(op==="lookup"&&"citations" in output&&Array.isArray(output.citations)&&output.citations.length){
        for(const item of output.citations){
          if(!object(item)||JSON.stringify(await retriever.openCitation({chunkId:item.chunkId,sourceId:item.sourceId,sourceRevision:item.sourceRevision,payloadSha256:item.payloadSha256,excerptSha256:item.excerptSha256}))!==JSON.stringify(item))return reply(200,{output:{grounding:"insufficient_evidence",text:"Chưa tìm thấy học liệu được phép truy xuất đủ liên quan đến câu hỏi.",citations:[]}});
        }
      }
      if(op==="open_citation"&&"citation" in output&&output.citation&&JSON.stringify(await retriever.openCitation(input.reference))!==JSON.stringify(output.citation))return reply(200,{output:{citation:null}});
      assertAudience();
    }
    return reply(200,{output});
  }catch(error){
    // No raw request, source, upstream response, token or user id in errors.
    const failure=error instanceof Failure?error:new Failure(signal.aborted?504:503,signal.aborted?"timeout":"service_unavailable");
    return reply(failure.status,{error:failure.code});
  }
 };
}
