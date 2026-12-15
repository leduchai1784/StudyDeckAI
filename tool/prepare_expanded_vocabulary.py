"""Offline expanded vocabulary preparation; never connects to a database.

Reuse the catalog release/lesson v1 envelopes and courses/lessons/vocabulary
projection from publish_learning_catalog.py. Unlike that legacy importer, UUIDs
and complete bindings are prepared before INSERT: no UPDATE is needed at all.
CEFR QA can call compile_import(document, 'cefr') on its normalized document.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import json
import re
import sys
import uuid
from collections import Counter
from pathlib import Path

from publish_learning_catalog import compact, literal

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'scratch/expanded-vocab'
FORMAT = 'studydeck.expanded-vocabulary.v1'
PREFIX = 'studydeck.catalog.v1.expanded_'
ID_NAMESPACE = uuid.uuid5(uuid.NAMESPACE_URL, 'https://studydeck.ai/catalog/expanded/v1')
ATLAS_SHA = 'c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5'
POS = {
    'noun': {'n.'}, 'verb': {'v.'}, 'adjective': {'adj.'}, 'adverb': {'adv.'},
    'preposition': {'prep.'}, 'conjunction': {'conj.'}, 'pronoun': {'pron.'},
    'determiner': {'det.', 'art.'}, 'interjection': {'int.', 'interj.', 'excl.'},
    'number': {'num.', 'n.'}, 'modal auxiliary': {'modal v.', 'v.', 'aux.'},
    'be-verb': {'v.'}, 'do-verb': {'v.'}, 'have-verb': {'v.'},
    'infinitive-to': {'prep.', 'part.'},
}


def load(path):
    return json.loads(Path(path).read_text(encoding='utf-8-sig'))


def digest(value):
    return hashlib.sha256(value.encode('utf-8')).hexdigest()


def stable_uuid(dataset, kind, original_id):
    """Include JSON type: integer ID 12 and string ID '12' cannot alias."""
    if dataset not in ('topic', 'cefr'):
        raise ValueError('Unknown dataset')
    if isinstance(original_id, bool) or not isinstance(original_id, (int, str)):
        raise ValueError('Original ID must be a string or integer')
    if original_id == '' or (isinstance(original_id, int) and abs(original_id) > 2**53 - 1):
        raise ValueError('Empty or unsafe original ID')
    return str(uuid.uuid5(ID_NAMESPACE, compact([dataset, kind, original_id])))


def quality_flags(card, atlas_entry=None):
    """Conservative review candidates, not linguistic judgments or corrections.

    Exact-headword checks deliberately retain inflection false positives. POS
    context cues are explicitly heuristic; source text is never replaced.
    """
    flags = []

    def add(code, field, evidence=None):
        flag = {'code': code, 'field': field, 'status': 'needs_human_review'}
        if evidence is not None:
            flag['evidence'] = evidence
        flags.append(flag)

    for field in ('viword', 'videscription', 'example_vi'):
        if not card.get(field, '').strip():
            add('missing_translation', field)
    for field in ('description', 'ipa_uk', 'ipa_us'):
        if not card.get(field, '').strip():
            add('missing_source_field', field)
    headword = card['title'].strip()
    pattern = r'(?<!\w)' + re.escape(headword) + r'(?!\w)'
    for field in ('example', 'example_everyday', 'example_ielts'):
        example = card.get(field, '')
        if not example.strip():
            add('missing_example', field)
        elif not re.search(pattern, example, re.I):
            add('example_headword_not_exact', field, {'headword': headword, 'example': example})
        elif card.get('part_of_speech') in ('n.', 'adj.') and re.search(
            r'\b(?:to|can|could|must|may|might|will|would|should|help\s+\w+)\s+'
            + re.escape(headword) + r'(?!\w)', example, re.I
        ):
            add('possible_example_pos_mismatch', field,
                {'declared_pos': card.get('part_of_speech'), 'example': example,
                 'rule': 'verbal_context_cue; heuristic_only'})
        elif card.get('part_of_speech') == 'v.' and re.search(
            r'\b(?:a|an|the|this|that|my|our|their)\s+' + re.escape(headword) + r'(?!\w)',
            example, re.I
        ):
            add('possible_example_pos_mismatch', field,
                {'declared_pos': 'v.', 'example': example,
                 'rule': 'nominal_context_cue; heuristic_only'})
    if card.get('cefrj_pos') in POS and card.get('part_of_speech') not in POS[card['cefrj_pos']]:
        add('source_pos_mismatch', 'part_of_speech', {'cefrj_pos': card['cefrj_pos']})
    if card.get('join_status') == 'word_only_pos_diff':
        add('word_only_pos_diff', 'join_status')
    senses = card.get('senses', [])
    if len({s.get('pos') for s in senses}) > 1:
        add('multiple_pos_senses_require_example_review', 'senses')
    if atlas_entry:
        index = card.get('source_sense_index', card.get('word_atlas_sense_index'))
        if index is not None:
            source_senses = atlas_entry.get('senses', [])
            if not isinstance(index, int) or isinstance(index, bool) or not 0 <= index < len(source_senses):
                add('invalid_source_sense_index', 'source_sense_index')
            else:
                sense = source_senses[index]
                if card.get('part_of_speech') != sense.get('pos', '').strip():
                    add('source_pos_mismatch', 'part_of_speech', {'source_pos': sense.get('pos')})
                if card.get('description') != sense.get('en', '').strip():
                    add('source_definition_mismatch', 'description')
        source_examples = [e.get('en', '').strip() for e in atlas_entry.get('ex', []) if e.get('en', '').strip()]
        if card.get('example') and card['example'] not in source_examples:
            add('example_not_in_source', 'example')
    return flags


def prepare_topic(source=ROOT / 'scratch/vocab_by_topic/all_topics.json'):
    source = Path(source)
    source_sha = hashlib.sha256(source.read_bytes()).hexdigest()
    raw = load(source)
    manifest_path = source.parent / 'manifest.json'
    manifest = load(manifest_path)
    atlas_path = ROOT / 'tool/content_sources/word_atlas.json'
    if hashlib.sha256(atlas_path.read_bytes()).hexdigest() != ATLAS_SHA:
        raise ValueError('Word Atlas snapshot changed: review source before preparing')
    if manifest['source']['snapshot_sha256'] != ATLAS_SHA:
        raise ValueError('Topic manifest snapshot mismatch')
    atlas = {e['id']: e for e in load(atlas_path)}
    lessons, seen = [], set()
    for group in raw:
        payload = copy.deepcopy(group)
        if group['word_count'] != len(group['words']):
            raise ValueError('Topic source word_count mismatch')
        for card in payload['words']:
            key = compact(card['id'])
            if key in seen:
                raise ValueError('Duplicate source card ID')
            seen.add(key)
            if card.get('review_status') != 'pending':
                raise ValueError('Unexpected source approval state')
            if card.get('source_entry_id') not in atlas:
                raise ValueError('Missing Word Atlas source entry')
            card['quality_flags'] = quality_flags(card, atlas[card['source_entry_id']])
            card['translation_status'] = 'pending' if card.get('viword', '').strip() else 'missing'
            card['vocabulary_id'] = stable_uuid('topic', 'word', card['id'])
            card['provenance'] = {
                'source_file': source.relative_to(ROOT).as_posix(),
                'source_file_sha256': source_sha,
                'source_entry_id': card['source_entry_id'],
                'source_snapshot_sha256': ATLAS_SHA,
                'attribution': manifest['source']['attribution'],
                'license': manifest['source']['license'],
                'license_url': manifest['source']['license_url'],
                'translation_origin': card.get('translation_origin', ''),
            }
        lessons.append({
            'format': 'studydeck.catalog.lesson.v1', 'kind': 'vocabulary_topic',
            'external_id': group['id'], 'title': group['title'],
            'source_file': source.relative_to(ROOT).as_posix(), 'payload': payload,
            'review_status': 'pending',
        })
    if len(lessons) != 19 or len(seen) != 7298 or manifest['totals']['words'] != len(seen):
        raise ValueError('Topic inventory differs from owner-reviewed 19 / 7298')
    return {
        'format': FORMAT, 'dataset': 'topic', 'namespace': 'topic',
        'review_status': 'pending', 'admission': 'OWNER_REQUESTED_PENDING_REVIEW_IMPORT',
        'source_file': source.relative_to(ROOT).as_posix(),
        'source_sha256': source_sha,
        'source_manifest_sha256': hashlib.sha256(manifest_path.read_bytes()).hexdigest(),
        'provenance': manifest['source'], 'lessons': lessons,
    }


def prepare_import(document, dataset):
    """Accept topic or independent CEFR normalized envelopes without losing fields.

    Returns enriched copy, course projection and lesson projections. Does not
    rewrite CEFR QA flags/senses/blank strings or infer a redistribution license.
    """
    if document.get('format') != FORMAT or dataset not in ('topic', 'cefr'):
        raise ValueError('Unsupported normalized format/dataset')
    doc = copy.deepcopy(document)
    if doc.get('review_status') != 'pending' or not doc.get('lessons'):
        raise ValueError('Import requires pending nonempty normalized lessons')
    if doc.get('dataset', doc.get('namespace')) != dataset:
        raise ValueError('Dataset does not match normalized document')
    # Preserve independent QA's top-level rights/evidence/input hashes too,
    # not only words/sources. They must survive the SQL round trip.
    source_metadata = {k: copy.deepcopy(v) for k, v in doc.items() if k != 'lessons'}
    course_id = stable_uuid(dataset, 'course', 'expanded-v1')
    topic = PREFIX + dataset
    rows, word_ids, lesson_ids, original_ids = [], set(), set(), set()
    for order, lesson in enumerate(doc['lessons']):
        payload = lesson['payload']
        if (lesson.get('format') != 'studydeck.catalog.lesson.v1'
                or lesson.get('kind') != 'vocabulary_topic'
                or lesson.get('external_id') != payload['id']
                or lesson.get('review_status') != 'pending'
                or payload.get('review_status') != 'pending' or not payload.get('words')):
            raise ValueError('Invalid/prematurely approved lesson envelope')
        lid = stable_uuid(dataset, 'lesson', payload['id'])
        if lid in lesson_ids:
            raise ValueError('Duplicate lesson identity')
        lesson_ids.add(lid)
        bindings, vocab = [], []
        for card in payload['words']:
            if card.get('review_status') != 'pending':
                raise ValueError('Word must remain pending')
            for field in ('title', 'viword', 'example', 'part_of_speech'):
                if not isinstance(card.get(field), str) or '\x00' in card[field]:
                    raise ValueError('Missing/invalid text field: ' + field)
            if not card['title'].strip():
                raise ValueError('Empty headword')
            vid = stable_uuid(dataset, 'word', card['id'])
            if vid in word_ids or compact(card['id']) in original_ids:
                raise ValueError('Duplicate source word identity')
            if card.get('vocabulary_id', vid) != vid:
                raise ValueError('Conflicting vocabulary UUID')
            original_ids.add(compact(card['id']))
            word_ids.add(vid)
            card['vocabulary_id'] = vid
            bindings.append({'original_id': card['id'], 'vocabulary_id': vid})
            pronunciation = card.get('ipa_uk') or card.get('transcription') or ''
            if not isinstance(pronunciation, str) or '\x00' in pronunciation:
                raise ValueError('Invalid pronunciation')
            vocab.append({'id': vid, 'lesson_id': lid, 'type': 'word', 'term': card['title'],
                          'meaning': card['viword'], 'example': card['example'],
                          'pronunciation': pronunciation, 'source': 'system',
                          'part_of_speech': card['part_of_speech'], 'audio_url': None})
        if payload.get('word_count', len(vocab)) != len(vocab):
            raise ValueError('Lesson count mismatch')
        if lesson.get('vocabulary_bindings', bindings) != bindings:
            raise ValueError('Conflicting preexisting bindings')
        lesson['vocabulary_bindings'] = bindings
        lesson.setdefault('source_provenance', doc.get('provenance', doc.get('sources', {})))
        if lesson.get('source_metadata', source_metadata) != source_metadata:
            raise ValueError('Conflicting source metadata')
        lesson['source_metadata'] = source_metadata
        title = lesson.get('title') or payload.get('title') or str(payload['id'])
        rows.append({'id': lid, 'course_id': course_id, 'title': title,
                     'order_index': order, 'content': compact(lesson), 'words': vocab})
    # This hash pins the exact normalized revision, including all QA/provenance.
    content_hash = digest(compact(doc))
    course_doc = {'format': 'studydeck.catalog.release.v1', 'state': 'pending_review',
                  'review_status': 'pending', 'dataset': dataset,
                  'import_authorization': 'owner_requested_expanded_vocabulary_import',
                  'app_ready': False, 'expert_approved': False,
                  'visibility': 'Existing RLS applies; pending_review is metadata, not private quarantine',
                  'normalized_sha256': content_hash, 'source_sha256': doc.get('source_sha256'),
                  'admission': doc.get('admission'), 'lesson_count': len(rows),
                  'vocabulary_count': len(word_ids),
                  'provenance': doc.get('provenance', doc.get('sources', {}))}
    course = {'id': course_id, 'title': 'Expanded vocabulary · ' + dataset.upper(),
              'topic': topic, 'description': compact(course_doc)}
    return doc, course, rows


def _transaction(dataset, body, token):
    delimiter = '$expanded_' + digest(body)[:20] + '$'
    while delimiter in body:
        delimiter = delimiter[:-1] + '_x$'
    return f"""-- Offline proposal: {dataset} / {token}. Root applies only after review.
-- INSERT only; no schema, grants, RLS, learner or legacy-catalog changes.
begin;
set local standard_conforming_strings=on;
set local lock_timeout='5s';
set local statement_timeout='120s';
select pg_advisory_xact_lock(hashtext({literal(PREFIX + dataset)}));
do {delimiter}
declare c jsonb; l jsonb; w jsonb; actual jsonb;
begin
{body}
end {delimiter};
commit;
"""


def _course_guard(course):
    return f"""  c := {literal(compact(course))}::jsonb;
  if (select count(*) from public.courses where topic=c->>'topic')>1 then
    raise exception 'Ambiguous expanded namespace'; end if;
  if exists(select 1 from public.courses where topic=c->>'topic' and id<>(c->>'id')::uuid) then
    raise exception 'Expanded namespace identity collision'; end if;
  insert into public.courses(id,title,topic,description)
    values((c->>'id')::uuid,c->>'title',c->>'topic',c->>'description') on conflict(id) do nothing;
  select jsonb_build_object('id',id,'title',title,'topic',topic,'description',description)
    into actual from public.courses where id=(c->>'id')::uuid;
  if actual is distinct from c then raise exception 'Course differs: no overwrite'; end if;
  if exists(select 1 from public.courses x where id=(c->>'id')::uuid
    and coalesce(to_jsonb(x)->>'review_status','pending')<>'pending') then
    raise exception 'Course review state changed: stop'; end if;
"""


def compile_import(document, dataset, batch_size=100):
    """Return normalized document + ordered atomic SQL batches, without I/O.

    First metadata INSERTs store complete lesson payload/bindings. Word INSERT
    chunks can then resume independently. Pending release is never marked ready.
    Every same-ID conflict is checked, not silently ignored or overwritten.
    """
    if not isinstance(batch_size, int) or isinstance(batch_size, bool) or not 1 <= batch_size <= 500:
        raise ValueError('batch_size must be 1..500')
    doc, course, lessons = prepare_import(document, dataset)
    batches = []
    for lesson in lessons:
        projection = {k: v for k, v in lesson.items() if k != 'words'}
        name = f'{dataset}-{lesson["order_index"]:03d}-metadata.sql'
        body = _course_guard(course) + f"""  l := {literal(compact(projection))}::jsonb;
  insert into public.lessons(id,course_id,title,order_index,content)
    values((l->>'id')::uuid,(l->>'course_id')::uuid,l->>'title',(l->>'order_index')::int,l->>'content')
    on conflict(id) do nothing;
  select jsonb_build_object('id',id,'course_id',course_id,'title',title,'order_index',order_index,'content',content)
    into actual from public.lessons where id=(l->>'id')::uuid;
  if actual is distinct from l then raise exception 'Lesson differs: no overwrite'; end if;
  if exists(select 1 from public.lessons x where id=(l->>'id')::uuid
    and coalesce(to_jsonb(x)->>'review_status','pending')<>'pending') then
    raise exception 'Lesson review state changed: stop'; end if;
"""
        batches.append({'file': 'sql/' + name, 'kind': 'metadata', 'lesson_id': lesson['id'],
                        'word_count': 0, 'sql': _transaction(dataset, body, name)})
        for start in range(0, len(lesson['words']), batch_size):
            words = lesson['words'][start:start + batch_size]
            name = f'{dataset}-{lesson["order_index"]:03d}-words-{start:05d}.sql'
            # Hash guards avoid copying the entire large lesson payload into
            # every resumable word batch. Hash exact UTF-8 text as inserted.
            body = _course_guard(course) + f"""  if not exists(select 1 from public.lessons x where id={literal(lesson['id'])}::uuid
    and course_id=(c->>'id')::uuid and title={literal(lesson['title'])}
    and order_index={lesson['order_index']}
    and encode(sha256(convert_to(content,'UTF8')),'hex')={literal(digest(lesson['content']))}
    and coalesce(to_jsonb(x)->>'review_status','pending')='pending') then
    raise exception 'Missing or changed lesson: apply metadata first'; end if;
  for w in select value from jsonb_array_elements({literal(compact(words))}::jsonb) loop
    insert into public.vocabulary(id,lesson_id,type,term,meaning,example,pronunciation,source,part_of_speech,audio_url)
      values((w->>'id')::uuid,(w->>'lesson_id')::uuid,'word',w->>'term',w->>'meaning',w->>'example',
        w->>'pronunciation','system',w->>'part_of_speech',null) on conflict(id) do nothing;
    select jsonb_build_object('id',id,'lesson_id',lesson_id,'type',type,'term',term,'meaning',meaning,
      'example',example,'pronunciation',pronunciation,'source',source,'part_of_speech',part_of_speech,'audio_url',audio_url)
      into actual from public.vocabulary where id=(w->>'id')::uuid;
    if actual is distinct from w then raise exception 'Vocabulary differs: no overwrite'; end if;
    if exists(select 1 from public.vocabulary x where id=(w->>'id')::uuid
      and coalesce(to_jsonb(x)->>'review_status','pending')<>'pending') then
      raise exception 'Vocabulary review state changed: stop'; end if;
  end loop;
"""
            batches.append({'file': 'sql/' + name, 'kind': 'words', 'lesson_id': lesson['id'],
                            'word_count': len(words), 'sql': _transaction(dataset, body, name)})
    return doc, batches, course, lessons


def verification_sql(course, lessons):
    """Read-only inventory/mapping diagnostics; root must require all booleans true."""
    expected = [{'id': l['id'], 'word_count': len(l['words']), 'content_sha256': digest(l['content'])}
                for l in lessons]
    return f"""-- Read-only post-import checks. All *_ok values must be true.
with expected as (select * from jsonb_to_recordset({literal(compact(expected))}::jsonb)
  as e(id uuid,word_count integer,content_sha256 text))
select e.id, e.word_count expected_words, count(v.id)::int actual_words,
  count(v.id)=e.word_count word_count_ok,
  encode(sha256(convert_to(l.content,'UTF8')),'hex')=e.content_sha256 payload_hash_ok,
  (select count(*) from jsonb_array_elements(l.content::jsonb->'vocabulary_bindings') b
    join jsonb_array_elements(l.content::jsonb->'payload'->'words') w
      on w->'id'=b->'original_id' and w->>'vocabulary_id'=b->>'vocabulary_id'
    join public.vocabulary mapped on mapped.id=(b->>'vocabulary_id')::uuid and mapped.lesson_id=l.id)=e.word_count bindings_ok,
  (select count(*) from jsonb_array_elements(l.content::jsonb->'payload'->'words') w
    join public.vocabulary mapped on mapped.id=(w->>'vocabulary_id')::uuid and mapped.lesson_id=l.id
    where mapped.type='word' and mapped.source='system' and mapped.term=w->>'title'
      and mapped.meaning=w->>'viword' and mapped.example=w->>'example'
      and mapped.part_of_speech=w->>'part_of_speech' and mapped.audio_url is null
      and mapped.pronunciation=coalesce(nullif(w->>'ipa_uk',''),nullif(w->>'transcription',''),'')
      and coalesce(to_jsonb(mapped)->>'review_status','pending')='pending')=e.word_count vocabulary_projection_ok,
  coalesce(to_jsonb(l)->>'review_status','pending')='pending' lesson_review_pending_ok
from expected e left join public.lessons l on l.id=e.id and l.course_id={literal(course['id'])}::uuid
left join public.vocabulary v on v.lesson_id=l.id group by e.id,e.word_count,e.content_sha256,l.id,l.content
order by e.id;
select count(*)={len(lessons)} lesson_inventory_ok from public.lessons where course_id={literal(course['id'])}::uuid;
"""


def normalized_filename(dataset):
    # The independent CEFR normalizer owns cefr-normalized.json. Never replace
    # its candidate merely to add importer UUIDs/bindings.
    return 'cefr-import-normalized.json' if dataset == 'cefr' else 'topic-normalized.json'


def write_artifacts(document, dataset='topic', out=OUT, batch_size=100):
    doc, batches, course, lessons = compile_import(document, dataset, batch_size)
    out = Path(out)
    (out / 'sql').mkdir(parents=True, exist_ok=True)
    plan = []
    for batch in batches:
        sql = batch['sql']
        (out / batch['file']).write_text(sql, encoding='utf-8', newline='\n')
        plan.append({k: v for k, v in batch.items() if k != 'sql'} | {
            'sha256': digest(sql), 'bytes': len(sql.encode('utf-8'))})
    verify_path = f'sql/{dataset}-verify.sql'
    verification = verification_sql(course, lessons)
    (out / verify_path).write_text(verification, encoding='utf-8', newline='\n')
    flags = Counter(f['code'] for l in doc['lessons'] for w in l['payload']['words'] for f in w.get('quality_flags', []))
    words = [w for l in doc['lessons'] for w in l['payload']['words']]
    normalized_text = json.dumps(doc, ensure_ascii=False, indent=2) + '\n'
    report = {'dataset': dataset, 'namespace': course['topic'], 'course_id': course['id'],
              'mode': 'OFFLINE_INSERT_ONLY_PROPOSAL', 'review_status': 'pending', 'release_state': 'pending_review',
              'course_count': 1, 'lesson_count': len(lessons), 'word_count': len(words),
              'source_group_count': len(doc['lessons']),
              'max_sql_bytes': max(len(b['sql'].encode('utf-8')) for b in batches),
              'missing_viword': sum(not w['viword'].strip() for w in words),
              'flag_occurrences': dict(sorted(flags.items())),
              'flagged_words': sum(bool(w.get('quality_flags')) for w in words),
              'quality_scope': 'Heuristic/source consistency only; no semantic POS or translation acceptance',
              'normalized_sha256': digest(compact(doc)),
              'normalized_file': normalized_filename(dataset),
              'normalized_file_sha256': digest(normalized_text), 'batches': plan,
              'verification': {'file': verify_path, 'sha256': digest(verification)}, 'cloud_writes': 0}
    (out / normalized_filename(dataset)).write_text(normalized_text, encoding='utf-8', newline='\n')
    (out / f'{dataset}-plan.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dataset', choices=('topic', 'cefr'), default='topic')
    parser.add_argument('--normalized-input', type=Path, help='Independent normalized envelopes, e.g. CEFR QA output')
    parser.add_argument('--batch-size', type=int, default=100)
    parser.add_argument('--out', type=Path, default=OUT)
    args = parser.parse_args()
    if args.normalized_input and args.normalized_input.resolve() == (args.out / normalized_filename(args.dataset)).resolve():
        parser.error('Normalized input and importer output must be separate files; choose --out')
    if args.normalized_input:
        document = load(args.normalized_input)
    elif args.dataset == 'topic':
        document = prepare_topic()
    else:
        parser.error('CEFR requires --normalized-input from independent CEFR QA; do not append enriched subset')
    report = write_artifacts(document, args.dataset, out=args.out, batch_size=args.batch_size)
    print(json.dumps({k: v for k, v in report.items() if k != 'batches'}, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    main()
