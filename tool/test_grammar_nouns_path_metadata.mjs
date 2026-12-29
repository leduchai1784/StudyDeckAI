// Isolated synthetic continuation of the real exact Nouns scorer contract.
// No network, production DB, learner data, answer logging or provider calls.
import assert from 'node:assert/strict';
import fs from 'node:fs';

export async function exerciseNounsPathMetadata({
  exec, query, one, as, check, deny, userA, userB, releases,
  begin, submit, attempt, correct, enable,
}) {
  const r = releases[0];
  const a = '20000000-0000-4000-8000-000000000001';
  const b = '20000000-0000-4000-8000-000000000002';
  const expired = '20000000-0000-4000-8000-000000000003';
  const missing = '20000000-0000-4000-8000-000000000004';
  const metadata = (section, id = null) => one(
    'select public.get_grammar_nouns_path_metadata($1,$2) v',[section,id]);
  const session = (id) => query(
    "select set_config('request.jwt.claim.session_id',$1,false)",[id??'']);
  const asSession = (who,sid,fn) => as('authenticated',who,async()=>{
    await session(sid);
    try { return await fn(); } finally { await session(null); }
  });
  const exactKeys = (row,keys) =>
    assert.deepEqual(Object.keys(row).sort(),keys.sort());
  const anchorKeys = ['section_id','release_sha','question_count','checked_at'];
  const receiptKeys = [...anchorKeys,'attempt_id','submitted_at','score'];

  await check('path metadata requires active session relation, inert installation',
    async()=>{
      const pending = fs.readFileSync(
        'tool/grammar_scoring_drafts/grammar_nouns_path_metadata_v1.sql.pending','utf8');
      // Existing scorer fixture deliberately lacked auth.sessions. Before
      // installation, assert fail closed and rollback the aborted transaction.
      await deny(()=>exec(pending));
      await exec('rollback');
      await exec(`create table auth.sessions(id uuid primary key,user_id uuid
        references auth.users(id),not_after timestamptz);
        create or replace function auth.jwt() returns jsonb language sql stable as
        $$select jsonb_build_object('role',current_setting('request.jwt.claim.role',true),
          'is_anonymous',coalesce(nullif(current_setting('request.jwt.claim.is_anonymous',true),''),'false'),
          'session_id',nullif(current_setting('request.jwt.claim.session_id',true),''))$$;`);
      await query('insert into auth.sessions values($1,$2,null),($3,$4,null),($5,$2,now()-interval \'1 day\')',
        [a,userA,b,userB,expired]);
      const before = await one(`select jsonb_build_array(
        (select count(*) from studydeck_private.grammar_nouns_attempt),
        (select count(*) from studydeck_private.grammar_nouns_release where enabled),
        (select count(*) from studydeck_private.grammar_nouns_audience)) v`);
      await exec(pending);
      const after = await one(`select jsonb_build_array(
        (select count(*) from studydeck_private.grammar_nouns_attempt),
        (select count(*) from studydeck_private.grammar_nouns_release where enabled),
        (select count(*) from studydeck_private.grammar_nouns_audience)) v`);
      assert.deepEqual(after,before);
      await as('anon',null,()=>deny(()=>metadata(r.section_id)));
      await asSession(userA,a,()=>deny(()=>one(
        'select count(*) v from studydeck_private.grammar_nouns_attempt')));
    });
  let anchor;
  await check('exact current release anchor contains only section, hash, count, server time',
    async()=>{
      anchor = await asSession(userA,a,()=>metadata(r.section_id));
      exactKeys(anchor,anchorKeys);
      assert.equal(anchor.section_id,r.section_id);
      assert.equal(anchor.release_sha,r.release_sha);
      assert.equal(anchor.question_count,r.question_count);
      assert.ok(Number.isFinite(Date.parse(anchor.checked_at)));
      await asSession(userA,a,()=>deny(()=>metadata('not-a-real-section')));
    });
  await check('old immutable submitted_at cannot advance a newly anchored path',
    async()=>{
      const old = await asSession(userA,a,()=>metadata(r.section_id,attempt.attempt_id));
      exactKeys(old,receiptKeys);
      assert.equal(old.score,49);
      assert.equal(old.release_sha,anchor.release_sha);
      assert.equal(old.attempt_id,attempt.attempt_id);
      assert.ok(Date.parse(old.submitted_at)<=Date.parse(anchor.checked_at));
      await asSession(userA,a,()=>submit(attempt.attempt_id,correct));
      const replay = await asSession(userA,a,()=>metadata(r.section_id,attempt.attempt_id));
      assert.equal(replay.submitted_at,old.submitted_at);
      assert.equal(replay.score,old.score);
    });
  let fresh;
  await check('pre-submit attempt denied, fresh completion metadata later than anchor',
    async()=>{
      await new Promise(resolve=>setTimeout(resolve,25));
      fresh = await asSession(userA,a,()=>begin(r,201));
      await asSession(userA,a,()=>deny(()=>metadata(r.section_id,fresh.attempt_id)));
      await asSession(userA,a,()=>submit(fresh.attempt_id,correct));
      const result = await asSession(userA,a,()=>metadata(r.section_id,fresh.attempt_id));
      exactKeys(result,receiptKeys);
      assert.equal(result.score,r.question_count);
      assert.ok(Date.parse(result.submitted_at)>Date.parse(anchor.checked_at));
      assert.equal(result.release_sha,anchor.release_sha);
      await asSession(userA,a,()=>deny(()=>metadata(releases[1].section_id,fresh.attempt_id)));
    });
  await check('foreign owner and invalid session claims deny even public source',
    async()=>{
      await asSession(userB,b,()=>deny(()=>metadata(r.section_id,fresh.attempt_id)));
      for (const sid of [null,b,missing,expired,'invalid']){
        await asSession(userA,sid,()=>deny(()=>metadata(r.section_id,fresh.attempt_id)));
      }
      await asSession(userA,a,async()=>{
        await query("select set_config('request.jwt.claim.is_anonymous','true',false)");
        try { await deny(()=>metadata(r.section_id)); }
        finally { await query("select set_config('request.jwt.claim.is_anonymous','false',false)"); }
      });
    });
  await check('session deletion and consent revocation fail closed',
    async()=>{
      await query('delete from auth.sessions where id=$1',[a]);
      await asSession(userA,a,()=>deny(()=>metadata(r.section_id,fresh.attempt_id)));
      await query('insert into auth.sessions values($1,$2,null)',[a,userA]);
      await query('update auth.users set consent=false where id=$1',[userA]);
      await asSession(userA,a,()=>deny(()=>metadata(r.section_id)));
      await query('update auth.users set consent=true where id=$1',[userA]);
    });
  await check('release disable and audience restriction deny same known receipt',
    async()=>{
      await enable(r,false,false);
      await asSession(userA,a,()=>deny(()=>metadata(r.section_id,fresh.attempt_id)));
      await enable(r,true,false);
      await asSession(userB,b,()=>deny(()=>metadata(r.section_id)));
      await enable(r,true,true);
      const current = await asSession(userA,a,()=>metadata(r.section_id,fresh.attempt_id));
      assert.equal(current.score,r.question_count);
    });
  await check('source drift blocks metadata without changing score',
    async()=>{
      const saved = await one('select content v from public.lessons where id=\'cada0826-3698-4f96-8490-7088c89beb5d\'');
      await exec("update public.lessons set content=(content::jsonb||'{\"path_test_drift\":true}'::jsonb)::text where id='cada0826-3698-4f96-8490-7088c89beb5d'");
      await asSession(userA,a,()=>deny(()=>metadata(r.section_id,fresh.attempt_id)));
      await query("update public.lessons set content=$1 where id='cada0826-3698-4f96-8490-7088c89beb5d'",[saved]);
      const current = await asSession(userA,a,()=>metadata(r.section_id,fresh.attempt_id));
      assert.equal(current.score,r.question_count);
    });
  await check('attempt release/count tamper denies otherwise valid same-owner receipt',
    async()=>{
      await query('update studydeck_private.grammar_nouns_attempt set release_sha=$2 where id=$1',
        [fresh.attempt_id,'f'.repeat(64)]);
      await asSession(userA,a,()=>deny(()=>metadata(r.section_id,fresh.attempt_id)));
      await query('update studydeck_private.grammar_nouns_attempt set release_sha=$2,question_count=$3 where id=$1',
        [fresh.attempt_id,r.release_sha,r.question_count+1]);
      await asSession(userA,a,()=>deny(()=>metadata(r.section_id,fresh.attempt_id)));
      await query('update studydeck_private.grammar_nouns_attempt set question_count=$2 where id=$1',
        [fresh.attempt_id,r.question_count]);
      const current = await asSession(userA,a,()=>metadata(r.section_id,fresh.attempt_id));
      assert.equal(current.release_sha,r.release_sha);
      assert.equal(current.question_count,r.question_count);
      assert.equal(current.score,r.question_count);
    });
}
