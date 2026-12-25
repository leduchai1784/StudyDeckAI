# Bài Reading tự biên soạn: A Repair Café

Đề luyện ngắn do StudyDeck biên soạn, không lấy từ đề IELTS/Cambridge hoặc bộ Reading cũ. Một thông báo, 5 câu TRUE / FALSE / NOT GIVEN để luyện đọc thông tin trực tiếp. Kết quả là số câu đúng, không phải band IELTS.

**Chỉ để duyệt và kiểm thử.** Bài, đáp án và trích đoạn kiểm chứng nằm trong fixture của công cụ test, ngoài danh sách asset Flutter. Đây là fixture trong mã nguồn, **không phải nơi lưu bí mật**: nếu dùng bản này để chấm thật, xác định trước bài chỉ là luyện tập công khai; nếu cần đề bảo mật phải có bài khác với khóa lưu riêng. Không có migration, seed của Supabase, thay đổi UI hay bật đề. Bài dùng dạng TFNG đã hỗ trợ trên `main`, độc lập với PR #41/#42.

## Duyệt trước khi nối app

1. Người phụ trách học liệu giải cả 5 câu rồi so với đáp án và đoạn dẫn. Đặc biệt Q5: thông báo nói có tin nhắn báo giờ, nhưng không nói tin nhắn có hay không có bản đồ. Xác nhận nhãn bài luyện và quyền phát hành.
2. Không đưa fixture một đoạn vào danh mục `owner_reading_preview_v1`: màn hiện tại chỉ nhận danh mục đó và đòi đúng ba Part, chỉ xem. Khi làm UI, dùng mục **Bài luyện StudyDeck** riêng, chọn bài, đọc, trả lời, nộp, mở tổng kết và xem lại; không biến đề cũ thành đề chấm.
3. Nếu được duyệt cho môi trường QA hiện có, nhập nội dung công khai không kèm đáp án; khóa và lời giải lưu vào kho chấm riêng. Giữ cấu hình chấm mặc định tắt; trước khi bật theo phạm vi được duyệt, phải xác minh quyền xuất bản và kiểm đủ khóa/ID. Cần kiểm thử với hai tài khoản thật: hoàn thành, nộp, thấy x/5 và xem lại bài của mình; tài khoản khác không xem được lượt làm. Không coi CI mô phỏng là bằng chứng Google Auth/PostgREST, Web hoặc Android.

## Test cục bộ

```sh
npm install --prefix scratch/phase3-db --no-save --ignore-scripts @electric-sql/pglite@0.6.3 @electric-sql/pglite-pgvector@0.1.3
node tool/test_reading_original_pilot.mjs
```

Test dùng migration hiện tại và bốn RPC chấm/xem đề trên PostgreSQL WASM in-memory, với hai người học giả lập. Chuyển trạng thái công bố chỉ xảy ra trong DB dùng một lần. Không có kết nối Supabase.
