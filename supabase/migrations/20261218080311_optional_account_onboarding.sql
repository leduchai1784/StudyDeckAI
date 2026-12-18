-- PREPARED LOCALLY ONLY. Apply before the Google-first optional-survey client.
-- Additive state on the existing owner-scoped table; old completion RPCs remain.
begin;

alter table public.learner_onboarding
  add column if not exists onboarding_status text not null default 'not_started'
    check (onboarding_status in ('not_started','in_progress','completed','skipped')),
  add column if not exists survey_draft_id text,
  add column if not exists survey_draft_responses jsonb not null default '{}'
    check (jsonb_typeof(survey_draft_responses) = 'object'),
  add column if not exists survey_skipped_questions text[] not null default '{}'
    check (survey_skipped_questions <@ array['goal','level','time','priority']::text[]),
  add column if not exists survey_revision bigint not null default 0 check (survey_revision >= 0),
  add column if not exists survey_operation_id text,
  add column if not exists survey_last_action text;

create or replace function studydeck_private.valid_optional_onboarding(
  answers jsonb, skipped text[], final_state boolean
) returns boolean language plpgsql immutable set search_path = '' as $$
declare
  answer record;
  question text;
begin
  if jsonb_typeof(answers) is distinct from 'object' or skipped is null
     or octet_length(answers::text) > 2048
     or not skipped <@ array['goal','level','time','priority']::text[]
     or exists(select 1 from unnest(skipped) s where s is null)
     or cardinality(skipped) <> (select count(distinct s) from unnest(skipped) s)
  then return false; end if;
  for answer in select key,value from jsonb_each(answers) loop
    question := case when answer.key='practice_priority' then 'priority' else answer.key end;
    if answer.key not in ('goal','level','time','practice_priority') or question=any(skipped)
       or jsonb_typeof(answer.value) <> 'string'
       or length(btrim(answer.value #>> '{}')) not between 1 and 160
    then return false; end if;
    if answer.key='goal' and answer.value #>> '{}' not in
      ('Cơ hội nghề nghiệp & Thăng tiến','Luyện thi chứng chỉ quốc tế','Du lịch & Định cư nước ngoài',
       'Giao tiếp hàng ngày trôi chảy','Phát triển bản thân & Rèn luyện trí não') then return false; end if;
    if answer.key='level' and answer.value #>> '{}' not in
      ('Mới bắt đầu hoàn toàn','Biết một vài từ cơ bản','Giao tiếp được câu đơn giản','Tự tin nói nhiều chủ đề')
      then return false; end if;
    if answer.key='time' and answer.value #>> '{}' not in
        ('5 phút/ngày','10 phút/ngày','15 phút/ngày','30 phút/ngày') then return false; end if;
    if answer.key='practice_priority' and answer.value #>> '{}' not in
        ('vocabulary','grammar','listening','speaking','reading','writing','no_preference')
    then return false; end if;
  end loop;
  return not final_state or
    (select count(*) from jsonb_object_keys(answers)) + cardinality(skipped) = 4;
end;
$$;
revoke all on function studydeck_private.valid_optional_onboarding(jsonb,text[],boolean)
  from public, anon, authenticated;

-- Do not rewrite historical answers, study time, consent, scores or legacy flags.
-- NOT VALID preserves pre-existing historical exceptions; new writes are checked.
alter table public.learner_onboarding drop constraint if exists completed_onboarding_has_answers;
alter table public.learner_onboarding add constraint completed_onboarding_has_answers check (
  onboarding_completed_at is null or (
    completed_draft_id is not null and length(completed_draft_id) between 1 and 64 and (
      studydeck_private.valid_onboarding(responses,study_minutes) or (
        onboarding_version >= 4 and onboarding_status in ('completed','skipped')
        and studydeck_private.valid_optional_onboarding(responses,survey_skipped_questions,true)
        and study_minutes is not distinct from case when responses ? 'time'
          then split_part(responses->>'time',' ',1)::integer else null end
      )
    )
  )
) not valid;

create or replace function studydeck_private.has_learning_progress(account_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.learning_logs where user_id=account_id
      and (duration_seconds > 0 or is_correct is not null))
    or exists(select 1 from public.quiz_results where user_id=account_id
      and completed_at is not null and total_questions > 0)
    or exists(select 1 from public.listening_results where user_id=account_id
      and completed_at is not null and correct_count is not null)
    or exists(select 1 from public.reading_results where user_id=account_id
      and completed_at is not null and total_questions > 0)
    or exists(select 1 from public.writing_submissions where user_id=account_id
      and length(btrim(content)) > 0)
    or exists(select 1 from public.speaking_practice_records where user_id=account_id
      and (nullif(audio_url,'') is not null or nullif(user_transcript,'') is not null));
$$;
revoke all on function studydeck_private.has_learning_progress(uuid) from public,anon,authenticated;

create or replace function public.get_learner_setup(p_expected_user_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  account_id uuid := auth.uid();
  setup public.learner_onboarding%rowtype;
begin
  if account_id is null or account_id is distinct from p_expected_user_id
     or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
    raise exception 'Authenticated account required' using errcode='42501';
  end if;
  select * into setup from public.learner_onboarding where user_id=account_id;
  return coalesce(to_jsonb(setup),'{}'::jsonb) || jsonb_build_object(
    'user_id',account_id,'verified_learning_progress',
    studydeck_private.has_learning_progress(account_id));
end;
$$;
revoke all on function public.get_learner_setup(uuid) from public,anon,authenticated;
grant execute on function public.get_learner_setup(uuid) to authenticated;

create or replace function public.save_learner_setup(
  p_expected_user_id uuid, p_draft_id text, p_responses jsonb,
  p_skipped_questions text[], p_action text, p_expected_revision bigint,
  p_replace boolean default false, p_expected_draft_id text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  account_id uuid := auth.uid();
  setup public.learner_onboarding%rowtype;
  operation_id text := p_draft_id || ':' || p_action;
  minutes integer;
begin
  if account_id is null or account_id is distinct from p_expected_user_id
     or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
    raise exception 'Authenticated account changed' using errcode='42501';
  end if;
  select * into setup from public.learner_onboarding where user_id=account_id for update;
  if not found or not public.has_current_learner_consent() then
    raise exception 'Current consent required' using errcode='42501';
  end if;
  if p_draft_id is null or length(p_draft_id) not between 1 and 64
     or p_action is null or p_action not in ('draft','complete','skip')
     or p_expected_revision is null or p_expected_revision < 0
     or not studydeck_private.valid_optional_onboarding(p_responses,p_skipped_questions,p_action<>'draft')
     or (p_action='skip' and p_responses <> '{}'::jsonb)
     or (p_action='complete' and p_responses = '{}'::jsonb) then
    raise exception 'Invalid optional onboarding' using errcode='22023';
  end if;
  -- Idempotent retry precedes the revision check (lost HTTP acknowledgement).
  if setup.survey_operation_id=operation_id then
    if setup.survey_draft_responses is distinct from p_responses
       or setup.survey_skipped_questions is distinct from p_skipped_questions then
      raise exception 'Draft identity reused with different answers' using errcode='22023';
    end if;
    return;
  end if;
  if setup.survey_revision <> p_expected_revision then
    raise exception 'Survey changed on another session; reload required' using errcode='40001';
  end if;
  if (setup.onboarding_completed_at is not null
      or studydeck_private.has_learning_progress(account_id)) and
      (p_action='draft' or p_replace is not true
       or setup.completed_draft_id is distinct from p_expected_draft_id) then
    raise exception 'Onboarding profile already exists' using errcode='23505';
  end if;
  minutes := case when p_responses ? 'time'
    then split_part(p_responses->>'time',' ',1)::integer else null end;
  update public.learner_onboarding set
    onboarding_status=case p_action when 'draft' then 'in_progress'
      when 'skip' then 'skipped' else 'completed' end,
    survey_draft_id=p_draft_id, survey_draft_responses=p_responses,
    survey_skipped_questions=p_skipped_questions,
    survey_revision=survey_revision+1, survey_operation_id=operation_id,
    survey_last_action=p_action, onboarding_version=4,
    completed_draft_id=case when p_action='draft' then completed_draft_id else p_draft_id end,
    responses=case when p_action='draft' then responses else p_responses end,
    study_minutes=case when p_action='draft' then study_minutes else minutes end,
    preferred_skills=case when p_action='draft' then preferred_skills
      when not p_responses ? 'practice_priority' then null
      when p_responses->>'practice_priority'='no_preference' then array[]::text[]
      else array[p_responses->>'practice_priority'] end,
    onboarding_completed_at=case when p_action='draft' then onboarding_completed_at
      else coalesce(onboarding_completed_at,now()) end,
    updated_at=now()
  where user_id=account_id;
end;
$$;
revoke all on function public.save_learner_setup(uuid,text,jsonb,text[],text,bigint,boolean,text)
  from public,anon,authenticated;
grant execute on function public.save_learner_setup(uuid,text,jsonb,text[],text,bigint,boolean,text)
  to authenticated;

-- Old released clients still write through the unchanged completion RPCs.
-- Keep new metadata coherent without rewriting existing learners at migration time.
create or replace function studydeck_private.track_legacy_onboarding_completion()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.onboarding_completed_at is not null
      and new.survey_revision=old.survey_revision
      and (new.completed_draft_id is distinct from old.completed_draft_id
        or new.responses is distinct from old.responses) then
    new.onboarding_status := 'completed';
    new.survey_draft_id := null;
    new.survey_draft_responses := '{}'::jsonb;
    new.survey_skipped_questions := array[]::text[];
    new.survey_revision := old.survey_revision+1;
    new.survey_operation_id := null;
    new.survey_last_action := null;
  end if;
  return new;
end;
$$;
revoke all on function studydeck_private.track_legacy_onboarding_completion() from public,anon,authenticated;
drop trigger if exists track_legacy_onboarding_completion on public.learner_onboarding;
create trigger track_legacy_onboarding_completion
  before update of completed_draft_id,responses,onboarding_completed_at on public.learner_onboarding
  for each row execute function studydeck_private.track_legacy_onboarding_completion();

comment on column public.learner_onboarding.onboarding_status is
  'Optional survey status. Existing timestamps and real study activity still establish returning learners.';
notify pgrst,'reload schema';
commit;
