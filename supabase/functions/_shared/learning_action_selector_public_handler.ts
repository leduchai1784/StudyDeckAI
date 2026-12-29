// Future public pilot-success-only lane; not deployed or enabled.
type Json=Record<string,unknown>;
type SelectorOptions={fetcher?:typeof fetch;env?:(name:string)=>string|undefined};
const object=(v:unknown):v is Json=>!!v&&typeof v==="object"&&!Array.isArray(v);
const exact=(v:unknown,keys:string[]):v is Json=>object(v)&&Object.keys(v).length===keys.length&&keys.every(k=>Object.hasOwn(v,k));
const policy="learning-selector-v2-public";
const skills=new Set(["cefr","ielts","speaking","writing","grammar","reading","listening","ipa"]);
const progresses=new Set(["unknown","not_started","partial"]);
const uuid4=/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const cors={
  "Content-Type":"application/json","Cache-Control":"no-store",
  "Access-Control-Allow-Origin":"*",
  "Access-Control-Allow-Headers":"authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods":"POST, OPTIONS",
};
const response=(status:number,body:Json)=>new Response(JSON.stringify(body),{status,headers:cors});
class Failure extends Error { constructor(readonly status:number){super("unavailable")} }
function checkSignal(signal:AbortSignal){if(signal.aborted)throw new Failure(504)}
async function bounded<T>(promise:Promise<T>,signal:AbortSignal):Promise<T>{
  checkSignal(signal);
  let abort!:()=>void;
  const stop=new Promise<never>((_,reject)=>{abort=()=>reject(new Failure(504));signal.addEventListener("abort",abort,{once:true})});
  try{return await Promise.race([promise,stop])}finally{signal.removeEventListener("abort",abort)}
}
async function read(body:ReadableStream<Uint8Array>|null,limit:number,signal:AbortSignal):Promise<unknown>{
  if(!body)throw new Failure(422);
  const reader=body.getReader();const blocks:Uint8Array[]=[];let length=0;
  const cancel=()=>{void reader.cancel().catch(()=>{})};
  signal.addEventListener("abort",cancel,{once:true});
  try{
    for(;;){
      const part=await bounded(reader.read(),signal);checkSignal(signal);
      if(part.done)break;
      length+=part.value.length;if(length>limit){cancel();throw new Failure(413)}blocks.push(part.value);
    }
    const data=new Uint8Array(length);let offset=0;
    for(const block of blocks){data.set(block,offset);offset+=block.length}
    try{return JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(data))}catch{throw new Failure(422)}
  }finally{signal.removeEventListener("abort",cancel);reader.releaseLock()}
}
type Slot={slot:string;skill:string;progress:string;goal_match:boolean|null};
type Selection={purpose:"recommendation"|"agent";request_id:string;candidates:Slot[];remaining_minutes:number|null};
function selection(input:unknown):Selection|null{
  if(!exact(input,["operation","purpose","request_id","candidates","remaining_minutes"])||
    input.operation!=="select"||(input.purpose!=="recommendation"&&input.purpose!=="agent")||
    typeof input.request_id!=="string"||!uuid4.test(input.request_id)||
    !Array.isArray(input.candidates)||input.candidates.length<2||input.candidates.length>8||
    !(input.remaining_minutes===null||typeof input.remaining_minutes==="number"&&
       Number.isInteger(input.remaining_minutes)&&input.remaining_minutes>=1&&input.remaining_minutes<=30))return null;
  if(input.purpose==="agent"&&input.remaining_minutes===null||
    input.purpose==="recommendation"&&input.remaining_minutes!==null)return null;
  const candidates:Slot[]=[];
  for(let i=0;i<input.candidates.length;i++){
    const c:unknown=input.candidates[i];
    if(!exact(c,["slot","skill","progress","goal_match"])||c.slot!==("s"+i)||
      typeof c.skill!=="string"||!skills.has(c.skill)||typeof c.progress!=="string"||!progresses.has(c.progress)||
      !(c.goal_match===null||typeof c.goal_match==="boolean"))return null;
    // Reconstruct, never spread raw request data into a provider request.
    candidates.push({slot:c.slot,skill:c.skill,progress:c.progress,goal_match:c.goal_match});
  }
  return {purpose:input.purpose,request_id:input.request_id,candidates,remaining_minutes:input.remaining_minutes};
}
function config(env:(name:string)=>string|undefined){
  const model=env("LEARNING_ACTION_SELECTOR_PUBLIC_MODEL"),existing=env("GEMINI_MODEL")??"gemini-3.5-flash-lite";
  const key=env("GEMINI_API_KEY");
  return env("ENABLE_LEARNING_ACTION_SELECTOR_PUBLIC")==="true"&&model===existing&&
      typeof model==="string"&&/^gemini-[a-z0-9.-]{1,64}$/.test(model)&&
      typeof key==="string"&&key.length>0&&key.length<=4096&&!/\s/.test(key)?{model,key}:null;
}
const instruction="Choose at most one eligible opaque slot from the provided tied candidates for the named learning purpose. Prefer an incomplete candidate aligned with the explicit goal, if known. Never infer unknown information, generate text, or return a different ID. If there is insufficient information to distinguish, return none. Return only the JSON object specified by the response schema.";
function decodeProvider(raw:unknown,aliases:string[]):string|null{
  if(!object(raw)||!Array.isArray(raw.candidates)||raw.candidates.length!==1)return null;
  const c:unknown=raw.candidates[0];
  if(!object(c)||c.finishReason!=="STOP"||!object(c.content)||!Array.isArray(c.content.parts)||
      c.content.parts.length<1||c.content.parts.length>4)return null;
  let text:string|undefined;
  for(const p of c.content.parts){
    if(!object(p)||Object.keys(p).some(k=>!["text","thought","thoughtSignature"].includes(k))||
      typeof p.text!=="string"||(p.thought!==undefined&&typeof p.thought!=="boolean")||
      (p.thoughtSignature!==undefined&&(typeof p.thoughtSignature!=="string"||p.thoughtSignature.length>8192)))return null;
    if(p.thought===true)continue;
    if(text!==undefined||p.text.length>100)return null;
    text=p.text;
  }
  if(text===undefined)return null;
  try{
    const result:unknown=JSON.parse(text);
    if(!exact(result,["slot"])||typeof result.slot!=="string"||!aliases.includes(result.slot))return null;
    return result.slot;
  }catch{return null}
}
export function createPublicLearningActionSelector({fetcher=fetch,env=(name)=>Deno.env.get(name)}:SelectorOptions={}){
  return async (request:Request):Promise<Response>=>{
    if(request.method==="OPTIONS")return new Response(null,{status:204,headers:cors});
    if(request.method!=="POST")return response(405,{error:"unavailable"});
    const auth=request.headers.get("Authorization")??"";
    if(!/^Bearer [A-Za-z0-9_.-]+$/.test(auth)||auth.length>8192)return response(401,{error:"unavailable"});
    const signal=AbortSignal.timeout(4500);
    let selecting=false;
    try{
      const raw=await read(request.body,4096,signal);
      if(!object(raw))throw new Failure(422);
      const avail=exact(raw,["operation"])&&raw.operation==="availability";
      const consent=exact(raw,["operation","allowed","policy_version"])&&raw.operation==="consent"&&
          typeof raw.allowed==="boolean"&&raw.policy_version===policy;
      const selected=selection(raw);selecting=selected!==null;
      if(!avail&&!consent&&!selected)throw new Failure(422);
      const conf=config(env);
      if(selected&&!conf)return response(200,{slot:null});
      const url=env("SUPABASE_URL"),anon=env("SUPABASE_ANON_KEY");
      if(!url||!/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(url)||!anon)throw new Failure(503);
      const authHeaders={apikey:anon,Authorization:auth};
      const authCall=async()=>{
        const session=await bounded(fetcher(url+"/auth/v1/user",{headers:authHeaders,signal,redirect:"error"}),signal);
        if(!session.ok){await session.body?.cancel();throw new Failure(401)}
        const user=await read(session.body,65536,signal);
        if(!object(user)||typeof user.id!=="string"||!uuid.test(user.id)||user.role!=="authenticated"||user.is_anonymous===true)throw new Failure(403);
        return user.id;
      };
      const owner=await authCall();
      const control=async(op:string,payload:Json)=>{
        const reply=await bounded(fetcher(url+"/rest/v1/rpc/learning_action_selector_control_v2",{
          method:"POST",headers:{...authHeaders,"Content-Type":"application/json"},
          body:JSON.stringify({p_operation:op,p_payload:payload}),signal,redirect:"error",
        }),signal);
        if(!reply.ok){await reply.body?.cancel();throw new Failure(503)}
        return await read(reply.body,2048,signal);
      };
      if(avail){
        const status=await control("availability",{});
        if(!exact(status,["available","consent"])||typeof status.available!=="boolean"||typeof status.consent!=="boolean")throw new Failure(503);
        return response(200,{available:conf!==null&&status.available,consent:status.consent});
      }
      if(consent){
        if(raw.allowed===true&&!conf)throw new Failure(503);
        const status=await control("consent",{allowed:raw.allowed,policy_version:policy});
        if(!exact(status,["consent","policy_version"])||status.consent!==raw.allowed||status.policy_version!==policy)throw new Failure(503);
        return response(200,{consent:status.consent,policy_version:policy});
      }
      if(!selected||!conf)throw new Failure(503);
      const proof={request_id:selected.request_id,purpose:selected.purpose};
      const reserve=await control("reserve",proof);
      if(!exact(reserve,["reserved"])||reserve.reserved!==true)return response(200,{slot:null});
      checkSignal(signal);
      const aliases=selected.candidates.map(c=>c.slot);
      const provider=await bounded(fetcher("https://generativelanguage.googleapis.com/v1beta/models/"+conf.model+":generateContent",{
        method:"POST",headers:{"Content-Type":"application/json","x-goog-api-key":conf.key},
        body:JSON.stringify({
          systemInstruction:{parts:[{text:instruction}]},
          contents:[{role:"user",parts:[{text:JSON.stringify({
            purpose:selected.purpose,candidates:selected.candidates,remaining_minutes:selected.remaining_minutes,
          })}]}],
          generationConfig:{temperature:0,maxOutputTokens:128,candidateCount:1,responseMimeType:"application/json",
            responseSchema:{type:"OBJECT",properties:{slot:{type:"STRING",enum:[...aliases,"none"]}},required:["slot"]}},
        }),signal,redirect:"error",
      }),signal);
      if(!provider.ok){await provider.body?.cancel();return response(200,{slot:null})}
      const slot=decodeProvider(await read(provider.body,16384,signal),aliases);
      if(slot===null)return response(200,{slot:null});
      // Recheck online account and the exact one-use consent epoch AFTER the
      // provider. Never expose selection upon logout, revoke, expiry or replay.
      if(await authCall()!==owner||config(env)?.model!==conf.model)return response(200,{slot:null});
      const settled=await control("settle",proof);
      if(!exact(settled,["settled"])||settled.settled!==true)return response(200,{slot:null});
      checkSignal(signal);
      return response(200,{slot});
    }catch(error){
      // No raw request, provider body, key, user, request id or payload logging.
      if(selecting)return response(200,{slot:null});
      if(error instanceof Failure)return response(error.status,{error:"unavailable"});
      return response(503,{error:"unavailable"});
    }
  };
}
