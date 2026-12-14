# Kho từ vựng/ngữ pháp đã nhập và nối app — 2026-12-14

Kết quả: **IMPLEMENTED / INTEGRATION_VERIFIED** cho import và transport catalog; **DEVICE_VERIFIED trong phạm vi smoke Android emulator**. Chủ dự án xác nhận dữ liệu thuộc quyền sử dụng của mình và yêu cầu rõ “Đưa lên đi đó là dữ liệu của tao”. Đó là xác nhận của chủ dự án, không phải kiểm định ngôn ngữ/giấy phép độc lập. Bản dịch Word Atlas giữ nguyên `pending`, attribution CC BY 4.0 và ghi chú rà soát. Không tự đánh dấu phase hoặc kiểm duyệt chuyên môn DONE.

Báo cáo này cập nhật trạng thái BLOCKED của [audit trước import](CONTENT_IMPORT_REVIEW.md). Chỉ nhập kho từ vựng/ngữ pháp lớn đã rà; pilot 10 bài bị loại khỏi phạm vi, không bị xóa. Reading/Listening/Writing/Speaking archive và dữ liệu AI khác chưa import.

## Dữ liệu trên Supabase thật

Dự án duy nhất: `sxrbxlsuuqidjrpgzxwb` / Free. Dùng các bảng `courses`, `lessons`, `vocabulary` hiện có, không migration/DDL, không sửa RLS, không deploy function hoặc gọi LLM.

| Namespace `studydeck.catalog.v1.*` | Bài/bộ học | Mục từ | Trạng thái |
|---|---:|---:|---|
| `cefr` | 6 bộ A1–C2 | 180 | ready |
| `ielts_legacy` | 15 chủ đề | 300 | ready |
| `ielts_open` | 19 chủ đề | 380 | ready |
| `grammar` | 31 bài, gồm 7.246 câu luyện tập | 0 | ready |
| Tổng nhập mới | **71** | **860** | 4 khóa |

Không cộng 860 vocabulary vào số bài. Các hàng seed có sẵn được giữ nguyên: tổng bảng hiện là 5 courses / 72 lessons / 861 vocabulary; `eduwords` vẫn 1 hàng cũ.

**Hợp đồng lưu trữ:** `courses.topic` xác định namespace; `description` chứa release format/hash/trạng thái/số bài và xác nhận xuất bản demo của chủ dự án. `lessons.content` lưu JSON versioned `studydeck.catalog.lesson.v1` trong cột text hiện có, giữ toàn bộ cấu trúc bài, metadata, bản dịch, ID và thứ tự gốc. Với vocabulary topic, `vocabulary_bindings` lưu ánh xạ ID gốc → UUID thật của từng hàng `vocabulary`, có FK đến lesson thật. UUID cấp một lần trong transaction rồi được giữ lại khi chạy lại. Không hash title để tạo identity, không đổi nghĩa để gộp từ cùng mặt chữ.

380 ID lớn được giữ ở payload dưới dạng số chính xác, còn khóa nội bộ `vocabulary.id` là UUID như schema hiện tại. Không ép chúng vào `eduwords.id` int32, không tạo bảng catalog thứ hai. Đây là adapter cho schema hiện tại; private typed identity bridge và catalog approval migration cũ **chưa triển khai**, không tuyên bố đã hoàn tất toàn bộ nền tảng đó. Không tự áp dụng migration catalog cũ vì default pending sẽ cần reconciliation với release demo này.

**Tính toàn vẹn:** mỗi bài/bộ nhập trong transaction có advisory lock namespace; chạy lại tái sử dụng rows/mapping. Cùng release khác source hash hoặc khác nội dung bị từ chối thay vì ghi đè. Publish cuối kiểm tra đủ 71 lesson/860 vocabulary và ánh xạ rồi chuyển cả 4 course sang ready trong một transaction. Đây là import theo batch có thể tiếp tục, không phải một transaction bao trùm toàn bộ 5 MB. Snapshot catalog trước import và SQL cụ thể được giữ ở `scratch/content-publish/` (Git-ignored); không chứa session/provider secret.

Đối chiếu SQL sau import xác nhận toàn bộ rows catalog có trước không đổi và số rows users/onboarding/decks/flashcards/quiz_results/learning_logs không đổi. Import không có câu lệnh ghi các bảng người học; không tạo điểm số/tiến độ hoặc sửa trạng thái consent.

## App đã kết nối

- `CloudLearningCatalog` dùng Supabase SDK hiện có, truy vấn namespace và release ready, phân trang, kiểm tra format/ID/số lượng/thứ tự; cache nội dung công khai sau khi đọc đủ. Chỉ GET, không user_id, không khóa đặc quyền.
- `EduwordsService.fetchWords/fetchWordsByLevel` đọc 180 CEFR + 680 IELTS từ Cloud. ID thẻ, deck membership và thứ tự cũ giữ nguyên; không fallback sang fixtures khi lỗi Cloud.
- `GrammarLessonsRepository.getAllLessons` đọc 31 payload và tiếp tục dùng model/màn hình cũ. `LearningRoadmapScreen` hiển thị đủ 34 topic IELTS; CEFR và grammar dùng cùng transport. Thêm xử lý lỗi/thử lại cho catalog/grammar.
- Trong production/default build, `USE_CLOUD_CATALOG=true`. `--dart-define=USE_CLOUD_CATALOG=false` chỉ chọn lại đường assets rõ ràng cho fixture/local tests; không phải fallback tự động.
- Một lỗi thực được phát hiện qua probe: SDK hiện tại mặc định order descending. Đã chỉ định `ascending:true` cho order_index và UUID, thêm assertion query order; live probe sau sửa PASS. Không thay thứ tự để test pass.
- Attribution Word Atlas, URL nguồn/giấy phép và phạm vi bản dịch AI đang chờ rà soát được hiển thị ở catalog IELTS.

## Kiểm tra đã thực hiện

| Lệnh/check | Kết quả thực tế |
|---|---|
| `python tool/publish_learning_catalog.py` | Tạo 71 SQL batch, không tự có DB credentials/transport |
| `node tool/test_publish_learning_catalog.mjs` | **8 PASS**: nhập local đầy đủ, rerun giữ UUID, round-trip ID lớn/metadata/thứ tự, 31 grammar nguyên vẹn, conflict rollback, giữ history, publish đủ batch; adversarial quote/dollar delimiter không thực thi SQL |
| `flutter test --no-pub test/unit/cloud_learning_catalog_test.dart test/unit/cloud_learning_catalog_live_test.dart --dart-define=LIVE_CATALOG_READ=true` | **9 PASS**, gồm **1 test Cloud thật** qua public app configuration, chỉ GET; so sánh đủ 860 thẻ/31 bài với files, parse models và đếm 7.246 câu |
| `flutter test --no-pub --dart-define=USE_CLOUD_CATALOG=false test/features/reading_sample_cluster_test.dart test/features/learning_roadmap_screen_test.dart` | **8 PASS**, fixture regression favorites/due/resume và navigation, không phải Cloud acceptance |
| Python preflight và importer fixture từ audit | **7 + 1 PASS**, structural translation check PASS |
| `python -m unittest discover -s tool -p test_publish_catalog_security.py -v` | **1 PASS**, SQL generator dùng delimiter không trùng nội dung; PostgreSQL negative kiểm tra riêng trong 8 checks trên |
| `flutter analyze --no-pub` | 0 error/warning mới; còn **2 infos cũ** ở `ai_tutor_chat_screen.dart:58/66`; exit 1 vì infos, không ghi “clean” |
| `flutter build apk --debug --no-pub` | PASS; `build/app/outputs/flutter-apk/app-debug.apk` |
| `adb ... install -r ...` và mở main activity | PASS, giữ dữ liệu/phiên; app vào Home bằng session hiện có |

Trên Android 15 emulator `emulator-5554`: IELTS hiển thị **34 chủ đề**, CEFR đủ sáu cấp/mỗi cấp **30 từ**, grammar hiển thị nhóm reference/advanced, mở được mục Countable & Uncountable Nouns với **49 câu**. Không chọn đáp án, không nộp bài, không đánh dấu hoàn thành. [Ảnh catalog](screenshots/content-cloud/README.md).

Chưa kiểm tra từng thẻ/từng bài trực quan, học/nộp đủ 7.246 câu, thiết bị vật lý hoặc web đầy đủ. Không chạy lại full suite trong lần này; 103 lỗi baseline đã được báo trước không được coi là kết quả test mới. Chưa commit/push thay đổi mã. Trạng thái nghiệm thu các phase khác giữ nguyên.
