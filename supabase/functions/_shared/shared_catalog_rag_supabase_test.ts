import {createSupabaseSharedCatalogRetriever,type SharedCatalogCallerRpc} from "./shared_catalog_rag_supabase.ts";
import {type ApprovedSharedChunk,type CurrentSharedChunk,vocabularyPayloadSha256,sha256Utf8} from "./shared_catalog_rag.ts";
function equal(a:unknown,b:unknown) { if(JSON.stringify(a)!==JSON.stringify(b)) throw new Error("Expected "+JSON.stringify(b)+", got "+JSON.stringify(a)); }
async function fixture() {
 const row: CurrentSharedChunk = {
  namespace:"studydeck.catalog.v1.cefr",courseId:"a2000000-0000-4000-8000-000000000001",
  lessonId:"a3000000-0000-4000-8000-000000000001",vocabularyId:"a4000000-0000-4000-8000-000000000001",
  sourceId:"test-only",sourceRevision:"rev1",releaseSha256:"a".repeat(64),chunkId:"a5000000-0000-4000-8000-000000000001",
  term:"fixture",meaning:'nghĩa "thử"',example:"One\nline",pronunciation:null,partOfSpeech:"noun",
  courseReviewStatus:"approved",lessonReviewStatus:"approved",vocabularyReviewStatus:"approved",releaseState:"ready",active:true,withdrawn:false,checkedForRequest:true,accessAllowed:true
 };
 const manifest: ApprovedSharedChunk = {
  namespace:row.namespace,courseId:row.courseId,lessonId:row.lessonId,vocabularyId:row.vocabularyId,
  sourceId:row.sourceId,sourceRevision:row.sourceRevision,releaseSha256:row.releaseSha256,chunkId:row.chunkId,
  locator:"meaning",payloadSha256:await vocabularyPayloadSha256(row),excerptSha256:await sha256Utf8(row.meaning),
  reviewStatus:"approved",rightsStatus:"allowed",rightsScope:"shared_learning_extract_v1",active:true,withdrawn:false,
  sourceUrl:"https://example.test/source",licenseUrl:"https://example.test/license",licenseId:"FAKE_TEST_ONLY",
  attribution:"Fixture author",rightsReference:"fixture-right",reviewReference:"fixture-review"
 };
 return {row,manifest};
}
Deno.test("only fixed RPCs and exact binding parameters, fresh recheck, no question",async()=>{
 const {row,manifest}=await fixture();const calls:unknown[][]=[];
 const rpc:SharedCatalogCallerRpc={rpc:async(name,args)=>{calls.push([name,args]);return {data:name==="shared_rag_manifest_v1"?[manifest]:[row],error:null}}};
 const result=await createSupabaseSharedCatalogRetriever(rpc).retrieve("meaning of fixture");
 equal(result.grounding,"reference_used");equal(result.citations[0].excerpt,row.meaning);
 const {reviewStatus,rightsStatus,rightsScope,active,withdrawn,sourceUrl,licenseId,licenseUrl,attribution,rightsReference,reviewReference,...binding}=manifest;
 equal(calls,[["shared_rag_manifest_v1",undefined],["shared_rag_read_exact_v1",{p_bindings:[binding]}],["shared_rag_manifest_v1",undefined],["shared_rag_read_exact_v1",{p_bindings:[binding]}],["shared_rag_manifest_v1",undefined]]);
});
for(const stage of ["manifest","read","withdraw","oversize","partial"] as const) Deno.test("fails closed: "+stage,async()=>{
 const {row,manifest}=await fixture();let loads=0;
 const rpc:SharedCatalogCallerRpc={rpc:async(name)=>{
  if(name==="shared_rag_manifest_v1"){loads++;return {data:stage==="oversize"?Array(33).fill(manifest):stage==="withdraw"&&loads>1?[]:[manifest],error:stage==="manifest"?{message:"PRIVATE ERROR"}:null}}
  return {data:stage==="partial"?[]:[row],error:stage==="read"?{message:"PRIVATE ERROR"}:null};
 }};
 const result=await createSupabaseSharedCatalogRetriever(rpc).retrieve("fixture");equal(result.grounding,"insufficient_evidence");equal(result.citations,[]);
 if(JSON.stringify(result).includes("PRIVATE ERROR")) throw new Error("Leaked backend error");
});
Deno.test("no transport error crosses caller response", async()=>{
 const r=createSupabaseSharedCatalogRetriever({rpc:async()=>{throw new Error("secret")}});
 equal((await r.retrieve("fixture")).grounding,"insufficient_evidence");
});
