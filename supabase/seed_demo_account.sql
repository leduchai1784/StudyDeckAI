-- Use a dedicated test account first created through Supabase Auth.
-- Replace only the UUID below. Run seed.sql first, then run this file as a database administrator.
do $$
declare
  demo_user constant uuid := '00000000-0000-0000-0000-000000000000';
  demo_email text;
  deck_id uuid := md5(demo_user::text || ':demo-deck')::uuid;
  result_id uuid := md5(demo_user::text || ':demo-quiz')::uuid;
  document_id uuid := md5(demo_user::text || ':demo-document')::uuid;
  course_lesson constant uuid := '00000000-0000-4000-a000-000000000002';
  vocabulary_id constant uuid := '00000000-0000-4000-a000-000000000003';
  quiz_id constant uuid := '00000000-0000-4000-a000-000000000004';
  question_id constant uuid := '00000000-0000-4000-a000-000000000005';
begin
  select email into demo_email from auth.users where id = demo_user;
  if demo_email is null or demo_user = '00000000-0000-0000-0000-000000000000' then
    raise exception 'Set demo_user to an existing Auth test account with an email';
  end if;

  insert into public.users (id, email, full_name, level, target_level)
  values (demo_user, demo_email, 'StudyDeck Demo', 'A2', 'B1') on conflict (id) do nothing;

  insert into public.decks (id, user_id, name, description)
  values (deck_id, demo_user, 'City English', 'Demo flashcards') on conflict (id) do nothing;

  insert into public.flashcards (id, deck_id, vocabulary_id, source)
  values (md5(demo_user::text || ':demo-flashcard')::uuid, deck_id, vocabulary_id, 'manual') on conflict (id) do nothing;

  insert into public.quiz_results (id, quiz_id, user_id, score, total_questions, correct_count, started_at, completed_at)
  values (result_id, quiz_id, demo_user, 100, 1, 1, now() - interval '1 minute', now()) on conflict (id) do nothing;

  insert into public.quiz_answers (id, quiz_id, quiz_result_id, question_id, user_answer, is_correct)
  values (md5(demo_user::text || ':demo-quiz-answer')::uuid, quiz_id, result_id, question_id, 'junction', true)
  on conflict (id) do nothing;

  insert into public.documents (id, user_id, file_name, file_path, file_type, status)
  values (document_id, demo_user, 'demo-city-guide.pdf', demo_user::text || '/demo/city-guide.pdf', 'pdf', 'processing')
  on conflict (id) do nothing;

  insert into public.document_chunks (id, document_id, chunk_index, chunk_text)
  values (md5(demo_user::text || ':demo-chunk')::uuid, document_id, 0, 'Turn left at the next junction.')
  on conflict (id) do nothing;

  insert into public.learning_logs (id, user_id, activity_type, reference_id, duration_seconds)
  values (md5(demo_user::text || ':demo-log')::uuid, demo_user, 'lesson_view', course_lesson, 60) on conflict (id) do nothing;

  insert into public.recommendations (id, user_id, vocabulary_id, recommendation_type, predicted_retention, recommended_content)
  values (md5(demo_user::text || ':demo-recommendation')::uuid, demo_user, vocabulary_id, 'review_vocab', 0.65, 'Review directions vocabulary.')
  on conflict (id) do nothing;

  insert into public.writing_submissions (id, user_id, content, score, feedback)
  values (md5(demo_user::text || ':demo-writing')::uuid, demo_user, 'I take the bus to school every day.', 6, 'Add a reason or example.')
  on conflict (id) do nothing;

  insert into public.listening_results (id, user_id, test_id, band_score, correct_count, total_count, duration_seconds, user_answers)
  values (md5(demo_user::text || ':demo-listening')::uuid, demo_user, 'demo-city-listening', null, 1, 1, 30, '{"1":"six"}')
  on conflict (id) do nothing;

  insert into public.dictation_submissions (id, user_id, exercise_id, accuracy_percentage, perfect_sentences_count, total_sentences, user_answers)
  values (md5(demo_user::text || ':demo-dictation')::uuid, demo_user, 'demo-city-dictation', 100, 1, 1, '{"1":"The train leaves at six."}')
  on conflict (id) do nothing;

  insert into public.reading_results (id, user_id, test_id, score, total_questions, time_spent_seconds, user_answers)
  values (md5(demo_user::text || ':demo-reading')::uuid, demo_user, 'demo-city-reading', 1, 1, 30, '{"1":"thirty"}')
  on conflict (id) do nothing;

  insert into public.speaking_practice_records (id, user_id, topic_id, question_id, user_transcript, ai_feedback)
  values (md5(demo_user::text || ':demo-speaking')::uuid, demo_user, 'demo-city-speaking', 'demo-city-speaking-q1', 'I usually take the bus.', 'Add a reason for your choice.')
  on conflict (id) do nothing;
end
$$;
