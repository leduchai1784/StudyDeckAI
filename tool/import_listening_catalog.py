"""Compare Cloud listening catalog snapshot locally, then import missing batches.

Uses the authenticated Supabase CLI linked to sxrbxlsuuqidjrpgzxwb; never reads or
prints credentials or learner rows. Preserves preexisting rows (e.g. demo-*), never
changes DDL/RLS/migrations. Requires --apply to write.
"""
import argparse
import hashlib
import json
import shutil
import subprocess
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECT = 'sxrbxlsuuqidjrpgzxwb'
OUT = ROOT / 'scratch/listening-import'
EXTRACTED = OUT / 'extracted.json'

LISTENING_TABLES = (
    'listening_tests',
    'listening_sections',
    'listening_questions',
    'dictation_exercises',
    'dictation_sentences',
    'ipa_categories',
    'ipa_questions',
)
CATALOG_AGG_TABLES = ('courses', 'lessons', 'vocabulary')
LEARNER_AGG_TABLES = (
    'users',
    'learner_onboarding',
    'decks',
    'flashcards',
    'quiz_results',
    'learning_logs',
    'listening_results',
    'dictation_submissions',
)


def digest(text: str) -> str:
    return hashlib.sha256(text.encode('utf-8')).hexdigest()


def literal(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def compact(value) -> str:
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'))


def dollar_quote(payload_sql: str, tag_prefix: str = 'listening') -> str:
    delim = f'${tag_prefix}_{digest(payload_sql)[:12]}$'
    while delim in payload_sql:
        delim = delim[:-1] + 'x$'
    return delim


def run_cli_query(sql_path: Path, label: str):
    npx = shutil.which('npx.cmd') or shutil.which('npx') or 'npx'
    cmd = [
        npx, '--offline', '--yes', '--package', 'supabase@2.79.0',
        'supabase', 'db', 'query', '--linked', '--file', str(sql_path),
    ]
    res = subprocess.run(
        cmd, cwd=ROOT, text=True, encoding='utf-8', errors='replace',
        capture_output=True, timeout=180,
    )
    if res.returncode != 0:
        raise RuntimeError(f'{label}: CLI failed (exit {res.returncode}): {res.stderr[:600]}')
    start = res.stdout.find('{')
    if start < 0:
        raise RuntimeError(f'{label}: missing JSON receipt in stdout')
    receipt, _ = json.JSONDecoder().raw_decode(res.stdout[start:])
    if not isinstance(receipt.get('rows'), list):
        raise RuntimeError(f'{label}: unexpected CLI receipt shape')
    (OUT / f'receipt-{label}.json').write_text(
        json.dumps(receipt, ensure_ascii=False), encoding='utf-8',
    )
    return receipt['rows']


def fetch_snapshot(label: str) -> dict:
    table_selects = [
        f"'listening_tests',(select coalesce(jsonb_agg(to_jsonb(x) order by id),'[]'::jsonb) from public.listening_tests x)",
        f"'listening_sections',(select coalesce(jsonb_agg(to_jsonb(x) order by id),'[]'::jsonb) from public.listening_sections x)",
        f"'listening_questions',(select coalesce(jsonb_agg(to_jsonb(x) order by id),'[]'::jsonb) from public.listening_questions x)",
        f"'dictation_exercises',(select coalesce(jsonb_agg(to_jsonb(x) order by id),'[]'::jsonb) from public.dictation_exercises x)",
        f"'dictation_sentences',(select coalesce(jsonb_agg(to_jsonb(x) order by exercise_id,sentence_number),'[]'::jsonb) from public.dictation_sentences x)",
        f"'ipa_categories',(select coalesce(jsonb_agg(to_jsonb(x) order by id),'[]'::jsonb) from public.ipa_categories x)",
        f"'ipa_questions',(select coalesce(jsonb_agg(to_jsonb(x) order by id),'[]'::jsonb) from public.ipa_questions x)",
    ]
    agg_tables = CATALOG_AGG_TABLES + LEARNER_AGG_TABLES
    agg_exprs = ','.join(
        f"'{t}',(select jsonb_build_object('count',count(*),'hash',"
        f"md5(coalesce(string_agg(to_jsonb(x)::text,'' order by to_jsonb(x)::text),''))) "
        f"from public.{t} x)"
        for t in agg_tables
    )
    regclasses = ','.join(f"'public.{t}'::regclass" for t in LISTENING_TABLES)
    sql = (
        'select jsonb_build_object('
        + ','.join(table_selects)
        + f",'aggregates',jsonb_build_object({agg_exprs}),"
        + f"'triggers',(select count(*) from pg_trigger where not tgisinternal and tgrelid in ({regclasses}))"
        + ') as snapshot;'
    )
    sql_path = OUT / f'snapshot-{label}.sql'
    sql_path.write_text(sql, encoding='utf-8')
    rows = run_cli_query(sql_path, f'snapshot-{label}')
    if len(rows) != 1 or not isinstance(rows[0].get('snapshot'), dict):
        raise RuntimeError(f'{label}: invalid snapshot payload')
    snap = rows[0]['snapshot']
    (OUT / f'snapshot-{label}-data.json').write_text(
        json.dumps(snap, ensure_ascii=False), encoding='utf-8',
    )
    return snap


def normalize_num(val):
    if val is None:
        return None
    return round(float(val), 4)


def load_expected() -> dict:
    raw = json.loads(EXTRACTED.read_text(encoding='utf-8'))
    exercises = []
    for ex in raw['dictation_exercises']:
        clean = {k: v for k, v in ex.items() if not k.startswith('_')}
        exercises.append(clean)
    return {
        'listening_tests': raw['listening_tests'],
        'listening_sections': raw['listening_sections'],
        'listening_questions': raw['listening_questions'],
        'dictation_exercises': exercises,
        'dictation_sentences': raw['dictation_sentences'],
        'ipa_categories': raw['ipa_categories'],
        'ipa_questions': raw['ipa_questions'],
    }


def row_key(table: str, row: dict):
    if table == 'dictation_sentences':
        return (row['exercise_id'], int(row['sentence_number']))
    return row['id']


def projection_equal(table: str, actual: dict, expected: dict) -> bool:
    for k, exp_v in expected.items():
        act_v = actual.get(k)
        if k in ('time_start', 'time_end'):
            if normalize_num(act_v) != normalize_num(exp_v):
                return False
        else:
            if act_v != exp_v:
                return False
    return True


def compare_snapshot(snap: dict, expected: dict):
    statuses = {}
    preserved_foreign = {}
    for table in LISTENING_TABLES:
        exp_map = {row_key(table, r): r for r in expected[table]}
        act_map = {row_key(table, r): r for r in snap[table]}
        statuses[table] = {}
        preserved_foreign[table] = {
            str(k): r for k, r in act_map.items() if k not in exp_map
        }
        for k, exp_row in exp_map.items():
            act_row = act_map.get(k)
            if act_row is None:
                statuses[table][k] = 'missing'
            elif projection_equal(table, act_row, exp_row):
                statuses[table][k] = 'identical'
            else:
                raise ValueError(f'Conflict in {table} key={k}: refusing overwrite')
    return statuses, preserved_foreign


def build_cambridge_batch_sql(tests_chunk: list, sections_by_test: dict, questions_by_sec: dict) -> str:
    bundle = []
    for t in tests_chunk:
        secs = sections_by_test.get(t['id'], [])
        bundle.append({
            'test': t,
            'sections': [
                {'section': s, 'questions': questions_by_sec.get(s['id'], [])}
                for s in secs
            ],
        })
    payload = literal(compact(bundle))
    delim = dollar_quote(payload, 'cam')
    return f"""begin;
set local standard_conforming_strings = on;
select pg_advisory_xact_lock(hashtext('studydeck.listening.cambridge.v1'));
do {delim}
declare
  item jsonb;
  sec_item jsonb;
  t jsonb;
  s jsonb;
  q jsonb;
begin
  for item in select value from jsonb_array_elements({payload}::jsonb) loop
    t := item->'test';
    if not exists (select 1 from public.listening_tests where id = t->>'id') then
      insert into public.listening_tests (
        id, title, subtitle, book_series, band_target, duration_minutes, total_questions, is_published
      ) values (
        t->>'id',
        t->>'title',
        t->>'subtitle',
        (t->>'book_series')::integer,
        t->>'band_target',
        (t->>'duration_minutes')::integer,
        (t->>'total_questions')::integer,
        (t->>'is_published')::boolean
      );
    end if;
    for sec_item in select value from jsonb_array_elements(item->'sections') loop
      s := sec_item->'section';
      if not exists (select 1 from public.listening_sections where id = s->>'id') then
        insert into public.listening_sections (
          id, test_id, part_number, section_title, section_instruction, audio_url, full_transcript
        ) values (
          s->>'id',
          s->>'test_id',
          (s->>'part_number')::integer,
          s->>'section_title',
          s->>'section_instruction',
          s->>'audio_url',
          s->>'full_transcript'
        );
      end if;
      for q in select value from jsonb_array_elements(sec_item->'questions') loop
        if not exists (select 1 from public.listening_questions where id = q->>'id') then
          insert into public.listening_questions (
            id, section_id, question_number, question_type, question_text, options,
            correct_answer, alternative_answers, explanation, audio_timestamp_seconds, transcript_evidence
          ) values (
            q->>'id',
            q->>'section_id',
            (q->>'question_number')::integer,
            q->>'question_type',
            q->>'question_text',
            case when q->'options' = 'null'::jsonb then null else q->'options' end,
            q->>'correct_answer',
            coalesce(q->'alternative_answers', '[]'::jsonb),
            q->>'explanation',
            coalesce((q->>'audio_timestamp_seconds')::integer, 0),
            q->>'transcript_evidence'
          );
        end if;
      end loop;
    end loop;
  end loop;
end {delim};
commit;
"""


def build_dictation_batch_sql(ex_chunk: list, sentences_by_ex: dict) -> str:
    bundle = [
        {'exercise': ex, 'sentences': sentences_by_ex.get(ex['id'], [])}
        for ex in ex_chunk
    ]
    payload = literal(compact(bundle))
    delim = dollar_quote(payload, 'dict')
    return f"""begin;
set local standard_conforming_strings = on;
select pg_advisory_xact_lock(hashtext('studydeck.listening.dictation.v1'));
do {delim}
declare
  item jsonb;
  e jsonb;
  s jsonb;
begin
  for item in select value from jsonb_array_elements({payload}::jsonb) loop
    e := item->'exercise';
    if not exists (select 1 from public.dictation_exercises where id = e->>'id') then
      insert into public.dictation_exercises (
        id, title, band_level, source_topic, category, description,
        duration_minutes, total_sentences, difficulty_tier
      ) values (
        e->>'id',
        e->>'title',
        e->>'band_level',
        e->>'source_topic',
        e->>'category',
        e->>'description',
        (e->>'duration_minutes')::integer,
        (e->>'total_sentences')::integer,
        e->>'difficulty_tier'
      );
    end if;
    for s in select value from jsonb_array_elements(item->'sentences') loop
      if not exists (
        select 1 from public.dictation_sentences
        where exercise_id = s->>'exercise_id'
          and sentence_number = (s->>'sentence_number')::integer
      ) then
        insert into public.dictation_sentences (
          exercise_id, sentence_number, target_text, hint, translation_vi,
          audio_url, time_start, time_end
        ) values (
          s->>'exercise_id',
          (s->>'sentence_number')::integer,
          s->>'target_text',
          s->>'hint',
          s->>'translation_vi',
          s->>'audio_url',
          (s->>'time_start')::numeric,
          (s->>'time_end')::numeric
        );
      end if;
    end loop;
  end loop;
end {delim};
commit;
"""


def build_ipa_batch_sql(cats: list, questions_by_cat: dict) -> str:
    bundle = [
        {'category': c, 'questions': questions_by_cat.get(c['id'], [])}
        for c in cats
    ]
    payload = literal(compact(bundle))
    delim = dollar_quote(payload, 'ipa')
    return f"""begin;
set local standard_conforming_strings = on;
select pg_advisory_xact_lock(hashtext('studydeck.listening.ipa.v1'));
do {delim}
declare
  item jsonb;
  c jsonb;
  q jsonb;
begin
  for item in select value from jsonb_array_elements({payload}::jsonb) loop
    c := item->'category';
    if not exists (select 1 from public.ipa_categories where id = c->>'id') then
      insert into public.ipa_categories (
        id, sound_pair_title, word_pair_label, sound_type, description, total_questions
      ) values (
        c->>'id',
        c->>'sound_pair_title',
        c->>'word_pair_label',
        c->>'sound_type',
        c->>'description',
        (c->>'total_questions')::integer
      );
    end if;
    for q in select value from jsonb_array_elements(item->'questions') loop
      if not exists (select 1 from public.ipa_questions where id = q->>'id') then
        insert into public.ipa_questions (
          id, category_id, word_a, ipa_a, meaning_a, word_b, ipa_b, meaning_b, target_word, example_sentence
        ) values (
          q->>'id',
          q->>'category_id',
          q->>'word_a',
          q->>'ipa_a',
          q->>'meaning_a',
          q->>'word_b',
          q->>'ipa_b',
          q->>'meaning_b',
          q->>'target_word',
          q->>'example_sentence'
        );
      end if;
    end loop;
  end loop;
end {delim};
commit;
"""


def prepare_batches(expected: dict, statuses: dict):
    batches_dir = OUT / 'batches'
    batches_dir.mkdir(parents=True, exist_ok=True)
    batches = []

    sections_by_test = {}
    for s in expected['listening_sections']:
        sections_by_test.setdefault(s['test_id'], []).append(s)
    questions_by_sec = {}
    for q in expected['listening_questions']:
        questions_by_sec.setdefault(q['section_id'], []).append(q)

    needed_tests = [
        t for t in expected['listening_tests']
        if statuses['listening_tests'][t['id']] != 'identical'
        or any(statuses['listening_sections'][s['id']] != 'identical' for s in sections_by_test.get(t['id'], []))
        or any(
            statuses['listening_questions'][q['id']] != 'identical'
            for s in sections_by_test.get(t['id'], [])
            for q in questions_by_sec.get(s['id'], [])
        )
    ]
    for i in range(0, len(needed_tests), 10):
        chunk = needed_tests[i:i + 10]
        sql = build_cambridge_batch_sql(chunk, sections_by_test, questions_by_sec)
        size = len(sql.encode('utf-8'))
        if size > 1_400_000:
            raise ValueError(f'Cambridge batch too large: {size} bytes')
        fname = f'cambridge_{i // 10:02d}.sql'
        path = batches_dir / fname
        path.write_text(sql, encoding='utf-8')
        batches.append({'name': fname, 'path': path, 'bytes': size, 'sha256': digest(sql)})

    sentences_by_ex = {}
    for s in expected['dictation_sentences']:
        sentences_by_ex.setdefault(s['exercise_id'], []).append(s)

    needed_dict = [
        ex for ex in expected['dictation_exercises']
        if statuses['dictation_exercises'][ex['id']] != 'identical'
        or any(
            statuses['dictation_sentences'][(s['exercise_id'], int(s['sentence_number']))] != 'identical'
            for s in sentences_by_ex.get(ex['id'], [])
        )
    ]
    for i in range(0, len(needed_dict), 40):
        chunk = needed_dict[i:i + 40]
        sql = build_dictation_batch_sql(chunk, sentences_by_ex)
        size = len(sql.encode('utf-8'))
        if size > 1_400_000:
            raise ValueError(f'Dictation batch too large: {size} bytes')
        fname = f'dictation_{i // 40:02d}.sql'
        path = batches_dir / fname
        path.write_text(sql, encoding='utf-8')
        batches.append({'name': fname, 'path': path, 'bytes': size, 'sha256': digest(sql)})

    questions_by_cat = {}
    for q in expected['ipa_questions']:
        questions_by_cat.setdefault(q['category_id'], []).append(q)

    needed_ipa = [
        c for c in expected['ipa_categories']
        if statuses['ipa_categories'][c['id']] != 'identical'
        or any(statuses['ipa_questions'][q['id']] != 'identical' for q in questions_by_cat.get(c['id'], []))
    ]
    if needed_ipa:
        sql = build_ipa_batch_sql(needed_ipa, questions_by_cat)
        size = len(sql.encode('utf-8'))
        if size > 1_400_000:
            raise ValueError(f'IPA batch too large: {size} bytes')
        fname = 'ipa_00.sql'
        path = batches_dir / fname
        path.write_text(sql, encoding='utf-8')
        batches.append({'name': fname, 'path': path, 'bytes': size, 'sha256': digest(sql)})

    return batches


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()

    ref_file = ROOT / 'supabase/.temp/project-ref'
    if not ref_file.is_file() or ref_file.read_text(encoding='utf-8').strip() != PROJECT:
        raise ValueError('Supabase CLI is not linked to authorized project sxrbxlsuuqidjrpgzxwb')

    OUT.mkdir(parents=True, exist_ok=True)
    expected = load_expected()
    ts = str(int(time.time()))
    before = fetch_snapshot(f'before-{ts}')
    if before.get('triggers', 0) != 0:
        raise ValueError(f'Unexpected triggers on listening tables: {before.get("triggers")}')

    statuses, before_foreign = compare_snapshot(before, expected)
    summary = {
        t: {
            'missing': sum(1 for v in statuses[t].values() if v == 'missing'),
            'identical': sum(1 for v in statuses[t].values() if v == 'identical'),
            'preexisting_foreign': len(before_foreign[t]),
        }
        for t in LISTENING_TABLES
    }
    batches = prepare_batches(expected, statuses)
    print(json.dumps({
        'comparison': summary,
        'batch_count': len(batches),
        'max_batch_bytes': max((b['bytes'] for b in batches), default=0),
        'apply': args.apply,
    }, ensure_ascii=False), flush=True)

    if not args.apply:
        return

    receipts = []
    for idx, b in enumerate(batches, start=1):
        run_cli_query(b['path'], f'apply-{idx:02d}-{b["name"]}')
        receipts.append({
            'index': idx,
            'file': b['name'],
            'bytes': b['bytes'],
            'sha256': b['sha256'],
        })
        (OUT / 'receipts.json').write_text(
            json.dumps(receipts, indent=2, ensure_ascii=False), encoding='utf-8',
        )
        print(f'Applied [{idx}/{len(batches)}] {b["name"]} ({b["bytes"]} bytes)', flush=True)

    after = fetch_snapshot(f'after-{int(time.time())}')
    after_statuses, after_foreign = compare_snapshot(after, expected)
    for t in LISTENING_TABLES:
        missing_after = sum(1 for v in after_statuses[t].values() if v != 'identical')
        if missing_after != 0:
            raise RuntimeError(f'Post-import verification failed on {t}: {missing_after} not identical')
        if after_foreign[t] != before_foreign[t]:
            raise RuntimeError(f'Preexisting non-import rows changed on {t}')

    if after['aggregates'] != before['aggregates']:
        raise RuntimeError('Catalog or learner aggregate hashes/counts changed unexpectedly!')

    result = {
        'project': PROJECT,
        'batches_applied': len(receipts),
        'max_batch_bytes': max((r['bytes'] for r in receipts), default=0),
        'before_counts': {t: len(before[t]) for t in LISTENING_TABLES},
        'after_counts': {t: len(after[t]) for t in LISTENING_TABLES},
        'aggregates_preserved': True,
        'preexisting_rows_preserved': True,
    }
    (OUT / 'result.json').write_text(
        json.dumps(result, indent=2, ensure_ascii=False), encoding='utf-8',
    )
    print(json.dumps({'verified_result': result}, ensure_ascii=False), flush=True)


if __name__ == '__main__':
    main()
