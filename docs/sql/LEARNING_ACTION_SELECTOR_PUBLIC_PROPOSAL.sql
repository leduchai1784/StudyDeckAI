-- FUTURE PUBLIC CONSENT DESIGN: reviewed pilot proof is required first.
-- Never run until exact public patch approval, canonical release and QA cleanup.
begin;
lock table studydeck_selector.gate, studydeck_selector.consent, studydeck_selector.ticket in access exclusive mode;
do $$
begin
 if not exists(select 1 from pg_roles where rolname=current_user and (rolbypassrls or rolsuper))
    or (select count(*) from studydeck_selector.gate)<>1
    or exists(select 1 from studydeck_selector.gate where enabled)
    or position('reserved_at>=g.issued_at)>=2' in pg_get_functiondef(
        'public.learning_action_selector_control_v1(text,jsonb)'::regprocedure))=0
 then raise exception 'exact hard-two pilot and disabled gate required'; end if;
end $$;
-- Preserve compact historical pilot tickets and one replay identity across lanes.
alter table studydeck_selector.ticket
 add column lane text not null default 'pilot',
 add column policy_version text not null default 'learning-selector-v1',
 add constraint selector_ticket_lane_policy check(
    (lane='pilot' and policy_version='learning-selector-v1') or
    (lane='public' and policy_version='learning-selector-v2-public'));
create index selector_public_quota_idx on studydeck_selector.ticket(lane,reserved_at);
create table studydeck_selector.public_gate(
 singleton boolean primary key check(singleton),
 enabled boolean not null default false,
 maximum_attempts integer not null default 100 check(maximum_attempts between 1 and 100)
);
insert into studydeck_selector.public_gate(singleton) values(true);
create table studydeck_selector.public_consent(
 user_id uuid primary key references auth.users(id) on delete cascade,
 session_id uuid not null,
 epoch uuid not null,
 policy_version text not null check(policy_version='learning-selector-v2-public'),
 allowed boolean not null,
 changed_at timestamptz not null default clock_timestamp()
);
alter table studydeck_selector.public_gate enable row level security;
alter table studydeck_selector.public_gate force row level security;
alter table studydeck_selector.public_consent enable row level security;
alter table studydeck_selector.public_consent force row level security;
revoke all on studydeck_selector.public_gate, studydeck_selector.public_consent from public,anon,authenticated,service_role;
-- Serialize gate transitions, preventing concurrent operator grants from
-- leaving both lanes enabled. Gate rows remain operator-only.
create function studydeck_selector.exclusive_gate_transition() returns trigger
language plpgsql volatile security invoker set search_path='' as $
begin
 perform pg_advisory_xact_lock(6202703::bigint);
 if new.enabled and ((tg_table_name='gate' and exists(
      select 1 from studydeck_selector.public_gate where singleton and enabled))
   or (tg_table_name='public_gate' and exists(
      select 1 from studydeck_selector.gate where singleton and enabled)))
 then raise exception 'selector gates are mutually exclusive'; end if;
 return new;
end $;
revoke all on function studydeck_selector.exclusive_gate_transition() from public,anon,authenticated,service_role;
create trigger selector_pilot_exclusive before insert or update of enabled
 on studydeck_selector.gate for each row execute function studydeck_selector.exclusive_gate_transition();
create trigger selector_public_exclusive before insert or update of enabled
 on studydeck_selector.public_gate for each row execute function studydeck_selector.exclusive_gate_transition();

-- v1 remains hard-two; public history counts in its account quota. Prevent
-- both lanes active at the same time and prevent cross-lane settlement.
create or replace function public.learning_action_selector_control_v1(p_operation text,p_payload jsonb)
returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare
 uid uuid:=auth.uid();
 claim jsonb:=auth.jwt();
 sid uuid;
 c studydeck_selector.consent%rowtype;
 t studydeck_selector.ticket%rowtype;
 g studydeck_selector.gate%rowtype;
 ts timestamptz:=clock_timestamp();
 current_consent boolean:=false;
 available boolean:=false;
 policy constant text:='learning-selector-v1';
 uuid4 constant text:='^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$';
 uuid_any constant text:='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
 rid uuid;
 request_purpose text;
begin
 if p_operation is null or uid is null or claim->>'role' is distinct from 'authenticated'
   or coalesce(claim->>'is_anonymous','false')<>'false'
   or coalesce(claim->>'session_id','') !~ uuid_any
   or jsonb_typeof(p_payload) is distinct from 'object'
   or octet_length(p_payload::text)>500 then return null; end if;
 sid:=(claim->>'session_id')::uuid;
 -- A stale still-unexpired JWT for an ended session must not spend or read.
 perform 1 from auth.sessions where id=sid and user_id=uid for share;
 if not found then return null; end if;
 -- Serialize all transitions for this account, including direct RPC calls.
 perform pg_advisory_xact_lock(hashtextextended(uid::text,6202701));
 select * into c from studydeck_selector.consent where user_id=uid for update;
 current_consent:=found and c.allowed and c.session_id=sid and c.policy_version=policy;
 -- Revoke always available to this same active account, even after flag/gate off.
 if p_operation='consent' and p_payload=jsonb_build_object('allowed',false,'policy_version',policy) then
   update studydeck_selector.consent set allowed=false,epoch=gen_random_uuid(),changed_at=clock_timestamp()
     where user_id=uid;
   return jsonb_build_object('consent',false,'policy_version',policy);
 end if;
 select * into g from studydeck_selector.gate where singleton for share;
 ts:=clock_timestamp();
 available:=found and g.enabled and g.pilot_user_id=uid and g.issued_at<=ts and g.expires_at>ts
   and exists(select 1 from studydeck_selector.public_gate where singleton and not enabled)
   and public.has_current_learner_consent();
 if p_operation='availability' and p_payload='{}'::jsonb then
   return jsonb_build_object('available',available,'consent',current_consent);
 end if;
 if not available then return null; end if;
 if p_operation='consent' and p_payload=jsonb_build_object('allowed',true,'policy_version',policy) then
   if not current_consent then
     insert into studydeck_selector.consent(user_id,session_id,epoch,policy_version,allowed)
       values(uid,sid,gen_random_uuid(),policy,true)
       on conflict(user_id) do update set session_id=excluded.session_id,epoch=excluded.epoch,
         policy_version=excluded.policy_version,allowed=true,changed_at=clock_timestamp();
   end if;
   return jsonb_build_object('consent',true,'policy_version',policy);
 end if;
 if not current_consent or p_operation not in ('reserve','settle')
   or (select count(*) from jsonb_object_keys(p_payload))<>2
   or coalesce(p_payload->>'request_id','') !~ uuid4
   or jsonb_typeof(p_payload->'request_id') is distinct from 'string'
   or coalesce(p_payload->>'purpose','') not in ('recommendation','agent')
   or jsonb_typeof(p_payload->'purpose') is distinct from 'string'
   then return null; end if;
 rid:=(p_payload->>'request_id')::uuid;
 request_purpose:=p_payload->>'purpose';
 if p_operation='reserve' then
   -- Every attempted paid call spends one slot, including timeouts or failures.
   -- No refund, no retry credit, no separate quotas by purpose or session.
   -- A single explicitly authorized pilot may spend at most TWO attempts,
   -- sharing a cap across both purposes and every session of the QA owner.
   -- The account advisory lock above serializes this count with reservation.
   -- Gate window is operator-only and must never be reset to retry a pilot.
   if exists(select 1 from studydeck_selector.ticket where user_id=uid and request_id=rid)
      or (select count(*) from studydeck_selector.ticket where user_id=uid and reserved_at>=g.issued_at)>=2
      or (select count(*) from studydeck_selector.ticket where user_id=uid and reserved_at>ts-interval '24 hours')>=10
      then return null; end if;
   insert into studydeck_selector.ticket(user_id,request_id,session_id,epoch,purpose,reserved_at)
      values(uid,rid,sid,c.epoch,request_purpose,ts);
   return jsonb_build_object('reserved',true);
 end if;
 -- This isn't proof of model response; it only rechecks the same current
 -- consent/session/gate immediately before the Edge may expose its result.
 select * into t from studydeck_selector.ticket where user_id=uid and request_id=rid for update;
 if not found or t.lane<>'pilot' or t.policy_version<>policy or t.session_id<>sid or t.epoch<>c.epoch or t.purpose<>request_purpose
    or t.settled_at is not null or t.reserved_at<ts-interval '10 seconds'
    then return null; end if;
 update studydeck_selector.ticket set settled_at=ts where user_id=uid and request_id=rid;
 return jsonb_build_object('settled',true);
end $$;

-- Independent public consent/control. No provider invocation in DB.
create function public.learning_action_selector_control_v2(p_operation text,p_payload jsonb)
returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare
 uid uuid:=auth.uid();
 claim jsonb:=auth.jwt();
 sid uuid;
 c studydeck_selector.public_consent%rowtype;
 t studydeck_selector.ticket%rowtype;
 g studydeck_selector.public_gate%rowtype;
 ts timestamptz:=clock_timestamp();
 current_consent boolean:=false;
 available boolean:=false;
 policy constant text:='learning-selector-v2-public';
 uuid4 constant text:='^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$';
 uuid_any constant text:='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
 rid uuid;
 request_purpose text;
begin
 if p_operation is null or uid is null or claim->>'role' is distinct from 'authenticated'
   or coalesce(claim->>'is_anonymous','false')<>'false'
   or coalesce(claim->>'session_id','') !~ uuid_any
   or jsonb_typeof(p_payload) is distinct from 'object'
   or octet_length(p_payload::text)>500 then return null; end if;
 sid:=(claim->>'session_id')::uuid;
 -- A stale still-unexpired JWT for an ended session must not spend or read.
 perform 1 from auth.sessions where id=sid and user_id=uid for share;
 if not found then return null; end if;
 -- Reserve alone acquires the global cost lock BEFORE the shared account
 -- lock; all reservations serialize the global count and per-owner count.
 if p_operation='reserve' then perform pg_advisory_xact_lock(6202702::bigint); end if;
 perform pg_advisory_xact_lock(hashtextextended(uid::text,6202701));
 select * into c from studydeck_selector.public_consent where user_id=uid for update;
 current_consent:=found and c.allowed and c.session_id=sid and c.policy_version=policy;
 -- Revoke always available to this same active account, even after flag/gate off.
 if p_operation='consent' and p_payload=jsonb_build_object('allowed',false,'policy_version',policy) then
   update studydeck_selector.public_consent set allowed=false,epoch=gen_random_uuid(),changed_at=clock_timestamp()
     where user_id=uid;
   return jsonb_build_object('consent',false,'policy_version',policy);
 end if;
 select * into g from studydeck_selector.public_gate where singleton for share;
 ts:=clock_timestamp();
 available:=found and g.enabled
   and exists(select 1 from studydeck_selector.gate where singleton and not enabled)
   and public.has_current_learner_consent();
 if p_operation='availability' and p_payload='{}'::jsonb then
   return jsonb_build_object('available',available,'consent',current_consent);
 end if;
 if not available then return null; end if;
 if p_operation='consent' and p_payload=jsonb_build_object('allowed',true,'policy_version',policy) then
   if not current_consent then
     insert into studydeck_selector.public_consent(user_id,session_id,epoch,policy_version,allowed)
       values(uid,sid,gen_random_uuid(),policy,true)
       on conflict(user_id) do update set session_id=excluded.session_id,epoch=excluded.epoch,
         policy_version=excluded.policy_version,allowed=true,changed_at=clock_timestamp();
   end if;
   return jsonb_build_object('consent',true,'policy_version',policy);
 end if;
 if not current_consent or p_operation not in ('reserve','settle')
   or (select count(*) from jsonb_object_keys(p_payload))<>2
   or coalesce(p_payload->>'request_id','') !~ uuid4
   or jsonb_typeof(p_payload->'request_id') is distinct from 'string'
   or coalesce(p_payload->>'purpose','') not in ('recommendation','agent')
   or jsonb_typeof(p_payload->'purpose') is distinct from 'string'
   then return null; end if;
 rid:=(p_payload->>'request_id')::uuid;
 request_purpose:=p_payload->>'purpose';
 if p_operation='reserve' then
   -- Every attempted paid call spends one slot, including timeouts or failures.
   -- No refund, no retry credit, no separate quotas by purpose or session.
   -- Public global and account rolling counts are reserved atomically.
   -- Historical pilot receipts still count toward the same account cap.
   if exists(select 1 from studydeck_selector.ticket where user_id=uid and request_id=rid)
      or (select count(*) from studydeck_selector.ticket where lane='public' and reserved_at>ts-interval '24 hours')>=g.maximum_attempts
      or (select count(*) from studydeck_selector.ticket where user_id=uid and reserved_at>ts-interval '24 hours')>=10
      then return null; end if;
   insert into studydeck_selector.ticket(user_id,request_id,session_id,epoch,purpose,reserved_at,lane,policy_version)
      values(uid,rid,sid,c.epoch,request_purpose,ts,'public',policy);
   return jsonb_build_object('reserved',true);
 end if;
 -- This isn't proof of model response; it only rechecks the same current
 -- consent/session/gate immediately before the Edge may expose its result.
 select * into t from studydeck_selector.ticket where user_id=uid and request_id=rid for update;
 if not found or t.lane<>'public' or t.policy_version<>policy or t.session_id<>sid or t.epoch<>c.epoch or t.purpose<>request_purpose
    or t.settled_at is not null or t.reserved_at<ts-interval '10 seconds'
    then return null; end if;
 update studydeck_selector.ticket set settled_at=ts where user_id=uid and request_id=rid;
 return jsonb_build_object('settled',true);
end $$;

revoke all on function public.learning_action_selector_control_v2(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.learning_action_selector_control_v2(text,jsonb) to authenticated;
-- Compact public receipts are retained seven days, safely beyond both
-- rolling quota and settlement periods; no pilot receipt is deleted here.
create function public.learning_action_selector_purge_public_v2() returns integer
language plpgsql volatile security definer set search_path='' as $$
declare removed integer;
begin
 with expired as (
   select user_id,request_id from studydeck_selector.ticket
   where lane='public' and reserved_at<clock_timestamp()-interval '7 days'
   order by reserved_at,user_id,request_id limit 5000 for update skip locked
 )
 delete from studydeck_selector.ticket t using expired e
 where t.user_id=e.user_id and t.request_id=e.request_id and t.lane='public';
 get diagnostics removed=row_count;
 return removed;
end $$;
revoke all on function public.learning_action_selector_purge_public_v2() from public,anon,authenticated,service_role;
grant execute on function public.learning_action_selector_purge_public_v2() to service_role;
commit;
