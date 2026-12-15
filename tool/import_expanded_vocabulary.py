"""Compare a Cloud catalog snapshot locally, then import pinned missing batches.

Uses the already authenticated CLI; never reads/prints credentials. No migrations,
schema changes, learner writes or application activation. Requires --apply to write.
"""
import argparse
import json
import re
import shutil
import subprocess
import time
from pathlib import Path

import prepare_expanded_vocabulary as p
import prepare_expanded_transport as transport

PROJECT = 'sxrbxlsuuqidjrpgzxwb'
OUT = p.OUT / 'cli-import'
MANIFEST = p.OUT / 'transport-v2/manifest.json'


def query(sql_path, label):
    command = [shutil.which('npx.cmd') or 'npx', '--offline', '--yes', '--package',
               'supabase@2.79.0', 'supabase', 'db', 'query', '--linked', '--file', str(sql_path)]
    result = subprocess.run(command, cwd=p.ROOT, text=True, encoding='utf-8',
                            errors='replace', capture_output=True, timeout=180)
    if result.returncode:
        raise RuntimeError(f'{label}: CLI failed; no retry attempted. '
                           f'{result.stderr[:500]}')
    start = result.stdout.find('{')
    if start < 0:
        raise RuntimeError(f'{label}: missing JSON receipt; inspect Cloud before retry')
    receipt, _ = json.JSONDecoder().raw_decode(result.stdout[start:])
    if not isinstance(receipt.get('rows'), list):
        raise RuntimeError(f'{label}: unexpected CLI receipt')
    (OUT / f'{label}.json').write_text(json.dumps(receipt, ensure_ascii=False), encoding='utf-8')
    return receipt['rows']


def snapshot(label):
    # Only public learning content is downloaded. Learner data stays in Cloud;
    # aggregate hashes/counts are sufficient to compare for unintended changes.
    learner_tables = ('users', 'learner_onboarding', 'decks', 'flashcards', 'quiz_results', 'learning_logs')
    aggregates = ','.join(f"'{table}',(select jsonb_build_object('count',count(*),'hash',"
                          "md5(coalesce(string_agg(to_jsonb(x)::text,'' order by to_jsonb(x)::text),''))) "
                          f'from public.{table} x)' for table in learner_tables)
    sql = "select jsonb_build_object(" + ','.join(
        f"'{table}',(select coalesce(jsonb_agg(to_jsonb(x) order by id),'[]'::jsonb) from public.{table} x)"
        for table in ('courses', 'lessons', 'vocabulary'))
    sql += f",'learner_aggregates',jsonb_build_object({aggregates}),"
    sql += "'triggers',(select count(*) from pg_trigger where not tgisinternal and tgrelid in "
    sql += "('public.courses'::regclass,'public.lessons'::regclass,'public.vocabulary'::regclass))) snapshot;"
    path = OUT / 'snapshot.sql'
    path.write_text(sql, encoding='utf-8')
    rows = query(path, label)
    if len(rows) != 1 or not isinstance(rows[0].get('snapshot'), dict):
        raise RuntimeError('Invalid snapshot shape')
    return rows[0]['snapshot']


def expected():
    values = {'courses': {}, 'lessons': {}, 'vocabulary': {}}
    lesson_words, prefixes = {}, {}
    for dataset in ('topic', 'cefr'):
        plan = p.load(p.OUT / f'{dataset}-plan.json')
        _, course, lessons = p.prepare_import(p.load(p.OUT / plan['normalized_file']), dataset)
        values['courses'][course['id']] = course
        for lesson in lessons:
            values['lessons'][lesson['id']] = {k: v for k, v in lesson.items() if k != 'words'}
            lesson_words[lesson['id']] = lesson['words']
            prefix = ''
            prefixes[lesson['id']] = set()
            for piece in transport.chunks(lesson['content']):
                prefix += piece
                prefixes[lesson['id']].add(p.digest(prefix))
            for word in lesson['words']:
                values['vocabulary'][word['id']] = word
    return values, lesson_words, prefixes


def compare(actual, wanted, prefixes, allow_partial=True):
    statuses = {table: {} for table in wanted}
    course_ids = set(wanted['courses'])
    lesson_ids = set(wanted['lessons'])
    topics = {x['topic'] for x in wanted['courses'].values()}
    for table, projections in wanted.items():
        actual_by_id = {row['id']: row for row in actual[table]}
        for row in actual[table]:
            if table == 'courses' and row.get('topic') in topics and row['id'] not in course_ids:
                raise ValueError('Expanded namespace identity conflict')
            if table == 'lessons' and row.get('course_id') in course_ids and row['id'] not in lesson_ids:
                raise ValueError('Unexpected lesson in expanded course')
            if table == 'vocabulary' and row.get('lesson_id') in lesson_ids and row['id'] not in projections:
                raise ValueError('Unexpected vocabulary in expanded lesson')
        for identity, projection in projections.items():
            row = actual_by_id.get(identity)
            if row is None:
                statuses[table][identity] = 'missing'
                continue
            selected = {key: row.get(key) for key in projection}
            if row.get('review_status', 'pending') != 'pending':
                raise ValueError(f'{table}/{identity}: review state conflict')
            if selected == projection:
                statuses[table][identity] = 'identical'
            elif (table == 'lessons' and allow_partial
                  and {k: v for k, v in selected.items() if k != 'content'} ==
                      {k: v for k, v in projection.items() if k != 'content'}
                  and isinstance(row.get('content'), str)
                  and p.digest(row['content']) in prefixes[identity]):
                statuses[table][identity] = 'partial'
            else:
                raise ValueError(f'{table}/{identity}: content conflict; no overwrite')
    return statuses


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    if (p.ROOT / 'supabase/.temp/project-ref').read_text().strip() != PROJECT:
        raise ValueError('CLI is not linked to the authorized project')
    OUT.mkdir(parents=True, exist_ok=True)
    # Revalidate/rebuild only the derived transport, preserving original plans.
    manifest = transport.prepare()
    wanted, lesson_words, prefixes = expected()
    before = snapshot('before-' + str(int(time.time())))
    if before['triggers']:
        raise ValueError('Catalog triggers changed; review required before writes')
    statuses = compare(before, wanted, prefixes)
    summary = {table: {state: list(rows.values()).count(state)
                       for state in ('missing', 'identical', 'partial')}
               for table, rows in statuses.items()}
    print(json.dumps({'comparison': summary, 'apply': args.apply}), flush=True)
    if not args.apply:
        return
    selected = []
    for entry in manifest['batches']:
        if entry['kind'] in ('metadata', 'content_chunk'):
            needed = statuses['lessons'][entry['lesson_id']] != 'identical'
        elif entry['kind'] == 'words':
            start = int(re.search(r'-words-(\d+)\.sql$', entry['file'])[1])
            words = lesson_words[entry['lesson_id']][start:start + entry['word_count']]
            needed = any(statuses['vocabulary'][w['id']] != 'identical' for w in words)
        else:
            raise ValueError('Unexpected batch kind')
        path = MANIFEST.parent / entry['file']
        sql = path.read_text(encoding='utf-8')
        if p.digest(sql) != entry['sha256'] or len(sql.encode('utf-8')) != entry['bytes']:
            raise ValueError('Transport file changed')
        if needed:
            selected.append((entry, sql))
    groups, group, size = [], [], 0
    for entry, sql in selected:
        if group and (size + entry['bytes'] > 1_400_000 or len(group) >= 8):
            groups.append(group)
            group, size = [], 0
        group.append((entry, sql))
        size += entry['bytes']
    if group:
        groups.append(group)
    print(f'Uploading {len(selected)} transactions in {len(groups)} bounded calls', flush=True)
    receipts = []
    for index, group in enumerate(groups):
        label = f'upload-{index+1:03d}'
        sql = '\n'.join(value for _, value in group)
        path = OUT / (label + '.sql')
        path.write_text(sql, encoding='utf-8')
        query(path, label)
        receipts.append({'files': [entry['file'] for entry, _ in group],
                         'sql_sha256': p.digest(sql), 'bytes': len(sql.encode('utf-8'))})
        (OUT / 'receipts.json').write_text(json.dumps(receipts, indent=2), encoding='utf-8')
        print(f'Uploaded {index+1}/{len(groups)}', flush=True)
    for index, entry in enumerate(manifest['verification']):
        path = MANIFEST.parent / entry['file']
        if p.digest(path.read_text(encoding='utf-8')) != entry['sha256']:
            raise ValueError('Verification file changed')
        rows = query(path, f'verify-{index+1:03d}')
        flags = [value for row in rows for key, value in row.items() if key.endswith('_ok')]
        if not flags or any(value is not True for value in flags):
            raise ValueError(f'Cloud verification failed: {entry["file"]}')
        print(f'Verified {index+1}/{len(manifest["verification"])}', flush=True)
    after = snapshot('after-' + str(int(time.time())))
    final = compare(after, wanted, prefixes, allow_partial=False)
    if any(state != 'identical' for rows in final.values() for state in rows.values()):
        raise ValueError('Final catalog incomplete')
    for table in wanted:
        actual = {row['id']: row for row in after[table]}
        for old in before[table]:
            # Preserve every row outside this pinned new import, including all
            # old catalog columns and timestamps, not just selected projections.
            if old['id'] not in wanted[table] and actual.get(old['id']) != old:
                raise ValueError(f'Old catalog changed: {table}/{old["id"]}')
    if before['learner_aggregates'] != after['learner_aggregates']:
        raise ValueError('Learner aggregates changed; investigate concurrent writes')
    report = {'project': PROJECT, 'result': 'INTEGRATION_VERIFIED',
              'counts': {table: len(after[table]) for table in wanted},
              'new_records': {table: len(rows) for table, rows in wanted.items()},
              'uploaded_transactions': len(selected), 'upload_calls': len(groups),
              'verification_calls': len(manifest['verification']),
              'old_catalog_unchanged': True, 'learner_aggregates_unchanged': True,
              'release': 'pending_review', 'app_activated': False}
    (OUT / 'result.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(json.dumps(report), flush=True)


if __name__ == '__main__':
    main()
