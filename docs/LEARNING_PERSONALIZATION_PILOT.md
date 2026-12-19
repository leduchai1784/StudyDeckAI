# Cá nhân hóa học tập: phạm vi bản thử nghiệm

| Phần | Bản thử nghiệm | Không suy ra |
|---|---|---|
| Lộ trình | Cá nhân → Lộ trình → Xem gợi ý hôm nay. Dùng quỹ 5/10/15/30 phút và ưu tiên đã chọn. Dành 5 phút để ôn nếu thực sự có thẻ đến hạn; thêm bài Ngữ pháp nền tảng đã phát hành, chưa hoàn thành, có thời lượng và nằm trong thời gian còn lại. Nếu có phần Ngữ pháp đang dở, dùng thời gian còn lại để mở lại đúng câu thay vì xếp nguyên bài. Hết giờ cho dừng hoặc học tiếp; không tự nộp. | Kế hoạch xem trước, chưa lưu lịch, không tự xếp trình độ, không có ước tính giả cho kỹ năng chưa có metadata thời lượng. Ôn 5 phút là thời gian gợi ý, không phải cam kết ôn hết thẻ. |
| Recommendation | Home dùng chung một dịch vụ gợi ý theo luật, không lấn việc học tiếp hoặc ôn đúng hạn. Dùng bài đầu vào, ưu tiên, mục tiêu và thời lượng khả dụng để mở bài thật. | Chưa kết nối bộ Hybrid Top-K ngoại tuyến; không mở nội dung nháp chỉ để tạo ứng viên. |
| RAG Tutor | Chế độ tùy chọn hiện đoạn ghi chú nguyên bản liên quan, với nguồn mở được. Không gắn nhãn câu Gemini là đã kiểm chứng. | Không tuyên bố tìm trong toàn bộ học liệu; không dùng phản hồi mô phỏng làm bằng chứng Gemini live. Xem [điều kiện staging](AI_TUTOR_RAG_PILOT.md). |

## Cổng trước khi phát hành

- Ngữ pháp nội bộ hiện không có bài nguyên khối vừa quỹ 5/10/15/30 phút
  (25 bài nền tảng có ước tính 197–672 phút). Không chia thời lượng tùy ý
  cho tiểu mục. Tệp xuất có đáp án chỉ dùng nội bộ và không đóng gói trong
  Flutter. Chỉ gợi ý ôn khi có thẻ đến hạn; phiên học tiếp chỉ hiện khi
  thiết bị hiện tại có bản nháp Ngữ pháp thật của tài khoản. Bản nháp cũ
  vẫn giữ nguyên; mốc đang học được ghi sau tương tác bài tập mới.
- Trước khi phát hành lộ trình đề xuất, cần học liệu ngắn có ID/đường dẫn
  mở được, ước tính cấp hoạt động đã xác thực và quyền xuất bản; kiểm tra
  danh mục Cloud và mở bài qua router thật.
- Xác minh UI luồng mới với 5, 10, 15 và 30 phút và một tài khoản thử nghiệm có tiến độ. Đổi thiết lập không xóa lịch sử.
- Đối với Hybrid Top-K: có tập bài thỏa quyền sử dụng, xuất bản, điều kiện mở và thời lượng; ánh xạ ID sự kiện thật. Giữ trọng số ngoại tuyến 0,30/0,25/0,20/0,15/0,10 và chuẩn hóa tín hiệu thiếu trước khi so sánh với baseline.
- Đối với RAG: lưu ca staging gồm câu hỏi, đoạn truy xuất, phiên bản, câu trả lời, nguồn hiển thị; thêm ca ngoài kho không có trích dẫn. Chấm độ bám nguồn, không chỉ sự tồn tại của mã trích dẫn.
- Đối với Learning Agent: chỉ tính là đã triển khai khi có đề xuất theo hồ sơ, bước xác nhận, kiểm tra quyền/hiệu lực, lưu đúng một lần và xác nhận lưu. Bản thử nghiệm này chưa thực hiện phần ghi lịch.
