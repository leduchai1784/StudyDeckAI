// Disposable PostgreSQL/WASM. Synthetic fixtures; no Cloud credentials/network.
import { readFileSync } from 'node:fs';
import { PGlite } from '../scratch/phase3-db/node_modules/@electric-sql/pglite/dist/index.js';

const db = new PGlite();
const migration = readFileSync(new URL('../supabase/migrations/20261216092443_ipa_practice_progress.sql', import.meta.url), 'utf8');
let passed = 0;
const a = '11111111-1111-4111-8111-111111111111';
const b = '22222222-2222-4222-8222-222222222222';
const id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
let op = 0;
const operation = () => `00000000-0000-4000-8000-${String(++op).padStart(12, '0')}`;
const state = { schemaVersion:1,id,categoryId:'pair',questionIds:['q1','q2'],answers:{},targetWords:{q1:'bad',q2:'bed'},cursor:0,
  startedAt:'2026-01-01T00:00:00.000Z',completedAt:null,parentId:null };
const lit = obj => `'${JSON.stringify(obj).replaceAll("'", "''")}'::jsonb`;
const call = (s,rev,key=operation()) => `select public.save_ipa_practice_attempt('${s.id}',${lit(s)},${rev},'${key}') as ack`;
async function check(name, action) { await action(); console.log('PASS',name); passed++; }
async function claims(user, extra={}) {
  await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claims',${lit({sub:user,consent:true,...extra})}::text,false)`);
}
async function rejects(sql, code) {
  try { await db.exec(sql); } catch(e) { if(e.code===code) return; throw e; }
  throw new Error('Expected SQLSTATE '+code);
}
try {
  await db.exec(`create role anon nologin; create role authenticated nologin;
    create schema auth; create table auth.users(id uuid primary key);
    insert into auth.users values('${a}'),('${b}');
    create function auth.jwt() returns jsonb language sql stable as $$ select nullif(current_setting('request.jwt.claims',true),'')::jsonb $$;
    create function auth.uid() returns uuid language sql stable as $$ select (auth.jwt()->>'sub')::uuid $$;
    grant usage on schema public,auth to authenticated,anon;
    create function public.has_current_learner_consent() returns boolean language sql stable as $$ select coalesce((auth.jwt()->>'consent')::boolean,false) $$;
    create table public.ipa_categories(id text primary key,review_status text,catalog_access text);
    create table public.ipa_questions(id text primary key,category_id text,word_a text,word_b text,target_word text,review_status text,catalog_access text);
    insert into public.ipa_categories values('pair','pending','reference'),('hidden','pending','hidden');
    insert into public.ipa_questions values('q1','pair','bad','bed','bad','pending','reference'),('q2','pair','bad','bed','bed','pending','reference');`);
  const before = JSON.stringify((await db.query('select * from public.ipa_categories order by id;')).rows);
  await check('actual_migration_applies', () => db.exec(migration));
  await claims(a);
  const firstOp = operation();
  await check('create_pending_practice_from_published_reference', async () => {
    const r = (await db.query(call(state,0,firstOp))).rows[0].ack;
    if(r.revision!==1) throw Error('revision');
  });
  await check('retry_is_idempotent', async () => {
    const r=(await db.query(call(state,0,firstOp))).rows[0].ack;
    if(r.revision!==1) throw Error('duplicate');
  });
  const answered = {...state, answers:{q1:'bad'}};
  await check('operation_reuse_rejects_changed_payload',()=>rejects(call(answered,1,firstOp),'22023'));
  await check('answer_persists_without_client_score',()=>db.exec(call(answered,1)));
  await check('answer_cannot_be_changed',()=>rejects(call({...state,answers:{q1:'bed'}},2),'22023'));
  await check('stale_device_cannot_overwrite',()=>rejects(call({...answered,cursor:1},1),'40001'));
  await check('cursor_cannot_skip_unanswered_question',()=>rejects(call({...state,cursor:1},2),'22023'));
  await check('client_score_field_rejected',()=>rejects(call({...answered,correctCount:99},2),'22023'));
  await check('forged_target_snapshot_rejected',()=>rejects(call({...answered,targetWords:{q1:'bed',q2:'bed'}},2),'22023'));
  await check('unknown_answer_rejected',()=>rejects(call({...answered,answers:{q1:'unknown'}},2),'22023'));
  await check('direct_private_progress_write_denied',()=>rejects(`update public.ipa_practice_attempts set correct_count=99`,'42501'));
  const done={...answered,cursor:1,answers:{q1:'bad',q2:'bad'},completedAt:'2026-01-01T00:02:00.000Z'};
  const doneOp=operation();
  await check('offline_batch_and_completion_derive_real_counts',async()=>{
    await db.exec(call(done,2,doneOp));
    const row=(await db.query('select correct_count,answered_count,total_count,completed from public.ipa_practice_attempts')).rows[0];
    if(JSON.stringify(row)!==JSON.stringify({correct_count:1,answered_count:2,total_count:2,completed:true})) throw Error('counts');
  });
  await check('completed_result_immutable',()=>rejects(call({...done,answers:{q1:'bad',q2:'bed'}},3),'22023'));
  const retry={...state,id:'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',questionIds:['q2'],targetWords:{q2:'bed'},parentId:id};
  await check('wrong_only_retry_is_new_attempt',()=>db.exec(call(retry,0)));
  await check('overview_returns_latest_attempt_per_category',async()=>{
    const overview=(await db.query('select public.get_ipa_practice_overview() as data')).rows[0].data;
    if(overview.length!==1 || overview[0].state.categoryId!=='pair') throw Error('overview');
  });
  await check('retry_cannot_include_correct_questions',()=>rejects(call({...state,id:'cccccccc-cccc-4ccc-8ccc-cccccccccccc',parentId:id},0),'22023'));
  await claims(b);
  await check('other_account_cannot_read_attempts',async()=>{
    if((await db.query('select * from public.ipa_practice_attempts')).rows.length) throw Error('RLS leak');
    if((await db.query('select public.get_ipa_practice_overview() as data')).rows[0].data.length) throw Error('overview leak');
  });
  await check('other_account_cannot_reference_parent',()=>rejects(call(retry,0),'22023'));
  await claims(a,{consent:false});
  await check('consent_required_for_read_and_save',async()=>{
    if((await db.query('select * from public.ipa_practice_attempts')).rows.length) throw Error('consent read');
    await rejects(call(state,0),'42501');
  });
  await claims(a,{is_anonymous:true});
  await check('anonymous_auth_rejected',()=>rejects(call(state,0),'42501'));
  await db.exec('reset role; set role anon;');
  await check('anon_cannot_execute_rpc',()=>rejects(call(state,0),'42501'));
  await claims(a);
  await check('hidden_catalog_not_promoted_to_practice',()=>rejects(call({...state,categoryId:'hidden'},0),'42501'));
  await db.exec('reset role');
  await check('source_publication_unchanged',async()=>{
    const after=JSON.stringify((await db.query('select * from public.ipa_categories order by id')).rows);
    if(before!==after) throw Error('catalog changed');
  });
  console.log(`${passed} PostgreSQL checks PASS; disposable fixtures only.`);
} finally { await db.close(); }
