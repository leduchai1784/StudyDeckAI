# Điểm dừng sửa luồng học liệu — 2026-12-14

Dừng theo yêu cầu chủ dự án tại mốc 20% (trước đó đã hiểu nhầm là 20 giờ). Không tiếp tục sửa hoặc kiểm thử sau điểm bàn giao này.

- Baseline/HEAD khi bắt đầu: `5d02ed0`; working tree sạch.
- Nhánh làm việc: `fix/learning-navigation`. Thay đổi chưa commit; không push/merge.
- Không sửa Supabase, seed/import/deploy, assets/JSON/.mjs, ID, thuật toán SRS hoặc pilot Phase 4 offline.

## Luồng đã sửa trong mã

| Trước | Sau |
|---|---|
| `/flashcards` và `/learning?tab=cefr` mở các danh sách khác nhau | Cùng chuyển hướng `/learning/vocabulary`, dùng danh sách A1–C2 hiện có |
| IELTS/CEFR/Ngữ pháp nằm trong các tab “Lộ trình của bạn” | Các đích riêng `/learning/ielts`, `/learning/vocabulary`, `/learning/grammar`; giữ bốn kỹ năng ở Học tập |
| Ghi công IELTS dài chiếm danh sách/chi tiết | Nút “Nguồn & giấy phép” mở thông tin đầy đủ và trạng thái bản dịch chờ duyệt |
| Home tiếp tục/ôn đến hạn đều mở danh sách chung | Tiếp tục truyền bộ/chỉ số đã lưu; ôn đến hạn mở màn review SM2 hiện có |
| Một số tải lỗi không dừng spinner; chi tiết grammar có fallback bài mẫu | Catch/finally, thời hạn tải và retry; không chọn bài mẫu khi thiếu/lỗi Cloud |

Thêm helper chọn đúng bộ theo ID; ưu tiên thứ tự catalog gốc trước danh sách yêu thích để không lệch vị trí tiếp tục bộ IELTS. Không sửa favorite/progress storage. Các route chi tiết được push để Back về danh sách gốc.

## File đã sửa

- `lib/app/routes/user_routes.dart`, `lib/features/home/screens/home_screen.dart`.
- Learning: `learning_overview.dart`, `learning_roadmap_screen.dart`, `course_list_screen.dart`, `ielts_topic_screen.dart`; thêm `widgets/content_sources_button.dart`.
- Flashcard: `deck_detail_screen.dart`, `flashcard_review_screen.dart`, `deck_quiz_screen.dart`; thêm `deck_words.dart`.
- Grammar: `grammar_lesson_detail_screen.dart`.
- Tests: cập nhật `learning_roadmap_screen_test.dart`; thêm `learning_navigation_flow_test.dart`.

## Kết quả và phần còn lại

- `flutter test --no-pub test/features/learning_navigation_flow_test.dart --reporter expanded`: **16 PASS**. Route thực + HTTP fixture local; hai alias CEFR, IELTS/grammar, Back, tiếp tục CEFR/IELTS đúng vị trí, favorite/progress được giữ, thẻ đến hạn, lỗi/retry và không fallback mẫu. Log: `scratch/learning-navigation-tests.log`.
- `flutter test --no-pub --dart-define=USE_CLOUD_CATALOG=false test/features/learning_roadmap_screen_test.dart test/features/reading_sample_cluster_test.dart --reporter expanded`: **8 PASS**, hồi quy fixture có chỉ định rõ. Log: `scratch/learning-navigation-fixtures.log`.
- Formatter đã chạy trên 14 file Dart sửa/thêm; `git diff --check` đạt.
- Analyze cuối: không error; **1 warning mới** (`unused_local_variable`, test dòng 365), **1 info mới** (`curly_braces_in_flow_control_structures`, test dòng 236), và **2 infos có sẵn** ở AI chat. Cần xử lý hai mục mới khi tiếp tục; chưa sửa vì đã được yêu cầu dừng.
- APK debug build/install thành công trên `emulator-5554`; không xóa dữ liệu hoặc phiên. Smoke tự động chưa hoàn thành: chưa đi qua được bước điểm vào Học tập, chưa kết luận nguyên nhân app/automation. Phần tắt mạng của script chưa chạy, nên mạng emulator chưa bị thay đổi.
- Chưa xác minh native Back/tiếp tục/due với dữ liệu thật, mất mạng native → retry, web hoặc thiết bị vật lý. Không chạy full suite. Chưa đạt nghiệm thu/không đánh dấu DONE.
- Bước tiếp theo nếu chủ dự án yêu cầu tiếp tục: sửa hai lint mới, hoàn tất smoke một lượt và review diff; cập nhật CURRENT_STATE/TASKS/CHANGELOG sau khi xác minh. Không mở rộng phạm vi.
