# StudyDeck AI – Đánh giá hiện trạng và định hướng hoàn thành đồ án tốt nghiệp

**Đề tài:** StudyDeck AI – Nền tảng học tiếng Anh cá nhân hóa ứng dụng AI Recommendation, RAG và AI Learning Agent.

> Đánh giá dựa trên mã nguồn trong workspace tại thời điểm kiểm tra. Chưa kiểm tra cấu hình Supabase thực tế hoặc các backend có thể nằm ngoài repository.

Dự án đã có nền tảng ứng dụng học tiếng Anh, nhưng chưa đủ ba phần cốt lõi để chứng minh đầy đủ tên đề tài: Recommendation, RAG và AI Learning Agent. Hiện đã có Flutter, Supabase, các màn luyện tập, flashcard, khảo sát người học và AI Tutor kết nối Gemini. Việc cần làm là nối những phần này thành một vòng học cá nhân hóa có thể trình diễn và đánh giá được.

## 1. Đối chiếu đề tài với dự án

| Thành phần | Hiện có | Còn thiếu để phù hợp đề tài |
|---|---|---|
| Nền tảng học tiếng Anh | Màn học, flashcard, ngữ pháp, các kỹ năng IELTS, hồ sơ và đăng nhập | Kiểm tra luồng chính từ đầu đến cuối; phân biệt dữ liệu thật và dữ liệu mẫu |
| Cá nhân hóa | Khảo sát mục tiêu, trình độ, thời gian học và theo dõi một phần tiến độ | Dùng các thông tin đó để thay đổi bài học/gợi ý theo từng người; lưu dữ liệu theo tài khoản |
| Recommendation | Model và vị trí giao diện dành cho gợi ý | Bộ máy xếp hạng/gợi ý thực sự với đầu vào, thuật toán, kết quả và đánh giá |
| RAG | Model tài liệu, đoạn tài liệu và service tạo bản ghi | Tải tài liệu, xử lý nội dung, tìm đoạn liên quan và trả lời có nguồn |
| AI Tutor | Service gọi Gemini và lưu lịch sử hội thoại | Kiểm thử chất lượng, bảo mật khóa và kết nối dữ liệu học tập |
| AI Learning Agent | Nền tảng chatbot gia sư | Luồng agent sử dụng công cụ, chọn hành động và cập nhật kế hoạch học |

## 2. Recommendation: phần quan trọng nhất còn thiếu

Hiện tại [recommendation_service.dart](lib/services/recommendation_service.dart) chỉ là class rỗng. Các thẻ trong phần “Lộ trình học AI đề xuất” ở trang chủ được khai báo sẵn, chưa phải danh sách xếp hạng theo từng người. Xem [home_screen.dart](lib/features/home/screens/home_screen.dart).

Dự án đã có dữ liệu có thể dùng cho recommendation: khảo sát mục tiêu, trình độ, thời gian học; bài học đã hoàn thành; thẻ từ vựng đã học, kết quả đúng/sai, lịch ôn tập và một số kết quả luyện tập.

Tuy nhiên, [roadmap_progress_service.dart](lib/services/roadmap_progress_service.dart) hiện chủ yếu chọn bài ngữ pháp đầu tiên chưa hoàn thành và tính mục tiêu hàng ngày. Đây là logic lộ trình cơ bản, chưa đủ để chứng minh hệ thống recommendation cá nhân hóa.

### Hướng triển khai phù hợp với đồ án

Bắt đầu bằng recommendation dựa trên luật và chấm điểm: phương án này dễ giải thích và kiểm chứng khi chưa có dữ liệu của nhiều người dùng.

```text
Điểm gợi ý =
    mức phù hợp trình độ
  + mức phù hợp mục tiêu
  + ưu tiên kỹ năng đang yếu
  + ưu tiên nội dung cần ôn
  − mức đã hoàn thành
```

Hệ thống trả ra 3–5 đề xuất kèm lý do, ví dụ: “Gợi ý ôn thì quá khứ đơn vì bạn trả lời sai 3/5 câu gần đây.”

Các bước thực hiện:

1. Gắn nhãn bài học: trình độ, kỹ năng, chủ đề, thời lượng.
2. Lưu hồ sơ và kết quả học theo `user_id`.
3. Tính điểm và xếp hạng bài học phù hợp.
4. Hiển thị gợi ý thật trên trang chủ, cho phép nhấn để học.
5. Cập nhật gợi ý sau khi người dùng hoàn thành hoặc làm sai.

**Lưu ý về tên gọi:** nếu chỉ dùng luật và trọng số do người phát triển thiết kế, hãy trình bày là *hệ gợi ý dựa trên luật/đặc trưng người học*. Không nên nói đã huấn luyện mô hình machine learning nếu chưa có dữ liệu và quá trình huấn luyện thực tế.

**Lỗi cần sửa:** trong [survey_service.dart](lib/services/survey_service.dart), điều kiện kiểm tra chuỗi chứa `5` đứng trước `15`, nên lựa chọn **15 phút** có thể bị nhận thành **5 phút**.

## 3. RAG: hiện chưa có luồng hoàn chỉnh

Ba màn hình sau hiện chỉ hiển thị nội dung mẫu:

- [Danh sách tài liệu](lib/features/documents/screens/document_list_screen.dart).
- [Tải tài liệu](lib/features/documents/screens/upload_document_screen.dart).
- [Hỏi đáp tài liệu](lib/features/documents/screens/document_qna_screen.dart).

[document_service.dart](lib/services/document_service.dart) hiện có thao tác lấy danh sách và tạo bản ghi tài liệu; chưa thấy trong repository một pipeline hoàn chỉnh để trích xuất văn bản, tạo embedding, truy xuất và trả lời dựa trên tài liệu.

Trong khi đó, [USER_GUIDE.md](USER_GUIDE.md) đang mô tả các khả năng này như đã hoàn thành. Cần cập nhật tài liệu hoặc hoàn thiện tính năng trước khi đưa vào báo cáo và demo. Không nên khẳng định câu trả lời “bám sát 100% nội dung gốc” nếu chưa có kết quả đánh giá chứng minh.

### RAG tối thiểu nên có

```text
Tài liệu PDF/text
      ↓
Trích xuất văn bản và chia đoạn
      ↓
Tạo embedding → lưu vector
      ↓
Người học đặt câu hỏi
      ↓
Tìm các đoạn liên quan thuộc tài liệu của người đó
      ↓
Gửi câu hỏi + đoạn tìm được cho Gemini
      ↓
Trả lời kèm nguồn hoặc thông báo không đủ thông tin
```

Phạm vi khả thi cho demo tốt nghiệp:

- Chỉ hỗ trợ **PDF có thể trích xuất chữ** và văn bản thuần ở bản đầu.
- Dùng Supabase Storage và pgvector nếu phù hợp với cấu hình thực tế.
- Mỗi câu trả lời hiển thị tên tài liệu và đoạn/trang nguồn nếu thu thập được.
- Khi tài liệu không chứa câu trả lời, hệ thống thông báo **không đủ thông tin**.
- Kiểm tra người dùng A không truy xuất được tài liệu của người dùng B.

Tài liệu cơ sở lý thuyết: [Lewis và cộng sự, Retrieval-Augmented Generation for Knowledge-Intensive NLP Tasks, 2020](https://arxiv.org/abs/2005.11401).

## 4. AI Learning Agent: cần làm rõ khác chatbot ở đâu

[GeminiAiTutorService](lib/features/ai_tutor/services/gemini_ai_tutor_service.dart) đã có lời nhắc hệ thống, lịch sử hội thoại và gọi Gemini. Đây là nền tảng tốt cho **AI Tutor**.

Trong phần mã đã kiểm tra, chưa thấy luồng thể hiện rõ agent có thể:

1. Đọc trạng thái học tập của người dùng.
2. Quyết định cần dùng công cụ nào.
3. Gọi công cụ và nhận kết quả.
4. Dùng kết quả để đề xuất hành động tiếp theo.
5. Cập nhật kế hoạch hoặc yêu cầu người học xác nhận trước khi cập nhật.

### Một agent vừa sức cho đồ án

Không cần xây dựng hệ thống đa agent phức tạp. Một Learning Agent với vài công cụ rõ ràng là đủ để trình bày:

| Công cụ | Agent dùng để |
|---|---|
| `getLearnerProfile` | Đọc mục tiêu, trình độ và thời gian học |
| `getLearningProgress` | Xem bài đã học, câu sai, thẻ cần ôn |
| `getRecommendations` | Lấy danh sách bài được gợi ý |
| `searchDocuments` | Tìm kiến thức trong tài liệu của người học |
| `createStudyPlan` | Đề xuất kế hoạch học dựa trên dữ liệu trên |

**Kịch bản demo:**

> Người học: “Hôm nay mình có 15 phút, nên học gì?”
>
> Agent đọc tiến độ → thấy có từ cần ôn và người học yếu quá khứ đơn → gọi bộ gợi ý → đề xuất một buổi học gồm ôn từ và một bài ngữ pháp → giải thích lý do.

Sau khi học xong, kết quả được lưu và lần gợi ý tiếp theo thay đổi. Đây là kịch bản kết nối trực tiếp **cá nhân hóa + recommendation + agent**; thêm câu hỏi từ tài liệu sẽ nối RAG vào cùng luồng.

## 5. Flashcard và SM-2: cần trình bày chính xác

Ứng dụng đã có cơ chế lên lịch ôn thẻ theo mức ghi nhớ. Tuy nhiên, ở [flashcard_progress_service.dart](lib/services/flashcard_progress_service.dart), lịch hiện dựa trên khoảng cố định **1, 3, 7 ngày**; nếu trả lời sai thì cho ôn lại ngay.

Cơ chế đó có thể gọi là **lặp lại ngắt quãng đơn giản**. Nó chưa thể hiện đầy đủ cách tính SM-2 dựa trên chất lượng trả lời và hệ số độ dễ. Tài liệu lịch sử của SuperMemo mô tả SM-2 có sử dụng *easiness factor*: [SuperMemo – History](https://www-beta.supermemo.com/en/articles/history).

Hai hướng lựa chọn:

- **Nhanh và trung thực:** giữ cơ chế hiện tại, mô tả trong giao diện và báo cáo là “lặp lại ngắt quãng dựa trên mức ghi nhớ”.
- **Muốn bảo vệ SM-2:** triển khai đầy đủ công thức, lưu các tham số cần thiết và viết kiểm thử cho trường hợp đúng/sai.

[sm2_algorithm_test.dart](test/unit/sm2_algorithm_test.dart) hiện chỉ có `expect(true, isTrue)`, nên chưa kiểm chứng thuật toán.

## 6. Dữ liệu người học và bảo mật cần ưu tiên

### Lưu theo tài khoản

Một phần khảo sát và tiến độ hiện lưu bằng `SharedPreferences`. Cách này phù hợp cho cache hoặc demo cục bộ, nhưng cần kiểm tra kỹ nếu dùng nhiều tài khoản trên cùng thiết bị hoặc đăng nhập trên thiết bị khác.

Để chứng minh cá nhân hóa, nên có tối thiểu:

- Hồ sơ học tập gắn với `user_id`.
- Lịch sử hoàn thành bài và kết quả làm bài.
- Trạng thái từ vựng cần ôn.
- Lịch sử hoặc kết quả đề xuất.
- Tài liệu và đoạn tài liệu gắn với chủ sở hữu.

### Khóa API Gemini

Trong [gemini_ai_tutor_service.dart](lib/features/ai_tutor/services/gemini_ai_tutor_service.dart) có giá trị dự phòng được mã hóa Base64 trong mã phía client. **Base64 không bảo vệ bí mật**: nếu đó là khóa thật, người khác có thể trích xuất và sử dụng.

Nên ưu tiên:

1. Kiểm tra khóa đó có còn hiệu lực không; nếu là khóa thật, **thu hồi và tạo khóa mới**.
2. Chuyển việc gọi Gemini sang backend/Edge Function.
3. Không đưa khóa bí mật vào ứng dụng Flutter.
4. Kiểm tra phân quyền Supabase và chính sách RLS cho dữ liệu người dùng.

Chưa kiểm tra được cấu hình thực tế của Supabase nên chưa thể kết luận các bảng đã có RLS đúng hay chưa.

## 7. Những điểm cần sửa trước khi viết “đã hoàn thành”

- [AI assessment](lib/features/placement_test/screens/ai_assessment_screen.dart) có đoạn mô phỏng chờ hai giây và hiển thị kết quả cố định. Nếu màn này được sử dụng trong demo, không nên mô tả là AI đã phân tích thật.
- Trang chủ có tên “Lộ trình học AI đề xuất” nhưng các thẻ hiện là nội dung cố định.
- Tài liệu hướng dẫn mô tả RAG như đã hoàn thiện, trong khi các màn trong repository vẫn là placeholder.
- Test SM-2 chưa kiểm tra thuật toán thực tế.

Nên lập bảng theo ba trạng thái: **đã chạy thật / mô phỏng / dự kiến phát triển**. Báo cáo và video demo chỉ nên khẳng định những gì có thể chạy và kiểm chứng.

## 8. Thứ tự làm để kịp hoàn thành

Tập trung vào một luồng xuyên suốt thay vì tiếp tục mở rộng quá nhiều màn hình:

1. **Chốt phạm vi và dữ liệu thật:** khảo sát → hồ sơ học viên → lưu kết quả theo tài khoản.
2. **Hoàn thiện Recommendation:** chọn bài theo trình độ, mục tiêu, kết quả gần đây; có lý do đề xuất.
3. **Hoàn thiện RAG cơ bản:** tải một PDF → hỏi đáp → chỉ ra đoạn nguồn.
4. **Nâng AI Tutor thành Learning Agent:** cho agent đọc tiến độ, lấy đề xuất và tra cứu tài liệu qua các công cụ có kiểm soát.
5. **Kiểm thử và đánh giá:** kiểm thử luồng chính, bảo mật dữ liệu, đo chất lượng recommendation và RAG.
6. **Viết báo cáo theo những gì đã triển khai**, kèm phần hạn chế và hướng phát triển.

Nếu thời gian rất ngắn, bản tối thiểu nên có **mỗi phần một chức năng chạy thật**, thay vì nhiều màn hình nhưng các phần AI chỉ là mô phỏng.

## 9. Cách đánh giá để báo cáo có giá trị

Không cần tự nghĩ ra các con số đẹp; cần thiết kế phép đo rồi báo cáo đúng kết quả thực tế.

| Thành phần | Cách đánh giá đề xuất |
|---|---|
| Recommendation | Chuẩn bị hồ sơ người học và các bài phù hợp do người đánh giá xác định; so sánh danh sách gợi ý với danh sách đó bằng Precision@K/Recall@K hoặc đánh giá mức phù hợp |
| RAG | Chuẩn bị bộ tài liệu và câu hỏi có đáp án/nguồn; đo tỷ lệ tìm được đoạn đúng, trả lời có căn cứ, trích nguồn đúng và từ chối khi tài liệu không có đáp án |
| Agent | Xây dựng kịch bản như “lên kế hoạch 15 phút”; đo tỷ lệ hoàn thành, gọi đúng công cụ và đưa gợi ý phù hợp dữ liệu |
| Ứng dụng | Kiểm tra đăng nhập, luồng học, lưu tiến độ, tải tài liệu, phân quyền, lỗi mạng và trải nghiệm trên thiết bị |

Với Recommendation, nên so sánh ít nhất hai phương án:

- **Baseline:** đề xuất bài theo thứ tự cố định hoặc bài chưa học.
- **Phương án đề xuất:** xếp hạng theo hồ sơ và kết quả học tập.

Các chỉ số xếp hạng như Precision, Recall và NDCG thường được dùng trong đánh giá offline, nhưng cần chọn chỉ số phù hợp với dữ liệu và cách xác định “bài phù hợp”; xem [khảo sát về đánh giá hệ gợi ý offline](https://onlinelibrary.wiley.com/doi/full/10.1002/aaai.12051).

Nếu có người dùng thử, có thể bổ sung khảo sát mức dễ dùng và phù hợp. Cần ghi rõ số người tham gia, thời gian thử, cách chọn mẫu và giới hạn; **không suy ra hiệu quả học tập dài hạn từ một buổi demo ngắn**.

## 10. Gợi ý bố cục báo cáo tốt nghiệp

1. **Tổng quan đề tài:** bài toán, mục tiêu, đối tượng và phạm vi.
2. **Cơ sở lý thuyết:** cá nhân hóa học tập, recommendation, RAG, LLM/agent, lặp lại ngắt quãng.
3. **Phân tích và thiết kế:** yêu cầu, use case, kiến trúc, luồng dữ liệu, cơ sở dữ liệu, phân quyền.
4. **Phương pháp và triển khai:** thuật toán gợi ý, pipeline RAG, công cụ agent, tích hợp Flutter/Supabase.
5. **Thực nghiệm và đánh giá:** dữ liệu, baseline, kịch bản kiểm thử, chỉ số, kết quả và ví dụ lỗi.
6. **Kết luận và hướng phát triển:** phần đã hoàn thành, hạn chế, đề xuất tiếp theo.

Nên dành phần lớn nội dung kỹ thuật cho **Recommendation + RAG + Agent**, vì đây là ba ý nằm ngay trong tên đề tài; ảnh giao diện hỗ trợ giải thích luồng, không thay thế phần mô tả phương pháp và kết quả.

Nếu hội đồng yêu cầu **“AI Recommendation” phải là mô hình học máy**, nên xác nhận sớm với giảng viên hướng dẫn: phương án dựa trên luật có thể làm tốt phần cá nhân hóa, nhưng không nên nhận là mô hình ML đã huấn luyện.
