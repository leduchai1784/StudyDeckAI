import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { createHash } from 'node:crypto';
import { exerciseNounsPathMetadata } from './test_grammar_nouns_path_metadata.mjs';
const req=createRequire(path.join(process.env.STUDYDECK_PGLITE_NODE_MODULES??path.resolve('node_modules'),'../package.json'));
const {PGlite}=req('@electric-sql/pglite');
const db=new PGlite();
let step='init', passed=0;
const query=async(sql,params=[]) => (await db.query(sql,params)).rows;
const one=async(sql,params=[])=> (await query(sql,params))[0]?.v;
const exec=async(sql)=>db.exec(sql);
const check=async(label,fn)=>{step=label;await fn();passed++;console.log('PASS '+label);};
const deny=async(fn)=>{let rejected=false;try{await fn()}catch{rejected=true}assert.equal(rejected,true)};
const course='75b34a76-7492-499e-a123-56bfc82ad887',lesson='cada0826-3698-4f96-8490-7088c89beb5d';
const userA='00000000-0000-0000-0000-000000000001',userB='00000000-0000-0000-0000-000000000002';
const orig='e2ca2ed6a69676ae1c457f319a364991f5dde632a1360e648ebb99628de375b6',pub='6ac9289d42b6b9f4324d887dfcd232e0b22e460065afa317623949f56610e448';
const hash='5d30e555af7044bf4bab32ccdf08f19cfe2eda762961081a28bc119003aa7821';
const source=fs.readFileSync('assets/data/grammar_lessons.json');
assert.equal(createHash('sha256').update(source).digest('hex'),hash);
const payload=JSON.parse(source).find(x=>x.id==='grm_02_nouns');
const raw={format:'studydeck.catalog.lesson.v1',kind:'grammar_lesson',external_id:payload.id,source_file:'assets/data/grammar_lessons.json',payload};
const description=JSON.parse(fs.readFileSync('tool/grammar_scoring_drafts/nouns_course_metadata.json','utf8'));
const key=(i)=>'10000000-0000-0000-0000-'+String(i).padStart(12,'0');
const stage=()=>one('select studydeck_private.stage_grammar_nouns($1,$2) v',[orig,pub]);
const as=async(role,id,fn)=>{await exec('set role '+role);try{
 await query("select set_config('request.jwt.claim.sub',$1,false),set_config('request.jwt.claim.role',$2,false)",[id??'',role]);
 return await fn();
 }finally{await exec('reset role');}};
const enable=(r,on=true,publicAccess=false)=>query('select studydeck_private.set_grammar_nouns_release($1,$2,$3,$4)',[r.section_id,r.release_sha,on,publicAccess]);
const begin=(r,i)=>one('select public.begin_grammar_nouns_attempt($1,$2) v',[r.section_id,key(i)]);
const submit=(id,ans)=>one('select public.submit_grammar_nouns_answers($1,$2::jsonb) v',[id,JSON.stringify(ans)]);
const review=id=>one('select public.get_grammar_nouns_review($1) v',[id]);
try{
 await exec(`create role anon;create role authenticated;
 create schema auth;create table auth.users(id uuid primary key,consent boolean);
 create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
 create function auth.jwt() returns jsonb language sql stable as $$select jsonb_build_object('role',current_setting('request.jwt.claim.role',true),'is_anonymous',coalesce(nullif(current_setting('request.jwt.claim.is_anonymous',true),''),'false'))$$;
 create function public.has_current_learner_consent() returns boolean language sql stable security definer set search_path='' as $$select coalesce((select consent from auth.users where id=auth.uid()),false)$$;
 grant usage on schema auth to anon,authenticated;
 create table public.courses(id uuid primary key,topic text,description text,review_status text,catalog_access text);
 create table public.lessons(id uuid primary key,course_id uuid references public.courses,order_index int,content text,review_status text,catalog_access text);
 grant select on public.courses,public.lessons to anon,authenticated;
 create schema studydeck_private;
 grant usage on schema studydeck_private to anon,authenticated;
 alter default privileges in schema studydeck_private grant select,insert,update,delete on tables to anon,authenticated;
 alter default privileges in schema studydeck_private grant execute on functions to anon,authenticated;
 create table studydeck_private.unrelated_probe(id int);
 insert into studydeck_private.unrelated_probe values(77);
 `);
 await exec(fs.readFileSync('docs/sql/GRAMMAR_CATALOG_READ_PROPOSAL.sql','utf8'));
 await query('insert into auth.users values($1,true),($2,false)',[userA,userB]);
 await query("insert into courses values($1,'studydeck.catalog.v1.grammar',$2,'pending','reference')",[course,JSON.stringify(description)]);
 await query("insert into lessons values($1,$2,1,$3,'pending','reference'),('cada0826-3698-4f96-8490-7088c89beb5e',$2,2,$4,'pending','reference')",[lesson,course,JSON.stringify(raw),JSON.stringify({format:raw.format,kind:raw.kind,external_id:'sentinel',payload:{untouched:true}})]);
 const fullProjection=await one('select public.get_catalog_lessons($1,0,50) v',[course]);
 const projectionHash=await one("select encode(sha256(convert_to(public.get_catalog_lessons($1,0,50)::text,'UTF8')),'hex') v",[course]);
 await check('source and both legacy roles expose one exact reference row before remediation',async()=>{
  assert.equal(await one("select encode(sha256(convert_to(content::jsonb::text,'UTF8')),'hex') v from lessons where id=$1",[lesson]),orig);
  assert.equal(await one("select encode(sha256(convert_to(studydeck_private.grammar_public_json(content::jsonb)::text,'UTF8')),'hex') v from lessons where id=$1",[lesson]),pub);
  for(const role of ['anon','authenticated'])await as(role,userA,async()=>assert.equal(await one("select count(*)::int v from lessons where id=$1 and content like '%correctIndex%'",[lesson]),1));
 });
 await exec(fs.readFileSync('tool/grammar_scoring_drafts/grammar_nouns_exact_score_v1.sql.pending','utf8'));
 await check('installation inert and unauthorized stage denied',async()=>{
  assert.equal(await one('select count(*)::int v from studydeck_private.grammar_nouns_source'),0);
  for(const r of ['anon','authenticated'])await as(r,userA,()=>deny(stage));
  await deny(()=>one("select studydeck_private.stage_grammar_nouns('wrong',$1) v",[pub]));
  assert.equal(await one('select count(*)::int v from studydeck_private.grammar_nouns_source'),0);
 });
 await check('changed catalog pin fails atomically',async()=>{
  await query("update lessons set content=(content::jsonb||'{\"unexpected\":true}'::jsonb)::text where id=$1",[lesson]);
  await deny(stage);
  assert.equal(await one('select count(*)::int v from studydeck_private.grammar_nouns_source'),0);
  assert.equal(await one('select count(*)::int v from studydeck_private.grammar_nouns_release'),0);
  await query('update lessons set content=$2 where id=$1',[lesson,JSON.stringify(raw)]);
 });
 let releases;
 await check('exact six sections staged disabled; reference projection and other row unchanged',async()=>{
  releases=await stage();
  assert.equal(releases.length,6);
  assert.equal(releases.reduce((a,r)=>a+r.question_count,0),340);
  assert.ok(releases.every(r=>!r.enabled&&!r.public_access));
  assert.equal(await one("select encode(sha256(convert_to(public.get_catalog_lessons($1,0,50)::text,'UTF8')),'hex') v",[course]),projectionHash);
  assert.equal(await one("select (content::jsonb->'payload'->>'untouched')='true' v from lessons where id='cada0826-3698-4f96-8490-7088c89beb5e'"),true);
  assert.equal(JSON.stringify(await stage()),JSON.stringify(releases));
 });
 await check('direct read still works, keys absent, private tables/functions denied, unrelated access kept',async()=>{
  for(const role of ['anon','authenticated'])await as(role,userA,async()=>{
   assert.equal(await one("select encode(sha256(convert_to(content::jsonb::text,'UTF8')),'hex') v from lessons where id=$1",[lesson]),pub);
   assert.equal(await one('select id v from studydeck_private.unrelated_probe'),77);
   for(const t of ['source','release','audience','attempt'])await deny(()=>one('select count(*) v from studydeck_private.grammar_nouns_'+t));
   await deny(()=>one("select studydeck_private.grammar_nouns_unit($1,false) v",[releases[0].section_id]));
  });
  assert.equal(await one("select count(*)::int v from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='studydeck_private' and c.relname like 'grammar_nouns_%' and c.relkind='r' and c.relrowsecurity"),4);
 });
 const r=releases[0];
 await check('disabled release and no consent denied',async()=>{
  await as('authenticated',userA,()=>deny(()=>begin(r,1)));
  await enable(r);
  await query('insert into studydeck_private.grammar_nouns_audience values($1,$2)',[r.section_id,userA]);
  await as('authenticated',userB,()=>deny(()=>begin(r,1)));
  await as('anon',null,()=>deny(()=>begin(r,1)));
  await as('authenticated',userA,async()=>{await query("select set_config('request.jwt.claim.is_anonymous','true',false)");try{await deny(()=>begin(r,1));}finally{await query("select set_config('request.jwt.claim.is_anonymous','false',false)");}});
  await query('update auth.users set consent=true where id=$1',[userB]);
  await as('authenticated',userB,()=>deny(()=>begin(r,1)));
 });
 let attempt,correct,wrong;
 await check('admitted learner receives key-free section, begins idempotently, pre-submit review denied',async()=>{
  await as('authenticated',userA,async()=>{
   const u=await one('select public.get_grammar_nouns_section($1) v',[r.section_id]);
   assert.equal(u.questions.length,r.question_count);
   assert.ok(u.questions.every(q=>!Object.hasOwn(q,'correctIndex')&&!Object.hasOwn(q,'explanation')));
   attempt=await begin(r,1);
   assert.equal((await begin(r,1)).attempt_id,attempt.attempt_id);
   await deny(()=>review(attempt.attempt_id));
  });
  const unit=payload.subtopics.find(u=>u.id===r.section_id);
  correct=Object.fromEntries(unit.questions.map(q=>[q.id,String(q.correctIndex)]));
  wrong=Object.fromEntries(unit.questions.map(q=>[q.id,String((q.correctIndex+1)%q.options.length)]));
 });
 await check('full exact answer validation, 49/49, immutable replay, 0/49',async()=>{
  await as('authenticated',userA,async()=>{
   const invalid={...correct};delete invalid[Object.keys(invalid)[0]];
   await deny(()=>submit(attempt.attempt_id,invalid));
   await deny(()=>submit(attempt.attempt_id,{...correct,unknown:'0'}));
   await deny(()=>submit(attempt.attempt_id,{...correct,[Object.keys(correct)[0]]:'9999999999999999999999'}));
   const result=await submit(attempt.attempt_id,correct);
   assert.equal(result.score,49);assert.equal(result.total_questions,49);assert.equal(result.band_score,null);
   assert.equal(result.score_origin,'server_exact_v1');
   assert.equal((await submit(attempt.attempt_id,correct)).result_id,result.result_id);
   await deny(()=>submit(attempt.attempt_id,wrong));
   const rev=await review(attempt.attempt_id);assert.equal(Object.keys(rev.questions).length,49);
   const second=await begin(r,2);assert.equal((await submit(second.attempt_id,wrong)).score,0);
  });
 });
 await check('foreign read/submit denied even when public release enabled',async()=>{
  await enable(r,true,true);
  await as('authenticated',userB,async()=>{
   await deny(()=>review(attempt.attempt_id));await deny(()=>submit(attempt.attempt_id,correct));
  });
 });
 await check('all six source units score exactly 340/340 in synthetic sessions',async()=>{
  let score=0;
  for(let i=0;i<releases.length;i++){
   const v=releases[i];await enable(v,true,true);
   const unit=payload.subtopics.find(x=>x.id===v.section_id);
   const answers=Object.fromEntries(unit.questions.map(q=>[q.id,String(q.correctIndex)]));
   await as('authenticated',userA,async()=>{const a=await begin(v,10+i);score+=(await submit(a.attempt_id,answers)).score;});
  }
  assert.equal(score,340);
 });
 await exerciseNounsPathMetadata({exec,query,one,as,check,deny,userA,userB,releases,
   begin,submit,attempt,correct,enable});
 await check('drift denies execution and operator can disable without altering reference content',async()=>{
  const saved=await one('select content v from lessons where id=$1',[lesson]);
  await query("update lessons set content=(content::jsonb||'{\"unexpected\":true}'::jsonb)::text where id=$1",[lesson]);
  await as('authenticated',userA,()=>deny(()=>begin(r,80)));
  await deny(()=>enable(r,true,true));
  await enable(r,false,false);
  await query('update lessons set content=$2 where id=$1',[lesson,saved]);
  await as('authenticated',userA,()=>deny(()=>begin(r,80)));
 });
 console.log('Completed '+passed+' isolated Grammar readiness groups; no production calls.');
}catch(e){ console.error('FAIL '+step+' ('+(e.code??e.name)+')');process.exitCode=1; }finally{await db.close()}
