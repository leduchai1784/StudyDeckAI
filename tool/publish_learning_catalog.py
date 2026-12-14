"""Prepare resumable, insert-only catalog SQL for explicitly authorized publication.

Uses existing courses/lessons/vocabulary; never changes schema, RLS or user data.
SQL is executed separately through the authorized project connection, not here.
"""
import argparse
import hashlib
import json
from pathlib import Path
import sys

from prepare_content_import import ROOT, load, prepare

OUT = ROOT / 'scratch/content-publish'
PREFIX = 'studydeck.catalog.v1.'


def literal(value):
    return "'" + value.replace("'", "''") + "'"


def compact(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'))


def batch_sql(namespace, entries, source_hash, title):
    """One lesson batch is atomic; persisted JSON holds exact original-ID aliases."""
    payload = literal(compact(entries))
    delimiter = '$catalog_' + hashlib.sha256(payload.encode()).hexdigest()[:16] + '$'
    while delimiter in payload:
        delimiter = delimiter[:-1] + '_x$'
    return f"""begin;
set local standard_conforming_strings = on;
select pg_advisory_xact_lock(hashtext({literal(PREFIX + namespace)}));
do {delimiter}
declare cid uuid; lid uuid; vid uuid; entry jsonb; word jsonb;
  old jsonb; mapped jsonb; envelope jsonb; course_doc jsonb;
begin
  if (select count(*) from public.courses where topic={literal(PREFIX + namespace)}) > 1 then
    raise exception 'Ambiguous catalog namespace'; end if;
  select id,description::jsonb into cid,course_doc from public.courses
    where topic={literal(PREFIX + namespace)} for update;
  if cid is null then
    cid := gen_random_uuid();
    course_doc := jsonb_build_object('format','studydeck.catalog.release.v1',
      'source_sha256',{literal(source_hash)},'state','loading',
      'authorization','Owner explicitly confirms ownership and requests upload in chat on 2026-12-14',
      'review','owner_authorized_demo; original translation review states retained');
    insert into public.courses(id,title,topic,description)
      values(cid,{literal(title)},{literal(PREFIX + namespace)},course_doc::text);
  elsif course_doc->>'source_sha256' is distinct from {literal(source_hash)} then
    raise exception 'Catalog source changed: explicit revision review required';
  end if;
  for entry in select value from jsonb_array_elements({payload}::jsonb) loop
    select id,content::jsonb into lid,old from public.lessons
      where course_id=cid and order_index=(entry->>'order_index')::int for update;
    if lid is not null then
      if (old - 'vocabulary_bindings') is distinct from (entry - 'order_index' - 'title') then
        raise exception 'Existing lesson differs: no overwrite'; end if;
      if old->>'kind'='vocabulary_topic' and (
        select count(*) from public.vocabulary where lesson_id=lid) <> jsonb_array_length(old->'payload'->'words') then
        raise exception 'Existing vocabulary mapping incomplete'; end if;
      continue;
    end if;
    lid := gen_random_uuid();
    envelope := entry - 'order_index' - 'title';
    mapped := '[]'::jsonb;
    -- Parent must exist before the concrete vocabulary foreign keys are inserted.
    insert into public.lessons(id,course_id,title,order_index,content)
      values(lid,cid,entry->>'title',(entry->>'order_index')::int,envelope::text);
    if entry->>'kind'='vocabulary_topic' then
      for word in select value from jsonb_array_elements(entry->'payload'->'words') loop
        vid := gen_random_uuid();
        insert into public.vocabulary(id,lesson_id,type,term,meaning,example,pronunciation,source,part_of_speech)
          values(vid,lid,'word',word->>'title',word->>'viword',word->>'example',
            word->>'transcription','system',word->>'part_of_speech');
        mapped := mapped || jsonb_build_array(jsonb_build_object(
          'original_id',word->'id','vocabulary_id',vid));
      end loop;
      update public.lessons set content=(envelope || jsonb_build_object('vocabulary_bindings',mapped))::text where id=lid;
    end if;
  end loop;
end {delimiter};
commit;
"""


def build():
    report, _ = prepare()
    if report['vocabulary_count'] != 860 or report['grammar_lesson_count'] != 31:
        raise ValueError('Batch inventory changed; review before publication')
    OUT.mkdir(parents=True, exist_ok=True)
    plan = []
    sources = [('cefr', 'eduwords.json', 'Từ vựng CEFR A1–C2'),
               ('ielts_legacy', 'ielts_topics.json', 'Từ vựng IELTS theo chủ đề'),
               ('ielts_open', 'ielts_open_topics.json', 'IELTS · Word Atlas'),
               ('grammar', 'grammar_lessons.json', 'Ngữ pháp tiếng Anh')]
    for namespace, name, title in sources:
        path = ROOT / 'assets/data' / name
        raw = load(path)
        if namespace == 'cefr':
            rows = [{'id': level, 'title': 'Từ vựng ' + level,
                     'subtitle': 'CEFR ' + level,
                     'words': [w for w in raw['data'] if w['level'] == level]}
                    for level in ('A1', 'A2', 'B1', 'B2', 'C1', 'C2')]
        else:
            rows = raw
        source_hash = hashlib.sha256(path.read_bytes()).hexdigest()
        for index, row in enumerate(rows):
            entry = {
                'format': 'studydeck.catalog.lesson.v1',
                'kind': 'grammar_lesson' if namespace == 'grammar' else 'vocabulary_topic',
                'external_id': row['id'], 'source_file': 'assets/data/' + name,
                'payload': row, 'order_index': index, 'title': row['title'],
            }
            if namespace == 'ielts_open':
                entry['attribution'] = {
                    'label': 'Word Atlas contributors — CC BY 4.0',
                    'license_url': 'https://creativecommons.org/licenses/by/4.0/',
                    'source_url': 'https://github.com/designfuchen/word-atlas',
                    'changes': 'Selected senses/examples; AI-assisted Vietnamese translations, pending human review.',
                }
            sql = batch_sql(namespace, [entry], source_hash, title)
            name_sql = f'{len(plan):03d}_{namespace}_{index:02d}.sql'
            (OUT / name_sql).write_text(sql, encoding='utf-8')
            plan.append({'file': name_sql, 'namespace': namespace, 'external_id': row['id'],
                         'sql_sha256': hashlib.sha256(sql.encode()).hexdigest(), 'characters': len(sql)})
    (OUT / 'plan.json').write_text(json.dumps(plan, indent=2), encoding='utf-8')
    print(f'Prepared {len(plan)} atomic lesson batches; 4 courses, 71 lessons, 860 vocabulary rows.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--emit-chunk', nargs=3, type=int, metavar=('BATCH', 'OFFSET', 'LENGTH'))
    args = parser.parse_args()
    if args.emit_chunk:
        batch, offset, length = args.emit_chunk
        plan = load(OUT / 'plan.json')
        sql = (OUT / plan[batch]['file']).read_text(encoding='utf-8')
        print(json.dumps(sql[offset:offset + length], ensure_ascii=True))
    else:
        build()


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    main()
