-- Phase 3.6 LOCAL draft. Never applied to Cloud by this task.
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
commit;
