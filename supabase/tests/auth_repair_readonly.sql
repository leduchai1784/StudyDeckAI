-- Post-repair metadata/counts only; never exposes identities or answers.
select jsonb_build_object(
  'migration_versions', (select jsonb_agg(version order by version)
    from supabase_migrations.schema_migrations),
  'public_tables', (select count(*) from pg_tables where schemaname='public'),
  'public_rls_tables', (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relkind='r' and c.relrowsecurity),
  'auth_accounts', (select count(*) from auth.users),
  'public_profiles', (select count(*) from public.users),
  'onboarding_records', (select count(*) from public.learner_onboarding),
  'current_consents', (select count(*) from public.learner_onboarding
    where terms_version=1 and privacy_policy_version=1 and terms_accepted_at is not null
      and privacy_accepted_at is not null and age_declaration_at is not null
      and age_declaration='over16_or_guardian_consent'),
  'completed_onboarding', (select count(*) from public.learner_onboarding
    where onboarding_completed_at is not null),
  'anon_can_select_onboarding', has_table_privilege('anon','public.learner_onboarding','SELECT'),
  'authenticated_can_select_onboarding', has_table_privilege('authenticated','public.learner_onboarding','SELECT'),
  'authenticated_can_insert_onboarding', has_table_privilege('authenticated','public.learner_onboarding','INSERT'),
  'authenticated_can_update_onboarding', has_table_privilege('authenticated','public.learner_onboarding','UPDATE'),
  'onboarding_policies', (select jsonb_agg(jsonb_build_object('name',policyname,'roles',roles,'using',qual))
    from pg_policies where schemaname='public' and tablename='learner_onboarding'),
  'rpc_security', (select jsonb_agg(jsonb_build_object('name',p.proname,
    'fixed_search_path',p.proconfig,'anon_execute',has_function_privilege('anon',p.oid,'EXECUTE'),
    'authenticated_execute',has_function_privilege('authenticated',p.oid,'EXECUTE')) order by p.proname)
    from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'
    and p.proname in ('accept_learner_consent','complete_learner_onboarding','sync_learner_profile','has_current_learner_consent')),
  'catalog_review_columns', (select count(*) from information_schema.columns
    where table_schema='public' and column_name='review_status'),
  'unvalidated_public_foreign_keys', (select count(*) from pg_constraint c
    join pg_namespace n on n.oid=c.connamespace where n.nspname='public' and c.contype='f' and not c.convalidated),
  'storage_objects', (select count(*) from storage.objects)
) as verification;
