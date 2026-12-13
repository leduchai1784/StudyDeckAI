-- Administrative metadata/counts only. Run with db query --read-only.
-- Never reads profile values, account identities, token values or file paths.
with table_counts as (
  select tablename,
    ((xpath('/row/c/text()', query_to_xml(
      format('select count(*) as c from public.%I', tablename), false, true, '')))[1]::text)::bigint as records
  from pg_tables where schemaname='public'
), fk_queries as (
  select c.conname, n.nspname as child_schema, t.relname as child_table,
    c.convalidated,
    format('select count(*) as c from %I.%I child where %s and not exists (select 1 from %I.%I parent where %s)',
      n.nspname,t.relname,
      string_agg(format('child.%I is not null', a.attname),' and ' order by keys.ord),
      pn.nspname,pt.relname,
      string_agg(format('parent.%I = child.%I',pa.attname,a.attname),' and ' order by keys.ord)) as sql
  from pg_constraint c
  join pg_class t on t.oid=c.conrelid join pg_namespace n on n.oid=t.relnamespace
  join pg_class pt on pt.oid=c.confrelid join pg_namespace pn on pn.oid=pt.relnamespace
  cross join lateral unnest(c.conkey,c.confkey) with ordinality keys(child_att,parent_att,ord)
  join pg_attribute a on a.attrelid=t.oid and a.attnum=keys.child_att
  join pg_attribute pa on pa.attrelid=pt.oid and pa.attnum=keys.parent_att
  where c.contype='f' and n.nspname='public'
  group by c.oid,c.conname,n.nspname,t.relname,c.convalidated,pn.nspname,pt.relname
), fk_counts as (
  select conname,child_table,convalidated,
    ((xpath('/row/c/text()',query_to_xml(sql,false,true,'')))[1]::text)::bigint as orphan_records
  from fk_queries
)
select jsonb_build_object(
  'public_table_count',(select count(*) from table_counts),
  'auth_account_count',(select count(*) from auth.users),
  'public_profile_count',(select count(*) from public.users),
  'onboarding_table',to_regclass('public.learner_onboarding'),
  'table_records',(select jsonb_object_agg(tablename,records) from table_counts),
  'migration_versions',(select jsonb_agg(version order by version) from supabase_migrations.schema_migrations),
  'rls_policies',(select jsonb_agg(jsonb_build_object('table',tablename,'name',policyname,'permissive',permissive,'roles',roles,'command',cmd,'using',qual,'with_check',with_check) order by tablename,policyname) from pg_policies where schemaname='public'),
  'rpc_functions',(select jsonb_agg(jsonb_build_object('name',p.proname,'arguments',pg_get_function_identity_arguments(p.oid),'security_definer',p.prosecdef) order by p.proname) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'),
  'foreign_keys',(select jsonb_agg(jsonb_build_object('constraint',conname,'table',child_table,'validated',convalidated,'orphan_records',orphan_records) order by child_table,conname) from fk_counts),
  'storage_bucket_count',(select count(*) from storage.buckets),
  'storage_object_metadata_count',(select count(*) from storage.objects)
) as preflight;
