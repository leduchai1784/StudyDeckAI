> Historical source note. Read the [consolidated report](../../../UX_WALKTHROUGH_REPORT_20261229.md) for final conclusions. This copy is redacted; original screenshots/checkpoints may remain local.

# Review theo luồng màn lớn — StudyDeck AI, 29/12/2026

## Phạm vi và cách đọc

Bản native được kiểm tra: main e9d55a2 trên Pixel 7 Pro. Đây là walkthrough có ảnh và cây giao diện ở từng bước, không thay cho kiểm tra mọi bài/dataset/máy thật. Owner cho phép dùng tài khoản hiện tại và tạo lịch sử thử; các lượt điểm dưới đây là **dữ liệu thao tác kiểm thử**, không đánh giá năng lực owner. AI thật giới hạn tối đa 2 câu hỏi ngắn theo lựa chọn của owner.

Không sửa code, không đổi Cloud/schema/quyền, không xóa lịch sử thử. File và ảnh ở scratch đều là artifact riêng, không đưa vào Git. Tiền tố ảnh/XML: `walkthrough-20261229-`.

## Nhật ký đã xác minh

### 1. Trang chủ

- Từ tab Cá nhân chuyển Home: hiển thị bộ A1 đang học, nút Học tiếp, thẻ đến hạn và bài kiểm tra đang làm.
- Trong phiên đang được giữ từ trước, bấm Học tiếp, thẻ đến hạn và tiếp tục bài kiểm tra đều chưa chuyển màn; chuyển tab Học tập vẫn hoạt động. Cần tái kiểm tra sau cold launch để không kết luận nhầm từ một phiên giữ lâu.
- Ảnh: home, home-resume-loaded, home-due, home-entrycheck.

### 2. Học tập — Từ vựng CEFR

- Học tập → CEFR → A1 → lật thẻ Water → Đổi chế độ → Luyện từ → đủ 5 câu → phản hồi → kết quả → Về bộ thẻ → danh sách CEFR.
- Lượt 5 câu đi hết trên app, hiện 5/5 và xác nhận lưu điểm lượt đầu trên thiết bị; ghi rõ không phải đánh giá CEFR. Đây là điểm của thao tác thử.
- Về lại đúng thẻ 6/40. Tiến độ đã học vẫn 5/40; quiz và số từ đã học được tách riêng, không tự tăng chỉ vì đã xem đáp án.
- Điểm tốt: Kiểm tra chỉ bật sau lựa chọn; phản hồi và Tiếp tục có cùng vị trí; tổng kết có đường về rõ.
- Ảnh: cefr-a1-loaded, cefr-modes, cefr-q1-check, cefr-result, cefr-return, cefr-back.

### 3. Học tập — Ngữ pháp

- Học tập → Ngữ pháp → Từ loại → Word Forms → Lý thuyết/Bài tập → thử lại quyền chấm.
- Word Forms báo chưa xác minh chấm, khóa đáp án; retry chưa khắc phục. Đây là BLOCKED cho bài cụ thể, không phải mọi bài Grammar.
- Chuyển Nouns: lý thuyết → bài tập → chọn câu → sang câu → chọn mục. Mục đầu yêu cầu 49 câu trước khi xem lời giải. Đã đi hết 49 câu bằng một batch thao tác chọn mẫu, dừng trước nút nộp rồi nộp từ giao diện.
- Máy chủ trả 12/49 cho lựa chọn mẫu; mở được câu sai và lời giải. Đây không phải điểm năng lực người dùng.
- Mở lại còn 49 lựa chọn và vị trí câu đã xem, nhưng khôi phục điểm ban đầu hiện Thử lại ở lần đầu: cần đối chiếu tiếp với lịch sử/retry.
- Lỗi nhìn thấy: nhãn đáp án lặp A. A., B. B.; tiêu đề/quy mô bài rất dài; phản hồi bị dồn tới sau gần 50 câu.
- Ảnh: grammar-exercise, grammar-retry-loaded, grammar-nouns-loaded, grammar-before-submit, grammar-result, grammar-review-wrong, grammar-reopen-exercise.

### 4. Học tập — Từ vựng IELTS

- IELTS → Education & Learning → lật thẻ absent → cài đặt → đóng → quay lại danh mục.
- Thẻ, định nghĩa hai ngôn ngữ, ví dụ và đường quay lại hoạt động; cài đặt phân biệt nguồn bản đọc với giọng thiết bị.
- Đây là walkthrough vào bài/cài đặt, chưa đi hết 20 thẻ hoặc mọi chế độ IELTS. Không dùng kết quả CEFR để tự nhận đã hoàn tất toàn bộ IELTS.
- Ảnh: ielts-topic-loaded, ielts-flip, ielts-settings, ielts-back.

### 5. Học tập — Listening

- Listening → Cambridge 15 → Test 1 → Part 1 → phát audio → Part tiếp theo → Part 2 → chọn Part 4 → Về danh sách đề → danh sách sách → Học tập.
- Luồng này gắn nhãn Chỉ xem, không có nộp/chấm; vì vậy không tính hoàn tất một bài chấm Listening.
- Player chuyển sang Tạm dừng và hiển thị thời lượng; chưa xác nhận chất lượng nghe thực tế hay việc phát liên tục vì công cụ không thu được system audio.
- Footer Part tiếp theo/Về danh sách đề rõ; điều này khác với màn ListeningFullExam trong source chưa đi vào từ nhánh này. Không gán nhận xét về nút nộp của màn đó cho toàn bộ Listening native.
- Ảnh: listening-open, listening-book, listening-test-loaded, listening-play, listening-next-part, listening-part4, listening-list-return.

### 6. Học tập — Reading

- Reading → Cambridge 15 → Test 4 → Làm đề 40 câu → Câu hỏi → nhập water ở câu 1 → đóng bàn phím → Back → mở lại.
- **Tái hiện native mất đáp án:** 1/40 trở thành 0/40, không xác nhận rời bài. Lượt bị thoát chưa nộp có thể để lại lượt bắt đầu trên server; không xóa.
- Nhập lại một đáp án mẫu → Nộp đề → xác nhận còn 39 câu trống → máy chủ trả 1 đúng, 39 bỏ trống → tổng kết → lọc Cần ôn → câu 2 → Xem đoạn bài đọc → Back về câu → tổng kết → danh sách.
- Tổng kết phân biệt sai và bỏ trống, ghi nguồn điểm máy chủ, không quy đổi IELTS, báo đã lưu trên thiết bị. Đây là test nộp thiếu có chủ đích, không phải bài thi năng lực.
- Điểm cần sửa: bảo vệ thoát bài; phân biệt rõ chuyển phần với Nộp toàn đề. Phần ôn lại có trạng thái câu và đường về đúng.
- Ảnh: reading-answer, reading-exit-unsaved, reading-reopen, reading-submit-dialog, reading-result, reading-review-filter, reading-review-detail, reading-review-passage, reading-summary-return.

### 7. Học tập — Writing

- Writing Lab → Luyện Viết IELTS → chọn Task 2 → nhập đoạn ghi rõ UX review test → Back → Viết tiếp → Nộp bài.
- Native đã xác nhận có cảnh báo rời bài và giữ văn bản khi hủy thoát. Với 59 từ, màn tự xem lại ghi còn thiếu 191 từ; không bịa điểm/nhận xét AI; chưa cho xác nhận hoàn thành.
- Đã đi tới 253 từ kiểm thử → Xem lại → Xác nhận hoàn thành → toast xác nhận lưu cục bộ → Back có xác nhận → về danh sách thấy Đã xác nhận trên thiết bị và Có bản nháp trong phiên.
- Đây là văn bản kiểm thử có chủ đích, không phải bài viết học thuật/điểm năng lực. Nhập qua ADB dài một lượt bị thiếu ký tự nên đã chia nhỏ input; không quy kết hiện tượng đó là lỗi gõ tay của app.
- Điểm tốt: footer nằm trên bàn phím, hủy thoát không mất chữ, tiêu chí đủ từ rõ. Điểm cần tinh chỉnh: sau xác nhận hoàn thành vẫn về editor, nút Nộp bài lại xuất hiện và đồng hồ tiếp tục; tín hiệu kết thúc chủ yếu là toast và badge ở danh sách.
- Ảnh: writing-leave-dialog, writing-submit-sheet, writing-final-review, writing-confirm-loaded, writing-return-catalog.

### 8. Học tập — Dịch Việt–Anh

- Writing Lab → Luyện Dịch → Bước 1 → Hiện tại đơn → nhập I study English every day → gửi → phản hồi khớp mẫu → Câu sau → về danh sách chủ đề/bước.
- Tiến độ 1/25 được lưu và xuất hiện lại ở chủ đề; bước 1 tăng 1/200. App ghi đúng là khớp bản dịch tham khảo, không tự nhận là AI chấm chất lượng.
- Đã đi trọn một đơn vị câu, không phải toàn bộ 25 câu/51 chủ đề.
- Ảnh: translation-topic, translation-answer, translation-feedback, translation-topics-return, translation-steps-return.

### 9. Học tập — Speaking

- Speaking → Part 1 cơ bản → Where you live now → trả lời câu 1 bằng văn bản thử → xác nhận → câu 2.
- Owner cấp riêng phép ghi tối đa 3 giây, không gửi AI. Chọn Only this time trong quyền Android. Đã thử rất ngắn, bản ghi cuối hiển thị 1 giây, phát lại tới 00:01/00:01 và 100%. Không thu thêm, không gửi audio sang nhà cung cấp.
- Xác nhận câu 2 có audio, 8 câu còn lại dùng văn bản thử ngắn, không coi là câu trả lời năng lực. Tổng kết 10/10; 1 audio + 9 văn bản, lưu tiến độ trên thiết bị. Quay lại danh sách thấy 10/10, xem lại câu 2 và Back về tổng kết được.
- Có ghi rõ văn bản/audio chỉ giữ trong phiên, không chấm IELTS, không đồng bộ tài khoản. Không khẳng định chất lượng âm thanh bằng tai vì không có công cụ nghe system audio.
- Part 2–3: đã vào một Cue Card, xem đủ ý và bấm chuẩn bị; đồng hồ 00:57 → 00:52. Đã thoát khi chưa trả lời; chưa hoàn tất toàn bộ 7 câu/Part 3 của nhánh này.
- Điểm cần sửa: nút phát lại trong player là InkWell 32×32 dp, không có nhãn ngữ nghĩa play/pause; cây trợ năng không hiện tên nút. Nhỏ hơn chuẩn chung 48 dp của app.
- Ảnh: speaking-practice, speaking-text-answer, speaking-mic-permission, speaking-record-one-second, speaking-play-record, speaking-summary, speaking-summary-review, speaking-topics-return, speaking-cue-prep-tick.

### 10. Học tập — Chép chính tả

- Danh sách 220 bài → At the station (1 câu) → phát TTS → nhập câu thử → kiểm tra → phản hồi khác biệt → Hoàn thành → xác nhận xem kết quả → tổng kết → Về danh sách.
- Câu thử cố ý không dùng làm đánh giá năng lực. App trả 40% từ khớp, 0 câu khớp toàn bộ; tổng kết phân biệt rõ, giữ kết quả lần kiểm tra đầu và có ôn lại câu cần luyện.
- Trở về danh sách thấy 1/1 câu đã kiểm tra; chỉ số hoàn tất không bị trình bày là điểm đúng.
- Hit target Câu 1 cao 28 dp, Nghe lại trong feedback cao khoảng 18 dp ở mật độ 560, cần vùng chạm lớn hơn.
- Ảnh: dictation-one-loaded, dictation-type, dictation-check, dictation-finish, dictation-result, dictation-back-list.

### 11. Học tập — IPA

- Vào /b/–/p/ đang có lượt 0/10 → phát mẫu lưu sẵn → lỗi phát → retry vẫn lỗi → chọn giọng Mỹ (US) thiết bị → nghe được theo trạng thái UI, chọn đáp án, chuyển câu.
- Đây là phục hồi do người dùng chọn, không phải app âm thầm thay nguồn. Chất lượng âm học chưa được nghe/đánh giá.
- Đang kiểm tra hết lượt 10 câu và tổng kết bằng lựa chọn thao tác thử; sẽ không dùng tỷ lệ đúng làm đánh giá nghe của owner. Cần khôi phục lựa chọn nguồn mẫu lưu sẵn sau khi test.
- Ảnh: ipa-pair, ipa-play, ipa-retry, ipa-voices, ipa-us-play, ipa-us-answer.

## Phát hiện xuyên màn đã xác minh

- Khi ô tìm kiếm Học tập đã nhận focus trước đó, quay lại từ một số nhánh tự mở bàn phím; KEYBOARD true ở reading-learning-back. Nội dung nửa dưới bị che và người dùng phải đóng bàn phím trước khi chọn kỹ năng khác. Cần giải phóng focus khi mở nhánh và tránh tự khôi phục bàn phím ngoài ý định.
- Nhãn Tìm học liệu hiện là bộ lọc module; hạn chế phạm vi phải nói rõ. Phát hiện từ lượt review trước vẫn áp dụng.
- Các phần chưa hoàn tất sẽ được bổ sung theo quan sát thực tế, không mặc định PASS vì có widget/test.

## Bổ sung sau tiếp tục — 29/12/2026

- Đã đối chiếu ảnh/XML còn thiếu từ lượt trước: IPA /b/–/p/ đã tới tổng kết 5/10, có danh sách câu cần luyện và nút về cặp âm. Đây là lựa chọn thao tác thử, không phải đánh giá nghe. Nguồn mẫu đã được trả lại theo bàn giao; không phát/ghi thêm ở lượt tiếp tục.
- AI Tutor: artifact ai-response-loaded xác nhận câu hỏi a/an đã nhận trả lời tiếng Việt, có ví dụ a pen/an egg và câu hỏi luyện tiếp. Đây là phản hồi AI quan sát được, không phải xác minh toàn bộ chất lượng sư phạm/RAG. Không gọi AI thêm; tổng theo bàn giao vẫn 1/2 câu được cho phép. Nút Hội thoại mới mở xác nhận xóa toàn bộ lịch sử; lượt trước đã hủy, không xóa.
- Artifact ai-roadmap-task-timeout thực tế hiển thị bộ Ôn đến hạn 35 thẻ, không phải lỗi timeout. Tên artifact không được dùng làm kết luận sản phẩm. Lộ trình ghi Theo quy tắc, RAG chưa khả dụng, Recommendation chưa xếp hạng cá nhân.
- Kiểm tra lại Home sau force-stop/mở app: sau khởi tạo về Welcome; Bắt đầu ngay dùng phiên giữ sẵn để vào Home. Ảnh resume-cold được chụp quá sớm còn là khung Home cũ; resume-home-continue mới ghi nhận Welcome ổn định. Không tính cú chạm trên khung cũ là kiểm tra nút Home.
- Từ Home ổn định: Học tiếp → tải → Bộ A1, đúng 5/40 đã học và thẻ 6/40. Ôn đến hạn → tải qua vài lần quan sát → bộ 35 thẻ. Tiếp tục bài kiểm tra → câu 1/12, chưa chọn đáp án, Tiếp tục bị khóa đúng. Back về Home. Ba đường này hoạt động trong lần tái kiểm tra; nhận định phiên cũ chưa chuyển màn được hạ thành hiện tượng chưa tái hiện sau restart, không phải lỗi đã xác nhận.
- Artifact mới: resume-start, resume-continue-loaded, resume-due-settled, resume-entry, resume-finish-home. Giữ ứng dụng ở Home, không nộp thêm bài, không thay code/Cloud/quyền, không xóa dữ liệu. CSV bị xóa và SRT chưa tracked có sẵn vẫn nguyên trạng.

## Ưu tiên bàn giao

1. Reading mất câu trả lời khi Back: tái hiện native, cần bảo vệ thoát hoặc draft theo phạm vi được duyệt.
2. Word Forms chưa xác minh quyền chấm sau retry; Nouns phục hồi điểm còn cần kiểm tra thêm. Không gộp mọi Grammar thành lỗi.
3. Vùng chạm/nhãn trợ năng ở Speaking player và Dictation; nhãn đáp án Grammar lặp; bàn phím tự xuất hiện khi quay lại Learning.
4. Writing cần trạng thái kết thúc rõ sau xác nhận cục bộ. IPA mẫu lưu sẵn lỗi trong cặp đã thử; TTS chỉ xác minh trạng thái UI, chưa xác minh âm học.

Walkthrough này PARTIAL theo phạm vi mẫu: chưa mọi bài/mọi máy, chưa hoàn tất Cue Card/Part 3, chưa kiểm thử đầy đủ Profile/settings và chưa cấp acceptance cho phase. Không tự chuyển sang sửa app từ yêu cầu tiếp tục kiểm tra.

## Lượt tiếp tục theo xác nhận owner — chỉ chạy thử/review trải nghiệm

Owner làm rõ không sửa code. Lượt điều tra source trước đó chưa tạo thay đổi tracked nào. Tiếp tục native trên APK hiện tại, chỉ điều hướng và đọc kết quả có sẵn; không gửi thêm AI, không thu âm, không nộp bài, không đổi hồ sơ/cài đặt, không xóa lịch sử.

### 12. Cá nhân — tiến độ

- Cá nhân → Tiến độ học tập → cuộn qua Từ vựng, 4 kỹ năng, Bài bổ trợ → Back về Cá nhân.
- Ghi nhận CEFR 5/514 thẻ, Reading 1 bài đã nộp/chưa xác định tổng, Speaking 10/576 câu Forecast xác nhận, Writing 1/7 đề Task 2 xác nhận; Listening chưa theo dõi tổng. Grammar 0/31 bài hoàn thành; không đồng nhất việc nộp một mục Nouns 49 câu với hoàn tất toàn bài Grammar.
- Dictation có 1 bài đã kiểm đủ câu, IPA 2/43 cặp hoàn thành, Dịch 1 câu. Đây là số liệu hiện trên thiết bị, bao gồm lịch sử có sẵn; không quy toàn bộ thành dữ liệu mới của lượt test hôm nay.
- Nhãn làm rõ trạng thái và mẫu số chưa xác định. Màn cần chờ tải qua nhiều lần quan sát, nhưng đã ra dữ liệu; chưa đo latency chuẩn và không kết luận treo.
- Ảnh/XML: review-profile-loaded, review-progress-settled, review-progress-bottom, review-progress-library, review-progress-back.

### 13. Cá nhân — lịch sử và lịch học

- Lịch sử bài làm → Theo ngày: IPA 5/10, Dictation 0/1 câu khớp toàn bộ và 40% từ khớp, các xác nhận Speaking đều xuất hiện.
- Điểm cần cải thiện: nhiều dòng Speaking cùng phút, cùng nhãn Đã xác nhận hoàn thành; không có tên chủ đề/số câu ngay trên dòng nên khó phân biệt 10 xác nhận. Chạm một dòng IPA không mở chi tiết trong lần thử; không coi đây là lỗi nút vì chưa xác định nó được thiết kế tương tác.
- Theo kỹ năng: CEFR 5/5, Reading 40 câu 1/40 (1 trả lời, 39 bỏ trống), Grammar 12/49; tách rõ kho điểm Reading chung chưa khả dụng với receipt đề 40 câu trên máy. Speaking/Writing chưa có điểm, không biến xác nhận hoàn thành thành điểm kỹ năng.
- Mở sheet lịch sử CEFR hiển thị đúng 1 lượt 5/5; sheet Dictation hiển thị đúng lượt kiểm và 40%. Artifact review-reading-history thực tế là sheet Dictation; tên file không chứng minh đã mở chi tiết Reading.
- Xem lịch học → tháng 12/2026 → Danh sách ngày học: 3 ngày có sẵn (16,19,29/12), có giải thích phạm vi thiết bị/chưa có thống kê bài hoặc điểm từng ngày. Back trở lại Cá nhân.
- Ảnh/XML: review-history, review-history-ipa, review-history-skills, review-cefr-history, review-reading-history (Dictation), review-calendar, review-calendar-list, review-calendar-return.

### 14. Cá nhân — bộ thẻ, cài đặt và trợ giúp

- Bộ thẻ cá nhân → Bộ từ mặc định 0 thẻ → Thêm từ đầu tiên → biểu mẫu → Back; không nhập/lưu từ hoặc tạo/xóa deck. Trạng thái rỗng có CTA rõ; Back về đúng tầng. Danh sách vẫn 1 bộ/0 từ sau thoát biểu mẫu.
- Cài đặt → Âm thanh học tập: có lựa chọn UK/US, tốc độ, tự đọc, nguồn StudyDeck/thiết bị và giải thích nguồn. Chỉ xem; không phát thử/đổi tùy chọn. Không xác minh chất lượng âm thanh.
- Trợ giúp → mở giải thích Tiến độ và lịch sử được lưu ở đâu: nêu bản lưu theo tài khoản trên thiết bị, không hứa đồng bộ mọi dữ liệu. Điều khoản mở sheet đọc được; dùng Back để đóng, không xác nhận pháp lý hoặc gửi góp ý.
- Không thao tác đăng xuất, nhắc nhở, quyền hệ thống hoặc sửa thông tin tài khoản.
- Ảnh/XML: review-personal-decks, review-empty-deck, review-add-word-form, review-add-word-cancel, review-settings, review-audio-settings, review-help-storage, review-terms, review-terms-dismiss.

### 15. AI — Gợi ý bài học theo quy tắc

- Lần đầu chạm giữa thẻ Gợi ý bài học thấy AI Tutor; Back về Home. Chưa rõ trạng thái điều hướng ở thời điểm đó. Sau khi quay lại từ Profile và từ Learning, mở bằng mũi tên và thử lại đúng tọa độ giữa thẻ đều vào đúng màn Gợi ý bài học. Không tái hiện ổn định nên chỉ ghi hiện tượng cần theo dõi, không kết luận route bị hỏng.
- Gợi ý bài học → Tìm bài gợi ý → hiện Ưu tiên học tiếp hoặc ôn đến hạn/Về Trang chủ. Không có xếp hạng AI, nhãn dùng quy tắc rõ; không phát sinh câu hỏi AI mới do thao tác này.
- Tự chọn học liệu chuyển đúng tab Học tập; mở lại Gợi ý và Back về đúng tab AI.
- Ảnh/XML: review-recommendation (hiện tượng đầu), review-rec-second, review-rec-find, review-rec-catalog, review-rec-center-repeat, review-rec-return.

Lượt review kết thúc ở Home (review-finish-home). Không có sửa ứng dụng, build, checkpoint Git hay Cloud administration. git status vẫn chỉ CSV bị xóa và SRT untracked có sẵn. Báo cáo vẫn PARTIAL: chưa đủ mọi bài, TalkBack, màn chữ lớn/native dark, full Profile edit hoặc đồng bộ nhiều thiết bị. Các vấn đề Reading/Grammar/vùng chạm/bàn phím từ lượt trước được giữ nguyên, chưa sửa.

### Bổ sung lượt đi hết màn — đầu vào và CEFR
Đã hoàn tất12câu mẫu/3đúng, không coi là năng lực. Kết quả local, không quy band. Mở bài đề xuấtCEFR A1 giữ5/40card6. Tất cả7modepicker đã mở: flip/quiz(cũ)/typing đúng/cloze đúng/listening lỗiStudyDeck và đổiTTSUS phục hồi/Phát âm mở khôngthuAI/mixed chuyểnlisten->cloze. SourceStudyDeck+flip+card6đãtrảlại. Phát hiện mới: sauBack từCEFR vềkếtquả đầu vào, Xemlộtrình2lần+VềHome+Back khôngđi; ảnhall-entry-home-action. Force-stop/reopen giữstorage đểtiếptục review; không sửa code. Font1.3/darkmain4tabđãthửvàtrả1.0/light. Hồsơchỉfocus/cancel; goal30draftcancelgiữ15; logoutconfirmcancel,privacyđọc. ReminderđangoffchỉswitchkhôngrowonTap, khôngbậtquyền.

P1 native mới: Home->kếtquảđầuvào->Xemlộtrình->Họcliệu->TừvựngCEFR hiệnredscreen Flutter navigator.dart4096 !keyReservation.contains(key). Artifacts all-library-cefr-loaded.png,all-library-tab. Không coi XMLtrốnglàloading; ảnhđãxácnhậnassert. Restartđểtiếptụccácmànkhác, khôngfix. Roadmapprogress Speaking/Writing chưa theo dõi khácProfileprogress ghi10/576+1/7, phạmvi cầnlàmrõ.

### Phạm vi giao diện hiện tại và lỗi điều hướng mới

- Hồ sơ: sửa hồ sơ focus tên/ngày sinh rồi hủy; đổi mục tiêu trong draft từ15->30 rồihủygiữ15. Không lưu thôngtincánhân/avatar.
- Settings: chọn Dark, đi4tab; font_scale Android1.0->1.3, ảnhHome/Learning/AI đãthu, không thấy redscreen. Nhãnbottomtab1.3sátnhau; chưa nghiệmthuTalkBack. Đãkhôiphụcfont1.0vàLight. LogoutconfirmHủygiữsession; Policies/Privacy mởđóngđược, quảnlýdata/xóatàikhoảnchưa hỗtrợ.
- ReminderOff: chạmnhãnkhôngmởmàn, source_ reminderRows chỉcóswitchởtrạngtháinày; chưabậtquyền/lênlịchnhắc.
- Entrycheck12câuchọnmẫuA:3/12, chiatiểunhóm1/4vocab1/4grammar0/2reading1/2listening. Câu12playerđãchuyểntiếnđộ100%, chỉUIkhôngngheâmhọc. MởA1đềxuấtgiữthẻ6/40.
- P1: saukhiBacktừA1vềresult, cácnútXemlộtrình/VềHomevàBackkhôngthoát. Force-stop/reopenbảo toàn3/12; khi mởresultfreshXemlộtrìnhđiđược. Artifactsall-entry-return-result,all-roadmap-retry,all-entry-home-action,all-entry-reopen-result,all-roadmap-fresh.
- P1: từfreshresult->Lộtrình&Họcliệu->Họcliệu->TừvựngCEFR redscreen Navigatorassert4096 !keyReservation.contains(key). Sourcekhôngsửa; ảnhall-library-cefr-loaded làbằngchứng, khônggọilàloading.
- Lộtrình: đãcuộntoànbộgợiý/tiếnđộ/lịchsửmodule/SRS, tabHọcliệu hiệnmodule. ProfileprogresscóSpeaking10/576+Writing1/7, roadmaphistorylạichưacódữliệu; cầnlàmrõphạmvi. Không kếtluậnservermấtdữliệu. BịredscreenkhôngthểduyệttiếpdetailCEFRtừnhánhnày.
- CEFR7modes: flip/quiz(cũ), typingđúngwater,clozeđúngwater,listeningnhậptestxsai; StudyDeckaudiofailedgiữcheckdisabled, chọnTTSUS+phátlạimởkhóavàphản hồiWater. PhátâmAI chỉmở, khôngthu/khôngchấmdoquyềnquota. Mixedlisten->cloze,gợiýhiệnnghĩa. ĐãtrảsourceStudyDeck/flip/card6, không tự tăngtừđãhọc5/40.
- Archivedscreens: Speakingstarter/roulette/shadowing, Readingoriginal6/40/15 vàListeningoriginalđượcgiữsauarchivedFixturetham sốmặcđịnhrỗng; khôngcóentrytronglearnercataloghiệntại. Documentupload/QnA placeholderkhôngcóentrytừLearningoverview9modules. Khôngbậtfixture/chỉnhsourceđểépcoverage.

## Dừng theo owner — lưu tiến trình khi còn 15%

Dừng ở Translation → Bước 3: Ghép đoạn (15 chủ đề). **Chưa hoàn tất toàn bộ màn.** Bàn giao đầy đủ: walkthrough-20261229-CHECKPOINT.md cùng thư mục.

Đã thêm: hồ sơ/mục tiêu cancel; theme dark/font130% rồi khôi phục; logout dialog cancel/policies/privacy; entry12câu/result3/12; CEFR cả7mode (AIpronunciation chỉ mở); roadmap tổng quan/library tới lỗi; SpeakingPart2–3 đủ7/7+review/selfreview/readback; WritingTask1preview/search; TranslationStep2 sai cóphản hồi vàStep3list.

Lỗi mới: P1kẹtresult sauBack từbàiđềxuất; P1Navigatorredscreen ởroadmapLibraryCEFR; P2Speakingbadge khôngrefresh cho tới khi mở lại. Chi tiết vàảnh trong CHECKPOINT.

Không sửa tracked code, không AI/mic thêm, không backgroundjobs. Font1.0/Light/sourceStudyDeck đãtrảlại. Sessiongiữnguyên. Main e9d55a2, Gitstatus chỉCSVdeletion+SRTcósẵn. KhôngGitcheckpoint vìchỉscratch/ignoredstate.

### Tiếp tục sau checkpoint theo owner
Tab trạngthái Herdrđãđọc5hlimit35%rồi31%, khôngtựsuyđoántoken. TranslationStep3 mởđoạn dài/hint/jump35cuốicóTổngkếtkhóa vìchưađủ; Step4mở25câudạngnângcao; Step5Environmentđiđủ12đoạnbằngUXreviewtestresponse, summary12/12answeredvà0/12khớpmẫu, nhãnđốichiếukhôngđiểm, finishvềlist0/12đúng. GrammarNounsreopen49choices,Retrykhôiphục12/49vàlờigiải; allquestionssheet/sectionoverviewđãmở. NângcaoTensesmục1/10lýthuyếttrống,20câukhóachấmsau1retry. Deckcreateformkeyboarddraftcancelgiữ1deck0word; Favoritesemptyvàthưviệnlink; HelpQuizHistoryemptyđúngscopekhácCEFRhistory. AIpromptssheetchọnngữphápđiềnnháp(khôngautosend),đãxóariêngnhápvàverifyempty/senddisabled; đóngsheetkhôiphụcfocuskeyboard. Headerhistorytrongchatlàsheet; centerhistorylàmànriêng,ResumeconversationvàBackđúng. KhôngAI/micthêm,khôngxóahistory. Artifactprefixcontinue- vàtranslation-full-a/b/c.

## CHECKPOINT MỚI NHẤT — 12% hạn mức 5 giờ

Đã dừng sau khi đọc live Herdr: **5h limit:12%left**. Xem **walkthrough-20261229-CHECKPOINT-LATEST.md** (thay trạng thái Step3 trong checkpoint cũ).

Màn hiện tại AI→Lịch sử hội thoại riêng; ảnh continue-ai-history-resume-back. TranslationStep3/4đãmở, Step5Environmentđủ12đoạn/summary12answered0khớp; GrammarRetrykhôiphục12/49; advancedTenseslýthuyếttrống/chấmblocked; createDeckdraftcancel/favoritesempty/Quizhistoryempty; AIpromptsselectdraftkhôngautosend/đãclear/standalonehistoryresumebackđúng. KhôngAI/mic/codetracked/Cloudmới; khôngcònbackgroundjobs. Native slotreleased.

CònIELTSquiz,ListeningPart3/search,Readingnhánhphụ,Dictation/IPAfilters/settings; decklearningquizchưacódữliệu; login/notificationquyềnbịgiữ. KhôngclaimallDONE.

# Tiếp tục walkthrough Android — kết quả mới

Phạm vi owner: tiếp tục review trải nghiệm, không sửa app. Main e9d55a2, emulator-5554. Native Windows Computer Use vẫn lỗi pipe; dùng ADB/script walkthrough hiện có. Mỗi artifact `walkthrough-20261229-resume2-*` có PNG/XML. Không chạy build/test suite trong lượt này.

| Nhánh | Kết quả native | Giới hạn |
|---|---|---|
| IELTS | Tải19chủđề; Education20từ; picker7mode; Quiz20câu, mẫu câu1 chọn đúng/nộp cófeedback/Back về thẻ và catalog | PARTIAL: chưa full20 hoặc mọi mode trên IELTS |
| Listening search | zzzzux raempty; Xóa từ khóa trảcatalog | Back từ bài về catalog tự mở lại keyboard, lặp hiện tượng focus |
| Listening Part3 | Cam15Test1 BirthOrder, câu21dropdownA–H, chọnA tăng1/10và1/40; settings0.75/1/1.25/1.5x | Nhãn Chỉ xem nhưng cho chọn, vấn đề rõ nghĩa; không kết luận scorer |
| Listening exit | 1/40 → Đóng khôngconfirm → mởlại/Part3 còn0/40vàcâu21trống | FAIL native bảo vệ đáp án chưa lưu; bằng chứng mới cho phát hiện trước |
| Reading preview | Test1 đủ3passage; Part3questions; review0/24đãtrảlời+16câuchỉxem, Không chấm điểm hoặc lưu tiến độ; Về danh sách đúng | Không coi preview là bài chấm |
| Reading readiness | Test3 Retry1lần vẫn Kiểm tra lại chấm điểm | BLOCKED bài này; không suy rộng toànmodule |
| Reading bài thật | Test4 Part2passage/TRUE-FALSE-NOT GIVEN vàPart3câu27/nhómđápán/passage; Back đúngcatalog | Không chọn/nộp Reading mới |
| Dictation filters | 220bài; Thửthách+A2=0, Xóa bộ lọc trả220; IELTS=8; sortBandgiảmdần đúng thứ tự các khoảng trong IELTS | Mẫu, chưa mọi tổhợp/220bài |
| Dictation sort | Tấtcả+Bandgiảmdần đưaA2lênđầutrướcBand7.5–8.5 | P2 ngữ nghĩa: `_compareBands` chỉ parse nhãn Band, nhãnkhác=infinity, đảochiều đưaA2lênđầu; không quyA2thànhIELTSband |
| Dictation settings | Atthestation: UK/USmenu/hintđầuchữ+nghĩa; thoátlượttrống giữkếtquảcũ1/1 | Khôngphát/nộplượtmới; category/sortđãtrảmặcđịnh |
| IPA | All43=12nguyên+31phụ; pairb–pdetail/voicemenu/historycũ5/10/result/back | KhôngattemptIPA mới/phát/mic; trảfilterAll |

## Bộ thẻ thử theo quyền owner vừa cấp

Owner xác nhận: **Cho tạo bộ thẻ thử 2 từ và giữ lại**. Tạo qua UI bộ `UX Review Test 20261229`, thêm `apple / qua tao`, `water / nuoc` (nghĩa không dấu do đường nhập ADB). Bộ mặc định vẫn0từ.

- Khi1từ: Quizdisabled kèm nhãn cần2từcónghĩakhácnhau. Sau2từ: Quizenabled,0/2xácnhận.
- Học → lậtwaterđúngnuoc → Đãnhớcả2 → modal2đãthuộc/0cầnôn/100% → Hoàntất → detail2/2vàlist100%đúng2thẻ.
- Quiz2câu: applechọnquataođúng, watercốýchọnquataosai → result50/100,1/2đúng,1sai. Ôn câu sai hiển thịwater/Bạnchọnquatao/Đápánnuoc.
- Quayvềbộthẻgiữ2/2; chạmwatermởsheetđúngnghĩa.
- Settings→Help→Lịch sử Quiz cóbộthử1/2. Chi tiết50.0/100vàghi rõchỉlưutổngkết,chưalưutừngcâu; khôngphảiIELTS/đánhgiátrìnhđộchínhthức. Khônggọigiớihạncóthôngbáonàylàmấtdữliệubấtngờ.
- Bộthử2từvàquizđượcgiữtheoowner. Khôngsửa/xóabộmặcđịnh. Chưakiểmpersistencekill/restart/thiếtbịkhácriêngchobộmới. Kếtquảthửkhôngđánhgiánănglựcowner.

## Trạng thái bàn giao

App cuối **Home**, keyboardđóng; `resume2-finish-home.png/.xml`. Cácnhánhưu tiênthiếutừcheckpointtrướcđãđượclấymẫu; riêngdeckđãchạycreate/add/learn/quiz/result/wrongreview/history/detail.

Toànreviewvẫn **PARTIAL**. Freshlogin/reauth/survey/accountswitch/notificationpermissions/scheduling,mọilesson/dataset,TalKBack/âmhọc/multidevicevànhánhbịreadiness/AI/micgatechưakiểm. P1entryresultlock/roadmapCEFRNavigatorassert/Readingunsavedlossvẫnchưasửa. Khôngmởphasehoặctựchuyểnsangfix.

Khôngtrackedsource/docsedit, Cloudadmin, build, provider/micmới, logout/sessionclear, Gitindex/commit/push. StatusgiữCSVdeletion+SRTuntrackedcósẵn; scratch/coordinationignored. Native/checkslotreleased. KhôngclaimtestsuitePASS.
