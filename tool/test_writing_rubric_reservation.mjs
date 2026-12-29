// Disposable local PostgreSQL only. No cloud credentials or network access.
import { readFileSync } from 'node:fs';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import assert from 'node:assert/strict';
const db = new PGlite();
const a='11111111-1111-4111-8111-111111111111';
const b='22222222-2222-4222-8222-222222222222';
const c='33333333-3333-4333-8333-333333333333';
const rid=n=>n.toString(16).padStart(32,'0');
const promptId='task2_115';
const digest='9d12a476ebe6a272953fb514384b15fa0335caa9ff635041c5e825cfdec47b9d';
const wrongDigest='b'.repeat(64);
let passed=0;
const check=(value,expected)=>{assert.equal(value,expected);passed++;};
async function user(id, anonymous=false) {
  await db.query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify({sub:id,role:'authenticated',is_anonymous:anonymous})]);
}
async function available(prompt=promptId,pin=digest){return (await db.query('select public.may_use_ai_writing_rubric($1,$2) as result',[prompt,pin])).rows[0].result;}
async function reserve(n,consent='writing_essay_to_provider_v1',prompt=promptId,pin=digest) {
  return (await db.query('select public.reserve_ai_writing_request($1,$2,$3,$4) as status',[rid(n),prompt,pin,consent])).rows[0].status;
}
try {
  await db.exec(`create role anon; create role authenticated; create schema auth;
    create table auth.users(id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$
      select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid $$;
    create function auth.jwt() returns jsonb language sql stable as $$
      select nullif(current_setting('request.jwt.claims',true),'')::jsonb $$;
    grant usage on schema auth to authenticated;
    grant execute on function auth.uid(),auth.jwt() to authenticated;
    create table public.learner_onboarding(user_id uuid,terms_version int,privacy_policy_version int,
      terms_accepted_at timestamptz,privacy_accepted_at timestamptz,age_declaration text,
      age_declaration_at timestamptz,onboarding_completed_at timestamptz);
    insert into auth.users values('${a}'),('${b}'),('${c}');
    insert into public.learner_onboarding values('${a}',1,1,now(),now(),'over16_or_guardian_consent',now(),now()),
      ('${b}',1,1,now(),now(),'over16_or_guardian_consent',now(),now());`);
  await db.exec(readFileSync(new URL('./writing-rubric-isolated/writing_rubric_reservation.sql.pending',import.meta.url),'utf8'));
  await db.exec('set role authenticated');await user(a);
  check(await available(),false);check(await reserve(1),403);
  await db.exec('reset role');
  let unpinned=false;try {await db.exec(`update writing_rubric_private.release set enabled=true,expires_at=now()+interval '1 hour'`);} catch {unpinned=true;}
  check(unpinned,true);
  await db.exec(`update writing_rubric_private.release set enabled=true,expires_at=now()+interval '1 hour',prompt_id='${promptId}',prompt_sha256='${digest}';
    insert into writing_rubric_private.audience values('${a}'),('${c}');`);
  await db.exec('set role authenticated'); await user(null);check(await reserve(1),403);
  await user(a,true);check(await available(),false);
  await user(b);check(await available(),false);
  await user(c);check(await available(),false);
  await user(a);check(await available(),true);
  check(await reserve(1,'bad'),422);
  check(await reserve(1,'writing_essay_to_provider_v1',''),403);
  check(await available('task2_116'),false);
  check(await reserve(1,'writing_essay_to_provider_v1','task2_116'),403);
  check(await available(promptId,wrongDigest),false);
  check(await reserve(1,'writing_essay_to_provider_v1',promptId,wrongDigest),403);
  check(await reserve(1),200);
  check(await reserve(1),409);
  check(await reserve(2),429);
  let denied=false;try {await db.query('select * from writing_rubric_private.requests');} catch {denied=true;}
  check(denied,true);
  await db.exec('reset role');
  await db.exec(`update writing_rubric_private.requests set created_at=now()-interval '2 minutes';
    insert into writing_rubric_private.audience values('${b}');`);
  await db.exec('set role authenticated');await user(a);
  check(await reserve(2),200);check(await reserve(3),429);
  await db.exec('reset role');
  // Simulate global limit separately; no live learner record.
  await db.exec(`insert into writing_rubric_private.requests
    select '${a}', lpad(to_hex(n),32,'0'),'${promptId}','${digest}','writing_essay_to_provider_v1',now()-interval '2 minutes'
    from generate_series(10,13) n;`);
  await db.exec('set role authenticated');await user(b);check(await reserve(3),429);
  await db.exec('reset role');
  await db.exec("update writing_rubric_private.release set expires_at=now()-interval '1 second'");
  await db.exec('set role authenticated');await user(a);check(await available(),false);
  await db.exec('reset role');
  await db.exec("update writing_rubric_private.release set expires_at=now()+interval '25 hours'");
  await db.exec('set role authenticated');await user(a);check(await available(),false);
  await db.exec('reset role');
  check((await db.query('select count(*)::int as n from writing_rubric_private.requests')).rows[0].n,6);
  console.log(JSON.stringify({scope:'local PostgreSQL only',passed}));
} finally {await db.close();}
