// Disposable PostgreSQL WASM only. No remote URL, credentials or Cloud mutations.
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import { vector } from '../scratch/phase3-db/node_modules/@electric-sql/pglite-pgvector/dist/index.js';

const root = new URL('../', import.meta.url);
const read = path => readFileSync(new URL(path, root), 'utf8');
const migration = 'supabase/migrations/20261216070000_entry_check_sync.sql';
const db = new PGlite({ extensions: { vector } });
const passed = [];
async function run(name, sql) {
  await db.exec(sql);
  passed.push(name);
  console.log('PASS', name);
}
async function protectedSnapshot() {
  const result = {};
  for (const name of ['users', 'learner_onboarding']) {
    const order = name === 'users' ? 'id' : 'user_id';
    result[name] = (await db.query(`select to_jsonb(t) as row from public.${name} t order by ${order}`)).rows;
  }
  return JSON.stringify(result);
}
try {
  await run('isolated_auth_fixture', `
    create role anon nologin; create role authenticated nologin;
    create role service_role nologin bypassrls;
    create schema auth;
    create table auth.users(id uuid primary key, email text unique, raw_user_meta_data jsonb default '{}');
    create function auth.uid() returns uuid language sql stable as $$
      select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid $$;
    create function auth.jwt() returns jsonb language sql stable as $$
      select nullif(current_setting('request.jwt.claims',true),'')::jsonb $$;
    grant usage on schema public,auth to anon,authenticated,service_role;
    grant execute on function auth.uid(),auth.jwt() to anon,authenticated,service_role;
  `);
  // Apply only the deployed-shaped dependencies, not unrelated pending packages.
  for (const file of [
    '20261212044447_studydeck_initial_schema.sql',
    '20261212150900_learner_onboarding.sql',
    '20261212160000_learner_profile_integrity.sql',
    '20261215142040_onboarding_practice_priority.sql',
  ]) await run('dependency_' + file, read('supabase/migrations/' + file));

  await run('existing_profile_fixtures', `
    insert into auth.users(id,email) select
      ('11111111-1111-4111-8111-' || lpad(i::text,12,'0'))::uuid,
      'entry-sync-' || i || '@example.test' from generate_series(1,5) i;
    insert into public.users(id,email,full_name) select id,email,'Retained profile' from auth.users;
    insert into public.learner_onboarding(user_id,terms_version,privacy_policy_version,
      terms_accepted_at,privacy_accepted_at,age_declaration,age_declaration_at,
      completed_draft_id,responses,study_minutes,onboarding_completed_at,preferred_skills)
    select id,case when right(id::text,1)='3' then null else 1 end,1,
      now(),now(),'over16_or_guardian_consent',now(),'existing-' || id::text,
      jsonb_build_object('goal','Retained goal','level','Retained self-report',
        'time','15 phút/ngày','practice_priority','grammar'),15,
      case when right(id::text,1)='4' then null else now() end,array['grammar']
    from auth.users;
  `);
  const before = await protectedSnapshot();
  const columnsBefore = (await db.query(`select table_name,column_name,data_type,is_nullable,column_default
    from information_schema.columns where table_schema='public' order by table_name,ordinal_position`)).rows;
  await run('actual_entry_check_migration', read(migration));
  if (await protectedSnapshot() !== before) throw new Error('Migration changed existing profile rows');
  const columnsAfter = (await db.query(`select table_name,column_name,data_type,is_nullable,column_default
    from information_schema.columns where table_schema='public' and table_name<>'entry_check_states'
    order by table_name,ordinal_position`)).rows;
  if (JSON.stringify(columnsBefore) !== JSON.stringify(columnsAfter)) throw new Error('Legacy schema changed');
  passed.push('migration_preserves_all_legacy_columns_and_profile_rows');
  console.log('PASS', passed.at(-1));
  const source = read('supabase/tests/entry_check_sync.sql');
  const cases = source.split(/^-- CASE: /m).slice(1);
  for (const block of cases) {
    const newline = block.indexOf('\n');
    await run(block.slice(0, newline).trim(), block.slice(newline + 1));
  }
  if (await protectedSnapshot() !== before) throw new Error('Tests changed protected profile fixtures');
  if ((await db.query('select count(*)::int as n from public.entry_check_states')).rows[0].n !== 0) {
    throw new Error('SQL fixtures failed to roll back');
  }
  console.log(JSON.stringify({
    environment: 'PGlite PostgreSQL WASM; local synthetic auth.uid/JWT; no real GoTrue/PostgREST or concurrent sessions',
    postgres: (await db.query("select current_setting('server_version') as version")).rows[0].version,
    migration_sha256: createHash('sha256').update(read(migration)).digest('hex'),
    passed: passed.length, remote_mutations: false,
    limits: 'Docker unavailable; Cloud apply, live RLS/JWT/RPC and parallel-session lock scheduling unverified',
  }));
} catch (error) {
  console.error('FAIL', error.code ?? 'runner', error.message);
  process.exitCode = 1;
} finally { await db.close(); }
