begin;
insert into auth.users(id,email) values
 ('e1000000-0000-4000-8000-000000000001','selector-public-one@example.test'),
 ('e1000000-0000-4000-8000-000000000002','selector-public-two@example.test');
insert into auth.sessions(id,user_id) values
 ('e2000000-0000-4000-8000-000000000001','e1000000-0000-4000-8000-000000000001'),
 ('e2000000-0000-4000-8000-000000000002','e1000000-0000-4000-8000-000000000002');
do $$ begin
 if exists(select 1 from studydeck_selector.public_gate where enabled)
  or exists(select 1 from studydeck_selector.public_consent)
  or has_table_privilege('authenticated','studydeck_selector.public_consent','select,insert,update,delete')
  or has_table_privilege('authenticated','studydeck_selector.public_gate','select,insert,update,delete')
  or has_function_privilege('anon','public.learning_action_selector_control_v2(text,jsonb)','execute')
  or has_function_privilege('authenticated','public.learning_action_selector_purge_public_v2()','execute')
 then raise exception 'public gate must start inert and ACL closed'; end if;
end $$;
update studydeck_selector.gate set enabled=true,pilot_user_id='e1000000-0000-4000-8000-000000000001',
 issued_at=clock_timestamp()-interval '1 minute',expires_at=clock_timestamp()+interval '10 minutes' where singleton;
do $$ begin
 begin
  update studydeck_selector.public_gate set enabled=true where singleton;
  raise exception 'both lanes were enabled';
 exception when raise_exception then
  if sqlerrm='both lanes were enabled' then raise; end if;
 end;
end $$;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"e1000000-0000-4000-8000-000000000001","session_id":"e2000000-0000-4000-8000-000000000001","role":"authenticated","email":"selector-public-one@example.test","is_anonymous":false}',true);
select public.accept_learner_consent('e1000000-0000-4000-8000-000000000001',1,1,'over16_or_guardian_consent');
do $$ begin
 if public.learning_action_selector_control_v1('consent','{"allowed":true,"policy_version":"learning-selector-v1"}') is distinct from '{"consent":true,"policy_version":"learning-selector-v1"}'::jsonb
  or public.learning_action_selector_control_v1('reserve','{"request_id":"e3000000-0000-4000-8000-000000000001","purpose":"agent"}') is distinct from '{"reserved":true}'::jsonb
  or public.learning_action_selector_control_v2('availability','{}') is distinct from '{"available":false,"consent":false}'::jsonb
  then raise exception 'pilot and public consent isolation failed'; end if;
end $$;
reset role;
-- Add eight synthetic retained pilot quota receipts to test cross-lane per-account limit.
insert into studydeck_selector.ticket(user_id,request_id,session_id,epoch,purpose,reserved_at)
select c.user_id,('e3000000-0000-4000-8000-'||lpad((100+i)::text,12,'0'))::uuid,
       c.session_id,c.epoch,'agent',clock_timestamp()-interval '1 hour'
from studydeck_selector.consent c cross join generate_series(1,8) i;
update studydeck_selector.gate set enabled=false,pilot_user_id=null,issued_at=null,expires_at=null where singleton;
update studydeck_selector.public_gate set enabled=true,maximum_attempts=3 where singleton;
set local role authenticated;
do $$ declare req jsonb:='{"request_id":"e3000000-0000-4000-8000-000000000002","purpose":"recommendation"}'; begin
 if public.learning_action_selector_control_v2('availability','{}') is distinct from '{"available":true,"consent":false}'::jsonb
 or public.learning_action_selector_control_v2('reserve',req) is not null
 or public.learning_action_selector_control_v2('consent','{"allowed":true,"policy_version":"learning-selector-v1"}') is not null
 or public.learning_action_selector_control_v2('consent','{"allowed":true,"policy_version":"learning-selector-v2-public"}') is distinct from '{"consent":true,"policy_version":"learning-selector-v2-public"}'::jsonb
 or public.learning_action_selector_control_v2('reserve',req) is distinct from '{"reserved":true}'::jsonb
 or public.learning_action_selector_control_v2('reserve',req) is not null
 or public.learning_action_selector_control_v2('settle',req) is distinct from '{"settled":true}'::jsonb
 or public.learning_action_selector_control_v2('settle',req) is not null
 or public.learning_action_selector_control_v2('reserve','{"request_id":"e3000000-0000-4000-8000-000000000003","purpose":"agent"}') is not null
 then raise exception 'fresh public consent/replay/shared account quota failed'; end if;
end $$;
select set_config('request.jwt.claims','{"sub":"e1000000-0000-4000-8000-000000000002","session_id":"e2000000-0000-4000-8000-000000000002","role":"authenticated","email":"selector-public-two@example.test","is_anonymous":false}',true);
select public.accept_learner_consent('e1000000-0000-4000-8000-000000000002',1,1,'over16_or_guardian_consent');
do $$ begin
 if public.learning_action_selector_control_v2('consent','{"allowed":true,"policy_version":"learning-selector-v2-public"}') is distinct from '{"consent":true,"policy_version":"learning-selector-v2-public"}'::jsonb
 or public.learning_action_selector_control_v2('reserve','{"request_id":"e3000000-0000-4000-8000-000000000004","purpose":"recommendation"}') is distinct from '{"reserved":true}'::jsonb
 or public.learning_action_selector_control_v2('reserve','{"request_id":"e3000000-0000-4000-8000-000000000005","purpose":"agent"}') is distinct from '{"reserved":true}'::jsonb
 or public.learning_action_selector_control_v2('reserve','{"request_id":"e3000000-0000-4000-8000-000000000006","purpose":"agent"}') is not null
 then raise exception 'global cap across different account/purpose failed'; end if;
end $$;
reset role;
do $$ begin if (select count(*) from studydeck_selector.ticket where lane='public')<>3 then raise exception 'global cap exactness'; end if; end $$;
update studydeck_selector.public_gate set enabled=false where singleton;
set local role authenticated;
do $$ begin
 if public.learning_action_selector_control_v2('settle','{"request_id":"e3000000-0000-4000-8000-000000000005","purpose":"agent"}') is not null
 or public.learning_action_selector_control_v2('consent','{"allowed":false,"policy_version":"learning-selector-v2-public"}') is distinct from '{"consent":false,"policy_version":"learning-selector-v2-public"}'::jsonb
 then raise exception 'kill switch or revoke failed'; end if;
end $$;
reset role;
-- Old public records alone are eligible for bounded maintenance.
insert into studydeck_selector.ticket(user_id,request_id,session_id,epoch,purpose,reserved_at,lane,policy_version)
select user_id,'e3000000-0000-4000-8000-000000000099',session_id,epoch,'agent',
       clock_timestamp()-interval '8 days','public','learning-selector-v2-public'
from studydeck_selector.public_consent where user_id='e1000000-0000-4000-8000-000000000001';
set local role service_role;
do $$ begin
 if public.learning_action_selector_purge_public_v2()<>1 then raise exception 'public retention did not remove exactly one old row'; end if;
end $$;
reset role;
do $$ begin
 if (select count(*) from studydeck_selector.ticket where lane='pilot')<>9
 or (select count(*) from studydeck_selector.ticket where lane='public')<>3
 then raise exception 'retention removed pilot or current records'; end if;
end $$;
rollback;
