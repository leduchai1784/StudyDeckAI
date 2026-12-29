begin;
insert into auth.users(id,email) values
 ('c1000000-0000-4000-8000-000000000001','selector-one@example.test'),
 ('c1000000-0000-4000-8000-000000000002','selector-two@example.test');
insert into auth.sessions(id,user_id) values
 ('c2000000-0000-4000-8000-000000000001','c1000000-0000-4000-8000-000000000001'),
 ('c2000000-0000-4000-8000-000000000002','c1000000-0000-4000-8000-000000000002'),
 ('c2000000-0000-4000-8000-000000000003','c1000000-0000-4000-8000-000000000001');
do $$ begin
 if exists(select 1 from studydeck_selector.gate where enabled) or exists(select 1 from studydeck_selector.consent)
  or exists(select 1 from studydeck_selector.ticket)
  or has_table_privilege('authenticated','studydeck_selector.ticket','select,insert,update,delete')
  or has_table_privilege('authenticated','studydeck_selector.gate','select,insert,update,delete')
  or has_table_privilege('authenticated','studydeck_selector.consent','select,insert,update,delete')
  or has_function_privilege('anon','public.learning_action_selector_control_v1(text,jsonb)','execute')
  then raise exception 'inert no broad ACL'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"c1000000-0000-4000-8000-000000000001","session_id":"c2000000-0000-4000-8000-000000000001","role":"authenticated","email":"selector-one@example.test","is_anonymous":false}',true);
select public.accept_learner_consent('c1000000-0000-4000-8000-000000000001',1,1,'over16_or_guardian_consent');
do $$ begin
 if public.learning_action_selector_control_v1('availability','{}') is distinct from '{"available":false,"consent":false}'::jsonb
  or public.learning_action_selector_control_v1('consent','{"allowed":true,"policy_version":"learning-selector-v1"}') is not null
  then raise exception 'default off failed'; end if;
end $$;
reset role;
update studydeck_selector.gate set enabled=true,pilot_user_id='c1000000-0000-4000-8000-000000000001',
 issued_at=clock_timestamp()-interval '1 minute',expires_at=clock_timestamp()+interval '10 minutes' where singleton;
set local role authenticated;
do $$ declare
 req jsonb:='{"request_id":"c3000000-0000-4000-8000-000000000001","purpose":"recommendation"}';
 second jsonb:='{"request_id":"c3000000-0000-4000-8000-000000000002","purpose":"agent"}';
 begin
 if public.learning_action_selector_control_v1('availability','{}') is distinct from '{"available":true,"consent":false}'::jsonb
  or public.learning_action_selector_control_v1('reserve',req) is not null
  or public.learning_action_selector_control_v1('consent','{"allowed":true,"policy_version":"wrong"}') is not null
  then raise exception 'missing consent admitted'; end if;
 if public.learning_action_selector_control_v1('consent','{"allowed":true,"policy_version":"learning-selector-v1"}') is distinct from '{"consent":true,"policy_version":"learning-selector-v1"}'::jsonb
  or public.learning_action_selector_control_v1('reserve',req) is distinct from '{"reserved":true}'::jsonb
  or public.learning_action_selector_control_v1('reserve',req) is not null
  or public.learning_action_selector_control_v1('reserve',req||'{"history":"secret"}'::jsonb) is not null
  or public.learning_action_selector_control_v1('settle',req) is distinct from '{"settled":true}'::jsonb
  or public.learning_action_selector_control_v1('settle',req) is not null
  or public.learning_action_selector_control_v1('reserve',second) is distinct from '{"reserved":true}'::jsonb
  then raise exception 'reserve/replay/settlement failed'; end if;
 if public.learning_action_selector_control_v1('consent','{"allowed":false,"policy_version":"learning-selector-v1"}') is distinct from '{"consent":false,"policy_version":"learning-selector-v1"}'::jsonb
  or public.learning_action_selector_control_v1('settle',second) is not null
  or public.learning_action_selector_control_v1('consent','{"allowed":true,"policy_version":"learning-selector-v1"}') is distinct from '{"consent":true,"policy_version":"learning-selector-v1"}'::jsonb
  or public.learning_action_selector_control_v1('settle',second) is not null
  then raise exception 'epoch revocation failed'; end if;
end $$;
select set_config('request.jwt.claims','{"sub":"c1000000-0000-4000-8000-000000000002","session_id":"c2000000-0000-4000-8000-000000000002","role":"authenticated","email":"selector-two@example.test","is_anonymous":false}',true);
select public.accept_learner_consent('c1000000-0000-4000-8000-000000000002',1,1,'over16_or_guardian_consent');
do $$ begin
 if public.learning_action_selector_control_v1('availability','{}') is distinct from '{"available":false,"consent":false}'::jsonb
  or public.learning_action_selector_control_v1('consent','{"allowed":true,"policy_version":"learning-selector-v1"}') is not null then raise exception 'other account admitted'; end if;
end $$;
select set_config('request.jwt.claims','{"sub":"c1000000-0000-4000-8000-000000000001","session_id":"c2000000-0000-4000-8000-000000000003","role":"authenticated","is_anonymous":false}',true);
do $$ begin
 if public.learning_action_selector_control_v1('availability','{}') is distinct from '{"available":true,"consent":false}'::jsonb then raise exception 'cross-session consent leaked'; end if;
 if public.learning_action_selector_control_v1('consent','{"allowed":true,"policy_version":"learning-selector-v1"}') is distinct from '{"consent":true,"policy_version":"learning-selector-v1"}'::jsonb
  or public.learning_action_selector_control_v1('reserve','{"request_id":"c3000000-0000-4000-8000-000000000003","purpose":"recommendation"}') is not null
  then raise exception 'new session circumvented two-attempt pilot cap'; end if;
end $$;
select set_config('request.jwt.claims','{"sub":"c1000000-0000-4000-8000-000000000001","session_id":"c2000000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":false}',true);
do $$ begin
 if public.learning_action_selector_control_v1('consent','{"allowed":true,"policy_version":"learning-selector-v1"}') is distinct from '{"consent":true,"policy_version":"learning-selector-v1"}'::jsonb
  or public.learning_action_selector_control_v1('reserve','{"request_id":"c3000000-0000-4000-8000-000000000004","purpose":"agent"}') is not null
  then raise exception 'reconsent circumvented two-attempt pilot cap'; end if;
end $$;
reset role;
do $$ begin if (select count(*) from studydeck_selector.ticket)<>2 then raise exception 'pilot quota not exact'; end if;end $$;
-- Independently prove the original rolling 24-hour account-wide ten cap.
-- Eight retained synthetic historical attempts predate the current pilot;
-- no historical row is present or manufactured in production.
insert into studydeck_selector.ticket(user_id,request_id,session_id,epoch,purpose,reserved_at)
select c.user_id,('c3000000-0000-4000-8000-'||lpad((100+i)::text,12,'0'))::uuid,
       c.session_id,c.epoch,case when i%2=0 then 'agent' else 'recommendation' end,
       clock_timestamp()-interval '1 hour'
from studydeck_selector.consent c cross join generate_series(1,8) i;
-- A hypothetical separately authorized next window starts after the old
-- two attempts; the per-pilot counter is empty but the 24-hour cap is full.
update studydeck_selector.ticket set reserved_at=clock_timestamp()-interval '2 minutes'
 where reserved_at>clock_timestamp()-interval '1 minute';
update studydeck_selector.gate set issued_at=clock_timestamp()-interval '1 second',
 expires_at=clock_timestamp()+interval '10 minutes' where singleton;
do $$ begin
 if (select count(*) from studydeck_selector.ticket t cross join studydeck_selector.gate g where t.reserved_at>=g.issued_at)<>0
 then raise exception 'rolling quota fixture must have empty new pilot'; end if;
end $$;
set local role authenticated;
do $$ begin
 if public.learning_action_selector_control_v1('availability','{}') is distinct from '{"available":true,"consent":true}'::jsonb
  or public.learning_action_selector_control_v1('reserve','{"request_id":"c3000000-0000-4000-8000-000000000011","purpose":"agent"}') is not null
  then raise exception 'rolling quota exceeded across pilot windows'; end if;
end $$;
reset role;
do $$ begin if (select count(*) from studydeck_selector.ticket)<>10 then raise exception 'rolling quota not exact'; end if;end $$;
update studydeck_selector.gate set issued_at=clock_timestamp()-interval '2 hours',
 expires_at=clock_timestamp()-interval '1 hour' where singleton;
set local role authenticated;
do $$ begin
 if public.learning_action_selector_control_v1('availability','{}') is distinct from '{"available":false,"consent":true}'::jsonb
  or public.learning_action_selector_control_v1('consent','{"allowed":false,"policy_version":"learning-selector-v1"}') is distinct from '{"consent":false,"policy_version":"learning-selector-v1"}'::jsonb then raise exception 'expiry/revoke failed'; end if;
end $$;
reset role;
delete from auth.sessions where id='c2000000-0000-4000-8000-000000000001';
set local role authenticated;
do $$ begin
 if public.learning_action_selector_control_v1('availability','{}') is not null then raise exception 'ended session admitted'; end if;
end $$;
reset role;
rollback;
