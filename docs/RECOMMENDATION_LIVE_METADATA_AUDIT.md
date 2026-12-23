# REC-01 — kiểm kê Supabase live (23/12/2026)

**READ_ONLY / 6 nguồn trong phạm vi REC-01 / không bật Hybrid.**

Chạy một truy vấn SELECT tổng hợp trên project StudyDeckAI đang dùng (`sxrbxlsuuqidjrpgzxwb`, main production), thông qua SQL Editor của chủ dự án. Kết quả được kiểm tra và ghi nhận lúc 06:03:54 UTC (13:03:54 VN), ngày 23/12/2026, ngay sau khi query trả đủ 6 dòng. Đối chiếu mã ở main `42fe06d` và sáu namespace đã có trong inventory, không đọc bản ghi người học, email, session hay secret; không gọi provider, ghi bảng, đổi quyền, publish hoặc sửa nội dung. [SQL đọc lại](sql/RECOMMENDATION_LIVE_METADATA_AUDIT.sql) dùng cùng phép tổng hợp đã chạy thành công; định dạng private query được rút gọn khi thực thi. Không cộng kho ngoài phạm vi hoặc đếm từ thành bài.

| Nguồn | Unit | Release ready / pending | Lesson DB approved / pending | CEFR khai báo | Phút dương khai báo | Phút ≤30 | Prereq array |
|---|---:|---:|---:|---:|---:|---:|---:|
| CEFR gốc | 6 | 6 / 0 | 0 / 6 | 6 | 0 | 0 | 0 |
| Expanded CEFR | 4 | 0 / 4 | 0 / 4 | 4 | 0 | 0 | 0 |
| Expanded topic | 19 | 0 / 19 | 0 / 19 | 0 | 0 | 0 | 0 |
| Grammar | 31 | 31 / 0 | 0 / 31 | 0 | 31 | 0 | 0 |
| IELTS legacy | 15 | 15 / 0 | 0 / 15 | 0 | 0 | 0 | 0 |
| IELTS open | 19 | 19 / 0 | 0 / 19 | 0 | 0 | 0 | 0 |
| **Tổng** | **94** | **71 / 23** | **0 / 94** | **10** | **31** | **0** | **0** |

6 course, 94 lesson/deck hiện tại khớp số lượng snapshot lịch sử trong sáu nguồn; không chứng minh từng UUID/payload hash không đổi. Không có lesson rejected, không có payload malformed/missing. 94/94 thỏa điều kiện reference-view theo cặp flags catalog ở course/lesson; không phải test RLS bằng session người học. Tất cả 31 grammar duration dương nằm 120–672 phút; 63 vocabulary unit không có durationMinutes dương. Không suy ra duration ≤30, prerequisite rỗng hoặc level từ IELTS band.

| Nguồn | Từ trong payload | Từ nguồn pending | Linked DB vocab | DB approved | DB pending | Approved do owner-cleaned* |
|---|---:|---:|---:|---:|---:|---:|
| CEFR gốc | 180 | 0 | 180 | 180 | 0 | 180 |
| Expanded CEFR | 334 | 334 | 334 | 334 | 0 | 334 |
| Expanded topic | 380 | 380 | 380 | 380 | 0 | 380 |
| Grammar | 0 | 0 | 0 | 0 | 0 | 0 |
| IELTS legacy | 300 | 0 | 300 | 0 | 300 | 0 |
| IELTS open | 380 | 380 | 380 | 0 | 380 | 0 |
| **Tổng** | **1.574** | **1.094** | **1.574** | **894** | **680** | **894** |

*Owner-cleaned nghĩa chính xác của review_basis: owner_cleaned_active_app_20261216_required6; not_independent_expert_review. 42 unit có ít nhất một source pending word; tất cả 1.094 từ đó vẫn pending theo payload. Không đồng nhất DB approval từ vựng với source release, lesson review, quyền AI/recommendation, expert approval hoặc access theo request. Không có từ linked nào rejected trong phạm vi.

## Quyết định và công việc tiếp theo

Chưa có unit nào **được chứng minh đủ mọi trường** cho strict REC-01, không phải kết luận toàn bộ học liệu không dùng được. Giữ Home rule fallback và ôn/học tiếp hiện tại, không feed raw flags vào Hybrid. Chọn 6 deck CEFR gốc làm ứng viên nghiệm thu đầu tiên vì release ready, CEFR khai báo, 180/180 từ đã owner-cleaned và không có source pending. Đây là ưu tiên xem xét, không phải permission hoặc approval mới.

### Nghiệm thu CEFR gốc trước

1. Chọn một deck A1 trong nguồn CEFR gốc bằng lesson UUID hiện có; xác thực exact content/type/payload hash trên adapter tin cậy, đối chiếu route vào bộ thẻ thật và mapping 30 từ với progress hiện có. Không lưu ID/học liệu raw vào report tổng hợp.
2. Owner/curator xác nhận quyền dùng đúng phạm vi Recommendation, review toàn bộ unit và chuyên gia đối chiếu CEFR, ví dụ/nghĩa cũng như đơn vị học thật có thể hoàn thành. Owner-cleaned từng từ là chứng cứ cấu trúc, không tự nâng thành expert approval của deck.
3. Chốt định nghĩa hoàn thành deck (luồng học, kiểm tra và trạng thái kết quả) rồi đo thời gian từ mở bài đến hoàn thành theo protocol được xác nhận, lưu phương pháp/mẫu đo và revision. Quỹ 5/10/15/30 phút của người học hoặc timer luyện tập timebox không đồng nghĩa thời lượng hoàn thành; không lấy số câu × thời gian mặc định. Nếu deck dài, thẩm định một logical unit ngắn độc lập với ID/mapping rõ, không tự chia/bịa.
4. Kiểm prerequisite thực tế với chuyên gia: nội dung nền cần gì, các ID phụ thuộc, điều kiện mở khóa. Chỉ ghi mảng rỗng với xác nhận explicit rằng unit không có prerequisite; thiếu trường không bằng rỗng. Xác nhận usable/app_ready và quyền truy cập theo từng request.
5. Chỉ sau khi toàn bộ bằng chứng gắn đúng revision và có authority rõ mới thử một unit qua #92 và Ranker trong shadow/offline; đối chiếu route/kết quả, không tự promote DB flags hay đưa vào live ranking. Lặp lại cho năm deck còn lại sau khi quy trình chứng minh được.

### Nguồn khác
- Grammar: 31 lesson quá dài; lựa chọn subtopic/unit ngắn chỉ sau khi xác nhận mapping, duration thực, prerequisite và review. Không tự tạo ID, sửa tiến độ hoặc giả thời lượng. 
- Expanded: 23 unit release pending, không nâng review từ 714 từ đã owner-cleaned.
- IELTS legacy/open: 680 từ DB pending; cả hai thiếu CEFR/duration; source open còn 380 pending. Không lấy IELTS band làm CEFR hoặc dùng release ready thay expert approval.
- Sau khi có registry có thẩm quyền và kiểm access cho session, sử dụng cổng chứng cứ #92. Không dùng private query owner để cấp access. Đánh giá ranking cùng pool hợp lệ và không tự suy diễn người học thực từ benchmark mô phỏng.

Khi muốn cập nhật, chạy lại SELECT trong SQL Editor của project đúng; yêu cầu PostgreSQL 16+ cho pg_input_is_valid. Kiểm tra trước schema theo migration `20261216082653_catalog_publication_gate.sql`, chỉ chạy nếu khớp. Kết quả là metadata khai báo tại thời điểm query, không có learner telemetry. Nếu query lỗi, dừng và báo lỗi; không thay cấu trúc DB để audit chạy được. Không ghi kết quả raw payload/UUID, chỉ bảng tổng.
