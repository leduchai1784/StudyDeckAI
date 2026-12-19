# Reading · Bàn giao dữ liệu xem trước

Luồng Học tập → Đọc hiểu → chọn đề chỉ giữ lựa chọn trong bộ nhớ đến khi rời đề.
Số câu đã trả lời đếm các câu có lựa chọn công khai, không phải số câu đúng.
Không ghi lượt học, điểm, band, mức độ hay tiến độ. Không có thay đổi Supabase.

Khi có nguồn đáp án được phép sử dụng và phiên bản khóa đã xác minh,
tách luồng nộp và tổng kết khỏi xem trước. Đề xuất dữ liệu cho từng câu như sau.

| Trường | Nguồn và cách dùng |
| --- | --- |
| test_id, passage_id, question_id | ID đề, đoạn và câu từ catalog. Không dùng số thứ tự câu làm ID liên phiên. |
| skill_id | reading |
| topic_id | ID từ ánh xạ chủ đề đã duyệt. Để null nếu thiếu, không đoán từ tiêu đề. |
| attempt_id, attempt_kind | ID duy nhất cho mỗi lần nộp. first cho lần nộp hợp lệ đầu tiên của người học trên đề, review cho lần ôn sau đó. |
| initial_attempt_id | Trỏ tới lượt đầu khi ôn. Giữ nguyên kết quả ban đầu và báo cáo riêng. |
| key_version, is_correct, score | Chỉ ghi với khóa đủ, đã duyệt và được phép. Thiếu khóa thì không chấm, không thay bằng số 0. |

Đổi Part, đổi tab, xem lại lựa chọn hoặc mở lại bản xem trước không tạo lượt nộp.
Không dùng dữ liệu xem trước để suy ra trình độ.
