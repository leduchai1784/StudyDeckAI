// Actual local PostgreSQL roles/transactions, synthetic identities. No Cloud transport.
import { readFileSync, readdirSync } from 'node:fs';
import assert from 'node:assert/strict';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import { vector } from '../scratch/phase3-db/node_modules/@electric-sql/pglite-pgvector/dist/index.js';
const db = new PGlite({ extensions: { vector } });
const A = '11111111-1111-4111-8111-111111111111';
const B = '22222222-2222-4222-8222-222222222222';
const answers = priority => ({ goal: 'Work', level: 'Self assessed', time: '15 phút/ngày', practice_priority: priority });
const migration = readdirSync('supabase/migrations').find(f => f.endsWith('_backend_auth_guard.sql'));
let passed = 0, failed = 0;
async function as(owner, sql, params = [], extra = {}, role = 'authenticated') {
  await db.exec('begin');
  try {
    await db.exec(`set local role ${role}`);
    await db.query("select set_config('request.jwt.claims',$1,true)", [JSON.stringify({ sub: owner, role, email: `${owner}@example.test`, ...extra })]);
    const rows = (await db.query(sql, params)).rows;
    await db.exec('commit'); return rows;
  } catch (e) { await db.exec('rollback'); throw e; }
}
const complete = (owner, id, priority, extra = {}, expected = owner, replace = false, previous = null) => as(owner,
  'select public.complete_learner_onboarding($1,$2,$3::jsonb,15,$4,$5)',
  [expected, id, JSON.stringify(answers(priority)), replace, previous], extra);
const snapshot = async () => (await db.query('select to_jsonb(t) value from learner_onboarding t order by user_id')).rows;
const denied = (fn, code = '42501') => assert.rejects(fn, e => e.code === code);
async function check(name, fn) {
  try { await fn(); passed++; console.log('PASS', name); }
  catch (e) { failed++; console.log('FAIL', name, e.code ?? e.message); }
}
try {
  await db.exec(`create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
    create schema auth; create table auth.users(id uuid primary key,email text unique,raw_user_meta_data jsonb default '{}');
    create function auth.uid() returns uuid language sql stable as $$select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid$$;
    create function auth.jwt() returns jsonb language sql stable as $$select nullif(current_setting('request.jwt.claims',true),'')::jsonb$$;
    grant usage on schema public,auth to anon,authenticated,service_role;`);
  const sourceMigrations = process.argv.includes('--all-migrations')
    ? readdirSync('supabase/migrations').filter(f => f.endsWith('.sql') && f !== migration).sort()
    : ['20261212044447_studydeck_initial_schema.sql','20261212150900_learner_onboarding.sql',
      '20261212160000_learner_profile_integrity.sql','20261215142040_onboarding_practice_priority.sql'];
  for (const f of sourceMigrations)
    await db.exec(readFileSync('supabase/migrations/' + f, 'utf8'));
  await db.query('insert into auth.users(id,email,raw_user_meta_data) values($1,$2,$3),($4,$5,$6)',
    [A,'a@example.test','{"role":"admin","full_name":"Synthetic A"}',B,'b@example.test','{}']);
  for (const owner of [A, B]) await as(owner, "select public.accept_learner_consent($1,1,1,'over16_or_guardian_consent')", [owner]);
  const before = await snapshot();
  if (!process.argv.includes('--baseline')) {
    assert(migration, 'CLI-created auth guard migration missing');
    await db.exec(readFileSync('supabase/migrations/' + migration, 'utf8'));
  }
  await check('migration preserves every existing onboarding field', async () => assert.deepEqual(await snapshot(), before));
  await check('old RPC cannot bypass priority projection', async () => {
    await complete(A, 'draft-a', 'reading');
    const row = (await as(A,'select preferred_skills,onboarding_version from learner_onboarding'))[0];
    assert.deepEqual(row.preferred_skills,['reading']); assert.equal(row.onboarding_version,3);
  });
  await check('anonymous Auth cannot call legacy completion', async () => denied(() => complete(B,'anonymous','writing',{is_anonymous:true})));
  await check('anonymous Auth cannot accept consent even with email claim', async () => denied(() => as(B,
    "select public.accept_learner_consent($1,1,1,'over16_or_guardian_consent')",[B],{is_anonymous:true})));
  await check('anonymous Auth cannot sync presentation profile', async () => denied(() => as(B,'select public.sync_learner_profile()',[],{is_anonymous:true})));
  await check('missing identity cannot sync or complete', async () => {
    await denied(() => as(null,'select public.sync_learner_profile()'));
    await denied(() => complete(null,'missing','reading',{},A));
  });
  await check('A cannot write or read B onboarding', async () => {
    await denied(() => complete(A,'forged','writing',{},B));
    assert.equal((await as(A,'select user_id from learner_onboarding where user_id=$1',[B])).length,0);
  });
  await check('retry preserves timestamps and exact profile', async () => {
    const saved = await snapshot(); await complete(A,'draft-a','reading'); assert.deepEqual(await snapshot(),saved);
  });
  await check('changed same draft and unconfirmed replacement are denied', async () => {
    await denied(() => complete(A,'draft-a','writing'),'22023');
    await denied(() => complete(A,'draft-new','writing'),'23505');
    await denied(() => complete(A,'draft-new','writing',{},A,true,'stale-draft'),'23505');
  });
  await check('confirmed replacement and no preference stay coherent', async () => {
    await complete(A,'draft-new','no_preference',{},A,true,'draft-a');
    assert.deepEqual((await as(A,'select preferred_skills from learner_onboarding'))[0].preferred_skills,[]);
  });
  await check('priority wrapper retains same contract', async () => {
    await as(B,'select public.complete_learner_onboarding_priority($1,$2,$3::jsonb,15)',[B,'draft-b',JSON.stringify(answers('grammar'))]);
    assert.deepEqual((await as(B,'select preferred_skills from learner_onboarding'))[0].preferred_skills,['grammar']);
  });
  await check('expired consent denies completion', async () => {
    await db.query('update learner_onboarding set terms_version=null where user_id=$1',[B]);
    await denied(() => complete(B,'expired','reading',{},B,true,'draft-b'));
  });
  await check('user metadata never promotes server role', async () => {
    await as(A,'select public.sync_learner_profile()');
    assert.equal((await as(A,'select role::text value from public.users'))[0].value,'Learner');
  });
  await check('anonymous SQL role has no RPC execute grant', async () => {
    for (const sql of ['select public.sync_learner_profile()',
      `select public.accept_learner_consent('${A}',1,1,'over16_or_guardian_consent')`])
      await denied(() => as(null,sql,[],{},'anon'));
  });
  await check('legacy referral remains valid without inventing priorities', async () => {
    await as(A,'select public.complete_learner_onboarding($1,$2,$3::jsonb,15,true,$4)',
      [A,'legacy-draft',JSON.stringify({goal:'Historical goal',level:'Historical level',time:'15 phút/ngày',referral:'Friend'}),'draft-new']);
    const row = (await as(A,'select responses,preferred_skills from learner_onboarding'))[0];
    assert.equal(row.responses.referral,'Friend'); assert.deepEqual(row.preferred_skills,[]);
  });
  await check('reapply is non-destructive', async () => {
    if (process.argv.includes('--baseline')) return;
    const saved = await snapshot(); await db.exec(readFileSync('supabase/migrations/'+migration,'utf8'));
    assert.deepEqual(await snapshot(),saved);
  });
  console.log(JSON.stringify({passed,failed,environment:'local PostgreSQL synthetic identities; not live OAuth/RLS acceptance'}));
  if (failed) process.exitCode=1;
} finally { await db.close(); }
