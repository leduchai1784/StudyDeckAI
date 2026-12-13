# Data Dictionary v1.0.0

- **Metadata:** id/external_id (string ổn định); schema_version (hợp đồng); content_version (revision của record); dataset_version (phiên bản release); language (en/vi/mul và biến thể hỗ trợ); source_ids/license_id/attribution (quyền và truy nguyên); review_status/reviewed_at/reviewer_id/review_evidence_id (kiểm duyệt); created_at/updated_at; checksum (SHA-256); is_active (không tự cho phép production).
- **Catalog:** course_id, level_id, unit_id, lesson_id là khóa cha–con; learning_objective_ids đến objective, knowledge_tags đến taxonomy, prerequisite_lesson_ids chỉ cạnh bắt buộc. estimated_minutes là phút nguyên; mastery_threshold là tỷ lệ 0–1. cefr_level và target band có thể null độc lập.
- **Activity/Assessment:** activity_type và question_type chọn nhánh schema; payload không nhận trường tùy ý. Question có maximum_score nội bộ, Answer Key Private là bản scorer-only, evidence có locator; offset ký tự dùng Unicode code point kết thúc loại trừ. Reading word_count dựa trên phân tách whitespace cho fixtures; locale scoring cần xác nhận. Âm thanh transcript dùng milliseconds; time_limit và duration có hậu tố rõ.
- **Vocabulary/Grammar:** lemma, normalized_lemma và POS không thay sense_id; một lemma có nhiều nghĩa. Nguồn giải nghĩa, bản dịch, ví dụ và audio không kế thừa quyền lẫn nhau.
- **Source, License, Review:** source_id là khóa registry; license_id là khóa bằng chứng, không gán nhãn mở nếu không có; permitted_surfaces và rights status khác với review. Mốc thu hồi rights không thay checksum nội dung cũ.
- **AI:** lesson feature từ catalog, user feature và interaction event là dữ liệu riêng; fixture bắt buộc synthetic. doc/chunk/citation gắn cùng nguồn đã xác minh; content_hash khác checksum bản ghi. Agent tools đóng `arguments` theo tool_name. Evaluation phân split theo nhóm nguồn và nhóm fixture.

Bảng tra đầy đủ đường dẫn, kiểu, trường bắt buộc và giá trị enum/const: `DATA_DICTIONARY.csv`. Với payload có oneOf, mỗi dòng trường chỉ áp dụng nhánh được ghi. Định nghĩa máy đọc trong `schemas/` là chuẩn khi dữ liệu và mô tả khác nhau.

## Phase 4 offline vocabulary in use
- `license.studydeck-pilot-draft`: decision UNVERIFIED for downstream rights; repository draft review only. No blanket reuse grant.
- `AI_ASSISTED`, `DRAFT`, `CONTENT_DRAFT`: original text, no human review claim, no service eligibility. Technical PASS is separate.
- `NOT_PRODUCED` audio: no URL, actual byte hash or measured runtime. Mandatory v1 transcript timing data are authoring estimates, not asset verification.
- Agent 1.1.0 fields live in the proposal input/output schemas only; baseline dictionary remains fixed.
