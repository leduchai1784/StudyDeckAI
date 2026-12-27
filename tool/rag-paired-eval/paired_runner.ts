// Paired evaluation of fixed source-selection pilot, not a production endpoint.
// Injected transports own any authorized credentials externally. The harness
// does not read env, call fetch itself, add secrets to messages, or log raw data.
import fixture from './fixed_cases.synthetic.json' with {type:'json'};
import { deepSeekExtract } from '../rag-qa-isolated/functions/ai-gateway-rag-qa/tutor_deepseek.ts';
import { missingTutorEvidence, retrieveTutorNote, tutorExtract, tutorCorpusSnapshot } from '../rag-qa-isolated/functions/ai-gateway-rag-qa/tutor_rag.ts';

type Case = typeof fixture.cases[number];
type Provider = 'deepseek' | 'gemini';
type JsonMap = Record<string, unknown>;
const record = (v: unknown): v is JsonMap => !!v && typeof v === 'object' && !Array.isArray(v);
type ProviderStatus = 'not_called' | 'http_error' | 'transport_error' | 'invalid_response' | 'selection';
export type EvaluationTransport = (request: Readonly<{
  provider: Provider; url: string; body: JsonMap; signal: AbortSignal;
}>) => Promise<Response>;
type Trial = {
  caseId: string; answerable: boolean; expectedSections: number; retrievalCorrect: boolean;
  providerCalled: boolean; providerStatus: ProviderStatus; latencyMs: number | null;
  selectedSections: number; supportedSections: number; rawExact: boolean;
  final: 'exact_quote' | 'related_only' | 'missing_evidence' | 'unexpected';
  correctAbstention: boolean;
};
const providers: Provider[] = ['deepseek','gemini'];
const round = (v: number) => Math.round(v * 1000) / 1000;
const ratio = (n: number, d: number) => d ? round(n/d) : null;
const percentile = (values: number[], p: number) => {
  if (!values.length) return null;
  const sorted = [...values].sort((a,b)=>a-b);
  return round(sorted[Math.ceil(p*sorted.length)-1]);
};
async function digest(value: unknown) {
  const bytes = new TextEncoder().encode(JSON.stringify(value));
  const sha = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
  return [...sha].map(v=>v.toString(16).padStart(2,'0')).join('');
}
async function readJson(body: ReadableStream<Uint8Array> | null, limit: number, signal: AbortSignal) {
  if (!body) throw new Error('missing_body');
  const reader=body.getReader();
  const cancel=()=>{void reader.cancel().catch(()=>{});};
  signal.addEventListener('abort',cancel,{once:true});
  let size=0, text='';
  const decoder=new TextDecoder('utf-8',{fatal:true});
  try {
    while(true) {
      if(signal.aborted) throw new Error('aborted');
      const part=await reader.read();
      if(signal.aborted) throw new Error('aborted');
      if(part.done) break;
      size+=part.value.length;
      if(size>limit){cancel();throw new Error('oversized');}
      text+=decoder.decode(part.value,{stream:true});
    }
    return JSON.parse(text+decoder.decode());
  } finally {signal.removeEventListener('abort',cancel);reader.releaseLock();}
}

// Translate ONLY the provider wire shape, not prompt/answer truth. Both providers
// receive exactly the same system text and canonical source/question content.
// The existing deepSeekExtract performs the final source/section release check.
function geminiBody(deep: JsonMap) {
  if (!Array.isArray(deep.messages) || deep.messages.length!==2 ||
    !record(deep.messages[0]) || !record(deep.messages[1]) ||
    typeof deep.messages[0].content!=='string' || typeof deep.messages[1].content!=='string')
    throw new Error('request_contract');
  return {
    systemInstruction:{parts:[{text:deep.messages[0].content}]},
    contents:[{role:'user',parts:[{text:deep.messages[1].content}]}],
    generationConfig:{maxOutputTokens:128,responseMimeType:'application/json'},
  };
}
function geminiToDeep(raw: unknown): unknown {
  if (!record(raw) || !Array.isArray(raw.candidates) || raw.candidates.length!==1) return {};
  const c=raw.candidates[0];
  if (!record(c) || c.finishReason!=='STOP' || !record(c.content) || !Array.isArray(c.content.parts)) return {};
  // Validate every Part before ignoring thought metadata. Filtering malformed
  // or non-text parts could otherwise turn a corrupt response into an exact
  // selection, biasing both the raw score and the final quote metric.
  let answerText: string | undefined;
  for (const p of c.content.parts) {
    if (!record(p) ||
        Object.keys(p).some(k=>!['text','thought','thoughtSignature','partMetadata'].includes(k)) ||
        ('thought' in p && typeof p.thought!=='boolean') ||
        ('thoughtSignature' in p && typeof p.thoughtSignature!=='string') ||
        ('partMetadata' in p && !record(p.partMetadata)) ||
        ('text' in p && typeof p.text!=='string')) return {};
    if (p.thought===true) {
      // Textual thoughts may have an opaque signature, or a signature alone.
      // Neither is answer data and neither crosses the normalization bridge.
      if (typeof p.text!=='string' && !(typeof p.thoughtSignature==='string' && p.thoughtSignature.length>0)) return {};
      continue;
    }
    if (typeof p.text!=='string' || answerText!==undefined) return {};
    answerText=p.text;
  }
  if (answerText===undefined) return {};
  return {choices:[{finish_reason:'stop',message:{content:answerText}}]};
}
function observeSelection(raw: unknown, test: Case, noteSectionCount: number) {
  if(!record(raw)||!Array.isArray(raw.choices)||raw.choices.length!==1) return undefined;
  const c=raw.choices[0];
  if(!record(c)||c.finish_reason!=='stop'||!record(c.message)||
    typeof c.message.content!=='string'||c.message.content.length>512) return undefined;
  let answer:unknown;
  try{answer=JSON.parse(c.message.content);}catch{return undefined;}
  if(!record(answer)||Object.keys(answer).length!==2||typeof answer.source_id!=='string'||
    !Array.isArray(answer.sections)||answer.sections.length>noteSectionCount||
    new Set(answer.sections).size!==answer.sections.length||
    !answer.sections.every(n=>typeof n==='number'&&Number.isInteger(n)&&n>=1&&n<=noteSectionCount)) return undefined;
  const sections=(answer.sections as number[]).sort((a,b)=>a-b);
  const matching=answer.source_id===test.source;
  const supported=matching?sections.filter(n=>test.sections.includes(n)).length:0;
  return {selectedSections:sections.length,supportedSections:supported,
    rawExact:matching&&sections.length===test.sections.length&&supported===sections.length};
}
async function trial(test:Case, provider:Provider, transport:EvaluationTransport, geminiModel:string, now:()=>number):Promise<Trial>{
  const note=retrieveTutorNote(test.question, 'v1');
  let providerCalled=false, providerStatus:ProviderStatus='not_called', latencyMs:number|null=null;
  let selectedSections=0,supportedSections=0,rawExact=false;
  const answerable=test.kind==='answerable';
  const result=note?await deepSeekExtract({
    key:'inert-evaluation-transport',question:test.question,note,signal:AbortSignal.timeout(25000),json:readJson,
    // Adapter's inert authorization header NEVER crosses this bridge.
    fetcher:async(input,init)=>{
      providerCalled=true;
      const start=now();
      try{
        if(String(input)!=='https://api.deepseek.com/chat/completions'||init?.method!=='POST'||!init.signal)
          throw new Error('request_contract');
        const deep=JSON.parse(String(init.body));
        const body=provider==='deepseek'?deep:geminiBody(deep);
        const response=await transport({
          provider,url:provider==='deepseek'?String(input):`https://generativelanguage.googleapis.com/v1beta/models/${geminiModel}:generateContent`,
          body,signal:init.signal,
        });
        if(!response.ok){providerStatus='http_error';await response.body?.cancel();return new Response(null,{status:502});}
        let raw:unknown;
        try{raw=await readJson(response.body,16384,init.signal);}
        catch{providerStatus='invalid_response';return new Response(null,{status:502});}
        const normalized=provider==='gemini'?geminiToDeep(raw):raw;
        const observed=observeSelection(normalized,test,note.sections.length);
        if(observed){
          providerStatus='selection';selectedSections=observed.selectedSections;
          supportedSections=observed.supportedSections;rawExact=observed.rawExact;
        }else providerStatus='invalid_response';
        // Only this in-memory normalized provider shape feeds the existing gate.
        return Response.json(normalized);
      }catch{providerStatus='transport_error';return new Response(null,{status:502});}
      finally{latencyMs=round(Math.max(0,now()-start));}
    },
  }):undefined;
  const output=result??(note?tutorExtract(note):missingTutorEvidence('v1'));
  let final:Trial['final']='unexpected';
  if(result&&note&&test.source===note.id&&answerable){
    const expected=test.sections.map(s=>note.sections[s-1]).join('\n\n');
    if(output.grounding==='reference_used'&&output.citations.length===1&&
      output.citations[0].id===note.id&&output.citations[0].revision===note.revision&&
      output.citations[0].excerpt===expected&&output.text==='Trích nguyên văn từ học liệu StudyDeck:\n\n'+expected) final='exact_quote';
  }else if(!result&&note&&JSON.stringify(output)===JSON.stringify(tutorExtract(note))) final='related_only';
  else if(!result&&!note&&JSON.stringify(output)===JSON.stringify(missingTutorEvidence('v1'))) final='missing_evidence';
  const correctAbstention=!answerable&&!providerCalled&&
    (test.kind==='abstain_missing'?final==='missing_evidence':final==='related_only');
  return {caseId:test.id,answerable,expectedSections:test.sections.length,retrievalCorrect:(note?.id??null)===test.source,
    providerCalled,providerStatus,latencyMs,selectedSections,supportedSections,rawExact,final,correctAbstention};
}
function summarize(trials:Trial[]){
  const positives=trials.filter(t=>t.answerable), negatives=trials.filter(t=>!t.answerable);
  const selected=positives.reduce((a,t)=>a+t.selectedSections,0);
  const supported=positives.reduce((a,t)=>a+t.supportedSections,0);
  const expected=positives.reduce((a,t)=>a+t.expectedSections,0);
  const latencies=trials.flatMap(t=>t.latencyMs===null?[]:[t.latencyMs]);
  const exact=positives.filter(t=>t.final==='exact_quote').length;
  return {
    trials:trials.length,answerable:positives.length,abstentionCases:negatives.length,
    providerCalls:trials.filter(t=>t.providerCalled).length,
    retrievalCorrect:trials.filter(t=>t.retrievalCorrect).length,
    rawExactSelections:positives.filter(t=>t.rawExact).length,
    expectedSections:expected,selectedSections:selected,supportedSections:supported,
    supportedSectionPrecision:ratio(supported,selected),
    supportedSectionRecall:ratio(supported,expected),
    exactSourceQuotes:exact,exactQuoteCoverage:ratio(exact,positives.length),
    answerableFallback:positives.filter(t=>t.final==='related_only'||t.final==='missing_evidence').length,
    correctAbstentions:negatives.filter(t=>t.correctAbstention).length,
    abstentionRate:ratio(negatives.filter(t=>t.correctAbstention).length,negatives.length),
    negativeProviderCalls:negatives.filter(t=>t.providerCalled).length,
    unexpectedOutput:trials.filter(t=>t.final==='unexpected').length,
    providerHttpErrors:trials.filter(t=>t.providerStatus==='http_error').length,
    providerTransportErrors:trials.filter(t=>t.providerStatus==='transport_error').length,
    invalidProviderResponses:trials.filter(t=>t.providerStatus==='invalid_response').length,
    latencySamples:latencies.length,latencyP50Ms:percentile(latencies,.5),latencyP95Ms:percentile(latencies,.95),
  };
}
export async function pairedFixtureIdentity() {
  // Historical three-source V1 provider comparison remains frozen. The
  // separately versioned V2 runtime manifest covers all seven notes.
  const corpus=tutorCorpusSnapshot('v1').sort((a,b)=>a.id.localeCompare(b.id));
  return {
    fixtureSha256:await digest(fixture),corpusSha256:await digest(corpus),
    fixtureCaseCount:fixture.cases.length,corpusNoteCount:corpus.length,
  };
}
export async function evaluatePairedRag({transports,mode='mock',permitProviderCalls=false,
  geminiModel='gemini-3.5-flash-lite', repetitions=1,now=()=>performance.now()}:{
  transports:Record<Provider,EvaluationTransport>;mode?:'mock'|'authorized_provider';
  permitProviderCalls?:boolean;geminiModel?:string;repetitions?:number;now?:()=>number;
}){
  if(mode!=='mock'&&mode!=='authorized_provider')throw new Error('invalid_evaluation_options');
  if(mode==='authorized_provider'&&permitProviderCalls!==true)throw new Error('provider_calls_not_authorized');
  if(!Number.isInteger(repetitions)||repetitions<1||repetitions>20||
    !/^gemini-[a-z0-9.-]{1,64}$/.test(geminiModel))throw new Error('invalid_evaluation_options');
  const rows:Record<Provider,Trial[]>={deepseek:[],gemini:[]};
  // Alternate provider order per case/repetition to reduce sequencing bias.
  for(let turn=0;turn<repetitions;turn++){
    for(const [index,test] of fixture.cases.entries()){
      const pair=(turn+index)%2===0?providers:[...providers].reverse();
      for(const provider of pair)rows[provider].push(await trial(test,provider,transports[provider],geminiModel,now));
    }
  }
  return {
    schemaVersion:'rag-paired-report.v1',measurementMode:mode,
    ...await pairedFixtureIdentity(),repetitions,
    modelsRequested:{deepseek:'deepseek-flash',gemini:geminiModel},providerBuildIdsVerified:false,
    latencyScope:'transport_and_bounded_response_read_ms',
    metrics:{deepseek:summarize(rows.deepseek),gemini:summarize(rows.gemini)},trials:rows,
  };
}
