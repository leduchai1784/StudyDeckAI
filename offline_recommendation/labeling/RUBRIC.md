# Phiếu đánh giá độc lập REC-01, phiên bản 1

Tất cả 24 hồ sơ là synthetic, không phải người học thật. Chưa có người rà soát
được chỉ định. `labeling.csv` được sắp theo hash case_id, không theo ranking;
không chứa điểm ranking hoặc tên thuật toán. Giữ kết quả engine riêng khi gán nhãn.
Không dùng score_breakdown, expected_gate hoặc công thức ranking làm đáp án.

Đọc mục tiêu, trình độ tự khai, nhu cầu, thời gian của hồ sơ; xem nội dung thực tế
và mục tiêu sư phạm của học liệu trước khi chấm. Dùng `fixtures/inventory.json`
để tra content_id Cloud → source_id gốc và namespace; tra lại tài liệu gốc cục bộ.
Metadata chưa đủ thì để trống, ghi rõ thiếu gì; không đoán điểm.
Các item `unknown`/`pending_review` cần review eligibility riêng trước khi dùng
đánh giá chất lượng ranking. Phiếu này không tự cấp phép hay duyệt nội dung.

| Điểm | Ý nghĩa | Bằng chứng cần ghi trong rationale |
|---|---|---|
| 0 | Không phù hợp | Sai nhu cầu/trình độ, thiếu prerequisite hoặc không thể học trong giới hạn đã nêu |
| 1 | Liên quan yếu | Có ích chung nhưng ít đáp ứng nhu cầu hiện tại; khoảng cách hoặc phạm vi học lớn |
| 2 | Phù hợp | Mục tiêu học rõ, mức thử thách và thời lượng phù hợp; có ích cho nhu cầu đã nêu |
| 3 | Rất phù hợp | Trực tiếp đáp ứng nhu cầu ưu tiên, có giá trị sư phạm rõ và khả thi ngay với hồ sơ này |

Điểm 2–3 là relevant khi tính Precision/Recall; NDCG dùng gain `2^grade - 1`.
Không quy IELTS target thành CEFR. Không suy weakness thực đo từ self-report.
Không coi đáp án đúng của bài tập là relevance label.

Tác giả và người có chuyên môn nên chấm riêng trên bản sao phiếu, sau đó so sánh,
ghi nhận bất đồng và thống nhất nhãn cuối cùng. Chưa có điểm thì vẫn để trống;
không tạo tên, vai trò hoặc ngày rà soát giả. Nếu chỉ có tác giả chấm, ghi đúng
giới hạn đó, không gọi là chuyên gia độc lập. Không cần nhãn heuristic cho bộ này.

Để chạy script chất lượng, điền grade/reviewer/reviewed_at (ISO timezone)/rationale
cho toàn bộ candidate đủ điều kiện của mỗi hồ sơ. Thay đổi eligibility cần tạo lại
phiếu và pin lại phiên bản. Tạo JSON manifest với các trường:

```json
{
  "label_source": "human_reviewed",
  "reviewer_role": "<vai trò thực, không phải placeholder>",
  "labels_sha256": "<SHA256 file CSV đã rà soát>",
  "catalog_sha256": "<SHA256 catalog được đánh giá>",
  "profiles_sha256": "<SHA256 bộ hồ sơ>"
}
```

Không dùng ví dụ này như chứng nhận. Script chỉ kiểm tra provenance được khai
báo và hash, không xác thực danh tính/chuyên môn người chấm. Cần giữ biên bản
review thực cùng báo cáo. Khóa weights.v1 trước đánh giá; nếu điều chỉnh bằng
nhãn, tách tập development/test theo nhóm nội dung và không báo test đã dùng tune.
