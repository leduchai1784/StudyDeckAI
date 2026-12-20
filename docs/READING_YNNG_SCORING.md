# Chấm Reading: YES / NO / NOT GIVEN

Đây là khả năng chấm **server** cho một dạng câu còn thiếu, chưa bật đề hoặc nhập đáp án. Flutter và luồng **Chỉ xem** không đổi. Matching Information có [đặc tả riêng](READING_MATCHING_INFO_SCORING.md) và cũng mặc định tắt. Không có quy đổi band.

## Hợp đồng và cổng an toàn

- Thêm `ynng_enabled` mặc định false cho mỗi đề trong bảng cấu hình chấm riêng. Đề cần **cả hai** cờ `enabled` và `ynng_enabled`, đồng thời đề, phần đọc và câu hỏi đã được duyệt. SQL bản nháp nằm ngoài thư mục migration được Supabase quét; SQL không tạo hay bật bản ghi cấu hình nào, nên không có đề mới thành đề chấm sau khi chỉ áp migration.
- Câu `ynng` cần đề bài không rỗng và `block_config.options` công khai đúng thứ tự `["YES", "NO", "NOT GIVEN"]`. Bản ghi đáp án trong kho server phải có đúng một trong ba nhãn đó sau khi bỏ dấu cách đầu/cuối và không phân biệt hoa thường. Không chấp nhận viết tắt `Y/N/NG`, hoặc nhầm với `TRUE/FALSE`. Dữ liệu sai, thiếu hoặc lẫn đáp án công khai khiến toàn bộ đề không đủ điều kiện.
- Thuật toán chấm chính xác hiện tại vẫn áp dụng. `get_server_assessment` và `begin_reading_attempt` dùng cùng cổng; xem đáp án chỉ có sau khi chính chủ nộp. Không thay đổi public grants, RPC, điểm đã lưu hay hành vi các dạng cũ. Một đề hiện trong danh sách catalogue không tự chứng minh đủ điều kiện chấm: lấy DTO/bắt đầu phải kiểm qua cổng.
- Thu hồi cờ hoặc đổi nội dung/đáp án sau khi bắt đầu thì không chấm lần đầu trên snapshot cũ. Như trước, một lần nộp đã xác nhận còn tính lặp an toàn; review vẫn kiểm lại quyền và điều kiện.

## Trước khi có thể triển khai

1. Xác nhận đúng môi trường, migration/cơ chế rollback và kiểm scope độc lập; PR này **không** áp Supabase hay bật cấu hình.
2. Chủ dữ liệu duyệt quyền xuất bản và quyền dùng đáp án để chấm; dùng nội dung nguồn đã xác minh và mapping ID ổn định. Không lấy key từ bundle/app, catalogue công khai hay học liệu thương mại chưa có quyền. Rà đủ tất cả câu và dạng, kiểm cả đề có `matching-info` chưa được bật (phải giữ Chỉ xem), đáp án trống, lựa chọn sai và đáp án nhầm dạng.
3. Kiểm luồng tài khoản người học trên một đề QA được duyệt: tải đề → làm/nộp → điểm đúng số câu → xem lại với đúng chủ tài khoản, và tài khoản khác không thấy kết quả/đáp án. Chưa có bằng chứng GoTrue/PostgREST hay đề scoring live.
4. Chỉ sau xác minh và phê duyệt phạm vi mới xem xét bật theo từng đề. Một đề mẫu có khóa hợp lệ không bật những đề khác.

## Tái hiện cục bộ

```sh
npm install --prefix scratch/phase3-db --no-save --ignore-scripts @electric-sql/pglite@0.6.3 @electric-sql/pglite-pgvector@0.1.3
node tool/test_reading_ynng_scoring.mjs
```

Runner chạy migrations thật trên PostgreSQL WASM in-memory bằng đề và tài khoản tự dựng cho bài test. Không đọc dữ liệu Reading từ app, không sử dụng secret, không có kết nối Supabase. Test không thay thế smoke với tài khoản thật.
