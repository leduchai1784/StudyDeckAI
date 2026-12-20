-- Read-only operator check. Its outputs contain no passages, prompts or answers.
begin read only;
set local statement_timeout = '15s';

select jsonb_build_object(
  'private_schema_exists', to_regnamespace('studydeck_private') is not null,
  'test_table_exists', to_regclass('public.reading_tests') is not null,
  'passage_table_exists', to_regclass('public.reading_passages') is not null,
  'question_table_exists', to_regclass('public.reading_questions') is not null,
  'authenticated_can_check_consent', coalesce(has_function_privilege('authenticated',
    to_regprocedure('public.has_current_learner_consent()'), 'execute'), false),
  'anon_can_check_consent', coalesce(has_function_privilege('anon',
    to_regprocedure('public.has_current_learner_consent()'), 'execute'), false),
  'anonymous_private_schema_usage', coalesce(has_schema_privilege('anon',
    to_regnamespace('studydeck_private'), 'usage'), false),
  'authenticated_private_schema_usage', coalesce(has_schema_privilege('authenticated',
    to_regnamespace('studydeck_private'), 'usage'), false)
) as prerequisites;

-- Run only after required relations and roles are present. Compare the decoded
-- JSON with: python tool/prepare_reading_full_exam.py --inventory-hashes
with eligible as (
  select id from public.reading_tests
  where id = 'cam-15-4' and category = 'owner_reading_preview_v1' and total_questions = 40
), parts as (
  select p.* from public.reading_passages p join eligible e on e.id = p.test_id
), questions as (
  select q.* from public.reading_questions q join parts p on p.id = q.passage_id
)
select jsonb_build_object(
  'sections', (
    select jsonb_agg(jsonb_build_array(id,part_number,
      encode(sha256(convert_to(title,'UTF8')),'hex'),
      encode(sha256(convert_to(content_html,'UTF8')),'hex'))
      order by part_number,id) from parts),
  'questions', (
    select jsonb_agg(jsonb_build_array(id,passage_id,question_number,question_type,
      encode(sha256(convert_to(question_text,'UTF8')),'hex'),
      encode(sha256(convert_to(group_id,'UTF8')),'hex'),
      encode(sha256(convert_to(group_html,'UTF8')),'hex'),
      encode(sha256(convert_to(question_html,'UTF8')),'hex'))
      order by question_number,id) from questions)
) as reading_catalog_fingerprints;

rollback;
