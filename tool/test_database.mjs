// Disposable PostgreSQL WASM checks. Never accepts a remote URL or credentials.
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import { vector } from '../scratch/phase3-db/node_modules/@electric-sql/pglite-pgvector/dist/index.js';

const root = new URL('../', import.meta.url);
const read = path => readFileSync(new URL(path, root), 'utf8');
let db = new PGlite({ extensions: { vector } });
const results = [];
async function run(name, sql) {
  await db.exec(sql);
  results.push(name);
  console.log('PASS', name);
}
try {
  const bootstrap = `
    create role anon nologin; create role authenticated nologin;
    create role service_role nologin bypassrls;
    create schema auth;
    create table auth.users(id uuid primary key, email text unique, raw_user_meta_data jsonb default '{}');
    create table auth.sessions(id uuid primary key,user_id uuid not null references auth.users(id) on delete cascade);
    create function auth.uid() returns uuid language sql stable as $$
      select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid $$;
    create function auth.jwt() returns jsonb language sql stable as $$
      select nullif(current_setting('request.jwt.claims',true),'')::jsonb $$;
    grant usage on schema public,auth to anon,authenticated,service_role;
    grant execute on function auth.uid(),auth.jwt() to anon,authenticated,service_role;
  `;
  await run('isolated_auth_fixture', bootstrap);
  const migrations = readdirSync(new URL('supabase/migrations/', root)).filter(n => n.endsWith('.sql')).sort();
  await run(migrations[0], read('supabase/migrations/' + migrations[0]));
  const columns = (await db.query(`select table_name,column_name,data_type,udt_name,is_nullable,column_default from information_schema.columns where table_schema='public' order by table_name,ordinal_position`)).rows;
  const live = JSON.parse(read('docs/database_catalog_20261212.json'));
  const key = c => [c.table_name,c.column_name,c.data_type,c.udt_name,c.is_nullable,c.column_default].join('|');
  if (columns.length !== live.columns.length || columns.some(c => !live.columns.some(l => key(l) === key(c)))) throw new Error('Initial migration differs from live column metadata');
  const types = (await db.query(`select c.relname as table_name,a.attname as column_name,format_type(a.atttypid,a.atttypmod) as formatted_type from pg_attribute a join pg_class c on c.oid=a.attrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and a.attnum>0 and not a.attisdropped order by c.relname,a.attnum`)).rows;
  const liveTypes = JSON.parse(read('docs/database_types_20261212.json')).columns;
  if (JSON.stringify(types) !== JSON.stringify(liveTypes)) throw new Error('Initial migration formatted types differ from live');
  results.push('live_initial_column_parity_' + columns.length);
  try {
    await db.exec(read('supabase/migrations/20261212160000_learner_profile_integrity.sql'));
    throw new Error('Missing onboarding dependency was silently ignored');
  } catch (error) {
    if (error.code !== '42P01') throw error;
    await db.exec('rollback');
    results.push('missing_onboarding_dependency_fails_without_partial_commit');
  }
  for (const file of migrations.slice(1)) await run('clean_' + file, read('supabase/migrations/' + file));
  await db.close();
  db = new PGlite({ extensions: { vector } });
  await run('upgrade_auth_fixture', bootstrap);
  await run('upgrade_initial_schema', read('supabase/migrations/' + migrations[0]));
  // Upgrade fixture: existing catalog/profile/activity must survive pending migrations.
  await run('existing_data_fixture', read('supabase/seed.sql') + `
    insert into auth.users(id,email) values('11111111-1111-4111-8111-111111111111','legacy@example.test');
    insert into public.users(id,email,full_name) values('11111111-1111-4111-8111-111111111111','legacy@example.test','Retained name');
    insert into public.learning_logs(user_id,activity_type) values('11111111-1111-4111-8111-111111111111','lesson_view');
  `);
  const before = {};
  for (const table of live.tables) before[table.name] = (await db.query(`select to_jsonb(t) as row from public.${table.name} t order by id`)).rows;
  for (const file of migrations.slice(1)) await run(file, read('supabase/migrations/' + file));
  for (const table of live.tables) {
    const legacyColumns = columns.filter(c => c.table_name === table.name).map(c => c.column_name);
    if (!legacyColumns.length) throw new Error('Missing legacy metadata: ' + table.name);
    const projection = legacyColumns.map(c => '"' + c.replaceAll('"', '""') + '"').join(',');
    const after = (await db.query(`select to_jsonb(t) as row from (select ${projection} from public.${table.name}) t order by id`)).rows;
    if (JSON.stringify(before[table.name]) !== JSON.stringify(after)) throw new Error('Existing data changed in ' + table.name);
  }
  results.push('all_32_existing_tables_data_preserved');
  const catalogImpact = [];
  const catalogTables = (await db.query(`select table_name from information_schema.columns where table_schema='public' and column_name='review_status' order by table_name`)).rows;
  for (const { table_name: table } of catalogTables) {
    const counts = (await db.query(`select count(*)::int as total, count(*) filter(where review_status='pending')::int as pending, count(*) filter(where review_status='approved')::int as approved, count(*) filter(where review_status='rejected')::int as rejected, count(*) filter(where catalog_access='reference')::int as reference, count(*) filter(where review_basis is not null)::int as reviewed_basis from public.${table}`)).rows[0];
    // The legacy demo seed has no eligible cleaned-app vocabulary bindings.
    if (counts.total !== before[table].length || counts.pending !== counts.total || counts.reference !== counts.total || counts.reviewed_basis !== 0) throw new Error('Catalog upgrade impact mismatch: ' + table);
    const policy = (await db.query(`select c.relrowsecurity as enabled, has_table_privilege('anon',c.oid,'INSERT,UPDATE,DELETE') as anon_write, has_table_privilege('authenticated',c.oid,'INSERT,UPDATE,DELETE') as auth_write from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=$1`, [table])).rows[0];
    if (!policy?.enabled || policy.anon_write || policy.auth_write) throw new Error('Catalog RLS/write boundary mismatch: ' + table);
    const visible = async role => {
      await db.exec('begin; set local role ' + role);
      try { return (await db.query(`select id from public.${table} order by id`)).rows; }
      finally { await db.exec('rollback'); }
    };
    const expected = (await db.query(`select id from public.${table} order by id`)).rows;
    const anon = await visible('anon');
    const authenticated = await visible('authenticated');
    if (JSON.stringify(anon) !== JSON.stringify(expected) || JSON.stringify(authenticated) !== JSON.stringify(expected)) throw new Error('Legacy reference access mismatch: ' + table);
    catalogImpact.push({ table, before_records: before[table].length, ...counts, anonymous_accessible: anon.length });
  }
  results.push('catalog_upgrade_preserves_rows_and_reference_access');
  // Exercise the historical pending/approved RLS suite with hidden fixtures,
  // not reference-published fixtures. The publication contract was checked above.
  for (const { table_name: table } of catalogTables) {
    await db.exec(`update public.${table} set catalog_access='hidden'`);
  }
  await run('phase5_1b_legacy_consent_visibility_preserves_history', read('supabase/tests/phase5_1b_consent.sql'));
  await run('onboarding_existing_regressions', read('supabase/tests/learner_onboarding.sql'));
  await run('two_identity_fixtures', `insert into auth.users(id,email) values
    ('22222222-2222-4222-8222-222222222222','two@example.test'),
    ('33333333-3333-4333-8333-333333333333','three@example.test');`);
  for (const [id,email] of [['22222222-2222-4222-8222-222222222222','two@example.test'],['33333333-3333-4333-8333-333333333333','three@example.test']]) {
    await run('private_fixture_' + email, read('supabase/seed_demo_account.sql').replace("demo_user constant uuid := '00000000-0000-0000-0000-000000000000'", "demo_user constant uuid := '" + id + "'"));
    await run('consent_fixture_' + email, `begin; set local role authenticated;
      select set_config('request.jwt.claims','${JSON.stringify({sub:id,email})}',true);
      select public.accept_learner_consent('${id}',1,1,'over16_or_guardian_consent'); commit;`);
  }
  await run('phase3_rls_integrity_regressions', read('supabase/tests/phase3.sql'));
  await run('shared_rag_proposal_empty_registry', read('docs/sql/SHARED_RAG_CATALOG_RPC_PROPOSAL.sql'));
  await run('shared_rag_exact_caller_rls_fixture', read('supabase/tests/shared_rag_catalog_proposal.sql'));
  await run('shared_rag_provider_empty_proposal', read('docs/sql/SHARED_RAG_PROVIDER_RUNTIME_PROPOSAL.sql'));
  await run('shared_rag_provider_consent_quota_fixture', read('supabase/tests/shared_rag_provider_runtime_proposal.sql'));
  const flashV2 = read('docs/sql/SHARED_RAG_PROVIDER_FLASH_V2_PROPOSAL.sql');
  // Existing v1 provider state must cause a hard transactional abort. This
  // isolated synthetic row is retained and inspected before fixture cleanup.
  await db.exec(`insert into studydeck_shared_rag.provider_consent(user_id,session_id,epoch,policy_version,consented)
    values('11111111-1111-4111-8111-111111111111','11111111-1111-4111-8111-111111111112','11111111-1111-4111-8111-111111111113','shared-deepseek-v1',false)`);
  try {
    await db.exec(flashV2);
    throw new Error('Provider v2 silently rewrote historical provider state');
  } catch (error) {
    if (error.code !== 'P0001' || !String(error.message).includes('requires empty v1 provider state')) throw error;
    await db.exec('rollback');
    const retained = (await db.query("select count(*)::int as n from studydeck_shared_rag.provider_consent where policy_version='shared-deepseek-v1'")).rows[0];
    if (retained.n !== 1) throw new Error('Historical provider row was not preserved');
    results.push('flash_v2_guard_preserves_existing_historical_state');
    // Delete only the explicitly inserted disposable test row, never live data.
    await db.exec("delete from studydeck_shared_rag.provider_consent where user_id='11111111-1111-4111-8111-111111111111' and session_id='11111111-1111-4111-8111-111111111112'");
  }
  await run('shared_rag_provider_flash_v2_empty_proposal', flashV2);
  await run('shared_rag_provider_flash_v2_consent_quota_fixture', read('supabase/tests/shared_rag_provider_flash_v2_proposal.sql'));
  await run('shared_rag_public_examples_empty_proposal', read('docs/sql/SHARED_RAG_PUBLIC_EXAMPLES_PROPOSAL.sql'));
  await run('shared_rag_public_examples_auth_fixture', read('supabase/tests/shared_rag_public_examples_proposal.sql'));
  await run('shared_rag_public_examples_rate_empty_proposal', read('docs/sql/SHARED_RAG_PUBLIC_EXAMPLES_RATE_PROPOSAL.sql'));
  await run('shared_rag_public_examples_rate_fixture', read('supabase/tests/shared_rag_public_examples_rate_proposal.sql'));
  await run('learning_selector_empty_proposal', read('docs/sql/LEARNING_ACTION_SELECTOR_PROPOSAL.sql'));
  await run('learning_selector_consent_quota_fixture', read('supabase/tests/learning_action_selector_proposal.sql'));
  await run('learning_selector_public_empty_proposal', read('docs/sql/LEARNING_ACTION_SELECTOR_PUBLIC_PROPOSAL.sql'));
  await run('learning_selector_public_consent_quota_fixture', read('supabase/tests/learning_action_selector_public_proposal.sql'));
  const versions = { pglite: JSON.parse(read('scratch/phase3-db/node_modules/@electric-sql/pglite/package.json')).version,
    pgvector: JSON.parse(read('scratch/phase3-db/node_modules/@electric-sql/pglite-pgvector/package.json')).version,
    postgres: (await db.query("select current_setting('server_version') as version")).rows[0].version,
    live_metadata_postgres: live.server_version };
  const report = { environment: 'PGlite PostgreSQL WASM; local only; auth.uid/JWT fixtures, not real GoTrue/OAuth', versions, migrations, catalog_impact: catalogImpact, passed: results, remote_mutations: false };
  writeFileSync(new URL('docs/database_test_results.json', root), JSON.stringify(report, null, 2) + '\n');
} catch (error) {
  console.error('FAIL', error.code ?? 'runner', error.message);
  process.exitCode = 1;
} finally { await db.close(); }
