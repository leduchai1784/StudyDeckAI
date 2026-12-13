# Kiểm kê học liệu — Đợt 1

Phạm vi ưu tiên: A2–B1 và một nhánh IELTS Academic. Kiểm kê dưới đây phản ánh **file trong workspace**, không phải số đã xác minh trên Supabase. Đơn vị đếm ghi tại từng dòng; “mở được” chỉ xác nhận khi thực sự kiểm thử, không suy từ việc có bản ghi. Chưa có quy trình người duyệt nên không tự gắn trạng thái đã duyệt.

## Tổng hợp theo nhóm

| Nhóm | Số lượng trong repo / đơn vị | Dữ liệu màn hình dùng | Mở và học được / thiếu / trùng / nguồn |
|---|---|---|---|
| CEFR | `eduwords.json`: 180 ID và 180 từ viết khác nhau; 30 thẻ mỗi cấp A1–C2 | `EduwordsService` đọc asset, flashcard dùng các nhóm cấp | 180 thẻ có từ, loại từ, nghĩa và ví dụ theo kiểm tra trường; chưa kiểm thử lần lượt 180 thẻ hoặc kiểm duyệt nghĩa. Chưa ghi nguồn từng thẻ, chủ đề; chưa đối chiếu EFLLex. |
| IELTS vocabulary | `ielts_topics.json`: 15 chủ đề, 300 ID thẻ, 276 từ viết khác nhau; 24 lần lặp theo mặt chữ | `LearningRoadmapScreen`, `EduwordsService`; flashcard nhận danh sách của chủ đề | Màn IELTS đã mở bằng widget test trước đó, không suy ra 300 thẻ đã được kiểm thử. 300 thẻ thiếu ví dụ, từ loại và metadata nguồn trong JSON; AI hỗ trợ biên soạn, chưa duyệt. Từ cùng chữ khác nghĩa cần xem xét thủ công, không coi 24 lần lặp là 24 lỗi chắc chắn. ID có nguy cơ va chạm ID thẻ cá nhân. |
| Ngữ pháp | `grammar_lessons.json`: 31 ID duy nhất, 25 reference và 6 advanced; 7.246 câu ở subtopic | `GrammarLessonsRepository`, `CourseListScreen`, `GrammarLessonDetailScreen` | 31 bài có subtopic theo kiểm tra cấu trúc; chưa mở và học hết. Chưa có nguồn/giấy phép/duyệt ở từng bài và chưa phân cấp CEFR đáng tin cậy. Một bài mẫu tách riêng, chờ duyệt, không tính vào 31. |
| Reading | `ReadingMockData.allTests`: 11 ID khác nhau, 29 passage và 365 câu trong Dart. `reading_tests.json`: 11 ID, 33 passage và 440 câu | Màn Reading hiện tại đọc `ReadingMockData`; JSON dùng trong `tool/seed_reading_to_supabase.dart`, không thấy màn Flutter nạp trực tiếp | Các số 365 và 440 thuộc hai nguồn khác nhau, không cộng gộp hoặc coi là cùng 11 đề. Chưa học thử toàn bộ; chưa xác minh nguồn và quyền, nhất là nội dung mang nhãn Cambridge. Bài mẫu mới gồm hai bài riêng, mỗi bài ba câu. |
| Listening | `ListeningMockData.allTests`: 41 ID khác nhau; có thêm 48 bài dictation Dart. `dictation_archive_lessons.json`: 171 ID bài khác nhau, 7.290 câu | Hub dùng mock data; `DictationArchiveRepository` đọc JSON | Tất cả 7.290 câu JSON có chuỗi `audioUrl` và `targetText`, nhưng chưa xác minh URL phát được hoặc transcript khớp audio. Chưa kiểm thử hết 41 đề/219 bài dictation; chưa đối chiếu trùng giữa các nguồn; quyền và nguồn chưa xác minh. |
| Writing | 9 ID đề khác nhau trong `WritingMockData`; 51 ID bài dịch khác nhau trong 5 tệp JSON, 1.713 câu | `WritingMockData`, `WritingTranslationRepository` | 51 bài dịch đều có danh sách câu; chưa kiểm thử từng đề, biểu đồ và kết quả. Chưa xác minh trùng giữa kho, nguồn, giấy phép và chất lượng bài mẫu. |
| Speaking | `SpeakingMockData.forecastTopics`: 6 ID khác nhau. Assets: 44 chủ đề Part 1 + 2 bắt buộc (217 câu), 66 mục Part 2/3 (293 câu Part 3) | Mock data, `SpeakingForecastRepository`, shadowing data | Số chủ đề/câu theo từng tệp, không gộp thành số duy nhất vì chưa đối chiếu trùng. Chưa kiểm thử mở từng đề, ghi âm, phát lại và phản hồi; nguồn, quyền và thời hạn forecast chưa xác minh. |

Kiểm tra số liệu JSON bằng `python` đọc và đếm trường; số lượng Dart bằng `flutter test` tạm thời import các danh sách hằng. Không mặc định văn bản trường/URL không rỗng là học được hoặc đúng.

## Khoảng trống theo cấp độ và kỹ năng

| Trình độ | Từ vựng | Ngữ pháp | Reading | Listening | Writing | Speaking |
|---|---|---|---|---|---|---|
| A2 | 30 thẻ hiện có, thiếu nguồn/chủ đề | Chưa có phân cấp xác minh; có mẫu so sánh hơn chờ duyệt | Hai bài mẫu 3 câu, chờ duyệt; chưa kiểm kê bài cũ theo CEFR | Chưa xác định số bài A2 có audio phát được | Chưa xác định số bài A2 | Chưa xác định số bài A2 |
| B1 | 30 thẻ hiện có, thiếu nguồn/chủ đề | Chưa có phân cấp xác minh | Cụm mẫu gắn A2–B1 do nhóm đề xuất; chưa được chuẩn hóa | Chưa xác định số bài B1 | Chưa xác định số bài B1 | Chưa xác định số bài B1 |
| IELTS Academic | 300 thẻ demo thiếu nguồn nội dung và ví dụ | Có bài theo nhóm/band nhưng chưa kiểm duyệt | Có 11 test Dart; nguồn và độ đầy đủ cần kiểm tra | Có 41 test Dart; audio/nguồn cần kiểm tra | Có 9 đề Dart và kho dịch; kiểm tra biểu đồ | Có mock và forecast; kiểm tra quyền và luồng ghi âm |
| Khác | A1, B2, C1, C2 còn trong repo | Giữ nguyên nội dung ngoài phạm vi | Giữ nguyên | Giữ nguyên | Giữ nguyên | Giữ nguyên |

Ưu tiên tiếp theo: kiểm duyệt và bổ sung metadata cho nội dung đang dùng, xác minh audio và đáp án; không suy diễn từ nhãn band sang CEFR. EFLLex A1–C1 cung cấp tần suất theo cấp, không tự xác nhận nghĩa tiếng Việt hoặc cấp duy nhất. Nguồn: https://cental.uclouvain.be/cefrlex/efllex/ và https://cental.uclouvain.be/cefrlex/efllex/download/; điều kiện CC BY-NC-SA 4.0 cần tuân thủ nếu tái sử dụng dữ liệu.

## Cụm mẫu — Thư viện cộng đồng

- Hai hoạt động Reading `sample_library_assessment_v1` và `sample_park_followup_v1`, mỗi bài ba câu, ID khác nhau, 8 phút, A2–B1 do nhóm đề xuất; bài sau là luyện tiếp kỹ năng tìm thông tin/nhận diện paraphrase. Nội dung và câu hỏi AI hỗ trợ biên soạn, **chưa được người duyệt**.
- Bốn từ `library`, `borrow`, `quiet`, `volunteer` lấy từ bài đọc mẫu, có ID riêng, nghĩa và ví dụ do AI hỗ trợ biên soạn; chưa đối chiếu với EduWord theo nghĩa và chưa duyệt.
- `sample_a2_comparatives`: lý thuyết và ba câu trắc nghiệm riêng tại `assets/data/grammar_sample_cluster.json`; tham khảo mục [Comparative adjectives — British Council](https://learnenglish.britishcouncil.org/free-resources/grammar/a1-a2/comparative-adjectives). Văn bản, ví dụ và câu hỏi mẫu do AI hỗ trợ biên soạn; chờ duyệt. Trong UI, các thành phần được liên kết bằng lối mở từ cùng màn Reading; chưa có quan hệ dữ liệu chuyên dụng trong schema.
- Mở trong app: Trang chủ → Reading → phần **Học theo chủ đề: Thư viện cộng đồng**. Bốn mục mở luồng Reading, flashcard, ngữ pháp, và Reading luyện tiếp hiện có. Reading lưu kết quả cục bộ bằng `SharedPreferences`, chưa đồng bộ Supabase và chưa có mô hình nhãn kỹ năng nhỏ ở cấp câu hỏi.
- Dữ liệu Reading mẫu nằm trong `lib/features/skills/reading/data/reading_sample_cluster.dart`; bài ngữ pháp mẫu ở asset riêng. Đây là dữ liệu đóng gói cùng app, **không có bước import Supabase**: chạy `flutter run --no-pub -d <device>` để build lại. Không chạy các tool seed hiện có vì chúng upsert và có thể ghi đè bản ghi cùng ID; chưa có script import an toàn, chạy lại được mà giữ chỉnh sửa thủ công.

## Supabase và nguồn crawl

- Đã thử yêu cầu HEAD chỉ đọc với khóa ứng dụng cho `reading_tests`, `reading_passages`, `reading_questions`, `eduwords`, `grammar_lessons`; tất cả trả HTTP 404 không có mã lỗi PostgREST. Không thể xác định dữ liệu trống, quyền RLS, bảng chưa tồn tại hay tình trạng endpoint. Cần kết nối dự án hợp lệ/tài khoản có quyền xem trước khi tuyên bố số liệu trên Supabase. Khóa anon trong app không chứng minh có quyền quản trị.
- Repo có SQL schema/seed và công cụ import, nhưng không chứng minh chúng đã chạy trên server. Các service `ReadingService`, `ListeningService`, `WritingService`, `SpeakingService` cần được đối chiếu với màn hình cụ thể; không mặc định chúng đang nạp học liệu Supabase.
- Người dùng cho biết học liệu cũ được crawl từ The IELTS Dictionary. Điều khoản hiện công bố giới hạn thu thập tự động, sao chép/phân phối, và dùng nội dung cho RAG/huấn luyện AI: https://theieltsdictionary.com/terms. Nguồn này cũng nêu một phần tài liệu có chủ sở hữu thứ ba. Giữ riêng kho hiện có để kiểm kê; cần xác minh quyền trước khi phân phối hoặc dùng cho RAG, không tự gắn giấy phép mở.

## Các điểm chưa nghiệm thu

- Chưa có số liệu đã duyệt, số mục thực sự học được và số thiếu/trùng chính xác cho mọi nhóm; cần kiểm toán từng tập và kiểm thử theo màn hình.
- Chưa xác nhận đồng bộ tiến độ qua đăng xuất/đổi thiết bị; Reading hiện lưu cục bộ. Chưa có liên kết lỗi → kỹ năng nhỏ hay bộ hoạt động đã duyệt cho mọi điểm yếu.
- Bài Reading mẫu 3 câu không phải đề IELTS 40 câu; kết quả lưu `bandScore = 0` theo model hiện tại và không hiển thị band. Không dùng giá trị này làm band hay đầu vào Recommendation. Hoàn thành bài ngữ pháp mẫu vẫn được lưu để theo dõi nhưng không được tính vào mục tiêu học ngày.
- Chưa hoàn thành đối chiếu EFLLex, kiểm duyệt tiếng Anh, giấy phép dữ liệu cũ, khả năng phát audio, Writing chart và Speaking recording.
- Cụm mẫu là bản nháp để kiểm chứng kỹ thuật, không phải học liệu đã được phê duyệt; không huấn luyện hoặc đưa nội dung nguồn crawl vào RAG khi chưa xác định quyền.
