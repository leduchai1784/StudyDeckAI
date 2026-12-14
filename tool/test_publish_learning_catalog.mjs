// Disposable local PostgreSQL only. No credentials or network transport.
import {readFileSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';
import {PGlite} from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';

const root = new URL('../', import.meta.url);
const read = path => readFileSync(new URL(path, root), 'utf8');
const plan = JSON.parse(read('scratch/content-publish/plan.json'));
const db = new PGlite();
try {
  await db.exec(`create table courses(id uuid primary key,title text not null,topic text,description text);
    create table lessons(id uuid primary key,course_id uuid not null references courses(id),title text not null,
      order_index int,content text,unique(course_id,order_index));
    create table vocabulary(id uuid primary key,lesson_id uuid references lessons(id),type text not null,
      term text not null,meaning text not null,example text,pronunciation text,source text,part_of_speech text);
    create table learner_history(id int primary key,value text);
    insert into learner_history values(1,'PRESERVE');`);
  for (const entry of plan) await db.exec(read('scratch/content-publish/' + entry.file));
  const counts = (await db.query(`select (select count(*)::int from courses) courses,
    (select count(*)::int from lessons) lessons,(select count(*)::int from vocabulary) words`)).rows[0];
  assert.deepEqual(counts, {courses:4,lessons:71,words:860});
  console.log('PASS full local import: 4 courses / 71 lessons / 860 vocabulary');
  const identities = (await db.query('select id::text,content from lessons order by id')).rows;
  for (const entry of plan) await db.exec(read('scratch/content-publish/' + entry.file));
  assert.deepEqual((await db.query('select id::text,content from lessons order by id')).rows, identities);
  console.log('PASS repeat import preserves every concrete UUID and payload');
  const words = (await db.query(`select (content::jsonb->'payload'->'words') words from lessons
    where content::jsonb->>'source_file'='assets/data/ielts_open_topics.json' order by order_index`)).rows.flatMap(r=>r.words);
  const expected = JSON.parse(read('assets/data/ielts_open_topics.json')).flatMap(t=>t.words);
  assert.deepEqual(words, expected);
  console.log('PASS original large numeric IDs, metadata, translations and order preserved');
  const actualGrammar = (await db.query(`select content::jsonb->'payload' payload from lessons
    where content::jsonb->>'kind'='grammar_lesson' order by order_index`)).rows.map(r=>r.payload);
  assert.deepEqual(actualGrammar, JSON.parse(read('assets/data/grammar_lessons.json')));
  console.log('PASS all 31 structured grammar lessons round-trip without loss');
  const conflict = read('scratch/content-publish/' + plan[0].file).replaceAll('Từ vựng A1', 'CHANGED CONTENT');
  await assert.rejects(db.exec(conflict), /no overwrite/);
  await db.exec('rollback');
  assert.deepEqual((await db.query('select id::text,content from lessons order by id')).rows, identities);
  console.log('PASS changed same-release payload rejected and rolled back');
  assert.equal((await db.query('select value from learner_history where id=1')).rows[0].value, 'PRESERVE');
  console.log('PASS learner history untouched');
  await db.exec(read('tool/publish_learning_catalog_finish.sql'));
  assert.equal((await db.query(`select count(*)::int n from courses where description::jsonb->>'state'='ready'`)).rows[0].n, 4);
  console.log('PASS publication validates mappings and atomically marks four complete courses ready');
  execFileSync('python',['tool/test_publish_catalog_security.py'],{cwd:fileURLToPath(root),stdio:'pipe'});
  await db.exec(read('scratch/content-publish/delimiter_probe.sql'));
  assert.equal((await db.query('select value from learner_history where id=1')).rows[0].value, 'PRESERVE');
  assert.equal((await db.query(`select title from courses where topic='studydeck.catalog.v1.probe'`)).rows[0].title,
    "Text $catalog$; delete from learner_history; -- it's content");
  console.log('PASS adversarial quote/dollar delimiter stays data and cannot execute SQL');
} finally {
  await db.close();
}
