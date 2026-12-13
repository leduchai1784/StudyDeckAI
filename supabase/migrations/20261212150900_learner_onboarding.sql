begin;

create table public.learner_onboarding (
  user_id uuid primary key references public.users(id) on delete cascade,
  terms_version integer,
  privacy_policy_version integer,
  terms_accepted_at timestamptz,
  privacy_accepted_at timestamptz,
  age_declaration text check (age_declaration = 'over16_or_guardian_consent'),
  age_declaration_at timestamptz,
  completed_draft_id text,
  responses jsonb,
  study_minutes integer check (study_minutes in (5, 10, 15, 30)),
  onboarding_completed_at timestamptz,
  legacy_learning boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.learner_onboarding enable row level security;
revoke all on public.learner_onboarding from public, anon, authenticated;
grant select on public.learner_onboarding to authenticated;
grant select, insert, update, delete on public.learner_onboarding to service_role;
create policy learner_reads_own_onboarding on public.learner_onboarding
  for select to authenticated using ((select auth.uid()) = user_id);

-- Historical study activity is evidence that an account already uses StudyDeck.
-- Do not fabricate survey answers or past consent for these accounts.
insert into public.learner_onboarding (user_id, legacy_learning)
select u.id, true from public.users u
join (
  select user_id from public.learning_logs
  union select user_id from public.quiz_results
  union select user_id from public.listening_results
  union select user_id from public.decks
  union select user_id from public.documents
  union select user_id from public.dictation_submissions
  union select user_id from public.reading_results
  union select user_id from public.writing_submissions
  union select user_id from public.speaking_practice_records
) activity on activity.user_id = u.id
;

create function public.has_current_learner_consent() returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.learner_onboarding
    where user_id = auth.uid()
      and terms_version = 1 and terms_accepted_at is not null
      and privacy_policy_version = 1 and privacy_accepted_at is not null
      and age_declaration = 'over16_or_guardian_consent'
      and age_declaration_at is not null
  )
$$;
revoke all on function public.has_current_learner_consent() from public, anon, authenticated;
grant execute on function public.has_current_learner_consent() to authenticated;

-- Existing ownership policies remain in force alongside this consent requirement.
do $$
declare
  table_name text;
begin
  foreach table_name in array array[
    'decks', 'flashcards', 'documents', 'document_chunks', 'learning_logs',
    'recommendations', 'writing_submissions', 'quiz_results', 'quiz_answers',
    'listening_results', 'dictation_submissions', 'reading_results',
    'speaking_practice_records'
  ] loop
    execute format(
      'create policy current_consent_required on public.%I as restrictive for all to authenticated using ((select public.has_current_learner_consent())) with check ((select public.has_current_learner_consent()))',
      table_name
    );
  end loop;
end;
$$;

create function public.accept_learner_consent(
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
     or nullif(claims ->> 'email', '') is null then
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

create function public.complete_learner_onboarding(
  p_expected_user_id uuid,
  p_draft_id text,
  p_responses jsonb,
  p_study_minutes integer,
  p_replace boolean default false,
  p_expected_draft_id text default null
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  setup public.learner_onboarding%rowtype;
begin
  if auth.uid() is null or auth.uid() is distinct from p_expected_user_id then
    raise exception 'Authenticated account changed' using errcode = '42501';
  end if;
  select * into setup from public.learner_onboarding
    where user_id = auth.uid() for update;
  if not found or setup.terms_version is distinct from 1
     or setup.privacy_policy_version is distinct from 1
     or setup.terms_accepted_at is null or setup.privacy_accepted_at is null
     or setup.age_declaration_at is null
     or setup.age_declaration is distinct from 'over16_or_guardian_consent' then
    raise exception 'Current consent required' using errcode = '42501';
  end if;
  if p_draft_id is null or length(p_draft_id) not between 1 and 64
     or p_study_minutes is null or p_study_minutes not in (5, 10, 15, 30)
     or jsonb_typeof(p_responses) is distinct from 'object' then
    raise exception 'Invalid onboarding draft' using errcode = '22023';
  end if;
  if not (p_responses ?& array['goal', 'level', 'time', 'referral'])
     or exists (
        select 1 from jsonb_each(p_responses) a
        where a.key not in ('goal', 'level', 'time', 'referral')
           or jsonb_typeof(a.value) <> 'string'
           or length(btrim(a.value #>> '{}')) not between 1 and 160
     ) or (p_responses ->> 'time') is distinct from (p_study_minutes::text || ' phút/ngày') then
    raise exception 'Invalid survey answers' using errcode = '22023';
  end if;
  if setup.completed_draft_id = p_draft_id then return; end if;
  if (setup.onboarding_completed_at is not null or setup.legacy_learning)
     and (p_replace is not true
          or setup.completed_draft_id is distinct from p_expected_draft_id) then
    raise exception 'Onboarding profile already exists' using errcode = '23505';
  end if;

  update public.learner_onboarding set
    completed_draft_id = p_draft_id,
    responses = p_responses,
    study_minutes = p_study_minutes,
    onboarding_completed_at = coalesce(onboarding_completed_at, now()),
    updated_at = now()
  where user_id = setup.user_id;
end;
$$;

revoke all on function public.accept_learner_consent(uuid, integer, integer, text)
  from public, anon, authenticated;
revoke all on function public.complete_learner_onboarding(uuid, text, jsonb, integer, boolean, text)
  from public, anon, authenticated;
grant execute on function public.accept_learner_consent(uuid, integer, integer, text) to authenticated;
grant execute on function public.complete_learner_onboarding(uuid, text, jsonb, integer, boolean, text)
  to authenticated;

commit;
