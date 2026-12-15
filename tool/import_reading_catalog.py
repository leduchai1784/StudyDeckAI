"""Import only pinned owner-authorized Reading content via authenticated CLI.

No schema/RLS/grant changes, no answer-key upload and no learner writes.
Reads and receipts stay in ignored scratch/reading-import/cloud.
"""
import argparse
import hashlib
import json
import shutil
import subprocess

import prepare_reading_import as p

OUT = p.OUT / 'cloud'


def query(path, label):
    command = [shutil.which('npx.cmd') or 'npx', '--offline', '--yes', '--package',
               'supabase@2.79.0', 'supabase', 'db', 'query', '--linked', '--file', str(path)]
    result = subprocess.run(command, cwd=p.ROOT, text=True, encoding='utf-8',
                            capture_output=True, timeout=180)
    if result.returncode:
        raise RuntimeError(label + ': CLI failed; inspect Cloud before any retry: '
                           + result.stderr[:350])
    start = result.stdout.find('{')
    if start < 0:
        raise RuntimeError(label + ': uncertain response; no automatic replay')
    receipt, _ = json.JSONDecoder().raw_decode(result.stdout[start:])
    if not isinstance(receipt.get('rows'), list):
        raise RuntimeError(label + ': invalid receipt')
    (OUT / (label + '.json')).write_text(p.compact(receipt), encoding='utf-8')
    return receipt['rows']


def snapshot(plan, label):
    pieces = []
    for table in p.TABLES:
        ids = ','.join("'" + row['id'].replace("'", "''") + "'" for row in plan[table])
        columns = ','.join(plan[table][0])
        pieces.extend([
            f"'{table}',(select coalesce(jsonb_agg(to_jsonb(x) order by id),'[]') "
            f"from (select {columns} from public.{table} where id in ({ids})) x)",
            f"'{table}_outside',(select jsonb_build_object('count',count(*),'hash',"
            f"md5(coalesce(string_agg(to_jsonb(x)::text,'' order by id),''))) "
            f"from public.{table} x where id not in ({ids}))",
            f"'{table}_rls',(select relrowsecurity from pg_class where oid='public.{table}'::regclass)",
        ])
    pieces.append("'reading_results',(select jsonb_build_object('count',count(*),'hash',"
                  "md5(coalesce(string_agg(to_jsonb(x)::text,'' order by id),''))) from public.reading_results x)")
    pieces.append("'triggers',(select count(*) from pg_trigger where not tgisinternal and tgrelid in "
                  "('public.reading_tests'::regclass,'public.reading_passages'::regclass,'public.reading_questions'::regclass))")
    pieces.append("'review_columns',(select count(*) from information_schema.columns where table_schema='public' "
                  "and table_name in ('reading_tests','reading_passages','reading_questions') and column_name='review_status')")
    pieces.append("'counts',(select jsonb_build_object(" + ','.join(
        f"'{t}',(select count(*) from public.{t})" for t in p.TABLES) + '))')
    sql = 'select jsonb_build_object(' + ','.join(pieces) + ') snapshot;'
    path = OUT / (label + '.sql')
    path.write_text(sql, encoding='utf-8')
    rows = query(path, label)
    if len(rows) != 1 or not isinstance(rows[0].get('snapshot'), dict):
        raise RuntimeError('Invalid preflight snapshot')
    return rows[0]['snapshot']


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    project = (p.ROOT / 'supabase/.temp/project-ref').read_text().strip()
    manifest = json.loads((p.OUT / 'manifest.json').read_text(encoding='utf-8'))
    sql_path = p.OUT / 'import.sql'
    if project != 'sxrbxlsuuqidjrpgzxwb' or manifest['project'] != project:
        raise RuntimeError('Wrong project')
    if hashlib.sha256(p.SOURCE.read_bytes()).hexdigest() != manifest['source_sha256']:
        raise RuntimeError('Reading source changed')
    sql = sql_path.read_bytes()
    if hashlib.sha256(sql).hexdigest() != manifest['sql_sha256']:
        raise RuntimeError('Import SQL changed')
    plan = p.prepare(json.loads(p.SOURCE.read_bytes()))
    if sql.decode() != p.sql_for(plan):
        raise RuntimeError('Pinned SQL does not match source projection')
    OUT.mkdir(parents=True, exist_ok=True)
    before = snapshot(plan, 'before')
    if before['triggers'] or before['review_columns']:
        raise RuntimeError('Unexpected triggers/review schema; review before writes')
    for table in p.TABLES:
        if not before[table + '_rls']:
            raise RuntimeError('RLS not enabled: ' + table)
        desired = {row['id']: row for row in plan[table]}
        for row in before[table]:
            if row != desired.get(row['id']):
                raise RuntimeError('Existing Reading row conflicts: ' + table)
    if not args.apply:
        print(p.compact({'status': 'PREFLIGHT_PASS_NO_WRITES', 'before': before['counts'],
                         'desired': manifest['counts']}))
        return
    # One bounded atomic request. Never retries uncertain responses automatically.
    query(sql_path, 'import-receipt')
    after = snapshot(plan, 'after')
    for table in p.TABLES:
        if sorted(after[table], key=lambda r: r['id']) != sorted(plan[table], key=lambda r: r['id']):
            raise RuntimeError('Postflight row mismatch: ' + table)
        if before[table + '_outside'] != after[table + '_outside']:
            raise RuntimeError('Preexisting Reading content changed: ' + table)
    if before['reading_results'] != after['reading_results']:
        raise RuntimeError('Reading results changed; investigate concurrent activity')
    result = {'status': 'INTEGRATION_VERIFIED_CONTENT_PREVIEW', 'counts': after['counts'],
              'source_sha256': manifest['source_sha256'], 'sql_sha256': manifest['sql_sha256'],
              'old_reading_preserved': True, 'reading_results_unchanged': True}
    (OUT / 'result.json').write_text(p.compact(result), encoding='utf-8')
    print(p.compact(result))


if __name__ == '__main__':
    main()
