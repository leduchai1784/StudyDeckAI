// Disposable PostgreSQL WASM only; no URL, credentials or network transport.
import { readFileSync, readdirSync, mkdirSync, writeFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import { vector } from '../scratch/phase3-db/node_modules/@electric-sql/pglite-pgvector/dist/index.js';
const root = new URL('../', import.meta.url);
const read = p => readFileSync(new URL(p, root), 'utf8');
const db = new PGlite({ extensions: { vector } });
const A = '11111111-1111-4111-8111-111111111111', B = '22222222-2222-4222-8222-222222222222';
const checks = [];
async function as(owner, sql, params = [], role = 'authenticated', extraClaims = {}) {
  await db.exec('begin');
  try {
    await db.exec(`set local role ${role}`);
    await db.query("select set_config('request.jwt.claims',$1,true)", [JSON.stringify({ sub: owner, role, ...extraClaims })]);
    const rows = (await db.query(sql, params)).rows;
    await db.exec('commit'); return rows;
  } catch (e) { await db.exec('rollback'); throw e; }
}
async function check(name, fn) {
  try { await fn(); checks.push({ name, pass: true }); console.log('PASS', name); }
  catch (e) { checks.push({ name, pass: false, code: e.code ?? 'assertion' }); console.log('FAIL', name, e.code ?? e.message); }
}
const deny = async (owner, sql, params = [], code = '42501', role = 'authenticated') => {
  await assert.rejects(as(owner, sql, params, role), e => e.code === code);
};
const begin = async (kind, id, unit = null, owner = A) =>
  (await as(owner, 'select public.begin_assessment_attempt($1,$2,gen_random_uuid(),$3) id', [kind, id, unit]))[0].id;
const submit = async (id, answers, owner = A) =>
  (await as(owner, 'select public.submit_assessment_answers($1,$2::jsonb) value', [id, JSON.stringify(answers)]))[0].value;
const review = async (id, owner = A) =>
  (await as(owner, 'select public.get_assessment_review($1) value', [id]))[0].value;
try {
  await db.exec(`create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
    create schema auth; create table auth.users(id uuid primary key,email text,raw_user_meta_data jsonb default '{}');
    create function auth.uid() returns uuid language sql stable as $$select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid$$;
    create function auth.jwt() returns jsonb language sql stable as $$select nullif(current_setting('request.jwt.claims',true),'')::jsonb$$;
    grant usage on schema public,auth to anon,authenticated,service_role;
    grant execute on function auth.uid(),auth.jwt() to anon,authenticated,service_role;`);
  // Exact proposed Cloud package excludes unrelated typed identity migration.
  const migrations = readdirSync(new URL('supabase/migrations/', root))
    .filter(p => p.endsWith('.sql') && !p.includes('typed_content_identity')).sort();
  // Reproduce current deployed order, including its quota migration before pending files.
  const applied = migrations.filter(p => /initial_schema|learner_onboarding|learner_profile_integrity|ai_chat_quota/.test(p));
  for (const file of applied) await db.exec(read('supabase/migrations/' + file));
  await db.exec(read('supabase/seed.sql'));
  const plan = JSON.parse(read('scratch/content-publish/plan.json'));
  for (const batch of plan) await db.exec(read('scratch/content-publish/' + batch.file));
  await db.exec(read('tool/publish_learning_catalog_finish.sql'));
  await db.exec(`insert into auth.users(id,email) values('${A}','a@example.invalid'),('${B}','b@example.invalid');
    insert into public.users(id,email) select id,email from auth.users;
    insert into public.learner_onboarding(user_id,terms_version,privacy_policy_version,terms_accepted_at,
      privacy_accepted_at,age_declaration,age_declaration_at)
      select id,1,1,now(),now(),'over16_or_guardian_consent',now() from public.users;
    insert into public.listening_results(user_id,test_id,correct_count,total_count) values('${B}','demo-city-listening',1,1);
    insert into public.reading_results(user_id,test_id,score,total_questions) values('${B}','demo-city-reading',1,1);
    insert into public.learning_logs(user_id,activity_type,is_correct) values('${B}','quiz_attempt',true);
    grant select(content) on public.lessons to anon,authenticated;
    grant select(correct_answer) on public.questions to anon,authenticated;
    grant insert(score),update(score) on public.reading_results to authenticated;
    grant insert(band_score),update(band_score) on public.listening_results to authenticated;`);
  const tables = (await db.query("select tablename from pg_tables where schemaname='public' order by tablename")).rows.map(x => x.tablename);
  const before = {};
  for (const t of tables) before[t] = (await db.query(`select to_jsonb(x) row from public.${t} x order by 1`)).rows;
  await db.exec(`create schema supabase_migrations;
    create table supabase_migrations.schema_migrations(version text primary key,name text,statements text[]);
    insert into supabase_migrations.schema_migrations(version) values
      ('20261212044447'),('20261212150900'),('20261212160000'),('20261214033009');`);
  const backup = await db.dumpDataDir();
  await db.exec(read('docs/phase3/PROPOSED_CLOUD_APPLY.sql'));
  await check('exact_atomic_cloud_package_and_ledger',async () => {
    assert.equal((await db.query('select count(*)::int n from supabase_migrations.schema_migrations')).rows[0].n,7);
    assert.equal((await db.query("select to_regclass('studydeck_private.content_identity') is null v")).rows[0].v,true);
    await assert.rejects(db.exec(read('docs/phase3/PROPOSED_CLOUD_APPLY.sql')),/ledger changed/);
    await db.exec('rollback');
  });
  await check('deployed_order_upgrade_preserves_every_existing_field', async () => {
    for (const t of tables) {
      const rows = (await db.query(`select to_jsonb(x)-'review_status'-'score_origin' row from public.${t} x order by 1`)).rows;
      assert.deepEqual(rows, before[t], t);
    }
  });
  for (const owner of [null, A, B]) {
    const role = owner ? 'authenticated' : 'anon';
    await check(role + '_' + (owner ?? 'guest') + '_raw_keys_and_composite_denied', async () => {
      for (const sql of ['select content from public.lessons', 'select to_jsonb(l) from public.lessons l',
        'select correct_answer from public.questions', 'select correct_answer,explanation from public.reading_questions',
        'select correct_answer,alternative_answers,explanation,transcript_evidence from public.listening_questions',
        'select full_transcript from public.listening_sections', 'select * from studydeck_private.reading_attempts',
        'select target_text from public.dictation_sentences', 'select target_word from public.ipa_questions',
        "select studydeck_private.assessment_source('grammar','x','y')"])
        await deny(owner, sql, [], '42501', role);
    });
  }
  await check('all_four_published_courses_and_71_lessons_remain_visible_without_approving_translations', async () => {
    const courses = await as(null, "select id,topic,review_status from public.courses where topic like 'studydeck.catalog.v1.%'", [], 'anon');
    assert.equal(courses.length, 4); assert(courses.every(c => c.review_status === 'pending'));
    let count = 0;
    for (const c of courses) {
      const rows = (await as(null, 'select public.get_catalog_lessons($1,0,50) value', [c.id], 'anon'))[0].value;
      count += rows.length;
      for (const row of rows) {
        const doc = JSON.parse(row.content);
        assert(!/"(?:correctIndex|correct_answer|explanation|full_transcript)"\s*:/.test(row.content));
        if (c.topic.endsWith('ielts_open')) assert(doc.payload.words.every(w => w.review_status === 'pending'));
      }
    }
    assert.equal(count, 71);
    assert.equal((await as(null, 'select count(*)::int n from public.vocabulary', [], 'anon'))[0].n, 860);
  });
  await check('withdrawn_and_hash_changed_demo_release_hidden', async () => {
    await db.exec('begin');
    const c = (await db.query("select id from public.courses where topic='studydeck.catalog.v1.grammar'")).rows[0].id;
    await db.query("update public.courses set description=jsonb_set(description::jsonb,'{state}','\"withdrawn\"')::text where id=$1", [c]);
    await db.exec('set local role anon');
    assert.equal((await db.query('select public.get_catalog_lessons($1,0,50) v', [c])).rows[0].v.length, 0);
    await db.exec('rollback');
    assert.equal((await db.query("select studydeck_private.demo_release('studydeck.catalog.v1.grammar','{}') v")).rows[0].v, false);
  });
  await check('invalid_catalog_pagination_denied', async () => {
    const id = (await db.query('select id from public.courses limit 1')).rows[0].id;
    await deny(null, 'select public.get_catalog_lessons($1,-1,10)', [id], '22023', 'anon');
    await deny(null, 'select public.get_catalog_lessons($1,0,51)', [id], '22023', 'anon');
  });
  await check('camelcase_and_nested_keys_quarantined',async () => {
    for (const key of ['correctIndex','correct_answer','AnswerKey','transcriptEvidence','explanation','is_correct']) {
      assert.equal((await db.query('select public.question_payload_is_public($1::jsonb) v',
        [JSON.stringify({options:[{nested:{[key]:'private'}}]})])).rows[0].v,false);
    }
  });
  for (const t of ['courses','lessons','vocabulary','quizzes','questions','reading_tests','reading_passages','reading_questions',
    'listening_tests','listening_sections','listening_questions','dictation_exercises','dictation_sentences','ipa_categories','ipa_questions']) {
    await db.exec(`update public.${t} set review_status='approved' where ${t === 'courses' ? "topic is null or topic not like 'studydeck.catalog.v1.%'" : t === 'lessons' ? "id='00000000-0000-4000-a000-000000000002'" : 'true'}`);
  }
  await db.exec("insert into studydeck_private.reading_scoring_tests values('demo-city-reading','1.0.0',true)");
  const grammar = JSON.parse(read('assets/data/grammar_lessons.json'))[0];
  const unit = grammar.subtopics[0];
  const cases = [
    ['reading', 'demo-city-reading', null, { 'demo-city-reading-q1': ' thirty ' }],
    ['listening', 'demo-city-listening', null, { 'demo-city-listening-q1': '6' }],
    ['quiz', '00000000-0000-4000-a000-000000000004', null, { '00000000-0000-4000-a000-000000000005': 'junction' }],
    ['grammar', grammar.id, unit.id, Object.fromEntries(unit.questions.map(q => [q.id, String(q.correctIndex)]))],
    ['dictation','demo-city-dictation',null,{'1':'The train leaves at six.'}],
    ['ipa','demo-ipa-ee-i',null,{'demo-ipa-ee-i-q1':'ship'}],
  ];
  for (const [kind, resource, unitId, answers] of cases) {
    let id;
    await check(kind + '_begin_and_review_denied_before_submit', async () => {
      id = await begin(kind, resource, unitId);
      await deny(A, 'select public.get_assessment_review($1)', [id]);
      await deny(B, 'select public.get_assessment_review($1)', [id]);
    });
    if (kind!=='grammar' && kind!=='quiz') {
      await check(kind+'_public_content_has_no_answer_material',async () => {
        const content=(await as(null,'select public.get_server_assessment($1,$2) value',[kind,resource],'anon'))[0].value;
        assert.equal(content.kind,kind); assert.equal(content.resource_id,resource);
        assert(!/"(?:answer|correct_answer|correctIndex|explanation|full_transcript|target_text|target_word)"\s*:/.test(JSON.stringify(content)));
        assert.equal(content.questions.length,Object.keys(answers).length);
      });
    }
    await check(kind + '_forged_owner_score_and_cross_account_denied', async () => {
      await deny(B, 'select public.submit_assessment_answers($1,$2::jsonb)', [id, JSON.stringify(answers)]);
      await deny(A, 'select public.submit_assessment_answers($1,$2::jsonb)', [id, JSON.stringify({ ...answers, score: '999' })], '22023');
      await deny(A, 'select public.submit_assessment_answers($1,$2::jsonb)', [id, JSON.stringify({ user_id: B })], '22023');
    });
    let outcome;
    await check(kind + '_server_score_and_idempotency', async () => {
      outcome = await submit(id, answers);
      assert.equal(outcome.score, Object.keys(answers).length);
      assert.equal(outcome.band_score, null); assert.equal(outcome.score_origin, 'server_exact_v1');
      assert.deepEqual(await submit(id, answers), outcome);
      await deny(A, 'select public.submit_assessment_answers($1,$2::jsonb)', [id, '{}'], '23505');
    });
    await check(kind + '_post_submit_review_owned_and_immutable', async () => {
      const r = await review(id);
      assert.equal(r.attempt_id, id); assert.deepEqual(r.submitted_answers, answers);
      assert(Object.values(r.questions).every(q => typeof q.answer === 'string'));
      if (kind === 'listening') assert.equal(r.transcripts['demo-city-listening-part1'], 'The train to Westfield leaves from platform six.');
      await deny(B, 'select public.get_assessment_review($1)', [id]);
    });
  }
  for (const t of ['quiz_results','quiz_answers','reading_results','listening_results','dictation_submissions','writing_submissions','speaking_practice_records']) {
    await check(t + '_direct_mutation_grants_denied', async () => {
      for (const op of ['INSERT', 'UPDATE', 'DELETE']) {
        assert.equal((await db.query('select has_table_privilege($1,$2,$3) v', ['authenticated', 'public.' + t, op])).rows[0].v, false);
      }
      assert.equal((await db.query("select count(*)::int n from information_schema.column_privileges where table_schema='public' and table_name=$1 and grantee in ('anon','authenticated','PUBLIC') and privilege_type in ('INSERT','UPDATE')", [t])).rows[0].n, 0);
    });
  }
  await check('wrong_and_unanswered_are_not_correct', async () => {
    const id = await begin('reading','demo-city-reading');
    assert.equal((await submit(id,{})).score, 0);
  });
  await check('expired_or_changed_content_cannot_submit', async () => {
    const id = await begin('reading','demo-city-reading');
    await db.query("update studydeck_private.reading_attempts set expires_at=now()-interval '1 second' where id=$1", [id]);
    await deny(A, 'select public.submit_assessment_answers($1,\'{}\')', [id], '55000');
    const changed = await begin('reading','demo-city-reading');
    await db.exec("update public.reading_questions set question_text='Changed question' where id='demo-city-reading-q1'");
    await deny(A, 'select public.submit_assessment_answers($1,\'{}\')', [changed], '55000');
  });
  await check('no_identity_no_consent_anonymous_auth_denied', async () => {
    await deny(null, "select public.begin_assessment_attempt('reading','demo-city-reading',gen_random_uuid())");
    await assert.rejects(as(A, "select public.begin_assessment_attempt('reading','demo-city-reading',gen_random_uuid())", [], 'authenticated', { is_anonymous: true }), e => e.code === '42501');
    await db.query('update public.learner_onboarding set terms_version=null where user_id=$1',[B]);
    await deny(B, "select public.begin_assessment_attempt('reading','demo-city-reading',gen_random_uuid())");
  });
  await check('all_public_and_private_tables_have_rls', async () => {
    assert.equal((await db.query("select count(*)::int n from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname in ('public','studydeck_private') and c.relkind='r' and not c.relrowsecurity")).rows[0].n, 0);
  });
  const C='66666666-6666-4666-8666-666666666666';
  const v1={goal:'Work',level:'Self assessed',time:'15 phút/ngày',referral:'Friend'};
  const v2={goal:'Chinh phục IELTS',level:'B1',target:'IELTS 6.5',skills:'Vocabulary · Reading',
    time:'60 phút/ngày',preferences:'Flashcards · Quizzes and exercises'};
  await db.exec(`insert into auth.users(id,email) values('${C}','c@example.invalid');
    insert into public.users(id,email) values('${C}','c@example.invalid');
    insert into public.learner_onboarding(user_id,terms_version,privacy_policy_version,terms_accepted_at,
      privacy_accepted_at,age_declaration,age_declaration_at)
      values('${C}',1,1,now(),now(),'over16_or_guardian_consent',now());`);
  await check('onboarding_v1_and_v2_both_valid_without_fake_assessment',async () => {
    assert.equal((await db.query('select studydeck_private.valid_onboarding($1::jsonb,15) v',[JSON.stringify(v1)])).rows[0].v,true);
    await as(C,'select public.complete_learner_onboarding($1,$2,$3::jsonb,60)',[C,'local-six-step',JSON.stringify(v2)]);
    const row=(await as(C,'select onboarding_version,target_ielts_band,target_cefr_level,preferred_skills,placement_result,study_minutes,responses from public.learner_onboarding')).at(0);
    assert.equal(row.onboarding_version,2); assert.equal(Number(row.target_ielts_band),6.5);
    assert.equal(row.target_cefr_level,null); assert.equal(row.placement_result,null);
    assert.deepEqual(row.preferred_skills,['vocabulary','reading']); assert.equal(row.study_minutes,60);
    assert.deepEqual(row.responses,v2);
  });
  await check('onboarding_v2_idempotency_and_cross_owner_denied',async () => {
    const saved=(await db.query('select to_jsonb(x) row from public.learner_onboarding x where user_id=$1',[C])).rows;
    await as(C,'select public.complete_learner_onboarding($1,$2,$3::jsonb,60)',[C,'local-six-step',JSON.stringify(v2)]);
    assert.deepEqual((await db.query('select to_jsonb(x) row from public.learner_onboarding x where user_id=$1',[C])).rows,saved);
    await deny(A,'select public.complete_learner_onboarding($1,$2,$3::jsonb,60)',[C,'forged',JSON.stringify(v2)]);
    await deny(C,'select public.complete_learner_onboarding($1,$2,$3::jsonb,60)',[C,'other-draft',JSON.stringify(v2)],'23505');
  });
  await check('onboarding_v2_invalid_choices_targets_duplicates_rejected',async () => {
    for (const answers of [{...v2,target:'B2'},{...v2,skills:'Reading · Reading'},
      {...v2,preferences:'unrestricted SQL'},{...v2,score:'9.0'},{...v2,time:'15 phút/ngày'}]) {
      assert.equal((await db.query('select studydeck_private.valid_onboarding($1::jsonb,60) v',[JSON.stringify(answers)])).rows[0].v,false);
    }
    assert.equal((await db.query('select studydeck_private.valid_onboarding($1::jsonb,60) v',
      [JSON.stringify({...v1,time:'60 phút/ngày'})])).rows[0].v,false);
  });
  await check('local_physical_backup_restores_exact_premigration_data_and_grants', async () => {
    const restored = new PGlite({extensions:{vector},loadDataDir:backup});
    try {
      for (const t of tables) assert.deepEqual(
        (await restored.query(`select to_jsonb(x) row from public.${t} x order by 1`)).rows,before[t],t);
      assert.equal((await restored.query("select has_column_privilege('anon','public.lessons','content','SELECT') v")).rows[0].v,true);
      assert.equal((await restored.query("select to_regprocedure('public.get_catalog_lessons(uuid,integer,integer)') is null v")).rows[0].v,true);
    } finally {await restored.close();}
  });
  const report = { environment: 'Local PGlite PostgreSQL WASM, synthetic identities; NOT real JWT/OAuth/device verification',
    migrations, passed: checks.filter(x => x.pass).length, failed: checks.filter(x => !x.pass).length, checks,
    cloud_mutations: false, full_catalog_fixture: { lessons: 71, words: 860, grammar_questions: 7246 } };
  mkdirSync(new URL('docs/phase3/', root), { recursive: true });
  writeFileSync(new URL('docs/phase3/finalization-tests.json', root), JSON.stringify(report,null,2)+'\n');
  console.log(JSON.stringify({passed:report.passed,failed:report.failed}));
  if (report.failed) process.exitCode = 1;
} finally { await db.close(); }
