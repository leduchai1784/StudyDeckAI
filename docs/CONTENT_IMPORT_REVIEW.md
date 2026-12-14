# Rà soát kho học liệu và đường nhập Supabase — 2026-12-14

Trạng thái: audit **LOCAL_VERIFIED**, kiểm kê Cloud chỉ đọc **INTEGRATION_VERIFIED**; import và kết nối kho lớn với UI **BLOCKED**, chưa triển khai. Người dùng yêu cầu rà kho lớn, đưa lên Supabase và kết nối app; đã loại bộ pilot 10 bài/50 mục từ khỏi đợt này vì quá nhỏ. Không xóa nhánh, file hay lịch sử pilot. Không mở/đánh dấu DONE phase nào.

## Dữ liệu thực tế

Tất cả kho bên dưới hiện là **JSON UTF-8 đóng gói cùng app**, chưa phải dữ liệu đã nhập lên Cloud. Số đếm được tạo lại bởi `python tool/prepare_content_import.py`, không lấy từ báo cáo cũ.

| Kho | Định dạng | Số lượng | Kết quả rà |
|---|---|---:|---|
| `assets/data/eduwords.json` | Object `{total,data:[...]}` | 180 thẻ, A1–C2 mỗi cấp 30 | Đủ từ/nghĩa/định nghĩa/ví dụ/từ loại; chưa ghi nguồn, giấy phép hay duyệt từng thẻ |
| `assets/data/ielts_topics.json` | Array topic, mỗi topic có `words` | 15 topic / 300 thẻ | Thiếu định nghĩa, ví dụ và từ loại ở cả 300; 24 lần lặp mặt chữ, chưa kết luận trùng nghĩa; thiếu hồ sơ nguồn/quyền |
| `assets/data/ielts_open_topics.json` | Array topic với thẻ và provenance | 19 topic / 380 thẻ | Đủ trường chính và bản dịch; tất cả `pending`; nguồn Word Atlas CC BY 4.0, bản dịch AI chờ người duyệt |
| `assets/data/grammar_lessons.json` | Array bài → subtopic → theory/questions | 31 bài / 7.246 câu ở subtopic | Giữ nguyên JSON có cấu trúc; thiếu hồ sơ nguồn/quyền và duyệt |
| `assets/data/reading_tests.json` | Array test → passage → questions | 11 test / 33 passage / 440 câu | Có nhãn Cambridge/nội dung crawl; chưa có bằng chứng quyền; UI Reading còn đọc kho Dart riêng |
| `assets/data/dictation_archive_lessons.json` | Array bài → sentences | 171 bài / 7.290 câu | URL audio ngoài dự án; chưa kiểm tra byte/audio hoặc quyền phân phối |
| `assets/data/writing_translation_buoc1..5.json` | Array bài → sentences | 51 bài / 1.713 câu | Chưa xác minh quyền và chất lượng từng bài |
| Speaking forecast JSON | Array topic/question | 44 Part 1 + 2 compulsory + 66 Part 2/3 | Không cộng thành số chủ đề duy nhất; chưa đối chiếu trùng/quyền; thiếu khóa import chuẩn `id` |

Không có ID trùng trong từng kho vocabulary/grammar hoặc giữa ba kho từ vựng. Không gộp thẻ theo mặt chữ vì có thể khác nghĩa. Một bài grammar sample tách riêng và các ví dụ Dart không nằm trong 891 ứng viên chính.

Nguồn mở: [Word Atlas content license](https://github.com/designfuchen/word-atlas/blob/main/CONTENT_LICENSE.md) yêu cầu ghi công, link giấy phép và mô tả thay đổi; nội dung AI chưa được proofread từng mục. Snapshot/attribution và thay đổi đã lưu ở `tool/content_sources/README.md`. [Điều khoản TID](https://theieltsdictionary.com/terms) giới hạn sao chép/phân phối và khai thác nội dung; chưa có bằng chứng cấp phép cho kho cũ. Không suy quyền sử dụng từ việc file đã nằm trong Git hoặc dùng để demo.

## Supabase hiện tại và cách app đọc

Đối chiếu cấu hình MCP và app: cùng `sxrbxlsuuqidjrpgzxwb`. Chỉ truy vấn metadata/count/policy; không đọc dữ liệu tài khoản, không DDL/DML, không thay đổi consent/tiến độ.

- Bảng `courses`, `lessons`, `vocabulary`, `eduwords` hiện **mỗi bảng 1 hàng**. Không suy các hàng đó là học liệu được duyệt hoặc cộng thành số bài.
- Cả bốn bảng bật RLS nhưng chưa có cột `review_status` hoặc policy duyệt nội dung. Policy SELECT của courses/lessons/eduwords hiện `true`; vocabulary lọc `source = 'system'`. Nhập draft vào đây sẽ làm draft đọc được theo policy hiện có.
- `eduwords.id` là **integer 32-bit**. Cả **380 ID Word Atlas vượt giới hạn này**; các ID vẫn an toàn trong Dart/JavaScript. Không được ép kiểu, cắt ID hay cấp lại vì favorites/SRS dùng ID cũ.
- `lessons.id/course_id` và `vocabulary.id` là UUID; `lessons.content` là text. Bài grammar dùng ID chuỗi và JSON lồng nhau; không thể upsert thẳng vào `lessons` mà giữ nguyên hợp đồng.
- Private identity bridge chưa tồn tại trên Cloud. Các migration catalog/assessment/typed identity trong repo vẫn là thay đổi chờ triển khai; không chạy `db push` toàn bộ.
- `EduwordsService.loadLocalWords/fetchWords/fetchWordsByLevel` (`lib/services/eduwords_service.dart`) đang dùng assets và fallback, không đọc bảng `eduwords`.
- `GrammarLessonsRepository.getAllLessons` dùng asset và trả danh sách rỗng khi có lỗi; `CourseListScreen` dùng repository này.
- `LearningService.fetchCourses/fetchLessons` và `VocabularyService.fetchVocabularyByLesson/searchVocabulary` đã có transport Supabase nhưng đó là các hợp đồng khác; sự tồn tại service không chứng minh UI đang dùng Cloud.
- `EduWord` giữ ID int và `custom_deck_id`; bảng hiện thiếu các trường mở rộng như bản dịch ví dụ/collocation/source/topic. Không bỏ các trường này khi chuyển dữ liệu.

## Đã chuẩn bị và kiểm tra

`tool/prepare_content_import.py` chỉ đọc JSON local, không có network/DB transport, không phát SQL. Chạy lại tạo trong thư mục Git-ignored `scratch/content-import/`:

- `audit.json`: số lượng, SHA-256 file, trường thiếu, ID trùng, giới hạn integer.
- `review_candidates.json`: **891 ứng viên** = 860 thẻ + 31 bài, giữ nguyên payload/ID và SHA-256 từng payload. **Không phải DTO công khai**: bài grammar có câu hỏi/đáp án, chỉ dùng nội bộ.
- `review_index.csv`: chỉ mục người duyệt, UTF-8 BOM; không tự đổi `pending` thành `approved`.

380 thẻ nguồn mở được phân loại **PRIVATE_REVIEW_ONLY**; 480 thẻ cũ + 31 bài = **511 ứng viên LOCAL_QUARANTINE**. Đây là phân loại chuẩn bị, chưa phải quyền import/phát hành. Bản report gọn nằm ở `docs/CONTENT_IMPORT_AUDIT.json`.

Kiểm tra đã chạy:

- `python tool/prepare_content_import.py`: PASS, 860 thẻ/31 bài, giữ ID, 0 production-admitted, 0 Cloud writes.
- `python -m unittest discover -s tool -p test_prepare_content_import.py -v`: **7 PASS**; bảo vệ duplicate JSON/ID, xung đột ID giữa file, giới hạn JS, giữ ID lớn và bản gốc, không tự cấp quyền phát hành.
- `python tool/check_ielts_vi.py`: PASS, 380 bản dịch đủ trường, giữ English nguồn, tất cả pending. Không xác nhận bản dịch chính xác.
- `python -m unittest discover -s tool -p test_import_ielts_open.py -v`: **1 PASS**, chạy lại import nguồn local vẫn giữ English và chỉnh sửa thủ công. Test không ghi Cloud.
- Đọc metadata/count/RLS trực tiếp Supabase: PASS trong phạm vi nêu trên. Chưa chạy REST authenticated A/B, import transaction, Flutter Cloud UI hoặc thiết bị.

Không sửa Dart/UI nên chưa chạy lại Flutter analyze/build/full tests trong audit này. Kết quả 103 lỗi toàn repo trong báo cáo trước không phải kết quả chạy lại lần này.

## Hợp đồng triển khai cần chốt

1. Ghi người duyệt, ngày duyệt, phạm vi và bằng chứng quyền theo bộ/mục. Giữ `pending` khi thiếu bằng chứng; không tự công nhận 891 mục đã duyệt. Kho cũ tiếp tục ở local quarantine.
2. Chuẩn bị migration cụ thể: gate đọc nội dung đã duyệt; widen `eduwords.id` sang bigint cùng mọi FK/typed bridge liên quan; giữ metadata/topic/thứ tự/bản dịch trong hợp đồng; map grammar ID chuỗi sang UUID bằng persisted identity. Cần backup và test SQL riêng trước khi áp dụng. Chưa có migration mới được tạo/duyệt trong audit này.
3. Import bằng một transaction, validate số lượng/hash/parent trước commit. Giữ khóa cũ, từ chối cùng ID khác nội dung ngoài revision đã duyệt; không overwrite sửa tay, không xóa bản ghi, không ghi users/results/favorites/SRS/history. Chạy lại phải idempotent.
4. Nối lại đúng `EduwordsService` và `GrammarLessonsRepository`, có pagination, thứ tự ổn định, trạng thái loading/empty/error/retry. Không biến lỗi Cloud thành dữ liệu mẫu hay tự fallback vào nội dung chưa được phép phục vụ. Chưa sửa các repository trong lần rà này.
5. Kiểm thử local → owner duyệt chính xác migration/import lên project nêu trên → kiểm chứng REST/RLS và app. Chỉ báo INTEGRATION_VERIFIED/DEVICE_VERIFIED khi thực hiện thật.

`AGENTS.md` yêu cầu xác minh quyền trước xuất bản học liệu và phê duyệt riêng khi sửa production; vì vậy yêu cầu đưa dữ liệu lên không tự làm nội dung pending thành approved. Quyết định còn thiếu: người duyệt/bằng chứng nguồn cho bộ lớn, và phê duyệt migration/import cụ thể sau khi chuẩn bị và kiểm thử. **Chưa đưa dữ liệu lên Supabase, chưa kết nối kho lớn vào UI.**

Cập nhật phản hồi trong phiên: chủ dự án cho biết đã có người duyệt và sẽ cung cấp bằng chứng quyền sử dụng theo bộ. Đây là thông tin đang chờ bổ sung; chưa nhận tên/mã người duyệt, ngày, phạm vi hay link/path bằng chứng, chưa sửa trạng thái dữ liệu. Không coi lời hứa cung cấp là hồ sơ đã nhận hoặc cấp phép đã kiểm chứng.
