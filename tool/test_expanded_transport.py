"""Execute guarded transport in disposable PostgreSQL/PGlite; no Cloud access."""
import json
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

import prepare_expanded_transport as transport
import prepare_expanded_vocabulary as p
from test_expanded_vocabulary import fixture


NODE = r"""
import {readFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
import assert from 'node:assert/strict';
const input=JSON.parse(readFileSync(0,'utf8'));
const {PGlite}=await import(pathToFileURL(input.module).href);
const db=new PGlite();
try {
  await db.exec(input.schema);
  await db.exec(`insert into courses(id,title,topic,description) values
    ('eeeeeeee-eeee-4eee-aeee-eeeeeeeeeee1','OLD','legacy','PRESERVE');
    insert into lessons(id,course_id,title,order_index,content) values
    ('eeeeeeee-eeee-4eee-aeee-eeeeeeeeeee2','eeeeeeee-eeee-4eee-aeee-eeeeeeeeeee1','OLD',0,'PRESERVE');
    insert into vocabulary(id,lesson_id,type,term,meaning,source) values
    ('eeeeeeee-eeee-4eee-aeee-eeeeeeeeeee3','eeeeeeee-eeee-4eee-aeee-eeeeeeeeeee2','word','OLD','PRESERVE','system');
    create table learner_history(id int primary key,value text);
    insert into learner_history values(1,'PRESERVE');`);
  const snapshot=async()=>{
    const rows={};
    for(const t of ['courses','lessons','vocabulary','learner_history'])
      rows[t]=(await db.query(`select to_jsonb(x) row from ${t} x order by id`)).rows;
    return rows;
  };
  const before=await snapshot();
  const reject=async(sql,pattern)=>{await assert.rejects(db.exec(sql),pattern);await db.exec('rollback');};
  if(input.chunks) {
    const chunks=input.chunks, lesson=input.lesson;
    await reject(chunks[1].sql,/identity conflict/);
    assert.deepEqual(await snapshot(),before); // course INSERT rolls back too
    await db.exec(chunks[0].sql);
    await reject(input.words.sql,/Missing or changed lesson/);
    await reject(chunks[2].sql,/prefix conflict/);
    await db.exec(chunks[1].sql);
    await db.exec(chunks[0].sql); // replay after later partial prefix
    await db.exec(chunks[1].sql); // uncertain-response replay
    for(const b of chunks.slice(2)) await db.exec(b.sql);
    for(const b of chunks) await db.exec(b.sql); // replay after completion
    assert.equal((await db.query('select content from lessons where id=$1',[lesson.id])).rows[0].content,lesson.content);
    await db.exec(input.words.sql);
    for(const mutation of [
      "update lessons set content='MANUAL' where id=$1",
      "update lessons set title='MANUAL' where id=$1",
      ...(input.review ? ["update lessons set review_status='approved' where id=$1"] : [])
    ]) {
      await db.query(mutation,[lesson.id]);
      const changed=await snapshot();
      await reject(chunks[1].sql,/conflict|review state/);
      assert.deepEqual(await snapshot(),changed);
      await db.query("update lessons set content=$2,title=$3"+(input.review?",review_status='pending'":"")+" where id=$1",
        [lesson.id,lesson.content,lesson.title]);
    }
    await db.query("update courses set description='MANUAL' where id=$1",[lesson.course_id]);
    await reject(chunks[0].sql,/Course differs/);
  } else {
    for(const [i,b] of input.batches.entries()) {
      await db.exec(readFileSync(b.path,'utf8'));
      if((i+1)%25===0) console.error(`Imported ${i+1}/${input.batches.length}`);
    }
    const complete=await snapshot();
    for(const [i,b] of input.batches.entries()) {
      await db.exec(readFileSync(b.path,'utf8'));
      if((i+1)%25===0) console.error(`Replayed ${i+1}/${input.batches.length}`);
    }
    assert.deepEqual(await snapshot(),complete);
    for(const file of input.verification) {
      console.error(`Verifying ${file}`);
      const results=await db.exec(readFileSync(file,'utf8'));
      for(const result of results) for(const row of result.rows)
        for(const [key,value] of Object.entries(row)) if(key.endsWith('_ok')) assert.equal(value,true,key);
    }
    assert.equal(complete.courses.length,3);
    assert.equal(complete.lessons.length,24);
    assert.equal(complete.vocabulary.length,15100);
    for(const table of Object.keys(before))
      assert.deepEqual(complete[table].filter(x=>before[table].some(y=>JSON.stringify(y)===JSON.stringify(x))),before[table]);
  }
  console.log(JSON.stringify({pass:true}));
} finally {await db.close();}
"""


def execute(payload, review=True):
    initial = (p.ROOT / 'supabase/migrations/20261212044447_studydeck_initial_schema.sql').read_text(encoding='utf-8')
    schema = '\n'.join(re.findall(r'create type public.vocab_(?:type|source).*?;', initial))
    schema += initial[initial.index('create table public.courses'):initial.index('create table public.decks')]
    schema += 'alter table lessons add foreign key(course_id) references courses(id);'
    schema += 'alter table vocabulary add foreign key(lesson_id) references lessons(id);'
    if review:
        for table in ('courses', 'lessons', 'vocabulary'):
            schema += f"alter table {table} add column review_status text not null default 'pending';"
    payload.update(schema=schema, review=review,
                   module=str(p.ROOT / 'scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js'))
    result = subprocess.run(['node', '--input-type=module', '-e', NODE],
                            input=json.dumps(payload, ensure_ascii=True), text=True,
                            encoding='utf-8', stdout=subprocess.PIPE, timeout=900)
    if result.returncode:
        raise AssertionError(result.stdout)
    return json.loads(result.stdout)


class TransportTests(unittest.TestCase):
    def test_utf8_chunk_boundaries_and_exact_reassembly(self):
        text = "Tiếng Việt ' \\ $expanded$ 🧠" * 100
        for limit in (4, 5, 7, 32, 100):
            pieces = list(transport.chunks(text, limit))
            self.assertEqual(''.join(pieces), text)
            self.assertTrue(all(len(x.encode('utf-8')) <= limit for x in pieces))

    def test_prefix_transactions_replay_conflicts_and_partial_guard(self):
        doc, batches, course, lessons = p.compile_import(fixture(), 'topic')
        chunks = transport.metadata_batches('topic', course, lessons[0], chunk_bytes=400)
        self.assertGreater(len(chunks), 2)
        self.assertTrue(execute({'chunks': chunks, 'lesson': lessons[0],
                                 'words': next(b for b in batches if b['kind'] == 'words')})['pass'])

    def test_current_schema_without_review_columns(self):
        _, batches, course, lessons = p.compile_import(fixture(), 'topic')
        pieces = transport.metadata_batches('topic', course, lessons[0], chunk_bytes=400)
        self.assertTrue(execute({'chunks': pieces, 'lesson': lessons[0],
                                 'words': next(b for b in batches if b['kind'] == 'words')},
                                review=False)['pass'])

    def test_real_plans_limits_hashes_import_replay_and_preservation(self):
        before = {f.name: p.digest(f.read_text(encoding='utf-8'))
                  for f in p.OUT.iterdir() if f.is_file() and f.suffix == '.json'}
        with tempfile.TemporaryDirectory(dir=p.OUT) as directory:
            manifest = transport.prepare(out=directory)
            self.assertEqual(len(manifest['batches']), 217)
            self.assertLessEqual(manifest['max_query_bytes'], transport.MAX_BYTES)
            paths = []
            for entry in manifest['batches']:
                path = Path(directory) / entry['file']
                self.assertEqual(p.digest(path.read_text(encoding='utf-8')), entry['sha256'])
                paths.append({'path': str(path)})
            self.assertTrue(execute({'batches': paths, 'verification': [
                str(Path(directory) / v['file']) for v in manifest['verification']]})['pass'])
        self.assertEqual(before, {f.name: p.digest(f.read_text(encoding='utf-8'))
                                 for f in p.OUT.iterdir() if f.is_file() and f.suffix == '.json'})


if __name__ == '__main__':
    unittest.main(verbosity=2)
