# Phase 3 → Phase 3.5

Trạng thái **READY_FOR_CODEX_REVIEW**, không phải INTEGRATION_READY hoặc PRODUCTION_READY.

1. Clone đúng nhánh `data/studydeck-dataset`, pin bản release và chạy hai entry points ở README. Đọc baseline SHA để giữ ID và graph; không tạo lại khóa. Kiểm Dart binding nullable `cefr_level`, số band và kiểu enum; đối chiếu schema_version.
2. Bất biến **OPEN-01**: kiểm thông tin trả về của endpoint placement với anon và authenticated; không lộ đáp án/citation private/transcript trước thời điểm cho phép. Tách DTO client và authoring; kiểm grant/RLS staging. **OPEN-02**: quyết định stable external ID↔UUID và mapping int EduWord/legacy, bảo toàn favorites/progress. **OPEN-03**: chọn layout kho RAG chung tách private, policy quyền/revocation và model/dimension sau. **OPEN-04**: thống nhất canonical SHA giữa Python/Dart/Postgres và cách xác minh asset từ staging.
3. Kiểm tra lesson blueprint không thể được phục vụ như lesson; quay lại source registry, asset manifest và hỗ trợ giáo viên duyệt. Người dùng thật, keys, video/audio bên thứ ba và con trỏ quyền chưa xác minh không vào Git hay sản xuất.
4. Chạy thử dry-run ở staging sau khi Hải và Codex cho phép; kể cả trường hợp RLS khác migration, idempotency, score owner-only, graph lỗi, và rollback không ghi đè dữ liệu tiến độ.
5. Dừng sau xác nhận kết quả Phase 3.5. Phase 4 đề xuất một slice liên kết A1 giới thiệu bản thân và IELTS Foundation ghi thông tin, có nội dung nguyên bản/audio hợp lệ hoặc đánh dấu thiếu, làm pilot nhỏ trước khi mở rộng. Không bắt đầu Phase 4 từ gói này.
