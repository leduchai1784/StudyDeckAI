import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
const db = new PGlite();
try {
  await db.exec(`create table courses(id uuid primary key,title text,topic text,description text);
    create table lessons(id uuid primary key,course_id uuid references courses(id),title text,order_index int,content text,created_at timestamptz default now());
    insert into courses values('11111111-1111-4111-8111-111111111111','Existing','old','preserve');`);
  const sql = readFileSync('scratch/speaking-import/import.sql','utf8');
  const plan = JSON.parse(readFileSync('scratch/speaking-import/projection.json','utf8'));
  await db.exec(sql);
  assert.deepEqual((await db.query(`select id,course_id,title,order_index,content from lessons order by order_index`)).rows,plan.lessons);
  let count=0;
  for (const lesson of plan.lessons) {
    const raw=JSON.parse(lesson.content);
    const original=JSON.parse(readFileSync(`assets/data/${raw.source_file}`,'utf8')).find(t=>t.topicNumber===raw.payload.topicNumber);
    assert.deepEqual(raw.payload,original);
    count += original.questions ? original.questions.length : 1+original.part3Questions.length;
  }
  assert.equal(count,576);
  console.log('PASS all112 raw payloads/cue prompts and576 questions preserved');
  const before=(await db.query('select jsonb_agg(to_jsonb(x) order by id) value from lessons x')).rows;
  await db.exec(sql);
  assert.deepEqual((await db.query('select jsonb_agg(to_jsonb(x) order by id) value from lessons x')).rows,before);
  assert.equal((await db.query("select description from courses where topic='old'")).rows[0].description,'preserve');
  console.log('PASS atomic replay preserves timestamps and preexisting rows');
  await db.exec(`update lessons set title='Manual edit' where order_index=0`);
  await assert.rejects(db.exec(sql),/Speaking content conflict/);
  await db.exec('rollback');
  assert.equal((await db.query('select title from lessons where order_index=0')).rows[0].title,'Manual edit');
  console.log('PASS conflicts rejected without overwrite');
} finally { await db.close(); }
