"""Prepare the owner-authorized Reading preview; no network or database writes.

Original source and answer keys remain untouched locally. Public projections never
contain scorer fields. This preparation does not implement or approve grading.
"""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'assets/data/reading_tests.json'
OUT = ROOT / 'scratch/reading-import'
TABLES = ('reading_tests', 'reading_passages', 'reading_questions')
PRIVATE = {'answer', 'answers', 'correctanswer', 'correctanswers', 'correctindex',
           'answerkey', 'explanation', 'explanations', 'solution', 'solutions'}


def compact(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'))


def public_value(value):
    if isinstance(value, dict):
        return {key: public_value(item) for key, item in value.items()
                if ''.join(c for c in key.lower() if c.isalnum()) not in PRIVATE}
    if isinstance(value, list):
        return [public_value(item) for item in value]
    return value


def prepare(document):
    result = {table: [] for table in TABLES}
    seen = {table: set() for table in TABLES}

    def add(table, row):
        if not isinstance(row['id'], str) or not row['id'] or row['id'] in seen[table]:
            raise ValueError('Missing/duplicate identity: ' + table)
        seen[table].add(row['id'])
        result[table].append(row)

    for test in document:
        tid = test['testId']
        passages = test['passages']
        questions = [q for passage in passages for q in passage['questions']]
        numbers = [int(q.get('number', q['id'])) for q in questions]
        if sorted(numbers) != list(range(1, int(test['totalQuestions']) + 1)):
            raise ValueError('Incomplete/duplicate question numbers: ' + tid)
        if sorted(int(p['partNumber']) for p in passages) != [1, 2, 3]:
            raise ValueError('Invalid passage inventory: ' + tid)
        add('reading_tests', {
            'id': tid, 'book_series': int(test['bookSeries']),
            'test_number': int(test['testNumber']), 'title': test['title'],
            'total_questions': len(questions), 'category': 'owner_reading_preview_v1',
        })
        for passage in passages:
            pid = passage['youpassId']
            if not passage['title'].strip() or not passage['contentHtml'].strip():
                raise ValueError('Empty passage: ' + pid)
            add('reading_passages', {
                'id': pid, 'test_id': tid, 'part_number': int(passage['partNumber']),
                'title': passage['title'], 'content_html': passage['contentHtml'],
                'category': passage.get('category'),
                'question_types': passage.get('questionTypes', []),
            })
            for question in passage['questions']:
                number = int(question.get('number', question['id']))
                config = public_value(question.get('_blockConfig') or {})
                config['studydeck_question'] = public_value({
                    key: question[key] for key in
                    ('blockId', 'blockTitle', 'displayType', 'sectionOptions')
                    if key in question})
                config['studydeck_source'] = {
                    'original_id': question['id'], 'test_id': tid,
                    'source_file': 'assets/data/reading_tests.json',
                    'owner_authorized': True, 'review_status': 'pending',
                }
                add('reading_questions', {
                    'id': f'{tid}_q{number}', 'passage_id': pid,
                    'question_number': number, 'question_type': question['type'],
                    'question_text': question.get('question_text'),
                    'group_html': question.get('groupHtml'),
                    'group_id': (str(question['groupId'])
                                 if question.get('groupId') is not None else None),
                    'question_html': question.get('questionHtml'), 'block_config': config,
                })
    return result


def sql_for(rows):
    if '$reading_import$' in compact(rows):
        raise ValueError('Unsafe transaction delimiter in source')
    # Match every imported column after INSERT: replay is idempotent, conflicts
    # abort the whole transaction rather than overwriting old/manual content.
    body = []
    for table in TABLES:
        for row in rows[table]:
            literal = "'" + compact(row).replace("'", "''") + "'::jsonb"
            columns = ','.join(row)
            projection = ','.join(f"'{key}',t.{key}" for key in row)
            body.append(f"""  expected := {literal};
  insert into public.{table}({columns})
    select {columns} from jsonb_populate_record(null::public.{table},expected)
    on conflict(id) do nothing;
  select jsonb_build_object({projection}) into actual
    from public.{table} t where t.id=expected->>'id';
  if actual is distinct from expected then raise exception 'Reading identity/content conflict'; end if;
""")
    return """begin;
set local standard_conforming_strings=on;
set local lock_timeout='5s';
set local statement_timeout='120s';
select pg_advisory_xact_lock(hashtext('studydeck.reading.owner.v1'));
do $reading_import$
declare expected jsonb; actual jsonb;
begin
""" + ''.join(body) + "end $reading_import$;\ncommit;\n"


def main():
    source = SOURCE.read_bytes()
    rows = prepare(json.loads(source))
    if [len(rows[t]) for t in TABLES] != [11, 33, 440]:
        raise ValueError('Unexpected owner-authorized inventory')
    OUT.mkdir(parents=True, exist_ok=True)
    sql = sql_for(rows)
    if len(sql.encode('utf-8')) > 1_900_000:
        raise ValueError('Request exceeds bounded transport size')
    (OUT / 'public-projection.json').write_text(compact(rows), encoding='utf-8')
    (OUT / 'import.sql').write_text(sql, encoding='utf-8', newline='\n')
    manifest = {'project': 'sxrbxlsuuqidjrpgzxwb',
                'source_sha256': hashlib.sha256(source).hexdigest(),
                'sql_sha256': hashlib.sha256(sql.encode()).hexdigest(),
                'counts': {t: len(rows[t]) for t in TABLES},
                'bytes': len(sql.encode()), 'mode': 'reading_preview_no_scoring',
                'rights': 'owner_confirmed_ownership_and_cloud_display_in_chat_20261215',
                'answer_keys': 'retained_in_original_local_source_only'}
    (OUT / 'manifest.json').write_text(compact(manifest), encoding='utf-8')
    print(compact(manifest))


if __name__ == '__main__':
    main()
