"""Apply pinned owner-approved Writing content, never schema/user mutations."""
import argparse
import hashlib
import json
import shutil
import subprocess
from pathlib import Path
import prepare_writing_import as p


def query(path, label):
    result = subprocess.run([shutil.which('npx.cmd') or 'npx', '--offline', '--yes',
        '--package', 'supabase@2.79.0', 'supabase', 'db', 'query', '--linked', '--file', str(path)],
        cwd=p.ROOT, capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=180)
    if result.returncode:
        raise RuntimeError(f'{label} failed, stopped without retry: {result.stderr[:500]}')
    start = result.stdout.find('{')
    if start < 0:
        raise RuntimeError(f'{label} receipt missing; inspect Cloud before retry')
    receipt, _ = json.JSONDecoder().raw_decode(result.stdout[start:])
    if not isinstance(receipt.get('rows'), list):
        raise RuntimeError('Unexpected CLI result')
    (p.OUT / f'{label}.json').write_text(json.dumps(receipt), encoding='utf-8')
    return receipt['rows']


def snapshot(label, course_ids):
    excluded = ','.join(p.quote(x) for x in course_ids)
    entries = []
    filters = {'courses': f'id not in ({excluded})',
               'lessons': f'course_id not in ({excluded})', 'vocabulary': 'true',
               'writing_submissions': 'true', 'learning_logs': 'true',
               'learner_onboarding': 'true', 'decks': 'true', 'flashcards': 'true'}
    for table, where in filters.items():
        entries.append(f"{p.quote(table)},(select jsonb_build_object('count',count(*),'hash',"
            f"md5(coalesce(string_agg(to_jsonb(x)::text,'' order by to_jsonb(x)::text),''))) from public.{table} x where {where})")
    sql = 'select jsonb_build_object(' + ','.join(entries) + ') snapshot;'
    path = p.OUT / 'snapshot.sql'; path.write_text(sql, encoding='utf-8')
    return query(path, label)[0]['snapshot']


def main():
    parser = argparse.ArgumentParser(); parser.add_argument('--apply', action='store_true'); args = parser.parse_args()
    manifest = json.loads((p.OUT / 'manifest.json').read_text())
    if (p.ROOT / 'supabase/.temp/project-ref').read_text().strip() != manifest['project']:
        raise RuntimeError('Wrong linked Cloud project')
    if manifest['authorization'] != p.AUTHORIZATION:
        raise RuntimeError('Unknown authorization manifest')
    current = p.datasets()
    for name, dataset in manifest['datasets'].items():
        if hashlib.sha256(p.encode(current[name]).encode()).hexdigest() != dataset['sha256']:
            raise RuntimeError('Source changed after preparation')
    for batch in manifest['batches']:
        if hashlib.sha256((p.OUT / batch['file']).read_bytes()).hexdigest() != batch['sha256']:
            raise RuntimeError('Batch changed after preparation')
    if not args.apply:
        print('Validated pinned manifest; no Cloud request. Use --apply only with owner authorization.'); return
    ids = [d['course_id'] for d in manifest['datasets'].values()]
    before = snapshot('before', ids)
    print('Read-only existing-content/learner aggregate snapshot saved.', flush=True)
    for batch in manifest['batches']:
        query(p.OUT / batch['file'], 'receipt_' + batch['file'].removesuffix('.sql'))
        print('Applied', batch['file'], flush=True)
    after = snapshot('after', ids)
    if before != after:
        raise RuntimeError('Existing content/learner aggregates changed; inspect without destructive rollback')
    print('PASS original content/learner counts and aggregate hashes unchanged.', flush=True)


if __name__ == '__main__':
    main()
