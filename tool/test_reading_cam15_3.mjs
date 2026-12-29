import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';

const source = 'c7a57b4d777e004d71413b7f1c18f40e18b2d5338dc9108ca124e2c969c7d17b';
const exam = 'cam-15-3';
const catalogPin = '74dca6e9be93c857af788061e25b80c066989cb88bf163ac64837ea60ed5ebde';
const releasePin = 'ea9225f33a979ef3d10cb7c2533ca95ec81b7d08a03e2ec5190543ce35624f4c';
const priorQ6OnlyReleasePin = '49ee770d77c9e1325d4bdf6f4e8de670ebba6be742d4aad47236d8df130b0be8';
const supersededReleasePin = '23aac363225eab66015b11fa0470843c1a9c8eec7b29472a276650090832d90a';
const oldExam = 'cam-15-4';
const owner = '90fd44a9-5a26-4818-b32e-76572ee46276';
const other = 'a56ccbb3-ead9-43b2-a527-f8500c67f83f';
const key = n => '98a777b0-801b-4db7-99ca-0cb35e3371' + String(n).padStart(2, '0');
const id = n => exam + '_q' + n;
const db = new PGlite();
const schema = `
  create role anon; create role authenticated;
  create schema auth; create schema studydeck_private;
  grant usage on schema studydeck_private to anon, authenticated;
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
    'select current_setting(''request.test.consent'',true) = ''yes''';
  create table public.reading_tests (id text primary key, category text, total_questions integer);
  create table public.reading_passages (id text primary key, test_id text references public.reading_tests,
    part_number integer, title text, content_html text);
  create table public.reading_questions (id text primary key, passage_id text references public.reading_passages,
    question_number integer, question_type text, question_text text, group_id text,
    group_html text, question_html text, block_config jsonb);
`;
const pending = new URL('./reading_scoring_drafts/cam15_3_exact_v1.sql.pending', import.meta.url);
const v1 = new URL('./reading_scoring_drafts/20261221013000_reading_full_exam_v1.sql.pending', import.meta.url);
const get = async (sql, args, connection = db) => (await connection.query(sql, args)).rows[0]?.value;
const identity = async (user, consent = 'yes', anonymous = 'false') => {
  await db.exec('reset role; set role authenticated');
  await db.query("select set_config('request.test.user',$1,false),set_config('request.test.consent',$2,false),set_config('request.test.anonymous',$3,false)", [user, consent, anonymous]);
};
const content = 'select public.get_reading_cam15_3_exam($1) as value';
const begin = 'select public.begin_reading_cam15_3_exam($1,$2) as value';
const submit = 'select public.submit_reading_cam15_3_exam($1,$2::jsonb) as value';
const review = 'select public.get_reading_cam15_3_exam_review($1) as value';
const stage = 'select studydeck_private.stage_reading_cam15_3_exam($1::jsonb,$2::jsonb,$3) as value';
const activate = 'select studydeck_private.set_reading_cam15_3_release($1,$2)';
const allow = 'select studydeck_private.set_reading_cam15_3_audience($1,$2,$3)';

async function insertRows(rows) {
  for (const [table, columns] of [
    ['reading_tests','id text,category text,total_questions integer'],
    ['reading_passages','id text,test_id text,part_number integer,title text,content_html text'],
    ['reading_questions','id text,passage_id text,question_number integer,question_type text,question_text text,group_id text,group_html text,question_html text,block_config jsonb'],
  ]) {
    await db.query('insert into public.' + table + ' select * from jsonb_to_recordset($1::jsonb) as t('+columns+')',
      [JSON.stringify(rows[table])]);
  }
}

let step = 'private source preparation';
try {
  // Captured only in memory. Never print the subprocess output or raw errors.
  const exact = JSON.parse(execFileSync('python', ['-c', `
import json
from prepare_reading_cam15_3 import SOURCE, prepare_private
from prepare_reading_full_exam import prepare_private as before
from prepare_reading_import import prepare
raw = SOURCE.read_bytes()
fingerprints, answers, rows, meta = prepare_private(raw)
old_fingerprints, old_answers, old_meta = before(raw)
old_rows = prepare([exam for exam in json.loads(raw) if exam['testId'] == 'cam-15-4'])
source_exam = next(exam for exam in json.loads(raw) if exam['testId'] == 'cam-15-3')
source_q6 = next(q for part in source_exam['passages'] for q in part['questions'] if int(q.get('number',q['id'])) == 6)
source_q34 = next(q for part in source_exam['passages'] for q in part['questions'] if int(q.get('number',q['id'])) == 34)
print(json.dumps({'fingerprints': fingerprints, 'answers': answers, 'rows': rows,
  'meta': meta, 'old_fingerprints': old_fingerprints, 'old_answers': old_answers,
  'old_rows': old_rows, 'old_meta': old_meta, 'original_q6_explanation': source_q6['explanation'],
  'original_q34_explanation': source_q34['explanation']}))
`], {cwd: new URL('.',import.meta.url), encoding:'utf8', maxBuffer:4*1024*1024,
    stdio:['ignore','pipe','pipe']}));
  assert.equal(exact.meta.source_sha256, source);
  assert.equal(exact.meta.mapped_questions, 40);
  step = 'fixture schema and actual source projections';
  await db.exec(schema);
  await db.query('insert into auth.users values ($1),($2)',[owner,other]);
  await insertRows(exact.old_rows);
  await insertRows(exact.rows);
  step = 'preserve existing cam-15-4 v1 release and receipt';
  await db.exec(await readFile(v1,'utf8'));
  const oldRelease = await get('select studydeck_private.stage_reading_full_exam($1::jsonb,$2::jsonb,$3) as value',
    [JSON.stringify(exact.old_fingerprints),JSON.stringify(exact.old_answers),source]);
  await db.query('select studydeck_private.set_reading_full_audience($1,$2,true)',[oldRelease,owner]);
  await db.query('select studydeck_private.set_reading_full_release($1,true)',[oldRelease]);
  await identity(owner);
  const oldAttempt = await get('select public.begin_reading_full_exam($1,$2) as value',[oldExam,key(0)]);
  const oldResult = await get('select public.submit_reading_full_exam($1,$2::jsonb) as value',[oldAttempt,'{}']);
  assert.equal(oldResult.score,0);
  await db.exec('reset role');
  const existingDef = await get("select pg_get_functiondef('public.submit_reading_full_exam(uuid,jsonb)'::regprocedure) as value");
  step = 'distinct pending SQL and source fingerprint equality';
  await db.exec(await readFile(pending,'utf8'));
  assert.equal(await get("select pg_get_functiondef('public.submit_reading_full_exam(uuid,jsonb)'::regprocedure) as value"),existingDef);
  assert.deepEqual(await get('select studydeck_private.reading_cam15_3_fingerprints(studydeck_private.reading_cam15_3_catalog($1)) as value',[exam]),exact.fingerprints);
  // Exact hash computation is a candidate fingerprint only, never approval.
  const catalogSha = await get('select studydeck_private.reading_cam15_3_hash(studydeck_private.reading_cam15_3_catalog($1)::text) as value',[exam]);
  const args = [JSON.stringify(exact.fingerprints),JSON.stringify(exact.answers),source];
  await assert.rejects(get(stage,[args[0],args[1],'a'.repeat(64)]),/inventory mismatch/);
  const missing = {...exact.answers}; delete missing[id(40)];
  await assert.rejects(get(stage,[args[0],JSON.stringify(missing),source]),/inventory mismatch/);
  // Both superseded maps are rejected with the exact same source and keys.
  const priorQ6Only = structuredClone(exact.answers);
  priorQ6Only[id(34)].explanation = exact.original_q34_explanation;
  assert.equal(await get(
    'select studydeck_private.reading_cam15_3_hash(jsonb_build_array($1::text,$2::text,$3::jsonb)::text) as value',
    [source,catalogSha,JSON.stringify(priorQ6Only)]),priorQ6OnlyReleasePin);
  await assert.rejects(get(stage,[args[0],JSON.stringify(priorQ6Only),source]),/candidate fingerprint mismatch/);
  const superseded = structuredClone(priorQ6Only);
  superseded[id(6)].explanation = exact.original_q6_explanation;
  assert.equal(await get(
    'select studydeck_private.reading_cam15_3_hash(jsonb_build_array($1::text,$2::text,$3::jsonb)::text) as value',
    [source,catalogSha,JSON.stringify(superseded)]),supersededReleasePin);
  await assert.rejects(get(stage,[args[0],JSON.stringify(superseded),source]),/candidate fingerprint mismatch/);
  const changed = structuredClone(exact.answers);
  changed[id(14)].answer = changed[id(14)].options.find(o=>o.value!==changed[id(14)].answer).value;
  // A different but structurally valid key cannot create the initial release.
  await assert.rejects(get(stage,[args[0],JSON.stringify(changed),source]),/candidate fingerprint mismatch/);
  const row = (await db.query('select block_config from public.reading_questions where id=$1',[id(14)])).rows[0];
  await db.query("update public.reading_questions set block_config = block_config || '{\"qa_changed\":true}'::jsonb where id=$1",[id(14)]);
  const changedFingerprint = await get('select studydeck_private.reading_cam15_3_fingerprints(studydeck_private.reading_cam15_3_catalog($1)) as value',[exam]);
  await assert.rejects(get(stage,[JSON.stringify(changedFingerprint),args[1],source]),/candidate fingerprint mismatch/);
  await db.query('update public.reading_questions set block_config=$1::jsonb where id=$2',[JSON.stringify(row.block_config),id(14)]);
  const release = await get(stage,args);
  assert.equal(catalogSha,catalogPin);
  assert.equal(release,releasePin);
  assert.equal(await get(stage,args),release);
  assert.match(release,/^[a-f0-9]{64}$/);
  const pins = {catalogSha,release};
  console.log('Candidate fingerprints (not approved): '+JSON.stringify(pins));
  step = 'private ACL, consent, disabled and wrong exam';
  const acls = (await db.query(`
    select c.relrowsecurity, has_table_privilege(r.rolname,c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') as table_access,
      has_any_column_privilege(r.rolname,c.oid,'SELECT,INSERT,UPDATE,REFERENCES') as column_access
    from pg_class c join pg_namespace n on n.oid=c.relnamespace cross join pg_roles r
    where n.nspname='studydeck_private' and c.relname like 'reading_cam15_3_%'
      and c.relkind='r' and r.rolname in ('anon','authenticated')
  `)).rows;
  assert.equal(acls.length,6);
  assert.ok(acls.every(row=>row.relrowsecurity&&!row.table_access&&!row.column_access));
  assert.equal(await get("select to_regprocedure('studydeck_private.set_reading_cam15_3_public(text,boolean)') is null as value"),true);
  await identity(owner);
  await assert.rejects(get(content,[exam]),/unavailable/);
  await assert.rejects(db.query(activate,[release,true]),/permission denied/);
  await assert.rejects(db.query('select * from studydeck_private.reading_cam15_3_releases'),/permission denied/);
  await db.exec('reset role');
  await assert.rejects(db.query(activate,['a'.repeat(64),true]),/hash mismatch/);
  await db.query(allow,[release,owner,true]);
  await db.query(activate,[release,true]);
  await db.exec('set role anon');
  await assert.rejects(get(content,[exam]),/permission denied/);
  await identity(owner,'no');
  await assert.rejects(get(content,[exam]),/consent required/);
  await identity(owner,'yes','true');
  await assert.rejects(get(content,[exam]),/consent required/);
  await identity(other);
  await assert.rejects(get(content,[exam]),/unavailable/);
  await identity(owner);
  await assert.rejects(get(content,[oldExam]),/unavailable/);
  await assert.rejects(get('select public.get_reading_full_exam($1) as value',[exam]),/unavailable/);
  const dto = await get(content,[exam]);
  assert.equal(dto.release_sha,release);
  assert.equal(dto.sections.length,3);
  assert.deepEqual(dto.questions.map(q=>q.id),Array.from({length:40},(_,i)=>id(i+1)));
  for (const q of dto.questions) {
    assert.deepEqual(Object.keys(q).sort(),['id','number','options','prompt','type']);
    if (q.options) assert.deepEqual(q.options,exact.answers[q.id].options);
  }
  assert.deepEqual(dto.questions[13].options.map(x=>x.value),['i','ii','iii','iv','v','vi','vii','viii','ix','x']);
  assert.deepEqual(dto.questions[26].options.map(x=>x.value),['A','B','C','D','E','F']);
  assert.doesNotMatch(JSON.stringify(dto),/"answer"|"explanation"|"alternatives"/);
  step = '40 canonical keys, blank, mixed wrong, replay, review';
  const picks = Object.fromEntries(Object.entries(exact.answers).map(([qid,v])=>[qid,v.answer]));
  const attempt = await get(begin,[exam,key(1)]);
  assert.equal(await get(begin,[exam,key(1)]),attempt);
  await assert.rejects(get(review,[attempt]),/review unavailable/);
  await assert.rejects(get(submit,[attempt,JSON.stringify({[id(1)]:'YES'})]),/Invalid Reading answer fields/);
  await assert.rejects(get(submit,[attempt,JSON.stringify({[id(14)]:'A'})]),/Invalid Reading answer fields/);
  await assert.rejects(get(submit,[attempt,JSON.stringify({[id(27)]:'Z'})]),/Invalid Reading answer fields/);
  const result = await get(submit,[attempt,JSON.stringify(picks)]);
  assert.equal(result.score,40);
  assert.equal(result.total_questions,40);
  assert.equal(result.band_score,null);
  assert.equal(result.release_sha,release);
  assert.equal(result.score_origin,'server_exact_cam15_3_pending_v1');
  assert.deepEqual(await get(submit,[attempt,JSON.stringify(picks)]),result);
  await assert.rejects(get(submit,[attempt,'{}']),/replay conflict/);
  const reviewed = await get(review,[attempt]);
  assert.equal(reviewed.release_sha,release);
  assert.equal(Object.keys(reviewed.questions).length,40);
  assert.deepEqual(reviewed.submitted_answers,picks);
  const blank = await get(begin,[exam,key(2)]);
  assert.equal((await get(submit,[blank,'{}'])).score,0);
  const otherChoice = n => exact.answers[id(n)].options.find(o=>o.value!==picks[id(n)]).value;
  const mixed = {[id(1)]:picks[id(1)],[id(14)]:otherChoice(14),
    [id(27)]:otherChoice(27),[id(32)]:picks[id(32)]};
  const mixedAttempt = await get(begin,[exam,key(3)]);
  assert.equal((await get(submit,[mixedAttempt,JSON.stringify(mixed)])).score,2);
  await identity(other);
  await assert.rejects(get(review,[attempt]),/review unavailable/);
  await assert.rejects(get(submit,[attempt,JSON.stringify(picks)]),/attempt unavailable/);
  await identity(owner,'no');
  await assert.rejects(get(review,[attempt]),/consent required/);
  step = 'old release is intact, scope revocation and public catalog drift';
  await identity(owner);
  assert.deepEqual(await get('select public.submit_reading_full_exam($1,$2::jsonb) as value',[oldAttempt,'{}']),oldResult);
  await db.exec('reset role');
  await db.query(allow,[release,owner,false]);
  await identity(owner);
  await assert.rejects(get(review,[attempt]),/unavailable/);
  await db.exec('reset role');
  await db.query(allow,[release,owner,true]);
  await db.query("update public.reading_questions set block_config = block_config || '{\"qa_drift\":true}'::jsonb where id=$1",[id(14)]);
  await identity(owner);
  await assert.rejects(get(content,[exam]),/unavailable/);
  await assert.rejects(get(review,[attempt]),/unavailable/);
  assert.deepEqual(await get('select public.submit_reading_full_exam($1,$2::jsonb) as value',[oldAttempt,'{}']),oldResult);
  await db.exec('reset role');
  assert.equal(await get('select count(*)::int as value from studydeck_private.reading_cam15_3_attempts where score is not null'),3);
  assert.equal(await get('select count(*)::int as value from studydeck_private.reading_full_attempts where score is not null'),1);
  console.log('PASS: exact source, distinct v1, Roman/shared banks, 40/40, 0/40, 2/40, ownership/consent/replay/ACL/config drift');
} catch (err) {
  // A failed assertion/SQL error may include source answers or text.
  console.error('FAILED pending fixture at '+step+'; source details suppressed; code='+String(err.code??err.name));
  process.exitCode = 1;
} finally {
  await db.close();
}

// Inherited grants must fail the *new* transaction, without revoking any
// shared grants or changing existing cam-15-4 objects.
for (const granted of ['tables','functions']) {
  const isolated = new PGlite();
  try {
    await isolated.exec(schema);
    await isolated.exec(await readFile(v1,'utf8'));
    await isolated.exec(`create role inherited_cam153;
      grant inherited_cam153 to authenticated;
      alter default privileges in schema studydeck_private grant
        ${granted==='tables'?'SELECT ON TABLES':'EXECUTE ON FUNCTIONS'} to inherited_cam153;`);
    await assert.rejects(isolated.exec(await readFile(pending,'utf8')),/Reading private ACL mismatch/);
    await isolated.exec('rollback');
    const retained = (await isolated.query(`select
      to_regclass('studydeck_private.reading_cam15_3_releases') is null as new_absent,
      to_regprocedure('public.get_reading_cam15_3_exam(text)') is null as new_rpc_absent,
      to_regclass('studydeck_private.reading_full_releases') is not null as old_present,
      to_regprocedure('public.get_reading_full_exam(text)') is not null as old_rpc_present,
      has_schema_privilege('authenticated','studydeck_private','USAGE') as schema_usage`)).rows[0];
    assert.deepEqual(retained,{new_absent:true,new_rpc_absent:true,old_present:true,old_rpc_present:true,schema_usage:true});
    console.log('PASS: inherited '+granted+' grant aborts cam-15-3 only');
  } finally {
    await isolated.close();
  }
}
