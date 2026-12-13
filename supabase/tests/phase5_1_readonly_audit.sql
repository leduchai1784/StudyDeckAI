-- Metadata only; safe for CLI db query --read-only. No user rows or secrets.
select jsonb_build_object(
  'onboarding_table', to_regclass('public.learner_onboarding'),
  'matching_tables', (select jsonb_agg(jsonb_build_object('schema',table_schema,'table',table_name))
    from information_schema.tables where table_name='learner_onboarding'),
  'migrations', (select jsonb_agg(version order by version) from supabase_migrations.schema_migrations),
  'onboarding_functions', (select jsonb_agg(jsonb_build_object('name',p.proname,'schema',n.nspname,
      'security_definer',p.prosecdef,'arguments',pg_get_function_identity_arguments(p.oid)))
    from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'
      and p.proname in ('accept_learner_consent','complete_learner_onboarding','sync_learner_profile','has_current_learner_consent')),
  'catalog_review_columns', (select count(*) from information_schema.columns
    where table_schema='public' and column_name='review_status'),
  'public_rls_tables', (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relkind='r' and c.relrowsecurity),
  'postgrest_schema_settings', (select jsonb_agg(setting) from pg_db_role_setting s,
    unnest(s.setconfig) setting where setting like 'pgrst.db_schemas=%')
) as audit;
