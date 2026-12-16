-- LOCAL REVIEW ONLY until the owner explicitly authorizes applying this file.
-- Independent self-check storage. No legacy profile, placement_result or history writes.
begin;

create schema entry_check_private;
revoke all on schema entry_check_private from public, anon, authenticated;
grant usage on schema entry_check_private to authenticated;

create function entry_check_private.valid_state(p_state jsonb)
returns boolean language plpgsql immutable set search_path = '' as $$
declare
  question_count integer;
  answer record;
  status text;
begin
  if jsonb_typeof(p_state) is distinct from 'object'
      or octet_length(p_state::text) > 8192 then return false; end if;
  if not p_state ?& array['schemaVersion','formId','status','currentIndex','answers']
      or (select count(*) from jsonb_object_keys(p_state)) <> 5
      or p_state->'schemaVersion' is distinct from '1'::jsonb
      or jsonb_typeof(p_state->'status') is distinct from 'string'
      or jsonb_typeof(p_state->'answers') is distinct from 'object'
      or jsonb_typeof(p_state->'currentIndex') is distinct from 'number'
      or p_state->>'currentIndex' !~ '^(0|[1-9]|1[01])$'
  then return false; end if;
  status := p_state->>'status';
  if status not in ('invited','inProgress','deferred','completed') then return false; end if;
  if p_state->'formId' = 'null'::jsonb then
    return status in ('invited','deferred')
      and p_state->'answers' = '{}'::jsonb and p_state->>'currentIndex' = '0';
  end if;
  if jsonb_typeof(p_state->'formId') is distinct from 'string' then return false; end if;
  question_count := case p_state->>'formId'
    when 'entry_check_10_v1' then 10 when 'entry_check_12_v1' then 12 else null end;
  if question_count is null or status = 'invited'
      or (p_state->>'currentIndex')::integer >= question_count then return false; end if;
  for answer in select key,value from jsonb_each(p_state->'answers') loop
    if answer.key !~ '^q([1-9]|1[0-2])$'
        or jsonb_typeof(answer.value) is distinct from 'string'
        or answer.value #>> '{}' not in ('a','b','c','d') then return false; end if;
    if substring(answer.key from 2)::integer > question_count then return false; end if;
  end loop;
  return status <> 'completed'
    or (select count(*) from jsonb_object_keys(p_state->'answers')) = question_count;
end;
$$;
revoke all on function entry_check_private.valid_state(jsonb) from public, anon, authenticated;

create function entry_check_private.self_check_result(p_state jsonb)
returns jsonb language plpgsql immutable set search_path = '' as $$
declare
  answer_key constant text[] := array['a','c','b','d','b','c','a','d','b','c','d','a'];
  topics constant text[] := array['everyday_objects','borrow_lend','travel_delay','phrasal_verbs',
    'to_be','past_simple','quantifiers','second_conditional','notice_details','notice_details',
    'meeting_details','meeting_details'];
  total integer;
  correct integer := 0;
  section text;
  section_correct integer;
  section_total integer;
  sections jsonb := '{}'::jsonb;
  missed jsonb := '[]'::jsonb;
  hit boolean;
begin
  if not entry_check_private.valid_state(p_state) then
    raise exception 'Invalid entry-check state' using errcode='22023';
  end if;
  if p_state->>'status' <> 'completed' then return null; end if;
  total := case p_state->>'formId' when 'entry_check_10_v1' then 10 else 12 end;
  for i in 1..total loop
    section := case when i <= 4 then 'vocabulary' when i <= 8 then 'grammar'
      when i <= 10 then 'reading' else 'listening' end;
    hit := p_state->'answers'->>('q' || i::text) = answer_key[i];
    if hit then correct := correct + 1;
    elsif not missed ? topics[i] then missed := missed || jsonb_build_array(topics[i]); end if;
    section_correct := coalesce((sections->section->>'correct')::integer,0) + case when hit then 1 else 0 end;
    section_total := coalesce((sections->section->>'total')::integer,0) + 1;
    sections := jsonb_set(sections,array[section],
      jsonb_build_object('correct',section_correct,'total',section_total),true);
  end loop;
  return jsonb_build_object('correct',correct,'total',total,'sections',sections,'missedTopics',missed);
end;
$$;
revoke all on function entry_check_private.self_check_result(jsonb) from public, anon, authenticated;

create table public.entry_check_states (
  user_id uuid primary key references auth.users(id) on delete cascade,
  revision bigint not null check (revision > 0),
  operation_id uuid not null,
  updated_at timestamptz not null default now(),
  state jsonb not null check (entry_check_private.valid_state(state)),
  result jsonb,
  constraint entry_check_result_matches_state check
    (result is not distinct from entry_check_private.self_check_result(state))
);
comment on table public.entry_check_states is
  'Owner-scoped short self-check, not CEFR/IELTS grading or completed learning history. No profile backfill.';
alter table public.entry_check_states enable row level security;
revoke all on public.entry_check_states from public, anon, authenticated;
grant select on public.entry_check_states to authenticated;

create function entry_check_private.eligible()
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null
    and auth.jwt()->>'role' = 'authenticated'
    and coalesce(auth.jwt()->>'is_anonymous','false') = 'false'
    and public.has_current_learner_consent()
    and exists(select 1 from public.learner_onboarding
      where user_id = auth.uid() and onboarding_completed_at is not null)
$$;
revoke all on function entry_check_private.eligible() from public, anon, authenticated;
grant execute on function entry_check_private.eligible() to authenticated;

create policy entry_check_owner_select on public.entry_check_states
  for select to authenticated
  using ((select auth.uid()) = user_id and (select entry_check_private.eligible()));

-- Privileged bounded operations live outside the exposed schema. Public RPCs
-- below are invokers; neither API accepts an owner ID from the request body.
create function entry_check_private.get_state()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  envelope jsonb;
begin
  if not coalesce(entry_check_private.eligible(),false) then
    raise exception 'Entry-check access requires an authenticated completed profile and current consent'
      using errcode='42501';
  end if;
  select jsonb_build_object('state',s.state,'revision',s.revision,
    'operation_id',s.operation_id,'updated_at',s.updated_at,'result',s.result)
    into envelope from public.entry_check_states s where user_id = auth.uid();
  return envelope;
end;
$$;
revoke all on function entry_check_private.get_state() from public, anon, authenticated;
grant execute on function entry_check_private.get_state() to authenticated;

create function entry_check_private.save_state(
  p_state jsonb, p_expected_revision bigint, p_operation_id uuid
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  owner_id uuid := auth.uid();
  previous public.entry_check_states%rowtype;
  saved public.entry_check_states%rowtype;
begin
  if not coalesce(entry_check_private.eligible(),false) then
    raise exception 'Entry-check access requires an authenticated completed profile and current consent'
      using errcode='42501';
  end if;
  if p_expected_revision is null or p_expected_revision < 0 or p_operation_id is null
      or not entry_check_private.valid_state(p_state) then
    raise exception 'Invalid entry-check save' using errcode='22023';
  end if;
  -- Serialize even first inserts for one owner. Hash collisions merely serialize
  -- unrelated owners; they cannot change the explicit owner predicates below.
  perform pg_advisory_xact_lock(hashtextextended(owner_id::text,61216070000));
  -- A concurrent consent/profile revocation must settle before eligibility is
  -- rechecked, and cannot race between this check and the entry-state write.
  perform 1 from public.learner_onboarding where user_id = owner_id for share;
  if not coalesce(entry_check_private.eligible(),false) then
    raise exception 'Entry-check access requires an authenticated completed profile and current consent'
      using errcode='42501';
  end if;
  select * into previous from public.entry_check_states where user_id = owner_id for update;
  if found then
    if previous.operation_id = p_operation_id and previous.state = p_state then
      return jsonb_build_object('state',previous.state,'revision',previous.revision,
        'operation_id',previous.operation_id,'updated_at',previous.updated_at,'result',previous.result);
    end if;
    if previous.operation_id = p_operation_id or previous.revision <> p_expected_revision
        or previous.state->>'status' = 'completed'
        or (previous.state->'formId' <> 'null'::jsonb
          and previous.state->'formId' is distinct from p_state->'formId') then
      raise exception 'entry_check_conflict' using errcode='PT409';
    end if;
    if previous.revision = 9223372036854775807 then
      raise exception 'entry_check_conflict' using errcode='PT409';
    end if;
    update public.entry_check_states set state=p_state, revision=previous.revision+1,
      operation_id=p_operation_id, updated_at=clock_timestamp(),
      result=entry_check_private.self_check_result(p_state)
      where user_id=owner_id returning * into saved;
  else
    if p_expected_revision <> 0 then
      raise exception 'entry_check_conflict' using errcode='PT409';
    end if;
    insert into public.entry_check_states(user_id,revision,operation_id,state,result)
      values(owner_id,1,p_operation_id,p_state,entry_check_private.self_check_result(p_state))
      returning * into saved;
  end if;
  return jsonb_build_object('state',saved.state,'revision',saved.revision,
    'operation_id',saved.operation_id,'updated_at',saved.updated_at,'result',saved.result);
end;
$$;
revoke all on function entry_check_private.save_state(jsonb,bigint,uuid) from public, anon, authenticated;
grant execute on function entry_check_private.save_state(jsonb,bigint,uuid) to authenticated;

create function public.get_entry_check_state()
returns jsonb language sql security invoker set search_path = '' as $$
  select entry_check_private.get_state()
$$;
revoke all on function public.get_entry_check_state() from public, anon, authenticated;
grant execute on function public.get_entry_check_state() to authenticated;

create function public.save_entry_check_state(
  p_state jsonb, p_expected_revision bigint, p_operation_id uuid
) returns jsonb language sql security invoker set search_path = '' as $$
  select entry_check_private.save_state(p_state,p_expected_revision,p_operation_id)
$$;
revoke all on function public.save_entry_check_state(jsonb,bigint,uuid) from public, anon, authenticated;
grant execute on function public.save_entry_check_state(jsonb,bigint,uuid) to authenticated;
notify pgrst, 'reload schema';
commit;
