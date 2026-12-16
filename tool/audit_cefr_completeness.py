"""Export complete CEFR entries and an exclusion ledger; no network or writes to Cloud."""
import argparse
from collections import Counter
import csv
import hashlib
import json
from pathlib import Path
import re

FIELDS = ('title', 'viword', 'description', 'part_of_speech', 'transcription', 'example')
EMPTY = {'', '-', '—', '...', '…', 'n/a', '//', '/.../'}
PLACEHOLDERS = {'null', 'none', 'unknown', 'undefined', 'tbd'}


def missing(word):
    result = []
    for field in FIELDS:
        value = word.get(field)
        text = re.sub('[\u200B-\u200D\uFEFF]', '', value).strip().lower() if isinstance(value, str) else ''
        if text in EMPTY or (field != 'title' and text in PLACEHOLDERS):
            result.append(field)
    return result


def write(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


def run(source, output):
    snapshot = json.loads(source.read_text(encoding='utf-8'))['rows'][0]['snapshot']
    if output.exists():
        raise ValueError('Preserve previous export; use a new output directory')
    courses = {c['id']: c for c in snapshot['courses'] if c['topic'] in
               ('studydeck.catalog.v1.cefr', 'studydeck.catalog.v1.expanded_cefr')}
    lessons, excluded, report = [], [], []
    projections = {w['id']: w for w in snapshot['vocabulary']}
    for row in snapshot['lessons']:
        if row['course_id'] not in courses:
            continue
        envelope = json.loads(row['content'])
        payload = envelope['payload']
        bindings = {json.dumps(b['original_id']): b['vocabulary_id'] for b in envelope['vocabulary_bindings']}
        selected = []
        selected_ids = []
        reasons = Counter()
        for word in payload['words']:
            identity = bindings[json.dumps(word['id'])]
            if projections[identity]['lesson_id'] != row['id']:
                raise ValueError('Cross-lesson binding')
            absent = missing(word)
            if absent:
                reasons.update(absent)
                excluded.append({'namespace': courses[row['course_id']]['topic'],
                                 'lesson_id': row['id'], 'level': payload['id'],
                                 'id': word['id'], 'vocabulary_id': identity,
                                 'term': word.get('title', ''), 'missing_fields': '|'.join(absent)})
            else:
                selected.append(word)
                selected_ids.append({'original_id': word['id'], 'vocabulary_id': identity})
        cleaned = dict(payload, words=selected)
        if 'word_count' in cleaned:
            enriched = sum(w.get('join_status') == 'enriched_word_atlas' for w in selected)
            cleaned.update(word_count=len(selected), enriched_count=enriched,
                           metadata_only_count=len(selected)-enriched)
        namespace = courses[row['course_id']]['topic']
        lessons.append({'namespace': namespace, 'lesson_id': row['id'],
                        'payload': cleaned, 'bindings': selected_ids})
        report.append({'namespace': namespace, 'lesson_id': row['id'], 'level': payload['id'],
                       'before': len(payload['words']), 'kept': len(selected),
                       'excluded': len(payload['words'])-len(selected), 'missing_counts': dict(reasons)})
    if len(lessons) != 10:
        raise ValueError('Unexpected CEFR lesson inventory')
    output.mkdir(parents=True)
    write(output/'cleaned_cefr.json', {'policy': 'cefr-completeness.v1', 'required_fields': FIELDS,
          'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(), 'lessons': lessons})
    write(output/'summary.json', {'lessons': sorted(report, key=lambda r: (r['namespace'],r['level'])),
                                 'excluded': len(excluded), 'physical_cloud_deletions': 0})
    with (output/'excluded.csv').open('w', encoding='utf-8-sig', newline='') as handle:
        writer = csv.DictWriter(handle, fieldnames=['namespace','lesson_id','level','id','vocabulary_id','term','missing_fields'])
        writer.writeheader()
        writer.writerows(excluded)
    print(json.dumps({'levels': report, 'excluded_total': len(excluded)}, ensure_ascii=False))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--snapshot', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    run(args.snapshot, args.output)
