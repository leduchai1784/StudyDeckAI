"""Prepare the owner-requested Speaking catalog; no network or Cloud writes."""
import hashlib
import json
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'scratch/speaking-import'
TOPIC = 'studydeck.catalog.v1.speaking_forecast'
SOURCES = [('speaking_forecast_part1_compulsory.json', 'speaking_p1_compulsory_', 2),
           ('speaking_forecast_part1.json', 'speaking_p1_t', 44),
           ('speaking_forecast_part2_3.json', 'speaking_p23_t', 66)]


def encode(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'))


def identity(value):
    return str(uuid.uuid5(uuid.NAMESPACE_URL, TOPIC + ':' + value))


def prepare():
    lessons, hashes, seen, questions = [], {}, set(), 0
    cid = identity('course')
    for filename, prefix, count in SOURCES:
        raw = (ROOT / 'assets/data' / filename).read_bytes()
        hashes[filename] = hashlib.sha256(raw).hexdigest()
        source = json.loads(raw)
        if len(source) != count:
            raise ValueError('Unexpected inventory: ' + filename)
        for item in source:
            external_id = prefix + str(item['topicNumber'])
            prompts = item.get('questions')
            if prompts is None:
                prompts = [item['topicTitle'], *item['part3Questions']]
                if not item['cueCardPrompts'] or any(not s.strip() for s in item['cueCardPrompts']):
                    raise ValueError('Missing cue prompts')
            if (external_id in seen or not item['topicTitle'].strip() or not prompts
                    or any(not isinstance(s, str) or not s.strip() for s in prompts)):
                raise ValueError('Invalid topic/identity/questions')
            seen.add(external_id)
            questions += len(prompts)
            envelope = {'format': 'studydeck.catalog.lesson.v1',
                        'kind': 'speaking_forecast_topic', 'external_id': external_id,
                        'source_file': filename, 'payload': item}
            lessons.append({'id': identity(external_id), 'course_id': cid,
                            'title': item['topicTitle'], 'order_index': len(lessons),
                            'content': encode(envelope)})
    if len(lessons) != 112 or questions != 576:
        raise ValueError('Unexpected complete Speaking inventory')
    release = {'format': 'studydeck.catalog.release.v1', 'state': 'ready',
               'lesson_count': 112, 'question_count': 576, 'review_status': 'pending',
               'expert_approved': False, 'source_hashes': hashes,
               'authorization': 'owner_requested_speaking_continuation_after_content_ownership_confirmation_20261215',
               'scope': 'reference_topics_no_scores_or_forecast_guarantee'}
    course = {'id': cid, 'title': 'Speaking reference topics', 'topic': TOPIC,
              'description': encode(release)}
    return {'courses': [course], 'lessons': lessons}, hashes


def sql_for(plan):
    body = []
    if '$speaking_import$' in encode(plan):
        raise ValueError('Unsafe SQL delimiter in source')
    for table in ('courses', 'lessons'):
        for row in plan[table]:
            literal = "'" + encode(row).replace("'", "''") + "'::jsonb"
            columns = ','.join(row)
            fields = ','.join(f"'{key}',x.{key}" for key in row)
            body.append(f"""  expected := {literal};
  insert into public.{table}({columns})
    select {columns} from jsonb_populate_record(null::public.{table},expected) on conflict(id) do nothing;
  select jsonb_build_object({fields}) into actual from public.{table} x where x.id=(expected->>'id')::uuid;
  if actual is distinct from expected then raise exception 'Speaking content conflict: no overwrite'; end if;
""")
    return """begin;
set local standard_conforming_strings=on;
set local lock_timeout='5s';
set local statement_timeout='120s';
select pg_advisory_xact_lock(hashtext('studydeck.catalog.v1.speaking_forecast'));
do $speaking_import$
declare expected jsonb; actual jsonb;
begin
  if exists(select 1 from public.courses where topic='studydeck.catalog.v1.speaking_forecast'
    and id<>""" + "'" + plan['courses'][0]['id'] + "'::uuid) then raise exception 'Speaking namespace collision'; end if;\n" + ''.join(body) + "end $speaking_import$;\ncommit;\n"


def main():
    plan, hashes = prepare()
    sql = sql_for(plan)
    if len(sql.encode()) > 1_900_000:
        raise ValueError('Transport too large')
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'projection.json').write_text(encode(plan), encoding='utf-8')
    (OUT / 'import.sql').write_text(sql, encoding='utf-8', newline='\n')
    manifest = {'project': 'sxrbxlsuuqidjrpgzxwb', 'source_hashes': hashes,
                'sql_sha256': hashlib.sha256(sql.encode()).hexdigest(),
                'course_id': plan['courses'][0]['id'], 'topics': 112, 'questions': 576,
                'bytes': len(sql.encode())}
    (OUT / 'manifest.json').write_text(encode(manifest), encoding='utf-8')
    print(encode(manifest))


if __name__ == '__main__':
    main()
