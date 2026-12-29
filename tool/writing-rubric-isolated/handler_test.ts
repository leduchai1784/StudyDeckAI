import {createWritingRubricHandler} from './handler.ts';

const assert = (value: unknown, message = 'assertion failed') => { if (!value) throw new Error(message); };
const id = 'task2_115';
// Exact pinned prompt fixture; the essay and provider are synthetic/offline.
const question = "Traffic congestion in cities around the world is increasing. What are the causes of this? What solutions can be suggested?";
const pin = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(question))), b=>b.toString(16).padStart(2,'0')).join('');
const availability = () => ({operation:'writing_availability',prompt_id:id,prompt_sha256:pin});
const excerpt = 'Public transport reduces traffic.';
const essay = Array(70).fill(excerpt).join(' ');
const now = Date.parse('2026-12-24T04:00:00Z');
const version = 'studydeck-writing-task2-v1';
const input = () => ({
  operation:'writing_rubric_v1', consent:'writing_essay_to_provider_v1',
  input:{ request_id:'a'.repeat(32), rubric_version:version, prompt_id:id,
    task_type:'task2', prompt_text:question, essay_text:essay, word_count:280 },
});
const modelOutput = () => ({
  criteria:['task_response','coherence','lexical','grammar'].map((id,i)=>({
    id,score:6+i/2,evidence:excerpt,feedback:'Nhận xét thử nghiệm.',
  })),
  line_corrections:[{original_sentence:excerpt,corrected_sentence:'Public transport can reduce traffic.',explanation:'Diễn đạt mức độ.'}],
  general_feedback:'Nhận xét kiểm thử.',
});
type GatePhase = 'initial' | 'reserved' | 'generated';
type Options = {
  gate?: (phase: GatePhase) => boolean; clock?: () => number;
  expiry?: string; currentExpiry?: () => string | undefined; user?: unknown; available?: boolean; reservation?: number;
  pin?: string; currentPin?: () => string | undefined;
  model?: () => unknown; candidateFinish?: string; providerStatus?: number;
  prompt?: unknown; currentPrompt?: (phase: GatePhase) => unknown; courseCount?: number; afterAvailable?: boolean;
};
function fixture(opts: Options = {}) {
  const calls: string[] = [];
  let phase: GatePhase = 'initial';
  const make = (body: unknown, status = 200) => new Response(JSON.stringify(body), {status});
  const fetcher: typeof fetch = async (url, init) => {
    const path = String(url); calls.push(path);
    if (path.endsWith('/auth/v1/user')) return make(opts.user ?? {id:'qa-fixture',role:'authenticated',is_anonymous:false});
    if (path.endsWith('/rpc/may_use_ai_writing_rubric')) {
      const payload = JSON.parse(String(init?.body));
      assert(Object.keys(payload).length === 2 && payload.p_prompt_id === id && payload.p_prompt_sha256 === (opts.pin ?? pin));
      if (opts.gate) return make(opts.gate(phase));
      return make(phase === 'generated' && opts.afterAvailable !== undefined
        ? opts.afterAvailable : opts.available ?? true);
    }
    if (path.includes('/courses?')) return make(Array(opts.courseCount ?? 1).fill({id:'course-id',description:JSON.stringify({format:'studydeck.catalog.release.v1',state:'ready',usage:'reference_study',lesson_count:1})}));
    if (path.includes('/lessons?')) return make([{id:'lesson-id',order_index:0,content:JSON.stringify({
      format:'studydeck.catalog.lesson.v1',kind:'writing_prompts',external_id:id,
      payload:opts.currentPrompt?.(phase) ?? opts.prompt ?? {id,taskType:'task2',promptText:question,minWords:250,imageUrl:null,sampleEssayBand8:'SAMPLE MUST NOT BE SENT'},
    })}]);
    if (path.endsWith('/rpc/reserve_ai_writing_request')) {
      const payload = JSON.parse(String(init?.body));
      assert(payload.p_request_id === 'a'.repeat(32));
      assert(payload.p_prompt_id === id && payload.p_prompt_sha256 === pin && payload.p_consent === 'writing_essay_to_provider_v1');
      phase = 'reserved';
      return make(opts.reservation ?? 200);
    }
    if (path.includes('generativelanguage.googleapis.com')) {
      phase = 'generated';
      const raw = String(init?.body);
      assert(raw.includes(excerpt) && raw.includes(question) && !raw.includes('SAMPLE MUST NOT BE SENT'));
      assert(!raw.includes('qa-fixture') && !raw.includes('Bearer token'));
      return make({candidates:[{finishReason:opts.candidateFinish ?? 'STOP',content:{parts:[
        {text:JSON.stringify(opts.model ? opts.model() : modelOutput())},
      ]}}]},opts.providerStatus ?? 200);
    }
    throw new Error('Unexpected fetch');
  };
  const envValues: Record<string,string> = {
    WRITING_RUBRIC_PILOT_UNTIL:opts.expiry ?? '2026-12-24T05:00:00Z',
    WRITING_RUBRIC_QA_PROMPT_SHA256:opts.pin ?? pin,
    SUPABASE_URL:'https://fixture.invalid',SUPABASE_ANON_KEY:'fixture-anon',
    GEMINI_API_KEY:'test-fixture-gemini',GEMINI_MODEL:'gemini-fixture',
  };
  const handler = createWritingRubricHandler({fetcher,now:opts.clock ?? (()=>now),env:name=>name === 'WRITING_RUBRIC_PILOT_UNTIL' && opts.currentExpiry
    ? opts.currentExpiry() : name === 'WRITING_RUBRIC_QA_PROMPT_SHA256' && opts.currentPin
      ? opts.currentPin() : envValues[name]});
  const call = (payload:unknown=input()) => handler(new Request('http://localhost',{
    method:'POST',headers:{Authorization:'Bearer token'},body:JSON.stringify(payload),
  }));
  return {call,calls,providerCalls:()=>calls.filter(x=>x.includes('generativelanguage.googleapis.com')).length,
    quotaCalls:()=>calls.filter(x=>x.endsWith('/rpc/reserve_ai_writing_request')).length};
}
Deno.test('default, malformed, expired or long permit sends no requests', async()=>{
  for(const expiry of ['', '2026-12-24T04:00:00Z','2026-12-25T05:00:00Z','2026-02-30T05:00:00Z','2026-12-24T05:00:00+00:00']) {
    const f=fixture({expiry});
    assert((await f.call()).status===503); assert(f.calls.length===0);
  }
});
Deno.test('metadata availability sends neither essay nor provider call', async()=>{
  const f=fixture();
  const r=await f.call(availability());
  assert(r.status===200 && (await r.json()).output.available===true);
  assert(f.providerCalls()===0 && f.quotaCalls()===0 && f.calls.length===5);
});
Deno.test('missing/malformed mandatory prompt pin disables even metadata', async()=>{
  for(const pin of ['', 'x', 'A'.repeat(64), 'f'.repeat(64)]) {
    const f=fixture({pin});
    assert((await f.call(availability())).status===503);
    assert(f.calls.length===0);
  }
});
Deno.test('another Task 2, incorrect digest or changed source fails without reservation', async()=>{
  for(const metadata of [
    {...availability(),prompt_id:'task2_116'},
    {...availability(),prompt_sha256:'f'.repeat(64)},
    {...availability(),prompt_text:question}, // raw text is not metadata
  ]) {
    const f=fixture();
    assert((await f.call(metadata)).status===422);
    assert(!f.providerCalls()&&!f.quotaCalls());
  }
  const another=fixture();
  assert((await another.call({...input(),input:{...input().input,prompt_id:'task2_116'}})).status===422);
  assert(!another.providerCalls()&&!another.quotaCalls());
  const changed=fixture({prompt:{id,taskType:'task2',promptText:'Changed authoritative text',minWords:250}});
  assert((await changed.call(availability())).status===422);
  assert((await changed.call(input())).status===422);
  assert(!changed.providerCalls()&&!changed.quotaCalls());
});
Deno.test('source text withdrawal after reservation stops provider transfer', async()=>{
  const f=fixture({currentPrompt:phase=>({id,taskType:'task2',
    promptText:phase==='reserved'?'Changed authoritative text':question,minWords:250})});
  assert((await f.call()).status===422);
  assert(f.quotaCalls()===1&&!f.providerCalls());
});
Deno.test('prompt pin revocation after reservation stops provider transfer', async()=>{
  let currentPin: string | undefined = pin;
  const f=fixture({currentPin:()=>currentPin,gate:phase=>{
    if(phase==='reserved') currentPin='f'.repeat(64);
    return true;
  }});
  assert((await f.call()).status===503);
  assert(f.quotaCalls()===1&&!f.providerCalls());
});
Deno.test('non-audience or anonymous user cannot send data to provider',async()=>{
  for(const o of [{available:false},{user:{id:'qa',role:'authenticated',is_anonymous:true}}]) {
    const f=fixture(o);
    assert((await f.call()).status===403); assert(!f.providerCalls() && !f.quotaCalls());
  }
});
Deno.test('reject short, forged prompt, wrong task, absent consent before reservation',async()=>{
  const wrong=[{...input(),consent:''}, {...input(),input:{...input().input,essay_text:'short',word_count:1}},
    {...input(),input:{...input().input,prompt_text:'Other prompt'}}, {...input(),input:{...input().input,task_type:'task1'}},
    {...input(),input:{...input().input,word_count:1000}}, {...input(),input:{...input().input,extra:'file'}}];
  for(const payload of wrong) {
    const f=fixture();
    assert((await f.call(payload)).status===422);
    assert(!f.providerCalls()&&!f.quotaCalls());
  }
});
Deno.test('insufficient letter-containing words never reserve or send an essay', async()=>{
  const short = Array(62).fill(excerpt).join(' ') + ' English';
  const padded = short + ' ' + Array(20).fill('...').join(' ');
  const exact = short + ' learner ' + Array(20).fill('...').join(' ');
  for (const [text, options] of [
    [Array(260).fill('123 ...').join(' '), {}],
    [padded, {}],
    [exact, {prompt:{id,taskType:'task2',promptText:question,minWords:260,imageUrl:null}}],
  ] as [string,Options][]) {
    const f=fixture(options);
    const r=await f.call({...input(),input:{...input().input,essay_text:text,word_count:text.split(/\s+/u).length}});
    assert(r.status===422 && !f.providerCalls() && !f.quotaCalls(),
      `reject before reservation: status=${r.status}, provider=${f.providerCalls()}, quota=${f.quotaCalls()}`);
  }
});

Deno.test('250 letter-containing words accept existing whitespace wire count',async()=>{
  const text=Array(62).fill(excerpt).join(' ')+' English learner '+Array(20).fill('...').join(' ');
  const f=fixture();
  const r=await f.call({...input(),input:{...input().input,essay_text:text,word_count:270}});
  assert(r.status===200 && f.providerCalls()===1 && f.quotaCalls()===1);
});

Deno.test('incomplete course or image Task 1 fails before reservation',async()=>{
  for(const options of [{courseCount:2},{prompt:{id,taskType:'task1',promptText:question,minWords:150}},
    {prompt:{id,taskType:'task2',promptText:question,minWords:300}},
    {prompt:{id,taskType:'task2',promptText:question,minWords:250,imageUrl:'https://fixture.invalid/image'}}]) {
    const f=fixture(options);
    assert((await f.call()).status===422);
    assert(!f.providerCalls()&&!f.quotaCalls());
  }
});
Deno.test('atomic reservation denies duplicate/rate-limit/no consent before provider', async()=>{
  for(const status of [403,409,429,503]) {
    const f=fixture({reservation:status});
    assert((await f.call()).status===status);
    assert(f.quotaCalls()===1 && f.providerCalls()===0);
  }
});
Deno.test('one paper, exact server-bound response, four validated criteria',async()=>{
  const f=fixture(); const r=await f.call(); assert(r.status===200);
  const out=(await r.json()).output;
  assert(out.request_id==='a'.repeat(32)&&out.prompt_id===id&&out.rubric_version===version);
  assert(out.assessment_kind==='practice_estimate'&&out.criteria.length===4);
  assert(!Object.hasOwn(out,'overall_band'));
  assert(f.quotaCalls()===1&&f.providerCalls()===1);
});
Deno.test('invalid model evidence, wrong score, extra overall, truncated JSON: no score',async()=>{
  for(const model of [
    ()=>({...modelOutput(),overall_band:9}),
    ()=>{const o=modelOutput();o.criteria[0].evidence='Not in essay.';return o;},
    ()=>{const o=modelOutput();o.criteria[0].id='grammar';return o;},
    ()=>{const o=modelOutput();o.criteria[0].score=6.25;return o;},
    ()=>{const o=modelOutput();o.criteria[0].id=' task_response ';return o;},
    ()=>{const o=modelOutput();o.criteria[0].evidence='\n'+excerpt;return o;},
    ()=>{const o=modelOutput();o.line_corrections[0].original_sentence=excerpt+'\t';return o;},
    ()=>{const o=modelOutput();o.line_corrections[0].original_sentence='Fabricated sentence.';return o;},
  ]) {
    const f=fixture({model}); const r=await f.call(); assert(r.status===502);
    assert(!Object.hasOwn(await r.json(),'output')&&f.providerCalls()===1);
  }
  const f=fixture({candidateFinish:'MAX_TOKENS'});assert((await f.call()).status===502);
});
Deno.test('provider error or post-request revocation returns no result',async()=>{
  for(const opts of [{providerStatus:429},{afterAvailable:false}]) {
    const f=fixture(opts);const r=await f.call(); assert(r.status===(opts.providerStatus??403));
    assert(!Object.hasOwn(await r.json(),'output')&&f.providerCalls()===1);
  }
});

Deno.test('revocation after reservation stops before sending the essay', async () => {
  const f = fixture({gate: phase => phase !== 'reserved'});
  const response = await f.call();
  assert(response.status === 403, `expected 403, got ${response.status}, provider calls ${f.providerCalls()}`);
  assert(f.quotaCalls() === 1 && f.providerCalls() === 0);
  assert(!Object.hasOwn(await response.json(), 'output'));
});

for (const stage of ['initial', 'reserved', 'generated'] as const) {
  Deno.test(`permit expires while awaiting ${stage} eligibility RPC`, async () => {
    let clock = now;
    const f = fixture({
      clock: () => clock,
      gate: phase => {
        if (phase === stage) clock = Date.parse('2026-12-24T05:00:00Z');
        return true;
      },
    });
    const response = await f.call(stage === 'initial' ? availability() : input());
    assert(response.status === 503, `expired ${stage} returned ${response.status}, provider calls ${f.providerCalls()}`);
    assert(!Object.hasOwn(await response.json(), 'output'));
    assert(f.quotaCalls() === (stage === 'initial' ? 0 : 1));
    assert(f.providerCalls() === (stage === 'generated' ? 1 : 0));
  });
}

Deno.test('body size is measured in UTF-8 bytes before a reservation', async () => {
  const f = fixture();
  const r = await f.call({...input(), input:{...input().input, essay_text:'中'.repeat(22000)}});
  assert(r.status === 413 && !f.quotaCalls() && !f.providerCalls());
});

Deno.test('one consent and one reservation per attempt, no provider retry on failure', async () => {
  const f = fixture({providerStatus: 503});
  const r = await f.call();
  assert(r.status === 502 && !Object.hasOwn(await r.json(), 'output'));
  assert(f.providerCalls() === 1 && f.quotaCalls() === 1);
});

Deno.test('unreachable eligibility service after reservation fails closed', async () => {
  const f = fixture({gate: phase => {
    if (phase === 'reserved') throw new TypeError('fixture offline');
    return true;
  }});
  const response = await f.call();
  assert(response.status === 503 && f.quotaCalls() === 1 && !f.providerCalls());
  assert(!Object.hasOwn(await response.json(), 'output'));
});

// Configuration revocation and replacement must deny the in-flight request
// even when the original permit's timestamp remains in the future.
for (const stage of ['initial', 'reserved', 'generated'] as const) {
  Deno.test(`permit revoked or replaced while awaiting ${stage} eligibility RPC`, async () => {
    for (const changedExpiry of [undefined, '', '2026-12-24T04:30:00Z', '2026-12-24T06:00:00Z']) {
      let currentExpiry: string | undefined = '2026-12-24T05:00:00Z';
      const f = fixture({
        currentExpiry: () => currentExpiry,
        gate: phase => {
          if (phase === stage) currentExpiry = changedExpiry;
          return true;
        },
      });
      const response = await f.call(stage === 'initial' ? availability() : input());
      assert(response.status === 503, `changed permit at ${stage} returned ${response.status}`);
      const body = await response.json();
      assert(body.error === 'pilot_disabled' && !Object.hasOwn(body, 'output'));
      assert(f.quotaCalls() === (stage === 'initial' ? 0 : 1));
      assert(f.providerCalls() === (stage === 'generated' ? 1 : 0));
    }
  });
}
