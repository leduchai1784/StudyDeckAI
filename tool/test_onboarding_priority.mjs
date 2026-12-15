// Actual migrations against disposable PostgreSQL; no Cloud credentials.
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
import {PGlite} from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import {vector} from '../scratch/phase3-db/node_modules/@electric-sql/pglite-pgvector/dist/index.js';
const db=new PGlite({extensions:{vector}});
const read=p=>readFileSync(p,'utf8');
const owner='11111111-1111-4111-8111-111111111111', other='22222222-2222-4222-8222-222222222222';
const answer=code=>({goal:'Unchanged goal',level:'Unchanged level',time:'15 phút/ngày',practice_priority:code});
const call=async(code,id='draft',who=owner,replace=false,expected=null)=>db.query(
  'select public.complete_learner_onboarding_priority($1,$2,$3::jsonb,15,$4,$5)',[who,id,JSON.stringify(answer(code)),replace,expected]);
try {
  await db.exec(`create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
    create schema auth; create table auth.users(id uuid primary key,email text unique,raw_user_meta_data jsonb default '{}');
    create function auth.uid() returns uuid language sql stable as $$select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid$$;
    create function auth.jwt() returns jsonb language sql stable as $$select nullif(current_setting('request.jwt.claims',true),'')::jsonb$$;
    grant usage on schema public,auth to anon,authenticated,service_role;
    grant execute on function auth.uid(),auth.jwt() to anon,authenticated,service_role;`);
  for(const file of ['20261212044447_studydeck_initial_schema.sql','20261212150900_learner_onboarding.sql','20261212160000_learner_profile_integrity.sql'])
    await db.exec(read('supabase/migrations/'+file));
  await db.query('insert into auth.users(id,email) values($1,$2),($3,$4)',[owner,'a@example.test',other,'b@example.test']);
  await db.query('insert into public.users(id,email) values($1,$2),($3,$4)',[owner,'a@example.test',other,'b@example.test']);
  await db.query(`insert into learner_onboarding(user_id,terms_version,privacy_policy_version,terms_accepted_at,privacy_accepted_at,age_declaration,age_declaration_at) values
    ($1,1,1,now(),now(),'over16_or_guardian_consent',now()),($2,1,1,now(),now(),'over16_or_guardian_consent',now())`,[owner,other]);
  const before=(await db.query('select to_jsonb(t) value from learner_onboarding t order by user_id')).rows;
  const migration=read('supabase/migrations/20261215142040_onboarding_practice_priority.sql');
  await db.exec(migration);
  assert.deepEqual((await db.query('select to_jsonb(t) value from learner_onboarding t order by user_id')).rows,before);
  console.log('PASS migration preserves existing learner rows');
  for(const code of ['vocabulary','grammar','listening','speaking','reading','writing','no_preference']) {
    assert.equal((await db.query('select studydeck_private.valid_onboarding($1::jsonb,15) ok',[JSON.stringify(answer(code))])).rows[0].ok,true);
  }
  for(const bad of [{...answer('bad')},{...answer('reading'),referral:'TikTok'}, {...answer('reading'),practice_priority:null}, {...answer('reading'),time:'60 phút/ngày'}])
    assert.equal((await db.query('select studydeck_private.valid_onboarding($1::jsonb,15) ok',[JSON.stringify(bad)])).rows[0].ok,false);
  assert.equal((await db.query('select studydeck_private.valid_onboarding($1::jsonb,15) ok',[JSON.stringify({goal:'old',level:'old',time:'15 phút/ngày',referral:'TikTok'})])).rows[0].ok,true);
  console.log('PASS seven stable codes, invalid/mixed/60-minute rejection and legacy referral compatibility');
  await db.exec(`set role anon;`);
  await assert.rejects(call('reading'),/permission denied/);
  await db.exec('reset role');
  await db.query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify({sub:owner,role:'authenticated'})]);
  await db.exec('set role authenticated');
  await assert.rejects(call('reading','x',other),/Authenticated account changed/);
  await call('reading');
  let row=(await db.query('select * from learner_onboarding')).rows;
  assert.equal(row.length,1); assert.deepEqual(row[0].preferred_skills,['reading']); assert.equal(row[0].responses.referral,undefined);
  assert.equal(row[0].responses.practice_priority,'reading');
  await call('reading');
  await assert.rejects(call('writing'),/Draft identity reused/);
  await assert.rejects(call('writing','new'),/already exists/);
  await call('no_preference','new',owner,true,'draft');
  row=(await db.query('select * from learner_onboarding')).rows;
  assert.deepEqual(row[0].preferred_skills,[]); assert.equal(row[0].responses.practice_priority,'no_preference');
  console.log('PASS anonymous grant, cross-owner, RLS, persisted priority, idempotency and completed-profile conflict');
  await db.exec('reset role');
  await db.query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify({sub:other,role:'authenticated',is_anonymous:true})]);
  await db.exec('set role authenticated'); await assert.rejects(call('reading','anon',other),/Authenticated account changed/); await db.exec('reset role');
  await db.exec(`update learner_onboarding set terms_accepted_at=null where user_id='${other}'`);
  await db.query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify({sub:other,role:'authenticated'})]);
  await db.exec('set role authenticated'); await assert.rejects(call('reading','no-consent',other),/Current consent required/); await db.exec('reset role');
  const snapshot=(await db.query('select to_jsonb(t) value from learner_onboarding t order by user_id')).rows;
  await db.exec(migration); assert.deepEqual((await db.query('select to_jsonb(t) value from learner_onboarding t order by user_id')).rows,snapshot);
  console.log('PASS anonymous-user JWT, consent and migration replay preservation');
} finally {await db.close();}
