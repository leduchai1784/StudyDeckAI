# Content Lifecycle

`DRAFT → VALIDATED → NEEDS_REVIEW → APPROVED` là lộ trình đề xuất; bản chờ xử lý lỗi có thể quay về DRAFT, REJECTED hoặc ARCHIVED theo record. VALIDATED chỉ có nghĩa kiểm kỹ thuật, không đủ quyền phát hành. `OUTLINE_ONLY → CONTENT_DRAFT → CONTENT_VALIDATED → CONTENT_APPROVED → PUBLISHED` là trục riêng. Từng asset có trạng thái availability và license; “is_active” không cấp quyền. Không tự APPROVED output AI, fixture, EXAMPLE hoặc reference-only. Reviewer đã xác minh ghi evidence ID, ngày, version, phạm vi, quyền dùng và quyết định.

| Khu vực | Chính sách |
|---|---|
| datasets/raw | Chỉ kho riêng có quyền và allowlist; không commit crawl, file cá nhân hoặc nguyên dump upstream. TID bị loại khỏi mọi pipeline. |
| datasets/processed | Có lineage, SHA, nguồn và script reproducible; chưa duyệt thì private staging. |
| datasets/pilot | Để trống đến khi Phase 4 được duyệt; kiểm schema, quyền và người đánh giá trước khi tích hợp. |
| datasets/validated | Không sản xuất; kết quả kỹ thuật chưa qua duyệt nội dung. |
| datasets/approved | Chỉ sau evidence đủ quyền và expert approval; release độc lập; gỡ/đánh dấu khi quyền thay đổi. |
| examples | Dữ liệu minh họa giả lập có cặp case tốt/xấu, được quản lý khác dữ liệu học viên; không chấm official. |
| releases | Lưu release notes/manifest; không commit ZIP hoặc duplicate corpus. |

Ở repo công khai chỉ có dữ liệu Phase 1–2 đã soạn (không có bulk upstream), schema, fixtures tự biên soạn và tài liệu. Không đưa TID vào app, repository dataset, Recommendation, RAG, embeddings, Agent hay Evaluation. Có thể nhắc tên trong registry/audit để ghi lý do loại. Dữ liệu legacy trong app không bị xóa; chưa xác nhận đã cách ly trong runtime. Tham chiếu [điều khoản TID](https://theieltsdictionary.com/terms).
