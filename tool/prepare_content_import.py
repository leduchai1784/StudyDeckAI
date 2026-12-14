"""Audit bundled content and prepare review candidates, without network or DB writes.

Keeps original IDs and payloads. Never approves records or emits runnable SQL.
The small Phase 4 pilot is deliberately excluded from this owner-requested batch.
"""
import argparse
from collections import Counter
import csv
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORD_FILES = ('eduwords.json', 'ielts_topics.json', 'ielts_open_topics.json')
MAX_JS_INTEGER = 2**53 - 1


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError('Duplicate JSON property: ' + key)
        result[key] = value
    return result


def load(path):
    return json.loads(path.read_text(encoding='utf-8-sig'), object_pairs_hook=unique_object)


def rows_for(name, raw):
    if name == 'eduwords.json':
        return raw['data']
    if name in ('ielts_topics.json', 'ielts_open_topics.json'):
        return [word for topic in raw for word in topic['words']]
    if not isinstance(raw, list):
        raise ValueError('Expected an array: ' + name)
    return raw


def blank(value):
    return not isinstance(value, str) or not value.strip()


def inspect_rows(name, rows):
    id_field = 'testId' if name == 'reading_tests.json' else 'id'
    # Forecast documents have topicNumber rather than a persistent import ID.
    ids = [row[id_field] for row in rows if id_field in row]
    duplicates = [key for key, count in Counter(ids).items() if count > 1]
    info = {
        'record_count': len(rows), 'id_field': id_field,
        'missing_ids': len(rows) - len(ids), 'duplicate_ids': duplicates,
        'fields': sorted({key for row in rows for key in row}),
        'review_states': dict(Counter(str(row.get('review_status', 'UNRECORDED')) for row in rows)),
        'source_ids': dict(Counter(str(row.get('source_id', 'UNRECORDED')) for row in rows)),
    }
    if name in WORD_FILES:
        numeric_ids = [key for key in ids if type(key) is int]
        info.update({
            'invalid_numeric_ids': len(ids) - len(numeric_ids),
            'outside_postgres_integer': sum(not -(2**31) <= key < 2**31 for key in numeric_ids),
            'outside_js_safe_integer': sum(abs(key) > MAX_JS_INTEGER for key in numeric_ids),
            'missing_fields': {key: sum(blank(row.get(key)) for row in rows) for key in
                               ('title', 'viword', 'description', 'example', 'part_of_speech')},
            'repeated_headwords': sum(count - 1 for count in Counter(
                row.get('title', '').strip().casefold() for row in rows).values()),
        })
    if name.startswith('grammar'):
        info['subtopic_questions'] = sum(len(sub.get('questions', []))
                                         for row in rows for sub in row.get('subtopics', []))
    if name == 'reading_tests.json':
        info['passages'] = sum(len(row.get('passages', [])) for row in rows)
        info['questions'] = sum(len(p.get('questions', []))
                                for row in rows for p in row.get('passages', []))
    if name == 'dictation_archive_lessons.json' or name.startswith('writing_translation_'):
        info['sentences'] = sum(len(row.get('sentences', [])) for row in rows)
    return info


def prepare(root=ROOT):
    inventories, candidates, global_ids = {}, [], {}
    for path in sorted((root / 'assets/data').glob('*.json')):
        raw = load(path)
        rows = rows_for(path.name, raw)
        info = inspect_rows(path.name, rows)
        info['sha256'] = hashlib.sha256(path.read_bytes()).hexdigest()
        if isinstance(raw, list) and path.name in WORD_FILES:
            info['topics'] = len(raw)
        inventories[path.name] = info
        if info['duplicate_ids']:
            raise ValueError('Duplicate record IDs: ' + path.name)
        if path.name not in (*WORD_FILES, 'grammar_lessons.json'):
            continue
        entity = 'eduword' if path.name in WORD_FILES else 'grammar_lesson'
        for row in rows:
            ident = row['id']
            if entity == 'eduword':
                if type(ident) is not int or abs(ident) > MAX_JS_INTEGER:
                    raise ValueError('Unsafe vocabulary ID: ' + str(ident))
                if ident in global_ids:
                    raise ValueError('Cross-file vocabulary ID collision: ' + str(ident))
                global_ids[ident] = path.name
            payload_hash = hashlib.sha256(json.dumps(
                row, ensure_ascii=False, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
            licensed = (path.name == 'ielts_open_topics.json'
                        and row.get('source_id') == 'word_atlas_cc_by_4')
            # File placement and completeness do not establish human acceptance.
            candidates.append({
                'source_file': 'assets/data/' + path.name, 'entity': entity,
                'original_id': ident, 'content_sha256': payload_hash,
                'rights': 'CC_BY_4_DECLARED' if licensed else 'UNVERIFIED',
                'review_status': row.get('review_status', 'UNRECORDED'),
                'admission': 'PRIVATE_REVIEW_ONLY' if licensed else 'LOCAL_QUARANTINE',
                'payload': row,
            })
    report = {
        'mode': 'LOCAL_READ_ONLY_PREPARATION', 'cloud_writes': 0,
        'pilot_included': False, 'files': inventories,
        'vocabulary_count': len(global_ids),
        'grammar_lesson_count': sum(c['entity'] == 'grammar_lesson' for c in candidates),
        'private_review_candidates': sum(c['admission'] == 'PRIVATE_REVIEW_ONLY' for c in candidates),
        'local_quarantine_candidates': sum(c['admission'] == 'LOCAL_QUARANTINE' for c in candidates),
        'production_admitted': 0,
        'blockers': [
            'No recorded human review evidence for this batch.',
            'Legacy source/redistribution evidence missing; keep local quarantine.',
            'Word Atlas numeric IDs exceed deployed eduwords integer; preserve IDs using bigint.',
            'Deployed catalog lacks review_status gate and structured grammar transport.',
            'Cloud schema changes require separately reviewed, action-specific authorization.',
        ],
    }
    return report, candidates


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output-dir', type=Path, default=ROOT / 'scratch/content-import')
    args = parser.parse_args()
    report, candidates = prepare()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for name, value in [('audit.json', report), ('review_candidates.json', candidates)]:
        (args.output_dir / name).write_text(
            json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    with (args.output_dir / 'review_index.csv').open('w', encoding='utf-8-sig', newline='') as stream:
        fields = ['source_file', 'entity', 'original_id', 'title', 'content_sha256',
                  'rights', 'review_status', 'admission']
        writer = csv.DictWriter(stream, fields)
        writer.writeheader()
        for candidate in candidates:
            row = {key: candidate[key] for key in fields if key != 'title'}
            title = candidate['payload'].get('title', '')
            # Spreadsheet cells must never become formulas when reviewed.
            row['title'] = "'" + title if title.startswith(('=', '+', '-', '@')) else title
            writer.writerow(row)
    print(json.dumps({key: value for key, value in report.items() if key != 'files'}))
    print('Output:', args.output_dir)


if __name__ == '__main__':
    main()
