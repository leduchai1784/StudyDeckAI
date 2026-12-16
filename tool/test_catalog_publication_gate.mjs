// Disposable PostgreSQL, synthetic records; no Cloud or provider requests.
import { readFileSync, readdirSync } from 'node:fs';
import assert from 'node:assert/strict';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';
import { vector } from '../scratch/phase3-db/node_modules/@electric-sql/pglite-pgvector/dist/index.js';
const db = new PGlite({ extensions: { vector } });
const read = p => readFileSync(p, 'utf8');
const migrationPath = readdirSync('supabase/migrations').find(p => p.endsWith('_catalog_publication_gate.sql'));
const migration = read(`supabase/migrations/${migrationPath}`);
let passed = 0;
async function check(name, fn) { await fn(); console.log('PASS', name); passed++; }
async function as(role, sql) {
  await db.exec('begin');
  try {
    await db.exec(`set local role ${role}`);
    const rows = (await db.query(sql)).rows;
    await db.exec('rollback'); return rows;
  } catch (e) { await db.exec('rollback'); throw e; }
}
try {
  await db.exec(`create role anon nologin; create role authenticated nologin;
    create role service_role nologin bypassrls; create schema auth;
    create table auth.users(id uuid primary key,email text,raw_user_meta_data jsonb default '{}');
    create function auth.uid() returns uuid language sql stable as $$select null::uuid$$;
    create function auth.jwt() returns jsonb language sql stable as $$select '{}'::jsonb$$;
    grant usage on schema public,auth to anon,authenticated,service_role;`);
  await db.exec(read('supabase/migrations/20261212044447_studydeck_initial_schema.sql'));
  await db.exec(read('supabase/seed.sql'));
  await db.exec(read('docs/sql/GRAMMAR_CATALOG_READ_PROPOSAL.sql'));
  const course = '11111111-1111-4111-8111-111111111111';
  const lesson = '22222222-2222-4222-8222-222222222222';
  const wordId = i => `33333333-3333-4333-8333-${String(i).padStart(12,'0')}`;
  const words = Array.from({length: 10}, (_,i) => ({id:i, title:`Word ${i}`, viword:'nghĩa',
    description:'Definition',part_of_speech:'noun',transcription:'/wɜːd/',example:'An example.'}));
  for (let i=1;i<=6;i++) delete words[i][['title','viword','description','part_of_speech','transcription','example'][i-1]];
  words[7].viword='\u200B TBD '; words[8].description='//'; words[9].transcription='—';
  const envelope = {format:'studydeck.catalog.lesson.v1',kind:'vocabulary_topic',external_id:'A1',
    payload:{id:'A1',words},vocabulary_bindings:words.map((w,i)=>({original_id:w.id,vocabulary_id:wordId(i)}))};
  await db.query(`insert into courses(id,title,topic) values($1,'Synthetic','studydeck.catalog.v1.expanded_cefr')`,[course]);
  await db.query(`insert into lessons(id,course_id,title,content) values($1,$2,'A1',$3)`,[lesson,course,JSON.stringify(envelope)]);
  for (let i=0;i<words.length;i++) await db.query(`insert into vocabulary(id,lesson_id,term,meaning) values($1,$2,$3,$4)`,[wordId(i),lesson,words[i].title??'missing',words[i].viword??'missing']);
  const before = (await db.query(`select to_jsonb(v) v from vocabulary v order by id`)).rows;
  await db.exec(migration);
  await check('all 18 catalog tables have restrictive gates and RLS',async()=>{
    assert.equal((await db.query(`select count(*)::int n from pg_policies where policyname='approved_catalog_required' and permissive='RESTRICTIVE'`)).rows[0].n,18);
  });
  await check('existing payloads and UUIDs remain byte-for-byte unchanged',async()=>{
    assert.deepEqual((await db.query(`select to_jsonb(v)-array['review_status','catalog_access','review_basis'] v from vocabulary v order by id`)).rows,before);
    assert.equal((await db.query('select content from lessons where id=$1',[lesson])).rows[0].content,JSON.stringify(envelope));
  });
  await check('only complete explicitly bound active word receives owner approval',async()=>{
    assert.deepEqual((await db.query(`select id from vocabulary where review_status='approved' order by id`)).rows,[{id:wordId(0)}]);
    assert.equal((await db.query(`select count(*)::int n from vocabulary where review_status='pending'`)).rows[0].n,10);
  });
  for (const role of ['anon','authenticated']) {
    await check(`${role}: existing reference visibility retained without blanket approval`,async()=>{
      assert.equal((await as(role,'select count(*)::int n from vocabulary'))[0].n,11);
    });
    await check(`${role}: cannot self-approve or publish`,async()=>{
      await assert.rejects(as(role,`update vocabulary set review_status='approved'`),e=>e.code==='42501');
    });
  }
  await db.exec(`insert into courses(id,title) values('44444444-4444-4444-8444-444444444444','Unreviewed');
    insert into lessons(id,course_id,title,review_status) values('55555555-5555-4555-8555-555555555555','44444444-4444-4444-8444-444444444444','Child','approved');`);
  for (const role of ['anon','authenticated']) await check(`${role}: new pending rows hidden; approved child cannot bypass hidden parent`,async()=>{
    assert.equal((await as(role,`select count(*)::int n from courses where id='44444444-4444-4444-8444-444444444444'`))[0].n,0);
    assert.equal((await as(role,`select count(*)::int n from lessons where id='55555555-5555-4555-8555-555555555555'`))[0].n,0);
  });
  await db.query(`update courses set review_status='rejected' where id=$1`,[course]);
  await check('rejection hides an existing reference course and approved descendant',async()=>{
    assert.equal((await as('anon',`select count(*)::int n from vocabulary where lesson_id='${lesson}'`))[0].n,0);
  });
  // Existing privileged grammar path must obey the same rejection/hidden gate.
  const grammar='66666666-6666-4666-8666-666666666666';
  await db.query(`insert into courses(id,title,topic,description,catalog_access) values($1,'Grammar','studydeck.catalog.v1.grammar',$2,'reference')`,[grammar,JSON.stringify({format:'studydeck.catalog.release.v1',state:'ready',source_sha256:'5d30e555af7044bf4bab32ccdf08f19cfe2eda762961081a28bc119003aa7821',authorization:'Owner explicitly confirms ownership and requests upload in chat on 2026-12-14'})]);
  await db.query(`insert into lessons(course_id,title,order_index,content,catalog_access) values($1,'Grammar',0,$2,'reference')`,[grammar,JSON.stringify({format:'studydeck.catalog.lesson.v1',kind:'grammar_lesson',payload:{title:'Test',correct_answer:'SECRET'}})]);
  await check('privileged grammar reader keeps sanitizer and honors parent rejection',async()=>{
    const result=await as('anon',`select get_catalog_lessons('${grammar}',0,10) value`);
    assert.equal(result[0].value.length,1); assert.ok(!JSON.stringify(result).includes('SECRET'));
    await db.query(`update courses set review_status='rejected' where id=$1`,[grammar]);
    assert.deepEqual((await as('anon',`select get_catalog_lessons('${grammar}',0,10) value`))[0].value,[]);
  });
  await check('all original permissive policies retained',async()=>{
    assert.equal((await db.query(`select count(*)::int n from pg_policies where policyname='read_catalog'`)).rows[0].n,18);
  });
  console.log(`${passed} checks PASS`);
} finally { await db.close(); }
