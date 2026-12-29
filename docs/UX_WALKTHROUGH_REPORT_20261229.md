# StudyDeck AI — Báo cáo tổng hợp toàn bộ luồng thử nghiệm đã chạy

Ngày kiểm tra: **29/12/2026**. Bản ứng dụng: **main `e9d55a2`**, Android Pixel 7 Pro, `emulator-5554`.

Báo cáo này gộp lượt review UX ban đầu và các lượt walkthrough/tiếp tục sau đó. Kết quả mới thay thế nhận định tạm thời trong nhật ký cũ. Đây là toàn bộ **phạm vi đã thực hiện**, không xác nhận mọi màn, mọi bài hoặc mọi thiết bị đều đã được kiểm tra.

**Kết luận: PARTIAL — còn lỗi ảnh hưởng điều hướng và bảo vệ bài đang làm; chưa đủ cơ sở nghiệm thu UX hoàn tất.** Không có sửa ứng dụng trong các lượt review này.

Bản tổng hợp và [gói bằng chứng đã lọc thông tin riêng tư](qa/walkthrough-20261229/README.md) được đưa vào Git theo yêu cầu owner. Gói gồm XML, log, helper/test, nhật ký và hai ảnh lỗi đã xem kiểm tra; [danh mục file](qa/walkthrough-20261229/INDEX.md) và [manifest SHA-256](qa/walkthrough-20261229/manifest.json) giúp đối chiếu. File gốc vẫn giữ trong `scratch/`.

Kết quả áp dụng cho APK tại `e9d55a2`. Khi chuẩn bị công bố, nhánh main đã cập nhật tới `2627e7b`; báo cáo chưa kiểm tra lại các thay đổi mới, nên các phát hiện dưới đây không xác nhận lỗi vẫn còn trên main mới.

## 1. Phương pháp và cách đọc kết quả

- Thao tác ứng dụng Android qua ADB; lưu cây giao diện XML và ảnh PNG. Kết nối Computer Use của Windows không khả dụng. Có đối chiếu source và test cục bộ ở lượt review UX đầu tiên.
- Owner cho dùng tài khoản hiện tại, tạo lịch sử thử, tối đa hai câu hỏi AI ngắn và ghi âm rất ngắn tối đa ba giây. Thực tế đã gửi **một câu hỏi AI**, dùng ghi âm rất ngắn trong giới hạn cho phép; các lượt tiếp tục không gửi AI hoặc thu âm thêm.
- Owner sau đó cho tạo và giữ một bộ thẻ thử hai từ. Dữ liệu thử được liệt kê ở mục 6.
- `ĐẠT trong phạm vi thử`: hành vi cụ thể đã quan sát đúng; không chứng nhận toàn bộ tính năng. `FAIL`: lỗi đã tái hiện. `BLOCKED`: điều kiện sẵn sàng/quyền/phạm vi ngăn kiểm tra tiếp. `PARTIAL`: chỉ chạy mẫu hoặc chưa hết nhánh. `NOT RUN`: chưa thực hiện.
- Điểm số dưới đây đến từ thao tác mẫu phục vụ kiểm thử, **không đánh giá năng lực tiếng Anh của chủ tài khoản**. Không quy các điểm thử thành IELTS hoặc CEFR.

## 2. Luồng khởi động, điều hướng và tài khoản

| Luồng đã chạy | Kết quả và trạng thái |
|---|---|
| Khởi động lại khi còn phiên → Welcome → Bắt đầu ngay → Home | ĐẠT trong lần tái kiểm tra. Giữ phiên và dữ liệu, không cần đăng nhập Google lại. |
| Home → Học tiếp | ĐẠT sau khởi động lại: vào A1, giữ 5/40 từ đã học và thẻ 6/40. |
| Home → Ôn đến hạn | ĐẠT trong mẫu: mở bộ 35 thẻ. Chưa đi hết lượt ôn. |
| Home → Tiếp tục bài kiểm tra | ĐẠT ở thời điểm chưa hoàn tất: mở câu 1/12, khóa Tiếp tục trước khi chọn đáp án. |
| Chuyển Home/Học tập/AI/Cá nhân | Đã thao tác các tab và kiểm tra một số màn con quay về đúng tầng. Không phải mọi đường Back đều đạt; xem lỗi đầu vào/lộ trình. |
| Hồ sơ → Sửa hồ sơ | Mở form, focus tên/ngày sinh, đóng bàn phím và hủy. Chưa lưu thay đổi hồ sơ. |
| Hồ sơ → Mục tiêu học tập | Đổi nháp từ 15 sang 30 phút rồi hủy; trở lại vẫn 15 phút/ngày. |
| Cài đặt → Đăng xuất | Chỉ mở xác nhận rồi Hủy; phiên giữ nguyên. Chưa thực hiện đăng xuất thật. |

Ba nút Home từng không chuyển màn trong phiên giữ lâu. Sau cold restart đã hoạt động; hiện tượng đầu tiên được giữ để theo dõi, **không báo là lỗi Home đã tái hiện ổn định**.

## 3. Các luồng học đã chạy

### 3.1. Bài kiểm tra đầu vào và lộ trình

**Đã chạy:** đủ 12 câu bằng lựa chọn mẫu → kết quả **3/12** → mở bài đề xuất A1 → quay lại kết quả; mở lại kết quả sau restart → Xem lộ trình → tổng quan → Học liệu.

- Kết quả phân nhóm: từ vựng 1/4, ngữ pháp 1/4, đọc 0/2, nghe 1/2. Màn ghi kết quả gợi ý điểm bắt đầu, không quy IELTS/CEFR.
- Player câu nghe cuối đi tới 100% theo UI; chưa xác minh âm học.
- Mở A1 giữ 5/40 từ và thẻ 6/40. Kết quả 3/12 còn sau force-stop/mở lại.
- **FAIL:** quay lại từ A1 khiến Xem lộ trình, Về Trang chủ và Android Back không thoát được trong tình huống đã ghi nhận. Mở kết quả mới sau restart thì Xem lộ trình hoạt động.
- **FAIL:** kết quả mới → Lộ trình → Học liệu → Từ vựng CEFR hiện màn lỗi Flutter Navigator với assertion `!keyReservation.contains(key)`.
- Tổng quan lộ trình đã cuộn qua gợi ý, tiến độ, lịch sử module và SRS. Nhãn theo quy tắc được hiển thị. Nhánh CEFR từ đây bị chặn bởi lỗi điều hướng.

Bằng chứng: kẹt ở kết quả [`walkthrough-20261229-all-entry-home-action.png`](qa/walkthrough-20261229/images/walkthrough-20261229-all-entry-home-action.png), lỗi Navigator [`walkthrough-20261229-all-library-cefr-loaded.png`](qa/walkthrough-20261229/images/walkthrough-20261229-all-library-cefr-loaded.png), kết quả đầu vào [`walkthrough-20261229-all-entry-result-loaded.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-all-entry-result-loaded.xml).

### 3.2. Từ vựng CEFR

**Đã chạy:** Học tập → CEFR → A1 → lật thẻ → chọn chế độ → quiz đủ năm câu → phản hồi → tổng kết → về bộ thẻ và danh sách.

- Quiz có kết quả **5/5**, thông báo lưu trên thiết bị, không dùng làm đánh giá CEFR. Sau quiz vẫn giữ 5/40 từ đã học và thẻ 6/40; không tự đồng nhất điểm quiz với số từ đã học.
- Đã mở cả bảy chế độ: lật thẻ, gõ từ, quiz, luyện nghe, điền chỗ trống, phát âm AI và tổng hợp.
- Gõ từ `water` và điền chỗ trống trả đúng; luyện nghe với đáp án thử sai có phản hồi; tổng hợp chuyển qua nghe/điền chỗ trống và mở gợi ý.
- Nguồn bản đọc StudyDeck không phát được trong mẫu đã thử; Kiểm tra còn khóa. Chọn nguồn thiết bị US và phát lại phục hồi được luồng theo trạng thái UI.
- Phát âm AI chỉ mở màn, **chưa ghi/chấm**. Chưa làm hết 40 từ hoặc các mức khác.
- Đã trả về nguồn ưu tiên StudyDeck, chế độ lật thẻ và vị trí A1 trước đó.

Bằng chứng: quiz CEFR [`walkthrough-20261229-cefr-result.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-cefr-result.xml), nhóm `all-cefr-*` trong thư mục ảnh/XML.

### 3.3. Từ vựng IELTS

**Đã chạy:** tải danh mục **19 chủ đề** → Education & Learning → lật thẻ/định nghĩa/ví dụ → cài đặt → picker bảy chế độ → Quiz 20 câu, làm mẫu câu đầu → phản hồi đúng → Back về bộ thẻ → catalog.

- Nhận và phản hồi đáp án hoạt động trong mẫu; nút nộp chỉ bật sau lựa chọn.
- Sau thoát quiz, bộ từ vẫn 0/20 đã học; chưa hoàn tất quiz 20 câu hoặc mọi chế độ trên IELTS.

Trạng thái **PARTIAL**. Bằng chứng: phản hồi câu đầu IELTS [`walkthrough-20261229-resume2-ielts-check.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-resume2-ielts-check.xml).

### 3.4. Ngữ pháp

**Đã chạy:** danh mục → Từ loại → Word Forms → lý thuyết/bài tập → Retry; chuyển Nouns → đủ 49 lựa chọn mẫu → nộp → kết quả → ôn sai/lời giải → mở lại → Retry → danh sách câu và mục; mở ngữ pháp nâng cao → Tenses.

- **Nouns:** máy chủ trả **12/49**; ôn câu sai và lời giải hoạt động. Mở lại giữ 49 lựa chọn; điểm ban đầu chưa hiện nhưng **Retry khôi phục được 12/49 và lời giải**. Không kết luận mất điểm vĩnh viễn.
- **Word Forms: BLOCKED** vì chưa xác minh chấm sau Retry, đáp án bị khóa.
- **Tenses nâng cao: BLOCKED** bài tập 20 câu sau một lần Retry; mục lý thuyết đầu hiển thị trống trong mẫu.
- Nhãn đáp án bị lặp `A. A.`, `B. B.`. Mục Nouns yêu cầu gần 50 câu trước lời giải; đây là vấn đề trải nghiệm cần xem xét.
- Không suy rộng các gate trên thành mọi Grammar đều hỏng; không coi nộp một mục Nouns là hoàn tất cả bài Grammar.

Bằng chứng: kết quả Nouns [`walkthrough-20261229-grammar-result.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-grammar-result.xml), nhóm `continue-grammar-*`.

### 3.5. Listening

**Đã chạy:** Cambridge 15 → Test 1 → Part 1/phát audio theo UI → Part 2 → Part 4 → về danh sách; lượt tiếp tục kiểm tra search/empty/clear, Part 3, dropdown và cài đặt âm thanh.

- Danh mục tìm chuỗi không tồn tại ra trạng thái rỗng; Xóa từ khóa khôi phục danh mục.
- Đã mở cả bốn Part. Part 3, câu 21 mở danh sách A–H; chọn đáp án tăng bộ đếm lên 1/10 và toàn đề 1/40.
- Menu tốc độ có 0.75x, 1x, 1.25x, 1.5x. Player từng chuyển trạng thái phát/tạm dừng và hiện thời lượng; chưa kiểm chứng chất lượng âm thanh.
- Luồng có nhãn **Chỉ xem**, không nộp/chấm Listening trong thử nghiệm. Tuy vậy vẫn cho chọn đáp án và đếm câu, dễ gây hiểu nhầm về phạm vi lưu.
- **FAIL native:** chọn một đáp án → Đóng không hỏi xác nhận → mở lại Part 3 còn **0/40**, câu 21 trống.
- Quay về danh mục sau khi từng focus ô tìm kiếm có thể tự mở lại bàn phím.

Bằng chứng: đã chọn một câu [`walkthrough-20261229-resume2-listening-part3-choice-selected.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-resume2-listening-part3-choice-selected.xml), mở lại mất lựa chọn [`walkthrough-20261229-resume2-listening-part3-lost.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-resume2-listening-part3-lost.xml).

### 3.6. Reading

**Nhánh làm đề:** Cambridge 15 → Test 4 → Làm đề 40 câu → nhập một đáp án → Back → mở lại; sau đó nhập lại mẫu → Nộp đề → xác nhận 39 câu trống → kết quả → lọc Cần ôn → câu chi tiết → đoạn bài đọc → trở về tổng kết/danh sách.

- **FAIL native:** 1/40 thành 0/40 khi Back/mở lại mà không xác nhận mất đáp án.
- Lượt nộp mẫu máy chủ trả **1/40**, 39 câu bỏ trống. Tổng kết tách sai/bỏ trống, ghi nguồn điểm máy chủ và lưu trên thiết bị, không quy IELTS.
- Ôn câu bỏ trống và xem đoạn bài đọc hoạt động trong mẫu.
- Lượt tiếp tục mở Part 2/3, passage, câu TRUE/FALSE/NOT GIVEN và câu chọn cụm từ ở Test 4; không tạo bài nộp mới.

**Nhánh xem trước:** Test 1 → cả ba passage → tab Câu hỏi Part 3 → Xem lại lựa chọn → Về danh sách.

- Có nhãn Không chấm điểm hoặc lưu tiến độ; tổng kết mẫu hiển thị 0/24 đã trả lời và 16 câu chỉ xem. Không coi đây là đề đã chấm.
- Test 3 chỉ có Kiểm tra lại chấm điểm; một lần Retry chưa mở được bài chấm: **BLOCKED cho đề cụ thể**.
- Nút chính ở tab câu hỏi bài thật là Nộp đề ngay cả phần đầu; cần làm rõ bước sang phần tiếp theo và nộp toàn đề.

Bằng chứng: kết quả Reading [`walkthrough-20261229-reading-result.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-reading-result.xml), preview [`walkthrough-20261229-resume2-reading-preview-review.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-resume2-reading-preview-review.xml), nhóm `reading-exit-unsaved`, `reading-reopen` và `resume2-reading-*`.

### 3.7. Writing

**Task 2:** Writing Lab → Luyện Viết IELTS → chọn đề → nhập văn bản thử → Back → hủy thoát/Viết tiếp → Nộp bài → tự xem lại → bổ sung đủ từ → xác nhận hoàn thành → trở về danh sách.

- Có cảnh báo rời bản nháp; hủy thoát giữ nội dung. 59 từ bị báo thiếu 191 từ, chưa cho xác nhận hoàn thành.
- Văn bản thử đạt **253 từ** thì xác nhận được; danh sách có badge Đã xác nhận trên thiết bị/Có bản nháp trong phiên.
- Không có điểm hoặc nhận xét AI. Chưa kiểm tính bền của bản nháp sau kill/restart.
- Sau xác nhận, editor/nút Nộp bài và đồng hồ vẫn còn; tín hiệu kết thúc chủ yếu là toast/badge, cần rõ hơn.

**Task 1:** lọc được hai đề; nhãn thiếu hình đã xác minh/chỉ xem. Mở preview Pie Chart; chưa có editor để thực hành bài đó. Search không có kết quả và clear hoạt động. **BLOCKED thực hành Task 1 trong mẫu**, không coi preview là bài đã làm.

Bằng chứng: xác nhận Task 2 [`walkthrough-20261229-writing-confirm-loaded.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-writing-confirm-loaded.xml), danh sách sau xác nhận [`walkthrough-20261229-writing-return-catalog.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-writing-return-catalog.xml), nhóm `all-writing-*`.

### 3.8. Dịch Việt–Anh

| Bước | Luồng đã chạy và kết quả |
|---|---|
| 1 | Hiện tại đơn → trả lời mẫu → khớp tham khảo → câu sau → quay lại; giữ 1/25 ở chủ đề và 1/200 ở bước. |
| 2 | Giáo dục 45 câu → gợi ý → câu thử không khớp → phản hồi; phân biệt 1/45 đã trả lời với 0/45 khớp mẫu. |
| 3 | Danh sách 15 chủ đề → Giáo dục 35 đoạn → gợi ý dài → sheet chọn đoạn → nhảy đoạn 35; Tổng kết khóa vì chưa làm đủ. |
| 4 | Danh sách 10 chủ đề → Education 25 câu → mở input/gợi ý; chưa làm đủ 25 câu. |
| 5 | Danh sách ba chủ đề → Environment → đủ 12 đoạn với văn bản thử → tổng kết 12/12 đã trả lời, 0/12 khớp → về danh sách. |

Các nhãn đối chiếu bản dịch tham khảo không tự nhận là AI chấm chất lượng. Chưa bao phủ mọi câu/chủ đề. Bằng chứng: tổng kết bước 5 [`walkthrough-20261229-continue-translation5-summary.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-continue-translation5-summary.xml), nhóm `translation-full-*`, `continue-translation*`.

### 3.9. Speaking

**Part 1 cơ bản:** chủ đề Where you live now → câu trả lời văn bản → một mẫu ghi âm rất ngắn → playback theo UI → xác nhận đủ 10 câu → tổng kết → xem lại → catalog.

- Tổng kết **10/10**, gồm một câu có audio và chín câu văn bản. Tiến độ trên thiết bị đọc lại được.
- Android được cấp quyền Only this time theo phép owner; không gửi audio chấm AI. Playback đi tới 1/1 giây và 100% theo UI; chưa xác minh âm học.
- Giao diện nêu văn bản/audio chỉ trong phiên, không phải điểm IELTS/đồng bộ tài khoản.

**Part 1 theo chủ đề/Forecast:** danh mục 44 chủ đề → Computers/Tablets → câu hỏi/gợi ý → Back; không trả lời hết các chủ đề.

**Part 2–3:** mở Cue Card, chuẩn bị/countdown → một Cue Card và sáu câu Part 3 bằng văn bản thử → tổng kết **7/7** → xem lại → tự đánh giá một tiêu chí Cần luyện → danh sách → mở lại.

- Đọc lại được 1/1 Part 2 và 6/6 Part 3. Không có điểm AI/IELTS.
- **FAIL refresh:** lần đầu về danh sách còn 0/1 và 0/6; ra hub rồi vào lại mới đúng 1/1 và 6/6. Dữ liệu không bị mất trong mẫu.
- Nút playback nhỏ khoảng 32×32 dp và thiếu nhãn ngữ nghĩa trong cây giao diện; chưa chạy TalkBack thực tế.

Bằng chứng: Part 1 [`walkthrough-20261229-speaking-summary.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-speaking-summary.xml), Part 2–3 [`walkthrough-20261229-all-speaking-cue-summary.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-all-speaking-cue-summary.xml), badge trước refresh [`walkthrough-20261229-all-speaking-completion-readback.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-all-speaking-completion-readback.xml).

### 3.10. Chép chính tả — Dictation

**Luồng bài:** danh sách 220 bài → At the station, một câu → phát TTS → nhập mẫu → kiểm tra → phản hồi → hoàn thành/xác nhận → tổng kết → về danh sách.

- Kết quả mẫu **40% từ khớp, 0 câu khớp toàn bộ**; catalog giữ 1/1 câu đã kiểm tra. Không nhầm độ hoàn tất với độ chính xác.
- Mở lại lượt trống rồi thoát vẫn giữ kết quả trước đó trên catalog.
- Đã mở menu giọng UK/US, gợi ý đầu chữ/nghĩa; không nộp thêm ở lượt cuối.

**Danh mục:** lọc độ khó Thử thách + A2 → không có bài → Xóa bộ lọc trả 220; category IELTS có tám bài; chọn sắp xếp band giảm dần.

- Trong IELTS, các khoảng band hiển thị theo thứ tự. Khi Tất cả, A2 đứng trước Band 7.5–8.5: comparator đặt nhãn ngoài `Band` thành infinity rồi đảo chiều. Cần xử lý riêng nhóm CEFR để tránh ngụ ý A2 cao hơn IELTS.
- Vùng chạm Câu 1 khoảng 28 dp; Nghe lại trong feedback cũng quá nhỏ theo bằng chứng trước đó.
- Đã trả category/sort mặc định.

Bằng chứng: kết quả Dictation [`walkthrough-20261229-dictation-result.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-dictation-result.xml), nhóm `resume2-dictation-*`.

### 3.11. Phân biệt âm IPA

**Đã chạy:** cặp /b/–/p/ → phát mẫu lưu sẵn lỗi → Retry còn lỗi → người dùng chọn TTS US → trả lời đủ 10 câu → tổng kết **5/10** → về cặp âm/danh sách; lượt sau mở lại lịch sử và kết quả cũ.

- Kết quả có danh sách câu cần luyện và nút luyện lại; chưa thực hiện đầy đủ nhánh luyện lại câu sai.
- TTS phục hồi được theo UI; không khẳng định chất lượng âm thanh. Đã trả nguồn mẫu theo bàn giao.
- Lọc danh mục **43 cặp = 12 nguyên âm + 31 phụ âm**; mở chi tiết và menu ba lựa chọn nguồn giọng. Trả bộ lọc Tất cả.
- Có một lần mở nhầm lượt /b/–/v/ trống do tọa độ trên màn cũ, đã thoát ngay không trả lời; không xóa lịch sử. Resume pointer hiện cặp này, không phải mất kết quả /b/–/p/.

Bằng chứng: kết quả IPA [`walkthrough-20261229-ipa-result.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-ipa-result.xml), mở lại lịch sử [`walkthrough-20261229-resume2-ipa-existing-history.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-resume2-ipa-existing-history.xml).

### 3.12. Bộ thẻ cá nhân

**Trước khi tạo dữ liệu:** danh sách một bộ mặc định/0 từ → trạng thái rỗng → form thêm từ rồi hủy; form tạo bộ với nháp tên rồi hủy; Favorites/Đã lưu trước đây và Lịch sử Quiz rỗng.

**Sau phép owner:** tạo `UX Review Test 20261229` → thêm `apple / qua tao` và `water / nuoc` → Học bộ này → lật thẻ → Đã nhớ hai thẻ → tổng kết → chi tiết → Quiz → kết quả → Ôn sai → về bộ thẻ → word detail → Lịch sử Quiz → chi tiết.

- Một từ: Quiz khóa, giải thích cần hai từ có nghĩa khác nhau. Hai từ: Quiz mở.
- Học xong cập nhật **2/2** ở chi tiết và danh sách. Bộ mặc định vẫn 0 từ.
- Quiz cố ý một đúng/một sai: **50/100, 1/2 đúng**. Ôn sai hiện đúng lựa chọn và đáp án của `water`.
- Lịch sử giữ 1/2 và 50.0/100. Chi tiết nói rõ chỉ lưu tổng kết, chưa lưu từng câu; không phải điểm IELTS.
- Bộ thử và lịch sử được giữ theo owner. Chưa kiểm riêng độ bền bộ mới qua kill/restart hoặc thiết bị khác.

Bằng chứng: kết quả Quiz [`walkthrough-20261229-resume2-deck-quiz-result.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-resume2-deck-quiz-result.xml), chi tiết lịch sử [`walkthrough-20261229-resume2-quiz-history-detail.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-resume2-quiz-history-detail.xml), danh sách giữ bộ thử [`walkthrough-20261229-resume2-deck-list-preserved.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-resume2-deck-list-preserved.xml).

## 4. AI, tiến độ và cài đặt

| Khu vực | Luồng đã thử và kết quả |
|---|---|
| AI Tutor | Gửi một câu hỏi ngắn về a/an; nhận trả lời tiếng Việt có ví dụ. Đây là phản hồi thật quan sát được, chưa kiểm chứng toàn bộ chất lượng sư phạm. |
| Gợi ý câu hỏi | Mở sheet ba gợi ý → chọn giải thích ngữ pháp → chỉ điền nháp, không tự gửi → xóa nháp → nút Gửi khóa. |
| Lịch sử AI | Mở sheet lịch sử trong chat; mở màn lịch sử riêng từ AI center; Tiếp tục hội thoại và Back về đúng tầng. |
| Hội thoại mới | Mở xác nhận xóa toàn bộ lịch sử; đã Hủy, không xóa. Cách đặt tên dễ gây bất ngờ vì người dùng có thể kỳ vọng tạo hội thoại riêng. |
| Gợi ý bài học | Tìm bài gợi ý → ưu tiên học tiếp/ôn đến hạn; Tự chọn học liệu chuyển Learning; Back về AI. Nhãn theo quy tắc/chưa xếp hạng cá nhân rõ. Một lần vào nhầm chat không tái hiện ổn định nên chưa kết luận route hỏng. |
| RAG/Learning Agent | Chỉ quan sát nhãn chưa khả dụng hoặc lộ trình theo quy tắc. Chưa chạy RAG/tool calling/agent AI. |
| Tiến độ Profile | Mở và cuộn từ vựng/bốn kỹ năng/bài bổ trợ. Có giới hạn phạm vi và mẫu số chưa xác định. Không quy mọi lịch sử có sẵn thành dữ liệu mới của lượt thử. |
| Lịch sử theo ngày/kỹ năng | Thấy CEFR 5/5, Reading 1/40, Grammar 12/49 và các lượt IPA/Dictation/Speaking. Mở sheet CEFR và Dictation. Speaking nhiều dòng cùng phút/nhãn khó phân biệt chủ đề. |
| Lịch học | Tháng 12/2026 → danh sách ba ngày 16, 19, 29/12; có giải thích phạm vi trên thiết bị. Chưa kiểm thống kê bài/điểm từng ngày. |
| Âm thanh chung | Mở lựa chọn UK/US, tốc độ, tự đọc, nguồn bản đọc/thiết bị và giải thích nguồn. Không kiểm đầy đủ mọi tổ hợp. |
| Giao diện | Đổi Sáng/Tối và mở bốn tab; thử chữ 130% trên các tab chính, nhãn tab sát nhau. Đã trả Sáng và font 100%. Chưa chứng nhận trợ năng. |
| Trợ giúp/chính sách | Mở giải thích lưu tiến độ, điều khoản, privacy, Quiz History; đóng/quay lại được. Không gửi góp ý. |
| Nhắc nhở/quản lý tài khoản | Nhắc nhở đang off, chưa bật quyền/lên lịch. Quản lý dữ liệu/xóa tài khoản chưa hỗ trợ; không thực hiện. |

Profile và roadmap thể hiện phạm vi tiến độ khác nhau ở Speaking/Writing; cần làm rõ cách gọi/phạm vi, **chưa có bằng chứng kết luận server mất dữ liệu**.

## 5. Danh sách vấn đề tổng hợp

P1/P2 là mức ưu tiên đề xuất cho review, không phải kết luận bảo mật hay nghiệm thu phase.

| Ưu tiên | Vấn đề | Bằng chứng/phạm vi |
|---|---|---|
| P1 | Reading thoát mất đáp án, không cảnh báo | Native 1/40 → Back → 0/40; fixture cũng tái hiện. |
| P1 | Listening thoát mất lựa chọn, không cảnh báo | Native Part 3: 1/40 → Đóng → mở lại 0/40. |
| P1 | Kẹt kết quả đầu vào sau Back từ bài đề xuất | Xem lộ trình/Về Home/Android Back không thoát; restart phục hồi đường vào mới. |
| P1 | Roadmap → Học liệu → CEFR hiện lỗi Navigator | Có ảnh màn lỗi/assertion, chưa sửa. |
| P2 | Speaking danh sách không refresh sau hoàn tất Part 2–3 | Chỉ đúng badge khi ra hub/vào lại. |
| P2 | Vùng chạm nhỏ/thiếu nhãn ngữ nghĩa | Dictation và Speaking player; TalkBack chưa chạy. |
| P2 | Search Learning ghi phạm vi rộng hơn thực tế | Ô tìm module trả không có kỹ năng với tên bài Stepwells; chưa phải tìm nội dung toàn app. |
| P2 | Nộp toàn đề nổi bật trước chuyển phần | Xác nhận native Reading; nhận xét source về màn Listening bài thi khác chưa gán cho nhánh chỉ xem. |
| P2 | Bàn phím tự bật lại khi về catalog | Quan sát ở Learning/Listening sau focus search. |
| P2 | Nhãn Grammar lặp và phản hồi quá muộn | `A. A.`; Nouns gần 50 câu trước lời giải. |
| P2 | Writing chưa thể hiện rõ trạng thái kết thúc | Xác nhận rồi vẫn editor/nút Nộp/đồng hồ. |
| P2 | A2 đứng đầu khi sắp xếp Band giảm dần | Native + comparator; cần tách CEFR khỏi thứ tự IELTS. |
| Cần xử lý điều kiện sẵn sàng | Word Forms/Tenses/Reading Test 3 bị gate; một mục theory trống | Không tự bypass hoặc suy thành lỗi toàn module. |
| Cần điều tra audio | Mẫu StudyDeck lỗi ở cặp/bài đã thử, TTS phục hồi | Chưa đo/nghe chất lượng âm học. |
| Cần làm rõ nhãn | Chỉ xem Listening vẫn cho nhập; lịch sử Speaking chung chung; phạm vi tiến độ; Hội thoại mới | Quan sát UX, chưa sửa. |

## 6. Dữ liệu thử đã tạo và được giữ

| Loại | Dữ liệu/kết quả quan sát |
|---|---|
| CEFR | Một quiz A1 5/5; một số câu gõ/điền/nghe mẫu; số từ học A1 vẫn 5/40 ở các lần đối chiếu. |
| Entry check | Một lượt đủ 12 câu, 3/12; còn sau restart. |
| Grammar | Nouns 49 lựa chọn, máy chủ 12/49; giữ lựa chọn và khôi phục điểm qua Retry. |
| Reading | Một lượt nộp có một đáp án và 39 câu trống, máy chủ 1/40; lượt bắt đầu/thoát có thể còn server, không xóa. |
| Listening | Một lựa chọn thử Part 3 mất khi thoát; không có bài nộp chấm Listening. |
| Writing | Task 2 văn bản UX thử 253 từ, xác nhận hoàn thành trên thiết bị. |
| Translation | Step 1 có câu khớp; Step 2 một câu không khớp; Step 5 đủ 12 đoạn thử, 0 khớp; các bước khác có mở/nhập thử theo phạm vi trên. |
| Speaking | Part 1 10/10: một audio ngắn/chín text; Part 2–3 7/7 text; tự đánh giá một tiêu chí. |
| Dictation/IPA | Dictation một câu: 40% từ khớp, 0 câu đúng toàn bộ; IPA một lượt 5/10 và lượt /b/–/v/ trống mở nhầm. |
| AI | Một câu hỏi a/an và phản hồi; nháp gợi ý đã xóa, không gửi thêm. |
| Bộ thẻ cá nhân | Bộ thử hai từ, xác nhận học 2/2, Quiz 1/2 và 50/100; giữ lại theo phép owner. |

Không xác minh mọi dữ liệu trên đã đồng bộ Cloud. Văn bản/audio chỉ trong phiên và dữ liệu cục bộ được phân biệt theo thông báo từng tính năng; không hứa phục hồi tất cả sau restart.

## 7. Kiểm tra tự động đã có trong lượt review ban đầu

- Bảy file test hiện có về navigation/layout/search/Reading/keyboard/AI: **120 PASS**, khoảng 43 giây, theo log thực thi [`ux-review-20261229-tests.log`](qa/walkthrough-20261229/logs/ux-review-20261229-tests.log).
- Fixture tái hiện riêng Reading Back mất đáp án: **1 PASS xác nhận lỗi tồn tại**, không có nghĩa đã sửa, theo log tái hiện [`ux-review-20261229-repro.log`](qa/walkthrough-20261229/logs/ux-review-20261229-repro.log).
- Các lần dựng harness sai encoding/helper Back đã được sửa ở scratch; không tính chúng là lỗi ứng dụng.
- Không chạy full suite/analyzer/build mới trong các lượt walkthrough tiếp tục hoặc lúc tổng hợp báo cáo này. Không cộng test fixture và thao tác native thành một tỷ lệ pass tổng không có mẫu số xác định.

## 8. Phần chưa kiểm tra và giới hạn nghiệm thu

- Đăng nhập mới, Google OAuth lại, survey đầy đủ, session expiry, account switch, sync lỗi và cô lập nhiều tài khoản: **NOT RUN trong chiến dịch này**. Không xóa phiên để ép trạng thái.
- Thông báo: xin quyền, lên lịch, nhận nhắc thật: **NOT RUN**.
- RAG, agent dùng công cụ, pronunciation AI, chấm Writing/Speaking AI: **NOT RUN/BLOCKED theo phạm vi và tính sẵn sàng**.
- Mọi lesson/từ/đề/chủ đề, mọi tổ hợp filter, full IELTS quiz, full các bước dịch: chưa bao phủ; mẫu nêu rõ từng phần ở trên.
- Chất lượng audio bằng tai, TalkBack, desktop/web, thiết bị thật/iOS/nhiều thiết bị, hiệu năng chuẩn hóa: **NOT RUN**.
- Bền dữ liệu sau kill/restart chỉ đối chiếu các trường hợp đã ghi; chưa làm toàn bộ persistence matrix.
- Một số màn archived/fixture không có lối vào catalog hiện tại (Reading/Listening cũ, Speaking starter/roulette/shadowing; Document upload/QnA placeholder) chỉ inventory source, **không tính đã chạy native**.
- Không thay schema, RLS, quyền Cloud, không triển khai, không mở phase mới; không xóa lịch sử thử.

## 9. Trạng thái kết thúc và nguồn bằng chứng

Ứng dụng cuối ở **Home**, bàn phím đóng; giữ phiên, giao diện Sáng/font 100%, Dictation category/sort mặc định, IPA lọc Tất cả. Không có tác vụ kiểm tra/build/UI còn chạy.

Không sửa mã ứng dụng. Hai thay đổi đã có sẵn (`IELTS_CHO_GIANG_VIEN_DUYET.csv` bị xóa và `studydeck_demo_5m.srt` untracked) được giữ nguyên, không nhận vào phạm vi công việc. Bản tổng hợp và gói bằng chứng đã lọc trong `docs/qa/walkthrough-20261229/` được đưa vào Git; `scratch/` gốc vẫn ignored. Ảnh chưa xem, checkpoint/coordination riêng và file không liên quan không thuộc gói công bố.

Nguồn để đối chiếu chi tiết:

- Nhật ký walkthrough các lượt [`walkthrough-20261229-report.md`](qa/walkthrough-20261229/notes/walkthrough-20261229-report.md).
- Review UX đầu tiên và kết quả test [`ux-review-20261229.md`](qa/walkthrough-20261229/notes/ux-review-20261229.md).
- Checkpoint cũ với các luồng bổ sung (`scratch/walkthrough-20261229-CHECKPOINT.md`, cục bộ).
- Lượt tiếp tục cuối, gồm bộ thẻ thử [`walkthrough-20261229-resume2-summary.md`](qa/walkthrough-20261229/notes/walkthrough-20261229-resume2-summary.md).
- UI Home cuối, đã che tên tài khoản: [`walkthrough-20261229-resume2-finish-home.xml`](qa/walkthrough-20261229/ui/walkthrough-20261229-resume2-finish-home.xml). Ảnh gốc giữ cục bộ.

Mỗi tên ảnh `walkthrough-20261229-*.png` có XML cùng tên khi ghi nhận được. Tên artifact thể hiện ý định thao tác có thể khác màn thực tế; ví dụ `ai-roadmap-task-timeout` thực ra là bộ ôn đến hạn, `review-reading-history` thực ra là sheet Dictation. Báo cáo dựa vào nội dung quan sát, không dựa riêng tên file. Các checkpoint trước là lịch sử, vị trí cuối áp dụng theo mục này.
