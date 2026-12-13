-- Disposable PGlite fixture ONLY. Never run against production or real Auth users.
begin;
create function pg_temp.check_consent(ok boolean, label text) returns void
language plpgsql as $$ begin
  if ok is distinct from true then raise exception 'Consent assertion failed: %', label; end if;
end $$;

-- Upgrade fixture has real local activity but no invented consent.
select pg_temp.check_consent((select count(*)=1 from public.learning_logs
  where user_id='11111111-1111-4111-8111-111111111111'), 'legacy history exists');
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","email":"legacy@example.test"}',true);
select pg_temp.check_consent(not public.has_current_learner_consent(), 'legacy flag is not consent');
select pg_temp.check_consent((select count(*)=0 from public.learning_logs), 'unconsented legacy history hidden');
do $$ begin
  begin
    perform public.accept_learner_consent('11111111-1111-4111-8111-111111111111',2,1,'over16_or_guardian_consent');
    raise exception 'Unsupported consent version accepted';
  exception when invalid_parameter_value then null; end;
end $$;
select pg_temp.check_consent(not public.has_current_learner_consent(), 'rejected version does not grant consent');

-- Explicit simulated acceptance in this fixture, never a live user declaration.
select public.accept_learner_consent('11111111-1111-4111-8111-111111111111',1,1,'over16_or_guardian_consent');
select pg_temp.check_consent(public.has_current_learner_consent(), 'current consent recognized');
select pg_temp.check_consent((select count(*)=1 from public.learning_logs), 'legacy history visible after acceptance');
select pg_temp.check_consent((select responses is null and onboarding_completed_at is null
  from public.learner_onboarding), 'acceptance does not invent survey completion');
reset role;

-- Simulate stored version drift to exercise fail-closed policy recognition.
update public.learner_onboarding set terms_version=0
  where user_id='11111111-1111-4111-8111-111111111111';
set local role authenticated;
select pg_temp.check_consent(not public.has_current_learner_consent(), 'stored version mismatch denied');
select pg_temp.check_consent((select count(*)=0 from public.learning_logs), 'version mismatch hides private learning');
reset role;
select pg_temp.check_consent((select count(*)=1 from public.learning_logs
  where user_id='11111111-1111-4111-8111-111111111111'), 'denial did not delete history');

-- First-consent collision: never merge another account by email or leave a
-- half-created profile/consent. Purely synthetic fixtures, rolled back below.
update public.users set email='consent-collision@example.test'
  where id='11111111-1111-4111-8111-111111111111';
insert into auth.users(id,email) values
  ('44444444-4444-4444-8444-444444444444','consent-collision@example.test');
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"44444444-4444-4444-8444-444444444444","email":"consent-collision@example.test"}',true);
do $$ begin
  begin
    perform public.accept_learner_consent('44444444-4444-4444-8444-444444444444',1,1,'over16_or_guardian_consent');
    raise exception 'First consent silently merged colliding profiles';
  exception when unique_violation then null; end;
end $$;
select pg_temp.check_consent(not public.has_current_learner_consent(), 'failed consent did not grant access');
select pg_temp.check_consent((select count(*)=0 from public.learner_onboarding), 'failed consent left no partial row');
reset role;
select pg_temp.check_consent((select count(*)=0 from public.users
  where id='44444444-4444-4444-8444-444444444444'), 'failed consent left no partial profile');
select pg_temp.check_consent((select full_name='Retained name' from public.users
  where id='11111111-1111-4111-8111-111111111111'), 'collision did not overwrite old profile');
rollback;
