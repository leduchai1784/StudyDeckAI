# Sẵn sàng cho Recommendation

**Không huấn luyện trong Phase 2.** Dùng lesson ID, track/level, topic, mục tiêu, tag, độ khó 1–5, phút ước tính, weak skills, ôn đến hạn và bằng chứng objective. 12 hồ sơ trong synthetic_profiles.json là tình huống giả định, không có PII hay kết quả người học thật.

1. Lọc lesson chưa phê duyệt khỏi production. Chế độ kiểm thử offline mới đọc DRAFT; không ghi tiến độ thật.
2. Kiểm tra track + placement; cross-track chỉ là gợi ý. Chặn lesson nếu một hard prerequisite chưa PASS hoặc không có quyết định miễn trừ được ghi nhận. Nếu vướng, đi ngược graph để tìm lesson mở cửa ngắn nhất. Không suy cùng CEFR/band là đủ.
3. Dành tối đa khoảng 25% phiên cho ôn đến hạn; nếu ngân sách quá nhỏ, ưu tiên một lịch ôn có giá trị và chỉ ra việc hoãn. Sau đó xếp hạng các bài mở khóa: **35% mức liên quan kỹ năng yếu + 25% khoảng trống bằng chứng objective + 15% phù hợp mục tiêu/level + 10% chủ đề + 10% phù hợp độ khó + 5% nối tiếp lộ trình**. Từng thành phần về [0,1]; chưa có dữ liệu thì bỏ thành phần đó và chuẩn hóa lại trọng số. Tách hàng đợi ôn khỏi điểm bài mới. Khi hòa điểm: fit thời gian, rồi sequence trong unit, rồi ID.
4. Không ép cả bài vào phiên ngắn; dùng các activity thực có thời lượng phù hợp. Không đánh dấu lesson hoàn thành cho một lát cắt hoạt động. Nếu tệp audio hoặc chấm người chưa có, thay thế bài tương tự đủ quyền; tách UNKNOWN khỏi FAIL.
5. Các ca QA trong file dẫn lesson ID/expected eligibility có thật (kể cả cold start, khi yếu nhưng chưa mở, và bù theo thời gian). Expected gate mô tả điều kiện tiên quyết, không tuyên bố xếp hạng thực nghiệm hoặc benchmark Recommendation. Đo sau: lỗi violation eligibility (đích 0), tỷ lệ vừa thời gian, người chấm chấp nhận top-3, và tỷ lệ giải thích đúng bằng chứng.
