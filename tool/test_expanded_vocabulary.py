"""Offline tests, including disposable PGlite SQL execution. No persistent DB/network.

python -B tool/test_expanded_vocabulary.py
python -B tool/test_expanded_vocabulary.py --full-topic
"""
import copy
import json
from pathlib import Path
import re
import subprocess
import sys
import unittest

import prepare_expanded_vocabulary as pipeline

FULL_TOPIC = '--full-topic' in sys.argv
if FULL_TOPIC:
    sys.argv.remove('--full-topic')


def fixture(dataset='topic'):
    return {'format': pipeline.FORMAT, 'namespace': dataset, 'review_status': 'pending',
            'admission': 'LOCAL_QUARANTINE', 'provenance': {'license': 'fixture-only'},
            'lessons': [{'format': 'studydeck.catalog.lesson.v1', 'kind': 'vocabulary_topic',
                         'external_id': 'SOURCE_GROUP', 'review_status': 'pending',
                         'payload': {'id': 'SOURCE_GROUP', 'title': "Quote ' \\ $expanded$ — nguồn",
                                     'review_status': 'pending', 'words': [
                                         {'id': 999999999999, 'title': "it's $expanded$; -- \\ safe",
                                          'viword': '', 'description': 'source definition',
                                          'example': "Don't execute; it's only a sentence.",
                                          'ipa_uk': '/uk/', 'ipa_us': '/us/', 'part_of_speech': 'n.',
                                          'senses': [{'pos': 'n.', 'en': 'source definition'}],
                                          'collocations': ['keep every collocation'],
                                          'review_status': 'pending', 'quality_flags': [
                                              {'code': 'independent_qa_flag', 'field': 'example'}]}]}}]}


NODE_TEST = r"""
import {readFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
import assert from 'node:assert/strict';
const input=JSON.parse(readFileSync(0,'utf8'));
const {PGlite}=await import(pathToFileURL(input.module).href);
const db=new PGlite();
try {
  await db.exec(input.schema);
  await db.exec('create table preserved_history(id integer primary key,value text); insert into preserved_history values(1,\'PRESERVE\');');
  for(const sql of input.legacy) await db.exec(sql);
  const snapshots={};
  for(const t of ['courses','lessons','vocabulary'])
    snapshots[t]=(await db.query(`select to_jsonb(x) row from public.${t} x order by id`)).rows;
  const reject=async(sql,pattern)=>{await assert.rejects(db.exec(sql),pattern);await db.exec('rollback');};
  const firstWord=input.batches.find(x=>x.kind==='words');
  await reject(firstWord.sql,/Missing or changed lesson/);
  assert.equal((await db.query('select count(*)::int n from courses')).rows[0].n,snapshots.courses.length);
  for(const b of input.batches) await db.exec(b.sql);
  const after={};
  for(const t of ['courses','lessons','vocabulary'])
    after[t]=(await db.query(`select to_jsonb(x) row from public.${t} x order by id`)).rows;
  for(const b of input.batches) await db.exec(b.sql);
  for(const t of ['courses','lessons','vocabulary'])
    assert.deepEqual((await db.query(`select to_jsonb(x) row from public.${t} x order by id`)).rows,after[t]);
  for(const t of ['courses','lessons','vocabulary']) {
    const oldIds=snapshots[t].map(x=>x.row.id);
    if(oldIds.length) assert.deepEqual((await db.query(`select to_jsonb(x) row from public.${t} x where id=any($1::uuid[]) order by id`,[oldIds])).rows,snapshots[t]);
  }
  const results=await db.exec(input.verification);
  for(const result of results) for(const row of result.rows)
    for(const [key,value] of Object.entries(row)) if(key.endsWith('_ok')) assert.equal(value,true,key);
  const actual=(await db.query('select content::jsonb doc from lessons where course_id=$1 order by order_index',[input.course.id])).rows;
  assert.deepEqual(actual.map(x=>x.doc),input.document.lessons);
  const bindings=actual.flatMap(x=>x.doc.vocabulary_bindings);
  const words=(await db.query('select * from vocabulary where lesson_id=any($1::uuid[])',[input.lessons.map(x=>x.id)])).rows;
  assert.equal(words.length,bindings.length);
  assert.equal(new Set(words.map(x=>x.id)).size,bindings.length);
  for(const l of input.lessons) for(const w of l.words) {
    const row=words.find(x=>x.id===w.id);
    for(const [key,value] of Object.entries(w)) assert.deepEqual(row[key],value,key);
  }
  const victim=words.find(x=>x.id===input.lessons[0].words[0].id);
  await db.query('delete from vocabulary where id=$1',[victim.id]); // local partial-write recovery fixture
  await db.exec(firstWord.sql);
  assert.equal((await db.query('select count(*)::int n from vocabulary where id=$1',[victim.id])).rows[0].n,1);
  await db.query("update vocabulary set meaning='OWNER_EDIT' where id=$1",[victim.id]);
  await reject(firstWord.sql,/Vocabulary differs/);
  assert.equal((await db.query('select meaning from vocabulary where id=$1',[victim.id])).rows[0].meaning,'OWNER_EDIT');
  await db.query('update vocabulary set meaning=$2 where id=$1',[victim.id,victim.meaning]);
  await db.query("update lessons set content=content||' ' where id=$1",[input.lessons[0].id]);
  await reject(firstWord.sql,/Missing or changed lesson/);
  await reject(input.batches[0].sql,/Lesson differs/);
  assert.equal((await db.query('select value from preserved_history where id=1')).rows[0].value,'PRESERVE');
  await db.query('update lessons set content=$2 where id=$1',[input.lessons[0].id,input.lessons[0].content]);
  await db.query('update courses set description=$2 where id=$1',[input.course.id,'{"changed":true}']);
  await reject(input.batches[0].sql,/Course differs/);
  if(input.review) {
    await db.query('update courses set description=$2 where id=$1',[input.course.id,input.course.description]);
    await db.query("update vocabulary set review_status='approved' where id=$1",[victim.id]);
    await reject(firstWord.sql,/Vocabulary review state changed/);
  }
  console.log(JSON.stringify({pass:true,words:words.length,legacy_words:snapshots.vocabulary.length,
    checks:['out_of_order_rollback','full_import','repeat_unchanged','legacy_fields_unchanged','read_only_verification',
      'full_payload_round_trip','all_bindings_and_projections','partial_resume','vocabulary_conflict_no_overwrite',
      'lesson_hash_conflict','lesson_id_conflict','course_conflict','learner_history_preserved',
      ...(input.review?['approved_review_conflict']:[])]}));
} finally {await db.close();}
"""


def run_sql(document, review=False, legacy=False):
    doc, batches, course, lessons = pipeline.compile_import(document, document['namespace'], batch_size=100)
    initial = (pipeline.ROOT / 'supabase/migrations/20261212044447_studydeck_initial_schema.sql').read_text(encoding='utf-8')
    schema = '\n'.join(re.findall(r'create type public.vocab_(?:type|source).*?;', initial))
    schema += initial[initial.index('create table public.courses'):initial.index('create table public.decks')]
    schema += 'alter table lessons add foreign key(course_id) references courses(id);'
    schema += 'alter table vocabulary add foreign key(lesson_id) references lessons(id);'
    if review:
        for t in ('courses', 'lessons', 'vocabulary'):
            schema += f"alter table {t} add column review_status text not null default 'pending';"
    old = []
    if legacy:
        root = pipeline.ROOT / 'scratch/content-publish'
        old = [(root / entry['file']).read_text(encoding='utf-8') for entry in pipeline.load(root / 'plan.json')]
        # Synthetic extra preexisting row/course/lesson to mirror root's count
        # 5/72/861 without fetching or fabricating actual Cloud row contents.
        old.append("""insert into courses(id,title,topic,description) values
          ('eeeeeeee-eeee-4eee-aeee-eeeeeeeeeee1','PREEXISTING','preserve.extra','unchanged');
          insert into lessons(id,course_id,title,order_index,content) values
          ('eeeeeeee-eeee-4eee-aeee-eeeeeeeeeee2','eeeeeeee-eeee-4eee-aeee-eeeeeeeeeee1','PRESERVE',0,'original');
          insert into vocabulary(id,lesson_id,type,term,meaning,source) values
          ('eeeeeeee-eeee-4eee-aeee-eeeeeeeeeee3','eeeeeeee-eeee-4eee-aeee-eeeeeeeeeee2','word','PRESERVE','keep','system');""")
    payload = {'module': str(pipeline.ROOT / 'scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js'),
               'schema': schema, 'legacy': old, 'batches': batches, 'course': course, 'lessons': lessons,
               'document': doc, 'verification': pipeline.verification_sql(course, lessons), 'review': review}
    result = subprocess.run(['node', '--input-type=module', '-e', NODE_TEST],
                            input=json.dumps(payload, ensure_ascii=True), text=True,
                            encoding='utf-8', capture_output=True, timeout=180)
    if result.returncode:
        raise AssertionError(result.stdout + result.stderr)
    return json.loads(result.stdout)


class ExpandedVocabularyTests(unittest.TestCase):
    def test_uuid_namespaces_and_json_types_do_not_alias(self):
        ids = {pipeline.stable_uuid(d, k, i) for d in ('topic', 'cefr')
               for k in ('word', 'lesson', 'course') for i in (12, '12')}
        self.assertEqual(len(ids), 12)
        self.assertEqual(pipeline.stable_uuid('topic', 'word', 12), pipeline.stable_uuid('topic', 'word', 12))

    def test_uuid_rejects_invalid_or_unsafe_ids(self):
        for value in (True, None, '', 2**53, {}):
            with self.assertRaises(ValueError):
                pipeline.stable_uuid('topic', 'word', value)

    def test_preserves_payload_blank_translations_and_independent_flags(self):
        source = fixture('cefr')
        before = copy.deepcopy(source)
        doc, batches, _, _ = pipeline.compile_import(source, 'cefr')
        self.assertEqual(source, before)
        word = doc['lessons'][0]['payload']['words'][0]
        for k, v in before['lessons'][0]['payload']['words'][0].items():
            self.assertEqual(word[k], v)
        self.assertEqual(word['viword'], '')
        self.assertEqual(len(batches), 2)

    def test_top_level_rights_and_provenance_survive_in_lesson(self):
        source = fixture('cefr')
        source.update(rights_decision={'status': 'unverified'}, input_sha256={'source': 'abc'})
        doc, _, _, _ = pipeline.compile_import(source, 'cefr')
        self.assertEqual(doc['lessons'][0]['source_metadata']['rights_decision'], source['rights_decision'])
        self.assertEqual(doc['lessons'][0]['source_metadata']['input_sha256'], source['input_sha256'])

    def test_duplicate_ids_rejected(self):
        source = fixture()
        source['lessons'][0]['payload']['words'] *= 2
        with self.assertRaisesRegex(ValueError, 'Duplicate'):
            pipeline.compile_import(source, 'topic')

    def test_approved_or_wrong_dataset_rejected(self):
        for value in ('approved', 'rejected'):
            source = fixture()
            source['lessons'][0]['payload']['words'][0]['review_status'] = value
            with self.assertRaises(ValueError):
                pipeline.compile_import(source, 'topic')
        with self.assertRaises(ValueError):
            pipeline.compile_import(fixture('cefr'), 'topic')

    def test_count_and_bindings_conflicts_rejected(self):
        source = fixture()
        source['lessons'][0]['payload']['word_count'] = 2
        with self.assertRaises(ValueError):
            pipeline.compile_import(source, 'topic')
        source = fixture()
        source['lessons'][0]['vocabulary_bindings'] = []
        with self.assertRaises(ValueError):
            pipeline.compile_import(source, 'topic')

    def test_batch_size_bounds(self):
        for n in (0, 501, True, '100'):
            with self.assertRaises(ValueError):
                pipeline.compile_import(fixture(), 'topic', n)

    def test_cefr_output_does_not_overwrite_independent_normalizer(self):
        self.assertEqual(pipeline.normalized_filename('cefr'), 'cefr-import-normalized.json')
        result = subprocess.run([
            sys.executable, '-B', str(pipeline.ROOT / 'tool/prepare_expanded_vocabulary.py'),
            '--dataset', 'cefr', '--normalized-input', str(pipeline.OUT / 'cefr-import-normalized.json')],
            capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('input and importer output must be separate', result.stderr)

    def test_sql_has_no_persistent_updates_deletes_ddl_grants_or_user_writes(self):
        _, batches, course, _ = pipeline.compile_import(fixture(), 'topic')
        sql = '\n'.join(b['sql'] for b in batches)
        self.assertNotRegex(sql, r'(?im)^\s*(update|delete|alter|create|drop|truncate|grant|revoke)\b')
        self.assertNotIn('studydeck.catalog.v1.ielts_open', sql)
        self.assertEqual(course['topic'], 'studydeck.catalog.v1.expanded_topic')
        self.assertEqual(json.loads(course['description'])['state'], 'pending_review')

    def test_quality_is_additive_no_automatic_pos_repair(self):
        card = fixture()['lessons'][0]['payload']['words'][0]
        card.update(title='correct', part_of_speech='adj.', example='Teachers help students correct errors.')
        before = copy.deepcopy(card)
        flags = pipeline.quality_flags(card)
        self.assertTrue(any(f['code'] == 'possible_example_pos_mismatch' for f in flags))
        self.assertEqual(card, before)

    def test_exact_example_flags_inflections_without_claiming_mismatch(self):
        card = fixture()['lessons'][0]['payload']['words'][0]
        card.update(title='book', example='People borrow books.', example_everyday='A book.', example_ielts='Books help.')
        flags = pipeline.quality_flags(card)
        self.assertTrue(any(f['code'] == 'example_headword_not_exact' for f in flags))
        card.update(title='a.m.', example='We leave at a.m. today.')
        self.assertFalse(any(f['code'] == 'example_headword_not_exact' and f['field'] == 'example'
                             for f in pipeline.quality_flags(card)))

    def test_source_pos_and_definition_mismatch_flags(self):
        card = fixture()['lessons'][0]['payload']['words'][0]
        card.update(source_sense_index=0, cefrj_pos='verb')
        flags = pipeline.quality_flags(card, {'senses': [{'pos': 'v.', 'en': 'different'}], 'ex': []})
        self.assertIn('source_pos_mismatch', {f['code'] for f in flags})
        self.assertIn('source_definition_mismatch', {f['code'] for f in flags})

    def test_topic_inventory_and_original_field_preservation(self):
        doc = pipeline.prepare_topic()
        raw = pipeline.load(pipeline.ROOT / 'scratch/vocab_by_topic/all_topics.json')
        self.assertEqual(len(doc['lessons']), 19)
        self.assertEqual(sum(len(x['payload']['words']) for x in doc['lessons']), 7298)
        for original_group, lesson in zip(raw, doc['lessons']):
            for old, new in zip(original_group['words'], lesson['payload']['words']):
                for k, v in old.items():
                    self.assertEqual(new[k], v)

    def test_real_sql_fixture_before_review_columns(self):
        self.assertTrue(run_sql(fixture())['pass'])

    def test_real_sql_fixture_after_review_columns(self):
        self.assertTrue(run_sql(fixture(), review=True)['pass'])

    @unittest.skipUnless(FULL_TOPIC, 'Opt-in full 7298 + existing 860 local SQL import')
    def test_full_topic_real_sql_and_existing_860_preservation(self):
        result = run_sql(pipeline.prepare_topic(), legacy=True)
        self.assertEqual(result['words'], 7298)
        self.assertEqual(result['legacy_words'], 861)
        print('FULL_TOPIC_SQL ' + json.dumps(result), flush=True)


if __name__ == '__main__':
    unittest.main(verbosity=2)
