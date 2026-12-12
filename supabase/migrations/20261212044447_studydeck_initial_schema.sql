-- Initial schema for a fresh StudyDeck AI Supabase database.
create schema if not exists extensions;
create extension if not exists vector with schema extensions;

create type public.user_role as enum ('Learner', 'Administrator');
create type public.vocab_type as enum ('word', 'grammar');
create type public.vocab_source as enum ('system', 'ai_generated');
create type public.flashcard_source as enum ('manual', 'ai_generated', 'rag_document');
create type public.quiz_type_enum as enum ('multiple_choice', 'fill_blank', 'matching');
create type public.created_by_enum as enum ('system', 'ai_generated');
create type public.file_type_enum as enum ('pdf', 'docx');
create type public.doc_status_enum as enum ('processing', 'ready', 'failed');
create type public.activity_type_enum as enum ('flashcard_review', 'quiz_attempt', 'ai_tutor_chat', 'document_qna', 'lesson_view');
create type public.rec_type_enum as enum ('review_vocab', 'retry_quiz', 'new_lesson');

create table public.users (
  id uuid not null,
  email text not null unique,
  full_name text,
  role public.user_role not null default 'Learner',
  level text,
  target_level text,
  avatar_url text,
  created_at timestamptz default now(),
  updated_at timestamptz,
  last_login_at timestamptz,
  primary key (id),
  foreign key (id) references auth.users(id) on delete cascade
);

create table public.courses (
  id uuid not null default gen_random_uuid(),
  title text not null,
  topic text,
  level text,
  description text,
  thumbnail_url text,
  created_at timestamptz default now(),
  primary key (id)
);

create table public.lessons (
  id uuid not null default gen_random_uuid(),
  course_id uuid not null,
  title text not null,
  order_index integer,
  content text,
  created_at timestamptz default now(),
  primary key (id),
  unique (course_id, order_index)
);

create table public.vocabulary (
  id uuid not null default gen_random_uuid(),
  lesson_id uuid,
  type public.vocab_type not null default 'word',
  term text not null,
  meaning text not null,
  example text,
  pronunciation text,
  source public.vocab_source default 'system',
  part_of_speech text,
  audio_url text,
  primary key (id)
);

create table public.decks (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null,
  name text not null,
  description text,
  is_ai_generated boolean default false,
  created_at timestamptz default now(),
  primary key (id)
);

create table public.flashcards (
  id uuid not null default gen_random_uuid(),
  deck_id uuid not null,
  vocabulary_id uuid,
  custom_word text,
  custom_meaning text,
  ease_factor double precision default 2.5,
  interval_days integer default 1,
  next_review_at timestamptz not null default now(),
  source public.flashcard_source default 'manual',
  repetition_count integer default 0,
  last_reviewed_at timestamptz,
  primary key (id),
  check (vocabulary_id is not null or (nullif(btrim(custom_word), '') is not null and nullif(btrim(custom_meaning), '') is not null)),
  check (interval_days >= 0 and repetition_count >= 0)
);

create table public.quizzes (
  id uuid not null default gen_random_uuid(),
  lesson_id uuid,
  title text not null,
  quiz_type public.quiz_type_enum default 'multiple_choice',
  created_by public.created_by_enum default 'system',
  created_at timestamptz default now(),
  primary key (id)
);

create table public.questions (
  id uuid not null default gen_random_uuid(),
  quiz_id uuid not null,
  vocabulary_id uuid,
  question_type public.quiz_type_enum default 'multiple_choice',
  content text not null,
  options jsonb,
  correct_answer text not null,
  primary key (id),
  unique (quiz_id, id)
);

create table public.quiz_results (
  id uuid not null default gen_random_uuid(),
  quiz_id uuid not null,
  user_id uuid not null,
  score double precision not null,
  total_questions integer not null,
  correct_count integer not null,
  started_at timestamptz default now(),
  completed_at timestamptz default now(),
  primary key (id),
  unique (quiz_id, id),
  check (correct_count between 0 and total_questions)
);

create table public.quiz_answers (
  id uuid not null default gen_random_uuid(),
  quiz_id uuid not null,
  quiz_result_id uuid not null,
  question_id uuid not null,
  user_answer text,
  is_correct boolean not null,
  primary key (id),
  unique (quiz_result_id, question_id)
);

create table public.documents (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null,
  file_name text not null,
  file_path text not null,
  file_type public.file_type_enum not null,
  file_size integer,
  status public.doc_status_enum default 'processing',
  uploaded_at timestamptz default now(),
  primary key (id),
  check (file_size >= 0)
);

create table public.document_chunks (
  id uuid not null default gen_random_uuid(),
  document_id uuid not null,
  chunk_index integer not null,
  chunk_text text not null,
  embedding extensions.vector(1536),
  created_at timestamptz default now(),
  primary key (id),
  unique (document_id, chunk_index),
  check (chunk_index >= 0)
);

create table public.learning_logs (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null,
  activity_type public.activity_type_enum not null,
  reference_id uuid,
  duration_seconds integer,
  is_correct boolean,
  created_at timestamptz default now(),
  primary key (id),
  check (duration_seconds >= 0)
);

create table public.recommendations (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null,
  vocabulary_id uuid,
  recommendation_type public.rec_type_enum not null,
  predicted_retention double precision,
  recommended_content text,
  is_dismissed boolean default false,
  created_at timestamptz default now(),
  primary key (id),
  check (predicted_retention between 0 and 1)
);

create table public.writing_submissions (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null,
  content text not null,
  score double precision,
  feedback text,
  created_at timestamptz default now(),
  primary key (id)
);

create table public.listening_tests (
  id text not null,
  title text not null,
  subtitle text,
  book_series integer,
  band_target text default 'Band 6.0 - 7.5',
  duration_minutes integer default 30,
  total_questions integer default 40,
  is_published boolean default true,
  created_at timestamp with time zone default now(),
  primary key (id)
);

create table public.listening_sections (
  id text not null,
  test_id text not null,
  part_number integer not null,
  section_title text not null,
  section_instruction text,
  audio_url text,
  full_transcript text,
  created_at timestamp with time zone default now(),
  primary key (id),
  unique (test_id, part_number)
);

create table public.listening_questions (
  id text not null,
  section_id text not null,
  question_number integer not null,
  question_type text not null,
  question_text text not null,
  options jsonb,
  correct_answer text not null,
  alternative_answers jsonb default '[]'::jsonb,
  explanation text,
  audio_timestamp_seconds integer default 0,
  transcript_evidence text,
  primary key (id),
  unique (section_id, question_number)
);

create table public.dictation_exercises (
  id text not null,
  title text not null,
  band_level text default 'Band 6.0 - 7.5',
  source_topic text,
  category text default 'conversations',
  description text,
  duration_minutes integer default 5,
  total_sentences integer default 0,
  difficulty_tier text default 'Vừa',
  created_at timestamp with time zone default now(),
  primary key (id)
);

create table public.dictation_sentences (
  id bigint generated by default as identity,
  exercise_id text not null,
  sentence_number integer not null,
  target_text text not null,
  hint text,
  translation_vi text,
  audio_url text,
  time_start numeric,
  time_end numeric,
  primary key (id),
  unique (exercise_id, sentence_number)
);

create table public.ipa_categories (
  id text not null,
  sound_pair_title text not null,
  word_pair_label text not null,
  sound_type text not null,
  description text,
  total_questions integer default 0,
  primary key (id)
);

create table public.ipa_questions (
  id text not null,
  category_id text not null,
  word_a text not null,
  ipa_a text not null,
  meaning_a text,
  word_b text not null,
  ipa_b text not null,
  meaning_b text,
  target_word text not null,
  example_sentence text,
  primary key (id)
);

create table public.listening_results (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null,
  test_id text not null,
  band_score numeric,
  correct_count integer,
  total_count integer default 40,
  duration_seconds integer,
  user_answers jsonb,
  completed_at timestamp with time zone default now(),
  primary key (id),
  check (band_score between 0 and 9),
  check (correct_count between 0 and total_count)
);

create table public.dictation_submissions (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null,
  exercise_id text not null,
  accuracy_percentage numeric,
  perfect_sentences_count integer,
  total_sentences integer,
  user_answers jsonb,
  submitted_at timestamp with time zone default now(),
  primary key (id),
  check (accuracy_percentage between 0 and 100),
  check (perfect_sentences_count between 0 and total_sentences)
);

alter table public.dictation_submissions add constraint dictation_submissions_user_id_fkey
  foreign key (user_id) references public.users (id) on delete cascade;
alter table public.listening_results add constraint listening_results_user_id_fkey
  foreign key (user_id) references public.users (id) on delete cascade;
alter table public.writing_submissions add constraint writing_submissions_user_id_fkey
  foreign key (user_id) references public.users (id) on delete cascade;
alter table public.recommendations add constraint recommendations_user_id_fkey
  foreign key (user_id) references public.users (id) on delete cascade;
alter table public.learning_logs add constraint learning_logs_user_id_fkey
  foreign key (user_id) references public.users (id) on delete cascade;
alter table public.documents add constraint documents_user_id_fkey
  foreign key (user_id) references public.users (id) on delete cascade;
alter table public.quiz_results add constraint quiz_results_user_id_fkey
  foreign key (user_id) references public.users (id) on delete cascade;
alter table public.decks add constraint decks_user_id_fkey
  foreign key (user_id) references public.users (id) on delete cascade;
alter table public.lessons add constraint lessons_course_id_fkey
  foreign key (course_id) references public.courses (id) on delete cascade;
alter table public.quizzes add constraint quizzes_lesson_id_fkey
  foreign key (lesson_id) references public.lessons (id) on delete set null;
alter table public.vocabulary add constraint vocabulary_lesson_id_fkey
  foreign key (lesson_id) references public.lessons (id) on delete set null;
alter table public.recommendations add constraint recommendations_vocabulary_id_fkey
  foreign key (vocabulary_id) references public.vocabulary (id) on delete set null;
alter table public.questions add constraint questions_vocabulary_id_fkey
  foreign key (vocabulary_id) references public.vocabulary (id) on delete set null;
alter table public.flashcards add constraint flashcards_vocabulary_id_fkey
  foreign key (vocabulary_id) references public.vocabulary (id) on delete restrict;
alter table public.flashcards add constraint flashcards_deck_id_fkey
  foreign key (deck_id) references public.decks (id) on delete cascade;
alter table public.questions add constraint questions_quiz_id_fkey
  foreign key (quiz_id) references public.quizzes (id) on delete cascade;
alter table public.quiz_results add constraint quiz_results_quiz_id_fkey
  foreign key (quiz_id) references public.quizzes (id) on delete cascade;
alter table public.quiz_answers add constraint quiz_answers_question_id_fkey
  foreign key (quiz_id, question_id) references public.questions (quiz_id, id) on delete cascade;
alter table public.quiz_answers add constraint quiz_answers_quiz_result_id_fkey
  foreign key (quiz_id, quiz_result_id) references public.quiz_results (quiz_id, id) on delete cascade;
alter table public.document_chunks add constraint document_chunks_document_id_fkey
  foreign key (document_id) references public.documents (id) on delete cascade;
alter table public.listening_results add constraint listening_results_test_id_fkey
  foreign key (test_id) references public.listening_tests (id) on delete cascade;
alter table public.listening_sections add constraint listening_sections_test_id_fkey
  foreign key (test_id) references public.listening_tests (id) on delete cascade;
alter table public.listening_questions add constraint listening_questions_section_id_fkey
  foreign key (section_id) references public.listening_sections (id) on delete cascade;
alter table public.dictation_sentences add constraint dictation_sentences_exercise_id_fkey
  foreign key (exercise_id) references public.dictation_exercises (id) on delete cascade;
alter table public.dictation_submissions add constraint dictation_submissions_exercise_id_fkey
  foreign key (exercise_id) references public.dictation_exercises (id) on delete cascade;
alter table public.ipa_questions add constraint ipa_questions_category_id_fkey
  foreign key (category_id) references public.ipa_categories (id) on delete cascade;

CREATE TABLE public.reading_tests (
    id TEXT PRIMARY KEY,                       -- e.g. 'cam-10-1', 'cam-16-1'
    book_series INTEGER NOT NULL,             -- e.g. 10, 16, 20
    test_number INTEGER NOT NULL,             -- e.g. 1, 2, 3, 4
    title TEXT NOT NULL,                      -- e.g. 'Cambridge IELTS 10 Test 1'
    total_questions INTEGER DEFAULT 40,
    category TEXT DEFAULT 'cambridge',
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL
);

CREATE TABLE public.reading_passages (
    id TEXT PRIMARY KEY,                       -- e.g. 'cam-10-1-1', 'cam-10-1-2'
    test_id TEXT NOT NULL REFERENCES public.reading_tests(id) ON DELETE CASCADE,
    part_number INTEGER NOT NULL,             -- 1, 2, 3
    title TEXT NOT NULL,
    content_html TEXT NOT NULL,               -- Toàn bộ nội dung bài đọc chuẩn HTML
    category TEXT,
    question_types JSONB DEFAULT '[]'::jsonb, -- e.g. ["True/False/Not Given", "Summary"]
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    UNIQUE (test_id, part_number)
);

CREATE TABLE public.reading_questions (
    id TEXT PRIMARY KEY,                       -- e.g. 'cam-10-1_q1'
    passage_id TEXT NOT NULL REFERENCES public.reading_passages(id) ON DELETE CASCADE,
    question_number INTEGER NOT NULL,         -- 1..40
    question_type TEXT NOT NULL,              -- 'tfng', 'fill-blank', 'matching-heading', 'multiple-choice'
    question_text TEXT,
    group_html TEXT,                          -- Đề mục nhóm (Questions 1-7, Instructions)
    group_id TEXT,
    question_html TEXT,                       -- Render form bài đọc
    block_config JSONB,                       -- Config đặc thù từng dạng câu
    correct_answer TEXT,                      -- Đáp án chuẩn
    explanation TEXT,                         -- Giải thích chi tiết từng bước
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    UNIQUE (passage_id, question_number)
);

CREATE TABLE public.reading_results (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    test_id TEXT NOT NULL REFERENCES public.reading_tests(id) ON DELETE CASCADE,
    score INTEGER NOT NULL,                   -- Số câu đúng (0 - 40)
    total_questions INTEGER DEFAULT 40,
    band_score NUMERIC(3, 1),                 -- Band quy đổi IELTS (e.g. 7.5, 8.0)
    time_spent_seconds INTEGER DEFAULT 0,
    user_answers JSONB DEFAULT '{}'::jsonb,   -- Câu trả lời thực tế của học viên
    completed_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    CHECK (score BETWEEN 0 AND total_questions),
    CHECK (band_score BETWEEN 0 AND 9)
);

CREATE TABLE public.speaking_topics (
    id TEXT PRIMARY KEY,                       -- e.g. 'speaking_p1_t1', 'speaking_p1_t2'
    topic_number INTEGER NOT NULL,            -- e.g. 1, 2, 3..
    topic_title TEXT NOT NULL,                -- e.g. 'Computers / Tablets'
    part_number INTEGER NOT NULL DEFAULT 1,   -- 1 (Part 1), 2 (Part 2), 3 (Part 3)
    category TEXT DEFAULT 'Part 1 Chủ đề',
    quarter TEXT DEFAULT 'Quý 3 (Tháng 9–12/2026)',
    total_questions INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL
);

CREATE TABLE public.speaking_questions (
    id TEXT PRIMARY KEY,                       -- e.g. 'speaking_p1_t1_q1'
    topic_id TEXT NOT NULL REFERENCES public.speaking_topics(id) ON DELETE CASCADE,
    question_number INTEGER NOT NULL,         -- 1, 2, 3..
    question_text TEXT NOT NULL,              -- e.g. 'In what conditions would you use a computer?'
    sample_answer TEXT,                       -- Bài mẫu tham khảo Band 8.0+
    vocabulary_hints JSONB DEFAULT '[]'::jsonb, -- Từ vựng gợi ý & collocations
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    UNIQUE (topic_id, id),
    UNIQUE (topic_id, question_number)
);

CREATE TABLE public.speaking_practice_records (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    topic_id TEXT NOT NULL REFERENCES public.speaking_topics(id) ON DELETE CASCADE,
    question_id TEXT,
    audio_url TEXT,                           -- Đường dẫn file ghi âm giọng nói
    user_transcript TEXT,                     -- Văn bản chuyển đổi từ giọng nói (Speech-to-Text)
    band_score NUMERIC(3, 1),                 -- Band tổng thể (e.g. 6.5, 7.0)
    fluency_score NUMERIC(3, 1),              -- Tiêu chí Fluency & Coherence
    lexical_score NUMERIC(3, 1),              -- Tiêu chí Lexical Resource
    grammar_score NUMERIC(3, 1),              -- Tiêu chí Grammatical Range & Accuracy
    pronunciation_score NUMERIC(3, 1),        -- Tiêu chí Pronunciation
    ai_feedback TEXT,                         -- Nhận xét và hướng dẫn sửa lỗi từ AI Giám khảo
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    FOREIGN KEY (topic_id, question_id)
      REFERENCES public.speaking_questions(topic_id, id) ON DELETE SET NULL (question_id),
    CHECK (band_score BETWEEN 0 AND 9),
    CHECK (fluency_score BETWEEN 0 AND 9),
    CHECK (lexical_score BETWEEN 0 AND 9),
    CHECK (grammar_score BETWEEN 0 AND 9),
    CHECK (pronunciation_score BETWEEN 0 AND 9)
);

create table public.eduwords (
  id integer primary key,
  title text not null,
  viword text not null,
  description text not null,
  videscription text not null,
  transcription text not null,
  example text not null,
  part_of_speech text,
  level text not null check (level in ('A1', 'A2', 'B1', 'B2', 'C1', 'C2')),
  created_at timestamptz not null default now()
);

create index on public.dictation_submissions (user_id);
create index on public.listening_results (user_id);
create index on public.writing_submissions (user_id);
create index on public.recommendations (user_id);
create index on public.learning_logs (user_id);
create index on public.documents (user_id);
create index on public.quiz_results (user_id);
create index on public.decks (user_id);
create index on public.quizzes (lesson_id);
create index on public.vocabulary (lesson_id);
create index on public.recommendations (vocabulary_id);
create index on public.questions (vocabulary_id);
create index on public.flashcards (vocabulary_id);
create index on public.flashcards (deck_id);
create index on public.questions (quiz_id);
create index on public.quiz_results (quiz_id);
create index on public.quiz_answers (question_id);
create index on public.listening_results (test_id);
create index on public.dictation_submissions (exercise_id);
create index on public.ipa_questions (category_id);
create index on public.reading_results (user_id);
create index on public.reading_results (test_id);
create index on public.speaking_practice_records (user_id);
create index on public.speaking_practice_records (topic_id);
create index on public.speaking_practice_records (question_id);

-- Explicit API grants keep default privileges from exposing new tables.
do $$
declare
  table_name text;
  predicate text;
begin
  foreach table_name in array array[
    'users', 'courses', 'lessons', 'vocabulary', 'decks', 'flashcards',
    'quizzes', 'questions', 'quiz_results', 'quiz_answers', 'documents',
    'document_chunks', 'learning_logs', 'recommendations', 'writing_submissions',
    'listening_tests', 'listening_sections', 'listening_questions', 'dictation_exercises',
    'dictation_sentences', 'ipa_categories', 'ipa_questions', 'listening_results',
    'dictation_submissions', 'reading_tests', 'reading_passages', 'reading_questions',
    'reading_results', 'speaking_topics', 'speaking_questions', 'speaking_practice_records',
    'eduwords'
  ] loop
    execute format('alter table public.%I enable row level security', table_name);
    execute format('revoke all on public.%I from public, anon, authenticated', table_name);
    execute format('grant select, insert, update, delete on public.%I to service_role', table_name);
  end loop;

  foreach table_name in array array[
    'courses', 'lessons', 'vocabulary', 'quizzes', 'questions', 'eduwords',
    'listening_tests', 'listening_sections', 'listening_questions',
    'dictation_exercises', 'dictation_sentences', 'ipa_categories', 'ipa_questions',
    'reading_tests', 'reading_passages', 'reading_questions', 'speaking_topics', 'speaking_questions'
  ] loop
    predicate := case table_name
      when 'vocabulary' then 'source = ''system'''
      when 'quizzes' then 'created_by = ''system'''
      when 'questions' then 'exists (select 1 from public.quizzes q where q.id = questions.quiz_id)'
      when 'listening_tests' then 'is_published'
      when 'listening_sections' then 'exists (select 1 from public.listening_tests t where t.id = listening_sections.test_id)'
      when 'listening_questions' then 'exists (select 1 from public.listening_sections s where s.id = listening_questions.section_id)'
      else 'true'
    end;
    execute format('grant select on public.%I to anon, authenticated', table_name);
    execute format('create policy read_catalog on public.%I for select to anon, authenticated using (%s)', table_name, predicate);
  end loop;

  foreach table_name in array array[
    'decks', 'documents', 'learning_logs', 'recommendations', 'writing_submissions',
    'quiz_results', 'listening_results', 'dictation_submissions', 'reading_results',
    'speaking_practice_records'
  ] loop
    execute format('grant select on public.%I to authenticated', table_name);
    execute format('create policy read_own on public.%I for select to authenticated using ((select auth.uid()) = user_id)', table_name);
  end loop;

  foreach table_name in array array[
    'decks', 'learning_logs', 'listening_results', 'dictation_submissions', 'reading_results'
  ] loop
    execute format('grant insert on public.%I to authenticated', table_name);
    execute format('create policy insert_own on public.%I for insert to authenticated with check ((select auth.uid()) = user_id)', table_name);
  end loop;
end
$$;

grant insert on public.documents to authenticated;
create policy insert_own on public.documents for insert to authenticated
  with check (
    (select auth.uid()) = user_id and status = 'processing'
    and split_part(file_path, '/', 1) = user_id::text
    and split_part(file_path, '/', 2) <> ''
    and file_path !~ '(^|/)[.]{1,2}(/|$)'
    and strpos(file_path, chr(92)) = 0
  );

revoke all on sequence public.dictation_sentences_id_seq from public, anon, authenticated;
grant usage on sequence public.dictation_sentences_id_seq to service_role;

grant select on public.users to authenticated;
grant insert (id, email, full_name, level, target_level, avatar_url, created_at, updated_at, last_login_at)
  on public.users to authenticated;
grant update (id, email, full_name, level, target_level, avatar_url, created_at, updated_at, last_login_at)
  on public.users to authenticated;
create policy read_own on public.users for select to authenticated
  using ((select auth.uid()) = id);
create policy insert_own on public.users for insert to authenticated
  with check ((select auth.uid()) = id and lower(email) = lower((select auth.jwt() ->> 'email')));
create policy update_own on public.users for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id and lower(email) = lower((select auth.jwt() ->> 'email')));

grant update, delete on public.decks to authenticated;
create policy update_own on public.decks for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy delete_own on public.decks for delete to authenticated
  using ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.flashcards to authenticated;
create policy manage_own on public.flashcards for all to authenticated
  using (exists (select 1 from public.decks d where d.id = flashcards.deck_id and d.user_id = (select auth.uid())))
  with check (exists (select 1 from public.decks d where d.id = flashcards.deck_id and d.user_id = (select auth.uid())));

grant select on public.quiz_answers to authenticated;
create policy read_own on public.quiz_answers for select to authenticated
  using (exists (select 1 from public.quiz_results r where r.id = quiz_answers.quiz_result_id and r.user_id = (select auth.uid())));

grant select on public.document_chunks to authenticated;
create policy read_own on public.document_chunks for select to authenticated
  using (exists (select 1 from public.documents d where d.id = document_chunks.document_id and d.user_id = (select auth.uid())));

grant update (is_dismissed) on public.recommendations to authenticated;
create policy dismiss_own on public.recommendations for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
