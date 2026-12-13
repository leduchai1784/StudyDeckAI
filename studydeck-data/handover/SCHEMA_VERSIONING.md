# Schema Versioning

- `schema_version=1.0.0` là hợp đồng Phase 3; `curriculum_version=1.0.0` giữ nguyên Phase 2; `source_registry_version=1.0.0` giữ quyết định Phase 1; `dataset_version=1.0.0` là release review này, nối từ baseline 0.2.0.
- Patch sửa giải thích/kiểm tra không đổi wire type; minor thêm trường tùy chọn/adapter tương thích và chạy regression; major đổi required/type/cardinality hoặc semantics database, giữ profile cũ và migration guide trước khi pin lại.
- Content version thay theo chỉnh sửa record, giữ external_id và tạo tombstone khi thu hồi. Nếu thực sự đổi nghĩa hoặc tái tạo đối tượng, cấp ID mới và lưu alias/replaces; không khóa theo title/sequence.
- Import tương lai so release manifest và SHA, UPSERT theo mapping approved; không ghi progress/favorites/user rows; dùng run ID/checkpoint, log filename/hash và preview diff. Rollback triển khai bằng last-known-good authorized manifest/transaction tại staging, không force-push hay tự xóa asset; quyền bị thu hồi không khôi phục chỉ vì rollback kỹ thuật.
- Manifest liệt kê payload, source files, code và docs. Loại chính manifest và hai báo cáo kết quả Phase 3 do tự tham chiếu vào kết quả kiểm manifest; cả ba vẫn được Git tree kiểm tra.

Phase 4 proposes validator-only 1.0.1 (wire v1.0.0 unchanged) and a segregated, unapproved Agent 1.1.0 proposal. See [proposal](SCHEMA_VERSION_PROPOSAL.md).
