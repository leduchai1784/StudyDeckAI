# Phase 2 Validation Report · StudyDeck Curriculum v1.0

**13/12/2026 · PASS về cấu trúc, tham chiếu và phạm vi.** Không xác nhận đã duyệt chuyên môn hoặc phát hành.

| Hạng mục | Kết quả |
|---|---:|
| Courses / levels | 2 / 7 |
| Units / lesson blueprints | 70 / 350 |
| Mục tiêu đo được / tags | 630 / 695 |
| Hoạt động / assessment blueprints | 1.400 / 433 |
| Graph nodes / edges | 1.483 / 2.993 |
| Hard prerequisites / lesson có thể tiếp cận theo thứ tự topo | 280 / 350 |
| ID trùng / tham chiếu lỗi / vòng tiên quyết | 0 / 0 / 0 |
| Hồ sơ mô phỏng / kế hoạch ngày / nhóm RAG | 12 / 4 / 8 |

Đã chạy parser JSON, kiểm tra khóa/ID, chiều liên kết, sequence và thời lượng; kiểm mọi mục tiêu được liên kết với assessment và có tiêu chí chấm. Cả 2.993 cạnh khớp giữa JSON/CSV; hai ca kiểm thử âm tính chặn đồ thị có vòng prerequisite và tham chiếu thiếu. Định dạng Listening/Reading yêu cầu, Speaking Part 1–3 và Writing Task 1–2 đều có bài gắn tag. Đã sửa lỗi định dạng ID activity được checker phát hiện rồi chạy lại thành công.

12 hồ sơ giả lập được đối chiếu với điều kiện tiên quyết; 4 kế hoạch ngày đủ ngân sách và kiểm tra thứ tự trong điều kiện điểm của bài trước đã đạt. Đây là kiểm tra quy tắc, chưa phải đánh giá ranking. Tám nhóm RAG liên kết với lesson, objective và tag, chưa index. Không dùng TID hay nguồn chưa xác minh để biên soạn. Bản Phase 1 giữ đủ 8 tệp và nội dung nguyên byte trong archive. Không xác nhận kho legacy đã cách ly trong app. Repo được đọc tại commit trong handover; DB đang chạy không được đọc hay thay đổi.

**Còn lại:** chuyên gia cần kiểm ngôn ngữ, cấp độ, ngưỡng, thiên lệch và thời lượng trên một pilot có học liệu thực tế. Không có passage/audio/đáp án sản xuất, bản ghi người học thật, embedding hay model, và không có record được duyệt production. Chưa chạy thử adapter Flutter/Supabase. Chờ Hải phê duyệt Phase 3 trước khi thiết kế schema.

Chạy lại offline: `python3 quality_reports/validate_curriculum.py .` từ thư mục giải nén; validation_results.json ghi kết quả máy đọc.
