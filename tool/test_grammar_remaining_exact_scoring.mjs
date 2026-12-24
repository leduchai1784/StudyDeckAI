import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { createHash } from 'node:crypto';
const req=createRequire(path.join(process.env.STUDYDECK_PGLITE_NODE_MODULES??path.resolve('node_modules'),'../package.json'));
const {PGlite}=req('@electric-sql/pglite');
const db=new PGlite();
const source=fs.readFileSync('assets/data/grammar_lessons.json');
const lessons=JSON.parse(source);
const manifest=JSON.parse(fs.readFileSync('tool/grammar_scoring_drafts/remaining_grammar_manifest.json','utf8'));
const course='75b34a76-7492-499e-a123-56bfc82ad887',nounsId='cada0826-3698-4f96-8490-7088c89beb5d';
const sourceSha='5d30e555af7044bf4bab32ccdf08f19cfe2eda762961081a28bc119003aa7821';
const nounsOrig='e2ca2ed6a69676ae1c457f319a364991f5dde632a1360e648ebb99628de375b6';
const nounsPub='6ac9289d42b6b9f4324d887dfcd232e0b22e460065afa317623949f56610e448';
const users=Array.from({length:7},(_,i)=>'00000000-0000-0000-0000-'+String(i+1).padStart(12,'0'));
const key=i=>'10000000-0000-4000-8000-'+String(i).padStart(12,'0');
const query=async(sql,params=[]) => (await db.query(sql,params)).rows;
const one=async(sql,params=[]) => (await query(sql,params))[0]?.v;
const exec=async(sql)=>db.exec(sql);
let step='init',passed=0;
const check=async(label,fn)=>{step=label;await fn();passed++;console.log('PASS '+label)};
const deny=async(fn,code)=>{let caught;try{await fn()}catch(e){caught=e}assert.ok(caught);if(code)assert.equal(caught.code,code)};
const as=async(role,id,fn,anonymous=false)=>{await exec('set role '+role);try{
 await query("select set_config('request.jwt.claim.sub',$1,false),set_config('request.jwt.claim.role',$2,false),set_config('request.jwt.claim.is_anonymous',$3,false)",[id??'',role,String(anonymous)]);
 return await fn();
 }finally{await exec('reset role')}};
const envelope=l=>({format:'studydeck.catalog.lesson.v1',kind:'grammar_lesson',external_id:l.id,source_file:'assets/data/grammar_lessons.json',payload:l});
const payload=m=>lessons.find(l=>l.id===m.external_id);
const unit=(m,r)=>payload(m).subtopics.find(u=>u.id===r.section_id);
const correct=u=>Object.fromEntries(u.questions.map(q=>[q.id,String(q.correctIndex)]));
const wrong=u=>Object.fromEntries(u.questions.map(q=>[q.id,String((q.correctIndex+1)%q.options.length)]));
const stage=m=>one('select studydeck_private.stage_grammar_remaining_lesson($1,$2,$3) v',[m.external_id,m.original_sha,m.public_sha]);
const enable=(m,r,on=true,publicAccess=false)=>query('select studydeck_private.set_grammar_remaining_release($1,$2,$3,$4,$5)',[m.external_id,r.section_id,r.release_sha,on,publicAccess]);
const begin=(m,r,i)=>one('select public.begin_grammar_remaining_attempt($1,$2,$3) v',[m.external_id,r.section_id,key(i)]);
const submit=(id,ans)=>one('select public.submit_grammar_remaining_answers($1,$2::jsonb) v',[id,JSON.stringify(ans)]);
const review=id=>one('select public.get_grammar_remaining_review($1) v',[id]);
const get=(m,r)=>one('select public.get_grammar_remaining_section($1,$2) v',[m.external_id,r.section_id]);
const hashRow=id=>one("select encode(sha256(convert_to(content::jsonb::text,'UTF8')),'hex') v from lessons where id=$1",[id]);
const projectedHash=()=>one("select encode(sha256(convert_to(public.get_catalog_lessons($1,0,50)::text,'UTF8')),'hex') v",[course]);
const privateCount=t=>one('select count(*)::int v from studydeck_private.grammar_remaining_'+t);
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
 create table studydeck_private.unrelated_grammar_probe(id int);
 insert into studydeck_private.unrelated_grammar_probe values(77);
 `);
 await exec(fs.readFileSync('docs/sql/GRAMMAR_CATALOG_READ_PROPOSAL.sql','utf8'));
 for(let i=0;i<users.length;i++)await query('insert into auth.users values($1,$2)',[users[i],i!==2]);
 const description=JSON.parse(fs.readFileSync('tool/grammar_scoring_drafts/nouns_course_metadata.json','utf8'));
 await query("insert into courses values($1,'studydeck.catalog.v1.grammar',$2,'pending','reference')",[course,JSON.stringify(description)]);
 for(let i=0;i<lessons.length;i++){
  const l=lessons[i],m=manifest.lessons.find(x=>x.external_id===l.id);
  const id=l.id==='grm_02_nouns'?nounsId:m.lesson_id;
  await query("insert into lessons values($1,$2,$3,$4,'pending','reference')",[id,course,i,JSON.stringify(envelope(l))]);
 }
 await check('pinned repository source and 30 exact envelopes / 162 sections / 6906 keys',async()=>{
  assert.equal(createHash('sha256').update(source).digest('hex'),sourceSha);
  assert.equal(manifest.source_sha256,sourceSha);assert.equal(manifest.lessons.length,30);
  assert.equal(manifest.lessons.reduce((a,m)=>a+m.sections.length,0),162);
  assert.equal(manifest.lessons.reduce((a,m)=>a+m.question_count,0),6906);
  for(const m of manifest.lessons){
   assert.equal(await hashRow(m.lesson_id),m.original_sha);
   assert.equal(await one("select encode(sha256(convert_to(studydeck_private.grammar_public_json(content::jsonb)::text,'UTF8')),'hex') v from lessons where id=$1",[m.lesson_id]),m.public_sha);
   const l=payload(m);assert.equal(l.questionCount,m.question_count);
   assert.equal(l.subtopics.length,m.sections.length);
   for(const r of m.sections){
    const u=unit(m,r);assert.equal(u.questions.length,r.question_count);
    assert.equal(await one("select encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') v",[JSON.stringify(u)]),r.section_sha);
   }
  }
 });
 let nounsAttempt,nounsScore;
 await check('establish existing Nouns source and immutable scored attempt before generic work',async()=>{
  await exec(fs.readFileSync('tool/grammar_scoring_drafts/grammar_nouns_exact_score_v1.sql.pending','utf8'));
  const nr=await one('select studydeck_private.stage_grammar_nouns($1,$2) v',[nounsOrig,nounsPub]);
  await query('select studydeck_private.set_grammar_nouns_release($1,$2,true,true)',[nr[0].section_id,nr[0].release_sha]);
  await as('authenticated',users[0],async()=>{
   const a=await one('select public.begin_grammar_nouns_attempt($1,$2) v',[nr[0].section_id,key(1)]);
   nounsAttempt=a.attempt_id;
   const ans=correct(lessons[1].subtopics[0]);nounsScore=await one('select public.submit_grammar_nouns_answers($1,$2::jsonb) v',[nounsAttempt,JSON.stringify(ans)]);
   assert.equal(nounsScore.score,49);
  });
 });
 const before=await projectedHash();
 await exec(fs.readFileSync('tool/grammar_scoring_drafts/grammar_remaining_exact_score_v1.sql.pending','utf8'));
 await check('installation inert, direct legacy reference visibility preserved, private ACL and Nouns unchanged',async()=>{
  assert.equal(await privateCount('manifest'),30);
  assert.equal(await privateCount('manifest_section'),162);
  for(const t of ['source','release','attempt','audience'])assert.equal(await privateCount(t),0);
  assert.equal(await projectedHash(),before);
  assert.equal(await hashRow(nounsId),nounsPub);
  for(const role of ['anon','authenticated'])await as(role,users[0],async()=>{
   assert.equal(await one('select id v from studydeck_private.unrelated_grammar_probe'),77);
   for(const t of ['manifest','manifest_section','source','release','attempt','audience'])
    await deny(()=>one('select count(*) v from studydeck_private.grammar_remaining_'+t),'42501');
   await deny(()=>stage(manifest.lessons[0]),'42501');
   await deny(()=>one('select studydeck_private.grammar_remaining_unit($1,$2,false) v',[manifest.lessons[0].external_id,manifest.lessons[0].sections[0].section_id]),'42501');
  });
 });
 const first=manifest.lessons[0],second=manifest.lessons[1];
 await check('wrong confirmation, Nouns exclusion, source drift and post-copy update failure rollback',async()=>{
  await deny(()=>one('select studydeck_private.stage_grammar_remaining_lesson($1,$2,$3) v',[first.external_id,'wrong',first.public_sha]));
  await deny(()=>one('select studydeck_private.stage_grammar_remaining_lesson($1,$2,$3) v',['grm_02_nouns',nounsOrig,nounsPub]));
  await query("update lessons set content=(content::jsonb||'{\"changed\":true}'::jsonb)::text where id=$1",[first.lesson_id]);
  await deny(()=>stage(first));
  assert.equal(await privateCount('source'),0);assert.equal(await privateCount('release'),0);
  await query('update lessons set content=$2 where id=$1',[first.lesson_id,JSON.stringify(envelope(payload(first)))]);
  await exec(`create function public.reject_fixture_redaction() returns trigger language plpgsql as $$begin raise exception 'Fixture update fault'; end$$;
   create trigger reject_fixture_redaction before update on public.lessons for each row execute function public.reject_fixture_redaction();`);
  await deny(()=>stage(first));
  assert.equal(await privateCount('source'),0);assert.equal(await privateCount('release'),0);
  assert.equal(await hashRow(first.lesson_id),first.original_sha);
  await exec('drop trigger reject_fixture_redaction on public.lessons;drop function public.reject_fixture_redaction()');
 });
 let releases=[];
 await check('one exact lesson redacts both duplicate question collections, reference and next lesson remain identical',async()=>{
  const rs=await stage(first);releases.push(...rs.map(r=>({m:first,r})));
  assert.equal(rs.length,first.sections.length);assert.ok(rs.every(r=>!r.enabled&&!r.public_access));
  assert.equal(await hashRow(first.lesson_id),first.public_sha);
  assert.equal(await hashRow(second.lesson_id),second.original_sha);
  assert.equal(await projectedHash(),before);
  assert.equal(JSON.stringify(await stage(first)),JSON.stringify(rs));
  for(const role of ['anon','authenticated'])await as(role,users[0],async()=>{
   assert.equal(await hashRow(first.lesson_id),first.public_sha);
   assert.equal(await hashRow(second.lesson_id),second.original_sha);
  });
 });
 await check('all 30 isolated lesson stages match manifest; zero enabled; original projection unchanged',async()=>{
  for(const m of manifest.lessons.slice(1)){
   const rs=await stage(m);assert.equal(rs.length,m.sections.length);assert.ok(rs.every(r=>!r.enabled&&!r.public_access));
   releases.push(...rs.map(r=>({m,r})));
  }
  assert.equal(await privateCount('source'),30);assert.equal(await privateCount('release'),162);
  assert.equal(await one('select sum(question_count)::int v from studydeck_private.grammar_remaining_release'),6906);
  assert.equal(await one('select count(*)::int v from studydeck_private.grammar_remaining_release where enabled or public_access'),0);
  assert.equal(await projectedHash(),before);assert.equal(await hashRow(nounsId),nounsPub);
  for(const role of ['anon','authenticated'])await as(role,users[0],async()=>{
   for(const m of manifest.lessons)assert.equal(await hashRow(m.lesson_id),m.public_sha);
  });
 });
 const {m,r}=releases[0];let attempt,answers,wrongAnswers;
 await check('disabled, anonymous, no consent, mismatched lesson/section and audience gates',async()=>{
  await as('anon',null,()=>deny(()=>get(m,r),'42501'));
  await as('authenticated',users[0],()=>deny(()=>get(m,r),'42501'));
  await enable(m,r);
  await query('insert into studydeck_private.grammar_remaining_audience values($1,$2)',[r.section_id,users[0]]);
  await as('authenticated',users[1],()=>deny(()=>get(m,r),'42501'));
  await as('authenticated',users[2],()=>deny(()=>get(m,r),'42501'));
  await as('authenticated',users[0],()=>deny(()=>get(m,r),'42501'),true);
  await as('authenticated',users[0],()=>deny(()=>get(second,r),'42501'));
  await as('authenticated',users[0],()=>deny(()=>get({external_id:'grm_02_nouns'},r),'42501'));
 });
 await check('full exact answers, owner-scoped idempotent receipt and immutable zero',async()=>{
  const u=unit(m,r);answers=correct(u);wrongAnswers=wrong(u);
  await as('authenticated',users[0],async()=>{
   const publicUnit=await get(m,r);assert.equal(publicUnit.questions.length,r.question_count);
   assert.ok(publicUnit.questions.every(q=>!Object.hasOwn(q,'correctIndex')&&!Object.hasOwn(q,'explanation')));
   attempt=await begin(m,r,10);
   assert.equal((await begin(m,r,10)).attempt_id,attempt.attempt_id);
   await deny(()=>review(attempt.attempt_id),'42501');
   const partial={...answers};delete partial[Object.keys(partial)[0]];
   await deny(()=>submit(attempt.attempt_id,partial));
   await deny(()=>submit(attempt.attempt_id,{...answers,extra:'0'}));
   await deny(()=>submit(attempt.attempt_id,{...answers,[Object.keys(answers)[0]]:'999999999999999999999999'}));
   const result=await submit(attempt.attempt_id,answers);
   assert.equal(result.score,r.question_count);assert.equal(result.total_questions,r.question_count);
   assert.equal(result.score_origin,'server_exact_v1');assert.equal(result.band_score,null);
   assert.equal((await submit(attempt.attempt_id,answers)).result_id,result.result_id);
   await deny(()=>submit(attempt.attempt_id,wrongAnswers));
   assert.equal(Object.keys((await review(attempt.attempt_id)).questions).length,r.question_count);
   const other=await begin(m,r,11);assert.equal((await submit(other.attempt_id,wrongAnswers)).score,0);
  });
 });
 await check('cross-owner review/submit and cross-lesson submission key denied even when public',async()=>{
  await enable(m,r,true,true);
  const other=releases.find(x=>x.m.external_id!==m.external_id);
  await enable(other.m,other.r,true,true);
  await as('authenticated',users[1],async()=>{
   await deny(()=>review(attempt.attempt_id),'42501');
   await deny(()=>submit(attempt.attempt_id,answers),'42501');
  });
  await as('authenticated',users[0],()=>deny(()=>begin(other.m,other.r,10)));
 });
 await check('all 162 exact section keys score 6906/6906 through isolated authenticated RPCs',async()=>{
  let sum=0;
  for(let i=0;i<releases.length;i++){
   const {m:lm,r:sr}=releases[i];
   const actor=users[3+(i%4)];
   await enable(lm,sr,true,false);
   await query('insert into studydeck_private.grammar_remaining_audience values($1,$2) on conflict do nothing',[sr.section_id,actor]);
   await as('authenticated',actor,async()=>{
    const a=await begin(lm,sr,100+i);
    const result=await submit(a.attempt_id,correct(unit(lm,sr)));
    assert.equal(result.total_questions,sr.question_count);
    assert.equal(result.band_score,null);
    sum+=result.score;
   });
  }
  assert.equal(sum,6906);
 });
 await check('release metadata tamper, public source drift and disable fail closed',async()=>{
  await query('update studydeck_private.grammar_remaining_release set question_count=question_count-1 where section_id=$1',[r.section_id]);
  await deny(()=>stage(m));await deny(()=>enable(m,r,true,true));
  await query('update studydeck_private.grammar_remaining_release set question_count=$2 where section_id=$1',[r.section_id,r.question_count]);
  const saved=await one('select content v from lessons where id=$1',[m.lesson_id]);
  await query("update lessons set content=(content::jsonb||'{\"changed\":true}'::jsonb)::text where id=$1",[m.lesson_id]);
  await as('authenticated',users[0],()=>deny(()=>get(m,r)));
  await deny(()=>enable(m,r,true,true));
  await enable(m,r,false,false);
  await query('update lessons set content=$2 where id=$1',[m.lesson_id,saved]);
  await as('authenticated',users[0],()=>deny(()=>get(m,r),'42501'));
 });
 await check('existing Nouns independent and reference projection still exact',async()=>{
  assert.equal(await hashRow(nounsId),nounsPub);assert.equal(await projectedHash(),before);
  assert.equal(await one('select count(*)::int v from studydeck_private.grammar_nouns_attempt'),1);
  await as('authenticated',users[0],async()=>{
   const rev=await one('select public.get_grammar_nouns_review($1) v',[nounsAttempt]);
   assert.equal(rev.attempt_id,nounsAttempt);assert.equal(Object.keys(rev.questions).length,49);
  });
 });
 console.log('Completed '+passed+' isolated remaining Grammar groups; no production calls.');
}catch(e){console.error('FAIL '+step+' ('+(e.code??e.name)+')');process.exitCode=1}finally{await db.close()}
