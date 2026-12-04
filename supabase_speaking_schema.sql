-- ==============================================================================
-- STUDYDECK AI - HỆ THỐNG CƠ SỞ DỮ LIỆU SPEAKING (IELTS SPEAKING FORECAST)
-- Bảng lưu trữ Danh mục chủ đề, Câu hỏi luyện nói, Bản ghi chấm điểm AI
-- ==============================================================================

-- 1. BẢNG CHỦ ĐỀ SPEAKING (SPEAKING TOPICS)
CREATE TABLE IF NOT EXISTS public.speaking_topics (
    id TEXT PRIMARY KEY,                       -- e.g. 'speaking_p1_t1', 'speaking_p1_t2'
    topic_number INTEGER NOT NULL,            -- e.g. 1, 2, 3..
    topic_title TEXT NOT NULL,                -- e.g. 'Computers / Tablets'
    part_number INTEGER NOT NULL DEFAULT 1,   -- 1 (Part 1), 2 (Part 2), 3 (Part 3)
    category TEXT DEFAULT 'Part 1 Chủ đề',
    quarter TEXT DEFAULT 'Quý 3 (Tháng 9–12/2026)',
    total_questions INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Index tra cứu theo part_number và topic_number
CREATE INDEX IF NOT EXISTS idx_speaking_topics_part ON public.speaking_topics(part_number);
CREATE INDEX IF NOT EXISTS idx_speaking_topics_number ON public.speaking_topics(topic_number);

-- 2. BẢNG CÂU HỎI SPEAKING (SPEAKING QUESTIONS)
CREATE TABLE IF NOT EXISTS public.speaking_questions (
    id TEXT PRIMARY KEY,                       -- e.g. 'speaking_p1_t1_q1'
    topic_id TEXT NOT NULL REFERENCES public.speaking_topics(id) ON DELETE CASCADE,
    question_number INTEGER NOT NULL,         -- 1, 2, 3..
    question_text TEXT NOT NULL,              -- e.g. 'In what conditions would you use a computer?'
    sample_answer TEXT,                       -- Bài mẫu tham khảo Band 8.0+
    vocabulary_hints JSONB DEFAULT '[]'::jsonb, -- Từ vựng gợi ý & collocations
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Index tra cứu theo topic_id
CREATE INDEX IF NOT EXISTS idx_speaking_questions_topic_id ON public.speaking_questions(topic_id);

-- 3. BẢNG LƯU KẾT QUẢ / BẢN GHI LUYỆN NÓI CỦA HỌC VIÊN (SPEAKING PRACTICE RECORDS)
CREATE TABLE IF NOT EXISTS public.speaking_practice_records (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    topic_id TEXT NOT NULL REFERENCES public.speaking_topics(id) ON DELETE CASCADE,
    question_id TEXT REFERENCES public.speaking_questions(id) ON DELETE SET NULL,
    audio_url TEXT,                           -- Đường dẫn file ghi âm giọng nói
    user_transcript TEXT,                     -- Văn bản chuyển đổi từ giọng nói (Speech-to-Text)
    band_score NUMERIC(3, 1),                 -- Band tổng thể (e.g. 6.5, 7.0)
    fluency_score NUMERIC(3, 1),              -- Tiêu chí Fluency & Coherence
    lexical_score NUMERIC(3, 1),              -- Tiêu chí Lexical Resource
    grammar_score NUMERIC(3, 1),              -- Tiêu chí Grammatical Range & Accuracy
    pronunciation_score NUMERIC(3, 1),        -- Tiêu chí Pronunciation
    ai_feedback TEXT,                         -- Nhận xét và hướng dẫn sửa lỗi từ AI Giám khảo
    created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Index tra cứu kết quả theo user
CREATE INDEX IF NOT EXISTS idx_speaking_practice_user_id ON public.speaking_practice_records(user_id);

-- ==============================================================================
-- CẤU HÌNH BẢO MẬT ROW LEVEL SECURITY (RLS)
-- ==============================================================================

ALTER TABLE public.speaking_topics ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.speaking_questions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.speaking_practice_records ENABLE ROW LEVEL SECURITY;

-- Cho phép tất cả người dùng (kể cả khách / anon) đọc danh sách chủ đề & câu hỏi
CREATE POLICY "Allow public read speaking_topics" ON public.speaking_topics
    FOR SELECT USING (true);

CREATE POLICY "Allow public read speaking_questions" ON public.speaking_questions
    FOR SELECT USING (true);

-- Cho phép service role thao tác toàn quyền (Seed data)
CREATE POLICY "Allow service role all speaking_topics" ON public.speaking_topics
    FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "Allow service role all speaking_questions" ON public.speaking_questions
    FOR ALL USING (auth.role() = 'service_role');

-- Bản ghi luyện nói: Học viên chỉ được xem và ghi kết quả của chính mình
CREATE POLICY "Users can read own speaking records" ON public.speaking_practice_records
    FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own speaking records" ON public.speaking_practice_records
    FOR INSERT WITH CHECK (auth.uid() = user_id);
