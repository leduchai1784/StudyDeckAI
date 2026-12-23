import assert from 'node:assert/strict';
import { readFile, writeFile } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';

const db = new PGlite();
const owner = '90fd44a9-5a26-4818-b32e-76572ee46276';
const other = 'a56ccbb3-ead9-43b2-a527-f8500c67f83f';
const key = '98a777b0-801b-4db7-99ca-0cb35e337129';
const test = 'cam-15-4';
const id = n => `${test}_q${n}`;

async function get(sql, args) {
  return (await db.query(sql, args)).rows[0]?.value;
}
async function identity(user, consent = 'yes', anonymous = 'false') {
  await db.exec('reset role; set role authenticated');
  await db.query(
    "select set_config('request.test.user', $1, false), set_config('request.test.consent',$2,false), set_config('request.test.anonymous',$3,false)",
    [user, consent, anonymous],
  );
}

const fixtureSchema = `
    create role anon;
    create role authenticated;
    create schema auth;
    create schema studydeck_private;
    -- Match the live shared schema, and exercise explicit revokes against
    -- direct default grants on new Reading objects. Existing access must stay.
    grant usage on schema studydeck_private to anon, authenticated;
    create function studydeck_private.existing_shared_probe() returns text
      language sql as 'select ''existing''::text';
    revoke all on function studydeck_private.existing_shared_probe() from public, anon;
    grant execute on function studydeck_private.existing_shared_probe() to authenticated;
    alter default privileges in schema studydeck_private
      grant select, insert, update, delete on tables to anon, authenticated;
    alter default privileges in schema studydeck_private
      grant execute on functions to anon, authenticated;
    create table auth.users(id uuid primary key);
    create function auth.uid() returns uuid language sql stable as
      'select nullif(current_setting(''request.test.user'', true), '''')::uuid';
    create function auth.jwt() returns jsonb language sql stable as
      'select jsonb_build_object(''is_anonymous'', coalesce(current_setting(''request.test.anonymous'',true),''false''))';
    create function public.has_current_learner_consent() returns boolean language sql stable as
      'select current_setting(''request.test.consent'',true) = ''yes''';
    create table public.reading_tests (id text primary key, category text, total_questions integer);
    create table public.reading_passages (id text primary key,
      test_id text references public.reading_tests, part_number integer, title text, content_html text);
    create table public.reading_questions (id text primary key,
      passage_id text references public.reading_passages, question_number integer, question_type text,
      question_text text, group_id text, group_html text, question_html text);
`;

// Collect the effective rights of every newly created private Reading object,
// not merely ACL text/direct grants. Schema USAGE alone is not object access.
async function assertReleaseAcl(db) {
  const rows = (await db.query(`
    select r.rolname as role_name, c.relname, c.relrowsecurity,
      has_table_privilege(r.rolname,c.oid,'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER') as table_access,
      has_any_column_privilege(r.rolname,c.oid,'SELECT, INSERT, UPDATE, REFERENCES') as column_access
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
      cross join pg_roles r
    where n.nspname='studydeck_private' and c.relname like 'reading_full_%'
      and c.relkind='r' and r.rolname in ('anon','authenticated')
  `)).rows;
  assert.equal(rows.length,6);
  assert(rows.every(row=>row.relrowsecurity && !row.table_access && !row.column_access));
  const functions = (await db.query(`
    select has_function_privilege(r.rolname,p.oid,'EXECUTE') as can_execute
    from pg_proc p join pg_namespace n on n.oid=p.pronamespace cross join pg_roles r
    where n.nspname='studydeck_private' and
      (p.proname like 'reading_full_%' or p.proname like 'set_reading_full_%'
       or p.proname='stage_reading_full_exam') and r.rolname in ('anon','authenticated')
  `)).rows;
  assert.equal(functions.length,18);
  assert(functions.every(row=>!row.can_execute));
  const publicFunctions = (await db.query(`
    select r.rolname, has_function_privilege(r.rolname,p.oid,'EXECUTE') as can_execute
    from pg_proc p join pg_namespace n on n.oid=p.pronamespace cross join pg_roles r
    where n.nspname='public' and p.proname in
      ('get_reading_full_exam','begin_reading_full_exam','submit_reading_full_exam','get_reading_full_exam_review')
      and r.rolname in ('anon','authenticated')
  `)).rows;
  assert.equal(publicFunctions.length,8);
  assert(publicFunctions.every(row=>row.can_execute === (row.rolname==='authenticated')));
  const unchanged = (await db.query(`select
    has_schema_privilege('anon','studydeck_private','USAGE') as anon_usage,
    has_schema_privilege('authenticated','studydeck_private','USAGE') as auth_usage,
    has_function_privilege('authenticated','studydeck_private.existing_shared_probe()','EXECUTE') as existing_auth,
    has_function_privilege('anon','studydeck_private.existing_shared_probe()','EXECUTE') as existing_anon
  `)).rows[0];
  assert.deepEqual(unchanged,{anon_usage:true,auth_usage:true,existing_auth:true,existing_anon:false});
}

try {
  await db.exec(fixtureSchema);
  await db.exec(`
    insert into public.reading_tests values ('cam-15-4','owner_reading_preview_v1',40);
    insert into public.reading_passages
      select 'part' || i, 'cam-15-4', i, 'Synthetic Part '||i, '<p>Original test fixture</p>' from generate_series(1,3) i;
    insert into public.reading_questions
      select 'cam-15-4_q'||i, 'part'||least(1+(i-1)/13,3), i,
        case when i=2 then 'fill-blank' when i=33 then 'multiple-choice'
             when i=36 then 'ynng' else 'tfng' end,
        'Fixture prompt', null, null, null from generate_series(1,40) i;
  `);
  await db.query('insert into auth.users values ($1),($2)', [owner, other]);
  await db.exec(await readFile(new URL(
    './reading_scoring_drafts/20261221013000_reading_full_exam_v1.sql.pending', import.meta.url), 'utf8'));
  await assertReleaseAcl(db);

  const catalogHash = await get(`
    select studydeck_private.reading_full_fingerprints(studydeck_private.reading_full_catalog($1)) as value`, [test]);
  const answerMap = {};
  for (let i = 1; i <= 40; i++) {
    answerMap[id(i)] = {
      answer: i === 2 ? 'bridge' : i === 33 ? 'B' : i === 36 ? 'YES' : 'TRUE',
      alternatives: i === 2 ? ['oak bridge'] : [],
      options: i === 33 ? [{value:'A',label:'A. One'}, {value:'B',label:'B. Two'}] : null,
      explanation: 'Private synthetic explanation',
    };
  }
  const stage = 'select studydeck_private.stage_reading_full_exam($1::jsonb,$2::jsonb,$3) as value';
  const args = [JSON.stringify(catalogHash), JSON.stringify(answerMap), 'a'.repeat(64)];
  await assert.rejects(get(stage, ['{}', args[1], args[2]]), /inventory mismatch/);
  const missing = {...answerMap};
  delete missing[id(40)];
  await assert.rejects(get(stage, [args[0], JSON.stringify(missing), args[2]]), /inventory mismatch/);
  const release = await get(stage, args);
  assert.equal(await get(stage, args), release);
  assert.match(release, /^[a-f0-9]{64}$/);

  const content = 'select public.get_reading_full_exam($1) as value';
  const begin = 'select public.begin_reading_full_exam($1,$2) as value';
  const submit = 'select public.submit_reading_full_exam($1,$2::jsonb) as value';
  const review = 'select public.get_reading_full_exam_review($1) as value';
  const activation = 'select studydeck_private.set_reading_full_release($1,$2)';
  const allow = 'select studydeck_private.set_reading_full_audience($1,$2,$3)';
  const openPublic = 'select studydeck_private.set_reading_full_public($1,$2)';
  await identity(owner);
  await assert.rejects(get(content, [test]), /unavailable/);
  await assert.rejects(get(activation, [release,true]), /permission denied/);
  await assert.rejects(get(allow, [release, owner, true]), /permission denied/);
  await assert.rejects(get(openPublic, [release, true]), /permission denied/);
  await assert.rejects(db.query('select * from studydeck_private.reading_full_releases'),
    /permission denied/);

  await db.exec('reset role');
  await assert.rejects(db.query(activation, ['c'.repeat(64),true]), /hash mismatch/);
  await db.query(allow, [release, owner, true]);
  await db.query(activation, [release,true]);
  await db.exec('set role anon');
  await assert.rejects(get(content, [test]), /permission denied/);
  await identity(owner, 'no');
  await assert.rejects(get(content, [test]), /consent required/);
  await identity(owner, 'yes', 'true');
  await assert.rejects(get(content, [test]), /consent required/);

  await identity(other);
  await assert.rejects(get(content, [test]), /unavailable/);
  await assert.rejects(get(begin, [test,key]), /unavailable/);
  await identity(owner);
  const advertised = await get(content, [test]);
  assert.equal(advertised.sections.length, 3);
  assert.equal(advertised.questions.length, 40);
  assert.deepEqual(Object.keys(advertised.questions[32]).sort(),
    ['id','number','options','prompt','type']);
  assert.equal(advertised.questions[32].options.length, 2);
  assert.doesNotMatch(JSON.stringify(advertised), /explanation|alternatives|"answer"/);
  assert.equal(advertised.questions[39].id, id(40));
  await assert.rejects(get(content, ['cam-15-3']), /unavailable/);

  const attempt = await get(begin, [test, key]);
  assert.equal(await get(begin, [test, key]), attempt);
  await assert.rejects(get(review, [attempt]), /review unavailable/);
  await assert.rejects(get(submit, [attempt, JSON.stringify({unknown:'TRUE'})]),
    /Invalid Reading answer fields/);
  const picks = {[id(1)]:'TRUE',[id(2)]:' OAK BRIDGE ',[id(33)]:'A'};
  const result = await get(submit, [attempt, JSON.stringify(picks)]);
  assert.equal(result.score, 2);
  assert.equal(result.total_questions, 40);
  assert.equal(result.band_score, null);
  assert.deepEqual(await get(submit, [attempt, JSON.stringify(picks)]), result);
  await assert.rejects(get(submit, [attempt, JSON.stringify({})]), /replay conflict/);
  const reviewed = await get(review, [attempt]);
  assert.deepEqual(reviewed.submitted_answers, picks);
  assert.deepEqual(reviewed.questions[id(2)].alternatives, ['oak bridge']);

  await identity(other);
  await assert.rejects(get(review, [attempt]), /review unavailable/);
  await assert.rejects(get(submit, [attempt, JSON.stringify(picks)]), /attempt unavailable/);
  await identity(owner, 'no');
  await assert.rejects(get(review, [attempt]), /consent required/);

  await db.exec('reset role');
  await db.query(allow, [release, owner, false]);
  await identity(owner);
  await assert.rejects(get(review, [attempt]), /unavailable/);
  await db.exec('reset role');
  await db.query(allow, [release, owner, true]);
  await db.query(openPublic, [release, true]);
  await identity(other);
  assert.equal((await get(content, [test])).questions.length, 40);
  await assert.rejects(get(review, [attempt]), /review unavailable/);
  await db.exec('reset role');
  await db.query(openPublic, [release, false]);
  await identity(other);
  await assert.rejects(get(content, [test]), /unavailable/);
  await db.exec('reset role');
  await db.query('update public.reading_questions set question_text = $1 where id = $2',
    ['Public content changed',id(40)]);
  await identity(owner);
  await assert.rejects(get(content, [test]), /unavailable/);
  await assert.rejects(get(review, [attempt]), /unavailable/);
  await db.exec('reset role');
  await db.query(activation, [release,false]);
  if (process.env.READING_SYNTHETIC_CONTRACT_OUT) {
    // This file contains only fixture data created above, never uploaded keys.
    await writeFile(process.env.READING_SYNTHETIC_CONTRACT_OUT,
      JSON.stringify({advertised, attempt, picks, result, reviewed}),
      {flag:'wx',mode:0o600});
  }
  console.log('PASS: exact inventory, private keys, off-by-default activation, auth/consent, 40-question grading, idempotency, review, and source drift');
} finally {
  await db.close();
}

// Exercise the real *offline* source projection against the same SQL and the
// operator preflight, in memory only. The subprocess output is captured and
// never printed; do not expose content, answer keys or raw SQL errors on failure.
async function exerciseSourceCatalog() {
  const sourceDb = new PGlite();
  let step = 'source preparation';
  try {
    const exact = JSON.parse(execFileSync('python', ['-c', `
import json
from prepare_reading_full_exam import SOURCE, TEST_ID, prepare_private
from prepare_reading_import import prepare
source = SOURCE.read_bytes()
hashes, answers, meta = prepare_private(source, optional_prefix=False)
rows = prepare([exam for exam in json.loads(source) if exam['testId'] == TEST_ID])
print(json.dumps({'hashes': hashes, 'answers': answers, 'meta': meta, 'rows': rows}))
`], {cwd: new URL('.', import.meta.url), encoding: 'utf8',
      maxBuffer: 4 * 1024 * 1024, stdio: ['ignore','pipe','pipe']}));
    const getSource = async (sql, args) => (await sourceDb.query(sql, args)).rows[0]?.value;
    step = 'local fixture schema';
    await sourceDb.exec(fixtureSchema);
    await sourceDb.exec('revoke execute on function public.has_current_learner_consent() from public, anon; grant execute on function public.has_current_learner_consent() to authenticated');
    await sourceDb.query('insert into auth.users values ($1),($2)', [owner, other]);
    await sourceDb.query('insert into public.reading_tests select id,category,total_questions from jsonb_to_recordset($1::jsonb) as t(id text,category text,total_questions integer)', [JSON.stringify(exact.rows.reading_tests)]);
    await sourceDb.query('insert into public.reading_passages select id,test_id,part_number,title,content_html from jsonb_to_recordset($1::jsonb) as t(id text,test_id text,part_number integer,title text,content_html text)', [JSON.stringify(exact.rows.reading_passages)]);
    await sourceDb.query('insert into public.reading_questions select id,passage_id,question_number,question_type,question_text,group_id,group_html,question_html from jsonb_to_recordset($1::jsonb) as t(id text,passage_id text,question_number integer,question_type text,question_text text,group_id text,group_html text,question_html text)', [JSON.stringify(exact.rows.reading_questions)]);
    step = 'operator preflight fingerprint parity';
    const preflight = await sourceDb.exec(await readFile(new URL(
      './reading_scoring_drafts/reading_full_exam_preflight.sql', import.meta.url), 'utf8'));
    const preflightRows = preflight.flatMap(result => result.rows);
    assert.deepEqual(preflightRows.find(row => row.prerequisites)?.prerequisites, {
      private_schema_exists: true, test_table_exists: true, passage_table_exists: true,
      question_table_exists: true, authenticated_can_check_consent: true,
      anon_can_check_consent: false, anonymous_private_schema_usage: true,
      authenticated_private_schema_usage: true,
    });
    assert.deepEqual(preflightRows.find(row => row.reading_catalog_fingerprints)
      ?.reading_catalog_fingerprints, exact.hashes);
    step = 'source-derived private release';
    await sourceDb.exec(await readFile(new URL(
      './reading_scoring_drafts/20261221013000_reading_full_exam_v1.sql.pending', import.meta.url), 'utf8'));
    await assertReleaseAcl(sourceDb);
    const release = await getSource('select studydeck_private.stage_reading_full_exam($1::jsonb,$2::jsonb,$3) as value',
      [JSON.stringify(exact.hashes), JSON.stringify(exact.answers), exact.meta.source_sha256]);
    assert.match(release, /^[a-f0-9]{64}$/);
    const setIdentity = async user => {
      await sourceDb.exec('reset role; set role authenticated');
      await sourceDb.query("select set_config('request.test.user',$1,false), set_config('request.test.consent','yes',false), set_config('request.test.anonymous','false',false)", [user]);
    };
    const content = 'select public.get_reading_full_exam($1) as value';
    const begin = 'select public.begin_reading_full_exam($1,$2) as value';
    const submit = 'select public.submit_reading_full_exam($1,$2::jsonb) as value';
    const review = 'select public.get_reading_full_exam_review($1) as value';
    step = 'off-by-default audience';
    await setIdentity(owner);
    await assert.rejects(getSource(content, [test]), /unavailable/);
    await sourceDb.exec('reset role');
    await sourceDb.query('select studydeck_private.set_reading_full_audience($1,$2,true)', [release, owner]);
    await sourceDb.query('select studydeck_private.set_reading_full_release($1,true)', [release]);
    await setIdentity(other);
    await assert.rejects(getSource(content, [test]), /unavailable/);
    await setIdentity(owner);
    step = 'public contract';
    const advertised = await getSource(content, [test]);
    assert.equal(advertised.sections.length, 3);
    assert.equal(advertised.questions.length, 40);
    assert.deepEqual(advertised.questions.map(q => q.id), Array.from({length:40}, (_,i) => id(i+1)));
    for (const q of advertised.questions) {
      assert.deepEqual(Object.keys(q).sort(), ['id','number','options','prompt','type']);
      if (q.options) {
        assert.deepEqual(q.options, exact.answers[q.id].options);
        for (const opt of q.options) assert.deepEqual(Object.keys(opt).sort(), ['label','value']);
      }
    }
    step = 'all 40 canonical keys and owner review';
    const picks = Object.fromEntries(Object.entries(exact.answers).map(([qid, v]) => [qid, v.answer]));
    const attempt = await getSource(begin, [test, key]);
    await assert.rejects(getSource(review, [attempt]), /review unavailable/);
    const result = await getSource(submit, [attempt, JSON.stringify(picks)]);
    assert.equal(result.score, 40);
    assert.equal(result.total_questions, 40);
    assert.equal(result.band_score, null);
    const reviewed = await getSource(review, [attempt]);
    assert.deepEqual(reviewed.submitted_answers,picks);
    assert.equal(Object.keys(reviewed.questions).length,40);
    step = 'conservative alternative forms';
    const alternatives = Object.entries(exact.answers).filter(([,v]) => v.alternatives.length > 0);
    assert.equal(alternatives.length, 2);
    assert(alternatives.every(([,v]) => v.alternatives.length === 2));
    // The canonical 40/40 result above already includes one prefixed form per
    // question. Exercise both remaining explicitly listed forms independently.
    for (const [index, submissionKey] of [
      [0,'98a777b0-801b-4db7-99ca-0cb35e337130'],
      [1,'98a777b0-801b-4db7-99ca-0cb35e337131'],
    ]) {
      const alternatePicks = Object.fromEntries(alternatives.map(([qid,v]) => [
        qid, ` ${v.alternatives[index].toUpperCase()} `,
      ]));
      const alternateAttempt = await getSource(begin, [test,submissionKey]);
      assert.equal((await getSource(submit,[alternateAttempt,JSON.stringify(alternatePicks)])).score,2);
    }
    step = 'unreviewed bare stems';
    const barePicks = Object.fromEntries(alternatives.map(([qid,v]) => [
      qid, v.answer.split(' ').at(-1),
    ]));
    const bareAttempt = await getSource(begin,[test,'98a777b0-801b-4db7-99ca-0cb35e337132']);
    assert.equal((await getSource(submit,[bareAttempt,JSON.stringify(barePicks)])).score,0);
    step = 'blank attempt and cross-account review';
    const blank = await getSource(begin,[test,'98a777b0-801b-4db7-99ca-0cb35e337133']);
    assert.equal((await getSource(submit,[blank,'{}'])).score,0);
    await setIdentity(other);
    await assert.rejects(getSource(review,[attempt]),/review unavailable/);
    console.log('PASS: source-derived preflight equality, 3 passages/40 questions, 40/40 canonical, 4/4 additional explicit alternatives, 0/2 unreviewed bare stems, 0/40 blank, owner-only review. No live database used; optional prefixes not approved.');
  } catch (_) {
    // Raw subprocess, SQL or assertion errors can contain source content.
    throw new Error(`Offline source fixture failed at ${step}; source details suppressed.`);
  } finally {
    await sourceDb.close();
  }
}

await exerciseSourceCatalog();

// A third-party/default grant inherited through a group cannot be removed by
// revoking the app role's direct ACL. The migration must roll back its own
// objects instead of revoking someone else's shared schema/group privileges.
for (const granted of ['tables','functions']) {
  const inheritedDb = new PGlite();
  try {
    await inheritedDb.exec(fixtureSchema);
    await inheritedDb.exec(`create role inherited_reading_acl;
      grant inherited_reading_acl to authenticated;
      alter default privileges in schema studydeck_private grant
        ${granted==='tables'?'SELECT ON TABLES':'EXECUTE ON FUNCTIONS'} to inherited_reading_acl;`);
    const releaseSql = await readFile(new URL(
      './reading_scoring_drafts/20261221013000_reading_full_exam_v1.sql.pending', import.meta.url), 'utf8');
    await assert.rejects(inheritedDb.exec(releaseSql), /Reading private ACL mismatch/);
    // The migration's transaction is now aborted; release all of its objects.
    await inheritedDb.exec('rollback');
    const unchanged = (await inheritedDb.query(`select
      to_regclass('studydeck_private.reading_full_releases') is null as no_table,
      to_regprocedure('public.get_reading_full_exam(text)') is null as no_rpc,
      has_schema_privilege('authenticated','studydeck_private','USAGE') as usage,
      has_function_privilege('authenticated','studydeck_private.existing_shared_probe()','EXECUTE') as existing_auth
    `)).rows[0];
    assert.deepEqual(unchanged,{no_table:true,no_rpc:true,usage:true,existing_auth:true});
    console.log('PASS: inherited private '+granted+' grant aborts only the Reading release.');
  } finally {
    await inheritedDb.close();
  }
}
