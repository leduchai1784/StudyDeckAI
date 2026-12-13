# Bàn giao Codex

**Chỉ đọc trước phê duyệt.** Dùng `source_id` cố định trong CSV và khóa trạng thái như LICENSE_AUDIT. Không chạy seed/migration, không đổi schema hoặc ID hiện hữu.

Sau khi Hải duyệt Phase 2, bàn giao curriculum master plan và course/level/unit/lesson/objective JSON như prompt. Đối chiếu CEFR/IELTS ở mức khái niệm, không tái xuất descriptors/câu hỏi. Khi tới Phase 3, đối chiếu các migration và model thực tế trên commit đã pin; chưa suy ra trạng thái DB từ cây repo. Khi tới Phase 4, tách pilot khỏi assets đã phát hành, giữ source metadata xuống cấp mục, dùng dữ liệu tập hợp lại từ nguồn hợp lệ, duyệt người và đợi kiểm tra tích hợp trước mở rộng.

Hai quy tắc nghiệm thu tối thiểu: (1) không có khóa tham chiếu nguồn ngoài registry hoặc nguồn bị chặn; (2) không có lesson/chunk/eval production nếu record còn thiếu quyền hoặc chưa được người phụ trách duyệt. Không chạy tự động ở giai đoạn nghiên cứu.
