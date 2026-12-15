# Dữ liệu cho Recommendation — 2026-12-14

Trạng thái: **LOCAL_VERIFIED trong phạm vi kiểm kê cấu trúc**. Audit theo yêu cầu chủ dự án; không triển khai/train Recommendation, mở phase, sửa học liệu/Dart/SQL, truy cập tài khoản hoặc gọi Cloud/provider. Giữ nguyên thay đổi chưa commit.

## Kết luận

- Có đủ nguyên liệu để thiết kế và thử nghiệm offline baseline/content-based cho Vocabulary/Grammar, sau khi chọn nội dung đủ điều kiện và chuẩn hóa metadata. Chưa cần thu thập thêm hàng loạt nội dung.
- Chưa chứng minh đủ dữ liệu để train cá nhân hóa từ hành vi thật: chưa xác minh số người học, số tương tác, độ phủ user–item hay nhãn. Không kết luận Cloud có 0 tương tác vì lần này không truy vấn Cloud.
- Chưa đủ cơ sở nghiệm thu hiệu quả học tập hoặc production Recommendation. Cần nhãn phù hợp, tập đánh giá độc lập, mapping ID/version và đường thu sự kiện được kiểm chứng.

## Phương pháp và giới hạn

Đọc PROJECT_CONTEXT/AGENTS, current state/roadmap/tasks, báo cáo catalog/dataset; đọc trực tiếp toàn bộ 15 JSON trong `assets/data/` bằng Python standard library (`python -B -X utf8 -`). Đếm danh sách gốc/lồng nhau, độ phủ trường không rỗng, histogram nhãn, ID và payload câu hỏi. Đọc dataset riêng ở `scratch/worktrees/dataset/studydeck-data` và service ghi tiến độ/log. Không kiểm định tiếng Anh, chạy validator toàn bộ dataset, kiểm tra mạng/audio hoặc test Flutter.

Cloud lấy từ [báo cáo import mới nhất](CONTENT_CLOUD_IMPORT.md), **không kiểm chứng live lại lần này**: 71 lesson/deck và 860 vocabulary mới trong 4 course, gồm 6 CEFR deck, 15 IELTS legacy topic, 19 IELTS open topic và 31 grammar lesson. Không cộng 860 từ thành 860 bài hoặc cộng seed cũ vào tập mục tiêu. Báo cáo import mới hơn thay thế kết luận chưa import trong CONTENT_IMPORT_REVIEW.

## Học liệu — đếm lại trực tiếp

| Kho trong assets/data | Số lượng | Đặc trưng và khoảng trống |
|---|---:|---|
| eduwords.json | 180 từ; A1–C2 mỗi cấp 30 | Đủ ID/từ/nghĩa/định nghĩa/ví dụ/từ loại; chưa có source/review từng mục trong JSON. |
| ielts_topics.json | 15 topic / 300 từ | Có ID/từ/nghĩa/topic; toàn bộ level=IELTS; thiếu định nghĩa/ví dụ/từ loại. 24 lần lặp mặt chữ sau trim/casefold; chưa kết luận trùng nghĩa. |
| ielts_open_topics.json | 19 topic / 380 từ | Đủ định nghĩa/ví dụ/từ loại/source; 380 review_status=pending. Toàn bộ level=IELTS; source_cefr_estimate B1=366, B2=14 là ước tính nguồn, chưa phải đánh giá chuyên môn. |
| grammar_lessons.json | 31 bài / 168 subtopic / 7.246 câu | Đủ ID/câu hỏi/options/correctIndex/explanation về cấu trúc; có band text/thời lượng, thiếu CEFR chuẩn/knowledge tags/prerequisite explicit. |
| reading_tests.json | 11 test / 33 passage / 440 câu | Có nội dung passage; thiếu level/thời lượng/review/source ID chuẩn ở passage. Archive JSON không đại diện toàn bộ Reading viết trong Dart. |
| dictation_archive_lessons.json | 171 bài / 7.290 câu | Có text/audio URL/timeStart/timeEnd; cả 171 cùng nhãn Band 6.0 - 7.5, chưa chứng minh phân biệt độ khó; chưa kiểm tra audio thật. |
| writing_translation_buoc1..5.json | 51 bài / 1.713 câu | band_target thực tế là Bước 1–5, không phải IELTS band; không chuyển trực tiếp thành trình độ. |
| Speaking forecast JSON | 44 Part 1 + 2 compulsory + 66 Part 2/3 record | Chưa khử trùng giữa kho hoặc xác nhận số topic duy nhất; thiếu hợp đồng ID bài thống nhất. |

Số câu có đáp án không phải số mẫu user–lesson có nhãn phù hợp. Đáp án bài tập không tự tạo nhãn recommendation.

## Các vấn đề ảnh hưởng trực tiếp

**Đơn vị gợi ý:** 31 bài Grammar có durationMinutes **120–672**, tổng 8.697 phút; không phù hợp giả định mỗi bài là phiên 10–20 phút. Chưa xác minh cách ước tính. 168 subtopic là ứng viên thiết kế đơn vị nhỏ hơn, chưa phải 168 bài được nghiệm thu. Cần kiểm tra tính độc lập, mục tiêu, thời lượng, prerequisite và mapping trước khi gợi ý; không tự tách/sửa ID hoặc chuyển tiến độ.

**Lặp câu hỏi:** danh sách questions cấp bài và trong subtopics đều 7.246 câu, cùng tập ID; không cộng thành 14.492. Tập subtopic có 7.246 ID duy nhất, 0 correctIndex ngoài options. Bỏ riêng id rồi JSON serialize với sort_keys: **5.345 payload khác nhau, 1.901 lần lặp payload**. Theo questionText.strip().casefold(): 5.302 chuỗi khác nhau. Đây là so sánh cấu trúc/text, không phải ngữ nghĩa; có thể có ôn lặp có chủ đích. Cần nhóm câu trùng khi chia tập đánh giá liên quan câu hỏi để tránh leakage; không tự xóa dữ liệu.

**Trình độ:** 680 từ IELTS có level=IELTS, chưa phân biệt trình độ. 180 CEFR words đều 30 từ/cấp nhưng chưa đại diện độ phủ A1–C2. Grammar band là nhãn nội dung, chưa phải calibration hoặc bằng chứng tăng band.

**Duyệt:** báo cáo import ghi chủ dự án xác nhận quyền và cho phép phát hành demo; audit không phủ nhận publication đó hoặc yêu cầu lại quyền upload. Publication demo chưa thay thế kiểm duyệt ngôn ngữ từng mục; 380 bản dịch vẫn pending. Các archive khác chưa import theo báo cáo đó và còn giới hạn nguồn/quyền/chất lượng. Không đổi release/review status.

## Dataset riêng và lịch sử học

- `scratch/worktrees/dataset/studydeck-data/curriculum/lessons.json`: **350 outline, tất cả review_status=DRAFT**. Có tags/difficulty/estimated_minutes/prerequisites để tham chiếu; README xác định chưa có corpus phát hành. Không cộng vào catalog production hoặc coi là 350 bài hoàn chỉnh.
- `recommendation/synthetic_profiles.json` của dataset riêng: **12 profile, tất cả synthetic=true và DRAFT**. Chỉ là tình huống kiểm tra hợp đồng, không phải người học thật hoặc benchmark thực tế.
- `lib/services/recommendation_service.dart`: RecommendationService rỗng.
- `lib/services/learning_service.dart`: có logActivity nhưng tìm toàn bộ lib chỉ thấy khai báo, chưa thấy call site. Model/table learning log chưa chứng minh thu sự kiện end-to-end.
- `lib/services/flashcard_progress_service.dart` và `roadmap_progress_service.dart`: lưu tiến độ/kết quả bằng UserScopedStorage; chưa phải tập sự kiện đa người dùng tập trung để train.
- Chưa thấy đường thu impression gắn danh sách ứng viên/vị trí/algorithm version trong service đã kiểm tra. Không có export tương tác thật hoặc relevance labels được kiểm chứng trong phạm vi audit. Schema/synthetic fixture không bù được khoảng trống này.

## Hướng xử lý đề xuất, chưa triển khai

1. Giới hạn Vocabulary/Grammar, chọn item là deck/lesson/subtopic và giữ mapping gốc/version; chưa ưu tiên crawl thêm.
2. Chuẩn hóa skill/topic/level/difficulty/estimated minutes/tags/prerequisites và eligibility; phân biệt ước tính với nhãn đã duyệt.
3. Dùng baseline theo quy tắc và content-based làm mốc; chưa cần deep learning/dịch vụ trả phí.
4. Chuẩn bị nhãn relevance do chuyên môn đánh giá trên hồ sơ/bài đủ điều kiện. Nếu train từ đó, báo cáo đúng là học theo chuyên gia, chưa kết luận hiệu quả học tập thực tế.
5. Tới phase được duyệt mới xác minh pipeline sự kiện thật, consent/ownership/identity, impressions, bắt đầu/hoàn thành/kết quả/feedback và coverage. Export ID giả danh, không email/token.
6. So sánh baseline/content-based/ranking trên tập riêng; chống leakage theo người dùng/thời gian/nhóm nội dung tùy mục tiêu; đo NDCG@5, Precision@5, coverage, eligibility và cold start. Chỉ chọn collaborative/hybrid khi dữ liệu thật và kết quả hỗ trợ.

Giữ task CONTENT-01, REC-01, EVAL-01; không tạo task/phase trùng hoặc đổi acceptance Phase 2. Không build/analyze Flutter vì không sửa mã ứng dụng; không coi test cũ là kết quả chạy mới.
