"""Prepare owner-authorized Writing study content using existing courses/lessons.

No network, generation, schema changes, learner records or trusted scoring keys.
Reference translations remain reference study text, not exam answer keys.
"""
import hashlib
import json
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'scratch/writing-cloud'
AUTHORIZATION = 'Owner confirms both Writing datasets are their data and requests upload/display in chat on 2026-12-15'


def encode(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'))


def quote(value):
    return "'" + str(value).replace("'", "''") + "'"


def identity(value):
    return str(uuid.uuid5(uuid.NAMESPACE_URL, 'studydeck.catalog.v1.' + value))


def datasets():
    prompts = json.loads((OUT / 'prompts.json').read_text(encoding='utf-8'))
    translations = []
    for step in range(1, 6):
        rows = json.loads((ROOT / f'assets/data/writing_translation_buoc{step}.json').read_text(encoding='utf-8'))
        for row in rows:
            if not row.get('id') or not row.get('exercise_id') or not row.get('title'):
                raise ValueError('Missing translation identity/title')
            if not row['exercise_id'].startswith(f'buoc{step}-'):
                raise ValueError('Invalid translation step')
            if not row.get('sentences') or any(not s.get('vi', '').strip() or not s.get('answer', '').strip() for s in row['sentences']):
                raise ValueError('Missing translation study text')
            translations.append(row)
    if len(prompts) != 9 or len(translations) != 51:
        raise ValueError('Unexpected Writing inventory')
    if sum(len(x['sentences']) for x in translations) != 1713:
        raise ValueError('Unexpected translation sentence count')
    for rows in (prompts, translations):
        if len({x['id'] for x in rows}) != len(rows):
            raise ValueError('Duplicate source identity')
    for prompt in prompts:
        if prompt['taskType'] not in ('task1', 'task2') or not prompt['promptText'].strip():
            raise ValueError('Invalid Writing prompt')
        if 'viewsCount' in prompt:
            raise ValueError('Fixture view count must not be published')
    return {'writing_prompts': prompts, 'writing_translation': translations}


def prepare():
    OUT.mkdir(parents=True, exist_ok=True)
    data = datasets()
    manifest = {'project': 'sxrbxlsuuqidjrpgzxwb', 'authorization': AUTHORIZATION,
                'datasets': {}, 'batches': []}
    headers = []
    inserts = []
    checks = []
    release_updates = []
    for namespace, rows in data.items():
        course_id = identity(namespace)
        digest = hashlib.sha256(encode(rows).encode()).hexdigest()
        release = {'format': 'studydeck.catalog.release.v1', 'state': 'ready',
                   'usage': 'reference_study', 'lesson_count': len(rows),
                   'source_sha256': digest, 'authorization': AUTHORIZATION,
                   'review': 'owner_authorized_reference; editorial band labels are not verified scores'}
        pending = {**release, 'state': 'pending_upload'}
        title = 'IELTS Writing - Task 1 & Task 2' if namespace == 'writing_prompts' else 'Writing - Luyen dich 5 buoc'
        headers.append(f"""
insert into public.courses(id,title,topic,description) values
({quote(course_id)},{quote(title)},{quote('studydeck.catalog.v1.'+namespace)},{quote(encode(pending))}) on conflict(id) do nothing;
do $$ begin
 if (select count(*) from public.courses where topic={quote('studydeck.catalog.v1.'+namespace)})<>1
 or not exists(select 1 from public.courses where id={quote(course_id)}
 and topic={quote('studydeck.catalog.v1.'+namespace)} and title={quote(title)}
 and description in ({quote(encode(pending))},{quote(encode(release))})) then
 raise exception 'Writing course conflict'; end if;
end $$;
""")
        lesson_hashes = []
        for order, payload in enumerate(rows):
            lesson_id = identity(namespace + ':' + payload['id'])
            content = encode({'format': 'studydeck.catalog.lesson.v1', 'kind': namespace,
                              'external_id': payload['id'], 'payload': payload})
            md5 = hashlib.md5(content.encode()).hexdigest()
            lesson_hashes.append({'id': lesson_id, 'md5': md5, 'external_id': payload['id']})
            inserts.append(f"""
insert into public.lessons(id,course_id,title,order_index,content) values
({quote(lesson_id)},{quote(course_id)},{quote(payload['title'])},{order},{quote(content)}) on conflict(id) do nothing;
do $$ begin if not exists(select 1 from public.lessons where id={quote(lesson_id)}
 and course_id={quote(course_id)} and title={quote(payload['title'])} and order_index={order}
 and md5(content)={quote(md5)}) then raise exception 'Writing lesson conflict'; end if; end $$;
""")
            checks.append(f"if not exists(select 1 from public.lessons where id={quote(lesson_id)} and course_id={quote(course_id)} and order_index={order} and md5(content)={quote(md5)}) then raise exception 'Writing integrity check failed'; end if;")
        checks.append(f"if (select count(*) from public.lessons where course_id={quote(course_id)})<>{len(rows)} then raise exception 'Writing inventory mismatch'; end if;")
        release_updates.append(f"update public.courses set description={quote(encode(release))} where id={quote(course_id)};")
        manifest['datasets'][namespace] = {'course_id': course_id, 'count': len(rows),
                                         'sha256': digest, 'lessons': lesson_hashes}
    chunks = [('00_courses.sql', ''.join(headers))]
    batch = ''
    for statement in inserts:
        if batch and len((batch+statement).encode()) > 120000:
            chunks.append((f'{len(chunks):02d}_lessons.sql', batch)); batch = ''
        batch += statement
    if batch:
        chunks.append((f'{len(chunks):02d}_lessons.sql', batch))
    chunks.append(('99_publish.sql', 'do $$ begin\n'+ '\n'.join(checks) + '\nend $$;\n' + '\n'.join(release_updates)))
    for name, sql in chunks:
        sql = "begin;\nset local standard_conforming_strings=on;\nselect pg_advisory_xact_lock(hashtext('studydeck.writing.import'));\n" + sql + '\ncommit;\n'
        (OUT / name).write_text(sql, encoding='utf-8', newline='\n')
        manifest['batches'].append({'file': name, 'sha256': hashlib.sha256(sql.encode()).hexdigest()})
    (OUT / 'manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    print(f"Prepared 2 courses / 60 lessons / 1713 reference sentences in {len(chunks)} content-only transactions.")
    return manifest


if __name__ == '__main__':
    prepare()
