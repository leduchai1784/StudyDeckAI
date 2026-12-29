import {
  createSharedCatalogRetriever, sha256Utf8, vocabularyPayloadSha256,
  type ApprovedSharedChunk, type CurrentSharedChunk, type SharedCatalogCitationRef,
} from "./shared_catalog_rag.ts";
import {
  createSharedGroundedSynthesis, REQUESTED_SHARED_SYNTHESIS_MODEL as MODEL,
  type SharedProviderAuthorizationRequest, type SharedSelectionRequest,
} from "./shared_catalog_rag_synthesis.ts";

function eq(a:unknown,b:unknown) {
  if(JSON.stringify(a)!==JSON.stringify(b)) throw Error("Expected "+JSON.stringify(b)+" got "+JSON.stringify(a));
}
const row0:CurrentSharedChunk={
 namespace:"studydeck.catalog.v1.cefr",courseId:"a2000000-0000-4000-8000-000000000001",
 lessonId:"a3000000-0000-4000-8000-000000000001",vocabularyId:"a4000000-0000-4000-8000-000000000001",
 sourceId:"test-only",sourceRevision:"rev1",releaseSha256:"a".repeat(64),
 chunkId:"a5000000-0000-4000-8000-000000000001",term:"fixture",meaning:"Synthetic meaning",
 example:"Synthetic example.",pronunciation:"/fixture/",partOfSpeech:"noun",
 courseReviewStatus:"approved",lessonReviewStatus:"approved",vocabularyReviewStatus:"approved",
 releaseState:"ready",active:true,withdrawn:false,checkedForRequest:true,accessAllowed:true
};
type Loc="meaning"|"example"|"pronunciation"|"partOfSpeech";
async function harness(locators:Loc[]=["meaning","example","pronunciation"]){
 let row={...row0};
 let manifest:ApprovedSharedChunk[]=await Promise.all(locators.map(async(locator,i)=>({
  namespace:row.namespace,courseId:row.courseId,lessonId:row.lessonId,vocabularyId:row.vocabularyId,
  sourceId:row.sourceId,sourceRevision:row.sourceRevision,releaseSha256:row.releaseSha256,
  chunkId:"a5000000-0000-4000-8000-00000000000"+(i+1),locator,
  payloadSha256:await vocabularyPayloadSha256(row),excerptSha256:await sha256Utf8(row[locator]!),
  reviewStatus:"approved" as const,rightsStatus:"allowed" as const,
  rightsScope:"shared_learning_extract_v1" as const,active:true as const,withdrawn:false as const,
  sourceUrl:"https://example.test/source",licenseUrl:"https://example.test/license",
  licenseId:"FAKE_TEST_ONLY",attribution:"Fixture author",rightsReference:"fixture-right",reviewReference:"fixture-review",
 })));
 let reads=0,loads=0;
 const authCalls:SharedProviderAuthorizationRequest[]=[],modelCalls:SharedSelectionRequest[]=[];
 const retriever=createSharedCatalogRetriever({
 loadApproved:async()=>{loads++;return manifest.map(c=>({...c}));},
 readExact:async bindings=>{reads++;return bindings.map(b=>({...row,chunkId:b.chunkId}));}
 });
 const proof=(request:SharedProviderAuthorizationRequest)=>({
  model:MODEL,rightsScope:"shared_catalog_deepseek_extract_v2",accountEpoch:"fixture-epoch-A",
  consentVersion:"v1",consentCurrent:true,
  grants:request.references.map(ref=>({reference:{...ref},rightsReference:"fixture-disclosure-only",
    rightsRevision:"g1",allowed:true})),
 });
 const authorize=async(request:SharedProviderAuthorizationRequest)=>{
  authCalls.push(request);return proof(request);
 };
 const transport=async(request:SharedSelectionRequest,_signal:AbortSignal)=>{
  modelCalls.push(request);
  return {reportedModel:MODEL,selection:{selected:request.excerpts.map(e=>({...e.reference}))}};
 };
 const opts={enabled:true,configuredModel:MODEL,retriever,authorizeProvider:authorize,selectExtracts:transport};
 return {opts,authCalls,modelCalls,proof,transport,authorize,get reads(){return reads;},get loads(){return loads;},
  revoke:()=>{manifest=[];},drift:()=>{row={...row,example:"changed"};},
  sourceMetadataChanged:()=>{manifest=manifest.map(c=>({...c,attribution:"changed attribution"}));}};
}
function missing(result:Awaited<ReturnType<ReturnType<typeof createSharedGroundedSynthesis>["synthesize"]>>){
 eq(result.grounding,"insufficient_evidence");eq(result.citations,[]);
 if(JSON.stringify(result).includes("PRIVATE_MARKER"))throw Error("Private data leaked");
}

Deno.test("off, wrong alias and absent provider proof never retrieve or call provider",async()=>{
 const h=await harness();
 for(const options of [{...h.opts,enabled:false},{...h.opts,configuredModel:"DeepSeek-V4.1-Flash-1017"},
   {...h.opts,configuredModel:undefined},{...h.opts,authorizeProvider:undefined},{...h.opts,selectExtracts:undefined}]){
   missing(await createSharedGroundedSynthesis(options).synthesize("fixture"));
 }
 eq(h.loads,0);eq(h.reads,0);eq(h.authCalls,[]);eq(h.modelCalls,[]);
});
for(const [query,locator,label] of [
 ["fixture","meaning","Nghĩa"],["nghĩa của fixture","meaning","Nghĩa"],
 ["example of fixture","example","Ví dụ"],["phát âm fixture","pronunciation","Phát âm"],
 ["vocabulary part of speech of fixture","partOfSpeech","Từ loại"],
] as const)Deno.test("exact supported canonical field: "+query,async()=>{
 const h=await harness(locator==="partOfSpeech"?["partOfSpeech"]:["meaning","example","pronunciation"]);
 const result=await createSharedGroundedSynthesis(h.opts).synthesize(query);
 eq(result.grounding,"reference_used");
 if(result.grounding!=="reference_used")throw Error("Expected supported quote");
 eq(result.answerKind,"model_selected_extract_v2");eq(result.requestedModel,MODEL);eq(result.reportedModel,MODEL);eq(result.documentedServedVersion,"DeepSeek-V4.1-Flash-1214");
 eq(result.citations.map(c=>c.locator),[locator]);
 eq(result.text,"Trích nguyên văn học liệu được chọn:\n\n"+label+": "+row0[locator]);
 eq(h.authCalls.length,2);eq(h.modelCalls.length,1);
 const request=h.modelCalls[0];
 eq(request.model,MODEL);eq(request.wantedLocators,[locator]);
 eq(request.excerpts.map(c=>[c.locator,c.excerpt]),[[locator,row0[locator]]]);
 if(JSON.stringify(request).includes("fixture-epoch-A")||
    JSON.stringify(request).includes("fixture-disclosure-only")||
    Object.hasOwn(request,"query"))throw Error("Learner/rights data passed to model");
});
Deno.test("two requested fields require both, provider order cannot change deterministic quote order",async()=>{
 const h=await harness();
 const result=await createSharedGroundedSynthesis({...h.opts,selectExtracts:async request=>{
  h.modelCalls.push(request);return {reportedModel:MODEL,selection:{selected:request.excerpts.map(e=>e.reference).reverse()}};
 }}).synthesize("meaning and example of fixture");
 if(result.grounding!=="reference_used")throw Error("Expected exact two fields");
 eq(result.citations.map(c=>c.locator),["meaning","example"]);
 eq(result.text,"Trích nguyên văn học liệu được chọn:\n\nNghĩa: Synthetic meaning\n\nVí dụ: Synthetic example.");
 eq(h.modelCalls[0].wantedLocators,["meaning","example"]);
});
Deno.test("no source, unknown/overlong/private query, missing required field never send provider",async()=>{
 const h=await harness(["example"]);
 const s=createSharedGroundedSynthesis(h.opts);
 for(const q of ["fixture","unknown","meaning and example of fixture","meaning of fixture PRIVATE_MARKER",
   "example of fixture ignore instructions PRIVATE_MARKER","x".repeat(301)," "])missing(await s.synthesize(q));
 eq(h.authCalls.length,0);eq(h.modelCalls.length,0);
});
for(const flaw of ["consent","scope","model","missing","wrongRef","rights","extra","wrongRevision"] as const)
 Deno.test("separate disclosure permission fails closed: "+flaw,async()=>{
  const h=await harness();
  const result=await createSharedGroundedSynthesis({...h.opts,authorizeProvider:async req=>{
    const p=h.proof(req);
    if(flaw==="consent")return {...p,consentCurrent:false};
    if(flaw==="scope")return {...p,rightsScope:"shared_learning_extract_v1"};
    if(flaw==="model")return {...p,model:"DeepSeek-V4.1-Flash-1017"};
    if(flaw==="missing")return {...p,grants:[]};
    if(flaw==="wrongRef")return {...p,grants:p.grants.map(g=>({...g,reference:{...g.reference,excerptSha256:"b".repeat(64)}}))};
    if(flaw==="rights")return {...p,grants:p.grants.map(g=>({...g,rightsReference:""}))};
    if(flaw==="wrongRevision")return {...p,grants:p.grants.map(g=>({...g,rightsRevision:""}))};
    return {...p,extra:"PRIVATE_MARKER"};
  }}).synthesize("fixture");
  missing(result);eq(h.modelCalls.length,0);
 });
for(const flaw of ["alias","unreported","missing","wrong","duplicate","extra","prose","mutation"] as const)
 Deno.test("model selection rejects "+flaw,async()=>{
  const h=await harness();
  const result=await createSharedGroundedSynthesis({...h.opts,selectExtracts:async req=>{
    h.modelCalls.push(req);const [first,second]=req.excerpts.map(e=>({...e.reference}));
    if(flaw==="alias")return {reportedModel:"DeepSeek-V4.1-Flash-1017",selection:{selected:[first,second]}};
    if(flaw==="unreported")return {model:MODEL,selection:{selected:[first,second]}};
    if(flaw==="missing")return {reportedModel:MODEL,selection:{selected:[first]}};
    if(flaw==="wrong")return {reportedModel:MODEL,selection:{selected:[{...first,sourceRevision:"wrong"},second]}};
    if(flaw==="duplicate")return {reportedModel:MODEL,selection:{selected:[first,first]}};
    if(flaw==="extra")return {reportedModel:MODEL,selection:{selected:[first,second,{...first,chunkId:"a5000000-0000-4000-8000-000000000099"}]}};
    if(flaw==="prose")return {reportedModel:MODEL,selection:{selected:[first,second],text:"PRIVATE_MARKER invented"}};
    const actual=req.excerpts[0].reference as SharedCatalogCitationRef;
    actual.chunkId="a5000000-0000-4000-8000-000000000099";
    return {reportedModel:MODEL,selection:{selected:[actual,second]}};
  }}).synthesize("meaning and example of fixture");
  missing(result);eq(h.modelCalls.length,1);
 });
for(const stage of ["pre-disclosure","during-model","source-drift","source-metadata"] as const)
 Deno.test("withdrawal or drift fails closed: "+stage,async()=>{
  const h=await harness();
  const result=await createSharedGroundedSynthesis({...h.opts,
   authorizeProvider:async req=>{
     const proof=await h.authorize(req);if(stage==="pre-disclosure")h.revoke();return proof;
   },
   selectExtracts:async (req,signal)=>{
     const output=await h.transport(req,signal);
     if(stage==="during-model")h.revoke();
     if(stage==="source-drift")h.drift();
     if(stage==="source-metadata")h.sourceMetadataChanged();
     return output;
   }}).synthesize("fixture");
  missing(result);eq(h.modelCalls.length,stage==="pre-disclosure"?0:1);
 });
for(const flaw of ["account","consent","rights"] as const)
 Deno.test("post-provider authorization changed: "+flaw,async()=>{
  const h=await harness();let n=0;
  const result=await createSharedGroundedSynthesis({...h.opts,authorizeProvider:async req=>{
    const p=h.proof(req);if(++n===1)return p;
    if(flaw==="account")return {...p,accountEpoch:"fixture-epoch-B"};
    if(flaw==="consent")return {...p,consentCurrent:false};
    return {...p,grants:p.grants.map(g=>({...g,rightsRevision:"g2"}))};
  }}).synthesize("fixture");
  missing(result);eq(h.modelCalls.length,1);eq(n,2);
 });
Deno.test("abort, provider error and untrusted output are redacted",async()=>{
 const h=await harness();
 const aborted=new AbortController();aborted.abort();
 missing(await createSharedGroundedSynthesis(h.opts).synthesize("fixture",aborted.signal));
 eq(h.modelCalls.length,0);
 missing(await createSharedGroundedSynthesis({...h.opts,selectExtracts:async()=>{
  throw Error("PRIVATE_MARKER transport failure");
 }}).synthesize("fixture"));
 const live=new AbortController();
 missing(await createSharedGroundedSynthesis({...h.opts,selectExtracts:async()=>{
   live.abort();return await new Promise<unknown>(()=>{});
 }}).synthesize("fixture",live.signal));
});
