-- Run only in the disposable tool/test_entry_check_sync.mjs fixture.
-- All changes below roll back; never use this synthetic auth fixture on Cloud.
-- CASE: helpers_and_initial_privileges
begin;
create function pg_temp.assert_true(value boolean, message text)
returns void language plpgsql as $$ begin
  if value is distinct from true then raise exception '%',message; end if;
end $$;
create function pg_temp.expect_error(statement text, expected_code text)
returns void language plpgsql as $$ begin
  begin execute statement;
  exception when others then
    if sqlstate = expected_code then return; end if;
    raise exception 'Unexpected SQLSTATE %, expected %',sqlstate,expected_code;
  end;
  raise exception 'Expected SQLSTATE %, statement succeeded',expected_code;
end $$;
create function pg_temp.state(form text, status text, answers jsonb default '{}', idx integer default 0)
returns jsonb language sql immutable as $$
  select jsonb_build_object('schemaVersion',1,'formId',form,'status',status,'currentIndex',idx,'answers',answers)
$$;
create function pg_temp.answers(n integer)
returns jsonb language sql immutable as $$
  select jsonb_object_agg('q' || i::text,
    (array['a','c','b','d','b','c','a','d','b','c','d','a'])[i]) from generate_series(1,n) i
$$;
select pg_temp.assert_true((select relrowsecurity from pg_class where oid='public.entry_check_states'::regclass),'RLS disabled');
select pg_temp.assert_true(has_table_privilege('authenticated','public.entry_check_states','SELECT'),'Owner SELECT missing');
select pg_temp.assert_true(not has_table_privilege('authenticated','public.entry_check_states','INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),'Direct writes granted');
select pg_temp.assert_true(not has_table_privilege('anon','public.entry_check_states','SELECT'),'Anonymous SELECT granted');
select pg_temp.assert_true(not has_function_privilege('anon','public.get_entry_check_state()','EXECUTE'),'Anonymous get granted');
select pg_temp.assert_true(not has_function_privilege('anon','public.save_entry_check_state(jsonb,bigint,uuid)','EXECUTE'),'Anonymous save granted');
select pg_temp.assert_true(not has_function_privilege('authenticated','entry_check_private.valid_state(jsonb)','EXECUTE'),'Validator exposed');
select pg_temp.assert_true(not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where (n.nspname='entry_check_private' or (n.nspname='public' and p.proname in ('get_entry_check_state','save_entry_check_state')))
    and (p.proconfig is null or not 'search_path=""'=any(p.proconfig))),'Unsafe search_path');

-- CASE: owner_a_insert_idempotency_and_cas
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-000000000001","role":"authenticated","is_anonymous":false}',true);
select pg_temp.assert_true(public.get_entry_check_state() is null,'Missing state not null');
do $$ declare first jsonb; duplicate jsonb; changed jsonb; begin
  first := public.save_entry_check_state(pg_temp.state(null,'invited'),0,'aaaaaaaa-aaaa-4aaa-8aaa-000000000001');
  perform pg_temp.assert_true(first->>'revision'='1' and first->'result'='null'::jsonb,'Insert envelope invalid');
  duplicate := public.save_entry_check_state(pg_temp.state(null,'invited'),0,'aaaaaaaa-aaaa-4aaa-8aaa-000000000001');
  perform pg_temp.assert_true(first=duplicate,'Dedup changed envelope');
  changed := public.save_entry_check_state(pg_temp.state('entry_check_10_v1','inProgress','{"q1":"a"}',3),1,'aaaaaaaa-aaaa-4aaa-8aaa-000000000002');
  perform pg_temp.assert_true(changed->>'revision'='2' and changed->'state'->>'currentIndex'='3','CAS update invalid');
  perform pg_temp.assert_true(public.get_entry_check_state()=changed,'Get differs from save');
end $$;
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state('entry_check_10_v1','inProgress'),1,'aaaaaaaa-aaaa-4aaa-8aaa-000000000003')$q$,'PT409');
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state('entry_check_10_v1','inProgress'),2,'aaaaaaaa-aaaa-4aaa-8aaa-000000000002')$q$,'PT409');
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state('entry_check_12_v1','inProgress'),2,'aaaaaaaa-aaaa-4aaa-8aaa-000000000003')$q$,'PT409');
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state(null,'deferred'),2,'aaaaaaaa-aaaa-4aaa-8aaa-000000000003')$q$,'PT409');

-- CASE: two_owner_isolation_and_direct_write_denial
select pg_temp.assert_true((select count(*)=1 from public.entry_check_states),'A cannot read own state');
select pg_temp.expect_error($q$insert into public.entry_check_states(user_id,revision,operation_id,state)
  values(auth.uid(),1,'aaaaaaaa-aaaa-4aaa-8aaa-000000000009',pg_temp.state(null,'invited'))$q$,'42501');
select pg_temp.expect_error($q$update public.entry_check_states set revision=999$q$,'42501');
select pg_temp.expect_error($q$delete from public.entry_check_states$q$,'42501');
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-000000000002","role":"authenticated"}',true);
select pg_temp.assert_true(public.get_entry_check_state() is null,'B saw A RPC state');
select pg_temp.assert_true((select count(*)=0 from public.entry_check_states),'B saw A SELECT state');
select public.save_entry_check_state(pg_temp.state(null,'deferred'),0,'aaaaaaaa-aaaa-4aaa-8aaa-000000000001');
select pg_temp.assert_true((select count(*)=1 and bool_and(user_id=auth.uid()) from public.entry_check_states),'B own SELECT invalid');
select pg_temp.assert_true(public.get_entry_check_state()->'result'='null'::jsonb,'Deferred stored zero score');
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state(null,'deferred'),null,'aaaaaaaa-aaaa-4aaa-8aaa-000000000002')$q$,'22023');

-- CASE: ten_completed_scores_and_terminal_immutability
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-000000000001","role":"authenticated"}',true);
do $$ declare saved jsonb; retry jsonb; body jsonb; begin
  body := pg_temp.state('entry_check_10_v1','completed',pg_temp.answers(10)||'{"q6":"a"}',9);
  saved := public.save_entry_check_state(body,2,'aaaaaaaa-aaaa-4aaa-8aaa-000000000003');
  perform pg_temp.assert_true(saved->>'revision'='3','Completed revision invalid');
  perform pg_temp.assert_true(saved->'result'->>'correct'='9' and saved->'result'->>'total'='10','10Q score invalid');
  perform pg_temp.assert_true(saved->'result'->'sections'='{"vocabulary":{"correct":4,"total":4},"grammar":{"correct":3,"total":4},"reading":{"correct":2,"total":2}}','Sections incorrect');
  perform pg_temp.assert_true(saved->'result'->'missedTopics'='["past_simple"]','q6 topic incorrect');
  retry := public.save_entry_check_state(body,0,'aaaaaaaa-aaaa-4aaa-8aaa-000000000003');
  perform pg_temp.assert_true(saved=retry,'Completed same-op retry changed');
end $$;
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state('entry_check_10_v1','completed',pg_temp.answers(10),9),3,'aaaaaaaa-aaaa-4aaa-8aaa-000000000003')$q$,'PT409');
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state('entry_check_10_v1','completed',pg_temp.answers(10)||'{"q6":"a"}',9),3,'aaaaaaaa-aaaa-4aaa-8aaa-000000000004')$q$,'PT409');
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state('entry_check_10_v1','deferred'),3,'aaaaaaaa-aaaa-4aaa-8aaa-000000000004')$q$,'PT409');

-- CASE: twelve_completed_and_unanswered_sections
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-000000000002","role":"authenticated"}',true);
do $$ declare saved jsonb; begin
  saved := public.save_entry_check_state(pg_temp.state('entry_check_12_v1','completed',pg_temp.answers(12),11),1,'bbbbbbbb-bbbb-4bbb-8bbb-000000000001');
  perform pg_temp.assert_true(saved->'result'->>'correct'='12' and saved->'result'->>'total'='12','12Q score invalid');
  perform pg_temp.assert_true(saved->'result'->'sections'->'listening'='{"correct":2,"total":2}','Listening score invalid');
  perform pg_temp.assert_true(saved->'result'->'missedTopics'='[]','All-correct topics invalid');
end $$;

-- CASE: malformed_state_and_parameter_rejection
do $$ declare bad jsonb; begin
  for bad in select value from jsonb_array_elements(jsonb_build_array(
    null,'null'::jsonb,'[]'::jsonb,'{}'::jsonb,
    pg_temp.state(null,'invited')||'{"user_id":"11111111-1111-4111-8111-000000000001"}',
    pg_temp.state(null,'invited')||'{"result":{"correct":999}}',
    pg_temp.state(null,'invited')||'{"schemaVersion":2}',
    pg_temp.state(null,'invited')||'{"status":"unknown"}',
    pg_temp.state(null,'invited')-'formId',
    pg_temp.state('future_form','inProgress'),
    pg_temp.state('entry_check_10_v1','invited'),
    pg_temp.state(null,'inProgress'),
    pg_temp.state('entry_check_10_v1','completed','{}'),
    pg_temp.state('entry_check_10_v1','inProgress','{"q11":"a"}'),
    pg_temp.state('entry_check_12_v1','inProgress','{"q13":"a"}'),
    pg_temp.state('entry_check_12_v1','inProgress','{"q0":"a"}'),
    pg_temp.state('entry_check_10_v1','inProgress','{"q1":"z"}'),
    pg_temp.state('entry_check_10_v1','inProgress','{"q1":1}'),
    pg_temp.state('entry_check_10_v1','inProgress','{}',10),
    pg_temp.state('entry_check_12_v1','inProgress','{}',12),
    pg_temp.state('entry_check_10_v1','inProgress','{}',-1),
    pg_temp.state(null,'deferred','{"q1":"a"}'),
    pg_temp.state(null,'invited')||'{"currentIndex":0.5}',
    pg_temp.state(null,'invited')||'{"currentIndex":1000000000000000000000}',
    pg_temp.state(null,'invited')||'{"answers":null}',
    pg_temp.state(null,'invited')||'{"formId":false}'
  )) loop
    perform pg_temp.expect_error(format('select public.save_entry_check_state(%L::jsonb,0,%L::uuid)',bad::text,'cccccccc-cccc-4ccc-8ccc-000000000001'),'22023');
  end loop;
end $$;
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state(null,'invited'),-1,'cccccccc-cccc-4ccc-8ccc-000000000001')$q$,'22023');
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state(null,'invited'),0,null)$q$,'22023');

-- CASE: no_consent_and_incomplete_profile_denied
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-000000000003","role":"authenticated"}',true);
select pg_temp.expect_error('select public.get_entry_check_state()','42501');
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state(null,'invited'),0,'cccccccc-cccc-4ccc-8ccc-000000000001')$q$,'42501');
select pg_temp.assert_true((select count(*)=0 from public.entry_check_states),'No-consent SELECT leaked');
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-000000000004","role":"authenticated"}',true);
select pg_temp.expect_error('select public.get_entry_check_state()','42501');
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state(null,'invited'),0,'cccccccc-cccc-4ccc-8ccc-000000000001')$q$,'42501');

-- CASE: revoked_consent_denies_existing_state
reset role;
update public.learner_onboarding set terms_accepted_at=null where user_id='11111111-1111-4111-8111-000000000001';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-000000000001","role":"authenticated"}',true);
select pg_temp.expect_error('select public.get_entry_check_state()','42501');
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state('entry_check_10_v1','completed',pg_temp.answers(10)||'{"q6":"a"}',9),0,'aaaaaaaa-aaaa-4aaa-8aaa-000000000003')$q$,'42501');
select pg_temp.assert_true((select count(*)=0 from public.entry_check_states),'Revoked SELECT leaked');

-- CASE: anonymous_jwt_missing_identity_and_anon_role_denied
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-000000000002","role":"authenticated","is_anonymous":true}',true);
select pg_temp.expect_error('select public.get_entry_check_state()','42501');
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state(null,'invited'),0,'cccccccc-cccc-4ccc-8ccc-000000000001')$q$,'42501');
select pg_temp.assert_true((select count(*)=0 from public.entry_check_states),'JWT-anonymous SELECT leaked');
select set_config('request.jwt.claims','{"role":"authenticated"}',true);
select pg_temp.expect_error('select public.get_entry_check_state()','42501');
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-000000000002","role":"anon"}',true);
select pg_temp.expect_error('select public.get_entry_check_state()','42501');
set local role anon;
select pg_temp.expect_error('select public.get_entry_check_state()','42501');
select pg_temp.expect_error($q$select public.save_entry_check_state('{}',0,'cccccccc-cccc-4ccc-8ccc-000000000001')$q$,'42501');
select pg_temp.expect_error('select * from public.entry_check_states','42501');

-- CASE: new_owner_stale_insert_and_deferred_draft_resume
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-000000000005","role":"authenticated"}',true);
select pg_temp.expect_error($q$select public.save_entry_check_state(pg_temp.state(null,'invited'),1,'dddddddd-dddd-4ddd-8ddd-000000000001')$q$,'PT409');
select public.save_entry_check_state(pg_temp.state('entry_check_12_v1','inProgress','{"q6":"a"}',5),0,'dddddddd-dddd-4ddd-8ddd-000000000001');
select public.save_entry_check_state(pg_temp.state('entry_check_12_v1','deferred','{"q6":"a"}',2),1,'dddddddd-dddd-4ddd-8ddd-000000000002');
select pg_temp.assert_true(public.get_entry_check_state()->'result'='null'::jsonb,'Deferred draft got a score');
select public.save_entry_check_state(pg_temp.state('entry_check_12_v1','inProgress','{"q6":"a"}',2),2,'dddddddd-dddd-4ddd-8ddd-000000000003');
select pg_temp.assert_true(public.get_entry_check_state()->'state'->'answers'='{"q6":"a"}','Resume answers lost');

-- CASE: completed_all_answered_zero_is_real_and_topics_deduplicate
do $$ declare saved jsonb; begin
  saved := public.save_entry_check_state(pg_temp.state('entry_check_12_v1','completed',
    '{"q1":"b","q2":"a","q3":"a","q4":"a","q5":"a","q6":"a","q7":"b","q8":"a","q9":"a","q10":"a","q11":"a","q12":"b"}',11),
    3,'dddddddd-dddd-4ddd-8ddd-000000000004');
  perform pg_temp.assert_true(saved->'result'->>'correct'='0' and saved->'result'->>'total'='12','Real zero-score completion invalid');
  perform pg_temp.assert_true(jsonb_array_length(saved->'result'->'missedTopics')=10,'Shared wrong topics duplicated');
  perform pg_temp.assert_true(saved->'result'->'missedTopics' ? 'past_simple','Past-simple topic absent');
  perform pg_temp.assert_true(saved->'result'->'sections'->'listening'='{"correct":0,"total":2}','Real listening zero invalid');
end $$;

-- CASE: final_rows_derived_results_and_fixture_rollback
reset role;
select pg_temp.assert_true((select count(*)=3 from public.entry_check_states),'Unexpected owner rows');
select pg_temp.assert_true((select count(*)=3 from public.entry_check_states where state->>'status'='completed' and result is not null),'Completed results missing');
select pg_temp.assert_true((select bool_and(placement_result is null) from public.learner_onboarding),'Legacy placement result changed');
rollback;
