// Disposable PostgreSQL WASM reproduction; no URL, credentials or remote database.
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { PGlite } from '../../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import { vector } from '../../scratch/phase3-db/node_modules/@electric-sql/pglite-pgvector/dist/index.js';
const root = new URL('../../', import.meta.url);
const db = new PGlite({ extensions: { vector } });
const started = performance.now();
const checks = [];
const A = '11111111-1111-4111-8111-111111111111';
const B = '22222222-2222-4222-8222-222222222222';
try {
  await db.exec(`create role anon nologin; create role authenticated nologin;
    create role service_role nologin bypassrls;
    create schema auth;
    create table auth.users(id uuid primary key,email text,raw_user_meta_data jsonb);
    create function auth.uid() returns uuid language sql stable as $$
      select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid $$;
    create function auth.jwt() returns jsonb language sql stable as $$
      select nullif(current_setting('request.jwt.claims',true),'')::jsonb $$;
    grant usage on schema public,auth to anon,authenticated,service_role;
    grant execute on function auth.uid(),auth.jwt() to anon,authenticated,service_role;`);
  for (const file of readdirSync(new URL('supabase/migrations/',root)).filter(x=>x.endsWith('.sql')).sort()) {
    await db.exec(readFileSync(new URL('supabase/migrations/'+file,root),'utf8'));
  }
  await db.exec(`insert into auth.users(id,email) values('${A}','a@example.invalid'),('${B}','b@example.invalid');
    insert into public.users(id,email) values('${A}','a@example.invalid'),('${B}','b@example.invalid');
    insert into public.learner_onboarding(user_id,terms_version,privacy_policy_version,terms_accepted_at,
      privacy_accepted_at,age_declaration,age_declaration_at) values
      ('${A}',1,1,now(),now(),'over16_or_guardian_consent',now()),
      ('${B}',1,1,now(),now(),'over16_or_guardian_consent',now());
    insert into public.quizzes(id,title,review_status) values('33333333-3333-4333-8333-333333333333','Synthetic probe','approved');
    insert into public.questions(quiz_id,content,correct_answer,review_status)
      values('33333333-3333-4333-8333-333333333333','Synthetic probe','SYNTHETIC_SENTINEL','approved');
    insert into public.quiz_results(quiz_id,user_id,score,total_questions,correct_count)
      values('33333333-3333-4333-8333-333333333333','${B}',1,1,1);
    insert into public.reading_tests(id,book_series,test_number,title,review_status)
      values('synthetic-review',0,1,'Synthetic probe','approved');`);
  async function check(name,role,sub,sql,expected) {
    await db.exec('begin');
    let result;
    try {
      await db.exec(`set local role ${role}; set local request.jwt.claims='${JSON.stringify({sub,role})}';`);
      result=(await db.query(sql)).rows;
    } catch(e) { result={code:e.code}; }
    await db.exec('rollback');
    checks.push({name,expected,actual:result,pass:expected==='DENIED'?result.code==='42501':
      expected==='EMPTY'?Array.isArray(result)&&result.length===0:
      expected==='READABLE'?Array.isArray(result)&&result.length===1:false});
  }
  await check('anon_must_not_read_answer_key','anon',null,'select correct_answer from public.questions','DENIED');
  await check('A_must_not_read_answer_key','authenticated',A,'select correct_answer from public.questions','DENIED');
  await check('A_cannot_read_B_result','authenticated',A,`select id from public.quiz_results where user_id='${B}'`,'EMPTY');
  await check('A_cannot_forge_B_reading_result','authenticated',A,`insert into public.reading_results(user_id,test_id,score) values('${B}','synthetic-review',1) returning id`,'DENIED');
  await check('A_must_not_self_award_trusted_reading_score','authenticated',A,`insert into public.reading_results(user_id,test_id,score) values('${A}','synthetic-review',1) returning score`,'DENIED');
  await check('A_cannot_update_quiz_result','authenticated',A,'update public.quiz_results set score=0 returning id','DENIED');
  await check('anon_cannot_call_consent_rpc','anon',null,`select public.has_current_learner_consent()`,'DENIED');
  await check('service_can_read_answer_for_scoring','service_role',null,'select correct_answer from public.questions','READABLE');
  const report={environment:'LOCAL PGlite with synthetic auth.uid/JWT claims; NOT PostgREST/GoTrue/staging',
    seconds:(performance.now()-started)/1000,checks,
    pass:checks.filter(x=>x.pass).length,fail:checks.filter(x=>!x.pass).length};
  writeFileSync(new URL('evidence/local-placement-probe.json',import.meta.url),JSON.stringify(report,null,2)+'\n');
  console.log(JSON.stringify(report,null,2));
} finally { await db.close(); }
