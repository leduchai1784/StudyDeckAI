import { evaluatePairedRag, pairedFixtureIdentity, type EvaluationTransport } from './paired_runner.ts';
import schema from './report.v1.schema.json' with {type:'json'};
import { tutorCorpusSnapshot } from '../rag-qa-isolated/functions/ai-gateway-rag-qa/tutor_rag.ts';

function assert(ok:unknown,label='contract'){if(!ok)throw new Error(label);}
const canonical:Record<string,number[]> = {
  'Compare Present Perfect and Past Simple.':[1,2],
  'When do I use Past Simple?':[1],
  'When do I use Present Perfect?':[2],
  'When do I use a and an?':[1],
  'When do I use the?':[2],
  'Compare borrow and lend.':[1,2],
  'When do I use borrow?':[1],
  'When do I use lend?':[2],
};
function mocks(faults=false){
  const prompts={deepseek:[] as string[],gemini:[] as string[]};
  let tick=0;
  let n=0;
  const transport:EvaluationTransport=async req=>{
    const body=req.body as any;
    assert(!('headers' in req)&&!JSON.stringify(body).includes('inert-evaluation-transport'));
    const system=req.provider==='deepseek'?body.messages[0].content:body.systemInstruction.parts[0].text;
    const user=req.provider==='deepseek'?body.messages[1].content:body.contents[0].parts[0].text;
    assert(!user.includes('fixture-private-marker')&&req.signal instanceof AbortSignal);
    prompts[req.provider].push(JSON.stringify({system,user}));
    const question=JSON.parse(user);
    const expected=canonical[question.question];
    assert(!!expected&&question.sections.length===2);
    n++;
    tick+=req.provider==='deepseek'?10:20; // Deliberate MOCK clock, not provider latency.
    const choice={source_id:question.source_id,sections:[...expected].reverse()};
    if(faults&&req.provider==='gemini'){
      if(question.question==='When do I use Past Simple?')choice.sections=[2];
      if(question.question==='When do I use a and an?')choice.source_id='wrong-source';
      if(question.question==='When do I use borrow?')return new Response('private error', {status:503});
      if(question.question==='When do I use lend?')return Response.json({candidates:[{finishReason:'MAX_TOKENS',content:{parts:[{text:'bad'}]}}]});
    }
    const text=JSON.stringify(choice);
    return req.provider==='deepseek'
      ?Response.json({choices:[{finish_reason:'stop',message:{content:text}}]})
      :Response.json({candidates:[{finishReason:'STOP',content:{parts:[{text}]}}]});
  };
  return {transports:{deepseek:transport,gemini:transport},now:()=>tick,prompts,count:()=>n};
}

Deno.test('paired fixed corpus: identical prompt/source, raw selection and line-by-line actual release',async()=>{
  const m=mocks();
  const report=await evaluatePairedRag(m);
  assert(report.measurementMode==='mock'&&report.fixtureCaseCount===13&&report.corpusNoteCount===3);
  assert(/^[a-f0-9]{64}$/.test(report.fixtureSha256)&&/^[a-f0-9]{64}$/.test(report.corpusSha256));
  assert(m.count()===18&&JSON.stringify(m.prompts.deepseek)===JSON.stringify(m.prompts.gemini));
  for(const metrics of Object.values(report.metrics)){
    assert(metrics.trials===13&&metrics.answerable===9&&metrics.abstentionCases===4);
    assert(metrics.retrievalCorrect===13&&metrics.rawExactSelections===9&&metrics.exactSourceQuotes===9);
    assert(metrics.expectedSections===12&&metrics.selectedSections===12&&metrics.supportedSections===12);
    assert(metrics.supportedSectionPrecision===1&&metrics.supportedSectionRecall===1&&metrics.exactQuoteCoverage===1);
    assert(metrics.correctAbstentions===4&&metrics.abstentionRate===1&&metrics.negativeProviderCalls===0);
    assert(metrics.unexpectedOutput===0&&metrics.latencySamples===9);
  }
  assert(report.metrics.deepseek.latencyP50Ms===10&&report.metrics.deepseek.latencyP95Ms===10);
  assert(report.metrics.gemini.latencyP50Ms===20&&report.metrics.gemini.latencyP95Ms===20);
  assert(report.providerBuildIdsVerified===false);
  console.log('MOCK harness validation only:',JSON.stringify({fixture:report.fixtureSha256,corpus:report.corpusSha256,cases:report.fixtureCaseCount,notes:report.corpusNoteCount}));
});

Deno.test('controlled bad provider response reduces supported coverage and retains related-only fallback',async()=>{
  const report=await evaluatePairedRag(mocks(true));
  const g=report.metrics.gemini;
  assert(g.rawExactSelections===5&&g.exactSourceQuotes===5&&g.exactQuoteCoverage===.556);
  assert(g.expectedSections===12&&g.selectedSections===10&&g.supportedSections===8);
  assert(g.supportedSectionPrecision===.8&&g.supportedSectionRecall===.667);
  assert(g.answerableFallback===4&&g.providerHttpErrors===1&&g.invalidProviderResponses===1);
  assert(g.correctAbstentions===4&&g.negativeProviderCalls===0&&g.unexpectedOutput===0);
  assert(report.metrics.deepseek.exactSourceQuotes===9);
  assert(!JSON.stringify(report).includes('wrong-source')&&!JSON.stringify(report).includes('private error'));
});

Deno.test('empty, invalid and transport failures are distinct; no raw content or credential fields',async()=>{
  const deepseek:EvaluationTransport=async()=>{throw new Error('fixture-secret');};
  const gemini:EvaluationTransport=async()=>Response.json({candidates:[{finishReason:'STOP',content:{parts:[{text:JSON.stringify({source_id:'wrong',sections:[]})}]}}]});
  const report=await evaluatePairedRag({transports:{deepseek,gemini}});
  assert(report.metrics.deepseek.providerTransportErrors===9&&report.metrics.deepseek.selectedSections===0);
  assert(report.metrics.gemini.providerHttpErrors===0&&report.metrics.gemini.rawExactSelections===0);
  for(const m of Object.values(report.metrics)){
    assert(m.supportedSectionPrecision===null&&m.supportedSectionRecall===0&&m.exactSourceQuotes===0);
    assert(m.correctAbstentions===4&&m.answerableFallback===9);
  }
  const serialized=JSON.stringify(report);
  for(const forbidden of ['fixture-secret','inert-evaluation-transport','Past Simple describes','fixture-private-marker','wrong','Authorization'])assert(!serialized.includes(forbidden),forbidden);
});

Deno.test('provider mode blocked by default and invalid options cannot execute transport',async()=>{
  const m=mocks();
  for(const options of [{mode:'authorized_provider' as const},{repetitions:0},{repetitions:21},{geminiModel:'../other'}]){
    let raised=false;try{await evaluatePairedRag({...m,...options});}catch{raised=true;}
    assert(raised);
  }
  assert(m.count()===0);
});

Deno.test('latency uses nearest-rank p50/p95 over calls, no latency samples for abstentions',async()=>{
  let tick=0;const counters={deepseek:0,gemini:0};
  const transport:EvaluationTransport=async req=>{
    counters[req.provider]++;
    tick+=counters[req.provider];
    return new Response(null,{status:503});
  };
  const r=await evaluatePairedRag({transports:{deepseek:transport,gemini:transport},now:()=>tick});
  for(const m of Object.values(r.metrics)){
    assert(m.latencySamples===9&&m.latencyP50Ms===5&&m.latencyP95Ms===9);
    assert(m.providerHttpErrors===9&&m.correctAbstentions===4);
  }
  assert(r.trials.deepseek.filter(t=>!t.answerable).every(t=>t.latencyMs===null));
});

Deno.test('two repetitions remain paired, aggregate denominator counts and frozen hashes stable',async()=>{
  const first=await evaluatePairedRag(mocks());
  const repeat=await evaluatePairedRag({...mocks(),repetitions:2});
  assert(first.fixtureSha256===repeat.fixtureSha256&&first.corpusSha256===repeat.corpusSha256);
  for(const m of Object.values(repeat.metrics)){
    assert(m.trials===26&&m.answerable===18&&m.expectedSections===24&&m.providerCalls===18&&m.correctAbstentions===8);
  }
});

function validate(value:any,rule:any,root:any){
  if(rule.$ref)return validate(value,root.$defs[rule.$ref.split('/').pop()],root);
  if(rule.enum)assert(rule.enum.includes(value),'enum');
  if(rule.const!==undefined)assert(rule.const===value,'const');
  if(Array.isArray(rule.type)){assert(rule.type.some((t:string)=>t==='null'?value===null:typeof value===t),'nullable');}
  else if(rule.type==='object'){
    assert(value&&typeof value==='object'&&!Array.isArray(value),'object');
    for(const name of rule.required)assert(Object.hasOwn(value,name),'required '+name);
    for(const [name,v] of Object.entries(value)){
      assert(Object.hasOwn(rule.properties,name),'extra '+name);validate(v,rule.properties[name],root);
    }
  }else if(rule.type==='array'){assert(Array.isArray(value),'array');for(const item of value)validate(item,rule.items,root);}
  else if(rule.type==='integer')assert(Number.isSafeInteger(value),'int');
  else if(rule.type)assert(typeof value===rule.type,rule.type);
  if(rule.pattern)assert(new RegExp(rule.pattern).test(value),'pattern');
  if(value!==null&&rule.minimum!==undefined)assert(value>=rule.minimum,'min');
  if(value!==null&&rule.maximum!==undefined)assert(value<=rule.maximum,'max');
}
Deno.test('sanitized report matches closed v1 schema; extra raw payload field rejected',async()=>{
  const r=await evaluatePairedRag(mocks(true));
  validate(r,schema,schema);
  let caught=false;try{validate({...r,rawPrompt:'private'},schema,schema);}catch{caught=true;}
  assert(caught);
});

Deno.test('paired identity covers the complete frozen V1 corpus, not only fixture hits', async () => {
  const snapshot=tutorCorpusSnapshot('v1').sort((a,b)=>a.id.localeCompare(b.id));
  assert(JSON.stringify(snapshot.map(({id,revision})=>({id,revision})))===JSON.stringify([
    {id:'sd-grammar-articles-01',revision:1},
    {id:'sd-grammar-tense-01',revision:1},
    {id:'sd-vocab-contrast-01',revision:1},
  ]));
  const bytes=new TextEncoder().encode(JSON.stringify(snapshot));
  const hash=[...new Uint8Array(await crypto.subtle.digest('SHA-256',bytes))]
    .map(v=>v.toString(16).padStart(2,'0')).join('');
  const identity=await pairedFixtureIdentity();
  // Preserve the current approved V1 operator's exact identity. Runtime V2
  // additions have a separate complete manifest and cannot alter this run.
  assert(identity.corpusNoteCount===snapshot.length);
  assert(tutorCorpusSnapshot().length===7);
  assert(identity.corpusSha256===hash);
  assert(hash==='c7b3b50bd9910f7cf6cfe649d991822b67097dba00cd0726d6d29effe8858951');
  snapshot[0].sections.pop();
  const reread=await pairedFixtureIdentity();
  assert(reread.corpusNoteCount===identity.corpusNoteCount&&
    reread.corpusSha256===identity.corpusSha256);
});

Deno.test('Gemini wire bridge rejects malformed ignored parts instead of inflating exact coverage',async()=>{
  const m=mocks();
  let index=0;
  const gemini:EvaluationTransport=async req=>{
    const user=(req.body as any).contents[0].parts[0].text;
    const q=JSON.parse(user);
    const text=JSON.stringify({source_id:q.source_id,sections:canonical[q.question]});
    const cases=[
      [null,{text}],
      [42,{text}],
      [{thought:true,functionCall:{name:'unexpected-tool'}},{text}],
      [{thought:true,text:42},{text}],
      [{thought:true},{text}],
      [{thought:true,text:'synthetic-thought-marker',thoughtSignature:42},{text}],
      [{thought:'true',text:'synthetic-thought-marker'},{text}],
      [{text},{text:'synthetic-extra-marker'}],
      [{text,thoughtSignature:42}],
    ];
    return Response.json({candidates:[{finishReason:'STOP',content:{parts:cases[index++]}}]});
  };
  const r=await evaluatePairedRag({transports:{deepseek:m.transports.deepseek,gemini}});
  const g=r.metrics.gemini;
  assert(index===9&&g.providerCalls===9);
  assert(g.invalidProviderResponses===9,'Malformed part must mark whole response invalid');
  assert(g.rawExactSelections===0&&g.exactSourceQuotes===0&&g.selectedSections===0&&g.supportedSections===0);
  assert(g.answerableFallback===9&&g.correctAbstentions===4&&g.negativeProviderCalls===0&&g.unexpectedOutput===0);
  assert(r.metrics.deepseek.exactSourceQuotes===9);
  assert(!JSON.stringify(r).includes('synthetic-thought-marker')&&!JSON.stringify(r).includes('synthetic-extra-marker'));
});

Deno.test('Gemini valid textual thoughts and optional signatures do not change selection metrics',async()=>{
  const m=mocks();
  const gemini:EvaluationTransport=async req=>{
    const q=JSON.parse((req.body as any).contents[0].parts[0].text);
    const text=JSON.stringify({source_id:q.source_id,sections:canonical[q.question]});
    return Response.json({candidates:[{finishReason:'STOP',content:{parts:[
      {thought:true,text:'synthetic-thought-marker'},
      {thought:true,thoughtSignature:'opaque-test-signature'},
      {text,thought:false,thoughtSignature:'opaque-final-signature',partMetadata:{label:'synthetic-metadata-marker'}},
    ]}}]});
  };
  const r=await evaluatePairedRag({transports:{deepseek:m.transports.deepseek,gemini}});
  const g=r.metrics.gemini;
  assert(g.invalidProviderResponses===0&&g.rawExactSelections===9&&g.exactSourceQuotes===9);
  assert(g.selectedSections===12&&g.supportedSections===12&&g.correctAbstentions===4);
  assert(!JSON.stringify(r).includes('opaque-test-signature')&&!JSON.stringify(r).includes('synthetic-thought-marker')&&!JSON.stringify(r).includes('synthetic-metadata-marker'));
});
