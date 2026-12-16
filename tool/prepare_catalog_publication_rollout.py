"""Build the group-1 atomic Cloud package; no credentials/network/execution.

The private preflight contains aggregate hashes only and remains Git-ignored.
Run only this reviewed package through apply_migration, never generic db push.
"""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'scratch/phase3-catalog'


def prepare():
    paths = list((ROOT / 'supabase/migrations').glob('*_catalog_publication_gate.sql'))
    if len(paths) != 1:
        raise ValueError('Expected one publication gate migration')
    source = paths[0].read_text(encoding='utf-8-sig').replace('\r\n', '\n').strip()
    if source.count('\nbegin;\n') != 1 or not source.endswith('commit;'):
        raise ValueError('Unexpected transaction structure')
    body = source.replace('\nbegin;\n', '\n', 1)[:-len('commit;')]
    baseline = json.loads((OUT / 'baseline.json').read_text(encoding='utf-8'))
    if len(baseline) != 33:
        raise ValueError('Re-audit changed public schema')
    values = []
    for row in baseline:
        name, digest = row['table_name'], row['row_hash']
        if not name.replace('_', '').isalnum() or len(digest) != 32 or any(c not in '0123456789abcdef' for c in digest):
            raise ValueError('Invalid baseline')
        values.append(f"('{name}',{int(row['row_count'])},'{digest}')")
    header = """-- Owner-authorized group 1; single project sxrbxlsuuqidjrpgzxwb.
-- Aggregate-only private preflight. No user records or credentials in package.
begin;
set local lock_timeout='5s';
set local statement_timeout='120s';
do $$ declare t record; begin
  if array(select version from supabase_migrations.schema_migrations order by version)
    is distinct from array['20261212044447','20261212150900','20261212160000','20261214033009','20261215142040']::text[] then
    raise exception 'Cloud ledger changed; re-audit'; end if;
  if (select count(*) from pg_tables where schemaname='public') <> 33
    or exists(select 1 from information_schema.columns where table_schema='public' and column_name in ('review_status','catalog_access','review_basis')) then
    raise exception 'Cloud schema changed; re-audit'; end if;
  for t in select tablename from pg_tables where schemaname='public' order by tablename loop
    execute format('lock table public.%I in share row exclusive mode',t.tablename);
  end loop;
end $$;
create temporary table catalog_preservation(table_name text primary key,row_count bigint,row_hash text) on commit drop;
insert into catalog_preservation values
""" + ',\n'.join(values) + ';\n'
    verify = """
do $$ declare t record; n bigint; h text; begin
  for t in select * from catalog_preservation order by table_name loop
    execute format('select count(*),md5(coalesce(string_agg(md5((to_jsonb(x)-array[''review_status'',''catalog_access'',''review_basis''])::text),'''' order by md5((to_jsonb(x)-array[''review_status'',''catalog_access'',''review_basis''])::text)),'''')) from public.%I x',t.table_name) into n,h;
    if n is distinct from t.row_count or h is distinct from t.row_hash then
      raise exception 'Protected content changed in %; abort entire transaction',t.table_name;
    end if;
  end loop;
end $$;
"""
    footer = """
do $$ begin
  if (select count(*) from pg_policies where schemaname='public' and policyname='approved_catalog_required' and permissive='RESTRICTIVE') <> 18 then
    raise exception 'Missing catalog gates'; end if;
  if (select count(*) from public.vocabulary where review_status='approved') <> 894
    or (select count(*) from public.vocabulary v join public.lessons l on l.id=v.lesson_id join public.courses c on c.id=l.course_id where v.review_status='approved' and c.topic='studydeck.catalog.v1.cefr') <> 180
    or (select count(*) from public.vocabulary v join public.lessons l on l.id=v.lesson_id join public.courses c on c.id=l.course_id where v.review_status='approved' and c.topic='studydeck.catalog.v1.expanded_cefr') <> 334
    or (select count(*) from public.vocabulary v join public.lessons l on l.id=v.lesson_id join public.courses c on c.id=l.course_id where v.review_status='approved' and c.topic='studydeck.catalog.v1.expanded_topic') <> 380 then
    raise exception 'Owner approval scope mismatch'; end if;
end $$;
commit;
"""
    sql = header + verify + body + verify + footer
    (OUT / 'apply.sql').write_text(sql, encoding='utf-8', newline='\n')
    manifest = {'migration': str(paths[0].relative_to(ROOT)),
                'source_sha256': hashlib.sha256(paths[0].read_bytes()).hexdigest(),
                'apply_sha256': hashlib.sha256(sql.encode()).hexdigest(),
                'protected_tables': len(baseline), 'expected_approved_words': 894}
    (OUT / 'manifest.json').write_text(json.dumps(manifest, indent=2)+'\n', encoding='utf-8')
    print(json.dumps(manifest))


if __name__ == '__main__':
    prepare()
