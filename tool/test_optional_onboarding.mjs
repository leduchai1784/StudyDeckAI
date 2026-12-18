// Disposable PostgreSQL only. Never reads Supabase credentials or contacts Cloud.
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
import {PGlite} from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import {vector} from '../scratch/phase3-db/node_modules/@electric-sql/pglite-pgvector/dist/index.js';
const db = new PGlite({extensions: {vector}});
const account = n => `11111111-1111-4111-8111-${String(n).padStart(12,'0')}`;
const consent = id => db.query(`insert into learner_onboarding
  (user_id,terms_version,privacy_policy_version,terms_accepted_at,privacy_accepted_at,age_declaration,age_declaration_at)
  values($1,1,1,now(),now(),'over16_or_guardian_consent',now())`,[id]);
const login = async (id, anonymous=false) => {
  await db.exec('reset role');
  await db.query("select set_config('request.jwt.claims',$1,false)", [JSON.stringify({sub:id,role:'authenticated',is_anonymous:anonymous})]);
  await db.exec('set role authenticated');
};
const save = (id, draft, responses, skipped, action, revision=0, replace=false, expected=null) => db.query(
  'select public.save_learner_setup($1,$2,$3::jsonb,$4::text[],$5,$6,$7,$8)',
  [id,draft,JSON.stringify(responses),skipped,action,revision,replace,expected]);
const read = async id => (await db.query('select public.get_learner_setup($1) value',[id])).rows[0].value;
const full = {goal:'Luyện thi chứng chỉ quốc tế',level:'Giao tiếp được câu đơn giản',time:'15 phút/ngày',practice_priority:'reading'};
try {
  await db.exec(`create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
    create schema auth; create table auth.users(id uuid primary key,email text unique,raw_user_meta_data jsonb default '{}');
    create function auth.uid() returns uuid language sql stable as $$select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid$$;
    create function auth.jwt() returns jsonb language sql stable as $$select nullif(current_setting('request.jwt.claims',true),'')::jsonb$$;
    grant usage on schema public,auth to anon,authenticated,service_role;
    grant execute on function auth.uid(),auth.jwt() to anon,authenticated,service_role;`);
  for (const file of ['20261212044447_studydeck_initial_schema.sql','20261212150900_learner_onboarding.sql',
    '20261212160000_learner_profile_integrity.sql','20261215142040_onboarding_practice_priority.sql']) {
    await db.exec(readFileSync(`supabase/migrations/${file}`,'utf8'));
  }
  for(let i=0;i<24;i++) {
    const id=account(i);
    await db.query('insert into auth.users(id,email) values($1,$2)',[id,`fixture${i}@example.test`]);
    await db.query('insert into public.users(id,email) values($1,$2)',[id,`fixture${i}@example.test`]);
    await consent(id);
  }
  await login(account(0));
  await db.query('select complete_learner_onboarding_priority($1,$2,$3::jsonb,15)',[account(0),'old-client',JSON.stringify(full)]);
  const before=(await db.query('select to_jsonb(t) value from learner_onboarding t')).rows[0].value;
  await db.exec('reset role');
  const migration=readFileSync('supabase/migrations/20261218080311_optional_account_onboarding.sql','utf8');
  await db.exec(migration);
  await login(account(0));
  const after=await read(account(0));
  for(const [key,value] of Object.entries(before)) assert.deepEqual(after[key],value,key);
  console.log('PASS existing completed profile/consent/answers unchanged; old RPC still supported');
  await db.exec('reset role; set role anon');
  await assert.rejects(read(account(1)),/permission denied/);
  await assert.rejects(save(account(1),'x',{},[],'draft'),/permission denied/);
  await login(account(1),true);
  await assert.rejects(read(account(1)),/Authenticated account required/);
  await assert.rejects(save(account(1),'x',{},[],'draft'),/Authenticated account changed/);
  await login(account(1));
  await assert.rejects(read(account(2)),/Authenticated account required/);
  await assert.rejects(save(account(2),'x',{},[],'draft'),/Authenticated account changed/);
  assert.equal((await db.query('select * from learner_onboarding')).rows.length,1);
  await assert.rejects(db.exec("update learner_onboarding set onboarding_status='skipped'"),/permission denied/);
  console.log('PASS anon/anonymous JWT/cross-owner denial, SELECT RLS and no direct client UPDATE');
  await save(account(1),'draft-1',{goal:full.goal},['level'],'draft');
  let row=await read(account(1));
  assert.equal(row.onboarding_status,'in_progress');
  assert.equal(row.onboarding_completed_at,null); assert.equal(row.responses,null);
  assert.deepEqual(row.survey_draft_responses,{goal:full.goal});
  assert.deepEqual(row.survey_skipped_questions,['level']);
  await save(account(1),'draft-1',{goal:full.goal},['level'],'draft');
  assert.equal((await read(account(1))).survey_revision,1);
  await assert.rejects(save(account(1),'draft-1',{goal:'Du lịch & Định cư nước ngoài'},['level'],'draft'),/identity reused/);
  await assert.rejects(save(account(1),'stale',{},['goal'],'draft'),/another session/);
  console.log('PASS partial draft distinct from saved setup; read-back/resume/idempotency/CAS');
  const fields=['goal','level','time','practice_priority'];
  for(let mask=0;mask<16;mask++) {
    const id=account(mask+2),responses={},skipped=[];
    for(let bit=0;bit<4;bit++) {
      if(mask&(1<<bit)) responses[fields[bit]]=full[fields[bit]];
      else skipped.push(bit===3?'priority':fields[bit]);
    }
    await login(id);
    const action=mask===0?'skip':'complete';
    await save(id,`case-${mask}`,responses,skipped,action);
    row=await read(id);
    assert.equal(row.onboarding_status,mask===0?'skipped':'completed');
    assert.notEqual(row.onboarding_completed_at,null);
    assert.deepEqual(row.responses,responses);
    assert.equal(row.study_minutes,mask&4?15:null);
    assert.deepEqual(row.preferred_skills,mask&8?['reading']:null);
    await save(id,`case-${mask}`,responses,skipped,action);
    assert.equal((await read(id)).survey_revision,1);
  }
  console.log('PASS all 16 answer/skip combinations, nullable unchosen fields and final replay');
  await login(account(18));
  for(const [responses,skipped,action] of [
    [{time:'60 phút/ngày'},['goal','level','priority'],'complete'],
    [{...full,referral:'fake'},[],'complete'],
    [{goal:full.goal,level:full.level,time:full.time,priority:'fake'},[],'complete'],
    [{goal:full.goal},['goal','level','time','priority'],'complete'],
    [{},['goal','level','time'],'skip'],[{},['goal','goal','time','priority'],'skip'],
    [{goal:full.goal},['level'],'complete'],[{goal:full.goal},['level','time','priority'],'skip']
  ]) await assert.rejects(save(account(18),'bad',responses,skipped,action),/Invalid optional/);
  assert.equal((await read(account(18))).survey_revision,0);
  console.log('PASS 60-minute, mixed, duplicate, incomplete, answer/skip collision rejection without mutation');
  await db.exec('reset role');
  await db.query("insert into learning_logs(user_id,activity_type,duration_seconds) values($1,'lesson_view',45)",[account(19)]);
  await login(account(19));
  row=await read(account(19)); assert.equal(row.verified_learning_progress,true);
  assert.equal(row.onboarding_completed_at,null);
  await assert.rejects(save(account(19),'overwrite',{},['goal','level','time','priority'],'skip'),/already exists/);
  await db.exec('reset role');
  await db.query('update learner_onboarding set terms_accepted_at=null where user_id=$1',[account(20)]);
  await login(account(20));
  await assert.rejects(save(account(20),'no-consent',{},[],'draft'),/Current consent/);
  console.log('PASS real owned learning evidence bypass and protection of existing learners; consent enforced');
  await login(account(21));
  await db.query('select complete_learner_onboarding_priority($1,$2,$3::jsonb,15)',[account(21),'old-after',JSON.stringify(full)]);
  assert.equal((await read(account(21))).completed_draft_id,'old-after');
  assert.equal((await read(account(21))).onboarding_status,'completed');
  await login(account(2));
  await db.query('select complete_learner_onboarding_priority($1,$2,$3::jsonb,15,true,$4)',[account(2),'old-replaces-skip',JSON.stringify(full),'case-0']);
  row=await read(account(2));
  assert.equal(row.onboarding_status,'completed');
  assert.deepEqual(row.survey_skipped_questions,[]);
  assert.deepEqual(row.responses,full);
  await db.exec('reset role');
  await db.query('update learner_onboarding set legacy_learning=true where user_id=$1',[account(22)]);
  await login(account(22));
  assert.equal((await read(account(22))).verified_learning_progress,false);
  await save(account(22),'legacy-without-activity',full,[],'complete');
  await db.exec('reset role');
  const snapshot=(await db.query('select to_jsonb(t) value from learner_onboarding t order by user_id')).rows;
  await db.exec(migration);
  assert.deepEqual((await db.query('select to_jsonb(t) value from learner_onboarding t order by user_id')).rows,snapshot);
  console.log('PASS old client after new migration and non-destructive migration replay');
} finally { await db.close(); }
