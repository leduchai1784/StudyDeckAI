import {createPublicLearningActionSelector} from "./learning_action_selector_public_handler.ts";
const eq=(actual:unknown,expected:unknown)=>{if(JSON.stringify(actual)!==JSON.stringify(expected))throw new Error("unexpected fixture result")};
const ok=(value:unknown)=>{if(!value)throw new Error("fixture assertion failed")};
const uid="10000000-0000-4000-8000-000000000001";
const rid="20000000-0000-4000-8000-000000000002";
const input={operation:"select",purpose:"recommendation",request_id:rid,candidates:[
  {slot:"s0",skill:"cefr",progress:"unknown",goal_match:null},
  {slot:"s1",skill:"grammar",progress:"partial",goal_match:true},
],remaining_minutes:null};
const available={available:true,consent:true};
const fixtureModel="gemini-fixture";
const fixtureKey=["fixture","key"].join("-");
const fixtureAnon=["fixture","anon"].join("-");
const envFixture:Record<string,string>={
  ENABLE_LEARNING_ACTION_SELECTOR_PUBLIC:"true",LEARNING_ACTION_SELECTOR_PUBLIC_MODEL:fixtureModel,GEMINI_MODEL:fixtureModel,
  GEMINI_API_KEY:fixtureKey,SUPABASE_URL:"https://fixture.supabase.co",SUPABASE_ANON_KEY:fixtureAnon,
};
function request(body:unknown){return new Request("https://app.example.test",{method:"POST",headers:{Authorization:"Bearer "+"fixture.jwt.token","Content-Type":"application/json"},body:JSON.stringify(body)})}
const json=(value:unknown,status=200)=>new Response(JSON.stringify(value),{status});
const providerReply=(slot="s1")=>({candidates:[{finishReason:"STOP",content:{role:"model",parts:[{text:JSON.stringify({slot})}]}}]});
type Fixture={expectedPurpose?:"recommendation"|"agent";overrides?:Record<string,string|undefined>;anonymous?:boolean;reserve?:unknown;settle?:unknown;provider?:unknown;providerStatus?:number;changeOwner?:boolean;availability?:unknown;consent?:unknown};
function setup(options:Fixture={}){
  const calls:string[]=[];const outgoing:unknown[]=[];let authCount=0;
  const handler=createPublicLearningActionSelector({
    env:name=>Object.hasOwn(options.overrides??{},name)?options.overrides?.[name]:envFixture[name],
    fetcher:async (raw,init)=>{
      const url=String(raw);ok(init?.redirect==="error");ok(init?.signal instanceof AbortSignal);
      if(url.endsWith("/auth/v1/user")){
        calls.push("auth");authCount++;
        return json({id:options.changeOwner&&authCount>1?"10000000-0000-4000-8000-000000000009":uid,role:"authenticated",is_anonymous:options.anonymous===true});
      }
      if(url.endsWith("/rest/v1/rpc/learning_action_selector_control_v2")){
        const body=JSON.parse(String(init?.body));calls.push(body.p_operation);
        if(body.p_operation==="availability")return json(options.availability??available);
        if(body.p_operation==="consent"){
          eq(body.p_payload.policy_version,"learning-selector-v2-public");
          return json(options.consent??{consent:body.p_payload.allowed,policy_version:"learning-selector-v2-public"});
        }
        eq(body.p_payload,{request_id:rid,purpose:options.expectedPurpose??input.purpose});
        if(body.p_operation==="reserve")return json(options.reserve===undefined?{reserved:true}:options.reserve);
        if(body.p_operation==="settle")return json(options.settle===undefined?{settled:true}:options.settle);
        throw new Error("unexpected RPC");
      }
      if(url==="https://generativelanguage.googleapis.com/v1beta/models/"+fixtureModel+":generateContent"){
        calls.push("provider");outgoing.push(JSON.parse(String(init?.body)));
        return json(options.provider??providerReply(),options.providerStatus??200);
      }
      throw new Error("unexpected endpoint");
    },
  });
  return {handler,calls,outgoing};
}
Deno.test("source-free exact finite request and post-call current consent",async()=>{
  const f=setup();const res=await f.handler(request(input));
  eq(await res.json(),{slot:"s1"});
  eq(f.calls,["auth","reserve","provider","auth","settle"]);
  const raw=JSON.stringify(f.outgoing);
  ok(!raw.includes(rid)&&!raw.includes(uid)&&!raw.includes("fixture.jwt.token"));
  const body=f.outgoing[0] as {contents:{parts:{text:string}[]}[];generationConfig:unknown};
  eq(JSON.parse(body.contents[0].parts[0].text),{purpose:input.purpose,candidates:input.candidates,remaining_minutes:null});
  ok(JSON.stringify(body.generationConfig).includes("none"));
});
Deno.test("Agent accepts actual remaining minutes and strips request UUID",async()=>{
  const f=setup({expectedPurpose:"agent"});
  const agent={...input,purpose:"agent",remaining_minutes:15};
  eq(await(await f.handler(request(agent))).json(),{slot:"s1"});
  const body=f.outgoing[0] as {contents:{parts:{text:string}[]}[]};
  eq(JSON.parse(body.contents[0].parts[0].text),{purpose:"agent",candidates:input.candidates,remaining_minutes:15});
});
Deno.test("default off and exact model mismatch never contact model",async()=>{
  for(const overrides of [{ENABLE_LEARNING_ACTION_SELECTOR_PUBLIC:undefined},{LEARNING_ACTION_SELECTOR_PUBLIC_MODEL:"gemini-other"},{GEMINI_API_KEY:undefined}]){
    const f=setup({overrides});eq(await (await f.handler(request(input))).json(),{slot:null});eq(f.calls,[]);
  }
});
Deno.test("availability and opt in/out do not contact provider; revoke while disabled",async()=>{
  const f=setup();eq(await (await f.handler(request({operation:"availability"}))).json(),available);
  eq(await (await f.handler(request({operation:"consent",allowed:true,policy_version:"learning-selector-v2-public"}))).json(),{consent:true,policy_version:"learning-selector-v2-public"});
  ok(!f.calls.includes("provider"));
  const off=setup({overrides:{ENABLE_LEARNING_ACTION_SELECTOR_PUBLIC:undefined}});
  eq(await (await off.handler(request({operation:"availability"}))).json(),{available:false,consent:true});
  eq(await (await off.handler(request({operation:"consent",allowed:false,policy_version:"learning-selector-v2-public"}))).json(),{consent:false,policy_version:"learning-selector-v2-public"});
  const blocked=await off.handler(request({operation:"consent",allowed:true,policy_version:"learning-selector-v2-public"}));eq(blocked.status,503);ok(!off.calls.includes("provider"));
});
Deno.test("anonymous, unavailable quota, duplicate and replay preclude external request",async()=>{
  for(const params of [{anonymous:true},{reserve:null},{reserve:{reserved:false}}]){
    const f=setup(params);eq(await(await f.handler(request(input))).json(),{slot:null});ok(!f.calls.includes("provider"));
  }
});
Deno.test("reject raw data, reordered/duplicate slots and fabricated score",async()=>{
  for(const invalid of [
    {...input,history:"secret"},{...input,candidates:[...input.candidates,{slot:"s2",skill:"writing",progress:"complete",goal_match:true}]},
    {...input,candidates:[{...input.candidates[0],title:"private"},input.candidates[1]]},
    {...input,candidates:[input.candidates[1],input.candidates[0]]},{...input,remaining_minutes:31},
    {...input,remaining_minutes:15},{...input,purpose:"agent",remaining_minutes:null},
    {...input,candidates:[input.candidates[0],{...input.candidates[1],goal_match:1}]},
    {...input,candidates:[input.candidates[0]]},
  ]){const f=setup();eq((await f.handler(request(invalid))).status,422);eq(f.calls,[])}
});
Deno.test("failure, abstention, malformed/foreign slot and non-STOP are fallback",async()=>{
  for(const params of [{providerStatus:429},{provider:providerReply("none")},{provider:providerReply("s7")},
    {provider:{candidates:[{finishReason:"MAX_TOKENS",content:{parts:[{text:'{"slot":"s1"}'}]}}]}},
    {provider:{candidates:[{finishReason:"STOP",content:{parts:[{text:'{"slot":"s1","text":"bad"}'}]}}]}},
  ]){const f=setup(params);eq(await(await f.handler(request(input))).json(),{slot:null});eq(f.calls,["auth","reserve","provider"])}
});
Deno.test("valid slot hidden if consent revoked or session changes before return",async()=>{
  for(const params of [{settle:null},{changeOwner:true}]){
    const f=setup(params);eq(await(await f.handler(request(input))).json(),{slot:null});ok(f.calls.includes("provider"));
  }
});
Deno.test("no provider call for oversized request or unknown consent policy",async()=>{
  const f=setup();eq((await f.handler(request({operation:"select",payload:"x".repeat(5000)}))).status,413);
  eq((await f.handler(request({operation:"consent",allowed:true,policy_version:"wrong"}))).status,422);eq(f.calls,[]);
});

Deno.test("4.5 second shared deadline denies stalled external request and no retry",async()=>{
 let externalCalls=0;
 const handler=createPublicLearningActionSelector({env:name=>envFixture[name],fetcher:async(raw)=>{
   const url=String(raw);
   if(url.endsWith("/auth/v1/user"))return json({id:uid,role:"authenticated",is_anonymous:false});
   if(url.includes("/rest/v1/rpc/"))return json({reserved:true});
   externalCalls++;return await new Promise<Response>(()=>{});
 }});
 const start=Date.now();eq(await(await handler(request(input))).json(),{slot:null});
 ok(Date.now()-start<6500);eq(externalCalls,1);
});

Deno.test("old pilot consent version cannot authorize public lane",async()=>{
  const f=setup();const denied=await f.handler(request({operation:"consent",allowed:true,policy_version:"learning-selector-v1"}));
  eq(denied.status,422);eq(f.calls,[]);
});
