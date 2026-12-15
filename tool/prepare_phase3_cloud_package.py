"""Build reviewable SQL only; no DB/network transport, secrets or auto-approval."""
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCES = [
    '20261212161000_approved_catalog_access.sql',
    '20261213120638_assessment_security_remediation.sql',
    '20261214160822_phase3_assessment_finalization.sql',
]
DEPLOYED = ['20261212044447', '20261212150900', '20261212160000', '20261214033009']


def package():
    bodies, ledger, files = [], [], []
    for name in SOURCES:
        raw = (ROOT / 'supabase/migrations' / name).read_bytes()
        sql = raw.decode('utf-8-sig').replace('\r\n', '\n').strip()
        if len(re.findall(r'^begin;$', sql, re.M)) != 1 or not sql.endswith('commit;'):
            raise ValueError('Unexpected outer transaction: ' + name)
        body = re.sub(r'^begin;\n', '', sql, count=1, flags=re.M)[:-len('commit;')].rstrip()
        bodies.append('-- SOURCE: ' + name + '\n' + body)
        digest = hashlib.sha256(raw).hexdigest()
        version, title = name[:-4].split('_', 1)
        tag = '$phase3_source_' + digest[:16] + '$'
        if tag in sql:
            raise ValueError('SQL delimiter collision')
        ledger.append(f"insert into supabase_migrations.schema_migrations(version,name,statements) "
                      f"values('{version}','{title}',array[{tag}{sql}{tag}]);")
        files.append({'file': 'supabase/migrations/' + name, 'sha256': digest})
    header = """-- PROPOSAL ONLY. Owner approval + private backup required before execution.
-- Exact target: StudyDeckAI / sxrbxlsuuqidjrpgzxwb / Free.
-- Run once in Dashboard SQL Editor after verifying project; NOT db push.
-- Contains migration ledger writes so existing source versions are not replayed.
begin;
set local lock_timeout='5s';
set local statement_timeout='120s';
do $$ begin
  if array(select version from supabase_migrations.schema_migrations order by version)
    is distinct from array['20261212044447','20261212150900','20261212160000','20261214033009']::text[] then
    raise exception 'Migration ledger changed: stop and re-audit'; end if;
  if to_regclass('studydeck_private.question_answer_keys') is not null
    or exists(select 1 from information_schema.columns where table_schema='public' and column_name='review_status') then
    raise exception 'Pending schema already exists: stop and re-audit'; end if;
end $$;
-- Short maintenance window: block concurrent public-table writes while hashing.
do $$ declare t record; begin
  for t in select tablename from pg_tables where schemaname='public' order by tablename loop
    execute format('lock table public.%I in share row exclusive mode',t.tablename);
  end loop;
end $$;
create temporary table phase3_preservation(
  table_name text primary key,row_count bigint,content_sha256 text
) on commit drop;
do $$ declare t record; n bigint; h text; begin
  for t in select tablename from pg_tables where schemaname='public' order by tablename loop
    execute format('select count(*),encode(sha256(convert_to(coalesce(string_agg((to_jsonb(x)-array[''review_status'',''score_origin''])::text,E''\\n'' order by (to_jsonb(x)-array[''review_status'',''score_origin''])::text),''''),''UTF8'')),''hex'') from public.%I x',t.tablename) into n,h;
    insert into phase3_preservation values(t.tablename,n,h);
  end loop;
end $$;
"""
    footer = """
-- Preserve every original field/row, excluding ONLY new review/provenance fields.
do $$ declare t record; n bigint; h text; begin
  for t in select * from phase3_preservation order by table_name loop
    execute format('select count(*),encode(sha256(convert_to(coalesce(string_agg((to_jsonb(x)-array[''review_status'',''score_origin''])::text,E''\\n'' order by (to_jsonb(x)-array[''review_status'',''score_origin''])::text),''''),''UTF8'')),''hex'') from public.%I x',t.table_name) into n,h;
    if n<>t.row_count or h<>t.content_sha256 then
      raise exception 'Existing data changed: %; entire package rolls back',t.table_name; end if;
  end loop;
  if exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname in ('public','studydeck_private') and c.relkind='r' and not c.relrowsecurity) then
    raise exception 'RLS invariant failed'; end if;
  if has_column_privilege('anon','public.lessons','content','SELECT')
    or has_column_privilege('authenticated','public.reading_questions','correct_answer','SELECT')
    or has_column_privilege('authenticated','public.listening_sections','full_transcript','SELECT')
    or has_column_privilege('authenticated','public.reading_results','score','INSERT') then
    raise exception 'Assessment grant invariant failed'; end if;
end $$;
"""
    return header + '\n\n'.join(bodies) + footer + '\n'.join(ledger) + "\nnotify pgrst,'reload schema';\ncommit;\n", files


def main():
    sql, files = package()
    out = ROOT / 'docs/phase3'
    out.mkdir(parents=True, exist_ok=True)
    target = out / 'PROPOSED_CLOUD_APPLY.sql'
    target.write_text(sql, encoding='utf-8', newline='\n')
    report = {'mode': 'PROPOSAL_ONLY_NO_EXECUTION', 'project_ref': 'sxrbxlsuuqidjrpgzxwb',
              'expected_deployed_versions': DEPLOYED, 'source_files': files,
              'package_sha256': hashlib.sha256(target.read_bytes()).hexdigest(),
              'excluded': ['typed_content_identity (unneeded)', 'ai_chat_quota (already deployed under 20261214033009)'],
              'cloud_writes': 0}
    (out / 'cloud-package-manifest.json').write_text(json.dumps(report, indent=2)+'\n', encoding='utf-8')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
