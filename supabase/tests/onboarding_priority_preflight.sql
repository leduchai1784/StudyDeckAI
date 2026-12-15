select jsonb_build_object(
  'columns',(select jsonb_agg(jsonb_build_object('name',column_name,'type',data_type) order by ordinal_position) from information_schema.columns where table_schema='public' and table_name='learner_onboarding'),
  'functions',(select jsonb_agg(jsonb_build_object('name',n.nspname||'.'||p.proname,'definition',pg_get_functiondef(p.oid))) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where (n.nspname='public' and p.proname in ('complete_learner_onboarding','complete_learner_onboarding_priority','has_current_learner_consent')) or (n.nspname='studydeck_private' and p.proname='valid_onboarding')),
  'migration_columns',(select jsonb_agg(column_name) from information_schema.columns where table_schema='supabase_migrations' and table_name='schema_migrations'),
  'constraints',(select jsonb_agg(pg_get_constraintdef(oid)) from pg_constraint where conrelid='public.learner_onboarding'::regclass),
  'rls',(select relrowsecurity from pg_class where oid='public.learner_onboarding'::regclass),
  'grants',(select jsonb_agg(jsonb_build_object('role',grantee,'privilege',privilege_type)) from information_schema.role_table_grants where table_schema='public' and table_name='learner_onboarding'),
  'learner_rows',(select count(*) from public.learner_onboarding),
  'learner_hash',(select md5(coalesce(string_agg(to_jsonb(x)::text,'' order by user_id),'')) from public.learner_onboarding x)
) metadata;
