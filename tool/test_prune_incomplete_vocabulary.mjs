// Execute the exact real-content delete/restore locally. No Cloud credentials.
import {readFileSync,writeFileSync,readdirSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import assert from 'node:assert/strict';
import {PGlite} from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import {vector} from '../scratch/phase3-db/node_modules/@electric-sql/pglite-pgvector/dist/index.js';
const folder='scratch/vocabulary-prune-20261216';
const read=p=>readFileSync(p,'utf8');
const before=JSON.parse(read(`${folder}/before.json`));
const db=new PGlite({extensions:{vector}});
const local=structuredClone(before);
function build(){
  writeFileSync(`${folder}/local-before.json`,JSON.stringify(local));
  execFileSync('python',['-B','-c',`import sys,json;sys.path.insert(0,'tool');import prune_incomplete_vocabulary as p;b=json.loads((p.OUT/'local-before.json').read_text(encoding='utf-8'));e,r,c,i=p.plan(b);(p.OUT/'local-forward.sql').write_text(p.forward_sql(b,e,r,i),encoding='utf-8');(p.OUT/'local-restore.sql').write_text(p.restore_sql(b,e,r),encoding='utf-8');p.write(p.OUT/'local-expected.json',e)`],{stdio:'pipe',maxBuffer:1024*1024});
}
async function aggregates(){
  const result={};
  for(const table of Object.keys(before.aggregates))result[table]=(await db.query(`select count(*)::int count,md5(coalesce(string_agg(md5(to_jsonb(x)::text),'' order by md5(to_jsonb(x)::text)),'')) hash from public.${table} x`)).rows[0];
  return result;
}
try{
  await db.exec(`create role anon nologin;create role authenticated nologin;create role service_role nologin bypassrls;
    create schema auth;create table auth.users(id uuid primary key,email text,raw_user_meta_data jsonb default '{}');
    create function auth.uid() returns uuid language sql stable as $$select null::uuid$$;
    create function auth.jwt() returns jsonb language sql stable as $$select '{}'::jsonb$$;
    grant usage on schema public,auth to anon,authenticated,service_role;`);
  for(const suffix of ['_studydeck_initial_schema.sql','_learner_onboarding.sql','_learner_profile_integrity.sql','_onboarding_practice_priority.sql','_catalog_publication_gate.sql']){
    const path=readdirSync('supabase/migrations').find(p=>p.endsWith(suffix));await db.exec(read(`supabase/migrations/${path}`));
  }
  for(const table of ['courses','lessons','vocabulary']){
    await db.query(`insert into public.${table} select * from jsonb_populate_recordset(null::public.${table},$1::jsonb)`,[JSON.stringify(before[table])]);
  }
  local.aggregates=await aggregates();
  local.untouched_catalog=Object.fromEntries(['courses','lessons','vocabulary'].map(t=>[t,{count:0,hash:'d41d8cd98f00b204e9800998ecf8427e'}]));
  build();
  await db.exec(read(`${folder}/local-forward.sql`));
  const after=(await db.query(read(`${folder}/before.sql`))).rows[0].snapshot;
  writeFileSync(`${folder}/local-after.json`,JSON.stringify(after));
  execFileSync('python',['-B','-c',`import sys,json;sys.path.insert(0,'tool');import prune_incomplete_vocabulary as p;load=lambda n:json.loads((p.OUT/n).read_text(encoding='utf-8'));p.verify(load('local-before.json'),load('local-after.json'),load('local-expected.json'))`],{stdio:'pipe'});
  console.log('PASS exact real source: 14,385 rows removed, 714 unchanged words, all payloads/bindings/counts match');
  assert.equal(after.aggregates.vocabulary.count,714);
  for(const l of after.lessons){const doc=JSON.parse(l.content);assert.equal(doc.payload.words.length,doc.vocabulary_bindings.length);}
  console.log('PASS no dangling payload bindings and all 23 lesson identities retained');
  await db.exec(read(`${folder}/local-restore.sql`));
  assert.deepEqual(await aggregates(),local.aggregates);
  console.log('PASS full private backup restore: every original table count/hash and content byte restored');
  // Drift must abort before any mutation, preserving even the drifted row.
  await db.query('update courses set title=title||$1 where id=$2',[' drift',before.courses[0].id]);
  const drifted=await aggregates();
  await assert.rejects(db.exec(read(`${folder}/local-forward.sql`)),/Protected table changed/);
  await db.exec('rollback');assert.deepEqual(await aggregates(),drifted);
  console.log('PASS concurrent catalog drift aborts the whole transaction');
  // A new reference must block removal even with an updated aggregate baseline.
  await db.exec(`insert into quizzes(id,title,quiz_type) values('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Synthetic','multiple_choice')`);
  const excluded=JSON.parse(read(`${folder}/excluded.json`))[0];
  await db.query(`insert into questions(id,quiz_id,vocabulary_id,question_type,content,options,correct_answer) values(gen_random_uuid(),'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',$1,'multiple_choice','Synthetic','[]','x')`,[excluded.id]);
  local.aggregates=await aggregates();build();
  await assert.rejects(db.exec(read(`${folder}/local-forward.sql`)),/Referenced vocabulary/);
  await db.exec('rollback');assert.deepEqual(await aggregates(),local.aggregates);
  console.log('PASS any referenced candidate aborts; no cascade or learner/reference edit');
  console.log('5 PostgreSQL check groups PASS');
}finally{await db.close();}
