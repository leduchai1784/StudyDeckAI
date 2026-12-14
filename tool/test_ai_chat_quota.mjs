// Disposable local PostgreSQL; never connects to Supabase Cloud.
import { readFileSync } from 'node:fs';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import assert from 'node:assert/strict';
const db = new PGlite();
const owner = '11111111-1111-4111-8111-111111111111';
const other = '22222222-2222-4222-8222-222222222222';
let passed = 0;
const id = n => `aaaaaaaa-aaaa-4aaa-8aaa-${String(n).padStart(12, '0')}`;
async function call(user, request, anonymous = false) {
  await db.query("select set_config('request.jwt.claims',$1,false)",
    [JSON.stringify({ sub: user, role: 'authenticated', is_anonymous: anonymous })]);
  return (await db.query('select public.reserve_ai_chat_request($1) as status', [request])).rows[0].status;
}
function check(actual, expected) { assert.equal(actual, expected); passed++; }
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
    insert into auth.users values('${owner}'),('${other}');
    insert into public.learner_onboarding values('${owner}',1,1,now(),now(),
      'over16_or_guardian_consent',now(),now());`);
  await db.exec(readFileSync(new URL('../supabase/migrations/20261214032212_ai_chat_quota.sql', import.meta.url), 'utf8'));
  await db.exec('set role authenticated');
  check(await call(null, id(1)), 403);
  check(await call(owner, id(1), true), 403);
  check(await call(other, id(1)), 403);
  check(await call(owner, null), 422);
  check(await call(owner, id(1)), 200);
  check(await call(owner, id(1)), 409);
  check(await call(owner, id(2)), 200);
  check(await call(owner, id(3)), 200);
  check(await call(owner, id(4)), 429);
  let denied = false;
  try { await db.query('select * from ai_gateway_private.chat_requests'); } catch { denied = true; }
  check(denied, true);
  await db.exec('reset role');
  await db.exec(`update ai_gateway_private.chat_requests set created_at=now()-interval '2 minutes';
    insert into ai_gateway_private.chat_requests select '${owner}',
      ('bbbbbbbb-bbbb-4bbb-8bbb-' || lpad(n::text,12,'0'))::uuid,now()-interval '2 minutes'
      from generate_series(1,7) n;`);
  await db.exec('set role authenticated');
  check(await call(owner, id(4)), 429);
  await db.exec('reset role');
  await db.exec(`insert into public.learner_onboarding values('${other}',1,1,now(),now(),
    'over16_or_guardian_consent',now(),now());
    insert into ai_gateway_private.chat_requests select '${owner}',
      ('cccccccc-cccc-4ccc-8ccc-' || lpad(n::text,12,'0'))::uuid,now()-interval '2 minutes'
      from generate_series(1,10) n;`);
  await db.exec('set role authenticated');
  check(await call(other, id(10)), 429);
  await db.exec('reset role');
  check((await db.query('select count(*)::int as n from ai_gateway_private.chat_requests')).rows[0].n, 20);
  console.log(JSON.stringify({ scope: 'local PostgreSQL only', passed }));
} finally { await db.close(); }
