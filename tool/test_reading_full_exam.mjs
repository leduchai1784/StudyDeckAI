import assert from 'node:assert/strict';
import { readFile, writeFile } from 'node:fs/promises';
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

try {
  await db.exec(`
    create role anon;
    create role authenticated;
    create schema auth;
    create schema studydeck_private;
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
  const picks = {[id(1)]:'TRUE',[id(2)]:process.env.READING_SYNTHETIC_CONTRACT_OUT ? 'OAK BRIDGE' : ' OAK BRIDGE ',[id(33)]:'A'};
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
