-- LOCAL ONLY. Owner approval required before applying to Cloud.
-- Dependency: onboarding_practice_priority. No data backfill or client change.
-- Close the legacy-RPC bypass: both entry points project the same priority.
-- All profile identity remains auth.uid(); expected UUID is only a stale-account guard.
-- Retain consent, row locking, conflict checks and exact-payload retry semantics.
begin;

-- Reject a different deployment order instead of silently restoring an old API.
do $$
begin
  if to_regprocedure('public.complete_learner_onboarding_priority(uuid,text,jsonb,integer,boolean,text)') is null
     or not studydeck_private.valid_onboarding(
       jsonb_build_object('goal','Work','level','Self assessed','time','15 phút/ngày','practice_priority','reading'),15)
  then raise exception 'Practice priority prerequisite missing' using errcode='55000'; end if;
end;
$$;

create or replace function public.complete_learner_onboarding(
  p_expected_user_id uuid, p_draft_id text, p_responses jsonb,
  p_study_minutes integer, p_replace boolean default false,
  p_expected_draft_id text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  account_id uuid := auth.uid();
  setup public.learner_onboarding%rowtype;
begin
  if account_id is null or account_id is distinct from p_expected_user_id
     or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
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
    preferred_skills = case when p_responses ? 'practice_priority'
      then case when p_responses->>'practice_priority' = 'no_preference'
        then array[]::text[] else array[p_responses->>'practice_priority'] end
      else preferred_skills end,
    onboarding_version = case when p_responses ? 'practice_priority' then 3 else onboarding_version end,
    onboarding_completed_at = coalesce(onboarding_completed_at, now()), updated_at = now()
    where user_id = account_id;
end;
$$;
revoke all on function public.complete_learner_onboarding(uuid,text,jsonb,integer,boolean,text) from public, anon, authenticated;
grant execute on function public.complete_learner_onboarding(uuid,text,jsonb,integer,boolean,text) to authenticated;

create or replace function public.accept_learner_consent(
  p_expected_user_id uuid,
  p_terms_version integer,
  p_privacy_version integer,
  p_age_declaration text
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  account_id uuid := auth.uid();
  claims jsonb := auth.jwt();
begin
  if account_id is null or account_id is distinct from p_expected_user_id
     or nullif(claims ->> 'email', '') is null
     or coalesce((claims->>'is_anonymous')::boolean,false) then
    raise exception 'Authenticated account required' using errcode = '42501';
  end if;
  if p_terms_version is distinct from 1 or p_privacy_version is distinct from 1
     or p_age_declaration is distinct from 'over16_or_guardian_consent' then
    raise exception 'Invalid consent version or declaration' using errcode = '22023';
  end if;

  insert into public.users (id, email, full_name, avatar_url, last_login_at)
  values (account_id, claims ->> 'email',
          coalesce(nullif(claims #>> '{user_metadata,full_name}', ''),
                   nullif(claims #>> '{user_metadata,name}', '')),
          coalesce(nullif(claims #>> '{user_metadata,avatar_url}', ''),
                   nullif(claims #>> '{user_metadata,picture}', '')), now())
  on conflict (id) do nothing;

  insert into public.learner_onboarding as existing (
    user_id, terms_version, privacy_policy_version, terms_accepted_at,
    privacy_accepted_at, age_declaration, age_declaration_at
  ) values (
    account_id, p_terms_version, p_privacy_version, now(), now(), p_age_declaration, now()
  )
  on conflict (user_id) do update set
    terms_version = excluded.terms_version,
    privacy_policy_version = excluded.privacy_policy_version,
    terms_accepted_at = case when existing.terms_version = excluded.terms_version
      then coalesce(existing.terms_accepted_at, excluded.terms_accepted_at)
      else excluded.terms_accepted_at end,
    privacy_accepted_at = case when existing.privacy_policy_version = excluded.privacy_policy_version
      then coalesce(existing.privacy_accepted_at, excluded.privacy_accepted_at)
      else excluded.privacy_accepted_at end,
    age_declaration = excluded.age_declaration,
    age_declaration_at = coalesce(existing.age_declaration_at, excluded.age_declaration_at),
    updated_at = now();
end;
$$;
revoke all on function public.accept_learner_consent(uuid,integer,integer,text) from public, anon, authenticated;
grant execute on function public.accept_learner_consent(uuid,integer,integer,text) to authenticated;

create or replace function public.sync_learner_profile() returns void
language plpgsql security definer set search_path = '' as $$
declare identity_row auth.users%rowtype;
begin
  if auth.uid() is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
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
