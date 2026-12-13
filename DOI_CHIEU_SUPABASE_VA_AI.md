# Đối chiếu học liệu, Supabase và khả năng triển khai AI

## 1. Phạm vi và quyền truy cập

Đã kiểm tra trực tiếp REST API của project cấu hình trong app bằng khóa anon hiện có; chỉ GET ID, không đăng nhập giả người dùng, không import SQL, không thay đổi database. Thời điểm UTC và kết quả từng bảng nằm trong `SUPABASE_CONTENT_AUDIT.json`.

Chưa có quyền đọc PostgreSQL catalog hoặc vượt RLS. Đã đề xuất kết nối plugin Supabase; người sở hữu cần cài/kết nối và cấp quyền vào đúng project để kiểm tra sâu hơn. Không gửi mật khẩu hoặc service_role vào chat. Khi chưa kết nối, kết luận chỉ áp dụng cho dữ liệu nhìn thấy qua khóa ứng dụng, không phải toàn bộ database.

## 2. SQL trong repo so với API trực tiếp

| File | Nội dung local | Kết quả trực tiếp |
|---|---|---|
| supabase_seed_data.sql | 3 courses, 3 decks, 2 flashcards | Các bảng trả HTTP 200 nhưng không thấy ID nào bằng anon |
| supabase_seed_grammar.sql | 1 course, 31 lessons, 168 quizzes, 7.246 questions; ID duy nhất trong từng bảng/file | Các bảng trả HTTP 200 nhưng không thấy ID nào bằng anon |
| supabase_seed_eduwords.sql | Tạo eduwords; 180 mục, 180 ID | HTTP 404, PGRST205 |
| supabase_reading_schema.sql | Tạo reading_tests, reading_passages, reading_questions, reading_results; không có seed VALUES | Cả 4 endpoint trả HTTP 404, PGRST205 |
| supabase_speaking_schema.sql | Tạo speaking_topics, speaking_questions, speaking_practice_records; không có seed VALUES | Cả 3 endpoint trả HTTP 404, PGRST205 |

**Đã xác minh:** courses, decks, flashcards, lessons, quizzes, questions có endpoint đọc ID phản hồi thành công. **Chưa xác minh:** seed có thực sự nằm trong bảng nhưng bị RLS ẩn hay không. Không có ID seed nào nhìn thấy trong lượt kiểm tra; không được ghi nhận đây là các mục chắc chắn chưa import. PGRST205 chỉ cho thấy bảng không được tìm thấy trong schema cache/API hiện tại; chưa đủ chứng minh bảng không tồn tại vật lý. Chưa so sánh nội dung từng trường vì chưa đọc được bản ghi tương ứng.

Các con số SQL là kết quả đọc literal INSERT VALUES bằng script, không phải đã thực thi SQL thành công. Không phải mọi biểu thức SQL đều được diễn giải. Chưa đối chiếu kiểu cột, index, policy, trigger, extension hoặc routine thực tế trên server.

Hai seed courses dùng tập cột khác nhau: seed tổng dùng category/is_published/total_lessons, seed grammar dùng topic/thumbnail_url. Chưa thể xác nhận schema live hỗ trợ đủ hai tập cột; seed grammar còn cập nhật title khi trùng ID. Bảng eduwords trong SQL có ID INTEGER và CHECK level A1–C2, không thể nhập thẳng bộ IELTS mới dùng ID lớn và level IELTS vào schema đó. Phải thiết kế mapping/migration sau khi xác minh schema live.

**Điểm cần xử lý trước khi import:** `supabase_seed_data.sql` cấp ALL cho anon và tắt RLS trên mọi bảng public. Không chạy nguyên file này trên project đang dùng. Đây là câu lệnh thực sự có trong file, không phải kết luận RLS hiện đang tắt trên server. Các file tạo policy chưa bảo đảm chạy lại không lỗi; seed EduWords dùng ON CONFLICT UPDATE có thể ghi đè chỉnh sửa. Cần tách migration quyền truy cập và import học liệu trước khi đồng bộ.

## 3. Dữ liệu thực sự dùng trong app

Route `/learning` hiện mở `CourseListScreen`, là giao diện khóa học/ngữ pháp cũ theo yêu cầu khôi phục. Có file màn hình lộ trình mới trong repo không có nghĩa đang là màn Bài học chính.

- EduWords hiện có 180 thẻ local. Bộ IELTS mới có 19 chủ đề/380 mục trong assets; không đồng nghĩa 380 mục đã nằm trên Supabase hoặc có lối mở từ tab Bài học cũ. Nội dung mới còn trạng thái pending, chờ giảng viên duyệt.
- Ngữ pháp có kho JSON local; các màn kỹ năng còn đọc mock Dart/assets. Reading JSON và mock Dart là hai bộ cần kiểm kê riêng, không cộng thành tổng duy nhất.
- Tiến độ thẻ và mục tiêu có dùng SharedPreferences. Không thể coi dữ liệu lưu trên máy là đã đồng bộ vào learning_logs.
- `LearningService` có phương thức ghi learning_logs; việc tồn tại phương thức chưa chứng minh luồng làm bài gọi nó.

Đây là kiểm tra code và API, chưa chạy lại app hoặc nghiệm thu thao tác trên thiết bị trong lượt này. Bảng kiểm kê học liệu rộng hơn nằm ở `KIEM_KE_HOC_LIEU_DOT_1.md`; không lấy số liệu local trong đó làm số liệu Supabase.

## 4. Đủ làm RAG, Recommendation và Agent chưa?

Probe bổ sung với limit=0: documents, document_chunks, recommendations, learning_logs, quiz_results, quiz_answers, vocabulary và writing_submissions trả HTTP 200; listening_exercises trả 404/PGRST205. Không lấy bản ghi các bảng này, nên chưa biết số mục, nội dung, vector hay chất lượng log. Endpoint có phản hồi không chứng minh pipeline AI đã hoạt động.

| Hạng mục | Có thể tận dụng | Còn thiếu để nghiệm thu |
|---|---|---|
| RAG | Giải thích ngữ pháp, bài đọc, ví dụ và hồ sơ nguồn local | Tập nội dung được duyệt và được phép sử dụng; phiên bản bài; chia đoạn có vị trí nguồn; retrieval thực sự; dẫn chứng mở đúng đoạn; bộ câu hỏi đo chất lượng |
| Recommendation | Thẻ, quiz, khảo sát, tiến độ ôn thẻ local | Danh mục hoạt động chung với ID/skill/level/phút/status; kết quả và lỗi theo câu hỏi; quy tắc chọn bài; ghi nhận phản hồi sau học; đồng bộ dữ liệu cần thiết |
| Agent trợ lý | Hội thoại AI và dữ liệu học liệu làm nền | Công cụ đọc tiến độ/chọn bài/cập nhật kế hoạch; kiểm soát quyền; trạng thái kế hoạch; kiểm tra tool call và kết quả thực thi |

`lib/services/recommendation_service.dart` hiện là lớp rỗng. `DocumentService` mới tạo/đọc hồ sơ tài liệu với status processing, chưa là pipeline RAG. Luồng Gemini đã kiểm tra gửi hội thoại tới generateContent; chưa chứng minh có retrieval hay công cụ Agent. Tài liệu schema nhắc pgvector không chứng minh extension/index/vector đã triển khai trên server.

**Kết luận:** có nguyên liệu để xây demo nhỏ sau khi chọn và duyệt một cụm học liệu, chưa đủ bằng chứng để nói ba tính năng đã sẵn sàng. Không cần nhập hàng loạt để bắt đầu. Ưu tiên một bài đánh giá, một bài luyện tiếp khác cho cùng kỹ năng, giải thích có nguồn và log kết quả nhất quán.

## 5. Các phần tiếp theo, theo thứ tự

1. Hoàn tất kết nối Supabase: đọc catalog và policy để phân biệt bảng thiếu, cache/API chưa expose và RLS ẩn. Chỉ đọc dữ liệu học liệu, không lấy hồ sơ người dùng.
2. Đối chiếu ID rồi nội dung các cột giữa seed và dữ liệu đọc được; xuất nhóm đã có/thiếu/khác/chưa xác minh. Chưa import ở bước kiểm kê này.
3. Chọn cụm A2–B1 hoặc IELTS nhỏ, xác nhận nguồn và người duyệt; bổ sung metadata ở đúng schema hiện có.
4. Nghiệm thu mở bài, nộp bài, xem giải thích và lưu kết quả trên thiết bị. Sau đó mới làm Recommendation, RAG và Agent lần lượt.

## 6. Chạy lại và giới hạn

`python tool/audit_supabase_content.py` kiểm kê 5 file SQL ở gốc repo. Thêm `--live` để GET ID qua Supabase REST API, không thực thi SQL. Có phân trang ID theo thứ tự, chỉ so sánh khi số lượng khớp tổng API công bố; các trang không phải snapshot giao dịch. Các bảng AI/log chỉ probe với limit=0, không lấy bản ghi cá nhân. Kết quả ghi đè báo cáo JSON tại gốc repo. Script không xuất khóa truy cập. Không suy luận số hàng vật lý từ dữ liệu anon. Lexer chỉ hỗ trợ dạng seed hiện tại, không thay thế PostgreSQL parser; rows_without_literal_id ghi số dòng không đọc được ID literal. Chạy `python tool/test_audit_supabase_content.py` để kiểm tra parser.

Không sửa Flutter, không chạy lại app và không nhập dữ liệu lên server trong lượt kiểm kê này.

## 7. Review độc lập

Antigravity đã review qua phiên Herdr hiện có, chỉ đọc file. Đã xử lý hai điểm P1: phân trang ID thay cho giới hạn một dòng, và bổ sung probe các bảng AI/log. Đã bổ sung cảnh báo lệch schema courses và EduWords/IELTS. Hai kiểm thử parser/phân trang đều đạt; đã chạy lại API sau sửa. Các giới hạn còn lại: lexer chỉ dành cho mẫu SQL hiện tại; chưa có quyền catalog/RLS, chưa so sánh nội dung live, chưa nghiệm thu trên thiết bị. Review không tự xác minh API trực tiếp; kết quả live do Codex chạy được lưu trong JSON.

Lượt review lại không phát hiện P0/P1/P2 trong phạm vi 5 seed hiện tại. Đã xử lý thêm góp ý P3: bỏ COUNT không cần thiết khi chỉ probe metadata và dừng sớm nếu tổng bản ghi giảm giữa các trang.
