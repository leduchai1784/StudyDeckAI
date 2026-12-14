-- Pending owner approval. No existing table or policy is changed.
begin;
create schema ai_gateway_private;
revoke all on schema ai_gateway_private from public;

create table ai_gateway_private.chat_requests (
  user_id uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (user_id, request_id)
);
create index chat_requests_created_at on ai_gateway_private.chat_requests(created_at);
create index chat_requests_user_time on ai_gateway_private.chat_requests(user_id, created_at);
alter table ai_gateway_private.chat_requests enable row level security;
revoke all on ai_gateway_private.chat_requests from public, anon, authenticated;

-- The definer is private and bounded to a single reservation operation.
create function ai_gateway_private.reserve_chat(p_request_id uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  owner_id uuid := auth.uid();
  day_start timestamptz := date_trunc('day', now() at time zone 'UTC') at time zone 'UTC';
begin
  if owner_id is null or auth.jwt()->>'role' is distinct from 'authenticated'
     or auth.jwt()->>'is_anonymous' = 'true' then
    return 403;
  end if;
  if not exists (
    select 1 from public.learner_onboarding
    where user_id = owner_id and terms_version = 1 and privacy_policy_version = 1
      and terms_accepted_at is not null and privacy_accepted_at is not null
      and age_declaration = 'over16_or_guardian_consent' and age_declaration_at is not null
      and onboarding_completed_at is not null
  ) then return 403; end if;
  if p_request_id is null then return 422; end if;
  -- One transaction lock covers duplicate detection and all shared quotas.
  perform pg_advisory_xact_lock(714032201);
  if exists (select 1 from ai_gateway_private.chat_requests
             where user_id = owner_id and request_id = p_request_id) then
    return 409;
  end if;
  if (select count(*) from ai_gateway_private.chat_requests
      where created_at >= day_start) >= 20
     or (select count(*) from ai_gateway_private.chat_requests
         where user_id = owner_id and created_at >= day_start) >= 10
     or (select count(*) from ai_gateway_private.chat_requests
         where user_id = owner_id and created_at > now() - interval '1 minute') >= 3 then
    return 429;
  end if;
  insert into ai_gateway_private.chat_requests(user_id, request_id) values(owner_id, p_request_id);
  return 200;
end;
$$;
revoke all on function ai_gateway_private.reserve_chat(uuid) from public, anon, authenticated;
grant usage on schema ai_gateway_private to authenticated;
grant execute on function ai_gateway_private.reserve_chat(uuid) to authenticated;

create function public.reserve_ai_chat_request(p_request_id uuid)
returns integer language sql security invoker set search_path = '' as $$
  select ai_gateway_private.reserve_chat(p_request_id);
$$;
revoke all on function public.reserve_ai_chat_request(uuid) from public, anon, authenticated;
grant execute on function public.reserve_ai_chat_request(uuid) to authenticated;
commit;
