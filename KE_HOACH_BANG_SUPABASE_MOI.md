# Thứ tự tạo bảng Supabase cho StudyDeck AI

Project đích là `sxrbxlsuuqidjrpgzxwb`. Danh sách này dựa trên các màn hình và dịch vụ đang được gọi trong app.

| Thời điểm | Bảng | Mục đích |
| --- | --- | --- |
| Đợt đầu | `public.users` | Đồng bộ hồ sơ khi đăng nhập, đăng ký và sửa tên. |
| Khi cần đồng bộ giữa thiết bị | `decks`, `flashcards` và bảng kết quả của từng kỹ năng | Đồng bộ bộ thẻ cá nhân và tiến độ. Nối màn hình với Supabase trong cùng đợt triển khai. |
| Khi chuyển học liệu lên server | `courses`, `lessons`, `quizzes`, `questions`, `eduwords` và các bảng Listening, Dictation, IPA, Reading, Speaking | Chuyển từng nhóm học liệu từ JSON/Dart khi cần cập nhật nội dung mà không phát hành bản app mới. |
| Khi triển khai tính năng dùng dữ liệu này | `documents`, `document_chunks`, `learning_logs`, `recommendations` | Lưu tài liệu, cung cấp dữ liệu cho RAG, ghi hoạt động học và lưu đề xuất. |

## Đợt đầu: hồ sơ người học

- Dùng `public.users.id` kiểu UUID làm khóa chính và tham chiếu `auth.users.id`. Supabase Auth quản lý thông tin xác thực.
- Các cột hồ sơ app đang đọc hoặc gửi gồm `email`, `full_name`, `avatar_url`, `role`, `level`, `target_level`, `created_at`, `updated_at` và `last_login_at`.
- Bật RLS. Tài khoản đã đăng nhập chỉ có quyền truy cập hồ sơ mang ID của chính mình. Bỏ `role` khỏi các lệnh `upsert` của app, đặt mặc định `Learner` trong database và giới hạn quyền thay đổi cột đó ở phía quản trị.
- Kiểm tra đăng ký, xác nhận email, đăng nhập và sửa tên. Kiểm tra hồ sơ xuất hiện trên database sau khi có phiên đăng nhập vì lần ghi lúc đăng ký có thể diễn ra trước khi phiên được cấp. Xác minh hai tài khoản thử không thể đọc hoặc sửa hồ sơ của nhau và tài khoản người học không thể tự đổi `role`.

## Đợt chuyển học liệu Listening

- Listening gồm `listening_tests`, `listening_sections`, `listening_questions`.
- Dictation gồm `dictation_exercises`, `dictation_sentences`.
- IPA gồm `ipa_categories`, `ipa_questions`.

Học liệu của cả ba nhóm đã được đối chiếu với nguồn local. JSON Dictation có thêm 50 câu chưa có trên project cũ. Khi nhập vào project mới, dùng quy trình nhập dành cho quản trị viên và cấp quyền đọc học liệu theo nhu cầu của app. Script seed hiện tại dùng publishable key để ghi, nên cần điều chỉnh cách nhập để giữ nguyên giới hạn quyền của app.

## Mã nguồn và tài liệu đối chiếu

- Luồng đăng nhập và hồ sơ: [AuthService](lib/services/auth_service.dart), [UserService](lib/services/user_service.dart), [UserModel](lib/models/user.dart).
- Nguồn học liệu trong app: [GrammarLessonsRepository](lib/features/grammar/data/grammar_lessons_repository.dart), [EduwordsService](lib/services/eduwords_service.dart), [ListeningMockData](lib/features/skills/listening/data/listening_mock_data.dart) và [DictationArchiveRepository](lib/features/skills/listening/data/dictation_archive_repository.dart).
- Tham khảo [đặc tả cơ sở dữ liệu](StudyDeckAI_Database_Schema.md), [migration và seed hiện tại](supabase/README.md) và [script seed Listening](tool/seed_listening_to_supabase.dart).
