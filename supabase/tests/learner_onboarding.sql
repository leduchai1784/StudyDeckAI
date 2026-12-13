-- Run against a disposable database after applying the migrations.
begin;

insert into auth.users (id, email) values
  ('67e86769-93b6-42cd-b4ff-e901837b5a01', 'onboarding-one@example.test'),
  ('67e86769-93b6-42cd-b4ff-e901837b5a02', 'onboarding-two@example.test');

set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"67e86769-93b6-42cd-b4ff-e901837b5a01","email":"onboarding-one@example.test"}', true);

do $$
declare
  owner_id uuid := '67e86769-93b6-42cd-b4ff-e901837b5a01';
  other_id uuid := '67e86769-93b6-42cd-b4ff-e901837b5a02';
  answers jsonb := '{"goal":"Du lịch & Khám phá","level":"Mới bắt đầu hoàn toàn","time":"15 phút/ngày","referral":"TikTok"}';
  consent_at timestamptz;
begin
  if public.has_current_learner_consent() then
    raise exception 'Consent incorrectly granted before acceptance';
  end if;
  begin
    insert into public.learning_logs(user_id, activity_type)
      values (owner_id, 'lesson_view');
    raise exception 'Activity insert succeeded without consent';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.complete_learner_onboarding(owner_id, 'draft-one', answers, 15);
    raise exception 'Completion succeeded before consent';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.accept_learner_consent(other_id, 1, 1, 'over16_or_guardian_consent');
    raise exception 'Consent accepted for another account';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.accept_learner_consent(owner_id, 0, 1, 'over16_or_guardian_consent');
    raise exception 'Old consent version accepted';
  exception when invalid_parameter_value then null;
  end;

  perform public.accept_learner_consent(owner_id, 1, 1, 'over16_or_guardian_consent');
  if not public.has_current_learner_consent() then
    raise exception 'Current consent was not recognized';
  end if;
  insert into public.learning_logs(user_id, activity_type)
    values (owner_id, 'lesson_view');
  begin
    insert into public.learning_logs(user_id, activity_type)
      values (other_id, 'lesson_view');
    raise exception 'Activity insert succeeded for another account';
  exception when insufficient_privilege then null;
  end;
  select terms_accepted_at into consent_at from public.learner_onboarding where user_id = owner_id;
  perform public.accept_learner_consent(owner_id, 1, 1, 'over16_or_guardian_consent');
  if not exists (select 1 from public.learner_onboarding
      where user_id = owner_id and terms_accepted_at = consent_at and age_declaration_at is not null) then
    raise exception 'Missing consent or retry changed acceptance';
  end if;
  if not exists (select 1 from public.users where id = owner_id) then
    raise exception 'Account profile was not created';
  end if;

  begin
    perform public.complete_learner_onboarding(owner_id, 'bad-draft', answers, 5);
    raise exception 'Inconsistent study time accepted';
  exception when invalid_parameter_value then null;
  end;
  perform public.complete_learner_onboarding(owner_id, 'draft-one', answers, 15);
  perform public.complete_learner_onboarding(owner_id, 'draft-one', answers, 15);
  begin
    perform public.complete_learner_onboarding(owner_id, 'draft-two', answers, 15);
    raise exception 'Unconfirmed overwrite succeeded';
  exception when unique_violation then null;
  end;
  perform public.complete_learner_onboarding(owner_id, 'draft-two', answers, 15, true, 'draft-one');
  begin
    perform public.complete_learner_onboarding(owner_id, 'draft-three', answers, 15, true, 'draft-one');
    raise exception 'Concurrent overwrite succeeded';
  exception when unique_violation then null;
  end;
  if (select count(*) from public.learner_onboarding) <> 1 then
    raise exception 'Expected exactly one onboarding row';
  end if;

  begin
    update public.learner_onboarding set study_minutes = 30 where user_id = owner_id;
    raise exception 'Direct update bypassed RPC checks';
  exception when insufficient_privilege then null;
  end;
end;
$$;

select set_config('request.jwt.claims',
  '{"sub":"67e86769-93b6-42cd-b4ff-e901837b5a02","email":"onboarding-two@example.test"}', true);
do $$
begin
  if exists (select 1 from public.learner_onboarding) then
    raise exception 'Cross-account onboarding read succeeded';
  end if;
end;
$$;

set local role anon;
do $$
begin
  begin
    perform 1 from public.learner_onboarding;
    raise exception 'Anonymous onboarding read succeeded';
  exception when insufficient_privilege then null;
  end;
end;
$$;

rollback;
