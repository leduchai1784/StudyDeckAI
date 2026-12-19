# AI Tutor: truy xuất học liệu (pilot staging)

- Gateway mặc định từ chối `rag_chat`. Chỉ bật `ENABLE_TUTOR_RAG=true` trên
  Edge staging và build Flutter staging với `--dart-define=ENABLE_TUTOR_RAG=true`
  để hiện «Hỏi theo học liệu StudyDeck». Không bật trên production. Chat
  thông thường vẫn dùng Gemini, không đưa các lượt Học liệu vào lịch sử gửi đi.
- Pilot tìm đúng một trong ba ghi chú nguyên bản cho phép trong `tutor_rag.ts`
  bằng từ khóa toàn từ (có chuẩn hóa tiếng Việt). Nếu không có ghi chú hoặc
  khớp nhiều ghi chú thì từ chối, không gắn nguồn. Không truy cập nội dung
  nháp, bên thứ ba, lịch sử chat, tài liệu người học hay đáp án đề thi.
- Nếu chỉ khớp một ghi chú, chỉ hiện thông báo «đoạn học liệu liên quan» và
  nguồn mở được, gồm đoạn nguyên văn và phiên bản. Đây không phải đáp án đầy
  đủ, kể cả khi một phần câu hỏi nằm ngoài kho. Gateway không gửi dữ liệu của
  lượt này đến Gemini và không yêu cầu khóa Gemini để trả đoạn trích.
- Xác thực phiên, đồng ý và hạn mức/chống trùng hiện có vẫn áp dụng. Không có
  thay đổi schema, RLS, OAuth hoặc Supabase đang vận hành.
- Đây là truy xuất và hiển thị trích đoạn hạn chế, chưa phải sinh câu trả lời
  RAG. Trước khi bật phần sinh, cần bộ câu hỏi một chủ đề, câu ghép, ngoài kho,
  và đối chiếu từng nhận định với đoạn nguồn trên staging. Mã nguồn khớp một
  mình không đủ chứng minh câu trả lời bám nguồn.

Kiểm thử: `deno test supabase/functions/ai-gateway`. Các dịch vụ dùng giả lập.
Khi có staging, thử nguồn mở được, câu ghép, câu ngoài kho, và tài khoản chưa
đồng ý. Tắt chế độ và kiểm tra chat Gemini thông thường riêng.

## Vercel Preview riêng

Chỉ đặt `STUDYDECK_RAG_PREVIEW=1` theo nhánh `staging/rag-tutor-pilot`,
môi trường Preview. Cùng phạm vi đó, cấu hình `STUDYDECK_STAGING_SUPABASE_URL`
và `STUDYDECK_STAGING_SUPABASE_PUBLISHABLE_KEY` của project thử nghiệm riêng.
Không đưa secret hoặc service-role key vào Flutter/Vercel. Build không bật cờ
giữ nguyên hành vi cũ; build bật cờ sẽ từ chối production, sai nhánh hoặc thiếu
giá trị, không quay về project mặc định. Khi build thủ công, dùng ba
`--dart-define` tương ứng như trong `tool/rag_preview_config.sh`.

Chỉ trên Edge staging, đặt `ENABLE_TUTOR_RAG=true` và
`TUTOR_RAG_STAGING_URL` khớp `SUPABASE_URL` của project thử nghiệm. Khác
project, thiếu cấu hình hoặc trỏ project production đều không bật RAG.
Dùng tài khoản thử, thêm redirect Preview chính xác vào staging OAuth,
bật đồng ý AI và đi hết các ca nghiệm thu ở trên. Không phát hành hoặc kết
luận chạy thật dựa trên trạng thái build. DeepSeek chưa được gọi.
