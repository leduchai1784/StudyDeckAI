-- Phase 3. Additive; depends on 20261212150900_learner_onboarding.sql.
-- CLI-created file was resequenced after that pending dependency (clock skew).
-- Recovery: transaction rolls back on error. Retain added data; do not drop
-- columns to roll back an app release. Validation/tests: supabase/tests/phase3.sql.
begin;

create schema if not exists studydeck_private;
revoke all on schema studydeck_private from public, anon, authenticated;
grant usage on schema studydeck_private to service_role;

create function studydeck_private.valid_onboarding(answers jsonb, minutes integer)
returns boolean language plpgsql immutable set search_path = '' as $$
begin
  if jsonb_typeof(answers) is distinct from 'object'
     or minutes is null or minutes not in (5, 10, 15, 30) then return false; end if;
  return answers ?& array['goal', 'level', 'time', 'referral']
    and not exists (select 1 from jsonb_each(answers) a
      where a.key not in ('goal', 'level', 'time', 'referral')
        or jsonb_typeof(a.value) <> 'string'
        or length(btrim(a.value #>> '{}')) not between 1 and 160)
    and (answers ->> 'time') = minutes::text || ' phút/ngày';
end;
$$;
revoke all on function studydeck_private.valid_onboarding(jsonb, integer) from public, anon, authenticated;
grant execute on function studydeck_private.valid_onboarding(jsonb, integer) to service_role;

alter table public.learner_onboarding
  add column onboarding_version integer not null default 1 check (onboarding_version > 0),
  add column learning_goal text generated always as (responses ->> 'goal') stored,
  add column self_assessed_level text generated always as (responses ->> 'level') stored,
  add column target_ielts_band numeric(2,1) check
    (target_ielts_band between 1 and 9 and mod(target_ielts_band, 0.5) = 0),
  add column target_cefr_level text check (target_cefr_level in ('A1','A2','B1','B2','C1','C2')),
  add column preferred_skills text[] check
    (preferred_skills <@ array['listening','reading','writing','speaking','vocabulary','grammar']::text[]),
  add column weak_skills text[] check
    (weak_skills <@ array['listening','reading','writing','speaking','vocabulary','grammar']::text[]),
  add column preferred_topics text[] check (cardinality(preferred_topics) <= 20),
  add column placement_result jsonb check (jsonb_typeof(placement_result) = 'object'),
  add constraint completed_onboarding_has_answers check (
    onboarding_completed_at is null or (
      completed_draft_id is not null and length(completed_draft_id) between 1 and 64
      and studydeck_private.valid_onboarding(responses, study_minutes)
    )
  );

comment on column public.learner_onboarding.self_assessed_level is
  'Survey label only; not a verified CEFR level, placement result or skill mastery.';
comment on column public.learner_onboarding.placement_result is
  'Nullable server-written evidence only. No placement implementation is enabled.';
-- No index: user_id PK already serves the auth/onboarding equality lookup.

create or replace function public.complete_learner_onboarding(
  p_expected_user_id uuid, p_draft_id text, p_responses jsonb,
  p_study_minutes integer, p_replace boolean default false,
  p_expected_draft_id text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  account_id uuid := auth.uid();
  setup public.learner_onboarding%rowtype;
begin
  if account_id is null or account_id is distinct from p_expected_user_id then
    raise exception 'Authenticated account changed' using errcode = '42501';
  end if;
  select * into setup from public.learner_onboarding where user_id = account_id for update;
  if not found or not public.has_current_learner_consent() then
    raise exception 'Current consent required' using errcode = '42501';
  end if;
  if p_draft_id is null or length(p_draft_id) not between 1 and 64
     or not studydeck_private.valid_onboarding(p_responses, p_study_minutes) then
    raise exception 'Invalid onboarding draft' using errcode = '22023';
  end if;
  if setup.completed_draft_id = p_draft_id then
    if setup.responses is distinct from p_responses or setup.study_minutes is distinct from p_study_minutes then
      raise exception 'Draft identity reused with different answers' using errcode = '22023';
    end if;
    return;
  end if;
  if (setup.onboarding_completed_at is not null or setup.legacy_learning)
     and (p_replace is not true or setup.completed_draft_id is distinct from p_expected_draft_id) then
    raise exception 'Onboarding profile already exists' using errcode = '23505';
  end if;
  update public.learner_onboarding set completed_draft_id = p_draft_id,
    responses = p_responses, study_minutes = p_study_minutes,
    onboarding_completed_at = coalesce(onboarding_completed_at, now()), updated_at = now()
    where user_id = account_id;
end;
$$;
revoke all on function public.complete_learner_onboarding(uuid,text,jsonb,integer,boolean,text)
  from public, anon, authenticated;
grant execute on function public.complete_learner_onboarding(uuid,text,jsonb,integer,boolean,text) to authenticated;

-- Profiles remain tied to auth identity; role is still never client-writable.
-- Existing column grants allowed changing audit timestamps; remove those rights.
revoke insert (created_at, updated_at, last_login_at), update (id, created_at, updated_at, last_login_at)
  on public.users from authenticated;
grant update (full_name, avatar_url, email, level, target_level) on public.users to authenticated;

-- The auth service owns identity; metadata here is presentation only, never role.
create function public.sync_learner_profile() returns void
language plpgsql security definer set search_path = '' as $$
declare identity_row auth.users%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authenticated account required' using errcode = '42501';
  end if;
  select * into identity_row from auth.users where id = auth.uid();
  if not found or nullif(identity_row.email, '') is null then
    raise exception 'Authenticated email required' using errcode = '42501';
  end if;
  insert into public.users as existing (id,email,full_name,avatar_url,last_login_at,updated_at)
    values (identity_row.id, identity_row.email,
      coalesce(nullif(identity_row.raw_user_meta_data ->> 'full_name', ''),
               nullif(identity_row.raw_user_meta_data ->> 'name', '')),
      coalesce(nullif(identity_row.raw_user_meta_data ->> 'avatar_url', ''),
               nullif(identity_row.raw_user_meta_data ->> 'picture', '')), now(), now())
    on conflict (id) do update set email = excluded.email,
      full_name = coalesce(excluded.full_name, existing.full_name),
      avatar_url = coalesce(excluded.avatar_url, existing.avatar_url),
      updated_at = now();
end;
$$;
revoke all on function public.sync_learner_profile() from public, anon, authenticated;
grant execute on function public.sync_learner_profile() to authenticated;

commit;
