-- Optional QA audience for Reading only. Inserts no content or membership.
-- Mark a newly authored test before approval (same transaction) so its raw
-- browse rows are never published. Only the scoped assessment RPCs serve it.
begin;

create table studydeck_private.reading_qa_tests (
  test_id text primary key references public.reading_tests(id) on delete restrict
);
create table studydeck_private.reading_qa_members (
  test_id text not null references studydeck_private.reading_qa_tests(test_id) on delete cascade,
  learner_id uuid not null references public.users(id) on delete cascade,
  primary key(test_id,learner_id)
);
create index reading_qa_members_learner_idx on studydeck_private.reading_qa_members(learner_id);
alter table studydeck_private.reading_qa_tests enable row level security;
alter table studydeck_private.reading_qa_members enable row level security;
revoke all on studydeck_private.reading_qa_tests,studydeck_private.reading_qa_members from public,anon,authenticated;
comment on table studydeck_private.reading_qa_tests is
  'Server-owned audience marker. Keep it on disable; removing it restores the ordinary public audience.';
comment on table studydeck_private.reading_qa_members is
  'Server-owned QA allowlist. No client data access or write path.';

create function studydeck_private.reading_audience_visible(p_test_id text)
returns boolean language sql stable security definer set search_path='' as $$
  select not exists(select 1 from studydeck_private.reading_qa_tests q where q.test_id=p_test_id)
    or (auth.uid() is not null
        and not coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
        and public.has_current_learner_consent()
        and exists(select 1 from studydeck_private.reading_qa_members m
          join studydeck_private.reading_scoring_tests s on s.test_id=m.test_id and s.enabled
          join public.reading_tests t on t.id=m.test_id and t.review_status='approved'
          where m.test_id=p_test_id and m.learner_id=auth.uid()));
$$;
revoke all on function studydeck_private.reading_audience_visible(text) from public,anon,authenticated;

-- Catalog helper is callable for RLS, so it treats protected, rejected,
-- non-reference drafts and nonexistent IDs identically.
create function studydeck_private.reading_public_browse_visible(p_test_id text)
returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.reading_tests t
    where t.id=p_test_id and t.review_status<>'rejected'
      and (t.review_status='approved' or t.catalog_access='reference')
      and not exists(select 1 from studydeck_private.reading_qa_tests q where q.test_id=t.id));
$$;
revoke all on function studydeck_private.reading_public_browse_visible(text) from public,anon,authenticated;
grant execute on function studydeck_private.reading_public_browse_visible(text) to anon,authenticated;

create function studydeck_private.own_reading_result_visible(p_result_id uuid)
returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.reading_results r where r.id=p_result_id and r.user_id=auth.uid()
    and studydeck_private.reading_audience_visible(r.test_id));
$$;
revoke all on function studydeck_private.own_reading_result_visible(uuid) from public,anon,authenticated;
grant execute on function studydeck_private.own_reading_result_visible(uuid) to authenticated;

create function studydeck_private.require_reading_qa_attempt_access(p_test_id text) returns void
language plpgsql security definer set search_path='' as $$
begin
  if not exists(select 1 from studydeck_private.reading_qa_tests q where q.test_id=p_test_id) then
    return;
  end if;
  if studydeck_private.reading_audience_visible(p_test_id) then
    perform 1 from studydeck_private.reading_qa_members m
      join studydeck_private.reading_scoring_tests s on s.test_id=m.test_id and s.enabled
      join public.reading_tests t on t.id=m.test_id and t.review_status='approved'
      where m.test_id=p_test_id and m.learner_id=auth.uid() for share of m,s,t;
    if found then return; end if;
  end if;
  raise exception 'Scoring unavailable' using errcode='55000';
end $$;
revoke all on function studydeck_private.require_reading_qa_attempt_access(text) from public,anon,authenticated;

-- Descendant raw passage/question policies already require a visible parent.
create policy no_qa_in_reading_browse on public.reading_tests as restrictive
  for select to anon,authenticated using (studydeck_private.reading_public_browse_visible(id));
-- This adds a restriction only. Existing owner-only policies still apply.
create policy reading_result_qa_audience on public.reading_results as restrictive
  for select to authenticated using (studydeck_private.own_reading_result_visible(id));

create or replace function public.begin_assessment_attempt(p_kind text,p_resource_id text,p_submission_key uuid,p_unit_id text default null)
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
  -- Check before the idempotent path too. Hold the membership/enablement rows
  -- through the write so a committed withdrawal denies subsequent attempts.
  if p_kind='reading' then
    perform studydeck_private.require_reading_qa_attempt_access(p_resource_id);
  end if;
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

create or replace function public.submit_assessment_answers(p_attempt_id uuid,p_answers jsonb)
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
  if a.assessment_kind='reading' then
    perform studydeck_private.require_reading_qa_attempt_access(coalesce(a.resource_id,a.test_id));
  end if;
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

create or replace function public.get_assessment_review(p_attempt_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare a studydeck_private.reading_attempts%rowtype; owner_id uuid:=auth.uid();
begin
  if owner_id is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
    or not public.has_current_learner_consent() then raise exception 'Authenticated consent required' using errcode='42501'; end if;
  select * into a from studydeck_private.reading_attempts where id=p_attempt_id and user_id=owner_id;
  if not found or a.submitted_at is null or a.trusted_outcome is null then raise exception 'Review unavailable' using errcode='42501'; end if;
  if a.assessment_kind='reading'
    and not studydeck_private.reading_audience_visible(coalesce(a.resource_id,a.test_id)) then
    raise exception 'Review unavailable' using errcode='42501';
  end if;
  -- Recheck withdrawal/version before exposing even a previously submitted snapshot.
  if a.review_snapshot is distinct from studydeck_private.assessment_source(a.assessment_kind,coalesce(a.resource_id,a.test_id),a.unit_id) then
    raise exception 'Review content changed' using errcode='55000'; end if;
  return jsonb_build_object('attempt_id',a.id,'questions',a.review_snapshot->'questions',
    'transcripts',a.review_snapshot->'transcripts','submitted_answers',a.submitted_answers);
end $$;

create or replace function public.list_server_assessments(p_kind text,p_offset integer default 0,p_limit integer default 20)
returns jsonb language plpgsql security definer set search_path='' as $$
declare rows jsonb;
begin
  if p_offset is null or p_limit is null or p_offset<0 or p_offset>10000 or p_limit not between 1 and 50 then
    raise exception 'Invalid page' using errcode='22023'; end if;
  if p_kind='reading' then
    select coalesce(jsonb_agg(to_jsonb(x)),'[]') into rows from (
      select t.id,t.title,t.total_questions from public.reading_tests t
      join studydeck_private.reading_scoring_tests s on s.test_id=t.id and s.enabled
      where t.review_status='approved'
        and studydeck_private.reading_audience_visible(t.id)
      order by t.id offset p_offset limit p_limit) x;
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

create or replace function public.get_server_assessment(p_kind text,p_resource_id text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare questions jsonb; sections jsonb;
begin
  if p_kind is null or p_kind not in ('reading','listening','dictation','ipa')
    or p_resource_id is null or length(p_resource_id) not between 1 and 128 then
    raise exception 'Invalid assessment resource' using errcode='22023'; end if;
  if p_kind='reading' and not studydeck_private.reading_audience_visible(p_resource_id) then
    raise exception 'Scoring unavailable' using errcode='55000';
  end if;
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

commit;
