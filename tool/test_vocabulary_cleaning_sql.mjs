// Execute the actual prepared SQL against disposable PostgreSQL, never Cloud.
import {readFileSync, writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import assert from 'node:assert/strict';
import {PGlite} from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';

const folder=resolve(process.argv[2]??'scratch/vocabulary-quality/phase-b-20261215-v1');
const read=name=>readFileSync(resolve(folder,name),'utf8');
const manifest=JSON.parse(read('update_manifest.json'));
const forward=read('forward.sql'), rollback=read('rollback.sql');
const db=new PGlite();
const results=[];
const pass=name=>{results.push({name,result:'PASS'});console.log('PASS '+name);};
const quote=name=>'"'+name.replaceAll('"','""')+'"';
const all=async()=>Object.fromEntries(await Promise.all(['lessons','vocabulary'].map(async table=>
    [table,(await db.query(`select to_jsonb(t) as row from public.${table} t order by id`)).rows.map(x=>x.row)])));
const reset=async()=>{
  await db.exec('ROLLBACK');
  await db.exec('truncate lessons, vocabulary');
  for(const table of ['lessons','vocabulary']) {
    const rows=manifest.tables.filter(x=>x.table===table).map(x=>x.before);
    await db.query(`insert into public.${table} select * from jsonb_populate_recordset(null::public.${table},$1::jsonb)`,[JSON.stringify(rows)]);
  }
};
try {
  for(const table of ['lessons','vocabulary']) {
    const sample=manifest.tables.find(x=>x.table===table).before;
    const columns=Object.entries(sample).map(([key,value])=>quote(key)+' '+
      (key==='id' || key.endsWith('_id') ? 'uuid' : Number.isInteger(value)?'integer':'text'));
    await db.exec(`create table public.${table} (${columns.join(', ')}, primary key (id))`);
  }
  // Sentinel proves the SQL cannot silently mutate a learner/progress table.
  await db.exec("create table learner_progress(id integer primary key, value text); insert into learner_progress values(1,'preserve')");
  await reset();
  const before=await all();
  await assert.rejects(db.exec(forward),/Owner-approved patch hash required/);
  await db.exec('ROLLBACK');
  assert.deepEqual(await all(),before);
  pass('missing approval blocks actual SQL and preserves all rows');
  await db.query("select set_config('studydeck.vocabulary_phase_b_approval',$1,false)",[manifest.patch_sha256]);
  await db.exec(forward);
  const after=await all();
  for(const change of manifest.tables)
    assert.deepEqual(after[change.table].find(x=>x.id===change.id),change.after);
  assert.deepEqual((await db.query('select * from learner_progress')).rows,[{id:1,value:'preserve'}]);
  pass('actual forward SQL matches every vocabulary and lesson after-image; progress sentinel unchanged');
  await assert.rejects(db.exec(forward),/Stale before-image/);
  await db.exec('ROLLBACK');
  assert.deepEqual(await all(),after);
  pass('second forward attempt rejected atomically (no double application)');
  await db.exec(rollback);
  assert.deepEqual(await all(),before);
  pass('actual rollback restores exact full rows and original lesson JSON bytes');
  const lesson=manifest.tables.find(x=>x.table==='lessons');
  await db.query('update lessons set title=$1 where id=$2',['Concurrent edit',lesson.id]);
  const stale=await all();
  await assert.rejects(db.exec(forward),/Stale before-image/);
  await db.exec('ROLLBACK');
  assert.deepEqual(await all(),stale);
  pass('concurrent lesson edit rejected before any partial patch');
  await reset();
  const word=manifest.tables.find(x=>x.table==='vocabulary');
  await db.query('update vocabulary set meaning=$1 where id=$2',['Concurrent meaning',word.id]);
  const staleWord=await all();
  await assert.rejects(db.exec(forward),/Stale before-image/);
  await db.exec('ROLLBACK');
  assert.deepEqual(await all(),staleWord);
  pass('concurrent relational edit rejected atomically');
  await reset();
  await db.exec(forward);
  await db.query('update lessons set content=content || $1 where id=$2',[' ',lesson.id]);
  const concurrentAfter=await all();
  await assert.rejects(db.exec(rollback),/Stale before-image/);
  await db.exec('ROLLBACK');
  assert.deepEqual(await all(),concurrentAfter);
  pass('rollback refuses to overwrite subsequent lesson edit');
  await reset();
  await db.exec("create function mutate_catalog() returns trigger language plpgsql as $$begin NEW.title := NEW.title || 'trigger'; return NEW; end;$$; create trigger catalog_test before update on lessons for each row execute function mutate_catalog()");
  const preTrigger=await all();
  await assert.rejects(db.exec(forward),/After-image mismatch/);
  await db.exec('ROLLBACK');
  assert.deepEqual(await all(),preTrigger);
  pass('unexpected trigger mutation fails after-image and rolls back entire transaction');
  writeFileSync(resolve(folder,'sql_test_results.json'),JSON.stringify({
    engine:'disposable PGlite PostgreSQL',tables:'catalog-column fixture loaded with all real affected Cloud before-images',
    patch_sha256:manifest.patch_sha256,passed:results.length,results,
    limits:'Does not certify deployed grants/RLS/triggers, current production state or Cloud recovery.'
  },null,2)+'\n');
} finally {await db.close();}
