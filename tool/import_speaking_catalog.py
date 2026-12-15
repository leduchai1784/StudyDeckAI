"""Pinned Speaking content only; no schema, user, provider or Git mutations."""
import argparse
import hashlib
import json
import shutil
import subprocess
import time
import prepare_speaking_import as p


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    manifest = json.loads((p.OUT / 'manifest.json').read_text(encoding='utf-8'))
    plan, hashes = p.prepare()
    sql_path = p.OUT / 'import.sql'
    if ((p.ROOT / 'supabase/.temp/project-ref').read_text().strip() != 'sxrbxlsuuqidjrpgzxwb'
            or manifest['project'] != 'sxrbxlsuuqidjrpgzxwb' or hashes != manifest['source_hashes']
            or hashlib.sha256(sql_path.read_bytes()).hexdigest() != manifest['sql_sha256']
            or sql_path.read_text(encoding='utf-8') != p.sql_for(plan)):
        raise RuntimeError('Project/source/SQL mismatch')
    out = p.OUT / 'cloud' / str(time.time_ns())
    out.mkdir(parents=True)

    def query(path, label):
        result = subprocess.run([shutil.which('npx.cmd') or 'npx', '--offline', '--yes',
            '--package', 'supabase@2.79.0', 'supabase', 'db', 'query', '--linked', '--file', str(path)],
            cwd=p.ROOT, capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=180)
        if result.returncode:
            raise RuntimeError(label + ': stopped without retry: ' + result.stderr[:350])
        start = result.stdout.find('{')
        if start < 0:
            raise RuntimeError('Uncertain response; inspect Cloud before replay')
        receipt, _ = json.JSONDecoder().raw_decode(result.stdout[start:])
        if not isinstance(receipt.get('rows'), list):
            raise RuntimeError('Invalid receipt')
        (out / (label + '.json')).write_text(p.encode(receipt), encoding='utf-8')
        return receipt['rows']

    def snapshot(label):
        cid = manifest['course_id']
        protected = []
        tables = {'courses': f"id<>'{cid}'::uuid", 'lessons': f"course_id<>'{cid}'::uuid"}
        tables.update({t: 'true' for t in ('vocabulary', 'learner_onboarding', 'decks',
            'flashcards', 'learning_logs', 'speaking_practice_records', 'reading_results',
            'writing_submissions', 'listening_results', 'dictation_submissions')})
        for table, condition in tables.items():
            protected.append(f"'{table}',(select jsonb_build_object('count',count(*),'hash',"
              f"md5(coalesce(string_agg(to_jsonb(x)::text,'' order by to_jsonb(x)::text),''))) "
              f"from public.{table} x where {condition})")
        sql = "select jsonb_build_object('protected',jsonb_build_object(" + ','.join(protected) + '),'
        for table in ('courses', 'lessons'):
            columns = ','.join(plan[table][0])
            where = f"id='{cid}'::uuid" if table == 'courses' else f"course_id='{cid}'::uuid"
            sql += f"'{table}',(select coalesce(jsonb_agg(to_jsonb(x) order by id),'[]') from "
            sql += f"(select {columns} from public.{table} where {where}) x),"
        sql += "'triggers',(select count(*) from pg_trigger where not tgisinternal and tgrelid in "
        sql += "('public.courses'::regclass,'public.lessons'::regclass)),"
        sql += "'rls',(select bool_and(relrowsecurity) from pg_class where oid in "
        sql += "('public.courses'::regclass,'public.lessons'::regclass))) snapshot;"
        path = out / (label + '.sql')
        path.write_text(sql, encoding='utf-8')
        return query(path, label)[0]['snapshot']

    before = snapshot('before')
    if before['triggers'] or not before['rls']:
        raise RuntimeError('Unexpected triggers/RLS; stop for review')
    for table in ('courses', 'lessons'):
        wanted = {r['id']: r for r in plan[table]}
        if any(r != wanted.get(r['id']) for r in before[table]):
            raise RuntimeError('Existing Speaking conflict')
    if not args.apply:
        print(p.encode({'status': 'PREFLIGHT_PASS_NO_WRITES', 'topics': 112, 'questions': 576}))
        return
    query(sql_path, 'import-receipt')
    after = snapshot('after')
    for table in ('courses', 'lessons'):
        if sorted(after[table], key=lambda r: r['id']) != sorted(plan[table], key=lambda r: r['id']):
            raise RuntimeError('Postflight content mismatch')
    if before['protected'] != after['protected']:
        raise RuntimeError('Protected aggregates changed; investigate without destructive rollback')
    result = {'status': 'INTEGRATION_VERIFIED_CONTENT', 'added_courses': 1, 'topics': 112,
              'questions': 576, 'protected_aggregates_unchanged': True,
              'sql_sha256': manifest['sql_sha256']}
    (out / 'result.json').write_text(p.encode(result), encoding='utf-8')
    print(p.encode(result))


if __name__ == '__main__':
    main()
