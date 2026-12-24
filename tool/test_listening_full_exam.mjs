import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';

const db=new PGlite();
const owner='90fd44a9-5a26-4818-b32e-76572ee46276';
const other='a56ccbb3-ead9-43b2-a527-f8500c67f83f';
const test='cam17_test1';
const key='98a777b0-801b-4db7-99ca-0cb35e337129';
const nextKey='ae9918f0-624a-4c7c-b000-1c3ea56e1111';
const id=n=>'fixture-q'+n;
async function get(sql,args) {return (await db.query(sql,args)).rows[0]?.value;}
async function identity(user,consent='yes',anonymous='false') {
  await db.exec('reset role; set role authenticated');
  await db.query("select set_config('request.test.user',$1,false),set_config('request.test.consent',$2,false),set_config('request.test.anonymous',$3,false)",[user,consent,anonymous]);
}
let cases=0;
const pass=()=>{cases++;};
const content='select public.get_listening_full_exam($1) as value';
const available='select public.is_listening_full_exam_available($1) as value';
const begin='select public.begin_listening_full_exam($1,$2::uuid) as value';
const submit='select public.submit_listening_full_exam($1::uuid,$2::jsonb) as value';
const review='select public.get_listening_full_exam_review($1::uuid) as value';
const evidence='select public.get_listening_full_evidence() as value';
const stage='select studydeck_private.stage_listening_full_exam($1,$2,$3) as value';
const hash=()=>get("select studydeck_private.listening_full_hash(studydeck_private.listening_full_catalog('cam17_test1')::text) as value");
const stageCurrent=async()=>get(stage,[await hash(),'a'.repeat(64),'b'.repeat(64)]);

try {
  await db.exec(`
    create role anon;
    create role authenticated;
    create schema auth;
    create schema studydeck_private;
    grant usage on schema studydeck_private to anon,authenticated;
    create function studydeck_private.existing_shared_probe() returns text
      language sql as 'select ''existing''::text';
    grant execute on function studydeck_private.existing_shared_probe() to authenticated;
    alter default privileges in schema studydeck_private
      grant select,insert,update,delete on tables to anon,authenticated;
    alter default privileges in schema studydeck_private
      grant execute on functions to anon,authenticated;
    create table auth.users(id uuid primary key);
    create function auth.uid() returns uuid language sql stable as
      'select nullif(current_setting(''request.test.user'',true),'''')::uuid';
    create function auth.jwt() returns jsonb language sql stable as
      'select jsonb_build_object(''is_anonymous'',coalesce(current_setting(''request.test.anonymous'',true),''false''))';
    create function public.has_current_learner_consent() returns boolean language sql stable as
      'select current_setting(''request.test.consent'',true)=''yes''';
    create table public.listening_tests(id text primary key,title text,total_questions integer,
      is_published boolean,review_status text);
    create table public.listening_sections(id text primary key,
      test_id text references public.listening_tests,part_number integer,
      section_title text,section_instruction text,audio_url text,full_transcript text,review_status text);
    create table public.listening_questions(id text primary key,
      section_id text references public.listening_sections,question_number integer,
      question_type text,question_text text,options jsonb,correct_answer text,
      alternative_answers jsonb,explanation text,transcript_evidence text,review_status text);
    insert into public.listening_tests values ('cam17_test1','Synthetic Listening only',40,true,'approved');
    insert into public.listening_sections
      select 's'||i,'cam17_test1',i,'Fixture part '||i,'Fixture instructions',
        'https://fixture.invalid/part'||i||'.mp3',
        repeat('Synthetic transcript material intended only for disposable tests. ',6),'approved'
      from generate_series(1,4)i;
    insert into public.listening_questions
      select 'fixture-q'||i,'s'||(1+(i-1)/10),i,
        case when i=2 then 'multipleChoice' when i=22 then 'matching' else 'gapFill' end,
        'Synthetic prompt '||i,
        case when i in (2,22) then '["A. First","B. Second"]'::jsonb else null end,
        case when i in (2,22) then 'B' else 'sample' end,
        case when i in (2,22) then '["B"]'::jsonb else '["sample variant"]'::jsonb end,
        'Synthetic explanation','Synthetic evidence','approved'
      from generate_series(1,40)i;
  `);
  await db.query('insert into auth.users values($1),($2)',[owner,other]);
  await db.exec(await readFile(new URL(
    './listening_scoring_drafts/listening_full_exam_v1.sql.pending',import.meta.url),'utf8'));

  // Shared schema usage stays; no private grants despite default privileges.
  assert.equal(await get("select has_schema_privilege('authenticated','studydeck_private','USAGE') as value"),true);
  assert.equal(await get("select has_function_privilege('authenticated','studydeck_private.existing_shared_probe()','EXECUTE') as value"),true);
  for (const role of ['anon','authenticated']) {
    assert.equal(await get("select has_table_privilege($1,'studydeck_private.listening_full_releases','SELECT') as value",[role]),false);
    assert.equal(await get("select has_function_privilege($1,'studydeck_private.stage_listening_full_exam(text,text,text)','EXECUTE') as value",[role]),false);
  } pass();

  await assert.rejects(get(stage,['f'.repeat(64),'a'.repeat(64),'b'.repeat(64)]),/inventory or review mismatch/);pass();
  await db.exec("update public.listening_tests set review_status='pending'");
  await assert.rejects(stageCurrent(),/inventory or review mismatch/);
  await db.exec("update public.listening_tests set review_status='approved'");pass();
  await db.exec("update public.listening_sections set full_transcript=repeat('Audio recorded for Cambridge. Topics covered: fixture. ',8) where part_number=1");
  await assert.rejects(stageCurrent(),/transcript requires review/);
  await db.exec("update public.listening_sections set full_transcript=repeat('Synthetic transcript material intended only for disposable tests. ',6) where part_number=1");pass();
  await db.exec("grant select(correct_answer) on public.listening_questions to authenticated");
  await assert.rejects(stageCurrent(),/key ACL requires separate review/);
  await db.exec("revoke select(correct_answer) on public.listening_questions from authenticated");pass();
  await db.exec("update public.listening_questions set correct_answer='Z' where question_number=2");
  await assert.rejects(stageCurrent(),/choice key missing/);
  await db.exec("update public.listening_questions set correct_answer='B' where question_number=2");pass();
  await db.exec("update public.listening_questions set options='[\"A. First\",\"A. Second\"]' where question_number=2");
  await assert.rejects(stageCurrent(),/option identity/);
  await db.exec("update public.listening_questions set options='[\"A. First\",\"B. Second\"]' where question_number=2");pass();
  await db.exec("update public.listening_questions set correct_answer='A' where question_number=1");
  await assert.rejects(stageCurrent(),/text key shape/);
  await db.exec("update public.listening_questions set correct_answer='sample' where question_number=1");pass();
  await db.exec("update public.listening_questions set alternative_answers='[\"Z\"]' where question_number=22");
  await assert.rejects(stageCurrent(),/variant requires review/);
  await db.exec("update public.listening_questions set alternative_answers='[\"B\"]' where question_number=22");pass();
  const release=await stageCurrent();
  assert.match(release,/^[0-9a-f]{64}$/);
  assert.equal(await stageCurrent(),release);pass();

  await identity(owner);
  assert.equal(await get(available,[test]),false);
  await assert.rejects(get(content,[test]),/unavailable/);
  assert.deepEqual(await get(evidence),{count:0,latest_score:null,latest_total:null});pass();

  await db.exec('reset role');
  await db.query('select studydeck_private.set_listening_full_release($1,true)',[release]);
  await identity(owner);
  assert.equal(await get(available,[test]),false);pass();
  await db.exec('reset role');
  await db.query('select studydeck_private.set_listening_full_audience($1,$2::uuid,true)',[release,owner]);
  await identity(other);
  assert.equal(await get(available,[test]),false);
  await identity(owner,'no');
  assert.equal(await get(available,[test]),false);
  await identity(owner,'yes','true');
  assert.equal(await get(available,[test]),false);pass();
  await identity(owner);
  assert.equal(await get(available,[test]),true);
  assert.equal(await get(available,['cam19_test2']),false);
  const dto=await get(content,[test]);
  assert.equal(dto.sections.length,4);assert.equal(dto.questions.length,40);
  assert.equal(dto.questions[1].options[1].value,'B');
  assert(dto.questions.every(q=>Object.keys(q).sort().join(',')==='id,number,options,prompt,section_id,type'));
  assert(dto.sections.every(s=>Object.keys(s).sort().join(',')==='audio_url,id,instruction,part,title'));
  assert(!JSON.stringify(dto).includes('Synthetic evidence'));pass();

  const a=await get(begin,[test,key]);
  assert.equal(await get(begin,[test,key]),a);
  await assert.rejects(get(review,[a]),/review unavailable/);pass();
  await assert.rejects(get(submit,[a,JSON.stringify({[id(2)]:'C'})]),/Invalid Listening answer fields/);
  await assert.rejects(get(submit,[a,JSON.stringify({unknown:'sample'})]),/Invalid Listening answer fields/);pass();
  const answers={[id(1)]:' SAMPLE VARIANT ',[id(2)]:'B',[id(3)]:'wrong'};
  const result=await get(submit,[a,JSON.stringify(answers)]);
  assert.deepEqual(result,{result_id:a,score:2,total_questions:40,band_score:null,score_origin:'server_exact_v1'});
  assert.deepEqual(await get(submit,[a,JSON.stringify(answers)]),result);
  await assert.rejects(get(submit,[a,'{}']),/replay conflict/);pass();
  const r=await get(review,[a]);
  assert.deepEqual(r.submitted_answers,answers);
  assert.equal(Object.keys(r.questions).length,40);
  assert.equal(Object.keys(r.transcripts).length,4);
  assert.equal(r.questions[id(1)].correct,true);
  assert.equal(r.questions[id(3)].correct,false);
  assert.equal(r.questions[id(4)].correct,false);
  assert.equal(Object.values(r.questions).filter(q=>q.correct).length,2);pass();
  assert.deepEqual(await get(evidence),{count:1,latest_score:2,latest_total:40});pass();

  await db.exec('reset role');
  await db.query('select studydeck_private.set_listening_full_public($1,true)',[release]);
  await identity(other);
  assert.equal(await get(available,[test]),true);
  await assert.rejects(get(review,[a]),/review unavailable/);
  await assert.rejects(get(submit,[a,'{}']),/attempt unavailable/);
  assert.deepEqual(await get(evidence),{count:0,latest_score:null,latest_total:null});
  const otherAttempt=await get(begin,[test,nextKey]);
  const blank=await get(submit,[otherAttempt,'{}']);
  assert.equal(blank.score,0);
  assert.deepEqual(await get(evidence),{count:1,latest_score:0,latest_total:40});pass();

  await db.exec('reset role');
  await db.exec("update public.listening_questions set question_text='Changed source' where question_number=1");
  await identity(owner);
  assert.equal(await get(available,[test]),false);
  await assert.rejects(get(content,[test]),/unavailable/);
  assert.deepEqual(await get(evidence),{count:1,latest_score:2,latest_total:40});pass();
  await db.exec('reset role');
  assert.equal(await get("select count(*)::integer as value from studydeck_private.listening_full_attempts"),2);
  assert.equal(await get("select count(*)::integer as value from public.listening_questions"),40);
  assert.equal(await get("select public_content->>'kind' as value from studydeck_private.listening_full_releases"),'listening');
  pass();
  console.log('PASS '+cases+' isolated Listening contract groups (synthetic only; no provider or live calls).');
} finally { await db.close(); }
