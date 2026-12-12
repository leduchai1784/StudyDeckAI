# Nguồn dữ liệu đề xuất cho phần Lộ trình – StudyDeck AI

**Phạm vi:** ba tab IELTS, CEFR và Ngữ pháp của đồ án tốt nghiệp StudyDeck AI.

**Ngày kiểm tra nguồn:** 11/12/2026 theo đồng hồ môi trường; cần xác nhận lại ngày thực tế trước khi dùng làm ngày truy cập trong báo cáo.

> **Trạng thái:** Đây là danh sách nguồn được đề xuất và thông tin kiểm tra ban đầu; **không có nghĩa dữ liệu từ các nguồn này đã được nhập vào ứng dụng**. Trước khi viết vào báo cáo rằng một nguồn đã được sử dụng, cần thực sự nhập hoặc đối chiếu dữ liệu, lưu bằng chứng và ghi rõ cách sử dụng.

**Quy mô đang xây dựng:** 15 chủ đề từ vựng IELTS, từ vựng CEFR A1–C2 và ngữ pháp gồm 6 cấp; dữ liệu mới cần tách khỏi kho cũ để kiểm tra và tránh ảnh hưởng tiến độ hiện tại. Việc chia 6 cấp ngữ pháp cần có phương pháp đối chiếu, không tự nhận được tổ chức chính thức chứng nhận. Số mục thực tế của mỗi phần phụ thuộc dữ liệu nguồn và kết quả kiểm duyệt.

## 1. Tổng hợp

| Phần | Nguồn đề xuất | Dùng cho | Trạng thái |
|---|---|---|---|
| CEFR | CEFR-J Wordlist 1.6 | Từ vựng, từ loại và nhãn cấp độ A1–B2 | Đã tải thử và kiểm tra cấu trúc; **chưa nhập vào app** |
| CEFR | Octanove Vocabulary Profile | Nguồn bổ sung có thể xem xét cho C1–C2 | CC BY-SA 4.0, cần xét điều kiện ghi công và chia sẻ tương tự; **chưa nhập và kiểm duyệt** |
| IELTS | Academic Word List (AWL) – Averil Coxhead | Cơ sở tham khảo từ vựng học thuật để nhóm biên soạn nội dung hỗ trợ IELTS | **Chưa xác nhận quyền nhập và phân phối dữ liệu trong app** |
| IELTS hiện tại | Word Atlas — CC BY 4.0 | 19 chủ đề, 380 mục có giải nghĩa Anh, từ loại, IPA và ví dụ | Đã nhập offline vào `ielts_open_topics.json`; có AI hỗ trợ, chờ người duyệt |
| IELTS | Bộ từ vựng do AI hỗ trợ biên soạn | 15 chủ đề, mỗi chủ đề 20 thẻ trong `assets/data/ielts_topics.json` | Đã đưa vào app; **chưa kiểm duyệt chuyên môn**, không phải danh sách IELTS chính thức |
| IELTS | Tài liệu luyện thi và tiêu chí IELTS chính thức | Tham khảo cấu trúc bài thi và tiêu chí dùng từ | Dùng làm tài liệu tham khảo; không mặc định có quyền sao chép toàn bộ nội dung |
| Ngữ pháp | CEFR-J Grammar Profile | Tham chiếu khi lựa chọn, tổ chức các mục ngữ pháp theo cấp độ | **Chưa đối chiếu từng bài hiện có** |
| Ngữ pháp/viết | OpenStax – Writing Guide with Handbook | Tài liệu tham khảo về ngôn ngữ và viết học thuật | CC BY-NC-SA 4.0; trang sách có yêu cầu riêng cho LLM/AI; **chưa nhập vào app** |

## 2. Dữ liệu hiện có trong dự án

### 2.1. Từ vựng

- Tệp: [`assets/data/eduwords.json`](assets/data/eduwords.json).
- Hiện có **180 mục**, mỗi cấp A1, A2, B1, B2, C1, C2 có 30 mục.
- Tệp hiện chưa ghi rõ nguồn và điều kiện sử dụng cho từng từ, nghĩa tiếng Việt, định nghĩa, ví dụ và phiên âm.
- Kết quả đối chiếu sơ bộ theo **từ, từ loại và cấp độ** với CEFR-J 1.6: một số mục khớp, một số có cấp khác và một số không tìm thấy. Đây chỉ là phép đối chiếu máy móc ban đầu, **không phải kết luận rằng tất cả mục không khớp đều sai**; nghĩa từ, chính tả và cách phân loại theo nguồn có thể khác nhau.
- Kết quả định lượng của lượt đối chiếu thử chưa có tệp kết quả và quy tắc phân loại được lưu để tái lập; cần chạy lại, lưu phiên bản dữ liệu, quy tắc khớp và kết quả trước khi đưa số liệu vào báo cáo.
- CEFR-J 1.6 chỉ bao phủ **A1–B2**, do đó không thể dùng nguồn này để xác minh trực tiếp các mục C1–C2.

**Lưu ý:** Không gắn nhãn toàn bộ 180 mục hiện có là “nguồn CEFR-J” nếu chưa đối chiếu và ghi lại kết quả thực tế. Việc thay ID, xóa, chuyển cấp, chèn hoặc đổi thứ tự các mục cần được thiết kế và kiểm thử chuyển đổi tiến độ: `FlashcardProgressService` lưu `lastStudiedIndex` theo bộ cấp độ, nên thay đổi thứ tự có thể làm lệch vị trí học tiếp.

### 2.2. Ngữ pháp

- Tệp: [`assets/data/grammar_lessons.json`](assets/data/grammar_lessons.json).
- Hiện có **31 bài**: 25 bài thuộc nhóm `reference` và 6 bài thuộc nhóm `advanced`.
- Chưa thấy thông tin nguồn cho từng lý thuyết, ví dụ và câu hỏi trong cấu trúc đã kiểm tra.
- Cần kiểm kê nguồn gốc thực tế, kiểm duyệt nội dung và ghi riêng mức độ/cách đối chiếu trước khi khẳng định các bài đã được phân loại theo một nguồn chuẩn.

### 2.3. IELTS: dữ liệu bốn kỹ năng hiện có

Trước khi chuyển tab IELTS sang từ vựng theo chủ đề, tab này dẫn tới bốn màn kỹ năng qua `/skill/listening`, `/skill/reading`, `/skill/speaking`, `/skill/writing`. Bốn màn kỹ năng vẫn tồn tại riêng trong app. Kiểm kê ban đầu theo các tệp được mã kỹ năng tham chiếu:

| Kỹ năng | Dữ liệu và nguồn tải trong dự án |
|---|---|
| Listening | `assets/data/dictation_archive_lessons.json`; `lib/features/skills/listening/data/listening_mock_data.dart`, `ipa_mock_data.dart`, `cambridge_10_mock_data.dart` đến `cambridge_20_mock_data.dart`. |
| Reading | `lib/features/skills/reading/data/reading_mock_data.dart`, `cambridge_14_reading_data.dart`, `cambridge_15_reading_data.dart`. |
| Speaking | `assets/data/speaking_forecast_part1_compulsory.json`, `speaking_forecast_part1.json`, `speaking_forecast_part2_3.json`; `lib/features/skills/speaking/data/speaking_mock_data.dart`, `speaking_shadowing_data.dart` và repository forecast. |
| Writing | `assets/data/writing_translation_buoc1.json` đến `writing_translation_buoc5.json`; `lib/features/skills/writing/data/writing_mock_data.dart` và repository dịch câu. |

Đây là kiểm kê theo tham chiếu mã, chưa phải kiểm toán toàn bộ nội dung, âm thanh hoặc luồng truy cập. Chưa tìm thấy tham chiếu trực tiếp tới `assets/data/reading_tests.json` trong mã `lib`; cần kiểm tra thêm trước khi kết luận tệp này được dùng. Hồ sơ nguồn và quyền sử dụng của từng bộ hiện **chưa được xác minh**, đặc biệt nội dung mang nhãn Cambridge IELTS: tên nhãn không chứng minh nguồn gốc hoặc quyền phân phối. Cần kiểm tra từng văn bản, câu hỏi, đáp án và audio, lưu bằng chứng quyền sử dụng hoặc thay bằng nội dung được phép/tự biên soạn trước khi phân phối.

## 3. Nguồn cho tab CEFR

### 3.1. CEFR-J Wordlist Version 1.6

- **Tác giả/đơn vị:** Tono Laboratory, Tokyo University of Foreign Studies.
- **Trang nguồn:** <https://cefr-j.org/download.html>.
- **Trang giới thiệu tiếng Anh:** <https://cefr-j.org/download_eng>.
- **Tệp tải từ nguồn chính thức:** <https://cefr-j.org/data/CEFRJ_wordlist_ver1.6.zip>.
- **Phiên bản được trang nguồn nêu:** 1.6, cập nhật 24/03/2020.
- **Phạm vi đã xác minh:** A1–B2; sheet `ALL` gồm từ đầu mục, từ loại, cấp và các cột `CoreInventory 1`, `CoreInventory 2`, `Threshold`. Không coi các cột này mặc nhiên là phân loại chủ đề IELTS.
- **Điều kiện được trang nguồn công bố:** cho phép sử dụng cho nghiên cứu, giáo dục và thương mại nếu ghi nguồn phù hợp; cần đọc đầy đủ điều khoản tại trang nguồn khi nhập dữ liệu. Nội dung gốc cũng lưu ý khả năng có sai sót.
- **Cách trích dẫn do nguồn gợi ý:** “The CEFR-J Wordlist Version 1.6. Compiled by Yukio Tono, Tokyo University of Foreign Studies”, kèm URL và ngày truy cập/tải thực tế.
- **Không được suy diễn:** nguồn này không tự cung cấp toàn bộ nghĩa tiếng Việt, ví dụ, audio hay cấp C1–C2. Mỗi thành phần bổ sung cần có nguồn hoặc quy trình biên soạn riêng.

Kết quả kiểm tra cấu trúc: tệp nén chứa `CEFR-J Wordlist Ver1.6.xlsx`, gồm `README`, `ALL`, các sheet A1–B2 và các sheet tương ứng có hậu tố `_sep`; sheet `ALL` có 7.801 dòng dữ liệu theo từ và từ loại. Một từ có thể có nhiều từ loại hoặc cấp khác nhau, nên **không coi 7.801 mục là 7.801 từ duy nhất**.

### 3.2. Octanove Vocabulary Profile C1/C2

- **Nguồn:** <https://github.com/openlanguageprofiles/olp-en-cefrj>.
- **Phạm vi được repository mô tả:** bộ bổ sung C1/C2 riêng của Octanove Labs; cần kiểm tra nội dung và phương pháp tạo trước khi dùng.
- **Giấy phép được repository công bố cho bộ Octanove C1/C2:** [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- **Lưu ý:** đây là nguồn bổ sung riêng, **không được trình bày là danh sách C1–C2 chính thức của CEFR-J**. Cần đọc điều kiện từng tệp trong repository, ghi công và tuân thủ yêu cầu chia sẻ tương tự khi áp dụng.
- Giữ ranh giới nguồn và phần chỉnh sửa rõ ràng, có thể tách tệp để thuận tiện quản lý. Việc tách tệp không tự loại bỏ nghĩa vụ CC BY-SA; cần xác định phạm vi tác phẩm phái sinh và giấy phép tương thích khi phân phối.

### 3.3. CEFR Companion Volume

- **Đơn vị:** Hội đồng châu Âu.
- **Nguồn:** <https://www.coe.int/en/web/common-european-framework-reference-languages/cefr-companion-volume-and-its-language-versions>.
- **Dùng cho:** cơ sở lý thuyết về các cấp năng lực và mô tả năng lực ngôn ngữ.
- **Lưu ý:** CEFR là khung mô tả năng lực; không nên trình bày rằng khung này cung cấp duy nhất một danh sách từ tiếng Anh chính thức cho từng cấp.

### 3.4. Nguồn nghĩa Anh–Việt đang xem xét

- [English–Vietnamese Dictionary của Skypedia](https://github.com/skypediacode/english-vietnamese-dictionary) công bố cơ sở dữ liệu theo CC BY-SA 4.0, có nghĩa, IPA và ví dụ. Repository nêu nhiều nguồn gốc khác nhau và có tệp ghi công riêng.
- **Trạng thái:** mới tìm thấy, chưa tải, chưa đối chiếu loại từ/nghĩa và chưa nhập vào app. `ATTRIBUTION.md` nêu OVDP GPLv2 được dùng tham khảo để sửa đầu mục, bên cạnh các nguồn khác; cần kiểm tra phạm vi sử dụng và yêu cầu của từng nguồn trước khi chọn dữ liệu. Không tự động coi mỗi nghĩa khớp chính xác với đầu mục CEFR-J.

## 4. Nguồn cho tab IELTS

**Tab IELTS hiện dùng `assets/data/ielts_open_topics.json`: 19 chủ đề, 380 mục.** Nguồn Word Atlas công bố CC BY 4.0: https://github.com/designfuchen/word-atlas ; giấy phép nội dung: https://github.com/designfuchen/word-atlas/blob/main/CONTENT_LICENSE.md . Ghi công **Word Atlas contributors — CC BY 4.0**. Dữ liệu có giải nghĩa Anh, IPA, từ loại, ví dụ IELTS, collocation và từ gần nghĩa; bản dịch Việt của nghĩa, định nghĩa, ví dụ và collocation được StudyDeck bổ sung với AI hỗ trợ theo yêu cầu người dùng, chờ giảng viên kiểm duyệt. Nguồn công bố có AI hỗ trợ tạo và chưa duyệt thủ công toàn bộ; không phải danh sách IELTS chính thức. Các nhãn B1/B2 do nguồn ước lượng, không phải chứng nhận CEFR. Mỗi mục có source ID, source entry ID, chỉ số nghĩa và trạng thái chờ duyệt trong JSON; metadata này chưa được EduWord giữ lại khi xuất thẻ cá nhân. Không dùng cho Recommendation/RAG như học liệu đã duyệt.

Snapshot và mã băm: `tool/content_sources/README.md`. Giấy phép được lưu cùng snapshot. Nhập lại offline: `python tool/import_ielts_open.py`; thẻ đích đã có được giữ nguyên theo source entry ID để bảo toàn chỉnh sửa thủ công. Phép lọc cấu trúc chỉ chọn ví dụ chứa chính xác đầu mục, không thay thế kiểm duyệt nghĩa.

**Đoạn dưới mô tả bộ 300 thẻ cũ** `assets/data/ielts_topics.json`, được giữ để tra cứu tiến độ/yêu thích trước đó và không còn là danh sách chính của tab IELTS. Bốn kỹ năng ở mục 2.3 vẫn là các màn riêng.

**Dữ liệu hiện đưa vào tab IELTS:** 15 chủ đề, 20 thẻ mỗi chủ đề, 300 thẻ. Tên chủ đề, danh sách từ và nghĩa tiếng Việt do AI hỗ trợ biên soạn cho bản demo; chưa có người có chuyên môn kiểm duyệt, chưa có phiên âm và câu ví dụ. Không gọi đây là danh sách IELTS chính thức, AWL hay dữ liệu được IELTS chứng nhận. Đã đối chiếu máy móc chính tả đầu mục với CEFR-J 1.6: 287/300 thẻ có đầu mục khớp không phân biệt chữ hoa; 13 thẻ không khớp. Phép so khớp này không kiểm tra nghĩa, từ loại hoặc cấp độ, không chứng minh nội dung đã được CEFR-J xác nhận. Không nhập dữ liệu AWL hoặc nội dung OpenStax. Cần chuyên gia rà soát từng thẻ, bổ sung ví dụ/phiên âm có nguồn phù hợp trước khi coi là bộ học liệu hoàn chỉnh.

### 4.1. Academic Word List – Averil Coxhead

- **Trang nguồn:** <https://www.wgtn.ac.nz/lals/resources/academicwordlist>.
- **Giới thiệu và phương pháp:** <https://www.wgtn.ac.nz/lals/resources/academicwordlist/information>.
- **Bài nghiên cứu gốc:** Averil Coxhead (2000), [A New Academic Word List](https://www.wgtn.ac.nz/__data/assets/pdf_file/0020/1626131/Coxhead-2000.pdf).
- **Nội dung:** nghiên cứu mô tả bộ AWL gồm **570 word families** được xây dựng từ kho văn bản học thuật.
- **Mục đích dự kiến:** tham khảo từ vựng học thuật khi nhóm biên soạn các chủ đề hỗ trợ luyện IELTS.
- **Không được suy diễn:** AWL là nguồn từ học thuật, **không phải danh sách từ vựng IELTS chính thức**, không tự cung cấp sẵn bộ chủ đề IELTS do dự án mong muốn.
- **Quyền sử dụng:** chưa xác minh được điều khoản cho phép sao chép và phân phối toàn bộ danh sách trong app. Cần kiểm tra trực tiếp hoặc xin phép trước khi nhập/phân phối; việc dự án là đồ án phi thương mại không tự động thay thế điều kiện sử dụng.

### 4.2. IELTS chính thức – tài liệu luyện Writing và tiêu chí dùng từ

- **Nguồn:** <https://ielts.org/take-a-test/preparation-resources/writing-test-resources>.
- **Dùng cho:** tham khảo cấu trúc bài thi và tiêu chí **Lexical Resource**, bao gồm phạm vi, tính chính xác và sự phù hợp của từ vựng với bài làm.
- **Lưu ý:** đây là cơ sở tham khảo yêu cầu đánh giá, không phải giấy phép mặc định cho phép đưa đề thi, audio hoặc toàn bộ học liệu vào ứng dụng.

### 4.3. Hướng biên soạn chủ đề IELTS

Khi đã xác minh quyền với dữ liệu đầu vào, nhóm có thể lựa chọn một số chủ đề như `Education`, `Environment`, `Technology`, `Health`, `Work`, rồi:

1. Lựa chọn từ và cụm từ có nguồn gốc rõ ràng.
2. Gắn chủ đề theo quy tắc của dự án và ghi đây là **phân loại do nhóm biên soạn**.
3. Viết nghĩa, ví dụ, bài tập hoặc dùng nguồn có quyền phù hợp; ghi nguồn riêng cho từng phần.
4. Nhờ người có chuyên môn kiểm tra độ đúng, ngữ cảnh và mức độ phù hợp.
5. Không gọi danh sách tự biên soạn là “danh sách IELTS chính thức” nếu không có xác nhận của đơn vị sở hữu.

## 5. Nguồn cho tab Ngữ pháp

### 5.1. CEFR-J Grammar Profile

- **Nguồn:** <https://cefr-j.org/download_eng>.
- **Đơn vị:** dự án CEFR-J, Tokyo University of Foreign Studies.
- **Dùng cho:** tham khảo danh mục, tần suất và/hoặc thời điểm giới thiệu các điểm ngữ pháp theo dữ liệu được công bố; chọn đúng phiên bản và loại tệp.
- **Ghi nguồn:** trang nguồn yêu cầu nêu tên loại dữ liệu, phiên bản, URL và ngày truy cập; có hướng dẫn trích dẫn nghiên cứu liên quan.
- **Giới hạn:** không khẳng định 31 bài hiện tại của StudyDeck đã được nguồn này xác nhận hoặc phân loại nếu chưa đối chiếu thực tế. Kiểm tra quyền cụ thể của từng tệp trước khi nhập hoặc phân phối.

### 5.2. OpenStax – Writing Guide with Handbook

- **Nguồn:** <https://openstax.org/books/writing-guide/pages/preface>.
- **Đơn vị:** OpenStax, Rice University.
- **Dùng cho:** tham khảo các phần phù hợp về viết và ngôn ngữ học thuật; cần đánh giá mức độ phù hợp với người học tiếng Anh trong dự án.
- **Giấy phép được sách công bố:** CC BY-NC-SA 4.0. Khi tái sử dụng/chỉnh sửa nội dung, cần tuân thủ điều kiện **phi thương mại, ghi công và chia sẻ tương tự**, cùng hướng dẫn ghi nguồn cụ thể của sách và từng hình ảnh nếu có.
- **Điều kiện riêng trang sách công bố cho AI:** không dùng sách để huấn luyện LLM hoặc đưa nội dung vào LLM/sản phẩm AI tạo sinh khi chưa có sự cho phép trước bằng văn bản của OpenStax. Trước khi dùng cho RAG hoặc gửi nội dung vào mô hình, cần xác nhận phạm vi cho phép trực tiếp với OpenStax; không giả định giấy phép CC tự giải quyết điều kiện này.
- **Lưu ý:** điều kiện phi thương mại cần được xem xét lại trước bất kỳ việc thương mại hóa nào.

## 6. Nguồn tham khảo bổ sung: Oxford và English Profile

- [Oxford 3000 / Oxford 5000](https://www.oxfordlearnersdictionaries.com/wordlists/oxford3000-5000) hữu ích để tham khảo/đối chiếu. Không mặc định được sao chép toàn bộ danh sách, định nghĩa, ví dụ hoặc âm thanh vào app chỉ vì người dùng truy cập được trang.
- [English Profile – Terms of Use](https://englishprofile.org/?menu=evp-terms-of-use) có điều khoản riêng; [trang liên hệ](https://englishprofile.org/?menu=contact-us) cho biết không cấp phép dữ liệu English Vocabulary Profile hoặc English Grammar Profile cho mục đích thương mại. Kiểm tra điều khoản và phạm vi cấp phép trước khi sử dụng.

## 7. Thông tin cần lưu khi thực sự nhập dữ liệu

Mỗi nguồn/bộ dữ liệu nên có hồ sơ tối thiểu:

```text
source_id: Định danh ổn định để mục học tham chiếu
source_name: Tên nguồn
source_url: Đường dẫn đến nguồn gốc
source_version: Phiên bản hoặc ngày xuất bản
accessed_at: Ngày tải/truy cập thực tế
license_or_permission: Giấy phép hoặc bằng chứng được phép sử dụng
content_type: Từ đầu mục / nhãn cấp / nghĩa / ví dụ / audio / bài tập
changes: Các bước đã lọc, chuẩn hóa hoặc biên tập
review_status: Chưa kiểm duyệt / đã kiểm duyệt
reviewer: Người hoặc nhóm kiểm duyệt, nếu có
```

Với mỗi mục học, cần liên kết tới hồ sơ nguồn tương ứng. **Nguồn từ vựng không mặc định là nguồn cho nghĩa tiếng Việt, định nghĩa, ví dụ hoặc âm thanh.** Nếu các phần này do nhóm tự viết hoặc được AI hỗ trợ tạo, cần ghi rõ và kiểm duyệt trước khi dùng.

## 8. Cách trình bày trong báo cáo

Sau khi thực sự lựa chọn, nhập và kiểm tra dữ liệu, báo cáo cần nêu:

1. Tên nguồn, tác giả/đơn vị, phiên bản, ngày truy cập và điều kiện sử dụng.
2. Phạm vi dữ liệu thực sự sử dụng, bao gồm số mục trước/sau khi lọc.
3. Các bước chuẩn hóa, phân loại chủ đề và gắn cấp độ.
4. Cách xử lý trường hợp một từ có nhiều nghĩa, từ loại hoặc cấp độ.
5. Phần nào do nhóm biên soạn/AI hỗ trợ tạo và quy trình kiểm duyệt.
6. Giới hạn dữ liệu, ví dụ CEFR-J 1.6 không bao phủ C1–C2 và AWL không phải danh sách IELTS chính thức.
7. Bằng chứng đánh giá chất lượng và quyền sử dụng; không tuyên bố một nguồn đã được dùng hoặc dữ liệu đã được kiểm duyệt khi việc đó chưa xảy ra.
