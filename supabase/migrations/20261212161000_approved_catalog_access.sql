-- Phase 3 additive catalog access gate; depends on the initial schema.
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
commit;
