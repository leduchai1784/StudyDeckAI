-- Operator proposal only: no pilot activation, no data external, no migration auto-run.
begin;
create schema studydeck_selector;
revoke all on schema studydeck_selector from public, anon, authenticated, service_role;
create table studydeck_selector.gate(
  singleton boolean primary key check(singleton),
  enabled boolean not null default false,
  pilot_user_id uuid references auth.users(id) on delete cascade,
  issued_at timestamptz, expires_at timestamptz,
  check((not enabled and pilot_user_id is null and issued_at is null and expires_at is null)
    or (pilot_user_id is not null and issued_at is not null and expires_at is not null
      and expires_at > issued_at and expires_at <= issued_at + interval '24 hours'))
);
insert into studydeck_selector.gate(singleton) values(true);
create table studydeck_selector.consent(
  user_id uuid primary key references auth.users(id) on delete cascade,
  session_id uuid not null,
  epoch uuid not null,
  policy_version text not null check(policy_version='learning-selector-v1'),
  allowed boolean not null,
  changed_at timestamptz not null default clock_timestamp()
);
create table studydeck_selector.ticket(
  user_id uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null,
  session_id uuid not null,
  epoch uuid not null,
  purpose text not null check(purpose in ('recommendation','agent')),
  reserved_at timestamptz not null,
  settled_at timestamptz,
  primary key(user_id,request_id)
);
create index selector_quota_idx on studydeck_selector.ticket(user_id,reserved_at);
alter table studydeck_selector.gate enable row level security;
alter table studydeck_selector.gate force row level security;
alter table studydeck_selector.consent enable row level security;
alter table studydeck_selector.consent force row level security;
alter table studydeck_selector.ticket enable row level security;
alter table studydeck_selector.ticket force row level security;
revoke all on all tables in schema studydeck_selector from public,anon,authenticated,service_role;

-- Only signed-in current caller, own consent/requests. No raw candidates,
-- features, prompts, ID of selected item, query, title, or provider response in DB.
create function public.learning_action_selector_control_v1(p_operation text,p_payload jsonb)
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
 if not found or t.session_id<>sid or t.epoch<>c.epoch or t.purpose<>request_purpose
    or t.settled_at is not null or t.reserved_at<ts-interval '10 seconds'
    then return null; end if;
 update studydeck_selector.ticket set settled_at=ts where user_id=uid and request_id=rid;
 return jsonb_build_object('settled',true);
end $$;
revoke all on function public.learning_action_selector_control_v1(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.learning_action_selector_control_v1(text,jsonb) to authenticated;

-- No auto-enable or user grant. An operator may only set an explicitly
-- approved pilot account and <=24h window after exact deployment review.
commit;
