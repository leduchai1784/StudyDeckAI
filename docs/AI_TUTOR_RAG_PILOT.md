# AI Tutor: học liệu thử nghiệm theo tài khoản test

Pilot này dùng project/backend StudyDeckAI hiện tại. Không dùng một project Supabase riêng và không cần migration mới. Thao tác bình thường vẫn đi Gemini qua `chat`. Hỏi theo học liệu dùng một thao tác riêng (`rag_chat`), không kèm lịch sử chat.

## Bật đúng phạm vi (chỉ sau khi duyệt)

- Mặc định endpoint RAG tắt. Để thử, gateway cần `ENABLE_TUTOR_RAG=true` và `TUTOR_RAG_TEST_USER_IDS`: danh sách UUID của tài khoản test, phân tách bằng dấu phẩy (tối đa 20). Chỉ dùng user ID nhận từ xác thực Supabase `/auth/v1/user`; không đọc email, ID tự khai hay cờ từ Flutter. Danh sách trống/lỗi thì từ chối.
- Thao tác RAG vẫn kiểm tra phiên, tài khoản không ẩn danh, đồng ý điều khoản, hạn mức và trùng lượt qua quy trình hiện tại. Không đổi cấu hình OAuth hay quyền người dùng.
- Flutter local/QA preview có thể chạy với `--dart-define=ENABLE_TUTOR_RAG=true`. Chỉ bản QA cần cờ này; cờ Flutter không cấp quyền. Chọn “Hỏi theo học liệu StudyDeck” trên màn mở đầu AI Tutor. Bản release mặc định không hiện.
- `API_TUTOR` chỉ là tên secret server, dùng để gọi [DeepSeek Chat Completions](https://api-docs.deepseek.com/api/create-chat-completion/) với tên model `deepseek-flash`, tắt thinking. Không đưa key vào Flutter, log, Vercel hay GitHub. Gateway thiếu key vẫn hiện đoạn trích tĩnh. Tắt server flag để ngừng ngay mà không đổi Gemini.

## Độ tin cậy và dữ liệu gửi đi

Ba chủ đề ban đầu là nội dung tự biên soạn StudyDeck: Present Perfect/Past Simple, mạo từ, borrow/lend. Tìm theo từ khóa tiếng Việt/Anh. Không khớp hoặc khớp nhiều bài thì báo thiếu nguồn. Khớp một bài nhưng câu hỏi ngoài mẫu thì chỉ cho xem đoạn liên quan, không tuyên bố đã trả lời toàn bộ. Không dùng đề thi, đáp án hay nội dung nhập từ nguồn chưa được duyệt.

Chỉ các câu hỏi mẫu viết sẵn cùng phần học liệu tương ứng được gửi DeepSeek; không gửi input gốc, lịch sử trò chuyện, mã tài khoản hoặc token đăng nhập. DeepSeek trả danh sách phần đề xuất, không được trả lời tự do. Server kiểm tra đúng nguồn và đủ phần đã biên tập cho từng mẫu; sau đó tự lấy nguyên văn từ kho học liệu và gắn trích dẫn (tên, phiên bản, đoạn đầy đủ). Không coi ID đúng là nội dung đúng. Trả sai cấu trúc, sai phạm vi, hết thời gian hay lỗi upstream đều quay về đoạn liên quan. Đây là pilot trích dẫn, **không phải** giải thích tạo sinh mở cho mọi câu hỏi.

## Kiểm thử trước bật

1. `deno check supabase/functions/ai-gateway/index.ts` và `deno test supabase/functions/ai-gateway`.
2. `flutter test --dart-define=ENABLE_TUTOR_RAG=true test/features/ai_chat_layout_test.dart`.
3. Dùng tài khoản QA đã đồng ý điều khoản trên bản QA Flutter: mở nguồn từ câu mẫu, hỏi không có nguồn, hỏi trộn chủ đề, tắt hỏi theo học liệu và gửi chat Gemini.
4. Dùng tài khoản đăng nhập ngoài danh sách kiểm tra gateway từ chối RAG, nhưng chat thường vẫn chạy. Tắt server flag và xác nhận không gọi DeepSeek. Không dùng service role key hay tài khoản admin làm tài khoản học viên.

PR không tự bật thử nghiệm, không đổi secret và không gọi nhà cung cấp thật. Kết quả mock không thay thế kiểm đăng nhập, trả lời và mở nguồn trên app thật.
