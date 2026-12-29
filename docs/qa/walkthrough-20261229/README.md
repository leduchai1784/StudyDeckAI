# Bằng chứng walkthrough StudyDeck AI — 29/12/2026

Gói này bổ sung file để người đọc đối chiếu [báo cáo tổng hợp](../../UX_WALKTHROUGH_REPORT_20261229.md) ngay trên GitHub. Dữ liệu được chụp khi thử APK tại **`e9d55a2`**, không phải kết quả chạy lại trên main hiện tại.

## Nội dung

| Thư mục | Số file | Nội dung |
|---|---:|---|
| [ui](ui) | 758 | Cây giao diện XML: nhãn, trạng thái nút, giá trị thử ngắn, bounds và màn trước/sau thao tác. |
| [logs](logs) | 5 | Log 120 test, test tái hiện Reading và các batch thao tác đã chạy. |
| [tools](tools) | 8 | Bảy helper/batch Python và fixture Dart đã dùng. |
| [notes](notes) | 4 | Nhật ký walkthrough, checklist lịch sử, review UX đầu tiên và lượt tiếp tục cuối. |
| [images](images) | 2 | Ảnh kết quả đầu vào bị kẹt và màn lỗi Navigator; đã xem kiểm tra trước công bố, không chỉnh ảnh. |

[Danh mục toàn bộ file](INDEX.md) · [Manifest SHA-256](manifest.json).

## Đối chiếu các kết luận chính

| Tình huống | File đối chiếu |
|---|---|
| Reading đã nhập 1/40 rồi mở lại 0/40 | [Trước thoát](ui/walkthrough-20261229-reading-answer.xml), [sau mở lại](ui/walkthrough-20261229-reading-reopen.xml), [log fixture tái hiện](logs/ux-review-20261229-repro.log). |
| Listening Part 3 đã chọn rồi mất đáp án | [Đã chọn 1/40](ui/walkthrough-20261229-resume2-listening-part3-choice-selected.xml), [mở lại 0/40](ui/walkthrough-20261229-resume2-listening-part3-lost.xml). |
| Kẹt tại kết quả đầu vào | [Ảnh](images/walkthrough-20261229-all-entry-home-action.png), [UI](ui/walkthrough-20261229-all-entry-home-action.xml), các bước thử tiếp trong nhật ký. Ảnh tĩnh riêng lẻ không chứng minh việc nút không phản hồi. |
| Lộ trình → CEFR hiện lỗi Navigator | [Ảnh assertion](images/walkthrough-20261229-all-library-cefr-loaded.png), [XML ít nội dung](ui/walkthrough-20261229-all-library-cefr-loaded.xml). XML riêng không thể hiện toàn bộ màn lỗi, cần xem ảnh. |
| Speaking hoàn tất nhưng badge cũ | [Tổng kết](ui/walkthrough-20261229-all-speaking-cue-summary.xml), [về danh sách](ui/walkthrough-20261229-all-speaking-completion-readback.xml), [mở lại](ui/walkthrough-20261229-all-speaking-refresh-reopen.xml). |
| Bộ thẻ thử đủ hai từ và Quiz lưu lịch sử | [Danh sách](ui/walkthrough-20261229-resume2-deck-list-preserved.xml), [kết quả Quiz](ui/walkthrough-20261229-resume2-deck-quiz-result.xml), [chi tiết lịch sử](ui/walkthrough-20261229-resume2-quiz-history-detail.xml). |
| 120 test cục bộ đã chạy | [Log](logs/ux-review-20261229-tests.log); đây là bằng chứng lịch sử, chưa chạy lại khi công bố. |

## Những thay đổi khi xuất bản sao

- Che email, tên hiển thị của tài khoản, tên trong lời chào, đường dẫn workspace/home cá nhân. ID dạng UUID trong UI/log và ngày sinh trong màn hồ sơ cũng thuộc quy tắc che nếu xuất hiện.
- Trong XML, trường text/content-desc dài hơn 240 ký tự được thay bằng nhãn ghi số ký tự. Mục đích là giữ bằng chứng trạng thái UI mà không đưa toàn bộ passage, đoạn trả lời hoặc hội thoại vào gói kiểm tra. Nhãn ngắn, bộ đếm, trạng thái enabled/clickable và bounds vẫn được giữ, trừ các trường có thông tin riêng tư.
- XML được serialize lại; log UTF-16 được chuyển UTF-8 nếu cần. Nhật ký được thêm nhãn lịch sử và sửa liên kết nội bộ; ảnh được chọn giữ nguyên byte.
- Một số dòng log batch đã có ký tự lỗi mã hóa từ lúc ghi; bản sao giữ nguyên lỗi đó, không sửa lại nội dung hoặc kết quả lịch sử. Text được chuẩn hóa newline LF để mã băm nhất quán khi lưu Git.
- [Manifest](manifest.json) ghi tên nguồn trong scratch, SHA-256 nguồn, SHA-256 bản công bố, kích thước, loại chuyển đổi và số lần che theo từng file. SHA-256 kiểm tra tính toàn vẹn, không tự chứng minh tác vụ đã chạy hoặc bản công bố còn nguyên dữ liệu đã che.
- Không thay đổi file gốc trong `scratch/`. Không công bố ảnh chưa xem, checkpoint/coordination riêng, backup, audio/video hoặc các file scratch không liên quan. `scratch/` vẫn được Git bỏ qua.

## Giới hạn và tái hiện

Đây là bằng chứng lịch sử từ một emulator và một tài khoản thử được owner cho phép. XML/ảnh không thay video liên tục hoặc log sự kiện có thời gian; không suy ra chất lượng audio, Google OAuth, Cloud isolation hoặc mọi thao tác Back đều đạt. Tên file là nhãn dự định thao tác, đôi khi khác màn thực tế; đọc nội dung và kết luận đã cập nhật trong báo cáo tổng hợp.

Các notes giữ trình tự và nhận định tạm thời của từng lượt; checklist chưa đánh dấu ở đầu file có thể đã được thực hiện trong lượt bổ sung phía sau. Khi khác nhau, dùng báo cáo tổng hợp làm kết luận cuối, không coi checkpoint cũ là trạng thái hiện tại.

Các helper trong `tools/` là bản lưu cách đã thao tác, không phải test suite độc lập; chúng gọi ADB và có thể tạo đáp án/lịch sử trên thiết bị đang chạy. Không chạy tự động khi mở tài liệu. Fixture Dart phụ thuộc source/dependencies của dự án tại revision đã thử; chưa xác minh chạy lại trên main mới.

Việc đưa bằng chứng lên Git không sửa lỗi đã báo, không cấp nghiệm thu phase và không biến các nhánh PARTIAL/BLOCKED/NOT RUN thành PASS.
