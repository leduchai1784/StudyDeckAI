# Kế hoạch nội dung RAG (chưa tạo chunk)

File content_link_plan.json định vị từng nhóm tới lesson_id, objective_ids và knowledge_tags thật. Khi xây corpus sau phê duyệt, mỗi chunk phải gắn mục tiêu được hỗ trợ, provenance và reviewer, không chỉ gắn chủ đề chung.

| Nhóm | Dạng nội dung nguyên bản và kiểm tra |
|---|---|
| Grammar explanations | Quy tắc ngắn, điều kiện, phản ví dụ và biến thể theo cấp. Duyệt tính đúng của ví dụ. |
| Vocabulary definitions | Viết theo nghĩa cụ thể và từ loại, thêm nghĩa tiếng Việt theo ngữ cảnh khi cần. Nếu dùng tài sản WordNet, kiểm tra release và attribution từng nghĩa. |
| Collocations | Cụm theo register, liên kết đầu mục và ngữ cảnh. Không coi danh sách AI tự sinh đã chính xác. |
| Common mistakes | Ví dụ sai tự soạn, sửa lỗi, lý do và gợi ý dựa trên kỹ năng cần bù; không trích log người học. |
| IELTS strategies | Kịch bản cách đọc chỉ dẫn, chọn bằng chứng và quản lý thời gian; không sao chép đề/rubric. |
| Writing guidance | Nhật ký sửa viết, nhóm dữ kiện và kiểm tra trả lời đủ vế; ví dụ StudyDeck tự soạn. |
| Speaking guidance | Gợi ý mở rộng ý, quay lại câu hỏi, phát âm dễ hiểu; không học thuộc câu trả lời đóng gói. |
| Learning strategies | Cách đặt mục tiêu theo ngày, ôn xen kẽ, tự kiểm tra và sử dụng phản hồi. |

**Quy tắc xuất bản:** chặn TID và legacy chưa xác minh, loại asset không chứng minh được quyền. Kho công cộng chung phải tách kho tài liệu riêng của người dùng. Tách phát âm/ảnh/audio khỏi license văn bản. Tách test holdout theo family/source/revision, không lấy câu gốc để vừa dạy vừa làm gold. Chunk và citation phải dẫn tới evidence gốc; không tráo reference-only thành corpus. Không có embeddings, chunks, dữ liệu nhập hay chỉ số retrieval trong Phase 2.
