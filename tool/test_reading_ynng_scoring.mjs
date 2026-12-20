// PostgreSQL WASM integration, synthetic fixtures only. No DB URL, remote auth,
// credentials, seed scripts, or downloaded Reading materials are used.
import { readFileSync, readdirSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import assert from 'node:assert/strict';

const modules = resolve(process.env.STUDYDECK_PGLITE_NODE_MODULES ??
  'scratch/phase3-db/node_modules');
const { PGlite } = await import(pathToFileURL(
  resolve(modules, '@electric-sql/pglite/dist/index.js'),
));
const { vector } = await import(pathToFileURL(
  resolve(modules, '@electric-sql/pglite-pgvector/dist/index.js'),
));
const db = new PGlite({ extensions: { vector } });
const root = new URL('../', import.meta.url);
const migrationDir = new URL('supabase/migrations/', root);
const parkedDir = new URL('tool/reading_scoring_drafts/', root);
const parked = [
  '20261220063000_reading_ynng_scoring_opt_in.sql',
  '20261220074600_reading_matching_info_scoring_opt_in.sql',
  '20261220091500_reading_qa_audience.sql',
  '20261220101500_reading_qa_catalog.sql',
];
const liveFiles = readdirSync(migrationDir).filter(f => f.endsWith('.sql'));
assert(!liveFiles.some(f => parked.includes(f)), 'Reading drafts would auto-apply from the migration directory');
assert(!readFileSync(new URL('tool/vercel_build.sh', root), 'utf8')
  .includes('STUDYDECK_READING_QA'), 'The normal Web build must not enable Reading QA');
const readMigration = p => readFileSync(parked.includes(p)
  ? new URL(p + '.pending', parkedDir)
  : new URL(p, migrationDir), 'utf8');
const extension = '20261220063000_reading_ynng_scoring_opt_in.sql';
const matchingExtension = '20261220074600_reading_matching_info_scoring_opt_in.sql';
const matchingId = 'studydeck-synthetic-matching-info-v1';
const labels = ['A','B','C'];
const learnerA = '11111111-1111-4111-8111-111111111111';
const learnerB = '22222222-2222-4222-8222-222222222222';
const testId = 'studydeck-synthetic-ynng-v1';
const regressionId = 'studydeck-synthetic-tfng-v1';
const triad = ['YES', 'NO', 'NOT GIVEN'];
const statements = [
  ['q1', 'The author recommends an evening seed exchange.', 'yes'],
  ['q2', 'The author says that every shelf must be locked during opening hours.', 'No'],
  ['q3', 'The author believes that the exchange will move to Pike Street.', ' NOT GIVEN '],
];
const prompt = 'Consider these claims made by the author of the notice.';
let passed = 0;

async function withRole(owner, sql, params = [], role = owner ? 'authenticated' : 'anon', extraClaims = {}) {
  await db.exec('begin');
  try {
    await db.exec(`set local role ${role}`);
    await db.query("select set_config('request.jwt.claims',$1,true)", [
      JSON.stringify({ sub: owner, role, ...extraClaims }),
    ]);
    const rows = (await db.query(sql, params)).rows;
    await db.exec('commit');
    return rows;
  } catch (error) {
    await db.exec('rollback');
    throw error;
  }
}
const one = async (owner, sql, args) => (await withRole(owner, sql, args))[0].value;
const start = (owner, id = testId) =>
  one(owner, 'select public.begin_reading_attempt($1,gen_random_uuid()) value', [id]);
const submit = (owner, attempt, answers) =>
  one(owner, 'select public.submit_reading_answers($1,$2::jsonb) value',
    [attempt, JSON.stringify(answers)]);
const review = (owner, attempt) =>
  one(owner, 'select public.get_assessment_review($1) value', [attempt]);
const getDto = (owner, id = testId) =>
  one(owner, "select public.get_server_assessment('reading',$1) value", [id]);
const deny = (call, code) => assert.rejects(call, error => error.code === code);
const check = async (label, fn) => {
  await fn();
  passed++;
  console.log('PASS', label);
};
const flag = (field, enabled) => {
  if (!['enabled', 'ynng_enabled'].includes(field)) throw new Error('invalid field fixture');
  return db.query(`update studydeck_private.reading_scoring_tests set ${field}=$1 where test_id=$2`,
    [enabled, testId]);
};

try {
  await db.exec(`
    create role anon nologin; create role authenticated nologin;
    create role service_role nologin bypassrls;
    create schema auth;
    create table auth.users(id uuid primary key, email text, raw_user_meta_data jsonb default '{}');
    create function auth.uid() returns uuid language sql stable as $$
      select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid $$;
    create function auth.jwt() returns jsonb language sql stable as $$
      select nullif(current_setting('request.jwt.claims',true),'')::jsonb $$;
    grant usage on schema public,auth to anon,authenticated,service_role;
    grant execute on function auth.uid(),auth.jwt() to anon,authenticated,service_role;`);
  const files = [...liveFiles, ...parked].sort();
  assert(files.includes(extension));
  for (const f of files.filter(f => f < extension)) await db.exec(readMigration(f));
  for (const [id, email] of [
    [learnerA, 'reader-a@example.invalid'], [learnerB, 'reader-b@example.invalid'],
  ]) {
    await db.query('insert into auth.users(id,email) values($1,$2)', [id,email]);
    await db.query('insert into public.users(id,email) values($1,$2)', [id,email]);
    await db.query(`insert into public.learner_onboarding(user_id,terms_version,privacy_policy_version,
      terms_accepted_at,privacy_accepted_at,age_declaration,age_declaration_at)
      values($1,1,1,now(),now(),'over16_or_guardian_consent',now())`, [id]);
  }
  async function fixture({id, type, choices, qs, html}) {
    await db.query(`insert into public.reading_tests(id,book_series,test_number,title,total_questions,category,review_status)
      values($1,0,1,'StudyDeck synthetic scoring fixture',$2,'test_fixture','approved')`, [id, qs.length]);
    const passage = id + '-notice';
    await db.query(`insert into public.reading_passages(id,test_id,part_number,title,content_html,review_status)
      values($1,$2,1,'Noticeboard',$3,'approved')`,
      [passage,id,html ?? '<p>I recommend our seed exchange, which runs in the evening. We keep the shelves open during opening hours.</p>']);
    for (const [idx, [qid,text,key]] of qs.entries()) {
      await db.query(`insert into public.reading_questions(id,passage_id,question_number,question_type,
        question_text,block_config,review_status) values($1,$2,$3,$4,$5,$6::jsonb,'approved')`,
        [id+'-'+qid,passage,idx+1,type,text,JSON.stringify({ options: choices, instruction: prompt })]);
      await db.query(`insert into studydeck_private.reading_answer_keys(question_id,correct_answer,explanation)
        values($1,$2,'Synthetic editorial commentary.')`, [id+'-'+qid,key]);
    }
    await db.query(`insert into studydeck_private.reading_scoring_tests(test_id,content_version,enabled)
      values($1,'1.0.0',true)`, [id]);
  }
  await fixture({id:testId,type:'ynng',choices:triad,qs:statements});
  await fixture({id:regressionId,type:'tfng',choices:['TRUE','FALSE','NOT GIVEN'],
    qs:[['q1','The exchange operates in the evening.','true']]});
  const oldAttempt = await start(learnerA, regressionId);
  await deny(start(learnerA), '55000');
  await db.exec(readMigration(extension));

  await fixture({id:matchingId,type:'matching-info',choices:labels,html:
    '<p>A The rooftop weather station records wind speed every hour.</p><p>B The courtyard has a sheltered seed library.</p><p>C The workshop loans hand tools until 4 pm.</p>',
    qs:[['q1','Which section mentions a place to borrow tools?',' c '],
        ['q2','Which section describes a place to get seeds?','B'],
        ['q3','Which section describes the recording of wind speed?','A']]});
  await deny(start(learnerA,matchingId),'55000');
  assert(files.includes(matchingExtension));
  assert(files.includes('20261220091500_reading_qa_audience.sql'));
  for (const f of files.filter(f => f > extension)) await db.exec(readMigration(f));

  const [yesId,noId,missingId] = statements.map(([qid]) => testId+'-'+qid);
  await check('upgrade keeps previously enabled YNNG exam blocked until explicitly opted in',async () => {
    const config = (await db.query(`select enabled,ynng_enabled from studydeck_private.reading_scoring_tests
      where test_id=$1`,[testId])).rows[0];
    assert.deepEqual(config,{enabled:true,ynng_enabled:false});
    await deny(start(learnerA), '55000');
    await deny(getDto(null), '55000');
    const q = await withRole(null,'select question_type from public.reading_questions where id=$1',[yesId]);
    assert.deepEqual(q,[{question_type:'ynng'}]); // public approved preview stays readable
  });
  await check('pre-upgrade TFNG attempt still submits unchanged across migration',async () => {
    const score = await submit(learnerA,oldAttempt,{[regressionId+'-q1']:'TRUE'});
    assert.equal(score.score,1);
    assert.equal(score.score_origin,'server_exact_v1');
  });
  await check('per-format opt-in does not override whole-exam disable',async () => {
    await flag('ynng_enabled',true);
    await flag('enabled',false);
    await deny(start(learnerA), '55000');
    await deny(getDto(null), '55000');
    await flag('enabled',true);
  });
  await check('approved DTO carries only fixed choices, never private keys',async () => {
    const value = await getDto(null);
    assert.equal(value.questions.length,3);
    assert(value.questions.every(q=>q.type==='ynng' && JSON.stringify(q.options)===JSON.stringify(triad)));
    assert(!/correct_answer|explanation|editorial commentary|"answer"/i.test(JSON.stringify(value)));
    for (const owner of [null,learnerA,learnerB]) {
      await deny(withRole(owner,"select correct_answer from studydeck_private.reading_answer_keys"),'42501');
      await deny(withRole(owner,"select correct_answer from public.reading_questions"),'42501');
    }
    await deny(start(null),'42501');
  });
  await check('approved exact case-and-trim grading keeps review owner-only and releases after submit',async () => {
    const attempt = await start(learnerA);
    await deny(review(learnerA,attempt),'42501');
    await deny(submit(learnerB,attempt,{}),'42501');
    const answers = {[yesId]:'  yEs ',[noId]:'NO',[missingId]:'not given'};
    const outcome = await submit(learnerA,attempt,answers);
    assert.equal(outcome.score,3);
    assert.equal(outcome.total_questions,3);
    assert.equal(outcome.band_score,null);
    assert.equal(outcome.score_origin,'server_exact_v1');
    assert.deepEqual(await submit(learnerA,attempt,answers),outcome);
    await deny(submit(learnerA,attempt,{}),'23505');
    const cleanReview = await review(learnerA,attempt);
    assert.equal(cleanReview.questions[yesId].answer,'yes');
    await deny(review(learnerB,attempt),'42501');
  });
  await check('TRUE/FALSE aliases, wrong choices and unanswered do not earn credit',async () => {
    const attempt = await start(learnerA);
    const outcome = await submit(learnerA,attempt,{[yesId]:'TRUE',[noId]:'YES'});
    assert.equal(outcome.score,0);
    assert.equal(outcome.total_questions,3);
  });
  await check('missing, blank and noncanonical answer keys are refused',async () => {
    for (const key of [null,'','TRUE','NG']) {
      await db.query('update studydeck_private.reading_answer_keys set correct_answer=$1 where question_id=$2',[key,yesId]);
      await deny(start(learnerA),'55000');
    }
    await db.query("update studydeck_private.reading_answer_keys set correct_answer='yes' where question_id=$1",[yesId]);
  });
  await check('incomplete options, unapproved question and other new formats remain unscoreable',async () => {
    for (const config of [{}, {options:['YES','NO']},{options:['TRUE','FALSE','NOT GIVEN']},
      {options:triad, correct_answer:'YES'}]) {
      await db.query('update public.reading_questions set block_config=$1::jsonb where id=$2',[JSON.stringify(config),yesId]);
      await deny(start(learnerA),'55000');
    }
    await db.query('update public.reading_questions set block_config=$1::jsonb where id=$2',[JSON.stringify({options:triad}),yesId]);
    await db.query("update public.reading_questions set review_status='pending' where id=$1",[yesId]);
    await deny(start(learnerA),'55000');
    await db.query("update public.reading_questions set review_status='approved',question_type='matching-info' where id=$1",[yesId]);
    await deny(start(learnerA),'55000');
    await db.query("update public.reading_questions set question_type='ynng' where id=$1",[yesId]);
  });
  await check('changes or removal of opt-in stop in-flight scoring',async () => {
    const changed = await start(learnerA);
    await db.query("update studydeck_private.reading_answer_keys set correct_answer='no' where question_id=$1",[yesId]);
    await deny(submit(learnerA,changed,{[yesId]:'YES'}),'55000');
    await db.query("update studydeck_private.reading_answer_keys set correct_answer='yes' where question_id=$1",[yesId]);
    const revoked = await start(learnerA);
    await flag('ynng_enabled',false);
    await deny(submit(learnerA,revoked,{[yesId]:'YES'}),'55000');
  });

  const [toolsId,seedsId,windId] = ['q1','q2','q3'].map(qid => matchingId+'-'+qid);
  const matchFlag = enabled => db.query(
    'update studydeck_private.reading_scoring_tests set matching_info_enabled=$1 where test_id=$2',
    [enabled,matchingId]);
  const setMatchOptions = config => db.query(
    'update public.reading_questions set block_config=$1::jsonb where id=$2',
    [JSON.stringify(config),toolsId]);
  const setMatchKey = key => db.query(
    'update studydeck_private.reading_answer_keys set correct_answer=$1 where question_id=$2',
    [key,toolsId]);
  await check('existing Matching Information remains blocked by default and private',async () => {
    const config = (await db.query(
      'select enabled,ynng_enabled,matching_info_enabled from studydeck_private.reading_scoring_tests where test_id=$1',
      [matchingId])).rows[0];
    assert.deepEqual(config,{enabled:true,ynng_enabled:false,matching_info_enabled:false});
    await deny(getDto(null,matchingId),'55000');
    await deny(start(learnerA,matchingId),'55000');
  });
  await check('reviewed synthetic labels go through the current quiz DTO, grade, and private result',async () => {
    await matchFlag(true);
    const value = await getDto(null,matchingId);
    assert.equal(value.questions.length,3);
    assert(value.questions.every(q=>q.type==='matching-info' && JSON.stringify(q.options)===JSON.stringify(labels)));
    assert(!/correct_answer|explanation|editorial commentary|"answer"/i.test(JSON.stringify(value)));
    const attempt = await start(learnerA,matchingId);
    await deny(review(learnerA,attempt),'42501');
    await deny(submit(learnerB,attempt,{}),'42501');
    const answers = {[toolsId]:' C ',[seedsId]:'A'};
    const outcome = await submit(learnerA,attempt,answers);
    assert.equal(outcome.score,1);
    assert.equal(outcome.total_questions,3);
    assert.equal(outcome.band_score,null);
    assert.deepEqual(await submit(learnerA,attempt,answers),outcome);
    assert.equal((await review(learnerA,attempt)).questions[windId].answer,'A');
    await deny(review(learnerB,attempt),'42501');
  });
  await check('legacy nested labels, malformed choices and unsupported keys do not become scoreable',async () => {
    for (const config of [
      {}, {studydeck_question:{sectionOptions:labels}}, {sectionLabels:labels},
      {options:null}, {options:[]}, {options:'ABC'}, {options:['A']},
      {options:['A','C']}, {options:['A','B','B']}, {options:['A','B',{id:'C',text:'C'}]},
      {options:labels, correct_answer:'C'},
    ]) {
      await setMatchOptions(config);
      await deny(getDto(null,matchingId),'55000');
      await deny(start(learnerA,matchingId),'55000');
    }
    await setMatchOptions({options:labels});
    for (const key of [null,'','D','A, C','A/B','AC']) {
      await setMatchKey(key);
      await deny(start(learnerA,matchingId),'55000');
    }
    await setMatchKey('C');
    await db.query("update public.reading_questions set question_text=' ' where id=$1",[toolsId]);
    await deny(getDto(null,matchingId),'55000');
    await db.query("update public.reading_questions set question_text='Which section mentions a place to borrow tools?' where id=$1",[toolsId]);
  });
  await check('revoking Matching Information blocks an in-flight attempt',async () => {
    const attempt = await start(learnerA,matchingId);
    await matchFlag(false);
    await deny(submit(learnerA,attempt,{[toolsId]:'C'}),'55000');
    await deny(start(learnerA,matchingId),'55000');
  });

  const qaId='studydeck-synthetic-qa-audience-v1';
  const qaQ=qaId+'-q1';
  const payload={[qaQ]:'TRUE'};
  const key='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const sameAttempt=()=>one(learnerA,'select public.begin_reading_attempt($1,$2::uuid) value',[qaId,key]);
  const list=async (owner, claims={})=>
    (await withRole(owner,"select public.list_server_assessments('reading') value",[],undefined,claims))[0].value.map(row=>row.id);
  const qaList=async (owner, claims={})=>
    (await withRole(owner,'select public.list_reading_qa_assessments() value',[],undefined,claims))[0].value;
  const member=()=>db.query('insert into studydeck_private.reading_qa_members(test_id,learner_id) values($1,$2)',[qaId,learnerA]);
  await fixture({id:qaId,type:'tfng',choices:['TRUE','FALSE','NOT GIVEN'],
    qs:[['q1','The exchange operates in the evening.','true']]});
  await db.query('insert into studydeck_private.reading_qa_tests(test_id) values($1)',[qaId]);

  await check('enabled QA test without members stays out of the public catalog',async()=>{
    for(const owner of [null,learnerA,learnerB]) {
      const ids=await list(owner);
      assert(ids.includes(regressionId) && !ids.includes(qaId));
      assert.equal((await getDto(owner,regressionId)).questions.length,1);
      await deny(getDto(owner,qaId),'55000');
    }
    await deny(start(learnerB,qaId),'55000');
  });
  await check('membership permits only scoped RPCs and never exposes raw catalog or keys',async()=>{
    await member();
    assert((await list(learnerA)).includes(qaId));
    assert(!(await list(learnerB)).includes(qaId));
    assert(!(await list(learnerA,{is_anonymous:true})).includes(qaId));
    await deny(qaList(null),'42501');
    assert.deepEqual(await qaList(learnerB),[]);
    assert.deepEqual(await qaList(learnerA,{is_anonymous:true}),[]);
    const qaRows=await qaList(learnerA);
    assert.deepEqual(qaRows.map(row=>row.id),[qaId]);
    assert.deepEqual(Object.keys(qaRows[0]).sort(),['id','title','total_questions']);
    const dto=await getDto(learnerA,qaId);
    assert.equal(dto.questions.length,1);
    assert(!/correct_answer|editorial commentary|"answer"/i.test(JSON.stringify(dto)));
    await deny(getDto(learnerB,qaId),'55000');
    await deny(withRole(learnerA,"select public.get_server_assessment('reading',$1)",[qaId],
      'authenticated',{is_anonymous:true}),'55000');
    await deny(withRole(learnerA,'select public.begin_reading_attempt($1,gen_random_uuid())',[qaId],
      'authenticated',{is_anonymous:true}),'42501');
    for(const owner of [null,learnerA,learnerB]) {
      for(const [table,id] of [['reading_tests',qaId],['reading_passages',qaId+'-notice'],['reading_questions',qaQ]]) {
        assert.deepEqual(await withRole(owner,'select id from public.'+table+' where id=$1',[id]),[]);
      }
      await deny(withRole(owner,'select learner_id from studydeck_private.reading_qa_members'),'42501');
      await deny(withRole(owner,'select test_id from studydeck_private.reading_qa_tests'),'42501');
      await deny(withRole(owner,'select correct_answer from studydeck_private.reading_answer_keys'),'42501');
    }
  });
  let attempt,pending,outcome;
  const result=(owner)=>withRole(owner,'select score::int from public.reading_results where id=$1',[outcome.result_id]);
  await check('member scores and reads only their own submitted attempt',async()=>{
    attempt=await sameAttempt();
    assert.equal(await sameAttempt(),attempt);
    await deny(review(learnerA,attempt),'42501');
    await deny(submit(learnerB,attempt,payload),'42501');
    outcome=await submit(learnerA,attempt,payload);
    assert.equal(outcome.score,1);
    assert.equal(outcome.band_score,null);
    assert.deepEqual(await result(learnerA),[{score:1}]);
    assert.deepEqual(await result(learnerB),[]);
    assert.equal((await review(learnerA,attempt)).questions[qaQ].answer,'true');
    await deny(review(learnerB,attempt),'42501');
    pending=await start(learnerA,qaId);
  });
  const blocked=async()=>{
    assert(!(await list(learnerA)).includes(qaId));
    assert.deepEqual(await qaList(learnerA),[]);
    await deny(getDto(learnerA,qaId),'55000');
    await deny(start(learnerA,qaId),'55000');
    await deny(sameAttempt(),'55000');
    await deny(submit(learnerA,pending,payload),'55000');
    await deny(submit(learnerA,attempt,payload),'55000');
    await deny(review(learnerA,attempt),'42501');
    assert.deepEqual(await result(learnerA),[]);
    assert.equal((await db.query('select count(*)::int as n from public.reading_results where id=$1',
      [outcome.result_id])).rows[0].n,1);
  };
  await check('membership removal hides result, blocks review/replay and stops an outstanding attempt',async()=>{
    await db.query('delete from studydeck_private.reading_qa_members where test_id=$1 and learner_id=$2',[qaId,learnerA]);
    await blocked();
  });
  await check('whole-test off also revokes QA output and never restores raw browsing',async()=>{
    await member();
    await db.query('update studydeck_private.reading_scoring_tests set enabled=false where test_id=$1',[qaId]);
    await blocked();
    assert.deepEqual(await withRole(null,'select id from public.reading_tests where id=$1',[qaId]),[]);
  });
  console.log(`${passed} PostgreSQL WASM Reading scoring groups passed (synthetic only)`);
} finally {
  await db.close();
}
