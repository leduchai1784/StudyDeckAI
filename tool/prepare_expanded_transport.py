"""Prepare bounded SQL transport from pinned expanded-vocabulary plans, offline.

Only oversized lesson content uses guarded prefix appends. Original plans,
source files, lesson identities and final text hashes remain unchanged.
"""
from pathlib import Path
import json

import prepare_expanded_vocabulary as p

MAX_BYTES = 1_800_000
CHUNK_BYTES = 700_000


def verification_sql(course, lessons):
    """Bound verification by lesson; avoid joining two large JSON arrays.

    The exact payload hash pins original content. Ordered binding aggregation
    checks every original ID against its vocabulary UUID in a single pass.
    """
    queries = []
    for lesson in lessons:
        queries.append(f"""with lesson as materialized (
  select x.*,content::jsonb doc from public.lessons x
  where id={p.literal(lesson['id'])}::uuid and course_id={p.literal(course['id'])}::uuid
), words as materialized (
  select w.value,w.ordinality from lesson,
    jsonb_array_elements(doc->'payload'->'words') with ordinality w
)
select {p.literal(lesson['id'])}::uuid id,
  (select count(*) from lesson)=1 lesson_exists_ok,
  (select encode(sha256(convert_to(content,'UTF8')),'hex')={p.literal(p.digest(lesson['content']))}
    and title={p.literal(lesson['title'])} and order_index={lesson['order_index']}
    and coalesce(to_jsonb(lesson)->>'review_status','pending')='pending'
    from lesson) payload_identity_hash_ok,
  (select count(*) from public.vocabulary where lesson_id={p.literal(lesson['id'])}::uuid)={len(lesson['words'])} word_count_ok,
  (select jsonb_agg(jsonb_build_object('original_id',value->'id',
    'vocabulary_id',value->>'vocabulary_id') order by ordinality) from words)
    =(select doc->'vocabulary_bindings' from lesson) bindings_ok,
  (select count(*)={len(lesson['words'])} and bool_and(
    v.lesson_id={p.literal(lesson['id'])}::uuid and v.type='word' and v.source='system'
    and v.term=w.value->>'title' and v.meaning=w.value->>'viword'
    and v.example=w.value->>'example' and v.part_of_speech=w.value->>'part_of_speech'
    and v.audio_url is null
    and v.pronunciation=coalesce(nullif(w.value->>'ipa_uk',''),nullif(w.value->>'transcription',''),'')
    and coalesce(to_jsonb(v)->>'review_status','pending')='pending')
    from words w join public.vocabulary v on v.id=(w.value->>'vocabulary_id')::uuid) vocabulary_projection_ok;
""")
    queries.append(f"""select count(*)={len(lessons)} lesson_inventory_ok
from public.lessons where course_id={p.literal(course['id'])}::uuid;
select count(*)=1 course_identity_ok from public.courses
where id={p.literal(course['id'])}::uuid and title={p.literal(course['title'])}
and topic={p.literal(course['topic'])} and description={p.literal(course['description'])};
""")
    return queries


def chunks(text, limit=CHUNK_BYTES):
    if limit < 4:
        raise ValueError('UTF-8 chunk limit must be at least four bytes')
    raw = text.encode('utf-8')
    while raw:
        end = min(len(raw), limit)
        while end < len(raw) and raw[end] & 0xC0 == 0x80:
            end -= 1
        yield raw[:end].decode('utf-8')
        raw = raw[end:]


def metadata_batches(dataset, course, lesson, chunk_bytes=CHUNK_BYTES):
    pieces = list(chunks(lesson['content'], chunk_bytes))
    prefixes, prefix = [], ''
    for piece in pieces:
        prefix += piece
        prefixes.append(p.digest(prefix))
    identity = {k: lesson[k] for k in ('id', 'course_id', 'title', 'order_index')}
    result = []
    for index, piece in enumerate(pieces):
        # Future prefix hashes allow replay of an older acknowledged chunk
        # after later chunks have committed. An unrelated/manual value fails.
        accepted = ','.join(p.literal(h) for h in prefixes[index:])
        body = p._course_guard(course) + f"""  l := {p.literal(p.compact(identity))}::jsonb;
  w := jsonb_build_object('piece',{p.literal(piece)});
"""
        if index == 0:
            body += """  insert into public.lessons(id,course_id,title,order_index,content)
    values((l->>'id')::uuid,(l->>'course_id')::uuid,l->>'title',
      (l->>'order_index')::int,w->>'piece') on conflict(id) do nothing;
"""
        body += """  select jsonb_build_object('id',id,'course_id',course_id,'title',title,
    'order_index',order_index,'hash',encode(sha256(convert_to(content,'UTF8')),'hex'),
    'review_status',coalesce(to_jsonb(x)->>'review_status','pending')) into actual
    from public.lessons x where id=(l->>'id')::uuid for update;
  if actual is null or (actual-'hash'-'review_status') is distinct from l then
    raise exception 'Lesson identity conflict: no overwrite'; end if;
  if actual->>'review_status'<>'pending' then
    raise exception 'Lesson review state changed: stop'; end if;
"""
        if index:
            body += f"""  if actual->>'hash'={p.literal(prefixes[index-1])} then
    update public.lessons set content=content || (w->>'piece')
      where id=(l->>'id')::uuid;
  elsif actual->>'hash' not in ({accepted}) then
    raise exception 'Lesson prefix conflict: no overwrite'; end if;
"""
        else:
            body += f"""  if actual->>'hash' not in ({accepted}) then
    raise exception 'Lesson prefix conflict: no overwrite'; end if;
"""
        body += f"""  if not exists(select 1 from public.lessons where id=(l->>'id')::uuid
    and encode(sha256(convert_to(content,'UTF8')),'hex') in ({accepted})) then
    raise exception 'Lesson append hash mismatch'; end if;
"""
        name = f'{dataset}-{lesson["order_index"]:03d}-content-{index:03d}.sql'
        sql = p._transaction(dataset, body, name).replace(
            '-- INSERT only; no schema, grants, RLS, learner or legacy-catalog changes.',
            '-- Guarded INSERT/append of pinned new lesson only; no schema, RLS or learner changes.')
        result.append({'file': name, 'kind': 'content_chunk', 'lesson_id': lesson['id'],
                       'chunk_index': index, 'word_count': 0, 'sql': sql})
    return result


def prepare(root=p.OUT, out=None):
    root = Path(root)
    out = Path(out) if out else root / 'transport-v2'
    # Validate BOTH plans and every input before writing any new artifacts.
    batches, inputs, verification = [], {}, []
    for dataset in ('topic', 'cefr'):
        plan_path = root / f'{dataset}-plan.json'
        plan = p.load(plan_path)
        inputs[plan_path.name] = p.digest(plan_path.read_text(encoding='utf-8'))
        normalized = root / plan['normalized_file']
        if p.digest(normalized.read_text(encoding='utf-8')) != plan['normalized_file_sha256']:
            raise ValueError('Normalized file hash mismatch')
        doc = p.load(normalized)
        if p.digest(p.compact(doc)) != plan['normalized_sha256']:
            raise ValueError('Normalized content hash mismatch')
        _, course, lessons = p.prepare_import(doc, dataset)
        if p.digest(p.compact(doc)) != json.loads(course['description'])['normalized_sha256']:
            raise ValueError('Importer is not idempotent for normalized document')
        by_id = {lesson['id']: lesson for lesson in lessons}
        for entry in plan['batches']:
            sql = (root / entry['file']).read_text(encoding='utf-8')
            if p.digest(sql) != entry['sha256'] or len(sql.encode('utf-8')) != entry['bytes']:
                raise ValueError('Original SQL hash/size mismatch')
            if entry['kind'] == 'metadata' and entry['bytes'] > MAX_BYTES:
                batches.extend(metadata_batches(dataset, course, by_id[entry['lesson_id']]))
            else:
                batches.append({**entry, 'file': Path(entry['file']).name, 'sql': sql})
        v = plan['verification']
        verify = (root / v['file']).read_text(encoding='utf-8')
        if p.digest(verify) != v['sha256']:
            raise ValueError('Verification SQL hash mismatch')
        # Preserve legacy verification in the original SQL directory. Transport
        # verification is one read-only request per original lesson plus inventory.
        for index, query in enumerate(verification_sql(course, lessons)):
            verification.append((f'{dataset}-verify-{index:03d}.sql', query))
    for batch in batches:
        if len(batch['sql'].encode('utf-8')) > MAX_BYTES:
            raise ValueError('Transport query exceeds byte limit')
    out.mkdir(parents=True, exist_ok=True)
    entries = []
    for index, batch in enumerate(batches):
        name = f'{index+1:03d}-' + batch['file']
        sql = batch['sql']
        (out / name).write_text(sql, encoding='utf-8', newline='\n')
        entries.append({k: v for k, v in batch.items() if k not in ('file', 'sql', 'sha256', 'bytes')} |
                       {'file': name, 'sha256': p.digest(sql), 'bytes': len(sql.encode('utf-8'))})
    for name, sql in verification:
        (out / name).write_text(sql, encoding='utf-8', newline='\n')
    manifest = {'format': 'studydeck.expanded.transport.v2', 'project': 'sxrbxlsuuqidjrpgzxwb',
                'inputs': inputs, 'max_query_bytes': max(x['bytes'] for x in entries),
                'mode': 'GUARDED_NEW_LESSON_PREFIX_APPEND', 'cloud_writes': 0,
                'verification': [{'file': n, 'sha256': p.digest(s)} for n, s in verification],
                'batches': entries}
    (out / 'manifest.json').write_text(json.dumps(manifest, indent=2)+'\n', encoding='utf-8')
    return manifest


if __name__ == '__main__':
    manifest = prepare()
    print(json.dumps({k: v for k, v in manifest.items()
                      if k not in ('batches', 'inputs', 'verification')} |
                     {'batches': len(manifest['batches']),
                      'verification_requests': len(manifest['verification'])}))
