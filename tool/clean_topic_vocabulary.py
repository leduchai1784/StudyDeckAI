"""Evidence-bound expanded-topic cleanup; guarded per-lesson Cloud updates.

No provider calls, schema changes, approval promotion, ID changes or deletions.
Receipts and catalog-only before/after images stay in ignored scratch storage.
"""
import argparse
from collections import Counter
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import unicodedata

import vocabulary_cleaning as base
from prepare_expanded_vocabulary import quality_flags

ROOT = Path(__file__).resolve().parents[1]
PROJECT = 'sxrbxlsuuqidjrpgzxwb'
NAMESPACE = 'studydeck.catalog.v1.expanded_topic'
VERSION = 'topic-cleaning.v1'
TEXT = ('title', 'viword', 'videscription', 'description', 'transcription',
        'ipa_uk', 'ipa_us', 'part_of_speech', 'example', 'example_everyday',
        'example_ielts', 'example_vi')


def md5(value):
    return hashlib.md5(value.encode('utf-8')).hexdigest()


def query(path, receipt):
    if (ROOT / 'supabase/.temp/project-ref').read_text().strip() != PROJECT:
        raise ValueError('Linked project mismatch')
    command = [shutil.which('npx.cmd') or 'npx', '--offline', '--yes', '--package',
               'supabase@2.79.0', 'supabase', 'db', 'query', '--linked', '--file', str(path)]
    run = subprocess.run(command, cwd=ROOT, capture_output=True, text=True,
                         encoding='utf-8', errors='strict', timeout=180)
    if run.returncode:
        raise RuntimeError(f'CLI exit {run.returncode}; no automatic retry; inspect before replay')
    start = run.stdout.find('{')
    if start < 0:
        raise ValueError('Missing receipt; inspect Cloud before replay')
    result, _ = json.JSONDecoder().raw_decode(run.stdout[start:])
    if not isinstance(result.get('rows'), list):
        raise ValueError('Invalid CLI receipt')
    base.write(receipt, result)
    return result['rows']


def snapshot(folder, label):
    tables = ('users', 'learner_onboarding', 'decks', 'flashcards', 'quiz_results', 'learning_logs')
    aggregates = ','.join(
        f"'{t}',(select jsonb_build_object('count',count(*),'hash',md5(coalesce("
        f"string_agg(to_jsonb(x)::text,'' order by to_jsonb(x)::text),''))) from public.{t} x)"
        for t in tables)
    sql = 'BEGIN TRANSACTION READ ONLY; SELECT jsonb_build_object(' + ','.join(
        f"'{t}',(select coalesce(jsonb_agg(to_jsonb(x) order by id),'[]'::jsonb) from public.{t} x)"
        for t in ('courses', 'lessons', 'vocabulary'))
    sql += f",'learner_aggregates',jsonb_build_object({aggregates}),"
    sql += "'catalog_triggers',(select count(*) from pg_trigger where not tgisinternal and tgrelid in ('public.courses'::regclass,'public.lessons'::regclass,'public.vocabulary'::regclass)),"
    sql += "'security_hash',(select md5(string_agg(x::text,'' order by x::text)) from (select to_jsonb(p) x from pg_policies p where schemaname='public' union all select to_jsonb(g) from information_schema.role_table_grants g where table_schema='public' union all select jsonb_build_object('table',c.relname,'rls',c.relrowsecurity) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r') s)) snapshot; COMMIT;"
    path = folder / (label + '.sql')
    path.write_text(sql, encoding='utf-8')
    result = query(path, folder / (label + '.json'))
    return result[0]['snapshot']


def normalize(records, atlas):
    """Normalize text, verify source identity, retain uncertain content for review."""
    result = deepcopy(records)
    changes = []
    for record in result:
        word = record['payload']
        identity = base.atlas_identity(record, atlas)
        if identity is None or word.get('provenance', {}).get('source_snapshot_sha256') != base.ATLAS_SHA:
            raise ValueError('Unverified source sense: ' + record['id'])
        entry = atlas[identity[0]]
        if word.get('example') not in [x['en'] for x in entry['ex']]:
            raise ValueError('Example differs from source: ' + record['id'])
        if (record['projection'].get('example') or '') != (word.get('example') or ''):
            raise ValueError('Projection example conflict: ' + record['id'])
        evidence = {'source_sha256': base.ATLAS_SHA, 'source_entry_id': identity[0],
                    'sense_index': identity[1], 'expert_approved': False}
        for key in TEXT:
            value = word.get(key)
            if isinstance(value, str):
                normalized = unicodedata.normalize('NFC', value).strip()
                if normalized != value:
                    base.edit(record, 'payload', key, normalized,
                              'unicode_nfc_outer_whitespace', evidence, changes)
        # Bounded source-confirmed correction previously established in Phase B.
        if identity == ('volunteer', 0, 'noun') and word['example'] == entry['ex'][1]['en']:
            rationale = dict(evidence, reason='noun sense uses noun example instead of verb example')
            base.edit(record, 'payload', 'example', entry['ex'][0]['en'],
                      'verified_noun_example', rationale, changes)
            base.edit(record, 'payload', 'source_example_index', 0,
                      'verified_noun_example', rationale, changes)
            if word.get('example_vi'):
                base.edit(record, 'payload', 'example_vi', '',
                          'translation_for_replaced_example_withheld', rationale, changes)
        for db, payload in (('term', 'title'), ('meaning', 'viword'),
                            ('pronunciation', 'transcription'), ('example', 'example'),
                            ('part_of_speech', 'part_of_speech')):
            old = record['projection'].get(db)
            value = word.get(payload)
            if (old or '') != (value or ''):
                # Only formatting changes and the bounded example correction may mirror.
                if db != 'example' and unicodedata.normalize('NFC', old or '').strip() != (value or ''):
                    raise ValueError('Projection conflict: ' + record['id'])
                base.edit(record, 'projection', db, value or None,
                          'mirror_normalized_payload', evidence, changes)
        flags = quality_flags(word, entry)
        if word.get('quality_flags') != flags:
            base.edit(record, 'payload', 'quality_flags', flags,
                      'recompute_quality_flags_after_source_check', evidence, changes)
        status = {
            'version': VERSION, 'source_snapshot_sha256': base.ATLAS_SHA,
            'source_sense_verified': True,
            'missing_fields': [k for k in ('viword', 'videscription', 'example_vi') if base.blank(word.get(k))],
            'review_codes': sorted({f['code'] for f in flags}),
            'linguistic_review': 'pending',
        }
        base.edit(record, 'payload', 'data_quality', status,
                  'explicit_normalization_and_review_status', evidence, changes)
    return result, changes


def guard(row, table):
    literal = base.literal
    if table == 'lessons':
        meta = {k: v for k, v in row.items() if k != 'content'}
        return f"to_jsonb(t)-'content' = {literal(base.canonical(meta))}::jsonb AND md5(t.content) = '{md5(row['content'])}'"
    return f'to_jsonb(t) = {literal(base.canonical(row))}::jsonb'


def lesson_edits(before, after):
    """Small character patches; hash guards cover the entire original content."""
    a, b = json.loads(before), json.loads(after)
    aw, bw = a['payload']['words'], b['payload']['words']
    if len(aw) != len(bw):
        raise ValueError('Word inventory changed')
    patches, cursor = [], 0
    for old, new in zip(aw, bw):
        if old['id'] != new['id']:
            raise ValueError('Word order/identity changed')
        text = json.dumps(old, ensure_ascii=False, separators=(',', ':'))
        pos = before.find(text, cursor)
        if pos < 0:
            raise ValueError('Noncompact source requires explicit reconciliation')
        cursor = pos + len(text)
        if old == new:
            continue
        target = json.dumps(new, ensure_ascii=False, separators=(',', ':'))
        prefix = 0
        while prefix < min(len(text), len(target)) and text[prefix] == target[prefix]:
            prefix += 1
        suffix = 0
        while suffix < min(len(text), len(target)) - prefix and text[-1-suffix] == target[-1-suffix]:
            suffix += 1
        patches.append({'pos': pos + prefix, 'removed': len(text) - prefix - suffix,
                        'replacement': target[prefix:len(target)-suffix if suffix else None]})
    replay = before
    for patch in reversed(patches):
        pos = patch['pos']
        replay = replay[:pos] + patch['replacement'] + replay[pos+patch['removed']:]
    if replay != after:
        raise ValueError('Character edits do not reproduce exact lesson after-image')
    return patches


def patch_sql(changes, patch_hash, reverse=False):
    delimiter = '$topic_cleanup$'
    embedded = base.canonical(changes)
    while delimiter in embedded:
        delimiter = delimiter[:-1] + '_x$'
    lines = ['BEGIN;', "SET LOCAL lock_timeout='5s';", "SET LOCAL statement_timeout='120s';",
             'LOCK TABLE public.lessons, public.vocabulary IN SHARE ROW EXCLUSIVE MODE;',
             '-- Integrity manifest SHA256: ' + patch_hash,
             'DO ' + delimiter + ' DECLARE affected integer; original text; updated text; BEGIN']
    for change in changes:
        table = change['table']
        before = change['after' if reverse else 'before']
        if table not in ('lessons', 'vocabulary'):
            raise ValueError('Out of scope table')
        lines.append(f"IF NOT EXISTS(SELECT 1 FROM public.{table} t WHERE t.id::text={base.literal(change['id'])} AND {guard(before, table)}) THEN RAISE EXCEPTION 'Stale topic before-image'; END IF;")
    for change in changes:
        table = change['table']
        after = change['before' if reverse else 'after']
        allowed = {'content'} if table == 'lessons' else {'term', 'meaning', 'pronunciation', 'example', 'part_of_speech'}
        if not set(change['changed_columns']) <= allowed:
            raise ValueError('Out of scope column')
        if table == 'lessons':
            before = change['after' if reverse else 'before']
            edits = lesson_edits(before['content'], after['content'])
            lines.append(f"SELECT content INTO original FROM public.lessons WHERE id::text={base.literal(change['id'])};")
            lines.append("SELECT string_agg(substring(original FROM prev_end+1 FOR pos-prev_end)||replacement,'' ORDER BY pos)||substring(original FROM max(last_end)+1) INTO updated FROM (SELECT pos,removed,replacement,coalesce(lag(pos+removed) OVER(ORDER BY pos),0) prev_end,max(pos+removed) OVER() last_end FROM jsonb_to_recordset(" + base.literal(base.canonical(edits)) + "::jsonb) AS e(pos integer,removed integer,replacement text)) q;")
            assign = 'content=updated'
        else:
            assign = ','.join('"' + k + '"=' + base.literal(after[k]) for k in change['changed_columns'])
        lines.append(f"UPDATE public.{table} SET {assign} WHERE id::text={base.literal(change['id'])};")
        lines.append("GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>1 THEN RAISE EXCEPTION 'Row count mismatch'; END IF;")
        lines.append(f"IF NOT EXISTS(SELECT 1 FROM public.{table} t WHERE t.id::text={base.literal(change['id'])} AND {guard(after, table)}) THEN RAISE EXCEPTION 'Unexpected after-image'; END IF;")
    return '\n'.join(lines + ['END; ' + delimiter + ';', 'COMMIT;', ''])


def prepare(folder):
    before = base.load(folder / 'before.json')['rows'][0]['snapshot']
    if before['catalog_triggers'] != 0:
        raise ValueError('Catalog triggers require review')
    atlas_path = ROOT / 'tool/content_sources/word_atlas.json'
    if base.sha(atlas_path) != base.ATLAS_SHA:
        raise ValueError('Dictionary hash mismatch')
    atlas = {x['id']: x for x in base.load(atlas_path)}
    all_records = base.extract(before)
    topics = [x for x in all_records if x['namespace'] == NAMESPACE]
    lessons = {x['lesson_id'] for x in topics}
    if len(topics) != 7298 or len(lessons) != 19:
        raise ValueError('Topic inventory changed')
    if base.duplicates(topics)['normalized_term']['groups']:
        raise ValueError('Duplicate topic terms require review')
    cleaned, changes = normalize(topics, atlas)
    if normalize(cleaned, atlas)[1]:
        raise ValueError('Not idempotent')
    if base.replay(topics, changes) != cleaned or base.replay(cleaned, changes, True) != topics:
        raise ValueError('Replay mismatch')
    by_id = {x['id']: x for x in cleaned}
    after_records = [by_id.get(x['id'], x) for x in all_records]
    after = base.build_snapshot(before, all_records, after_records)
    tables = base.table_changes(before, after)
    patch_hash = base.digest(tables)
    batches = []
    for i, lesson_id in enumerate(sorted(lessons)):
        rows = [x for x in tables if (x['table'] == 'lessons' and x['id'] == lesson_id) or
                (x['table'] == 'vocabulary' and x['before']['lesson_id'] == lesson_id)]
        if not rows:
            continue
        name = f'batch-{i:02d}'
        for suffix, reverse in (('forward', False), ('rollback', True)):
            path = folder / (name + '-' + suffix + '.sql')
            path.write_text(patch_sql(rows, patch_hash, reverse), encoding='utf-8')
            if path.stat().st_size > 1_800_000:
                raise ValueError('Batch too large')
        batches.append({'name': name, 'lesson_id': lesson_id,
                        'forward_sha256': base.sha(folder / (name + '-forward.sql')),
                        'rollback_sha256': base.sha(folder / (name + '-rollback.sql'))})
    base.write(folder / 'proposed_changes.json', changes)
    base.write(folder / 'expected.json', after)
    base.write(folder / 'update_manifest.json', {'patch_sha256': patch_hash, 'tables': tables, 'batches': batches})
    counts = Counter(x['payload']['topic_slug'] for x in cleaned)
    summary = {'project': PROJECT, 'scope': NAMESPACE, 'records': len(topics), 'topics': dict(counts),
               'before': base.inspect(topics)[0], 'after': base.inspect(cleaned)[0],
               'field_patches': len(changes), 'changed_rows': dict(Counter(x['table'] for x in tables)),
               'patch_sha256': patch_hash, 'batch_count': len(batches),
               'max_batch_bytes': max((folder / (b['name'] + '-forward.sql')).stat().st_size for b in batches)}
    base.write(folder / 'summary.json', summary)
    base.write(folder / 'review_queue.json', [
        {'id': x['id'], 'original_id': x['original_id'], 'term': base.fields(x)['term'],
         'topic': x['payload']['topic_slug'], **x['payload']['data_quality']} for x in cleaned])
    print(json.dumps(summary, ensure_ascii=False))


def verify(before, after, expected):
    for table in ('courses', 'lessons', 'vocabulary'):
        if after[table] != expected[table]:
            raise ValueError('Cloud differs from expected: ' + table)
    for key in ('learner_aggregates', 'security_hash', 'catalog_triggers'):
        if before[key] != after[key]:
            raise ValueError('Protected Cloud state changed: ' + key)


def apply(folder, approved_hash):
    manifest = base.load(folder / 'update_manifest.json')
    if approved_hash != manifest['patch_sha256'] or base.digest(manifest['tables']) != approved_hash:
        raise ValueError('Patch hash mismatch')
    before = base.load(folder / 'before.json')['rows'][0]['snapshot']
    for batch in manifest['batches']:
        for suffix in ('forward', 'rollback'):
            if base.sha(folder / (batch['name'] + '-' + suffix + '.sql')) != batch[suffix + '_sha256']:
                raise ValueError('SQL hash mismatch')
    fresh = snapshot(folder, 'preflight')
    verify(before, fresh, before)
    for batch in manifest['batches']:
        path = folder / (batch['name'] + '-forward.sql')
        if base.sha(path) != batch['forward_sha256']:
            raise ValueError('SQL hash mismatch')
        query(path, folder / (batch['name'] + '-receipt.json'))
        print('Applied ' + batch['name'], flush=True)
    after = snapshot(folder, 'after')
    verify(before, after, base.load(folder / 'expected.json'))
    base.write(folder / 'result.json', {'verified': True, 'project': PROJECT,
               'patch_sha256': approved_hash, 'batches': len(manifest['batches']),
               'catalog_exact_match': True, 'learner_aggregates_unchanged': True,
               'security_unchanged': True})
    print('Cloud exact comparison PASS; learner aggregates/security unchanged', flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=('snapshot', 'prepare', 'apply'))
    parser.add_argument('--folder', required=True, type=Path)
    parser.add_argument('--approved-hash')
    args = parser.parse_args()
    args.folder.mkdir(parents=True, exist_ok=True)
    if args.mode == 'snapshot':
        if (args.folder / 'before.json').exists():
            raise ValueError('Preserve existing snapshot; use a new folder')
        result = snapshot(args.folder, 'before')
        print(json.dumps({k: len(result[k]) for k in ('courses', 'lessons', 'vocabulary')}))
    elif args.mode == 'prepare':
        if (args.folder / 'update_manifest.json').exists():
            raise ValueError('Preserve existing prepared run')
        prepare(args.folder)
    else:
        apply(args.folder, args.approved_hash)


if __name__ == '__main__':
    main()
