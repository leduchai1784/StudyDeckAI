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
