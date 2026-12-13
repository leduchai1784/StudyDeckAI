# StudyDeck AI · Báo cáo nghiên cứu nguồn (Phase 1)

**Ngày kiểm tra: 13/12/2026 · Bản 1.0 · Phạm vi: khảo sát và quyết định sử dụng nguồn, không nhập nội dung.**

## Kết quả và lựa chọn

Đã phân loại **20** hồ sơ: **7** ứng viên dùng có điều kiện (APPROVED_SOURCE), **8** chỉ tham khảo, **3** chưa xác minh ở cấp nền tảng, **1** bị hạn chế và **1** loại khỏi dự án. “APPROVED_SOURCE” ở đây chỉ có nghĩa là có căn cứ cho một phạm vi thử nghiệm cụ thể, **không** phải trạng thái APPROVED của bài học, câu hỏi, audio hay chunk. **0** bản ghi học liệu được nhập; **0** bản ghi được phê duyệt để phát hành.

Mình đề xuất **tự biên soạn khung bài học và các bài tập tiếng Việt/Anh**, sau đó dùng một tập nguồn có phạm vi rõ:

| Nhu cầu | Nguồn ưu tiên | Cách dùng và giới hạn |
|---|---|---|
| Năng lực General English | [CEFR Companion Volume](https://www.coe.int/en/web/common-european-framework-reference-languages/cefr-companion-volume-and-its-language-versions) | Đối chiếu khung năng lực và viết lại mục tiêu bằng nội dung độc lập; không chép, dịch toàn văn hoặc index descriptors. |
| Từ vựng A1–B2 | [CEFR-J Wordlist 1.6](https://cefr-j.org/download_eng) + [Open English WordNet](https://en-word.net/downloads) | CEFR-J làm mốc đầu mục/từ loại/cấp độ trong staging; WordNet cho nghĩa tiếng Anh và quan hệ từ. Chọn nghĩa trước khi viết giải thích tiếng Việt; không tự coi hai nguồn khớp một-một. |
| Câu ví dụ Anh–Việt | [Tatoeba upstream](https://tatoeba.org/en/downloads) + câu tự biên soạn | Chọn câu có ID, tác giả và license cho từng vế; duyệt độ tự nhiên, sắc thái và độ khó; không coi audio cùng quyền với text. |
| Ngữ pháp & RAG | [CEFR-J Grammar Profile](https://cefr-j.org/download_eng) làm chỉ mục tham chiếu; nội dung StudyDeck tự viết | Chọn thứ tự kỹ năng và ví dụ; chuyên gia duyệt trước khi đưa vào RAG. Không trộn nguyên văn sách vào chunks. |
| Reading / Listening | [VOA Learning English](https://learningenglish.voanews.com/p/5374.html) hoặc nội dung tự thu | Chọn tài sản do VOA độc quyền sản xuất, kiểm tra credit text/audio riêng; không ghi “có audio” nếu chưa có tệp hợp lệ và quyền. |
| Kỹ năng và từ vựng IELTS | [IELTS Official](https://ielts.org/take-a-test/preparation-resources/sample-test-questions) để đối chiếu dạng bài; [Word Atlas](https://github.com/designfuchen/word-atlas/blob/main/CONTENT_LICENSE.md) dùng có điều kiện | Tự soạn đề và rubric vận hành của StudyDeck; dùng Word Atlas như dữ liệu chờ duyệt, không phải danh sách từ chính thức hay ground truth. |
| C1–C2 | [Octanove](https://github.com/openlanguageprofiles/olp-en-cefrj) và [Wiktionary](https://en.wiktionary.org/wiki/Wiktionary:Copyrights) | Để sau pilot ưu tiên A1–B2; có thể dùng nguồn CC BY-SA riêng sau khi thiết kế ghi công và phạm vi bản chuyển thể. Wiktionary không tự chứng minh CEFR. |

**Ranh giới CEFR/IELTS:** ưu tiên A1–B2 và đích IELTS 6.5 là lựa chọn của đồ án. Không ghi B2 = IELTS 6.5 hoặc coi một điểm band và cấp CEFR luôn tương đương. [IELTS giải thích quan hệ với CEFR](https://www.ielts.org/organisations/ielts-for-organisations/compare-ielts/ielts-and-the-cefr).

## Kiểm kê dự án chỉ đọc

[Tài liệu nguồn trên nhánh main](https://github.com/leduchai1784/StudyDeckAI/blob/main/NGUON_DU_LIEU_LO_TRINH.md) phân biệt bộ IELTS hiện tại là `assets/data/ielts_open_topics.json` (**380 mục, 19 chủ đề** theo tài liệu dự án) với bộ 300 thẻ cũ dùng để giữ khả năng tra cứu tiến độ/yêu thích. Tài liệu cũng ghi có AI hỗ trợ dịch và biên soạn, chờ giảng viên duyệt; có snapshot và công cụ nhập offline. Các số này do repo ghi nhận, không phải kết quả đếm lại hoặc duyệt nội dung từng mục trong đợt này. Tài liệu repo còn liệt kê các bộ dữ liệu theo kỹ năng mang nhãn Cambridge và ghi nhận chưa xác minh quyền từng bài/asset. Không mặc định toàn bộ dữ liệu trong repo đến từ TID.

**Dữ liệu TID đã crawl mà bạn đề cập:** giữ ngoài gói dataset mới, luồng nhập, ứng dụng phát hành, Recommendation dùng nội dung, embedding/RAG và eval. Không dùng bản dịch, paraphrase hoặc output phát sinh từ crawl như một đường thay thế. Lập manifest nguồn cho từng tệp; với mục không xác định quyền, dùng nội dung tự biên soạn độc lập hoặc nguồn có quyền đã xác minh. Đợt này không tìm vị trí, đếm hoặc chuyển/xóa kho crawl và không xác định điều khoản tại thời điểm tải cũ. [Điều khoản TID, mục 3 và 5](https://theieltsdictionary.com/terms).

Nhánh `main` hiện đã hiển thị [thư mục supabase/](https://github.com/leduchai1784/StudyDeckAI/tree/main/supabase). Đó là trạng thái repo công khai ở lượt kiểm tra này, **không** chứng minh migration đã áp dụng lên DB. Không chạy seed, không truy cập DB, không sửa code, không commit/push/deploy.

## Phương pháp và giới hạn

1. Kiểm tra trang sở hữu, hướng dẫn tải, giấy phép/điều khoản và tài liệu repo đọc công khai. CSV ghi URL nguồn và URL bằng chứng riêng, phạm vi nội dung, định dạng, chất lượng, chỉnh sửa, phân phối, ghi công, RAG và rủi ro.
2. Ưu tiên bằng chứng từ chủ quyền hoặc dự án upstream. Định dạng là loại nhà xuất bản cung cấp hoặc công bố, không phải khẳng định đã tải và kiểm tra toàn bộ dump. Chưa chốt snapshot, hash hoặc kiểm duyệt người cho từng artifact; đó là điều kiện trước khi nhập.
3. Hugging Face, Kaggle và GitHub là nơi tìm dữ liệu, không phải giấy phép. Đã xem [card Tatoeba MT trên Hugging Face](https://huggingface.co/datasets/Helsinki-NLP/tatoeba_mt) và [tài liệu Kaggle Datasets](https://www.kaggle.com/docs/datasets); chưa chọn Kaggle artifact nào để nhập. Với GitHub, đã xác minh giấy phép nội dung riêng của Word Atlas, không dùng license code thay cho license data.
4. OER được kiểm tra ở cấp tựa sách cụ thể: [OpenStax Writing Guide with Handbook](https://openstax.org/books/writing-guide/pages/1-introduction). Không áp điều kiện một sách cho mọi tài nguyên OER.
5. Chưa đo coverage, accuracy/CEFR alignment, dedup hay pilot. Không tạo khóa học, bài tập, embeddings hay golden dataset trong Phase 1.

## Điểm dừng bàn giao

Phase 1 hoàn tất ở mức khảo sát nguồn. Chờ Hải phê duyệt trước Phase 2. Đề xuất Phase 2: thiết kế General English A1–B2 và nhánh IELTS đến mục tiêu 6.5 trước, để C1–C2 ở mức khung; thiết kế nội dung từ đầu, ưu tiên tiến độ/nhu cầu người Việt và giữ ranh giới General English với luyện thi IELTS.
