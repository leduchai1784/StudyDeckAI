-- ==============================================================================
-- STUDYDECK AI - HỆ THỐNG CƠ SỞ DỮ LIỆU READING (CAMBRIDGE IELTS 10 - 20)
-- Bảng lưu trữ Đề thi, Bài đọc (Passages), Câu hỏi & Đáp án, Lịch sử làm bài
-- ==============================================================================

-- 1. BẢNG ĐỀ THI READING (READING TESTS)
CREATE TABLE IF NOT EXISTS public.reading_tests (
    id TEXT PRIMARY KEY,                       -- e.g. 'cam-10-1', 'cam-16-1'
    book_series INTEGER NOT NULL,             -- e.g. 10, 16, 20
    test_number INTEGER NOT NULL,             -- e.g. 1, 2, 3, 4
    title TEXT NOT NULL,                      -- e.g. 'Cambridge IELTS 10 Test 1'
    total_questions INTEGER DEFAULT 40,
    category TEXT DEFAULT 'cambridge',
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 2. BẢNG BÀI ĐỌC (READING PASSAGES)
CREATE TABLE IF NOT EXISTS public.reading_passages (
    id TEXT PRIMARY KEY,                       -- e.g. 'cam-10-1-1', 'cam-10-1-2'
    test_id TEXT NOT NULL REFERENCES public.reading_tests(id) ON DELETE CASCADE,
    part_number INTEGER NOT NULL,             -- 1, 2, 3
    title TEXT NOT NULL,
    content_html TEXT NOT NULL,               -- Toàn bộ nội dung bài đọc chuẩn HTML
    category TEXT,
    question_types JSONB DEFAULT '[]'::jsonb, -- e.g. ["True/False/Not Given", "Summary"]
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Index tra cứu theo test_id
CREATE INDEX IF NOT EXISTS idx_reading_passages_test_id ON public.reading_passages(test_id);

-- 3. BẢNG CÂU HỎI & ĐÁP ÁN (READING QUESTIONS)
CREATE TABLE IF NOT EXISTS public.reading_questions (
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
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Index tra cứu theo passage_id và số thứ tự câu
CREATE INDEX IF NOT EXISTS idx_reading_questions_passage_id ON public.reading_questions(passage_id);
CREATE INDEX IF NOT EXISTS idx_reading_questions_number ON public.reading_questions(question_number);

-- 4. BẢNG KẾT QUẢ BÀI THI CỦA NGƯỜI DÙNG (READING RESULTS)
CREATE TABLE IF NOT EXISTS public.reading_results (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    test_id TEXT NOT NULL REFERENCES public.reading_tests(id) ON DELETE CASCADE,
    score INTEGER NOT NULL,                   -- Số câu đúng (0 - 40)
    total_questions INTEGER DEFAULT 40,
    band_score NUMERIC(3, 1),                 -- Band quy đổi IELTS (e.g. 7.5, 8.0)
    time_spent_seconds INTEGER DEFAULT 0,
    user_answers JSONB DEFAULT '{}'::jsonb,   -- Câu trả lời thực tế của học viên
    completed_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Index tra cứu kết quả theo user
CREATE INDEX IF NOT EXISTS idx_reading_results_user_id ON public.reading_results(user_id);

-- ==============================================================================
-- CẤU HÌNH BẢO MẬT ROW LEVEL SECURITY (RLS)
-- ==============================================================================

ALTER TABLE public.reading_tests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reading_passages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reading_questions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reading_results ENABLE ROW LEVEL SECURITY;

-- Cho phép tất cả người dùng (kể cả khách / anon) đọc đề thi, bài đọc và câu hỏi
CREATE POLICY "Allow public read reading_tests" ON public.reading_tests
    FOR SELECT USING (true);

CREATE POLICY "Allow public read reading_passages" ON public.reading_passages
    FOR SELECT USING (true);

CREATE POLICY "Allow public read reading_questions" ON public.reading_questions
    FOR SELECT USING (true);

-- Cho phép service role thao tác toàn quyền (Seed data)
CREATE POLICY "Allow service role all reading_tests" ON public.reading_tests
    FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "Allow service role all reading_passages" ON public.reading_passages
    FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "Allow service role all reading_questions" ON public.reading_questions
    FOR ALL USING (auth.role() = 'service_role');

-- Kết quả thi: Người dùng chỉ được xem và tạo kết quả của chính mình
CREATE POLICY "Users can read own reading results" ON public.reading_results
    FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own reading results" ON public.reading_results
    FOR INSERT WITH CHECK (auth.uid() = user_id);
