"""Owner-authorized incomplete expanded-vocabulary removal, with private backup.

No LLM, schema/grant changes or learner writes. All Cloud writes require --apply.
An uncertain response is never retried; inspect --snapshot postflight first.
"""
import argparse
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import subprocess

from audit_cefr_completeness import missing

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'scratch/vocabulary-prune-20261216'
CLI = Path('C:/Users/lehai/AppData/Local/npm-cache/_npx/d8b2d133d68f4822/node_modules/supabase/bin/supabase.exe')
PROJECT = 'sxrbxlsuuqidjrpgzxwb'
NAMESPACES = ('studydeck.catalog.v1.expanded_cefr', 'studydeck.catalog.v1.expanded_topic')
TABLES = 'courses decks dictation_exercises dictation_sentences dictation_submissions document_chunks documents eduwords flashcards ipa_categories ipa_questions learner_onboarding learning_logs lessons listening_questions listening_results listening_sections listening_tests questions quiz_answers quiz_results quizzes reading_passages reading_questions reading_results reading_tests recommendations speaking_practice_records speaking_questions speaking_topics users vocabulary writing_submissions'.split()
VERSION = 'owner_incomplete_prune.v1'


def dump(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'), sort_keys=True)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2)+'\n', encoding='utf-8', newline='\n')


def literal(value):
    text = value if isinstance(value, str) else dump(value)
    tag = '$prune_data$'
    while tag in text:
        tag = tag[:-1] + 'x$'
    return tag + text + tag


def query(path, label):
    if (ROOT/'supabase/.temp/project-ref').read_text().strip() != PROJECT:
        raise ValueError('Linked project mismatch')
    result = subprocess.run([str(CLI), 'db', 'query', '--linked', '--file', str(path)],
                            cwd=ROOT, encoding='utf-8', capture_output=True, timeout=240)
    if result.returncode:
        # No raw provider response/credential logging; an uncertain write must stop.
        (OUT/f'{label}-error.txt').write_text(result.stderr, encoding='utf-8')
        raise RuntimeError(f'{label}: CLI exit {result.returncode}; inspect private receipt, do not replay')
    start = result.stdout.find('{')
    if start < 0:
        raise RuntimeError('Missing receipt; do not replay')
    receipt, _ = json.JSONDecoder().raw_decode(result.stdout[start:])
    if not isinstance(receipt.get('rows'), list):
        raise RuntimeError('Unknown receipt; do not replay')
    write(OUT/f'{label}-receipt.json', receipt)
    return receipt['rows']


def aggregates_sql():
    return ','.join(f"'{t}',(select jsonb_build_object('count',count(*),'hash',md5(coalesce(string_agg(md5(to_jsonb(x)::text),'' order by md5(to_jsonb(x)::text)),''))) from public.{t} x)" for t in TABLES)


def snapshot(label):
    OUT.mkdir(parents=True, exist_ok=True)
    destination = OUT/f'{label}.json'
    if destination.exists():
        raise ValueError('Preserve existing snapshots; use a new label')
    scope = ','.join(literal(n) for n in NAMESPACES)
    sql = f"""with c as (select * from public.courses where topic in ({scope})),
      l as (select x.* from public.lessons x join c on c.id=x.course_id),
      v as (select x.* from public.vocabulary x join l on l.id=x.lesson_id)
      select jsonb_build_object(
        'courses',(select jsonb_agg(to_jsonb(x) order by id) from c x),
        'lessons',(select jsonb_agg(to_jsonb(x) order by id) from l x),
        'vocabulary',(select jsonb_agg(to_jsonb(x) order by id) from v x),
        'aggregates',jsonb_build_object({aggregates_sql()}),
        'untouched_catalog',jsonb_build_object(
          'courses',(select jsonb_build_object('count',count(*),'hash',md5(coalesce(string_agg(md5(to_jsonb(x)::text),'' order by md5(to_jsonb(x)::text)),''))) from public.courses x where not exists(select 1 from c where c.id=x.id)),
          'lessons',(select jsonb_build_object('count',count(*),'hash',md5(coalesce(string_agg(md5(to_jsonb(x)::text),'' order by md5(to_jsonb(x)::text)),''))) from public.lessons x where not exists(select 1 from l where l.id=x.id)),
          'vocabulary',(select jsonb_build_object('count',count(*),'hash',md5(coalesce(string_agg(md5(to_jsonb(x)::text),'' order by md5(to_jsonb(x)::text)),''))) from public.vocabulary x where not exists(select 1 from v where v.id=x.id))),
        'catalog_triggers',(select count(*) from pg_trigger where not tgisinternal and tgrelid in ('public.courses'::regclass,'public.lessons'::regclass,'public.vocabulary'::regclass)),
        'vocabulary_fks',(select jsonb_agg(pg_get_constraintdef(oid) order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.vocabulary'::regclass)
      ) as snapshot;"""
    path=OUT/f'{label}.sql'; path.write_text(sql,encoding='utf-8')
    rows=query(path,label)
    if len(rows)!=1 or not isinstance(rows[0].get('snapshot'),dict):
        raise ValueError('Bad snapshot')
    data=rows[0]['snapshot']; write(destination,data)
    print(json.dumps({'snapshot':label,'bytes':destination.stat().st_size,'courses':len(data['courses']),'lessons':len(data['lessons']),'vocabulary':len(data['vocabulary'])}))
    return data


def plan(before):
    if before['catalog_triggers'] != 0:
        raise ValueError('Unexpected catalog trigger')
    expected = deepcopy(before)
    words = {x['id']:x for x in before['vocabulary']}
    courses = {x['id']:x for x in before['courses']}
    if len(courses)!=2 or {x['topic'] for x in courses.values()} != set(NAMESPACES):
        raise ValueError('Unexpected scope')
    removed=[]; counts={}; instructions=[]; seen=set()
    for lesson in expected['lessons']:
        original=next(x for x in before['lessons'] if x['id']==lesson['id'])
        document=json.loads(original['content']); payload=document['payload']
        bindings=document['vocabulary_bindings']
        binding_map={dump(x['original_id']):x for x in bindings}
        if len(binding_map)!=len(bindings) or len(bindings)!=len(payload['words']):
            raise ValueError('Ambiguous original identity')
        selected=[]; retained=[]; deleted=[]
        for word in payload['words']:
            binding=binding_map[dump(word['id'])]; identity=binding['vocabulary_id']
            row=words[identity]
            mirrors=(('term','title'),('meaning','viword'),('pronunciation','transcription'),
                     ('example','example'),('part_of_speech','part_of_speech'))
            if identity in seen or row['lesson_id']!=lesson['id'] or any((row.get(db) or '')!=(word.get(payload_key) or '') for db,payload_key in mirrors):
                raise ValueError('Payload/projection mismatch')
            seen.add(identity)
            absent=missing(word)
            if absent:
                if row['review_status']!='pending':
                    raise ValueError('Refuse to remove a reviewed/rejected word')
                removed.append({'id':identity,'lesson_id':lesson['id'],'original_id':word['id'],'missing':absent})
                deleted.append(identity)
            else:
                if row['review_status']!='approved':
                    raise ValueError('Complete active word lacks owner approval')
                selected.append(word); retained.append(binding)
        payload['words']=selected
        if 'word_count' in payload: payload['word_count']=len(selected)
        enriched=sum(w.get('join_status')=='enriched_word_atlas' for w in selected)
        if 'enriched_count' in payload: payload['enriched_count']=enriched
        if 'metadata_only_count' in payload: payload['metadata_only_count']=len(selected)-enriched
        document['vocabulary_bindings']=retained
        # Content is compared semantically after JSONB serialization on the server.
        lesson['content']=dump(document)
        namespace=courses[lesson['course_id']]['topic']
        item=counts.setdefault(namespace,{'before':0,'kept':0,'removed':0,'lessons':0})
        item['before']+=len(selected)+len(deleted);item['kept']+=len(selected);item['removed']+=len(deleted);item['lessons']+=1
        instructions.append({'lesson_id':lesson['id'],'kept_original_ids':[w['id'] for w in selected],
                             'kept_vocabulary_ids':[b['vocabulary_id'] for b in retained]})
    if seen != set(words): raise ValueError('Unbound vocabulary row')
    deleted_ids={x['id'] for x in removed}
    expected['vocabulary']=[x for x in expected['vocabulary'] if x['id'] not in deleted_ids]
    for course in expected['courses']:
        release=json.loads(course['description']); n=counts[course['topic']]
        release['vocabulary_count']=n['kept']
        release['catalog_cleanup']={'version':VERSION,'original_count':n['before'],'retained_count':n['kept'],'removed_count':n['removed'],'rule':'required6; explicit UUID/original-ID binding; owner_authorized_removal_20261216'}
        course['description']=dump(release)
    return expected,removed,counts,instructions


def guard_sql(before, protected_only=False):
    lines=['do $guard$ declare n bigint; h text; begin']
    for table in TABLES:
        if protected_only and table in ('courses','lessons','vocabulary'): continue
        value=before['aggregates'][table]
        lines.append(f"select count(*),md5(coalesce(string_agg(md5(to_jsonb(x)::text),'' order by md5(to_jsonb(x)::text)),'')) into n,h from public.{table} x;")
        lines.append(f"if n<>{int(value['count'])} or h<>{literal(value['hash'])} then raise exception 'Protected table changed: {table}'; end if;")
    lines.append('end $guard$;')
    return '\n'.join(lines)


def forward_sql(before,expected,removed,instructions):
    ids=[x['id'] for x in removed]
    data=literal(ids)+'::jsonb'
    lines=["begin; set local lock_timeout='5s'; set local statement_timeout='120s';"]
    for t in TABLES: lines.append(f'lock table public.{t} in share row exclusive mode;')
    lines.append(guard_sql(before))
    lines.append("do $$ begin if exists(select 1 from pg_trigger where not tgisinternal and tgrelid in ('public.courses'::regclass,'public.lessons'::regclass,'public.vocabulary'::regclass)) then raise exception 'Unexpected trigger'; end if; end $$;")
    lines.append('create temporary table prune_ids(id uuid primary key) on commit drop;')
    lines.append(f'insert into prune_ids select value::uuid from jsonb_array_elements_text({data});')
    lines.append("""do $$ begin
      if exists(select 1 from public.flashcards f join prune_ids p on p.id=f.vocabulary_id)
        or exists(select 1 from public.questions q join prune_ids p on p.id=q.vocabulary_id)
        or exists(select 1 from public.recommendations r join prune_ids p on p.id=r.vocabulary_id)
        or (select count(*) from pg_constraint where contype='f' and confrelid='public.vocabulary'::regclass)<>3
        then raise exception 'Referenced vocabulary or FK drift: stop'; end if;
      if exists(select 1 from public.vocabulary v join prune_ids p on p.id=v.id where v.review_status<>'pending') then
        raise exception 'Candidate approval changed'; end if;
    end $$;""")
    for item in instructions:
        lesson=next(x for x in expected['lessons'] if x['id']==item['lesson_id'])
        doc=json.loads(lesson['content'])
        # Only tiny membership arrays and counters enter SQL, never large raw payloads.
        keep=literal(item['kept_original_ids'])+'::jsonb'
        vkeep=literal(item['kept_vocabulary_ids'])+'::jsonb'
        expression=f"jsonb_set(content::jsonb,'{{payload,words}}',(select coalesce(jsonb_agg(w.value order by w.ord),'[]') from jsonb_array_elements(content::jsonb->'payload'->'words') with ordinality w(value,ord) where {keep} @> jsonb_build_array(w.value->'id')))"
        expression=f"jsonb_set({expression},'{{vocabulary_bindings}}',(select coalesce(jsonb_agg(b.value order by b.ord),'[]') from jsonb_array_elements(content::jsonb->'vocabulary_bindings') with ordinality b(value,ord) where {vkeep} @> jsonb_build_array(b.value->'vocabulary_id')))"
        for key in ('word_count','enriched_count','metadata_only_count'):
            if key in doc['payload']: expression=f"jsonb_set({expression},'{{payload,{key}}}','{doc['payload'][key]}'::jsonb)"
        lines.append(f"update public.lessons set content=({expression})::text where id={literal(item['lesson_id'])}::uuid;")
    for course in expected['courses']:
        lines.append(f"update public.courses set description={literal(course['description'])} where id={literal(course['id'])}::uuid;")
    lines.append(f"do $$ declare n bigint; begin delete from public.vocabulary v using prune_ids p where v.id=p.id; get diagnostics n=row_count; if n<>{len(ids)} then raise exception 'Delete count mismatch'; end if; end $$;")
    lines.append(guard_sql(before,True))
    scope=','.join(literal(n) for n in NAMESPACES)
    untouched_filters={
      'courses':f'coalesce(x.topic,\'\') not in ({scope})',
      'lessons':f'not exists(select 1 from public.courses c where c.id=x.course_id and c.topic in ({scope}))',
      'vocabulary':f'not exists(select 1 from public.lessons l join public.courses c on c.id=l.course_id where l.id=x.lesson_id and c.topic in ({scope}))'}
    lines.append('do $untouched$ declare n bigint;h text;begin')
    for table,where in untouched_filters.items():
        wanted=before['untouched_catalog'][table]
        lines.append(f"select count(*),md5(coalesce(string_agg(md5(to_jsonb(x)::text),'' order by md5(to_jsonb(x)::text)),'')) into n,h from public.{table} x where {where};")
        lines.append(f"if n<>{int(wanted['count'])} or h<>{literal(wanted['hash'])} then raise exception 'Out-of-scope catalog changed: {table}';end if;")
    lines.append('end $untouched$;')
    lines.append(f"do $$ begin if (select count(*) from public.vocabulary)<>{int(before['aggregates']['vocabulary']['count'])-len(ids)} then raise exception 'Unexpected remaining count';end if;end $$;")
    lines.append("select jsonb_build_object('deleted',"+str(len(ids))+",'remaining_scoped',"+str(len(expected['vocabulary']))+") as receipt;")
    lines.append('commit;')
    return '\n'.join(lines)+'\n'


def prepare():
    before=json.loads((OUT/'before.json').read_text(encoding='utf-8'))
    expected,removed,counts,instructions=plan(before)
    if len(removed)!=14385 or len(expected['vocabulary'])!=714 or len(before['lessons'])!=23:
        raise ValueError('Inventory changed; re-review owner scope')
    write(OUT/'expected.json',expected);write(OUT/'excluded.json',removed);write(OUT/'counts.json',counts)
    sql=forward_sql(before,expected,removed,instructions)
    (OUT/'forward.sql').write_text(sql,encoding='utf-8',newline='\n')
    (OUT/'restore.sql').write_text(restore_sql(before,expected,removed),encoding='utf-8',newline='\n')
    manifest={'project':PROJECT,'before_sha256':sha(OUT/'before.json'),'expected_sha256':sha(OUT/'expected.json'),
              'forward_sha256':sha(OUT/'forward.sql'),'removed':len(removed),'retained':len(expected['vocabulary']),
              'restore_sha256':sha(OUT/'restore.sql'),
              'bytes':len(sql.encode()),'counts':counts}
    if manifest['bytes']>1800000: raise ValueError('Management query size limit')
    write(OUT/'manifest.json',manifest);print(json.dumps(manifest))


def restore_sql(before,expected,removed):
    """Private direct-PostgreSQL recovery artifact, never auto-run against Cloud.

    Full original text is intentionally retained. This large SQL file requires
    a direct PostgreSQL connection, not the Management API query-size limit.
    """
    lines=["begin; set local lock_timeout='5s'; set local statement_timeout='180s';"]
    for table in TABLES: lines.append(f'lock table public.{table} in share row exclusive mode;')
    lines.append(guard_sql(before,True))
    lines.append('do $restore_guard$ begin')
    for table,key in (('courses','description'),('lessons','content')):
        for row in expected[table]:
            lines.append(f"if not exists(select 1 from public.{table} where id={literal(row['id'])}::uuid and {key}::jsonb={literal(json.loads(row[key]))}::jsonb) then raise exception 'Restore after-image changed'; end if;")
    ids={x['id'] for x in removed}
    rows=[x for x in before['vocabulary'] if x['id'] in ids]
    lines.append(f"if exists(select 1 from public.vocabulary where id::text in (select value from jsonb_array_elements_text({literal(sorted(ids))}::jsonb))) then raise exception 'Restore IDs already exist'; end if;")
    lines.append('end $restore_guard$;')
    lines.append(f"insert into public.vocabulary select * from jsonb_populate_recordset(null::public.vocabulary,{literal(rows)}::jsonb);")
    for table,key in (('courses','description'),('lessons','content')):
        for row in before[table]:
            lines.append(f"update public.{table} set {key}={literal(row[key])} where id={literal(row['id'])}::uuid;")
    lines.append(guard_sql(before))
    lines.append('commit;')
    return '\n'.join(lines)+'\n'


def verify(before,after,expected):
    for table in ('courses','lessons','vocabulary'):
        actual=deepcopy(after[table]); wanted=deepcopy(expected[table])
        if table in ('courses','lessons'):
            key='description' if table=='courses' else 'content'
            for row in actual+wanted: row[key]=json.loads(row[key])
        if actual!=wanted: raise ValueError('Postflight differs from exact expected '+table)
    for table in TABLES:
        if table not in ('courses','lessons','vocabulary') and before['aggregates'][table]!=after['aggregates'][table]:
            raise ValueError('Protected learner/catalog table changed: '+table)
    if after['catalog_triggers']!=before['catalog_triggers'] or after['vocabulary_fks']!=before['vocabulary_fks']:
        raise ValueError('Schema changed')
    if before['untouched_catalog']!=after['untouched_catalog']:
        raise ValueError('Out-of-scope catalog changed')


def apply(approved_hash):
    manifest=json.loads((OUT/'manifest.json').read_text())
    if approved_hash!=manifest['forward_sha256'] or sha(OUT/'forward.sql')!=approved_hash or sha(OUT/'before.json')!=manifest['before_sha256'] or sha(OUT/'expected.json')!=manifest['expected_sha256'] or sha(OUT/'restore.sql')!=manifest['restore_sha256']:
        raise ValueError('Pinned artifact changed')
    if (OUT/'apply-started.json').exists():
        raise ValueError('Previous attempt exists; inspect Cloud, do not automatically retry')
    before=json.loads((OUT/'before.json').read_text(encoding='utf-8'))
    fresh=snapshot('preflight')
    if fresh!=before: raise ValueError('Cloud drift since backup')
    write(OUT/'apply-started.json',{'sha256':approved_hash})
    query(OUT/'forward.sql','apply')
    after=snapshot('after')
    expected=json.loads((OUT/'expected.json').read_text(encoding='utf-8'))
    verify(before,after,expected)
    write(OUT/'verified.json',{'verified':True,'removed':manifest['removed'],'retained':manifest['retained']})
    print('INTEGRATION_VERIFIED: removed 14385 incomplete rows; kept 714 exact source records; 30 other tables unchanged')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--snapshot');parser.add_argument('--prepare',action='store_true');parser.add_argument('--apply')
    args=parser.parse_args()
    if args.snapshot: snapshot(args.snapshot)
    elif args.prepare: prepare()
    elif args.apply: apply(args.apply)
    else: parser.error('Choose --snapshot LABEL, --prepare or --apply HASH')
