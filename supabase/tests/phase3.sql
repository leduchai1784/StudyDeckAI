-- Disposable database ONLY. Auth/role fixtures are not OAuth or live JWT tests.
begin;
create function pg_temp.assert_ok(ok boolean, label text) returns void
language plpgsql as $$ begin
  if ok is distinct from true then raise exception 'Assertion failed: %', label; end if;
end $$;
create function pg_temp.expect_error(statement text, expected_state text) returns void
language plpgsql as $$
begin
  begin
    execute statement;
  exception when others then
    if sqlstate = expected_state then return; end if;
    raise;
  end;
  raise exception 'Expected SQLSTATE %, statement unexpectedly succeeded', expected_state;
end $$;

select pg_temp.assert_ok((select full_name = 'Retained name' from public.users
  where id='11111111-1111-4111-8111-111111111111'), 'legacy profile preserved');
select pg_temp.assert_ok((select legacy_learning and responses is null and placement_result is null
  from public.learner_onboarding where user_id='11111111-1111-4111-8111-111111111111'), 'legacy activity preserved without fabricated answers');
select pg_temp.assert_ok((select count(*)=1 from public.learning_logs
  where user_id='11111111-1111-4111-8111-111111111111'), 'legacy activity retained');

-- Confirm every private table is denied to anonymous clients.
set local role anon;
do $$ declare t text; begin
  foreach t in array array['users','learner_onboarding','decks','flashcards',
    'documents','document_chunks','learning_logs','recommendations',
    'writing_submissions','quiz_results','quiz_answers','listening_results',
    'dictation_submissions','reading_results','speaking_practice_records'] loop
    perform pg_temp.expect_error(format('select * from public.%I',t),'42501');
  end loop;
  perform pg_temp.expect_error('select public.sync_learner_profile()','42501');
  perform pg_temp.expect_error('select public.has_current_learner_consent()','42501');
  foreach t in array array['courses','lessons','vocabulary','quizzes','questions','eduwords',
    'listening_tests','listening_sections','listening_questions','dictation_exercises',
    'dictation_sentences','ipa_categories','ipa_questions','reading_tests',
    'reading_passages','reading_questions','speaking_topics','speaking_questions'] loop
    execute format('select pg_temp.assert_ok(count(*)=0,%L) from public.%I',t||' pending hidden',t);
  end loop;
end $$;
reset role;

-- Fixtures only: explicitly approve disposable demo rows, never production data.
do $$ declare t text; begin
  foreach t in array array['courses','lessons','vocabulary','quizzes','questions','eduwords',
    'listening_tests','listening_sections','listening_questions','dictation_exercises',
    'dictation_sentences','ipa_categories','ipa_questions','reading_tests',
    'reading_passages','reading_questions','speaking_topics','speaking_questions'] loop
    execute format('update public.%I set review_status=''approved''',t);
  end loop;
end $$;
set local role anon;
do $$ declare t text; begin
  foreach t in array array['courses','lessons','vocabulary','quizzes','questions','eduwords',
    'listening_tests','listening_sections','listening_questions','dictation_exercises',
    'dictation_sentences','ipa_categories','ipa_questions','reading_tests',
    'reading_passages','reading_questions','speaking_topics','speaking_questions'] loop
    execute format('select pg_temp.assert_ok(count(*)>0,%L) from public.%I',t||' approved readable',t);
    perform pg_temp.expect_error(format('update public.%I set review_status=''approved''',t),'42501');
  end loop;
end $$;
reset role;
update public.courses set review_status='pending';
set local role anon;
select pg_temp.assert_ok((select count(*)=0 from public.lessons), 'pending parent hides child');
select pg_temp.assert_ok((select count(*)=0 from public.questions), 'pending ancestor hides quiz questions');
reset role;
update public.courses set review_status='approved';

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","email":"two@example.test"}',true);
do $$ declare t text; n integer; begin
  foreach t in array array['learner_onboarding','decks','documents','learning_logs',
    'recommendations','writing_submissions','quiz_results','listening_results',
    'dictation_submissions','reading_results','speaking_practice_records'] loop
    execute format('select count(*) from public.%I where user_id=auth.uid()',t) into n;
    perform pg_temp.assert_ok(n>=1,t||' owner can read');
    execute format('select count(*) from public.%I where user_id<>auth.uid()',t) into n;
    perform pg_temp.assert_ok(n=0,t||' cross user read denied');
  end loop;
  foreach t in array array['users','flashcards','quiz_answers','document_chunks'] loop
    execute format('select count(*) from public.%I',t) into n;
    perform pg_temp.assert_ok(n=1,t||' indirect ownership read');
  end loop;
  foreach t in array array['decks','learning_logs','listening_results','dictation_submissions','reading_results','documents'] loop
    perform pg_temp.expect_error(format(
      'insert into public.%1$I select (jsonb_populate_record(null::public.%1$I,to_jsonb(d)||jsonb_build_object(''id'',gen_random_uuid(),''user_id'',''33333333-3333-4333-8333-333333333333''))).* from public.%1$I d limit 1',t),'42501');
  end loop;
  perform pg_temp.expect_error('update public.users set role=''Administrator''','42501');
  perform pg_temp.expect_error('update public.users set id=''33333333-3333-4333-8333-333333333333''','42501');
  perform pg_temp.expect_error('update public.decks set user_id=''33333333-3333-4333-8333-333333333333''','42501');
  perform pg_temp.expect_error('update public.flashcards set deck_id=md5(''33333333-3333-4333-8333-333333333333:demo-deck'')::uuid','42501');
  perform pg_temp.expect_error('delete from public.learner_onboarding','42501');
  perform pg_temp.expect_error('insert into public.writing_submissions(user_id,content) values(auth.uid(),''Forged score'')','42501');
  perform pg_temp.expect_error('update public.learner_onboarding set study_minutes=30','42501');
  update public.decks set name='Forbidden edit' where user_id='33333333-3333-4333-8333-333333333333';
  perform pg_temp.assert_ok(not found,'cross user update affects zero rows');
  delete from public.decks where user_id='33333333-3333-4333-8333-333333333333';
  perform pg_temp.assert_ok(not found,'cross user delete affects zero rows');
end $$;

-- Idempotent transaction, strict input validation, immutable draft identity.
select public.complete_learner_onboarding('22222222-2222-4222-8222-222222222222','phase3-draft',
  '{"goal":"Work","level":"Self assessed","time":"15 phút/ngày","referral":"Friend"}',15);
select public.complete_learner_onboarding('22222222-2222-4222-8222-222222222222','phase3-draft',
  '{"goal":"Work","level":"Self assessed","time":"15 phút/ngày","referral":"Friend"}',15);
select pg_temp.expect_error($q$select public.complete_learner_onboarding('22222222-2222-4222-8222-222222222222','phase3-draft',
  '{"goal":"Different payload","level":"Self assessed","time":"15 phút/ngày","referral":"Friend"}',15)$q$,'22023');
select pg_temp.expect_error($q$select public.complete_learner_onboarding('33333333-3333-4333-8333-333333333333','forged','{}',15)$q$,'42501');
select pg_temp.expect_error($q$select public.complete_learner_onboarding('22222222-2222-4222-8222-222222222222','bad','{}',15)$q$,'22023');
select pg_temp.assert_ok((select learning_goal='Work' and self_assessed_level='Self assessed'
  and target_ielts_band is null and target_cefr_level is null and placement_result is null
  from public.learner_onboarding), 'survey does not fabricate target or placement');
reset role;

select pg_temp.expect_error($q$update public.learner_onboarding set study_minutes=14 where user_id='22222222-2222-4222-8222-222222222222'$q$,'23514');
select pg_temp.expect_error($q$update public.learner_onboarding set responses=null where user_id='22222222-2222-4222-8222-222222222222'$q$,'23514');
select pg_temp.expect_error($q$update public.learner_onboarding set target_ielts_band=6.7 where user_id='22222222-2222-4222-8222-222222222222'$q$,'23514');
select pg_temp.expect_error($q$update public.learner_onboarding set target_cefr_level='Z9' where user_id='22222222-2222-4222-8222-222222222222'$q$,'23514');
select pg_temp.expect_error($q$update public.learner_onboarding set preferred_skills=array['admin'] where user_id='22222222-2222-4222-8222-222222222222'$q$,'23514');
select pg_temp.expect_error($q$insert into public.learner_onboarding(user_id) values('22222222-2222-4222-8222-222222222222')$q$,'23505');
select pg_temp.expect_error($q$insert into public.learner_onboarding(user_id) values('99999999-9999-4999-8999-999999999999')$q$,'23503');

-- User-editable auth metadata must never elevate database privileges.
update auth.users set raw_user_meta_data='{"full_name":"Updated name","role":"Administrator"}'
  where id='22222222-2222-4222-8222-222222222222';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","email":"two@example.test","user_metadata":{"role":"Administrator"}}',true);
select public.sync_learner_profile();
select public.sync_learner_profile();
select pg_temp.assert_ok((select count(*)=1 from public.users),'profile sync no duplicates');
select pg_temp.assert_ok((select full_name='Updated name' and role='Learner' and last_login_at is null from public.users),'profile edit cannot elevate role or invent a new login');
select pg_temp.assert_ok((select responses->>'goal'='Work' from public.learner_onboarding),'profile sync preserves learner answers');
select set_config('request.jwt.claims','{"sub":"33333333-3333-4333-8333-333333333333","email":"three@example.test"}',true);
select pg_temp.assert_ok((select full_name='StudyDeck Demo' from public.users),'other account profile unchanged');
select pg_temp.assert_ok((select onboarding_completed_at is null from public.learner_onboarding),'other onboarding unchanged');
do $$ declare t text; n integer; begin
  foreach t in array array['decks','documents','learning_logs','recommendations',
    'writing_submissions','quiz_results','listening_results','dictation_submissions',
    'reading_results','speaking_practice_records'] loop
    execute format('select count(*) from public.%I where user_id=auth.uid()',t) into n;
    perform pg_temp.assert_ok(n=1,t||' B reads own fixture');
    execute format('select count(*) from public.%I where user_id<>auth.uid()',t) into n;
    perform pg_temp.assert_ok(n=0,t||' B cannot read A');
  end loop;
end $$;
reset role;
-- A failed upsert must not overwrite an existing profile.
update public.users set email='collision@example.test'
  where id='33333333-3333-4333-8333-333333333333';
update auth.users set email='collision@example.test'
  where id='22222222-2222-4222-8222-222222222222';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","email":"collision@example.test"}',true);
select pg_temp.expect_error('select public.sync_learner_profile()','23505');
select pg_temp.assert_ok((select email='two@example.test' and full_name='Updated name' from public.users),'failed profile transaction preserves prior data');
rollback;
