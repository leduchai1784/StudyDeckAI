// Exercises the real assessment RPCs on a disposable PostgreSQL WASM DB.
// Never uses app assets, a database URL, production data or credentials.
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const read = url => readFileSync(url, 'utf8');
const pilot = JSON.parse(read(new URL('fixtures/reading_original_pilot/repair_cafe.json', import.meta.url)));
const choiceSet = ['TRUE', 'FALSE', 'NOT GIVEN'];
const a = '11111111-1111-4111-8111-111111111111';
const b = '22222222-2222-4222-8222-222222222222';
const modes = ['correct_answer', 'answer', 'explanation', 'evidence'];

const modules = resolve(process.env.STUDYDECK_PGLITE_NODE_MODULES ??
  'scratch/phase3-db/node_modules');
const { PGlite } = await import(pathToFileURL(resolve(modules, '@electric-sql/pglite/dist/index.js')));
const { vector } = await import(pathToFileURL(resolve(modules, '@electric-sql/pglite-pgvector/dist/index.js')));
const db = new PGlite({ extensions: { vector } });

async function as(owner, sql, params = []) {
  const role = owner ? 'authenticated' : 'anon';
  await db.exec('begin');
  try {
    await db.exec('set local role ' + role);
    await db.query("select set_config('request.jwt.claims',$1,true)", [
      JSON.stringify({ sub: owner, role }),
    ]);
    const rows = (await db.query(sql, params)).rows;
    await db.exec('commit');
    return rows;
  } catch (err) {
    await db.exec('rollback');
    throw err;
  }
}
const one = async (...args) => (await as(...args))[0].value;
const deny = (promise, code) => assert.rejects(promise, error => error.code === code);
const dto = owner => one(owner, "select public.get_server_assessment('reading',$1) value", [pilot.id]);
const start = owner => one(owner, 'select public.begin_reading_attempt($1,gen_random_uuid()) value', [pilot.id]);
const submit = (owner, attempt, answers) =>
  one(owner, 'select public.submit_reading_answers($1,$2::jsonb) value', [attempt, JSON.stringify(answers)]);
const review = (owner, attempt) =>
  one(owner, 'select public.get_assessment_review($1) value', [attempt]);
function assertPublic(value) {
  if (!value || typeof value !== 'object') return;
  for (const [key, entry] of Object.entries(value)) {
    assert(!modes.includes(key), 'Private key or explanation in learner prompt: ' + key);
    assertPublic(entry);
  }
}
let passed = 0;
async function check(label, run) {
  await run();
  passed++;
  console.log('PASS', label);
}

try {
  await check('published-form questions have unique IDs and reviewed passage evidence', () => {
    assert.equal(pilot.questions.length, 5);
    assert.equal(new Set(pilot.questions.map(q => q.id)).size, pilot.questions.length);
    assert.deepEqual(pilot.questions.map(q => q.key), ['TRUE','FALSE','TRUE','FALSE','NOT GIVEN']);
    for (const q of pilot.questions) {
      assert(q.prompt.trim());
      assert(q.explanation.trim());
      assert(q.evidence.trim());
      assert(pilot.passage.paragraphs[q.paragraph]?.includes(q.evidence));
    }
  });
  await db.exec('create role anon nologin; create role authenticated nologin;' +
    'create role service_role nologin bypassrls; create schema auth;' +
    "create table auth.users(id uuid primary key, email text, raw_user_meta_data jsonb default '{}');" +
    "create function auth.uid() returns uuid language sql stable as $$ select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid $$;" +
    "create function auth.jwt() returns jsonb language sql stable as $$ select nullif(current_setting('request.jwt.claims',true),'')::jsonb $$;" +
    'grant usage on schema public,auth to anon,authenticated,service_role;' +
    'grant execute on function auth.uid(),auth.jwt() to anon,authenticated,service_role;');
  const dir = new URL('../supabase/migrations/', import.meta.url);
  for (const name of readdirSync(dir).filter(f => f.endsWith('.sql')).sort()) {
    await db.exec(read(new URL(name, dir)));
  }
  for (const [id,email] of [[a,'reading-a@example.invalid'],[b,'reading-b@example.invalid']]) {
    await db.query('insert into auth.users(id,email) values($1,$2)',[id,email]);
    await db.query('insert into public.users(id,email) values($1,$2)',[id,email]);
    await db.query('insert into public.learner_onboarding(user_id,terms_version,privacy_policy_version,' +
      'terms_accepted_at,privacy_accepted_at,age_declaration,age_declaration_at)' +
      " values($1,1,1,now(),now(),'over16_or_guardian_consent',now())",[id]);
  }
  await db.query('insert into public.reading_tests(id,book_series,test_number,title,total_questions,category,review_status)' +
    " values($1,0,1,$2,$3,$4,'pending')", [pilot.id,pilot.title,pilot.questions.length,pilot.category]);
  const escape = s => s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
  await db.query('insert into public.reading_passages(id,test_id,part_number,title,content_html,review_status)' +
    " values($1,$2,1,$3,$4,'pending')", [
      pilot.passage.id,pilot.id,pilot.passage.title,pilot.passage.paragraphs.map(p=>'<p>'+escape(p)+'</p>').join(''),
    ]);
  for (const [idx,q] of pilot.questions.entries()) {
    await db.query('insert into public.reading_questions(id,passage_id,question_number,question_type,question_text,block_config,review_status)' +
      " values($1,$2,$3,'tfng',$4,$5::jsonb,'pending')", [q.id,pilot.passage.id,idx+1,q.prompt,
        JSON.stringify({options:choiceSet,instruction:'Read the notice. Choose TRUE, FALSE or NOT GIVEN.'})]);
    await db.query('insert into studydeck_private.reading_answer_keys(question_id,correct_answer,explanation)' +
      ' values($1,$2,$3)',[q.id,q.key,q.explanation]);
  }
  await check('a draft with private keys alone cannot be attempted', async () => {
    await deny(dto(a),'55000');
    await deny(start(a),'55000');
  });

  // These transitions execute in the disposable in-memory DB only. There is
  // intentionally no production seed script, migration or activation command.
  await db.query("update public.reading_tests set review_status='approved' where id=$1",[pilot.id]);
  await db.query("update public.reading_passages set review_status='approved' where id=$1",[pilot.passage.id]);
  await db.query("update public.reading_questions set review_status='approved' where passage_id=$1",[pilot.passage.id]);
  await db.query('insert into studydeck_private.reading_scoring_tests(test_id,content_version,enabled) values($1,$2,false)',
    [pilot.id,pilot.content_version]);
  await check('content approval without scoring opt-in stays unscoreable', async () => {
    await deny(dto(a),'55000');
    await deny(start(a),'55000');
  });
  await db.query('update studydeck_private.reading_scoring_tests set enabled=true where test_id=$1',[pilot.id]);
  await check('learner DTO has real passage/questions/options but no keys or rationale', async () => {
    const visible = await dto(a);
    assertPublic(visible);
    assert.equal(visible.questions.length,pilot.questions.length);
    const printed = JSON.stringify(visible);
    assert(printed.includes(pilot.passage.paragraphs[0]));
    assert(!printed.includes(pilot.questions[0].explanation));
    for (const q of visible.questions) {
      assert.equal(q.type,'tfng');
      assert.deepEqual(q.options,choiceSet);
      assert(pilot.questions.some(item => printed.includes(item.prompt) && item.id === q.id));
    }
    for (const owner of [null,a,b]) {
      await deny(as(owner,'select correct_answer from studydeck_private.reading_answer_keys'),'42501');
      await deny(as(owner,'select correct_answer from public.reading_questions'),'42501');
    }
    await deny(start(null),'42501');
  });
  await check('exact score, blank and wrong deductions, retry and owner-only post-submit review', async () => {
    const attempt = await start(a);
    await deny(review(a,attempt),'42501');
    const answers = Object.fromEntries(pilot.questions.map(q => [q.id,q.key]));
    delete answers[pilot.questions[2].id];
    answers[pilot.questions[1].id] = 'TRUE';
    await deny(submit(b,attempt,answers),'42501');
    const result = await submit(a,attempt,answers);
    assert.equal(result.score,3);
    assert.equal(result.total_questions,5);
    assert.equal(result.score_origin,'server_exact_v1');
    assert.equal(result.band_score,null);
    assert.deepEqual(await submit(a,attempt,answers),result);
    await deny(review(b,attempt),'42501');
    const resultReview = await review(a,attempt);
    for (const q of pilot.questions) {
      assert.equal(resultReview.questions[q.id].answer,q.key);
      assert.equal(resultReview.questions[q.id].explanation,q.explanation);
    }
    const retry = await start(a);
    assert.notEqual(retry,attempt);
    const full = await submit(a,retry,Object.fromEntries(pilot.questions.map(q => [q.id,q.key])));
    assert.equal(full.score,5);
  });
  await check('scoring fails closed when any private key is missing',async () => {
    await db.query('delete from studydeck_private.reading_answer_keys where question_id=$1',[pilot.questions[0].id]);
    await deny(start(a),'55000');
  });
  console.log(passed + ' original Reading pilot groups passed (in-memory only)');
} finally {
  await db.close();
}
