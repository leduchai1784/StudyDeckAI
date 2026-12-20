-- Default-off single-section Matching Information support. This does not
-- transform old catalog rows, activate exams or load any answer keys.
begin;

alter table studydeck_private.reading_scoring_tests
  add column matching_info_enabled boolean not null default false;
comment on column studydeck_private.reading_scoring_tests.matching_info_enabled is
  'Approval of canonical single-section Matching Information rows for this exam; other gates still apply.';

-- Strict reviewed contract: a full ordered A..N list of section labels and
-- one private answer in that list. Legacy nested/editor defaults aren't input.
create function studydeck_private.valid_matching_info(p_options jsonb,p_answer text)
returns boolean language plpgsql immutable set search_path='' as $$
declare n integer;
begin
  if jsonb_typeof(p_options) is distinct from 'array' then return false; end if;
  n:=jsonb_array_length(p_options);
  return n between 2 and 26
    and not exists(select 1 from jsonb_array_elements(p_options) with ordinality x(value,i)
      where x.value is distinct from to_jsonb(chr(64+i::int)))
    and coalesce(p_options ? upper(btrim(p_answer)),false);
end $$;
revoke all on function studydeck_private.valid_matching_info(jsonb,text) from public,anon,authenticated;

create or replace function studydeck_private.assessment_source(p_kind text,p_id text,p_unit text default null)
returns jsonb language plpgsql set search_path='' as $$
declare keys jsonb; transcripts jsonb:='{}'; payload jsonb; item jsonb; cfg text; allow_ynng boolean; allow_matching_info boolean;
begin
  if p_kind='reading' then
    select content_version,ynng_enabled,matching_info_enabled into cfg,allow_ynng,allow_matching_info from studydeck_private.reading_scoring_tests
      where test_id=p_id and enabled;
    if cfg is null or not exists(select 1 from public.reading_tests where id=p_id and review_status='approved')
      or exists(select 1 from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
        where p.test_id=p_id and (p.review_status<>'approved' or q.review_status<>'approved'
          or (q.question_type not in ('tfng','fill-blank','multiple-choice','matching-heading')
            and not (allow_ynng and q.question_type='ynng')
            and not (allow_matching_info and q.question_type='matching-info'))
          or not public.question_payload_is_public(q.block_config)))
      or (allow_ynng and exists(
        select 1 from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
        left join studydeck_private.reading_answer_keys k on k.question_id=q.id
        where p.test_id=p_id and q.question_type='ynng' and (
          nullif(btrim(q.question_text),'') is null
          or q.block_config->'options' is distinct from '["YES","NO","NOT GIVEN"]'::jsonb
          or coalesce(lower(btrim(k.correct_answer)) not in ('yes','no','not given'),true)
        )
      ))
      or (allow_matching_info and exists(
        select 1 from public.reading_questions q join public.reading_passages p on p.id=q.passage_id
        left join studydeck_private.reading_answer_keys k on k.question_id=q.id
        where p.test_id=p_id and q.question_type='matching-info' and (
          nullif(btrim(q.question_text),'') is null
          or not studydeck_private.valid_matching_info(q.block_config->'options',k.correct_answer)
        )
      )) then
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
      or length(k.value->>'answer')>512
      or (k.value->'alternatives' is not null and k.value->'alternatives'<>'null'::jsonb and
          jsonb_typeof(k.value->'alternatives')<>'array')) then
    raise exception 'Incomplete scoring content' using errcode='55000'; end if;
  return jsonb_build_object('questions',keys,'transcripts',transcripts,'version',coalesce(cfg,'1.0.0'));
end $$;
revoke all on function studydeck_private.assessment_source(text,text,text) from public,anon,authenticated;

commit;
