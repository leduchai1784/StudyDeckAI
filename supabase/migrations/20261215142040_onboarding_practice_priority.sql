-- Owner-authorized coordinated Flutter/Cloud change: four questions, Google auth.
-- Reuse preferred_skills; retain existing referral records and old RPC callers.
-- No learner-row backfill. Rollback on any failed contract/security assertion.
begin;

create or replace function studydeck_private.valid_onboarding(answers jsonb, minutes integer)
returns boolean language plpgsql immutable set search_path = '' as $$
begin
  if jsonb_typeof(answers) is distinct from 'object'
     or minutes is null or minutes not in (5,10,15,30) then return false; end if;
  if not answers ?& array['goal','level','time']
     or exists(select 1 from jsonb_each(answers) a
       where jsonb_typeof(a.value) <> 'string'
         or length(btrim(a.value #>> '{}')) not between 1 and 160)
     or (answers->>'time') is distinct from minutes::text || U&' ph\00fat/ng\00e0y'
  then return false; end if;
  if answers ? 'practice_priority' then
    return not exists(select 1 from jsonb_object_keys(answers) k
        where k not in ('goal','level','time','practice_priority'))
      and answers->>'practice_priority' in
        ('vocabulary','grammar','listening','speaking','reading','writing','no_preference');
  end if;
  return answers ? 'referral'
    and not exists(select 1 from jsonb_object_keys(answers) k
      where k not in ('goal','level','time','referral'));
end;
$$;
revoke all on function studydeck_private.valid_onboarding(jsonb,integer)
  from public, anon, authenticated;
grant execute on function studydeck_private.valid_onboarding(jsonb,integer) to service_role;

create or replace function public.complete_learner_onboarding_priority(
  p_expected_user_id uuid, p_draft_id text, p_responses jsonb,
  p_study_minutes integer, p_replace boolean default false,
  p_expected_draft_id text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  account_id uuid := auth.uid();
  priority text := p_responses->>'practice_priority';
begin
  if account_id is null or account_id is distinct from p_expected_user_id
     or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
    raise exception 'Authenticated account changed' using errcode='42501';
  end if;
  if priority is null or not studydeck_private.valid_onboarding(p_responses,p_study_minutes) then
    raise exception 'Invalid practice priority draft' using errcode='22023';
  end if;
  -- Existing RPC retains consent, row lock, idempotency and explicit conflict checks.
  perform public.complete_learner_onboarding(p_expected_user_id,p_draft_id,p_responses,
    p_study_minutes,p_replace,p_expected_draft_id);
  update public.learner_onboarding
    set preferred_skills=case when priority='no_preference' then array[]::text[] else array[priority] end,
        onboarding_version=3
    where user_id=account_id;
end;
$$;
revoke all on function public.complete_learner_onboarding_priority(uuid,text,jsonb,integer,boolean,text)
  from public, anon, authenticated;
grant execute on function public.complete_learner_onboarding_priority(uuid,text,jsonb,integer,boolean,text)
  to authenticated;
comment on function public.complete_learner_onboarding_priority(uuid,text,jsonb,integer,boolean,text) is
  'Four questions: first three unchanged, final stable practice_priority; preferred_skills reused. Referral is never populated from a skill.';

-- Do not mark new schemas accepted by modifying any existing learner.
do $$ begin
  if exists(select 1 from public.learner_onboarding where onboarding_completed_at is not null
      and not studydeck_private.valid_onboarding(responses,study_minutes)) then
    raise exception 'Existing completed onboarding fails compatibility';
  end if;
end $$;
notify pgrst, 'reload schema';
commit;
