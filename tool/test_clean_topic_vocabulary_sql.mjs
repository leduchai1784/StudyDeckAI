// Disposable PostgreSQL only. Executes actual per-topic forward/rollback files.
import {readFileSync, writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import assert from 'node:assert/strict';
import {PGlite} from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';

const folder=resolve(process.argv[2]);
const read=name=>readFileSync(resolve(folder,name),'utf8');
const manifest=JSON.parse(read('update_manifest.json'));
const db=new PGlite();
const results=[];
const pass=name=>{results.push(name);console.log('PASS '+name);};
const all=async()=>Object.fromEntries(await Promise.all(['lessons','vocabulary'].map(async table=>
  [table,(await db.query(`select to_jsonb(t) as row from ${table} t order by id`)).rows.map(x=>x.row)])));
const expected=side=>Object.fromEntries(['lessons','vocabulary'].map(table=>
  [table,manifest.tables.filter(x=>x.table===table).map(x=>x[side]).sort((a,b)=>a.id.localeCompare(b.id))]));
const reject=async sql=>{
  await assert.rejects(db.exec(sql),/Stale topic before-image|Unexpected after-image/);
  await db.exec('ROLLBACK');
};
try {
  for(const table of ['lessons','vocabulary']) {
    const sample=manifest.tables.find(x=>x.table===table).before;
    const columns=Object.entries(sample).map(([key,value])=>
      '"'+key+'" '+(key==='id'||key.endsWith('_id')?'uuid':Number.isInteger(value)?'integer':'text'));
    await db.exec(`create table ${table} (${columns.join(',')}, primary key(id))`);
    const rows=manifest.tables.filter(x=>x.table===table).map(x=>x.before);
    await db.query(`insert into ${table} select * from jsonb_populate_recordset(null::${table},$1::jsonb)`,[JSON.stringify(rows)]);
  }
  await db.exec("create table learner_progress(id integer primary key,value text); insert into learner_progress values(1,'preserve')");
  assert.deepEqual(await all(),expected('before'));
  for(const batch of manifest.batches) await db.exec(read(batch.name+'-forward.sql'));
  assert.deepEqual(await all(),expected('after'));
  pass('all 19 actual forward batches match exact expected rows/content bytes');
  await reject(read(manifest.batches[0].name+'-forward.sql'));
  assert.deepEqual(await all(),expected('after'));
  pass('repeat forward rejected without changes');
  for(const batch of [...manifest.batches].reverse()) await db.exec(read(batch.name+'-rollback.sql'));
  assert.deepEqual(await all(),expected('before'));
  pass('all inverse batches restore exact original rows/content bytes');
  const batch=manifest.batches[0];
  await db.query('update lessons set title=$1 where id=$2',['CONCURRENT',batch.lesson_id]);
  const conflict=await all();
  await reject(read(batch.name+'-forward.sql'));
  assert.deepEqual(await all(),conflict);
  pass('whole-row concurrent lesson edit blocks entire batch');
  const original=manifest.tables.find(x=>x.table==='lessons'&&x.id===batch.lesson_id).before;
  await db.query('update lessons set title=$1 where id=$2',[original.title,batch.lesson_id]);
  await db.query('update lessons set content=content||$1 where id=$2',[' ',batch.lesson_id]);
  await reject(read(batch.name+'-forward.sql'));
  await db.query('update lessons set content=$1 where id=$2',[original.content,batch.lesson_id]);
  pass('content hash rejects even whitespace drift');
  const word=manifest.tables.find(x=>x.table==='vocabulary');
  const wordBatch=manifest.batches.find(x=>x.lesson_id===word.before.lesson_id);
  await db.query('update vocabulary set meaning=$1 where id=$2',['CONCURRENT',word.id]);
  const wordConflict=await all();
  await reject(read(wordBatch.name+'-forward.sql'));
  assert.deepEqual(await all(),wordConflict);
  await db.query('update vocabulary set meaning=$1 where id=$2',[word.before.meaning,word.id]);
  pass('concurrent vocabulary edit blocks lesson and word updates atomically');
  await db.exec(read(batch.name+'-forward.sql'));
  await db.query('update lessons set title=$1 where id=$2',['CONCURRENT',batch.lesson_id]);
  await reject(read(batch.name+'-rollback.sql'));
  pass('rollback rejects concurrent edits');
  assert.equal((await db.query('select value from learner_progress where id=1')).rows[0].value,'preserve');
  pass('learner progress sentinel preserved');
  writeFileSync(resolve(folder,'sql_test_results.json'),JSON.stringify({passed:results.length,results},null,2)+'\n');
} finally {await db.close();}
