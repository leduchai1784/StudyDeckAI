# Cấu trúc và quy ước thực thi

`course → level → unit → lesson → activity → assessment`. Assessment còn có phạm vi unit, level/exit và placement.

| Vị trí | Vai trò | Ví dụ bằng chứng |
|---|---|---|
| 1 Foundation | Từ vựng theo tình huống, cấu trúc và phát âm | Nhớ từ trong ngữ cảnh, điền/viết câu, phát âm mục tiêu 3/4 lượt |
| 2 Listening | Thu nhận thông tin qua audio/transcript gốc sẽ biên soạn | Trả lời có khóa chấm và vị trí bằng chứng nghe |
| 3 Reading | Đọc theo nhiệm vụ và bằng chứng văn bản | Vị trí bằng chứng hoặc lý do chưa đủ thông tin |
| 4 Speaking | Đầu ra nói tiếp nối Listening | Rubric bốn tiêu chí + quan sát phát âm cụ thể |
| 5 Writing & Review | Đầu ra viết tiếp nối Reading và ôn lỗi trong unit | Sản phẩm viết theo rubric + 2/3 lỗi được sửa đúng |

Lesson nào cũng có bốn **hoạt động có ID và ngân sách phút**, gồm một bước kiểm tra. Giờ lesson là giờ hướng dẫn/phần nhỏ, không phải cam kết làm xong toàn bộ IELTS Writing trong 20 phút; mô phỏng đầy đủ nằm trong exit blueprint. Tổng thời lượng unit = bài học + 10 phút đánh giá thích ứng; không cộng hai lần exit check đã nằm trong giờ lesson. Unit assessment 10 phút chỉ lấy mẫu mục tiêu còn yếu/thiếu bằng chứng; các mục còn lại dùng kiểm tra lesson trước đó hoặc giữ UNKNOWN. Không dùng một kết quả lấy mẫu bao phủ toàn unit.

**Kiểu hồ sơ:** `DRAFT` cho cả thiết kế và rubric. `BLUEPRINT_ONLY` nghĩa là chưa có passage, audio, bài tập, đáp án hay script đầy đủ. `NOT_PRODUCED` ở trường audio là chủ đích. Activity gắn mục tiêu để lập kế hoạch; phải thực hiện/chấm đúng thành phần mới ghi bằng chứng. Blueprint cấp lesson áp ngưỡng **từng mục tiêu và điểm gộp**; rubric 0–3 có bốn tiêu chí, không có tiêu chí 0 và điểm đạt tối thiểu 9/12. Thang điểm nội bộ không phải band IELTS.

**ID:** course/level/unit/lesson dùng namespace và slug bất biến, không dựa vào tên hiển thị hay thứ tự. Objective có namespace lesson và suffix cố định theo catalog; không đánh số lại khi chèn, chỉ cấp suffix mới. Tag key theo loại và định danh ổn định; đổi nhãn hiển thị không đổi canonical key. Duy trì alias nếu buộc phải thay ID. `sequence` chỉ có nghĩa trong parent; không lấy làm khóa. Lesson trong IELTS có `cefr_level=null` vì chưa thẩm định năng lực CEFR; `ielts_target=null` là Foundation hoặc General English; phân biệt bằng course/level.

**Điều kiện và hướng học:** REQUIRES từ bài phụ thuộc đến bài cần trước; chỉ cạnh này khóa. Foundation là điểm vào mỗi unit; mỗi unit có hai nhánh Foundation → Listening → Speaking và Foundation → Reading → Writing. Đề xuất unit/level trước không khóa người có kết quả placement độc lập. BUILDS_ON/RELATED_TO/REVIEW_OF/REMEDIATES chỉ hỗ trợ đường đi; ASSESSES từ assessment tới objective. Cạnh gợi ý có thể tạo vòng có chủ đích, nhưng không được tham gia xếp topo prerequisite. Kiểm tra bằng chứng miễn trừ phải ghi riêng, không giả lập lịch sử học.
