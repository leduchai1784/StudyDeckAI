// Local disposable PostgreSQL only. No remote configuration or credentials.
import { readFileSync, readdirSync, writeFileSync, mkdirSync } from 'node:fs';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import { vector } from '../scratch/phase3-db/node_modules/@electric-sql/pglite-pgvector/dist/index.js';
const root = new URL('../',import.meta.url);
const db = new PGlite({extensions:{vector}});
const A='11111111-1111-4111-8111-111111111111', B='22222222-2222-4222-8222-222222222222';
const quiz='33333333-3333-4333-8333-333333333333', course='44444444-4444-4444-8444-444444444444';
const records=[]; const start=performance.now();
async function as(role,owner,sql,params=[]) {
  await db.exec('begin');
  try {
    await db.exec(`set local role ${role}`);
    await db.query("select set_config('request.jwt.claims',$1,true)",[JSON.stringify({sub:owner,role})]);
    const result=(await db.query(sql,params)).rows;
    await db.exec('commit'); return result;
  } catch(e) {await db.exec('rollback'); throw e;}
}
async function check(name,role,owner,sql,expect,params=[]) {
  let rows,code;
  try { rows=await as(role,owner,sql,params); } catch(e) {code=e.code;}
  const pass=typeof expect==='function'?code===undefined&&expect(rows):code===expect;
  records.push({name,pass,sqlstate:code??null});
  if(!pass) console.log('FAIL',name,code??JSON.stringify(rows));
  return rows;
}
try {
  await db.exec(`create role anon nologin;create role authenticated nologin;create role service_role nologin bypassrls;
    create schema auth;create table auth.users(id uuid primary key,email text,raw_user_meta_data jsonb);
    create function auth.uid() returns uuid language sql stable as $$select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid$$;
    create function auth.jwt() returns jsonb language sql stable as $$select nullif(current_setting('request.jwt.claims',true),'')::jsonb$$;
    grant usage on schema public,auth to anon,authenticated,service_role;
    grant execute on function auth.uid(),auth.jwt() to anon,authenticated,service_role;`);
  const migrations=readdirSync(new URL('supabase/migrations/',root)).filter(x=>x.endsWith('.sql')).sort();
  for(const file of migrations.filter(x=>x<'20261213')) await db.exec(readFileSync(new URL('supabase/migrations/'+file,root),'utf8'));
  await db.exec(`insert into auth.users(id,email) values('${A}','a@example.invalid'),('${B}','b@example.invalid');
    insert into public.users(id,email) select id,email from auth.users;
    insert into public.learner_onboarding(user_id,terms_version,privacy_policy_version,terms_accepted_at,privacy_accepted_at,age_declaration,age_declaration_at)
      select id,1,1,now(),now(),'over16_or_guardian_consent',now() from public.users;
    insert into public.courses(id,title,review_status) values('${course}','Synthetic','approved');
    insert into public.quizzes(id,title,review_status) values('${quiz}','Synthetic','approved');
    insert into public.questions(quiz_id,content,correct_answer,options,review_status) values('${quiz}','Synthetic','SYNTHETIC_SENTINEL','[{"id":"A","text":"choice"}]','approved');
    insert into public.quiz_results(quiz_id,user_id,score,total_questions,correct_count) values('${quiz}','${B}',1,1,1);
    insert into public.reading_tests(id,book_series,test_number,title,review_status) values('synthetic-review',0,1,'Synthetic','approved');
    insert into public.reading_passages(id,test_id,part_number,title,content_html,review_status) values('p','synthetic-review',1,'Synthetic','Original synthetic probe','approved');
    insert into public.reading_questions(id,passage_id,question_number,question_type,question_text,correct_answer,explanation,review_status)
      values('rq1','p',1,'tfng','Synthetic','TRUE','private explanation','approved');
    insert into public.reading_results(user_id,test_id,score,total_questions) values('${B}','synthetic-review',1,1);`);
  const before=(await db.query('select id,user_id,score,user_answers from public.reading_results')).rows;
  // Also exercise pre-existing column grants, which survive a table REVOKE.
  await db.exec('grant select(correct_answer) on public.questions to anon,authenticated; grant insert(user_id,test_id,score) on public.reading_results to authenticated');
  for(const file of migrations.filter(x=>x>='20261213')) await db.exec(readFileSync(new URL('supabase/migrations/'+file,root),'utf8'));
  const after=(await db.query('select id,user_id,score,user_answers from public.reading_results')).rows;
  records.push({name:'legacy_history_preserved',pass:JSON.stringify(before)===JSON.stringify(after)});
  await check('anon_key_denied','anon',null,'select correct_answer from public.questions','42501');
  await check('authenticated_key_denied','authenticated',A,'select correct_answer from public.questions','42501');
  await check('anon_private_key_denied','anon',null,'select * from studydeck_private.question_answer_keys','42501');
  await check('authenticated_private_key_denied','authenticated',A,'select * from studydeck_private.question_answer_keys','42501');
  await check('reading_explanation_denied','authenticated',A,'select correct_answer,explanation from public.reading_questions','42501');
  await check('listening_transcript_denied','anon',null,'select full_transcript from public.listening_sections','42501');
  await check('raw_star_denied','anon',null,'select * from public.questions','42501');
  await check('composite_json_denied','anon',null,'select to_jsonb(q) from public.questions q','42501');
  await check('public_dto_allowlist','anon',null,'select * from public.public_questions',r=>r.length===1&&Object.keys(r[0]).sort().join(',')==='display_metadata,question_id,question_options,question_text,question_type');
  await check('scorer_private_read','service_role',null,'select correct_answer from studydeck_private.question_answer_keys',r=>r[0].correct_answer==='SYNTHETIC_SENTINEL');
  await check('cross_user_quiz_denied','authenticated',A,`select id from public.quiz_results where user_id='${B}'`,r=>r.length===0);
  await check('direct_score_insert_denied','authenticated',A,`insert into public.reading_results(user_id,test_id,score) values('${A}','synthetic-review',1)`,'42501');
  await check('direct_score_update_denied','authenticated',B,'update public.reading_results set score=0','42501');
  await check('direct_result_delete_denied','authenticated',B,'delete from public.reading_results','42501');
  await check('legacy_unverified','authenticated',B,'select score_origin from public.reading_results',r=>r[0].score_origin==='legacy_client_unverified');
  await check('anon_rpc_denied','anon',null,"select public.begin_reading_attempt('synthetic-review',gen_random_uuid())",'42501');
  await check('no_opt_in_no_scoring','authenticated',A,"select public.begin_reading_attempt('synthetic-review',gen_random_uuid())",'55000');
  await as('service_role',null,"insert into studydeck_private.reading_scoring_tests values('synthetic-review','1.0.0',true)");
  const attempt=(await as('authenticated',A,"select public.begin_reading_attempt('synthetic-review',$1) as id",[quiz]))[0].id;
  await check('begin_idempotent','authenticated',A,"select public.begin_reading_attempt('synthetic-review',$1) as id",r=>r[0].id===attempt,[quiz]);
  await check('begin_key_conflict','authenticated',A,"select public.begin_reading_attempt('different-test',$1)",'23505',[quiz]);
  await check('B_cannot_submit_A','authenticated',B,"select public.submit_reading_answers($1,'{}')",'42501',[attempt]);
  await check('client_score_field_rejected','authenticated',A,"select public.submit_reading_answers($1,'{\"rq1\":\"TRUE\",\"score\":1}')",'22023',[attempt]);
  await check('client_owner_field_rejected','authenticated',A,"select public.submit_reading_answers($1,'{\"user_id\":\"forged\"}')",'22023',[attempt]);
  await check('oversized_answer_rejected','authenticated',A,"select public.submit_reading_answers($1,jsonb_build_object('rq1',repeat('x',513)))",'22023',[attempt]);
  const result=(await as('authenticated',A,"select public.submit_reading_answers($1,'{\"rq1\":\" true \"}') as value",[attempt]))[0].value;
  records.push({name:'server_calculated_real_score',pass:result.score===1&&result.total_questions===1&&result.band_score===null&&result.score_origin==='server_exact_v1'});
  records.push({name:'aggregate_result_has_no_private_fields',pass:Object.keys(result).sort().join(',')==='band_score,result_id,score,score_origin,total_questions'});
  await check('identical_submit_idempotent','authenticated',A,"select public.submit_reading_answers($1,'{\"rq1\":\" true \"}') as value",r=>r[0].value.result_id===result.result_id,[attempt]);
  await check('changed_replay_denied','authenticated',A,"select public.submit_reading_answers($1,'{\"rq1\":\"FALSE\"}')",'23505',[attempt]);
  await check('B_cannot_read_A_result','authenticated',B,'select id from public.reading_results where id=$1',r=>r.length===0,[result.result_id]);
  const another=(await as('authenticated',A,"select public.begin_reading_attempt('synthetic-review',gen_random_uuid()) as id"))[0].id;
  await db.query("update studydeck_private.reading_attempts set expires_at=now()-interval '1 second' where id=$1",[another]);
  await check('expired_submit_denied','authenticated',A,"select public.submit_reading_answers($1,'{}')",'55000',[another]);
  await check('one_result_for_repeated_submission','authenticated',A,"select count(*)::int n from public.reading_results where score_origin='server_exact_v1'",r=>r[0].n===1);
  await check('authenticated_role_without_identity_denied','authenticated',null,"select public.begin_reading_attempt('synthetic-review',gen_random_uuid())",'42501');
  const wrong=(await as('authenticated',A,"select public.begin_reading_attempt('synthetic-review',gen_random_uuid()) as id"))[0].id;
  await check('wrong_answer_scores_zero','authenticated',A,"select public.submit_reading_answers($1,'{\"rq1\":\"FALSE\"}') as value",r=>r[0].value.score===0&&r[0].value.total_questions===1,[wrong]);
  const revoked=(await as('authenticated',A,"select public.begin_reading_attempt('synthetic-review',gen_random_uuid()) as id"))[0].id;
  await db.exec("update studydeck_private.reading_scoring_tests set enabled=false");
  await check('revoked_release_denied','authenticated',A,"select public.submit_reading_answers($1,'{}')",'55000',[revoked]);
  await db.exec("update studydeck_private.reading_scoring_tests set enabled=true");
  await check('invalid_answer_shape_denied','authenticated',A,"select public.submit_reading_answers($1,'[]')",'22023',[revoked]);
  await check('failed_submission_no_result','service_role',null,'select result_id from studydeck_private.reading_attempts where id=$1',r=>r[0].result_id===null,[revoked]);
  await db.query('update public.learner_onboarding set terms_version=null where user_id=$1',[B]);
  await check('no_current_consent_denied','authenticated',B,"select public.begin_reading_attempt('synthetic-review',gen_random_uuid())",'42501');
  await db.query('update public.learner_onboarding set terms_version=1 where user_id=$1',[B]);
  await db.exec(`update public.questions set options='{"nested":{"correct_answer":"must not serve"}}';`);
  await check('nested_key_payload_quarantined','anon',null,'select * from public.public_questions',r=>r.length===0);
  const bind=`select * from studydeck_private.bind_content_identity('studydeck','course','course.ge',$1,$2,$3)`;
  const hash='a'.repeat(64);
  await check('identity_first','service_role',null,bind,r=>r[0].course_id===course,['1.0.0',hash,course]);
  await check('identity_repeat','service_role',null,bind,r=>r[0].course_id===course,['1.0.0',hash,course]);
  await check('identity_new_revision','service_role',null,bind,r=>r[0].content_version==='1.0.1',['1.0.1','b'.repeat(64),course]);
  await check('identity_version_hash_conflict','service_role',null,bind,'23505',['1.0.1','c'.repeat(64),course]);
  await check('identity_target_conflict','service_role',null,bind,'23505',['1.0.2',hash,quiz]);
  await check('identity_downgrade_denied','service_role',null,bind,'23505',['0.9.0',hash,course]);
  await check('identity_bad_fk_denied','service_role',null,"select studydeck_private.bind_content_identity('studydeck','lesson','lesson.missing','1.0.0',$1,null,$2)",'23503',[hash,quiz]);
  await check('identity_duplicate_target_denied','service_role',null,"select studydeck_private.bind_content_identity('studydeck','course','course.other','1.0.0',$1,$2)",'23505',[hash,course]);
  await check('identity_client_access_denied','authenticated',A,'select * from studydeck_private.content_identity','42501');
  await db.exec('begin');
  await db.query("select studydeck_private.bind_content_identity('rollback','course','course.ge','1.0.0',$1,$2)",[hash,course]);
  await db.exec('rollback');
  records.push({name:'identity_atomic_rollback',pass:(await db.query("select count(*)::int n from studydeck_private.content_identity where namespace='rollback'")).rows[0].n===0});
  records.push({name:'identity_does_not_touch_progress',pass:JSON.stringify(after)===JSON.stringify((await db.query("select id,user_id,score,user_answers from public.reading_results where user_id=$1",[B])).rows)});
  const report={environment:'LOCAL PGlite PostgreSQL WASM; synthetic auth; NOT staging/PostgREST',seconds:(performance.now()-start)/1000,
    migrations,pass:records.filter(x=>x.pass).length,fail:records.filter(x=>!x.pass).length,checks:records};
  const dir=new URL('docs/dataset-integration/evidence/phase3_6/',root);mkdirSync(dir,{recursive:true});
  writeFileSync(new URL('security-after.json',dir),JSON.stringify(report,null,2)+'\n');
  console.log(JSON.stringify({pass:report.pass,fail:report.fail,seconds:report.seconds}));
  if(report.fail)process.exitCode=1;
} finally {await db.close();}
