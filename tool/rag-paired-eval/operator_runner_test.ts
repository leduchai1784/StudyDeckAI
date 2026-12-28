import { createFixedOperator } from './operator_runner.ts';
function assert(ok:unknown,label='operator_contract'){if(!ok)throw new Error(label);}
const keys:Record<string,string>={API_TUTOR:'test-fixture-deep-key',GEMINI_API_KEY:'test-fixture-gemini-key'};
const env=(name:string)=>keys[name];
function mock({errors=false,abortAfterFirst}: {errors?:boolean;abortAfterFirst?:AbortController}={}){
  const calls={deepseek:0,gemini:0};
  const fetcher:typeof fetch=async(input,init)=>{
    if(!init)throw new Error('missing_request_init');
    const url=String(input),headers=new Headers(init.headers);
    assert(init?.method==='POST'&&init.redirect==='error'&&init.signal instanceof AbortSignal);
    const deep=url==='https://api.deepseek.com/chat/completions';
    if(deep){
      calls.deepseek++;
      assert(headers.get('Authorization')==='Bearer test-fixture-deep-key'&&!headers.has('x-goog-api-key'));
    }else{
      calls.gemini++;
      assert(url==='https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent');
      assert(headers.get('x-goog-api-key')==='test-fixture-gemini-key'&&!headers.has('Authorization'));
    }
    const body=JSON.parse(String(init.body));
    assert(!String(init.body).includes('test-fixture-deep-key')&&!String(init.body).includes('test-fixture-gemini-key'));
    const content=JSON.parse(deep?body.messages[1].content:body.contents[0].parts[0].text);
    assert(!JSON.stringify(content).includes('fixture-private-marker')&&content.sections.length===2);
    if(abortAfterFirst)abortAfterFirst.abort();
    if(errors)return new Response('private-response-fixture',{status:503});
    let indexes:number[];
    switch(content.question){
      case 'Compare Present Perfect and Past Simple.':
      case 'Compare borrow and lend.': indexes=[1,2];break;
      case 'When do I use Past Simple?':
      case 'When do I use a and an?':
      case 'When do I use borrow?': indexes=[1];break;
      case 'When do I use Present Perfect?':
      case 'When do I use the?':
      case 'When do I use lend?': indexes=[2];break;
      default:throw new Error('unexpected_canonical');
    }
    const text=JSON.stringify({source_id:content.source_id,sections:indexes});
    return deep?Response.json({choices:[{finish_reason:'stop',message:{content:text}}]}):
      Response.json({candidates:[{finishReason:'STOP',content:{parts:[{text}]}}]});
  };
  return {fetcher,calls};
}
Deno.test('default and explicit dry-run have no environment reads or fetch; invalid args fail closed',async()=>{
  let reads=0,calls=0;
  const run=createFixedOperator({env:()=>{reads++;throw new Error('private');},
    fetcher:async()=>{calls++;throw new Error('private');}});
  for(const args of [[],['--dry-run']]){
    const r=await run(args);
    assert(r.status==='dry_run');
    if(r.status==='dry_run'){
      assert(r.providerCallsMade===0&&r.maxTotalRequests===18&&r.maxRequestsPerProvider===9);
      assert(r.fixtureCaseCount===13&&r.answerableCases===9&&r.abstentionCases===4);
    }
  }
  for(const args of [['--run-fixed-once','--repetitions=20'],['--anything'],['--dry-run','secret-arg']]){
    const r=await run(args);
    assert(r.status==='error'&&r.code==='invalid_mode');
    assert(!JSON.stringify(r).includes('secret-arg'));
  }
  assert(reads===0&&calls===0);
});
Deno.test('exact one invocation with fixed paired scope and provider credential isolation',async()=>{
  const m=mock();
  const read:string[]=[];
  const run=createFixedOperator({env:name=>{read.push(name);return env(name);},fetcher:m.fetcher});
  const result=await run(['--run-fixed-once']);
  assert(result.status==='completed');
  if(result.status==='completed'){
    assert(result.measurementMode==='authorized_provider'&&result.repetitions===1);
    assert(result.httpFetchAttempts.deepseek===9&&result.httpFetchAttempts.gemini===9&&result.httpFetchAttempts.total===18);
    assert(result.metrics.deepseek.exactSourceQuotes===9&&result.metrics.gemini.exactSourceQuotes===9);
    assert(result.metrics.deepseek.correctAbstentions===4&&result.metrics.gemini.correctAbstentions===4);
    assert(Object.keys(result).sort().join(',')==='corpusNoteCount,corpusSha256,fixtureCaseCount,fixtureSha256,httpFetchAttempts,latencyScope,measurementMode,metrics,modelsRequested,providerBuildIdsVerified,repetitions,schemaVersion,status');
  }
  assert(read.sort().join(',')==='API_TUTOR,GEMINI_API_KEY,GEMINI_MODEL');
  const str=JSON.stringify(result);
  for(const forbidden of ['test-fixture-deep-key','test-fixture-gemini-key','fixture-private-marker','private-response-fixture','"trials":[','"caseId"','When do I use','Past Simple describes'])assert(!str.includes(forbidden),forbidden);
  const second=await run(['--run-fixed-once']);
  assert(second.status==='error'&&second.code==='already_used');
  assert(m.calls.deepseek===9&&m.calls.gemini===9);
});
Deno.test('HTTP errors still consume exactly bounded attempts; never retry or leak raw body',async()=>{
  const m=mock({errors:true});
  const r=await createFixedOperator({env,fetcher:m.fetcher})(['--run-fixed-once']);
  assert(r.status==='completed');
  if(r.status==='completed'){
    assert(r.httpFetchAttempts.total===18&&r.metrics.deepseek.providerHttpErrors===9&&r.metrics.gemini.providerHttpErrors===9);
    assert(r.metrics.deepseek.exactSourceQuotes===0&&r.metrics.gemini.exactSourceQuotes===0);
  }
  assert(!JSON.stringify(r).includes('private-response-fixture'));
});
Deno.test('missing/unsafe configuration or env throw returns safe error and no request',async()=>{
  for(const config of [()=>undefined,(name:string)=>name==='GEMINI_MODEL'?'../other':env(name),
    (name:string)=>name==='API_TUTOR'?'bad\r\nkey':env(name),()=>{throw new Error('secret-config-error');}]){
    const m=mock();
    const r=await createFixedOperator({env:config,fetcher:m.fetcher})(['--run-fixed-once']);
    assert(r.status==='error'&&r.code==='invalid_configuration');
    assert(m.calls.deepseek===0&&m.calls.gemini===0&&!JSON.stringify(r).includes('secret-config-error'));
  }
});
Deno.test('preabort never reads credentials; midabort prevents another HTTP attempt',async()=>{
  const m=mock();
  const run=createFixedOperator({env:()=>{throw new Error('not allowed');},fetcher:m.fetcher,signal:AbortSignal.abort()});
  const before=await run(['--run-fixed-once']);
  assert(before.status==='error'&&before.code==='aborted_before_run'&&m.calls.deepseek===0&&m.calls.gemini===0);
  const abort=new AbortController();
  const mid=mock({abortAfterFirst:abort,errors:true});
  const result=await createFixedOperator({env,fetcher:mid.fetcher,signal:abort.signal})(['--run-fixed-once']);
  assert(result.status==='aborted');
  if(result.status==='aborted')assert(result.httpFetchAttempts.total===1);
  assert(mid.calls.deepseek+mid.calls.gemini===1);
});
