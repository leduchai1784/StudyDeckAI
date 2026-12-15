-- PROPOSAL ONLY. Owner approval + private backup required before execution.
-- Exact target: StudyDeckAI / sxrbxlsuuqidjrpgzxwb / Free.
-- Run once in Dashboard SQL Editor after verifying project; NOT db push.
-- Contains migration ledger writes so existing source versions are not replayed.
begin;
set local lock_timeout='5s';
set local statement_timeout='120s';
do $$ begin
  if array(select version from supabase_migrations.schema_migrations order by version)
    is distinct from array['20261212044447','20261212150900','20261212160000','20261214033009']::text[] then
    raise exception 'Migration ledger changed: stop and re-audit'; end if;
  if to_regclass('studydeck_private.question_answer_keys') is not null
    or exists(select 1 from information_schema.columns where table_schema='public' and column_name='review_status') then
    raise exception 'Pending schema already exists: stop and re-audit'; end if;
end $$;
-- Short maintenance window: block concurrent public-table writes while hashing.
do $$ declare t record; begin
  for t in select tablename from pg_tables where schemaname='public' order by tablename loop
    execute format('lock table public.%I in share row exclusive mode',t.tablename);
  end loop;
end $$;
create temporary table phase3_preservation(
  table_name text primary key,row_count bigint,content_sha256 text
) on commit drop;
do $$ declare t record; n bigint; h text; begin
  for t in select tablename from pg_tables where schemaname='public' order by tablename loop
    execute format('select count(*),encode(sha256(convert_to(coalesce(string_agg((to_jsonb(x)-array[''review_status'',''score_origin''])::text,E''\n'' order by (to_jsonb(x)-array[''review_status'',''score_origin''])::text),''''),''UTF8'')),''hex'') from public.%I x',t.tablename) into n,h;
    insert into phase3_preservation values(t.tablename,n,h);
  end loop;
end $$;
-- SOURCE: 20261212161000_approved_catalog_access.sql
-- Phase 3 additive catalog access gate; depends on the initial schema.
-- CLI-created file resequenced after pending onboarding/profile migrations.
-- Existing rows become pending, never silently approved. Review before rollout.
-- Recovery: retain columns/status; roll forward policies after review, never
-- bypass RLS. Validation/tests: supabase/tests/phase3.sql. No production apply.
do $$
declare t text; predicate text;
begin
  foreach t in array array[
    'courses','lessons','vocabulary','quizzes','questions','eduwords',
    'listening_tests','listening_sections','listening_questions',
    'dictation_exercises','dictation_sentences','ipa_categories','ipa_questions',
    'reading_tests','reading_passages','reading_questions','speaking_topics','speaking_questions'
  ] loop
    execute format('alter table public.%I add column review_status text not null default ''pending'' check (review_status in (''pending'',''approved'',''rejected''))', t);
    predicate := 'review_status = ''approved''';
    predicate := predicate || case t
      when 'lessons' then ' and exists (select 1 from public.courses p where p.id = course_id)'
      when 'vocabulary' then ' and (lesson_id is null or exists (select 1 from public.lessons p where p.id = lesson_id))'
      when 'quizzes' then ' and (lesson_id is null or exists (select 1 from public.lessons p where p.id = lesson_id))'
      when 'questions' then ' and exists (select 1 from public.quizzes p where p.id = quiz_id)'
      when 'listening_sections' then ' and exists (select 1 from public.listening_tests p where p.id = test_id)'
      when 'listening_questions' then ' and exists (select 1 from public.listening_sections p where p.id = section_id)'
      when 'dictation_sentences' then ' and exists (select 1 from public.dictation_exercises p where p.id = exercise_id)'
      when 'ipa_questions' then ' and exists (select 1 from public.ipa_categories p where p.id = category_id)'
      when 'reading_passages' then ' and exists (select 1 from public.reading_tests p where p.id = test_id)'
      when 'reading_questions' then ' and exists (select 1 from public.reading_passages p where p.id = passage_id)'
      when 'speaking_questions' then ' and exists (select 1 from public.speaking_topics p where p.id = topic_id)'
      else '' end;
    execute format('create policy approved_catalog_required on public.%I as restrictive for select to anon, authenticated using (%s)', t, predicate);
  end loop;
end;
$$;

-- SOURCE: 20261213120638_assessment_security_remediation.sql
-- Phase 3.6 LOCAL draft. Never applied to Cloud by this task.
-- Depends on all earlier migrations, including approved_catalog_access.
-- Keep legacy columns/rows for non-destructive upgrade; quarantine their grants.

create table studydeck_private.question_answer_keys (
  question_id uuid primary key references public.questions(id) on delete restrict,
  correct_answer text not null
);
create table studydeck_private.reading_answer_keys (
  question_id text primary key references public.reading_questions(id) on delete restrict,
  correct_answer text,
  explanation text
);
create table studydeck_private.listening_answer_keys (
  question_id text primary key references public.listening_questions(id) on delete restrict,
  correct_answer text not null,
  alternative_answers jsonb,
  explanation text,
  transcript_evidence text
);
create table studydeck_private.listening_transcripts (
  section_id text primary key references public.listening_sections(id) on delete restrict,
  full_transcript text
);
insert into studydeck_private.question_answer_keys select id,correct_answer from public.questions;
insert into studydeck_private.reading_answer_keys select id,correct_answer,explanation from public.reading_questions;
insert into studydeck_private.listening_answer_keys
  select id,correct_answer,alternative_answers,explanation,transcript_evidence from public.listening_questions;
insert into studydeck_private.listening_transcripts select id,full_transcript from public.listening_sections;

-- Table-level REVOKE alone does not remove independent legacy column grants.
do $$ declare t text; columns text; begin
  foreach t in array array['questions','reading_questions','listening_questions','listening_sections','reading_results'] loop
    select string_agg(quote_ident(a.attname),',') into columns
      from pg_attribute a where a.attrelid=('public.'||t)::regclass and a.attnum>0 and not a.attisdropped;
    execute format('revoke select (%s),insert (%s),update (%s) on public.%I from public,anon,authenticated',columns,columns,columns,t);
  end loop;
end $$;

-- Explicit column grants: SELECT * and composite-row conversions fail closed.
revoke all on public.questions, public.reading_questions, public.listening_questions,
  public.listening_sections from anon, authenticated;
grant select(id,quiz_id,vocabulary_id,question_type,content,options,review_status)
  on public.questions to anon,authenticated;
grant select(id,passage_id,question_number,question_type,question_text,group_html,
  group_id,question_html,block_config,created_at,review_status)
  on public.reading_questions to anon,authenticated;
grant select(id,section_id,question_number,question_type,question_text,options,
  audio_timestamp_seconds,review_status) on public.listening_questions to anon,authenticated;
grant select(id,test_id,part_number,section_title,section_instruction,audio_url,created_at,review_status)
  on public.listening_sections to anon,authenticated;

-- Public DTO projection obeys existing parent/approval RLS. No scorer joins.
create view public.public_questions with (security_invoker=true,security_barrier=true) as
select id as question_id,question_type::text as question_type,content as question_text,
  options as question_options,'{}'::jsonb as display_metadata from public.questions;
grant select on public.public_questions to anon,authenticated;

-- Reject structured scoring material inside public JSON payloads as well.
create function public.question_payload_is_public(payload jsonb) returns boolean
language plpgsql immutable set search_path='' as $$
declare item record; value jsonb;
begin
  if payload is null then return true; end if;
  if jsonb_typeof(payload)='object' then
    for item in select * from jsonb_each(payload) loop
      if lower(item.key) in ('correct_answer','correctanswer','answer_key','answerkey',
        'accepted_answers','alternative_answers','is_correct','iscorrect','correct',
        'answer_evidence','scoring_rules','private_rubric','transcript_evidence',
        'correct_option_ids','correct_answers','answer_explanation','private_transcript',
        'full_transcript','transcript','rubric')
        or not public.question_payload_is_public(item.value) then return false; end if;
    end loop;
  elsif jsonb_typeof(payload)='array' then
    for value in select * from jsonb_array_elements(payload) loop
      if not public.question_payload_is_public(value) then return false; end if;
    end loop;
  end if;
  return payload <> '"SCORER_ONLY"'::jsonb;
end $$;
revoke all on function public.question_payload_is_public(jsonb) from public,anon,authenticated;
grant execute on function public.question_payload_is_public(jsonb) to anon,authenticated,service_role;
-- Restrictive policy quarantines unsafe legacy payloads without deleting them.
create policy no_keys_in_question_options on public.questions as restrictive for select
  to anon,authenticated using (public.question_payload_is_public(options));
create policy no_keys_in_listening_options on public.listening_questions as restrictive for select
  to anon,authenticated using (public.question_payload_is_public(options));
create policy no_keys_in_reading_config on public.reading_questions as restrictive for select
  to anon,authenticated using (public.question_payload_is_public(block_config));

-- Preserve existing results, explicitly distinguishing untrusted legacy scores.
alter table public.reading_results add column score_origin text not null
  default 'legacy_client_unverified' check (score_origin in ('legacy_client_unverified','server_exact_v1'));
revoke all on public.reading_results from public,anon,authenticated;
grant select on public.reading_results to authenticated;

-- Scoring opt-in is server-only. No existing content is silently approved.
create table studydeck_private.reading_scoring_tests (
  test_id text primary key references public.reading_tests(id) on delete restrict,
  content_version text not null check (content_version ~ '^[0-9]+[.][0-9]+[.][0-9]+$'),
  enabled boolean not null default false
);
create table studydeck_private.reading_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete restrict,
  test_id text not null references public.reading_tests(id) on delete restrict,
  submission_key uuid not null,
  content_version text not null,
  question_snapshot jsonb not null check(jsonb_typeof(question_snapshot)='object'),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now()+interval '1 hour'),
  submitted_answers jsonb,
  result_id uuid unique references public.reading_results(id) on delete restrict,
  unique(user_id,submission_key)
);
create index reading_attempts_test_idx on studydeck_private.reading_attempts(test_id);

do $$ declare t text; begin
  foreach t in array array['question_answer_keys','reading_answer_keys','listening_answer_keys',
    'listening_transcripts','reading_scoring_tests','reading_attempts'] loop
    execute format('alter table studydeck_private.%I enable row level security',t);
    execute format('revoke all on studydeck_private.%I from public,anon,authenticated',t);
    execute format('grant select,insert,update on studydeck_private.%I to service_role',t);
  end loop;
end $$;

create function public.begin_reading_attempt(p_test_id text,p_submission_key uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare owner_id uuid:=auth.uid(); cfg studydeck_private.reading_scoring_tests%rowtype;
  existing studydeck_private.reading_attempts%rowtype; snapshot jsonb; attempt_id uuid;
begin
  if owner_id is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
     or not public.has_current_learner_consent() then
    raise exception 'Authenticated consent required' using errcode='42501'; end if;
  if p_submission_key is null or p_test_id is null or length(p_test_id)>128 then
    raise exception 'Invalid attempt input' using errcode='22023'; end if;
  -- Serialize per owner, including same-key concurrent creation.
  perform 1 from public.users where id=owner_id for update;
  select * into existing from studydeck_private.reading_attempts
    where user_id=owner_id and submission_key=p_submission_key;
  if found then
    if existing.test_id is distinct from p_test_id then
      raise exception 'Submission key conflict' using errcode='23505'; end if;
    return existing.id;
  end if;
  select * into cfg from studydeck_private.reading_scoring_tests
    where test_id=p_test_id and enabled;
  if not found or not exists(select 1 from public.reading_tests where id=p_test_id and review_status='approved') then
    raise exception 'Scoring unavailable' using errcode='55000'; end if;
  if exists(select 1 from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
    left join studydeck_private.reading_answer_keys k on k.question_id=q.id
    where p.test_id=p_test_id and (q.review_status<>'approved' or p.review_status<>'approved'
      or nullif(btrim(k.correct_answer),'') is null
      or q.question_type not in ('tfng','fill-blank','multiple-choice','matching-heading'))) then
    raise exception 'Unsupported or incomplete scoring content' using errcode='55000'; end if;
  select jsonb_object_agg(q.id,k.correct_answer) into snapshot
    from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
    join studydeck_private.reading_answer_keys k on k.question_id=q.id where p.test_id=p_test_id;
  if snapshot is null or (select count(*) from jsonb_object_keys(snapshot))>200 then
    raise exception 'Invalid question set' using errcode='55000'; end if;
  insert into studydeck_private.reading_attempts(user_id,test_id,submission_key,content_version,question_snapshot)
    values(owner_id,p_test_id,p_submission_key,cfg.content_version,snapshot) returning id into attempt_id;
  return attempt_id;
end $$;

create function public.submit_reading_answers(p_attempt_id uuid,p_answers jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare owner_id uuid:=auth.uid(); attempt studydeck_private.reading_attempts%rowtype;
  awarded integer; total integer; stored public.reading_results%rowtype;
begin
  if owner_id is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
     or not public.has_current_learner_consent() then
    raise exception 'Authenticated consent required' using errcode='42501'; end if;
  if p_answers is null or jsonb_typeof(p_answers)<>'object' or octet_length(p_answers::text)>65536 then
    raise exception 'Invalid answers' using errcode='22023'; end if;
  select * into attempt from studydeck_private.reading_attempts
    where id=p_attempt_id and user_id=owner_id for update;
  if not found then raise exception 'Attempt unavailable' using errcode='42501'; end if;
  if exists(select 1 from jsonb_each(p_answers) a where not(attempt.question_snapshot ? a.key)
    or jsonb_typeof(a.value)<>'string' or length(a.value#>>'{}')>512) then
    raise exception 'Invalid answer fields' using errcode='22023'; end if;
  if attempt.result_id is not null then
    if attempt.submitted_answers is distinct from p_answers then
      raise exception 'Submission replay conflict' using errcode='23505'; end if;
    select * into stored from public.reading_results where id=attempt.result_id and user_id=owner_id;
  else
    perform 1 from studydeck_private.reading_scoring_tests c
      where c.test_id=attempt.test_id and c.enabled and c.content_version=attempt.content_version for share;
    if not found or attempt.expires_at<now()
      or not exists(select 1 from public.reading_tests where id=attempt.test_id and review_status='approved')
      or exists(select 1 from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
        where attempt.question_snapshot ? q.id and (q.review_status<>'approved' or p.review_status<>'approved')) then
      raise exception 'Attempt expired or content revoked' using errcode='55000'; end if;
    select count(*)::integer,count(*) filter(where lower(btrim(p_answers->>k.key))=lower(btrim(k.value)))::integer
      into total,awarded from jsonb_each_text(attempt.question_snapshot) k;
    insert into public.reading_results(user_id,test_id,score,total_questions,band_score,
      time_spent_seconds,user_answers,score_origin)
    values(owner_id,attempt.test_id,awarded,total,null,
      greatest(0,extract(epoch from now()-attempt.created_at)::integer),p_answers,'server_exact_v1') returning * into stored;
    update studydeck_private.reading_attempts set submitted_answers=p_answers,result_id=stored.id where id=attempt.id;
  end if;
  return jsonb_build_object('result_id',stored.id,'score',stored.score,'total_questions',stored.total_questions,
    'band_score',stored.band_score,'score_origin',stored.score_origin);
end $$;
revoke all on function public.begin_reading_attempt(text,uuid),public.submit_reading_answers(uuid,jsonb)
  from public,anon,authenticated;
grant execute on function public.begin_reading_attempt(text,uuid),public.submit_reading_answers(uuid,jsonb)
  to authenticated;
comment on column public.reading_results.score_origin is
  'Legacy values retained as unverified; trusted server results only via authenticated submission RPC.';

-- SOURCE: 20261214160822_phase3_assessment_finalization.sql
-- LOCAL proposal. Apply only after owner approves this exact package and backup.
-- Requires pending catalog + assessment remediation migrations. No rows deleted.

-- Current UI draft v2 has six answers. Keep legacy v1 rows/drafts valid and
-- reuse the existing profile columns/RPC, without inventing placement results.
alter table public.learner_onboarding drop constraint learner_onboarding_study_minutes_check;
alter table public.learner_onboarding add constraint learner_onboarding_study_minutes_check
  check(study_minutes in (5,10,15,30,60));
create or replace function studydeck_private.valid_onboarding(answers jsonb,minutes integer)
returns boolean language plpgsql immutable set search_path='' as $$
declare skills text[]; formats text[];
begin
  if jsonb_typeof(answers) is distinct from 'object' or minutes is null
    or minutes not in (5,10,15,30,60) or exists(select 1 from jsonb_each(answers) a
      where jsonb_typeof(a.value)<>'string' or length(btrim(a.value#>>'{}')) not between 1 and 160)
    or (answers->>'time') is distinct from minutes::text||' phút/ngày' then return false; end if;
  if answers ?& array['goal','level','time','referral']
    and not exists(select 1 from jsonb_object_keys(answers) k where k not in ('goal','level','time','referral')) then
    return minutes in (5,10,15,30);
  end if;
  if not (answers ?& array['goal','level','target','skills','time','preferences'])
    or exists(select 1 from jsonb_object_keys(answers) k where k not in ('goal','level','target','skills','time','preferences'))
    or answers->>'goal' not in ('Chinh phục IELTS','Giao tiếp tiếng Anh','Công việc','Du học','Nâng cao trình độ')
    or answers->>'level' not in ('A1','A2','B1','B2','C1','C2','Chưa xác định') then return false; end if;
  if answers->>'goal'='Chinh phục IELTS' then
    if (answers->>'target') !~ '^IELTS ([4-8][.][05]|9[.]0)$' then return false; end if;
  elsif answers->>'target' not in ('A1','A2','B1','B2','C1','C2') then return false; end if;
  skills:=string_to_array(answers->>'skills',' · ');
  formats:=string_to_array(answers->>'preferences',' · ');
  return skills <@ array['Vocabulary','Grammar','Listening','Reading','Writing','Speaking']::text[]
    and formats <@ array['Flashcards','Quizzes and exercises','AI conversations','In-depth lessons']::text[]
    and cardinality(skills) between 1 and 6 and cardinality(formats) between 1 and 4
    and cardinality(skills)=(select count(distinct s) from unnest(skills) s)
    and cardinality(formats)=(select count(distinct s) from unnest(formats) s);
end $$;

create or replace function public.complete_learner_onboarding(
  p_expected_user_id uuid,p_draft_id text,p_responses jsonb,p_study_minutes integer,
  p_replace boolean default false,p_expected_draft_id text default null)
returns void language plpgsql security definer set search_path='' as $$
declare account_id uuid:=auth.uid(); setup public.learner_onboarding%rowtype; v2 boolean;
begin
  if account_id is null or account_id is distinct from p_expected_user_id
    or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
    raise exception 'Authenticated account changed' using errcode='42501'; end if;
  select * into setup from public.learner_onboarding where user_id=account_id for update;
  if not found or not public.has_current_learner_consent() then
    raise exception 'Current consent required' using errcode='42501'; end if;
  if p_draft_id is null or length(p_draft_id) not between 1 and 64
    or not studydeck_private.valid_onboarding(p_responses,p_study_minutes) then
    raise exception 'Invalid onboarding draft' using errcode='22023'; end if;
  if setup.completed_draft_id=p_draft_id then
    if setup.responses is distinct from p_responses or setup.study_minutes is distinct from p_study_minutes then
      raise exception 'Draft identity reused with different answers' using errcode='22023'; end if;
    return;
  end if;
  if (setup.onboarding_completed_at is not null or setup.legacy_learning)
    and (p_replace is not true or setup.completed_draft_id is distinct from p_expected_draft_id) then
    raise exception 'Onboarding profile already exists' using errcode='23505'; end if;
  v2:=p_responses ? 'target';
  update public.learner_onboarding set completed_draft_id=p_draft_id,responses=p_responses,study_minutes=p_study_minutes,
    onboarding_version=case when v2 then 2 else 1 end,
    target_ielts_band=case when v2 and p_responses->>'goal'='Chinh phục IELTS' then substring(p_responses->>'target' from 7)::numeric end,
    target_cefr_level=case when v2 and p_responses->>'goal'<>'Chinh phục IELTS' then p_responses->>'target' end,
    preferred_skills=case when v2 then array(select lower(s) from unnest(string_to_array(p_responses->>'skills',' · ')) with ordinality x(s,n) order by n) end,
    onboarding_completed_at=coalesce(onboarding_completed_at,now()),updated_at=now()
    where user_id=account_id;
end $$;

-- Cover camelCase/underscore variants in existing restrictive JSON policies.
create or replace function public.question_payload_is_public(payload jsonb) returns boolean
language plpgsql immutable set search_path='' as $$
declare item record; v jsonb; normalized text;
begin
  if payload is null then return true; end if;
  if jsonb_typeof(payload)='object' then
    for item in select * from jsonb_each(payload) loop
      normalized:=lower(regexp_replace(item.key,'[^a-zA-Z0-9]','','g'));
      if normalized in ('correctanswer','correctanswers','correctindex','correctoptionids','answer','answerkey',
        'acceptedanswers','alternativeanswers','iscorrect','correct','answerevidence','scoringrules',
        'privaterubric','transcriptevidence','explanation','answerexplanation','privatetranscript',
        'fulltranscript','transcript','rubric','targettext','targetword')
        or not public.question_payload_is_public(item.value) then return false; end if;
    end loop;
  elsif jsonb_typeof(payload)='array' then
    for v in select * from jsonb_array_elements(payload) loop
      if not public.question_payload_is_public(v) then return false; end if;
    end loop;
  end if;
  return payload <> '"SCORER_ONLY"'::jsonb;
end $$;

-- Retain owner-published demo releases without relabelling translations approved.
-- Exact namespace/hash allowlist: client roles cannot create/edit these releases.
create function studydeck_private.demo_release(p_topic text,p_description text)
returns boolean language plpgsql immutable set search_path='' as $$
declare d jsonb; expected text;
begin
  expected := case p_topic
    when 'studydeck.catalog.v1.cefr' then 'a6e3db9ddd761dc7760da756c3ee5c86490e8b4614448ba1929d05316ae4b48d'
    when 'studydeck.catalog.v1.ielts_legacy' then '6de32e5a3af4b2a66fd1af809499c76e664a55375b1d4a159dbfdc0e40bdd945'
    when 'studydeck.catalog.v1.ielts_open' then '4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb'
    when 'studydeck.catalog.v1.grammar' then '5d30e555af7044bf4bab32ccdf08f19cfe2eda762961081a28bc119003aa7821'
    else null end;
  if expected is null then return false; end if;
  d:=p_description::jsonb;
  return coalesce(d->>'format'='studydeck.catalog.release.v1' and d->>'state'='ready'
    and d->>'source_sha256'=expected
    and d->>'authorization'='Owner explicitly confirms ownership and requests upload in chat on 2026-12-14',false);
exception when invalid_text_representation then return false;
end $$;
revoke all on function studydeck_private.demo_release(text,text) from public,anon,authenticated;
grant usage on schema studydeck_private to anon,authenticated;
grant execute on function studydeck_private.demo_release(text,text) to anon,authenticated;

alter policy approved_catalog_required on public.courses using
  (review_status='approved' or (review_status='pending' and studydeck_private.demo_release(topic,description)));
alter policy approved_catalog_required on public.lessons using
  ((review_status='approved' or (review_status='pending' and exists
    (select 1 from public.courses c where c.id=course_id and studydeck_private.demo_release(c.topic,c.description))))
    and exists(select 1 from public.courses c where c.id=course_id));
alter policy approved_catalog_required on public.vocabulary using
  ((review_status='approved' or (review_status='pending' and exists
    (select 1 from public.lessons l join public.courses c on c.id=l.course_id
      where l.id=lesson_id and studydeck_private.demo_release(c.topic,c.description))))
    and (lesson_id is null or exists(select 1 from public.lessons l where l.id=lesson_id)));

-- Raw lesson content can contain grammar answer keys. Preserve it in-place but
-- remove table AND independent column SELECT; expose a recursive public DTO.
revoke select on public.lessons from public,anon,authenticated;
do $$ declare cols text; begin
  select string_agg(quote_ident(attname),',') into cols from pg_attribute
    where attrelid='public.lessons'::regclass and attnum>0 and not attisdropped;
  execute format('revoke select (%s) on public.lessons from public,anon,authenticated',cols);
end $$;
grant select(id,course_id,title,order_index,created_at,review_status) on public.lessons to anon,authenticated;

create function studydeck_private.public_lesson_json(p jsonb) returns jsonb
language plpgsql immutable set search_path='' as $$
declare result jsonb; item record;
begin
  if jsonb_typeof(p)='object' then
    result:='{}';
    for item in select * from jsonb_each(p) loop
      if lower(regexp_replace(item.key,'[^a-zA-Z0-9]','','g')) not in
        ('correctindex','correctanswer','correctanswers','answer','answerkey','acceptedanswers',
         'alternativeanswers','iscorrect','explanation','answerexplanation','transcript',
         'fulltranscript','transcriptevidence','targettext','targetword','rubric','scoringrules') then
        result:=result||jsonb_build_object(item.key,studydeck_private.public_lesson_json(item.value));
      end if;
    end loop;
    return result;
  elsif jsonb_typeof(p)='array' then
    select coalesce(jsonb_agg(studydeck_private.public_lesson_json(value) order by ord),'[]') into result
      from jsonb_array_elements(p) with ordinality x(value,ord);
    return result;
  end if;
  return p;
end $$;
revoke all on function studydeck_private.public_lesson_json(jsonb) from public,anon,authenticated;

create function studydeck_private.catalog_json(p text) returns jsonb
language plpgsql immutable set search_path='' as $$
begin return p::jsonb;
exception when invalid_text_representation then return null;
end $$;
revoke all on function studydeck_private.catalog_json(text) from public,anon,authenticated;

create function public.get_catalog_lessons(p_course_id uuid,p_offset integer default 0,p_limit integer default 10)
returns jsonb language plpgsql security definer set search_path='' as $$
declare rows jsonb;
begin
  if p_course_id is null or p_offset is null or p_limit is null or p_offset<0 or p_offset>10000
    or p_limit<1 or p_limit>50 then raise exception 'Invalid page' using errcode='22023'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'order_index',x.order_index,
    'content',studydeck_private.public_lesson_json(studydeck_private.catalog_json(x.content))::text) order by x.order_index,x.id),'[]')
    into rows from (select l.id,l.order_index,l.content from public.lessons l
    join public.courses c on c.id=l.course_id where c.id=p_course_id
    and (c.review_status='approved' or (c.review_status='pending' and studydeck_private.demo_release(c.topic,c.description)))
    and (l.review_status='approved' or (l.review_status='pending' and studydeck_private.demo_release(c.topic,c.description)))
    order by l.order_index,l.id offset p_offset limit p_limit) x;
  return rows;
end $$;
revoke all on function public.get_catalog_lessons(uuid,integer,integer) from public,anon,authenticated;
grant execute on function public.get_catalog_lessons(uuid,integer,integer) to anon,authenticated;

-- Extend the existing private attempt ledger, rather than another attempt table.
-- Legacy name retained for compatibility; reading API wrappers below reuse it.
alter table studydeck_private.reading_attempts alter column test_id drop not null;
alter table studydeck_private.reading_attempts add column assessment_kind text not null default 'reading'
  check(assessment_kind in ('reading','listening','quiz','grammar','dictation','ipa'));
alter table studydeck_private.reading_attempts add column resource_id text;
alter table studydeck_private.reading_attempts add column unit_id text;
alter table studydeck_private.reading_attempts add column review_snapshot jsonb;
alter table studydeck_private.reading_attempts add column trusted_outcome jsonb;
alter table studydeck_private.reading_attempts add column submitted_at timestamptz;
alter table studydeck_private.reading_attempts add constraint reading_attempt_resource
  check((assessment_kind='reading' and test_id is not null) or
        (assessment_kind<>'reading' and test_id is null and resource_id is not null));

-- Block self-awarded results, including standalone INSERT/UPDATE column grants.
do $$ declare t text; cols text; begin
  foreach t in array array['quiz_results','quiz_answers','reading_results','listening_results',
    'dictation_submissions','writing_submissions','speaking_practice_records','learning_logs'] loop
    select string_agg(quote_ident(attname),',') into cols from pg_attribute
      where attrelid=('public.'||t)::regclass and attnum>0 and not attisdropped;
    execute format('revoke insert,update,delete on public.%I from public,anon,authenticated',t);
    execute format('revoke insert (%s),update (%s) on public.%I from public,anon,authenticated',cols,cols,t);
  end loop;
end $$;
-- Activity reports remain self-reported events, never authoritative correctness.
grant insert(user_id,activity_type,reference_id,duration_seconds) on public.learning_logs to authenticated;
alter table public.listening_results add column score_origin text not null default 'legacy_client_unverified'
  check(score_origin in ('legacy_client_unverified','server_exact_v1'));

-- Sentence/IPA practice also receives its target only after submission.
revoke select on public.dictation_sentences,public.ipa_questions from public,anon,authenticated;
do $$ declare t text; cols text; begin
  foreach t in array array['dictation_sentences','ipa_questions'] loop
    select string_agg(quote_ident(attname),',') into cols from pg_attribute
      where attrelid=('public.'||t)::regclass and attnum>0 and not attisdropped;
    execute format('revoke select (%s) on public.%I from public,anon,authenticated',cols,t);
  end loop;
end $$;
grant select(id,exercise_id,sentence_number,hint,audio_url,time_start,time_end,review_status)
  on public.dictation_sentences to anon,authenticated;
grant select(id,category_id,word_a,ipa_a,meaning_a,word_b,ipa_b,meaning_b,review_status)
  on public.ipa_questions to anon,authenticated;
alter table public.quiz_results add column score_origin text not null default 'legacy_client_unverified'
  check(score_origin in ('legacy_client_unverified','server_exact_v1'));

-- Server-only source builder. Never exposed as an RPC and never receives owner ID.
create function studydeck_private.assessment_source(p_kind text,p_id text,p_unit text default null)
returns jsonb language plpgsql set search_path='' as $$
declare keys jsonb; transcripts jsonb:='{}'; payload jsonb; item jsonb; cfg text;
begin
  if p_kind='reading' then
    select content_version into cfg from studydeck_private.reading_scoring_tests
      where test_id=p_id and enabled;
    if cfg is null or not exists(select 1 from public.reading_tests where id=p_id and review_status='approved')
      or exists(select 1 from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
        where p.test_id=p_id and (p.review_status<>'approved' or q.review_status<>'approved'
          or q.question_type not in ('tfng','fill-blank','multiple-choice','matching-heading')
          or not public.question_payload_is_public(q.block_config))) then
      raise exception 'Scoring unavailable' using errcode='55000'; end if;
    select jsonb_object_agg(q.id,jsonb_build_object('answer',k.correct_answer,'explanation',k.explanation,
      'prompt',q.question_text,'display',q.block_config))
      into keys from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
      left join studydeck_private.reading_answer_keys k on k.question_id=q.id where p.test_id=p_id;
  elsif p_kind='listening' then
    if not exists(select 1 from public.listening_tests where id=p_id and is_published and review_status='approved')
      or exists(select 1 from public.listening_sections s join public.listening_questions q on q.section_id=s.id
        where s.test_id=p_id and (s.review_status<>'approved' or q.review_status<>'approved'
          or q.question_type not in ('fill-blank','multiple-choice','tfng','matching-heading','gapFill','multipleChoice','matching')
          or not public.question_payload_is_public(q.options))) then
      raise exception 'Scoring unavailable' using errcode='55000'; end if;
    select jsonb_object_agg(q.id,jsonb_build_object('answer',k.correct_answer,'alternatives',k.alternative_answers,
      'explanation',k.explanation,'transcript_evidence',k.transcript_evidence,'prompt',q.question_text,'options',q.options)) into keys
      from public.listening_questions q join public.listening_sections s on s.id=q.section_id
      left join studydeck_private.listening_answer_keys k on k.question_id=q.id where s.test_id=p_id;
    select coalesce(jsonb_object_agg(s.id,t.full_transcript),'{}') into transcripts
      from public.listening_sections s left join studydeck_private.listening_transcripts t on t.section_id=s.id
      where s.test_id=p_id;
  elsif p_kind='quiz' then
    if not exists(select 1 from public.quizzes z where z.id::text=p_id and z.review_status='approved'
      and z.created_by='system' and (z.lesson_id is null or exists(select 1 from public.lessons l
      join public.courses c on c.id=l.course_id where l.id=z.lesson_id and l.review_status='approved' and c.review_status='approved')))
      or exists(select 1 from public.questions where quiz_id::text=p_id and
        (review_status<>'approved' or question_type not in ('multiple_choice','fill_blank')
          or not public.question_payload_is_public(options))) then
      raise exception 'Scoring unavailable' using errcode='55000'; end if;
    select jsonb_object_agg(q.id::text,jsonb_build_object('answer',k.correct_answer,'prompt',q.content,'options',q.options)) into keys
      from public.questions q left join studydeck_private.question_answer_keys k on k.question_id=q.id
      where q.quiz_id::text=p_id;
  elsif p_kind='dictation' then
    if not exists(select 1 from public.dictation_exercises where id=p_id and review_status='approved')
      or exists(select 1 from public.dictation_sentences where exercise_id=p_id and review_status<>'approved') then
      raise exception 'Scoring unavailable' using errcode='55000'; end if;
    select jsonb_object_agg(id::text,jsonb_build_object('answer',target_text,'prompt',hint,
      'audio_url',audio_url,'time_start',time_start,'time_end',time_end,'explanation',translation_vi)) into keys
      from public.dictation_sentences where exercise_id=p_id;
  elsif p_kind='ipa' then
    if not exists(select 1 from public.ipa_categories where id=p_id and review_status='approved')
      or exists(select 1 from public.ipa_questions where category_id=p_id and review_status<>'approved') then
      raise exception 'Scoring unavailable' using errcode='55000'; end if;
    select jsonb_object_agg(id,jsonb_build_object('answer',target_word,'prompt',word_a||' / '||word_b)) into keys
      from public.ipa_questions where category_id=p_id;
  elsif p_kind='grammar' then
    select studydeck_private.catalog_json(l.content)->'payload' into payload from public.lessons l join public.courses c on c.id=l.course_id
      where c.topic='studydeck.catalog.v1.grammar' and studydeck_private.catalog_json(l.content)->>'external_id'=p_id
      and (c.review_status='approved' or (c.review_status='pending' and studydeck_private.demo_release(c.topic,c.description)))
      and (l.review_status='approved' or (l.review_status='pending' and studydeck_private.demo_release(c.topic,c.description)));
    if payload is null or p_unit is null then raise exception 'Scoring unavailable' using errcode='55000'; end if;
    select value into item from jsonb_array_elements(payload->'subtopics') where value->>'id'=p_unit;
    if item is null then raise exception 'Scoring unavailable' using errcode='55000'; end if;
    if exists(select 1 from jsonb_array_elements(item->'questions') q where
      jsonb_typeof(q->'correctIndex')<>'number' or (q->>'correctIndex')::integer<0
      or (q->>'correctIndex')::integer>=jsonb_array_length(q->'options')) then
      raise exception 'Unsupported scoring content' using errcode='55000'; end if;
    select jsonb_object_agg(q->>'id',jsonb_build_object('answer',q->>'correctIndex','explanation',q->>'explanation',
      'prompt',q->>'questionText','options',q->'options'))
      into keys from jsonb_array_elements(item->'questions') q;
  else raise exception 'Unsupported assessment' using errcode='22023'; end if;
  if keys is null or (select count(*) from jsonb_object_keys(keys)) not between 1 and 1000
    or exists(select 1 from jsonb_each(keys) k where nullif(btrim(k.value->>'answer'),'') is null
      or (k.value->'alternatives' is not null and k.value->'alternatives'<>'null'::jsonb and
          jsonb_typeof(k.value->'alternatives')<>'array')) then
    raise exception 'Incomplete scoring content' using errcode='55000'; end if;
  return jsonb_build_object('questions',keys,'transcripts',transcripts,'version',coalesce(cfg,'1.0.0'));
end $$;
revoke all on function studydeck_private.assessment_source(text,text,text) from public,anon,authenticated;

create function public.begin_assessment_attempt(p_kind text,p_resource_id text,p_submission_key uuid,p_unit_id text default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare owner_id uuid:=auth.uid(); a studydeck_private.reading_attempts%rowtype; src jsonb; snapshot jsonb; new_id uuid;
begin
  if owner_id is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
    or not public.has_current_learner_consent() then raise exception 'Authenticated consent required' using errcode='42501'; end if;
  if p_submission_key is null or p_kind is null or p_kind not in ('reading','listening','quiz','grammar','dictation','ipa')
    or p_resource_id is null or length(p_resource_id) not between 1 and 128
    or (p_unit_id is not null and length(p_unit_id) not between 1 and 128)
    or (p_kind<>'grammar' and p_unit_id is not null) then raise exception 'Invalid attempt' using errcode='22023'; end if;
  perform 1 from public.users where id=owner_id for update;
  select * into a from studydeck_private.reading_attempts where user_id=owner_id and submission_key=p_submission_key;
  if found then
    if a.assessment_kind<>p_kind or coalesce(a.resource_id,a.test_id)<>p_resource_id or a.unit_id is distinct from p_unit_id then
      raise exception 'Submission key conflict' using errcode='23505'; end if;
    return a.id;
  end if;
  if (select count(*) from studydeck_private.reading_attempts where user_id=owner_id
    and created_at>now()-interval '1 hour')>=60 then raise exception 'Attempt limit reached' using errcode='54000'; end if;
  src:=studydeck_private.assessment_source(p_kind,p_resource_id,p_unit_id);
  select jsonb_object_agg(key,value->'answer') into snapshot from jsonb_each(src->'questions');
  insert into studydeck_private.reading_attempts(user_id,test_id,resource_id,assessment_kind,unit_id,
    submission_key,content_version,question_snapshot,review_snapshot)
    values(owner_id,case when p_kind='reading' then p_resource_id end,p_resource_id,p_kind,p_unit_id,
      p_submission_key,src->>'version',snapshot,src) returning id into new_id;
  return new_id;
end $$;

create function public.submit_assessment_answers(p_attempt_id uuid,p_answers jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare owner_id uuid:=auth.uid(); a studydeck_private.reading_attempts%rowtype; src jsonb;
  total integer; awarded integer; new_result_id uuid; elapsed integer; outcome jsonb;
begin
  if owner_id is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
    or not public.has_current_learner_consent() then raise exception 'Authenticated consent required' using errcode='42501'; end if;
  if p_answers is null or jsonb_typeof(p_answers)<>'object' or octet_length(p_answers::text)>65536 then
    raise exception 'Invalid answers' using errcode='22023'; end if;
  select * into a from studydeck_private.reading_attempts where id=p_attempt_id and user_id=owner_id for update;
  if not found then raise exception 'Attempt unavailable' using errcode='42501'; end if;
  if exists(select 1 from jsonb_each(p_answers) x where not(a.question_snapshot ? x.key)
    or jsonb_typeof(x.value)<>'string' or length(x.value#>>'{}')>512) then raise exception 'Invalid answer fields' using errcode='22023'; end if;
  if a.trusted_outcome is not null then
    if a.submitted_answers is distinct from p_answers then raise exception 'Replay conflict' using errcode='23505'; end if;
    return a.trusted_outcome;
  end if;
  if a.expires_at<=now() then raise exception 'Attempt expired' using errcode='55000'; end if;
  src:=studydeck_private.assessment_source(a.assessment_kind,coalesce(a.resource_id,a.test_id),a.unit_id);
  if a.review_snapshot is distinct from src then raise exception 'Content changed' using errcode='55000'; end if;
  select count(*)::integer,count(*) filter(where lower(btrim(p_answers->>k.key))=lower(btrim(k.value->>'answer'))
    or exists(select 1 from jsonb_array_elements_text(case when jsonb_typeof(k.value->'alternatives')='array'
      then k.value->'alternatives' else '[]'::jsonb end) alt where lower(btrim(alt))=lower(btrim(p_answers->>k.key))))::integer
    into total,awarded from jsonb_each(src->'questions') k;
  elapsed:=greatest(0,extract(epoch from now()-a.created_at)::integer);
  if a.assessment_kind='reading' then
    insert into public.reading_results(user_id,test_id,score,total_questions,band_score,time_spent_seconds,user_answers,score_origin)
      values(owner_id,a.test_id,awarded,total,null,elapsed,p_answers,'server_exact_v1') returning id into new_result_id;
  elsif a.assessment_kind='listening' then
    insert into public.listening_results(user_id,test_id,correct_count,total_count,band_score,duration_seconds,user_answers,score_origin)
      values(owner_id,a.resource_id,awarded,total,null,elapsed,p_answers,'server_exact_v1') returning id into new_result_id;
  elsif a.assessment_kind='quiz' then
    insert into public.quiz_results(user_id,quiz_id,score,total_questions,correct_count,started_at,completed_at,score_origin)
      values(owner_id,a.resource_id::uuid,100.0*awarded/total,total,awarded,a.created_at,now(),'server_exact_v1') returning id into new_result_id;
    insert into public.quiz_answers(quiz_id,quiz_result_id,question_id,user_answer,is_correct)
      select a.resource_id::uuid,new_result_id,k.key::uuid,p_answers->>k.key,
        coalesce(lower(btrim(p_answers->>k.key))=lower(btrim(k.value->>'answer')),false) from jsonb_each(src->'questions') k;
  else new_result_id:=a.id; -- Grammar result stays in the existing private attempt ledger.
  end if;
  outcome:=jsonb_build_object('result_id',new_result_id,'score',awarded,'total_questions',total,'band_score',null,'score_origin','server_exact_v1');
  update studydeck_private.reading_attempts set submitted_answers=p_answers,trusted_outcome=outcome,submitted_at=now(),
    result_id=case when a.assessment_kind='reading' then new_result_id else null end where id=a.id;
  return outcome;
end $$;

create function public.get_assessment_review(p_attempt_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare a studydeck_private.reading_attempts%rowtype; owner_id uuid:=auth.uid();
begin
  if owner_id is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
    or not public.has_current_learner_consent() then raise exception 'Authenticated consent required' using errcode='42501'; end if;
  select * into a from studydeck_private.reading_attempts where id=p_attempt_id and user_id=owner_id;
  if not found or a.submitted_at is null or a.trusted_outcome is null then raise exception 'Review unavailable' using errcode='42501'; end if;
  -- Recheck withdrawal/version before exposing even a previously submitted snapshot.
  if a.review_snapshot is distinct from studydeck_private.assessment_source(a.assessment_kind,coalesce(a.resource_id,a.test_id),a.unit_id) then
    raise exception 'Review content changed' using errcode='55000'; end if;
  return jsonb_build_object('attempt_id',a.id,'questions',a.review_snapshot->'questions',
    'transcripts',a.review_snapshot->'transcripts','submitted_answers',a.submitted_answers);
end $$;

-- Existing Reading client contract retained, now with the same submission/review gate.
create or replace function public.begin_reading_attempt(p_test_id text,p_submission_key uuid) returns uuid
language sql security invoker set search_path='' as $$
  select public.begin_assessment_attempt('reading',p_test_id,p_submission_key,null)
$$;
create or replace function public.submit_reading_answers(p_attempt_id uuid,p_answers jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
  if not exists(select 1 from studydeck_private.reading_attempts where id=p_attempt_id and user_id=auth.uid() and assessment_kind='reading') then
    raise exception 'Reading attempt unavailable' using errcode='42501'; end if;
  return public.submit_assessment_answers(p_attempt_id,p_answers);
end $$;

revoke all on function public.begin_assessment_attempt(text,text,uuid,text),public.submit_assessment_answers(uuid,jsonb),
  public.get_assessment_review(uuid) from public,anon,authenticated;
grant execute on function public.begin_assessment_attempt(text,text,uuid,text),public.submit_assessment_answers(uuid,jsonb),
  public.get_assessment_review(uuid) to authenticated;
comment on table studydeck_private.reading_attempts is 'Shared server-owned assessment attempt ledger; legacy name retained. No direct client access.';

-- Public catalog of server-eligible tests; never returns answer material.
create function public.list_server_assessments(p_kind text,p_offset integer default 0,p_limit integer default 20)
returns jsonb language plpgsql security definer set search_path='' as $$
declare rows jsonb;
begin
  if p_offset is null or p_limit is null or p_offset<0 or p_offset>10000 or p_limit not between 1 and 50 then
    raise exception 'Invalid page' using errcode='22023'; end if;
  if p_kind='reading' then
    select coalesce(jsonb_agg(to_jsonb(x)),'[]') into rows from (
      select t.id,t.title,t.total_questions from public.reading_tests t
      join studydeck_private.reading_scoring_tests s on s.test_id=t.id and s.enabled
      where t.review_status='approved' order by t.id offset p_offset limit p_limit) x;
  elsif p_kind='listening' then
    select coalesce(jsonb_agg(to_jsonb(x)),'[]') into rows from (
      select id,title,total_questions from public.listening_tests where review_status='approved' and is_published
      order by id offset p_offset limit p_limit) x;
  elsif p_kind='dictation' then
    select coalesce(jsonb_agg(to_jsonb(x)),'[]') into rows from (
      select id,title,total_sentences as total_questions from public.dictation_exercises where review_status='approved'
      order by id offset p_offset limit p_limit) x;
  elsif p_kind='ipa' then
    select coalesce(jsonb_agg(to_jsonb(x)),'[]') into rows from (
      select id,sound_pair_title as title,total_questions from public.ipa_categories where review_status='approved'
      order by id offset p_offset limit p_limit) x;
  else raise exception 'Unsupported assessment catalog' using errcode='22023'; end if;
  return rows;
end $$;

create function public.get_server_assessment(p_kind text,p_resource_id text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare questions jsonb; sections jsonb;
begin
  -- Eligibility and completeness validation is shared with the scorer.
  perform studydeck_private.assessment_source(p_kind,p_resource_id,null);
  if p_kind='reading' then
    select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'number',q.question_number,'prompt',q.question_text,
      'type',q.question_type,'options',q.block_config->'options') order by p.part_number,q.question_number),'[]')
      into questions from public.reading_questions q join public.reading_passages p on p.id=q.passage_id where p.test_id=p_resource_id;
    select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'body',content_html) order by part_number),'[]')
      into sections from public.reading_passages where test_id=p_resource_id;
  elsif p_kind='listening' then
    select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'number',q.question_number,'prompt',q.question_text,
      'type',q.question_type,'options',q.options) order by s.part_number,q.question_number),'[]') into questions
      from public.listening_questions q join public.listening_sections s on s.id=q.section_id where s.test_id=p_resource_id;
    select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',section_title,'body',section_instruction,'audio_url',audio_url)
      order by part_number),'[]') into sections from public.listening_sections where test_id=p_resource_id;
  elsif p_kind='dictation' then
    select coalesce(jsonb_agg(jsonb_build_object('id',id::text,'number',sentence_number,'prompt',hint,
      'audio_url',audio_url,'time_start',time_start,'time_end',time_end) order by sentence_number),'[]') into questions
      from public.dictation_sentences where exercise_id=p_resource_id;
    sections:='[]';
  elsif p_kind='ipa' then
    select coalesce(jsonb_agg(jsonb_build_object('id',id,'prompt',word_a||' / '||word_b,'options',jsonb_build_array(word_a,word_b)) order by id),'[]')
      into questions from public.ipa_questions where category_id=p_resource_id;
    sections:='[]';
  else raise exception 'Unsupported assessment' using errcode='22023'; end if;
  return jsonb_build_object('resource_id',p_resource_id,'kind',p_kind,'questions',questions,'sections',sections);
end $$;
revoke all on function public.list_server_assessments(text,integer,integer),public.get_server_assessment(text,text)
  from public,anon,authenticated;
grant execute on function public.list_server_assessments(text,integer,integer),public.get_server_assessment(text,text)
  to anon,authenticated;
-- Preserve every original field/row, excluding ONLY new review/provenance fields.
do $$ declare t record; n bigint; h text; begin
  for t in select * from phase3_preservation order by table_name loop
    execute format('select count(*),encode(sha256(convert_to(coalesce(string_agg((to_jsonb(x)-array[''review_status'',''score_origin''])::text,E''\n'' order by (to_jsonb(x)-array[''review_status'',''score_origin''])::text),''''),''UTF8'')),''hex'') from public.%I x',t.table_name) into n,h;
    if n<>t.row_count or h<>t.content_sha256 then
      raise exception 'Existing data changed: %; entire package rolls back',t.table_name; end if;
  end loop;
  if exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname in ('public','studydeck_private') and c.relkind='r' and not c.relrowsecurity) then
    raise exception 'RLS invariant failed'; end if;
  if has_column_privilege('anon','public.lessons','content','SELECT')
    or has_column_privilege('authenticated','public.reading_questions','correct_answer','SELECT')
    or has_column_privilege('authenticated','public.listening_sections','full_transcript','SELECT')
    or has_column_privilege('authenticated','public.reading_results','score','INSERT') then
    raise exception 'Assessment grant invariant failed'; end if;
end $$;
insert into supabase_migrations.schema_migrations(version,name,statements) values('20261212161000','approved_catalog_access',array[$phase3_source_358846569dc87a52$-- Phase 3 additive catalog access gate; depends on the initial schema.
-- CLI-created file resequenced after pending onboarding/profile migrations.
-- Existing rows become pending, never silently approved. Review before rollout.
-- Recovery: retain columns/status; roll forward policies after review, never
-- bypass RLS. Validation/tests: supabase/tests/phase3.sql. No production apply.
begin;
do $$
declare t text; predicate text;
begin
  foreach t in array array[
    'courses','lessons','vocabulary','quizzes','questions','eduwords',
    'listening_tests','listening_sections','listening_questions',
    'dictation_exercises','dictation_sentences','ipa_categories','ipa_questions',
    'reading_tests','reading_passages','reading_questions','speaking_topics','speaking_questions'
  ] loop
    execute format('alter table public.%I add column review_status text not null default ''pending'' check (review_status in (''pending'',''approved'',''rejected''))', t);
    predicate := 'review_status = ''approved''';
    predicate := predicate || case t
      when 'lessons' then ' and exists (select 1 from public.courses p where p.id = course_id)'
      when 'vocabulary' then ' and (lesson_id is null or exists (select 1 from public.lessons p where p.id = lesson_id))'
      when 'quizzes' then ' and (lesson_id is null or exists (select 1 from public.lessons p where p.id = lesson_id))'
      when 'questions' then ' and exists (select 1 from public.quizzes p where p.id = quiz_id)'
      when 'listening_sections' then ' and exists (select 1 from public.listening_tests p where p.id = test_id)'
      when 'listening_questions' then ' and exists (select 1 from public.listening_sections p where p.id = section_id)'
      when 'dictation_sentences' then ' and exists (select 1 from public.dictation_exercises p where p.id = exercise_id)'
      when 'ipa_questions' then ' and exists (select 1 from public.ipa_categories p where p.id = category_id)'
      when 'reading_passages' then ' and exists (select 1 from public.reading_tests p where p.id = test_id)'
      when 'reading_questions' then ' and exists (select 1 from public.reading_passages p where p.id = passage_id)'
      when 'speaking_questions' then ' and exists (select 1 from public.speaking_topics p where p.id = topic_id)'
      else '' end;
    execute format('create policy approved_catalog_required on public.%I as restrictive for select to anon, authenticated using (%s)', t, predicate);
  end loop;
end;
$$;
commit;$phase3_source_358846569dc87a52$]);
insert into supabase_migrations.schema_migrations(version,name,statements) values('20261213120638','assessment_security_remediation',array[$phase3_source_362bed28a143406e$-- Phase 3.6 LOCAL draft. Never applied to Cloud by this task.
-- Depends on all earlier migrations, including approved_catalog_access.
-- Keep legacy columns/rows for non-destructive upgrade; quarantine their grants.
begin;

create table studydeck_private.question_answer_keys (
  question_id uuid primary key references public.questions(id) on delete restrict,
  correct_answer text not null
);
create table studydeck_private.reading_answer_keys (
  question_id text primary key references public.reading_questions(id) on delete restrict,
  correct_answer text,
  explanation text
);
create table studydeck_private.listening_answer_keys (
  question_id text primary key references public.listening_questions(id) on delete restrict,
  correct_answer text not null,
  alternative_answers jsonb,
  explanation text,
  transcript_evidence text
);
create table studydeck_private.listening_transcripts (
  section_id text primary key references public.listening_sections(id) on delete restrict,
  full_transcript text
);
insert into studydeck_private.question_answer_keys select id,correct_answer from public.questions;
insert into studydeck_private.reading_answer_keys select id,correct_answer,explanation from public.reading_questions;
insert into studydeck_private.listening_answer_keys
  select id,correct_answer,alternative_answers,explanation,transcript_evidence from public.listening_questions;
insert into studydeck_private.listening_transcripts select id,full_transcript from public.listening_sections;

-- Table-level REVOKE alone does not remove independent legacy column grants.
do $$ declare t text; columns text; begin
  foreach t in array array['questions','reading_questions','listening_questions','listening_sections','reading_results'] loop
    select string_agg(quote_ident(a.attname),',') into columns
      from pg_attribute a where a.attrelid=('public.'||t)::regclass and a.attnum>0 and not a.attisdropped;
    execute format('revoke select (%s),insert (%s),update (%s) on public.%I from public,anon,authenticated',columns,columns,columns,t);
  end loop;
end $$;

-- Explicit column grants: SELECT * and composite-row conversions fail closed.
revoke all on public.questions, public.reading_questions, public.listening_questions,
  public.listening_sections from anon, authenticated;
grant select(id,quiz_id,vocabulary_id,question_type,content,options,review_status)
  on public.questions to anon,authenticated;
grant select(id,passage_id,question_number,question_type,question_text,group_html,
  group_id,question_html,block_config,created_at,review_status)
  on public.reading_questions to anon,authenticated;
grant select(id,section_id,question_number,question_type,question_text,options,
  audio_timestamp_seconds,review_status) on public.listening_questions to anon,authenticated;
grant select(id,test_id,part_number,section_title,section_instruction,audio_url,created_at,review_status)
  on public.listening_sections to anon,authenticated;

-- Public DTO projection obeys existing parent/approval RLS. No scorer joins.
create view public.public_questions with (security_invoker=true,security_barrier=true) as
select id as question_id,question_type::text as question_type,content as question_text,
  options as question_options,'{}'::jsonb as display_metadata from public.questions;
grant select on public.public_questions to anon,authenticated;

-- Reject structured scoring material inside public JSON payloads as well.
create function public.question_payload_is_public(payload jsonb) returns boolean
language plpgsql immutable set search_path='' as $$
declare item record; value jsonb;
begin
  if payload is null then return true; end if;
  if jsonb_typeof(payload)='object' then
    for item in select * from jsonb_each(payload) loop
      if lower(item.key) in ('correct_answer','correctanswer','answer_key','answerkey',
        'accepted_answers','alternative_answers','is_correct','iscorrect','correct',
        'answer_evidence','scoring_rules','private_rubric','transcript_evidence',
        'correct_option_ids','correct_answers','answer_explanation','private_transcript',
        'full_transcript','transcript','rubric')
        or not public.question_payload_is_public(item.value) then return false; end if;
    end loop;
  elsif jsonb_typeof(payload)='array' then
    for value in select * from jsonb_array_elements(payload) loop
      if not public.question_payload_is_public(value) then return false; end if;
    end loop;
  end if;
  return payload <> '"SCORER_ONLY"'::jsonb;
end $$;
revoke all on function public.question_payload_is_public(jsonb) from public,anon,authenticated;
grant execute on function public.question_payload_is_public(jsonb) to anon,authenticated,service_role;
-- Restrictive policy quarantines unsafe legacy payloads without deleting them.
create policy no_keys_in_question_options on public.questions as restrictive for select
  to anon,authenticated using (public.question_payload_is_public(options));
create policy no_keys_in_listening_options on public.listening_questions as restrictive for select
  to anon,authenticated using (public.question_payload_is_public(options));
create policy no_keys_in_reading_config on public.reading_questions as restrictive for select
  to anon,authenticated using (public.question_payload_is_public(block_config));

-- Preserve existing results, explicitly distinguishing untrusted legacy scores.
alter table public.reading_results add column score_origin text not null
  default 'legacy_client_unverified' check (score_origin in ('legacy_client_unverified','server_exact_v1'));
revoke all on public.reading_results from public,anon,authenticated;
grant select on public.reading_results to authenticated;

-- Scoring opt-in is server-only. No existing content is silently approved.
create table studydeck_private.reading_scoring_tests (
  test_id text primary key references public.reading_tests(id) on delete restrict,
  content_version text not null check (content_version ~ '^[0-9]+[.][0-9]+[.][0-9]+$'),
  enabled boolean not null default false
);
create table studydeck_private.reading_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete restrict,
  test_id text not null references public.reading_tests(id) on delete restrict,
  submission_key uuid not null,
  content_version text not null,
  question_snapshot jsonb not null check(jsonb_typeof(question_snapshot)='object'),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now()+interval '1 hour'),
  submitted_answers jsonb,
  result_id uuid unique references public.reading_results(id) on delete restrict,
  unique(user_id,submission_key)
);
create index reading_attempts_test_idx on studydeck_private.reading_attempts(test_id);

do $$ declare t text; begin
  foreach t in array array['question_answer_keys','reading_answer_keys','listening_answer_keys',
    'listening_transcripts','reading_scoring_tests','reading_attempts'] loop
    execute format('alter table studydeck_private.%I enable row level security',t);
    execute format('revoke all on studydeck_private.%I from public,anon,authenticated',t);
    execute format('grant select,insert,update on studydeck_private.%I to service_role',t);
  end loop;
end $$;

create function public.begin_reading_attempt(p_test_id text,p_submission_key uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare owner_id uuid:=auth.uid(); cfg studydeck_private.reading_scoring_tests%rowtype;
  existing studydeck_private.reading_attempts%rowtype; snapshot jsonb; attempt_id uuid;
begin
  if owner_id is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
     or not public.has_current_learner_consent() then
    raise exception 'Authenticated consent required' using errcode='42501'; end if;
  if p_submission_key is null or p_test_id is null or length(p_test_id)>128 then
    raise exception 'Invalid attempt input' using errcode='22023'; end if;
  -- Serialize per owner, including same-key concurrent creation.
  perform 1 from public.users where id=owner_id for update;
  select * into existing from studydeck_private.reading_attempts
    where user_id=owner_id and submission_key=p_submission_key;
  if found then
    if existing.test_id is distinct from p_test_id then
      raise exception 'Submission key conflict' using errcode='23505'; end if;
    return existing.id;
  end if;
  select * into cfg from studydeck_private.reading_scoring_tests
    where test_id=p_test_id and enabled;
  if not found or not exists(select 1 from public.reading_tests where id=p_test_id and review_status='approved') then
    raise exception 'Scoring unavailable' using errcode='55000'; end if;
  if exists(select 1 from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
    left join studydeck_private.reading_answer_keys k on k.question_id=q.id
    where p.test_id=p_test_id and (q.review_status<>'approved' or p.review_status<>'approved'
      or nullif(btrim(k.correct_answer),'') is null
      or q.question_type not in ('tfng','fill-blank','multiple-choice','matching-heading'))) then
    raise exception 'Unsupported or incomplete scoring content' using errcode='55000'; end if;
  select jsonb_object_agg(q.id,k.correct_answer) into snapshot
    from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
    join studydeck_private.reading_answer_keys k on k.question_id=q.id where p.test_id=p_test_id;
  if snapshot is null or (select count(*) from jsonb_object_keys(snapshot))>200 then
    raise exception 'Invalid question set' using errcode='55000'; end if;
  insert into studydeck_private.reading_attempts(user_id,test_id,submission_key,content_version,question_snapshot)
    values(owner_id,p_test_id,p_submission_key,cfg.content_version,snapshot) returning id into attempt_id;
  return attempt_id;
end $$;

create function public.submit_reading_answers(p_attempt_id uuid,p_answers jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare owner_id uuid:=auth.uid(); attempt studydeck_private.reading_attempts%rowtype;
  awarded integer; total integer; stored public.reading_results%rowtype;
begin
  if owner_id is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
     or not public.has_current_learner_consent() then
    raise exception 'Authenticated consent required' using errcode='42501'; end if;
  if p_answers is null or jsonb_typeof(p_answers)<>'object' or octet_length(p_answers::text)>65536 then
    raise exception 'Invalid answers' using errcode='22023'; end if;
  select * into attempt from studydeck_private.reading_attempts
    where id=p_attempt_id and user_id=owner_id for update;
  if not found then raise exception 'Attempt unavailable' using errcode='42501'; end if;
  if exists(select 1 from jsonb_each(p_answers) a where not(attempt.question_snapshot ? a.key)
    or jsonb_typeof(a.value)<>'string' or length(a.value#>>'{}')>512) then
    raise exception 'Invalid answer fields' using errcode='22023'; end if;
  if attempt.result_id is not null then
    if attempt.submitted_answers is distinct from p_answers then
      raise exception 'Submission replay conflict' using errcode='23505'; end if;
    select * into stored from public.reading_results where id=attempt.result_id and user_id=owner_id;
  else
    perform 1 from studydeck_private.reading_scoring_tests c
      where c.test_id=attempt.test_id and c.enabled and c.content_version=attempt.content_version for share;
    if not found or attempt.expires_at<now()
      or not exists(select 1 from public.reading_tests where id=attempt.test_id and review_status='approved')
      or exists(select 1 from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
        where attempt.question_snapshot ? q.id and (q.review_status<>'approved' or p.review_status<>'approved')) then
      raise exception 'Attempt expired or content revoked' using errcode='55000'; end if;
    select count(*)::integer,count(*) filter(where lower(btrim(p_answers->>k.key))=lower(btrim(k.value)))::integer
      into total,awarded from jsonb_each_text(attempt.question_snapshot) k;
    insert into public.reading_results(user_id,test_id,score,total_questions,band_score,
      time_spent_seconds,user_answers,score_origin)
    values(owner_id,attempt.test_id,awarded,total,null,
      greatest(0,extract(epoch from now()-attempt.created_at)::integer),p_answers,'server_exact_v1') returning * into stored;
    update studydeck_private.reading_attempts set submitted_answers=p_answers,result_id=stored.id where id=attempt.id;
  end if;
  return jsonb_build_object('result_id',stored.id,'score',stored.score,'total_questions',stored.total_questions,
    'band_score',stored.band_score,'score_origin',stored.score_origin);
end $$;
revoke all on function public.begin_reading_attempt(text,uuid),public.submit_reading_answers(uuid,jsonb)
  from public,anon,authenticated;
grant execute on function public.begin_reading_attempt(text,uuid),public.submit_reading_answers(uuid,jsonb)
  to authenticated;
comment on column public.reading_results.score_origin is
  'Legacy values retained as unverified; trusted server results only via authenticated submission RPC.';
commit;$phase3_source_362bed28a143406e$]);
insert into supabase_migrations.schema_migrations(version,name,statements) values('20261214160822','phase3_assessment_finalization',array[$phase3_source_0849094086f61ea3$-- LOCAL proposal. Apply only after owner approves this exact package and backup.
-- Requires pending catalog + assessment remediation migrations. No rows deleted.
begin;

-- Current UI draft v2 has six answers. Keep legacy v1 rows/drafts valid and
-- reuse the existing profile columns/RPC, without inventing placement results.
alter table public.learner_onboarding drop constraint learner_onboarding_study_minutes_check;
alter table public.learner_onboarding add constraint learner_onboarding_study_minutes_check
  check(study_minutes in (5,10,15,30,60));
create or replace function studydeck_private.valid_onboarding(answers jsonb,minutes integer)
returns boolean language plpgsql immutable set search_path='' as $$
declare skills text[]; formats text[];
begin
  if jsonb_typeof(answers) is distinct from 'object' or minutes is null
    or minutes not in (5,10,15,30,60) or exists(select 1 from jsonb_each(answers) a
      where jsonb_typeof(a.value)<>'string' or length(btrim(a.value#>>'{}')) not between 1 and 160)
    or (answers->>'time') is distinct from minutes::text||' phút/ngày' then return false; end if;
  if answers ?& array['goal','level','time','referral']
    and not exists(select 1 from jsonb_object_keys(answers) k where k not in ('goal','level','time','referral')) then
    return minutes in (5,10,15,30);
  end if;
  if not (answers ?& array['goal','level','target','skills','time','preferences'])
    or exists(select 1 from jsonb_object_keys(answers) k where k not in ('goal','level','target','skills','time','preferences'))
    or answers->>'goal' not in ('Chinh phục IELTS','Giao tiếp tiếng Anh','Công việc','Du học','Nâng cao trình độ')
    or answers->>'level' not in ('A1','A2','B1','B2','C1','C2','Chưa xác định') then return false; end if;
  if answers->>'goal'='Chinh phục IELTS' then
    if (answers->>'target') !~ '^IELTS ([4-8][.][05]|9[.]0)$' then return false; end if;
  elsif answers->>'target' not in ('A1','A2','B1','B2','C1','C2') then return false; end if;
  skills:=string_to_array(answers->>'skills',' · ');
  formats:=string_to_array(answers->>'preferences',' · ');
  return skills <@ array['Vocabulary','Grammar','Listening','Reading','Writing','Speaking']::text[]
    and formats <@ array['Flashcards','Quizzes and exercises','AI conversations','In-depth lessons']::text[]
    and cardinality(skills) between 1 and 6 and cardinality(formats) between 1 and 4
    and cardinality(skills)=(select count(distinct s) from unnest(skills) s)
    and cardinality(formats)=(select count(distinct s) from unnest(formats) s);
end $$;

create or replace function public.complete_learner_onboarding(
  p_expected_user_id uuid,p_draft_id text,p_responses jsonb,p_study_minutes integer,
  p_replace boolean default false,p_expected_draft_id text default null)
returns void language plpgsql security definer set search_path='' as $$
declare account_id uuid:=auth.uid(); setup public.learner_onboarding%rowtype; v2 boolean;
begin
  if account_id is null or account_id is distinct from p_expected_user_id
    or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
    raise exception 'Authenticated account changed' using errcode='42501'; end if;
  select * into setup from public.learner_onboarding where user_id=account_id for update;
  if not found or not public.has_current_learner_consent() then
    raise exception 'Current consent required' using errcode='42501'; end if;
  if p_draft_id is null or length(p_draft_id) not between 1 and 64
    or not studydeck_private.valid_onboarding(p_responses,p_study_minutes) then
    raise exception 'Invalid onboarding draft' using errcode='22023'; end if;
  if setup.completed_draft_id=p_draft_id then
    if setup.responses is distinct from p_responses or setup.study_minutes is distinct from p_study_minutes then
      raise exception 'Draft identity reused with different answers' using errcode='22023'; end if;
    return;
  end if;
  if (setup.onboarding_completed_at is not null or setup.legacy_learning)
    and (p_replace is not true or setup.completed_draft_id is distinct from p_expected_draft_id) then
    raise exception 'Onboarding profile already exists' using errcode='23505'; end if;
  v2:=p_responses ? 'target';
  update public.learner_onboarding set completed_draft_id=p_draft_id,responses=p_responses,study_minutes=p_study_minutes,
    onboarding_version=case when v2 then 2 else 1 end,
    target_ielts_band=case when v2 and p_responses->>'goal'='Chinh phục IELTS' then substring(p_responses->>'target' from 7)::numeric end,
    target_cefr_level=case when v2 and p_responses->>'goal'<>'Chinh phục IELTS' then p_responses->>'target' end,
    preferred_skills=case when v2 then array(select lower(s) from unnest(string_to_array(p_responses->>'skills',' · ')) with ordinality x(s,n) order by n) end,
    onboarding_completed_at=coalesce(onboarding_completed_at,now()),updated_at=now()
    where user_id=account_id;
end $$;

-- Cover camelCase/underscore variants in existing restrictive JSON policies.
create or replace function public.question_payload_is_public(payload jsonb) returns boolean
language plpgsql immutable set search_path='' as $$
declare item record; v jsonb; normalized text;
begin
  if payload is null then return true; end if;
  if jsonb_typeof(payload)='object' then
    for item in select * from jsonb_each(payload) loop
      normalized:=lower(regexp_replace(item.key,'[^a-zA-Z0-9]','','g'));
      if normalized in ('correctanswer','correctanswers','correctindex','correctoptionids','answer','answerkey',
        'acceptedanswers','alternativeanswers','iscorrect','correct','answerevidence','scoringrules',
        'privaterubric','transcriptevidence','explanation','answerexplanation','privatetranscript',
        'fulltranscript','transcript','rubric','targettext','targetword')
        or not public.question_payload_is_public(item.value) then return false; end if;
    end loop;
  elsif jsonb_typeof(payload)='array' then
    for v in select * from jsonb_array_elements(payload) loop
      if not public.question_payload_is_public(v) then return false; end if;
    end loop;
  end if;
  return payload <> '"SCORER_ONLY"'::jsonb;
end $$;

-- Retain owner-published demo releases without relabelling translations approved.
-- Exact namespace/hash allowlist: client roles cannot create/edit these releases.
create function studydeck_private.demo_release(p_topic text,p_description text)
returns boolean language plpgsql immutable set search_path='' as $$
declare d jsonb; expected text;
begin
  expected := case p_topic
    when 'studydeck.catalog.v1.cefr' then 'a6e3db9ddd761dc7760da756c3ee5c86490e8b4614448ba1929d05316ae4b48d'
    when 'studydeck.catalog.v1.ielts_legacy' then '6de32e5a3af4b2a66fd1af809499c76e664a55375b1d4a159dbfdc0e40bdd945'
    when 'studydeck.catalog.v1.ielts_open' then '4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb'
    when 'studydeck.catalog.v1.grammar' then '5d30e555af7044bf4bab32ccdf08f19cfe2eda762961081a28bc119003aa7821'
    else null end;
  if expected is null then return false; end if;
  d:=p_description::jsonb;
  return coalesce(d->>'format'='studydeck.catalog.release.v1' and d->>'state'='ready'
    and d->>'source_sha256'=expected
    and d->>'authorization'='Owner explicitly confirms ownership and requests upload in chat on 2026-12-14',false);
exception when invalid_text_representation then return false;
end $$;
revoke all on function studydeck_private.demo_release(text,text) from public,anon,authenticated;
grant usage on schema studydeck_private to anon,authenticated;
grant execute on function studydeck_private.demo_release(text,text) to anon,authenticated;

alter policy approved_catalog_required on public.courses using
  (review_status='approved' or (review_status='pending' and studydeck_private.demo_release(topic,description)));
alter policy approved_catalog_required on public.lessons using
  ((review_status='approved' or (review_status='pending' and exists
    (select 1 from public.courses c where c.id=course_id and studydeck_private.demo_release(c.topic,c.description))))
    and exists(select 1 from public.courses c where c.id=course_id));
alter policy approved_catalog_required on public.vocabulary using
  ((review_status='approved' or (review_status='pending' and exists
    (select 1 from public.lessons l join public.courses c on c.id=l.course_id
      where l.id=lesson_id and studydeck_private.demo_release(c.topic,c.description))))
    and (lesson_id is null or exists(select 1 from public.lessons l where l.id=lesson_id)));

-- Raw lesson content can contain grammar answer keys. Preserve it in-place but
-- remove table AND independent column SELECT; expose a recursive public DTO.
revoke select on public.lessons from public,anon,authenticated;
do $$ declare cols text; begin
  select string_agg(quote_ident(attname),',') into cols from pg_attribute
    where attrelid='public.lessons'::regclass and attnum>0 and not attisdropped;
  execute format('revoke select (%s) on public.lessons from public,anon,authenticated',cols);
end $$;
grant select(id,course_id,title,order_index,created_at,review_status) on public.lessons to anon,authenticated;

create function studydeck_private.public_lesson_json(p jsonb) returns jsonb
language plpgsql immutable set search_path='' as $$
declare result jsonb; item record;
begin
  if jsonb_typeof(p)='object' then
    result:='{}';
    for item in select * from jsonb_each(p) loop
      if lower(regexp_replace(item.key,'[^a-zA-Z0-9]','','g')) not in
        ('correctindex','correctanswer','correctanswers','answer','answerkey','acceptedanswers',
         'alternativeanswers','iscorrect','explanation','answerexplanation','transcript',
         'fulltranscript','transcriptevidence','targettext','targetword','rubric','scoringrules') then
        result:=result||jsonb_build_object(item.key,studydeck_private.public_lesson_json(item.value));
      end if;
    end loop;
    return result;
  elsif jsonb_typeof(p)='array' then
    select coalesce(jsonb_agg(studydeck_private.public_lesson_json(value) order by ord),'[]') into result
      from jsonb_array_elements(p) with ordinality x(value,ord);
    return result;
  end if;
  return p;
end $$;
revoke all on function studydeck_private.public_lesson_json(jsonb) from public,anon,authenticated;

create function studydeck_private.catalog_json(p text) returns jsonb
language plpgsql immutable set search_path='' as $$
begin return p::jsonb;
exception when invalid_text_representation then return null;
end $$;
revoke all on function studydeck_private.catalog_json(text) from public,anon,authenticated;

create function public.get_catalog_lessons(p_course_id uuid,p_offset integer default 0,p_limit integer default 10)
returns jsonb language plpgsql security definer set search_path='' as $$
declare rows jsonb;
begin
  if p_course_id is null or p_offset is null or p_limit is null or p_offset<0 or p_offset>10000
    or p_limit<1 or p_limit>50 then raise exception 'Invalid page' using errcode='22023'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'order_index',x.order_index,
    'content',studydeck_private.public_lesson_json(studydeck_private.catalog_json(x.content))::text) order by x.order_index,x.id),'[]')
    into rows from (select l.id,l.order_index,l.content from public.lessons l
    join public.courses c on c.id=l.course_id where c.id=p_course_id
    and (c.review_status='approved' or (c.review_status='pending' and studydeck_private.demo_release(c.topic,c.description)))
    and (l.review_status='approved' or (l.review_status='pending' and studydeck_private.demo_release(c.topic,c.description)))
    order by l.order_index,l.id offset p_offset limit p_limit) x;
  return rows;
end $$;
revoke all on function public.get_catalog_lessons(uuid,integer,integer) from public,anon,authenticated;
grant execute on function public.get_catalog_lessons(uuid,integer,integer) to anon,authenticated;

-- Extend the existing private attempt ledger, rather than another attempt table.
-- Legacy name retained for compatibility; reading API wrappers below reuse it.
alter table studydeck_private.reading_attempts alter column test_id drop not null;
alter table studydeck_private.reading_attempts add column assessment_kind text not null default 'reading'
  check(assessment_kind in ('reading','listening','quiz','grammar','dictation','ipa'));
alter table studydeck_private.reading_attempts add column resource_id text;
alter table studydeck_private.reading_attempts add column unit_id text;
alter table studydeck_private.reading_attempts add column review_snapshot jsonb;
alter table studydeck_private.reading_attempts add column trusted_outcome jsonb;
alter table studydeck_private.reading_attempts add column submitted_at timestamptz;
alter table studydeck_private.reading_attempts add constraint reading_attempt_resource
  check((assessment_kind='reading' and test_id is not null) or
        (assessment_kind<>'reading' and test_id is null and resource_id is not null));

-- Block self-awarded results, including standalone INSERT/UPDATE column grants.
do $$ declare t text; cols text; begin
  foreach t in array array['quiz_results','quiz_answers','reading_results','listening_results',
    'dictation_submissions','writing_submissions','speaking_practice_records','learning_logs'] loop
    select string_agg(quote_ident(attname),',') into cols from pg_attribute
      where attrelid=('public.'||t)::regclass and attnum>0 and not attisdropped;
    execute format('revoke insert,update,delete on public.%I from public,anon,authenticated',t);
    execute format('revoke insert (%s),update (%s) on public.%I from public,anon,authenticated',cols,cols,t);
  end loop;
end $$;
-- Activity reports remain self-reported events, never authoritative correctness.
grant insert(user_id,activity_type,reference_id,duration_seconds) on public.learning_logs to authenticated;
alter table public.listening_results add column score_origin text not null default 'legacy_client_unverified'
  check(score_origin in ('legacy_client_unverified','server_exact_v1'));

-- Sentence/IPA practice also receives its target only after submission.
revoke select on public.dictation_sentences,public.ipa_questions from public,anon,authenticated;
do $$ declare t text; cols text; begin
  foreach t in array array['dictation_sentences','ipa_questions'] loop
    select string_agg(quote_ident(attname),',') into cols from pg_attribute
      where attrelid=('public.'||t)::regclass and attnum>0 and not attisdropped;
    execute format('revoke select (%s) on public.%I from public,anon,authenticated',cols,t);
  end loop;
end $$;
grant select(id,exercise_id,sentence_number,hint,audio_url,time_start,time_end,review_status)
  on public.dictation_sentences to anon,authenticated;
grant select(id,category_id,word_a,ipa_a,meaning_a,word_b,ipa_b,meaning_b,review_status)
  on public.ipa_questions to anon,authenticated;
alter table public.quiz_results add column score_origin text not null default 'legacy_client_unverified'
  check(score_origin in ('legacy_client_unverified','server_exact_v1'));

-- Server-only source builder. Never exposed as an RPC and never receives owner ID.
create function studydeck_private.assessment_source(p_kind text,p_id text,p_unit text default null)
returns jsonb language plpgsql set search_path='' as $$
declare keys jsonb; transcripts jsonb:='{}'; payload jsonb; item jsonb; cfg text;
begin
  if p_kind='reading' then
    select content_version into cfg from studydeck_private.reading_scoring_tests
      where test_id=p_id and enabled;
    if cfg is null or not exists(select 1 from public.reading_tests where id=p_id and review_status='approved')
      or exists(select 1 from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
        where p.test_id=p_id and (p.review_status<>'approved' or q.review_status<>'approved'
          or q.question_type not in ('tfng','fill-blank','multiple-choice','matching-heading')
          or not public.question_payload_is_public(q.block_config))) then
      raise exception 'Scoring unavailable' using errcode='55000'; end if;
    select jsonb_object_agg(q.id,jsonb_build_object('answer',k.correct_answer,'explanation',k.explanation,
      'prompt',q.question_text,'display',q.block_config))
      into keys from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
      left join studydeck_private.reading_answer_keys k on k.question_id=q.id where p.test_id=p_id;
  elsif p_kind='listening' then
    if not exists(select 1 from public.listening_tests where id=p_id and is_published and review_status='approved')
      or exists(select 1 from public.listening_sections s join public.listening_questions q on q.section_id=s.id
        where s.test_id=p_id and (s.review_status<>'approved' or q.review_status<>'approved'
          or q.question_type not in ('fill-blank','multiple-choice','tfng','matching-heading','gapFill','multipleChoice','matching')
          or not public.question_payload_is_public(q.options))) then
      raise exception 'Scoring unavailable' using errcode='55000'; end if;
    select jsonb_object_agg(q.id,jsonb_build_object('answer',k.correct_answer,'alternatives',k.alternative_answers,
      'explanation',k.explanation,'transcript_evidence',k.transcript_evidence,'prompt',q.question_text,'options',q.options)) into keys
      from public.listening_questions q join public.listening_sections s on s.id=q.section_id
      left join studydeck_private.listening_answer_keys k on k.question_id=q.id where s.test_id=p_id;
    select coalesce(jsonb_object_agg(s.id,t.full_transcript),'{}') into transcripts
      from public.listening_sections s left join studydeck_private.listening_transcripts t on t.section_id=s.id
      where s.test_id=p_id;
  elsif p_kind='quiz' then
    if not exists(select 1 from public.quizzes z where z.id::text=p_id and z.review_status='approved'
      and z.created_by='system' and (z.lesson_id is null or exists(select 1 from public.lessons l
      join public.courses c on c.id=l.course_id where l.id=z.lesson_id and l.review_status='approved' and c.review_status='approved')))
      or exists(select 1 from public.questions where quiz_id::text=p_id and
        (review_status<>'approved' or question_type not in ('multiple_choice','fill_blank')
          or not public.question_payload_is_public(options))) then
      raise exception 'Scoring unavailable' using errcode='55000'; end if;
    select jsonb_object_agg(q.id::text,jsonb_build_object('answer',k.correct_answer,'prompt',q.content,'options',q.options)) into keys
      from public.questions q left join studydeck_private.question_answer_keys k on k.question_id=q.id
      where q.quiz_id::text=p_id;
  elsif p_kind='dictation' then
    if not exists(select 1 from public.dictation_exercises where id=p_id and review_status='approved')
      or exists(select 1 from public.dictation_sentences where exercise_id=p_id and review_status<>'approved') then
      raise exception 'Scoring unavailable' using errcode='55000'; end if;
    select jsonb_object_agg(id::text,jsonb_build_object('answer',target_text,'prompt',hint,
      'audio_url',audio_url,'time_start',time_start,'time_end',time_end,'explanation',translation_vi)) into keys
      from public.dictation_sentences where exercise_id=p_id;
  elsif p_kind='ipa' then
    if not exists(select 1 from public.ipa_categories where id=p_id and review_status='approved')
      or exists(select 1 from public.ipa_questions where category_id=p_id and review_status<>'approved') then
      raise exception 'Scoring unavailable' using errcode='55000'; end if;
    select jsonb_object_agg(id,jsonb_build_object('answer',target_word,'prompt',word_a||' / '||word_b)) into keys
      from public.ipa_questions where category_id=p_id;
  elsif p_kind='grammar' then
    select studydeck_private.catalog_json(l.content)->'payload' into payload from public.lessons l join public.courses c on c.id=l.course_id
      where c.topic='studydeck.catalog.v1.grammar' and studydeck_private.catalog_json(l.content)->>'external_id'=p_id
      and (c.review_status='approved' or (c.review_status='pending' and studydeck_private.demo_release(c.topic,c.description)))
      and (l.review_status='approved' or (l.review_status='pending' and studydeck_private.demo_release(c.topic,c.description)));
    if payload is null or p_unit is null then raise exception 'Scoring unavailable' using errcode='55000'; end if;
    select value into item from jsonb_array_elements(payload->'subtopics') where value->>'id'=p_unit;
    if item is null then raise exception 'Scoring unavailable' using errcode='55000'; end if;
    if exists(select 1 from jsonb_array_elements(item->'questions') q where
      jsonb_typeof(q->'correctIndex')<>'number' or (q->>'correctIndex')::integer<0
      or (q->>'correctIndex')::integer>=jsonb_array_length(q->'options')) then
      raise exception 'Unsupported scoring content' using errcode='55000'; end if;
    select jsonb_object_agg(q->>'id',jsonb_build_object('answer',q->>'correctIndex','explanation',q->>'explanation',
      'prompt',q->>'questionText','options',q->'options'))
      into keys from jsonb_array_elements(item->'questions') q;
  else raise exception 'Unsupported assessment' using errcode='22023'; end if;
  if keys is null or (select count(*) from jsonb_object_keys(keys)) not between 1 and 1000
    or exists(select 1 from jsonb_each(keys) k where nullif(btrim(k.value->>'answer'),'') is null
      or (k.value->'alternatives' is not null and k.value->'alternatives'<>'null'::jsonb and
          jsonb_typeof(k.value->'alternatives')<>'array')) then
    raise exception 'Incomplete scoring content' using errcode='55000'; end if;
  return jsonb_build_object('questions',keys,'transcripts',transcripts,'version',coalesce(cfg,'1.0.0'));
end $$;
revoke all on function studydeck_private.assessment_source(text,text,text) from public,anon,authenticated;

create function public.begin_assessment_attempt(p_kind text,p_resource_id text,p_submission_key uuid,p_unit_id text default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare owner_id uuid:=auth.uid(); a studydeck_private.reading_attempts%rowtype; src jsonb; snapshot jsonb; new_id uuid;
begin
  if owner_id is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
    or not public.has_current_learner_consent() then raise exception 'Authenticated consent required' using errcode='42501'; end if;
  if p_submission_key is null or p_kind is null or p_kind not in ('reading','listening','quiz','grammar','dictation','ipa')
    or p_resource_id is null or length(p_resource_id) not between 1 and 128
    or (p_unit_id is not null and length(p_unit_id) not between 1 and 128)
    or (p_kind<>'grammar' and p_unit_id is not null) then raise exception 'Invalid attempt' using errcode='22023'; end if;
  perform 1 from public.users where id=owner_id for update;
  select * into a from studydeck_private.reading_attempts where user_id=owner_id and submission_key=p_submission_key;
  if found then
    if a.assessment_kind<>p_kind or coalesce(a.resource_id,a.test_id)<>p_resource_id or a.unit_id is distinct from p_unit_id then
      raise exception 'Submission key conflict' using errcode='23505'; end if;
    return a.id;
  end if;
  if (select count(*) from studydeck_private.reading_attempts where user_id=owner_id
    and created_at>now()-interval '1 hour')>=60 then raise exception 'Attempt limit reached' using errcode='54000'; end if;
  src:=studydeck_private.assessment_source(p_kind,p_resource_id,p_unit_id);
  select jsonb_object_agg(key,value->'answer') into snapshot from jsonb_each(src->'questions');
  insert into studydeck_private.reading_attempts(user_id,test_id,resource_id,assessment_kind,unit_id,
    submission_key,content_version,question_snapshot,review_snapshot)
    values(owner_id,case when p_kind='reading' then p_resource_id end,p_resource_id,p_kind,p_unit_id,
      p_submission_key,src->>'version',snapshot,src) returning id into new_id;
  return new_id;
end $$;

create function public.submit_assessment_answers(p_attempt_id uuid,p_answers jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare owner_id uuid:=auth.uid(); a studydeck_private.reading_attempts%rowtype; src jsonb;
  total integer; awarded integer; new_result_id uuid; elapsed integer; outcome jsonb;
begin
  if owner_id is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
    or not public.has_current_learner_consent() then raise exception 'Authenticated consent required' using errcode='42501'; end if;
  if p_answers is null or jsonb_typeof(p_answers)<>'object' or octet_length(p_answers::text)>65536 then
    raise exception 'Invalid answers' using errcode='22023'; end if;
  select * into a from studydeck_private.reading_attempts where id=p_attempt_id and user_id=owner_id for update;
  if not found then raise exception 'Attempt unavailable' using errcode='42501'; end if;
  if exists(select 1 from jsonb_each(p_answers) x where not(a.question_snapshot ? x.key)
    or jsonb_typeof(x.value)<>'string' or length(x.value#>>'{}')>512) then raise exception 'Invalid answer fields' using errcode='22023'; end if;
  if a.trusted_outcome is not null then
    if a.submitted_answers is distinct from p_answers then raise exception 'Replay conflict' using errcode='23505'; end if;
    return a.trusted_outcome;
  end if;
  if a.expires_at<=now() then raise exception 'Attempt expired' using errcode='55000'; end if;
  src:=studydeck_private.assessment_source(a.assessment_kind,coalesce(a.resource_id,a.test_id),a.unit_id);
  if a.review_snapshot is distinct from src then raise exception 'Content changed' using errcode='55000'; end if;
  select count(*)::integer,count(*) filter(where lower(btrim(p_answers->>k.key))=lower(btrim(k.value->>'answer'))
    or exists(select 1 from jsonb_array_elements_text(case when jsonb_typeof(k.value->'alternatives')='array'
      then k.value->'alternatives' else '[]'::jsonb end) alt where lower(btrim(alt))=lower(btrim(p_answers->>k.key))))::integer
    into total,awarded from jsonb_each(src->'questions') k;
  elapsed:=greatest(0,extract(epoch from now()-a.created_at)::integer);
  if a.assessment_kind='reading' then
    insert into public.reading_results(user_id,test_id,score,total_questions,band_score,time_spent_seconds,user_answers,score_origin)
      values(owner_id,a.test_id,awarded,total,null,elapsed,p_answers,'server_exact_v1') returning id into new_result_id;
  elsif a.assessment_kind='listening' then
    insert into public.listening_results(user_id,test_id,correct_count,total_count,band_score,duration_seconds,user_answers,score_origin)
      values(owner_id,a.resource_id,awarded,total,null,elapsed,p_answers,'server_exact_v1') returning id into new_result_id;
  elsif a.assessment_kind='quiz' then
    insert into public.quiz_results(user_id,quiz_id,score,total_questions,correct_count,started_at,completed_at,score_origin)
      values(owner_id,a.resource_id::uuid,100.0*awarded/total,total,awarded,a.created_at,now(),'server_exact_v1') returning id into new_result_id;
    insert into public.quiz_answers(quiz_id,quiz_result_id,question_id,user_answer,is_correct)
      select a.resource_id::uuid,new_result_id,k.key::uuid,p_answers->>k.key,
        coalesce(lower(btrim(p_answers->>k.key))=lower(btrim(k.value->>'answer')),false) from jsonb_each(src->'questions') k;
  else new_result_id:=a.id; -- Grammar result stays in the existing private attempt ledger.
  end if;
  outcome:=jsonb_build_object('result_id',new_result_id,'score',awarded,'total_questions',total,'band_score',null,'score_origin','server_exact_v1');
  update studydeck_private.reading_attempts set submitted_answers=p_answers,trusted_outcome=outcome,submitted_at=now(),
    result_id=case when a.assessment_kind='reading' then new_result_id else null end where id=a.id;
  return outcome;
end $$;

create function public.get_assessment_review(p_attempt_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare a studydeck_private.reading_attempts%rowtype; owner_id uuid:=auth.uid();
begin
  if owner_id is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
    or not public.has_current_learner_consent() then raise exception 'Authenticated consent required' using errcode='42501'; end if;
  select * into a from studydeck_private.reading_attempts where id=p_attempt_id and user_id=owner_id;
  if not found or a.submitted_at is null or a.trusted_outcome is null then raise exception 'Review unavailable' using errcode='42501'; end if;
  -- Recheck withdrawal/version before exposing even a previously submitted snapshot.
  if a.review_snapshot is distinct from studydeck_private.assessment_source(a.assessment_kind,coalesce(a.resource_id,a.test_id),a.unit_id) then
    raise exception 'Review content changed' using errcode='55000'; end if;
  return jsonb_build_object('attempt_id',a.id,'questions',a.review_snapshot->'questions',
    'transcripts',a.review_snapshot->'transcripts','submitted_answers',a.submitted_answers);
end $$;

-- Existing Reading client contract retained, now with the same submission/review gate.
create or replace function public.begin_reading_attempt(p_test_id text,p_submission_key uuid) returns uuid
language sql security invoker set search_path='' as $$
  select public.begin_assessment_attempt('reading',p_test_id,p_submission_key,null)
$$;
create or replace function public.submit_reading_answers(p_attempt_id uuid,p_answers jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
  if not exists(select 1 from studydeck_private.reading_attempts where id=p_attempt_id and user_id=auth.uid() and assessment_kind='reading') then
    raise exception 'Reading attempt unavailable' using errcode='42501'; end if;
  return public.submit_assessment_answers(p_attempt_id,p_answers);
end $$;

revoke all on function public.begin_assessment_attempt(text,text,uuid,text),public.submit_assessment_answers(uuid,jsonb),
  public.get_assessment_review(uuid) from public,anon,authenticated;
grant execute on function public.begin_assessment_attempt(text,text,uuid,text),public.submit_assessment_answers(uuid,jsonb),
  public.get_assessment_review(uuid) to authenticated;
comment on table studydeck_private.reading_attempts is 'Shared server-owned assessment attempt ledger; legacy name retained. No direct client access.';

-- Public catalog of server-eligible tests; never returns answer material.
create function public.list_server_assessments(p_kind text,p_offset integer default 0,p_limit integer default 20)
returns jsonb language plpgsql security definer set search_path='' as $$
declare rows jsonb;
begin
  if p_offset is null or p_limit is null or p_offset<0 or p_offset>10000 or p_limit not between 1 and 50 then
    raise exception 'Invalid page' using errcode='22023'; end if;
  if p_kind='reading' then
    select coalesce(jsonb_agg(to_jsonb(x)),'[]') into rows from (
      select t.id,t.title,t.total_questions from public.reading_tests t
      join studydeck_private.reading_scoring_tests s on s.test_id=t.id and s.enabled
      where t.review_status='approved' order by t.id offset p_offset limit p_limit) x;
  elsif p_kind='listening' then
    select coalesce(jsonb_agg(to_jsonb(x)),'[]') into rows from (
      select id,title,total_questions from public.listening_tests where review_status='approved' and is_published
      order by id offset p_offset limit p_limit) x;
  elsif p_kind='dictation' then
    select coalesce(jsonb_agg(to_jsonb(x)),'[]') into rows from (
      select id,title,total_sentences as total_questions from public.dictation_exercises where review_status='approved'
      order by id offset p_offset limit p_limit) x;
  elsif p_kind='ipa' then
    select coalesce(jsonb_agg(to_jsonb(x)),'[]') into rows from (
      select id,sound_pair_title as title,total_questions from public.ipa_categories where review_status='approved'
      order by id offset p_offset limit p_limit) x;
  else raise exception 'Unsupported assessment catalog' using errcode='22023'; end if;
  return rows;
end $$;

create function public.get_server_assessment(p_kind text,p_resource_id text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare questions jsonb; sections jsonb;
begin
  -- Eligibility and completeness validation is shared with the scorer.
  perform studydeck_private.assessment_source(p_kind,p_resource_id,null);
  if p_kind='reading' then
    select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'number',q.question_number,'prompt',q.question_text,
      'type',q.question_type,'options',q.block_config->'options') order by p.part_number,q.question_number),'[]')
      into questions from public.reading_questions q join public.reading_passages p on p.id=q.passage_id where p.test_id=p_resource_id;
    select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'body',content_html) order by part_number),'[]')
      into sections from public.reading_passages where test_id=p_resource_id;
  elsif p_kind='listening' then
    select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'number',q.question_number,'prompt',q.question_text,
      'type',q.question_type,'options',q.options) order by s.part_number,q.question_number),'[]') into questions
      from public.listening_questions q join public.listening_sections s on s.id=q.section_id where s.test_id=p_resource_id;
    select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',section_title,'body',section_instruction,'audio_url',audio_url)
      order by part_number),'[]') into sections from public.listening_sections where test_id=p_resource_id;
  elsif p_kind='dictation' then
    select coalesce(jsonb_agg(jsonb_build_object('id',id::text,'number',sentence_number,'prompt',hint,
      'audio_url',audio_url,'time_start',time_start,'time_end',time_end) order by sentence_number),'[]') into questions
      from public.dictation_sentences where exercise_id=p_resource_id;
    sections:='[]';
  elsif p_kind='ipa' then
    select coalesce(jsonb_agg(jsonb_build_object('id',id,'prompt',word_a||' / '||word_b,'options',jsonb_build_array(word_a,word_b)) order by id),'[]')
      into questions from public.ipa_questions where category_id=p_resource_id;
    sections:='[]';
  else raise exception 'Unsupported assessment' using errcode='22023'; end if;
  return jsonb_build_object('resource_id',p_resource_id,'kind',p_kind,'questions',questions,'sections',sections);
end $$;
revoke all on function public.list_server_assessments(text,integer,integer),public.get_server_assessment(text,text)
  from public,anon,authenticated;
grant execute on function public.list_server_assessments(text,integer,integer),public.get_server_assessment(text,text)
  to anon,authenticated;
commit;$phase3_source_0849094086f61ea3$]);
notify pgrst,'reload schema';
commit;
