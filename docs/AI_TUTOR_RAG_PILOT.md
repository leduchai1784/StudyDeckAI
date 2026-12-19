# AI Tutor: kiểm thử truy xuất học liệu (pilot)

- Gateway mặc định từ chối rag_chat; bật ENABLE_TUTOR_RAG=true ở Edge staging
  trước khi build Flutter bằng --dart-define=ENABLE_TUTOR_RAG=true để hiện
  «Hỏi theo học liệu StudyDeck». Chat thông thường không đổi. Không có thay đổi schema,
  RLS, OAuth, dữ liệu người học, hoặc tài liệu do người dùng tải lên.
- RAG phiên bản đầu dùng Top-1 theo từ khóa rõ ràng, chuẩn hóa tiếng Việt và ranh
  giới từ. Tập được phép duy nhất là ba ghi chú nguyên bản trong tutor_rag.ts;
  không tìm trong nội dung nháp, bên thứ ba, lịch sử, hay đáp án đề thi.
- Gateway xác thực phiên và dùng kiểm tra đồng ý/hạn mức hiện có. Chỉ gửi câu hiện
  tại và một ghi chú phù hợp tới Gemini. Không đoán khi không tìm được đúng một
  chủ đề, hoặc khi Gemini không trả đúng mã nguồn đã truy xuất.
- Bấm nguồn trong hội thoại để đọc nguyên văn đoạn ghi chú và phiên bản. Gateway
  tạo thông tin nguồn từ tập đã cho phép, không lấy tiêu đề/đường dẫn từ mô hình.
- Bộ test RAG tách kết quả truy xuất khỏi phản hồi; Gemini trong test là bản giả lập.
  Sự hợp lệ của mã nguồn không chứng minh mọi câu mô hình viết đều đúng hoặc suy
  ra từ nguồn. Đây chưa phải RAG vector/hybrid, tìm trên kho học liệu đầy đủ, hay
  kết quả đánh giá mô hình thật.

Kiểm thử cục bộ: deno test supabase/functions/ai-gateway (không cần mạng khi đã có Deno).

Khi có staging: đăng nhập và đã đồng ý AI, bật pilot trong Flutter, mở gợi ý
«Hỏi theo học liệu StudyDeck» và gửi câu có nguồn. Kiểm tra phản hồi, mở nguồn,
rồi gửi câu không có chứng cứ và kiểm tra không có nguồn. Tắt chế độ và gửi một
câu chat thông thường; lặp lại với tài khoản chưa đồng ý để kiểm tra chặn gửi.
