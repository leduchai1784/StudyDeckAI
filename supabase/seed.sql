-- Original demo content. Run separately from schema deployment.
begin;

insert into public.courses (id, title, topic, level, description)
values ('00000000-0000-4000-a000-000000000001', 'English for the city', 'Daily life', 'A2', 'Practice asking for directions.')
on conflict (id) do nothing;

insert into public.lessons (id, course_id, title, order_index, content)
values ('00000000-0000-4000-a000-000000000002', '00000000-0000-4000-a000-000000000001', 'Asking for directions', 1, 'Use “Could you tell me how to get to…?” to ask politely.')
on conflict (id) do nothing;

insert into public.vocabulary (id, lesson_id, type, term, meaning, example, pronunciation, source, part_of_speech)
values ('00000000-0000-4000-a000-000000000003', '00000000-0000-4000-a000-000000000002', 'word', 'junction', 'Giao lộ', 'Turn left at the next junction.', '/ˈdʒʌŋkʃən/', 'system', 'noun')
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, quiz_type, created_by)
values ('00000000-0000-4000-a000-000000000004', '00000000-0000-4000-a000-000000000002', 'Directions checkpoint', 'multiple_choice', 'system')
on conflict (id) do nothing;

insert into public.questions (id, quiz_id, vocabulary_id, question_type, content, options, correct_answer)
values ('00000000-0000-4000-a000-000000000005', '00000000-0000-4000-a000-000000000004', '00000000-0000-4000-a000-000000000003', 'multiple_choice', 'What is another word for a place where two roads meet?', '["junction","platform"]', 'junction')
on conflict (id) do nothing;

insert into public.eduwords (id, title, viword, description, videscription, transcription, example, part_of_speech, level)
values (900001, 'junction', 'giao lộ', 'A place where roads meet.', 'Nơi các con đường giao nhau.', '/ˈdʒʌŋkʃən/', 'Turn left at the next junction.', 'noun', 'A2')
on conflict (id) do nothing;

insert into public.listening_tests (id, title, subtitle, band_target, duration_minutes, total_questions, is_published)
values ('demo-city-listening', 'At the station', 'Mini listening practice', 'A2', 2, 1, true)
on conflict (id) do nothing;

insert into public.listening_sections (id, test_id, part_number, section_title, section_instruction, full_transcript)
values ('demo-city-listening-part1', 'demo-city-listening', 1, 'Platform announcement', 'Identify the platform.', 'The train to Westfield leaves from platform six.')
on conflict (id) do nothing;

insert into public.listening_questions (id, section_id, question_number, question_type, question_text, correct_answer, alternative_answers, explanation, transcript_evidence)
values ('demo-city-listening-q1', 'demo-city-listening-part1', 1, 'gapFill', 'Which platform does the train leave from?', 'six', '["6"]', 'The announcement gives the number after “platform”.', 'platform six')
on conflict (id) do nothing;

insert into public.dictation_exercises (id, title, band_level, source_topic, description, duration_minutes, total_sentences, difficulty_tier)
values ('demo-city-dictation', 'At the station', 'A2', 'Travel', 'Practice a short sentence about public transport.', 1, 1, 'Dễ')
on conflict (id) do nothing;

insert into public.dictation_sentences (exercise_id, sentence_number, target_text, hint, translation_vi)
values ('demo-city-dictation', 1, 'The train leaves at six.', 'T__ t____ l_____ a_ s__.', 'Tàu khởi hành lúc sáu giờ.')
on conflict (exercise_id, sentence_number) do nothing;

insert into public.ipa_categories (id, sound_pair_title, word_pair_label, sound_type, description, total_questions)
values ('demo-ipa-ee-i', '/iː/ and /ɪ/', 'sheep / ship', 'vowel', 'Distinguish the two vowel sounds.', 1)
on conflict (id) do nothing;

insert into public.ipa_questions (id, category_id, word_a, ipa_a, meaning_a, word_b, ipa_b, meaning_b, target_word, example_sentence)
values ('demo-ipa-ee-i-q1', 'demo-ipa-ee-i', 'sheep', '/ʃiːp/', 'con cừu', 'ship', '/ʃɪp/', 'tàu thủy', 'ship', 'The ship left the harbour.')
on conflict (id) do nothing;

insert into public.reading_tests (id, book_series, test_number, title, total_questions, category)
values ('demo-city-reading', 0, 1, 'A notice at the station', 1, 'demo')
on conflict (id) do nothing;

insert into public.reading_passages (id, test_id, part_number, title, content_html, category, question_types)
values ('demo-city-reading-p1', 'demo-city-reading', 1, 'Weekend service', '<p>Trains run every thirty minutes on Sundays.</p>', 'demo', '["fill-blank"]')
on conflict (id) do nothing;

insert into public.reading_questions (id, passage_id, question_number, question_type, question_text, correct_answer, explanation)
values ('demo-city-reading-q1', 'demo-city-reading-p1', 1, 'fill-blank', 'Trains run every ___ minutes on Sundays.', 'thirty', 'The first sentence gives the interval.')
on conflict (id) do nothing;

insert into public.speaking_topics (id, topic_number, topic_title, part_number, category, quarter, total_questions)
values ('demo-city-speaking', 1, 'Public transport', 1, 'demo', null, 1)
on conflict (id) do nothing;

insert into public.speaking_questions (id, topic_id, question_number, question_text, sample_answer, vocabulary_hints)
values ('demo-city-speaking-q1', 'demo-city-speaking', 1, 'How do you usually get to school or work?', 'I usually take the bus because the stop is close to my home.', '["take the bus","bus stop"]')
on conflict (id) do nothing;

commit;
