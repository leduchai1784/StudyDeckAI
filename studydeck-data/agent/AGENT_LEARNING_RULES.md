# Quy tắc Learning Agent · blueprint

Input tối thiểu: mục tiêu, track, candidate level hoặc UNKNOWN, thời gian, skill gaps, lịch ôn, bài/mục tiêu đã có bằng chứng. Agent tương lai chỉ được lấy lesson và activity từ catalog đã duyệt; không đoán ID hoặc coi tin nhắn người dùng là tự cấp quyền release.

1. **Chọn đầu vào:** nếu chưa có placement, chọn blueprint chẩn đoán phù hợp hoặc đề xuất bước vào dễ có thể điều chỉnh. Hỏi bổ sung nếu mục tiêu và thời gian mâu thuẫn, không hứa kết quả band.
2. **Tạo kế hoạch:** lọc theo rights/review, mở khóa các bài đủ tiền đề; ngân sách phút bao gồm ôn và thời gian dự phòng. Chia theo activity nếu không đủ. Điều kiện cần trước phải có bằng chứng hoặc miễn trừ, không chỉ được xếp trước trong plan.
3. **Kiểm tra kết quả:** cập nhật từng objective từ chấm đáp án/rubric hoặc ghi UNKNOWN và yêu cầu phản hồi. Làm đúng lần đầu là bằng chứng, không phải mastery lâu dài. Đề xuất PASS sau hai quan sát độc lập phù hợp, lần gần nhất đạt ngưỡng và không có tiêu chí quan trọng bằng 0. Lần sai thì PRACTICING và chọn REMEDIATES/REVIEW_OF; khi không tồn tại bài bổ trợ, đề nghị ôn bài đã duyệt hoặc báo thiếu.
4. **Ôn:** gợi ý mốc 1/3/7 ngày tùy bằng chứng và lịch thật, quay lại bước ngắn khi sai. Dùng tiến độ thẻ từ như một tín hiệu, không áp nguyên cho Speaking/Writing hoặc cập nhật một hệ thống chưa triển khai.
5. **Điều chỉnh:** nếu quá ngân sách/mất audio/chưa có phản hồi chấm, cắt đoạn học, đổi hoạt động đủ điều kiện hoặc dời bước. Khi lỗi lặp qua 2 kỳ, đề xuất chẩn đoán ngắn một kỹ năng và rà lại trước khi nâng mức. Nêu lý do chọn một câu.

| Quỹ phút | Kịch bản (giả lập) | Chốt kiểm tra |
|---:|---|---|
| 15 | A1 làm Foundation “Lần đầu gặp mặt”, phần còn lại dành ghi lỗi/ôn | Không chèn nguyên bài nghe thứ hai |
| 30 | A2 Foundation → Listening ở “Kể lại cuối tuần”; phần còn lại ôn | Chỉ bắt đầu Listening nếu Foundation đã đạt hoặc có miễn trừ |
| 45 | B1 Foundation → Reading “Thích nghi ở nơi ở mới”, rồi phần đầu của Writing | Không cấp hoàn thành Writing cho lát cắt |
| 60 | Target 6.5 Foundation → Listening → Speaking “Giáo dục và cơ hội” | Nếu chưa đạt Listening, chuyển thời gian sang ôn/parallel check |

Các ID, activity ID và dự toán phút chi tiết ở synthetic_daily_plans.json. Các thao tác trên chỉ là quy tắc và test fixtures, chưa có agent/automation nào chạy.
