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
    create role legacy_reader;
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
      is_published boolean,review_status text,catalog_access text default 'reference');
    create table public.listening_sections(id text primary key,
      test_id text references public.listening_tests,part_number integer,
      section_title text,section_instruction text,audio_url text,full_transcript text,review_status text,
      created_at timestamptz default now(),catalog_access text default 'reference');
    create table public.listening_questions(id text primary key,
      section_id text references public.listening_sections,question_number integer,
      question_type text,question_text text,options jsonb,correct_answer text,
      alternative_answers jsonb,explanation text,transcript_evidence text,review_status text,
      audio_timestamp_seconds integer default 0,catalog_access text default 'reference');
    insert into public.listening_tests(id,title,total_questions,is_published,review_status) values ('cam17_test1','Synthetic Listening only',40,true,'approved');
    insert into public.listening_sections(id,test_id,part_number,section_title,
      section_instruction,audio_url,full_transcript,review_status)
      select 's'||i,'cam17_test1',i,'Fixture part '||i,'Fixture instructions',
        'https://fixture.invalid/part'||i||'.mp3',
        repeat('Synthetic transcript material intended only for disposable tests. ',6),'approved'
      from generate_series(1,4)i;
    insert into public.listening_questions(id,section_id,question_number,question_type,
      question_text,options,correct_answer,alternative_answers,explanation,transcript_evidence,review_status)
      select 'fixture-q'||i,'s'||(1+(i-1)/10),i,
        case when i=2 then 'multipleChoice' when i=22 then 'matching' else 'gapFill' end,
        'Synthetic prompt '||i,
        case when i in (2,22) then '["A. First","B. Second"]'::jsonb else null end,
        case when i in (2,22) then 'B' else 'sample' end,
        case when i in (2,22) then '["B"]'::jsonb else '["sample variant"]'::jsonb end,
        'Synthetic explanation','Synthetic evidence','approved'
      from generate_series(1,40)i;

    -- Actual reference-role contract and legacy exposure are synthetic fixtures.
    alter table public.listening_tests enable row level security;
    alter table public.listening_sections enable row level security;
    alter table public.listening_questions enable row level security;
    create policy reference_read on public.listening_tests for select to anon,authenticated using(true);
    create policy reference_read on public.listening_sections for select to anon,authenticated using(true);
    create policy reference_read on public.listening_questions for select to anon,authenticated using(true);
    create policy approved_catalog_required on public.listening_tests as restrictive for select to anon,authenticated
      using(is_published and review_status<>'rejected' and (review_status='approved' or catalog_access='reference'));
    create policy approved_catalog_required on public.listening_sections as restrictive for select to anon,authenticated
      using(review_status<>'rejected' and (review_status='approved' or catalog_access='reference')
        and exists(select 1 from public.listening_tests p where p.id=test_id));
    create policy approved_catalog_required on public.listening_questions as restrictive for select to anon,authenticated
      using(review_status<>'rejected' and (review_status='approved' or catalog_access='reference')
        and exists(select 1 from public.listening_sections p where p.id=section_id));
    grant select on public.listening_tests,public.listening_sections,public.listening_questions to anon,authenticated;
    grant select(correct_answer) on public.listening_questions to authenticated;

  `);
  await db.query('insert into auth.users values($1),($2)',[owner,other]);
  await db.exec(await readFile(new URL(
    './listening_scoring_drafts/listening_private_source_v1.sql.pending',import.meta.url),'utf8'));
  const sourceSnapshot=()=>get('select studydeck_private.listening_private_source_snapshot_v1() as value');
  const prepareSource=(sha,questions=40,sections=4)=>get(
    'select studydeck_private.prepare_listening_private_source_v1($1,$2::bigint,$3::bigint) as value',
    [sha,questions,sections]);
  const privateTables=()=>get("select count(*)::integer as value from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace where n.nspname='studydeck_private' and c.relname in ('listening_answer_keys','listening_transcripts')");
  const initialSource=await sourceSnapshot();
  assert.deepEqual(Object.keys(initialSource).sort(),['question_count','section_count','source_sha256']);
  assert.equal(initialSource.question_count,40);assert.equal(initialSource.section_count,4);
  assert.match(initialSource.source_sha256,/^[0-9a-f]{64}$/);
  assert.equal(await privateTables(),0);
  assert.equal(await get("select has_function_privilege('authenticated','studydeck_private.prepare_listening_private_source_v1(text,bigint,bigint)','EXECUTE') as value"),false);
  await assert.rejects(prepareSource('f'.repeat(64)),/snapshot mismatch/);
  await assert.rejects(prepareSource(initialSource.source_sha256,39),/snapshot mismatch/);
  assert.equal(await privateTables(),0);pass();

  // Source drift between the read-only fingerprint and operator confirmation.
  await db.exec("update public.listening_questions set explanation='Synthetic source drift' where question_number=1");
  await assert.rejects(prepareSource(initialSource.source_sha256),/snapshot mismatch/);
  assert.equal(await privateTables(),0);
  await db.exec("update public.listening_questions set explanation='Synthetic explanation' where question_number=1");
  assert.deepEqual(await sourceSnapshot(),initialSource);pass();

  // A partial pre-existing table is not silently completed or replaced.
  await db.exec('create table studydeck_private.listening_answer_keys(question_id text)');
  await assert.rejects(prepareSource(initialSource.source_sha256),/Partial Listening private source/);
  assert.equal(await privateTables(),1);
  await db.exec('drop table studydeck_private.listening_answer_keys');pass();

  // Inherited defaults must abort table creation before any source copy.
  await db.exec('alter default privileges in schema studydeck_private grant select on tables to legacy_reader; grant legacy_reader to authenticated');
  await assert.rejects(prepareSource(initialSource.source_sha256),/private source ACL mismatch/);
  assert.equal(await privateTables(),0);
  await db.exec('revoke legacy_reader from authenticated; alter default privileges in schema studydeck_private revoke select on tables from legacy_reader');pass();

  assert.deepEqual(await prepareSource(initialSource.source_sha256),initialSource);
  assert.equal(await privateTables(),2);
  assert.deepEqual(await prepareSource(initialSource.source_sha256),initialSource);
  assert.equal(await get("select count(*)::integer as value from studydeck_private.listening_answer_keys"),40);
  assert.equal(await get("select count(*)::integer as value from studydeck_private.listening_transcripts"),4);
  // Preparing private source alone is not an ACL or release action.
  assert.equal(await get("select has_column_privilege('anon','public.listening_questions','correct_answer','SELECT') as value"),true);
  assert.equal(await get("select to_regclass('studydeck_private.listening_full_releases') is null as value"),true);
  await db.exec("update studydeck_private.listening_answer_keys set explanation='Synthetic private drift' where question_id='fixture-q1'");
  await assert.rejects(prepareSource(initialSource.source_sha256),/private source parity mismatch/);
  await db.exec("update studydeck_private.listening_answer_keys set explanation='Synthetic explanation' where question_id='fixture-q1'");
  assert.deepEqual(await sourceSnapshot(),initialSource);pass();

  await db.exec(await readFile(new URL(
    './listening_scoring_drafts/listening_reference_acl_v1.sql.pending',import.meta.url),'utf8'));
  const aclSnapshot=()=>get('select studydeck_private.listening_reference_acl_snapshot_v1() as value');
  const restoreAcl=sha=>get('select studydeck_private.restore_listening_reference_acl_v1($1) as value',[sha]);
  const initialAcl=await aclSnapshot();
  assert.match(initialAcl,/^[0-9a-f]{64}$/);
  // Installing the proposal is inert: no option guard or ACL action yet.
  assert.equal(await get("select has_column_privilege('anon','public.listening_questions','correct_answer','SELECT') as value"),true);
  assert.equal(await get("select has_function_privilege('authenticated','studydeck_private.restore_listening_reference_acl_v1(text)','EXECUTE') as value"),false);
  assert.equal(await get("select has_function_privilege('anon','public.listening_reference_options_public_v1(jsonb)','EXECUTE') as value"),false);
  assert.equal(await get("select count(*)::integer as value from pg_catalog.pg_policies where tablename='listening_questions' and policyname='listening_reference_options_guard_v1'"),0);
  await assert.rejects(restoreAcl('f'.repeat(64)),/snapshot mismatch/);
  await assert.rejects(restoreAcl(initialAcl),/option projection requires independent review/);
  assert.equal(await aclSnapshot(),initialAcl);pass();

  const optionSnapshot=()=>get('select studydeck_private.listening_reference_option_snapshot_v1() as value');
  const installGuard=(sha,questions=40,unsafe=0)=>get(
    'select studydeck_private.install_listening_reference_option_guard_v1($1,$2::bigint,$3::bigint) as value',
    [sha,questions,unsafe]);
  assert.deepEqual(await optionSnapshot(),{question_count:40,null_options:38,array_options:2,unsafe_options:0});
  await assert.rejects(installGuard('f'.repeat(64)),/compatibility requires review/);
  await db.query('update public.listening_questions set options=$1::jsonb where question_number=1',[JSON.stringify(['SCORER_ONLY'])]);
  assert.deepEqual(await optionSnapshot(),{question_count:40,null_options:37,array_options:3,unsafe_options:1});
  await assert.rejects(installGuard(await aclSnapshot()),/compatibility requires review/);
  await assert.rejects(installGuard(await aclSnapshot(),40,1),/compatibility requires review/);
  await db.exec("update public.listening_questions set options=null where question_number=1");
  assert.equal(await aclSnapshot(),initialAcl);
  const guardedAcl=await installGuard(initialAcl);
  assert.equal(await aclSnapshot(),guardedAcl);
  assert.equal(await installGuard(guardedAcl),guardedAcl);
  assert.equal(await get("select has_column_privilege('anon','public.listening_questions','correct_answer','SELECT') as value"),true);
  assert.equal(await get("select has_function_privilege('anon','public.listening_reference_options_public_v1(jsonb)','EXECUTE') as value"),true);
  assert.equal(await get("select has_function_privilege('anon','studydeck_private.install_listening_reference_option_guard_v1(text,bigint,bigint)','EXECUTE') as value"),false);pass();

  // Independent inherited grants are not silently modified; the operator
  // step fails atomically and leaves current ACLs unchanged.
  await db.exec('grant select(correct_answer) on public.listening_questions to legacy_reader; grant legacy_reader to authenticated');
  const inheritedAcl=await aclSnapshot();
  await assert.rejects(restoreAcl(inheritedAcl),/effective column projection mismatch/);
  assert.equal(await aclSnapshot(),inheritedAcl);
  await db.exec('revoke legacy_reader from authenticated');pass();

  const hardenedAcl=await restoreAcl(await aclSnapshot());
  assert.equal(await aclSnapshot(),hardenedAcl);
  assert.equal(await restoreAcl(hardenedAcl),hardenedAcl);
  const safeSections='select id,test_id,part_number,section_title,section_instruction,audio_url from public.listening_sections order by part_number';
  const safeQuestions='select id,section_id,question_number,question_type,question_text,options,audio_timestamp_seconds from public.listening_questions order by question_number';
  const ownerSections=(await db.query(safeSections)).rows;
  const ownerQuestions=(await db.query(safeQuestions)).rows;
  for(const role of ['anon','authenticated']){
    await db.exec('reset role; set role '+role);
    assert.equal((await db.query('select test_id,part_number from public.listening_sections')).rows.length,4);
    assert.deepEqual((await db.query(safeSections)).rows,ownerSections);
    assert.deepEqual((await db.query(safeQuestions)).rows,ownerQuestions);
    await assert.rejects(db.query('select * from public.listening_questions'),/permission denied/);
    await assert.rejects(db.query('select correct_answer,alternative_answers,explanation,transcript_evidence from public.listening_questions'),/permission denied/);
    await assert.rejects(db.query('select full_transcript from public.listening_sections'),/permission denied/);
    await assert.rejects(db.query('select * from studydeck_private.listening_answer_keys'),/permission denied/);
    await assert.rejects(db.query('select * from studydeck_private.listening_transcripts'),/permission denied/);
  }
  await db.exec('reset role');
  assert.equal(await get("select has_function_privilege('authenticated','studydeck_private.existing_shared_probe()','EXECUTE') as value"),true);
  assert.equal(await get("select count(*)::integer as value from public.listening_questions"),40);pass();

  // Existing parent visibility and payload quarantine still govern reference
  // views after the column-grant restoration; no approval or media writes.
  await db.exec("update public.listening_tests set review_status='pending',catalog_access='reference'");
  await db.exec('set role anon');
  assert.equal((await db.query(safeSections)).rows.length,4);
  assert.equal((await db.query(safeQuestions)).rows.length,40);
  await db.exec("reset role; update public.listening_tests set catalog_access='hidden'");
  await db.exec('set role authenticated');
  assert.equal((await db.query(safeSections)).rows.length,0);
  assert.equal((await db.query(safeQuestions)).rows.length,0);
  await db.exec("reset role; update public.listening_tests set review_status='approved',catalog_access='reference'");
  for(const unsafe of [
    {answer_key:'synthetic only'},
    [{correct_answer:'synthetic only'}],
    ['SCORER_ONLY'],
    ['{"correct_answer":"synthetic only"}'],
    ['Answer key: synthetic only']
  ]){
    await db.query('update public.listening_questions set options=$1::jsonb where question_number=1',[JSON.stringify(unsafe)]);
    await db.exec('set role anon');
    assert.equal((await db.query(safeQuestions)).rows.length,39);
    await db.exec('reset role');
  }
  await db.exec("update public.listening_questions set options=null where question_number=1");pass();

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
  // Missing or changed private source is never reconstructed from legacy rows.
  await db.exec("update studydeck_private.listening_answer_keys set explanation='Synthetic drift' where question_id='fixture-q1'");
  await assert.rejects(stageCurrent(),/private source missing or drifted/);
  await db.exec("update studydeck_private.listening_answer_keys set explanation='Synthetic explanation' where question_id='fixture-q1'");
  await db.exec("delete from studydeck_private.listening_answer_keys where question_id='fixture-q1'");
  await assert.rejects(stageCurrent(),/private source missing or drifted/);
  await db.exec("insert into studydeck_private.listening_answer_keys select id,correct_answer,alternative_answers,explanation,transcript_evidence from public.listening_questions where id='fixture-q1'");
  await db.exec("update studydeck_private.listening_transcripts set full_transcript='Synthetic drift' where section_id='s1'");
  await assert.rejects(stageCurrent(),/private source missing or drifted/);
  await db.exec("update studydeck_private.listening_transcripts set full_transcript=(select full_transcript from public.listening_sections where id='s1') where section_id='s1'");pass();
  // A leaked private source projection also blocks staging, not only a
  // public legacy grant. The fixture grants/revokes are isolated to this DB.
  await db.exec('grant select(correct_answer) on studydeck_private.listening_answer_keys to authenticated');
  await assert.rejects(stageCurrent(),/key ACL requires separate review/);
  await db.exec('revoke select(correct_answer) on studydeck_private.listening_answer_keys from authenticated');pass();
  await db.exec("update public.listening_sections set full_transcript=repeat('Audio recorded for Cambridge. Topics covered: fixture. ',8) where part_number=1; update studydeck_private.listening_transcripts set full_transcript=(select full_transcript from public.listening_sections where id='s1') where section_id='s1'");
  await assert.rejects(stageCurrent(),/transcript requires review/);
  await db.exec("update public.listening_sections set full_transcript=repeat('Synthetic transcript material intended only for disposable tests. ',6) where part_number=1; update studydeck_private.listening_transcripts set full_transcript=(select full_transcript from public.listening_sections where id='s1') where section_id='s1'");pass();
  await db.exec("grant select(correct_answer) on public.listening_questions to authenticated");
  await assert.rejects(stageCurrent(),/key ACL requires separate review/);
  await db.exec("revoke select(correct_answer) on public.listening_questions from authenticated");pass();
  await db.exec("update public.listening_questions set correct_answer='Z' where question_number=2; update studydeck_private.listening_answer_keys set correct_answer=(select correct_answer from public.listening_questions where id='fixture-q2') where question_id='fixture-q2'");
  await assert.rejects(stageCurrent(),/choice key missing/);
  await db.exec("update public.listening_questions set correct_answer='B' where question_number=2; update studydeck_private.listening_answer_keys set correct_answer=(select correct_answer from public.listening_questions where id='fixture-q2') where question_id='fixture-q2'");pass();
  await db.exec("update public.listening_questions set options='[\"A. First\",\"A. Second\"]' where question_number=2");
  await assert.rejects(stageCurrent(),/option identity/);
  await db.exec("update public.listening_questions set options='[\"A. First\",\"B. Second\"]' where question_number=2");pass();
  await db.exec("update public.listening_questions set correct_answer='A' where question_number=1; update studydeck_private.listening_answer_keys set correct_answer=(select correct_answer from public.listening_questions where id='fixture-q1') where question_id='fixture-q1'");
  await assert.rejects(stageCurrent(),/text key shape/);
  await db.exec("update public.listening_questions set correct_answer='sample' where question_number=1; update studydeck_private.listening_answer_keys set correct_answer=(select correct_answer from public.listening_questions where id='fixture-q1') where question_id='fixture-q1'");pass();
  await db.exec("update public.listening_questions set alternative_answers='[\"Z\"]' where question_number=22; update studydeck_private.listening_answer_keys set alternative_answers=(select alternative_answers from public.listening_questions where id='fixture-q22') where question_id='fixture-q22'");
  await assert.rejects(stageCurrent(),/variant requires review/);
  await db.exec("update public.listening_questions set alternative_answers='[\"B\"]' where question_number=22; update studydeck_private.listening_answer_keys set alternative_answers=(select alternative_answers from public.listening_questions where id='fixture-q22') where question_id='fixture-q22'");pass();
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
  await db.exec("update studydeck_private.listening_answer_keys set transcript_evidence='Synthetic changed evidence' where question_id='fixture-q1'");
  await identity(owner);
  assert.equal(await get(available,[test]),false);
  await assert.rejects(get(review,[a]),/unavailable/);
  assert.deepEqual(await get(evidence),{count:1,latest_score:2,latest_total:40});
  await db.exec("reset role; update studydeck_private.listening_answer_keys set transcript_evidence='Synthetic evidence' where question_id='fixture-q1'");
  await identity(owner);
  assert.equal(await get(available,[test]),true);pass();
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
  // A different disposable state with the historical generic restrictive
  // guard already installed must remain compatible. Do not replace it.
  await db.exec('drop policy listening_reference_options_guard_v1 on public.listening_questions; revoke execute on function public.listening_reference_options_public_v1(jsonb) from anon,authenticated');
  const referenceSql=await readFile(new URL(
    '../supabase/migrations/20261213120638_assessment_security_remediation.sql',import.meta.url),'utf8');
  const payloadStart=referenceSql.indexOf('create function public.question_payload_is_public');
  const payloadEnd=referenceSql.indexOf('revoke all on function public.question_payload_is_public',payloadStart);
  assert(payloadStart>=0&&payloadEnd>payloadStart);
  await db.exec(referenceSql.slice(payloadStart,payloadEnd));
  await db.exec(`
    create policy no_keys_in_listening_options on public.listening_questions as restrictive for select
      to anon,authenticated using(public.question_payload_is_public(options));
  `);
  await assert.rejects(installGuard(await aclSnapshot()),/Existing Listening option guard/);
  const historicalAcl=await restoreAcl(await aclSnapshot());
  assert.equal(await aclSnapshot(),historicalAcl);
  await db.exec('set role authenticated');
  assert.equal((await db.query(safeQuestions)).rows.length,40);
  await assert.rejects(db.query('select correct_answer from public.listening_questions'),/permission denied/);
  await db.exec('reset role');pass();
  console.log('PASS '+cases+' isolated Listening contract groups (synthetic only; no provider or live calls).');
} finally { await db.close(); }
