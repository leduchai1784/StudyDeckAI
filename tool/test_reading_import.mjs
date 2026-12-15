// Real source projection against disposable PostgreSQL. No Cloud connection.
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
const db = new PGlite();
try {
  const schema = readFileSync('supabase/migrations/20261212044447_studydeck_initial_schema.sql', 'utf8');
  await db.exec(schema.slice(schema.indexOf('CREATE TABLE public.reading_tests ('),
    schema.indexOf('CREATE TABLE public.reading_results (')));
  await db.exec(`insert into reading_tests(id,book_series,test_number,title)
    values('existing-demo',0,1,'Keep existing demo');`);
  const plan = JSON.parse(readFileSync('scratch/reading-import/public-projection.json', 'utf8'));
  const sql = readFileSync('scratch/reading-import/import.sql', 'utf8');
  await db.exec(sql);
  for (const table of Object.keys(plan)) {
    const columns = Object.keys(plan[table][0]).join(',');
    const actual = (await db.query(`select ${columns} from ${table} where id <> 'existing-demo' order by id`)).rows;
    assert.deepEqual(actual, [...plan[table]].sort((a,b) => a.id.localeCompare(b.id)));
  }
  console.log('PASS actual-source 11/33/440 public-column round trip');
  const before = (await db.query('select jsonb_agg(to_jsonb(t) order by id) value from reading_questions t')).rows;
  await db.exec(sql);
  assert.deepEqual((await db.query('select jsonb_agg(to_jsonb(t) order by id) value from reading_questions t')).rows, before);
  assert.equal((await db.query("select title from reading_tests where id='existing-demo'")).rows[0].title, 'Keep existing demo');
  assert.equal((await db.query('select count(*)::int n from reading_questions where correct_answer is not null or explanation is not null')).rows[0].n, 0);
  console.log('PASS replay preserves rows/timestamps, old content and absent answer keys');
  await db.exec("update reading_tests set title='Manual conflict' where id='cam-10-1'");
  await assert.rejects(db.exec(sql), /Reading identity\/content conflict/);
  await db.exec('rollback');
  assert.equal((await db.query("select title from reading_tests where id='cam-10-1'")).rows[0].title, 'Manual conflict');
  console.log('PASS conflicting manual content is rejected, never overwritten');
} finally {
  await db.close();
}
