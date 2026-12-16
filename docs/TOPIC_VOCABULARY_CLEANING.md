# Làm sạch bộ từ vựng theo chủ đề — 2026-12-16

## Mới nhất — bỏ nút Nguồn & giấy phép

Theo yêu cầu owner từ screenshot: gỡ tất cả callsite `ContentSourcesButton` khỏi
catalog IELTS/CEFR, detail dùng chung và các nhánh roadmap cũ. Không còn màn hình
nào dựng nút này; source/license metadata và file attribution vẫn giữ nguyên.
Các đoạn UI nói còn nút nguồn ở phần bên dưới là lịch sử.

11 focused widget tests +1 IELTS navigation test PASS; analyzer sạch6,7s,
formatter/diffcheckPASS; scan callsites0. Không chạy lại suite Home/CEFR rộng với
5 lỗi đã ghi trước đó. Debug APK buildPASS28,3s, install-rSuccess emulator-5554
giữ dữ liệu; peer source reread không có blocker. Không có Cloud/Git/provider action.

## Cập nhật mới nhất — bỏ bộ chọn và cờ duyệt trong IELTS

Owner yêu cầu bỏ cả “IELTS hiện có” và cờ duyệt, chỉnh lại giao diện. Màn IELTS
giờ là một danh sách chủ đề từ expanded_topic: bỏ bộ chọn namespace Legacy/Open,
bỏ cả nhãn chờ duyệt lẫn nhãn đã duyệt; giữ count thật, hướng dẫn ngắn và card
chủ đề có icon theo theme tím hiện hữu. Dữ liệu cũ không bị xóa hoặc nhập lại.
Chi tiết IELTS, đường typed loader, route-map cũ và hộp nguồn đều bỏ trạng thái
duyệt; nguồn/license/AI attribution vẫn có. Các entry IELTS trực tiếp mặc định
không hiển thị cờ duyệt; caller CEFR bật rõ presentation riêng. Loại bỏ getter
`ownerApproved` và flag hiển thị đã duyệt của lượt trước. Không đổi Cloud/RLS,
source metadata hoặc study eligibility.

Final 25 focused tests PASS, analyzer sạch7,1s; IELTS route/source/detail/Back
targeted test1PASS8s trên source cuối. Visual fixture dùng snapshot catalog thật và font
app:4PASS (light/dark ×1×/2×), đã xem ảnh light1×/dark2×, không overflow.
Đây là local raster, không phải native screenshot.

Broader5file run36PASS/5FAIL; năm lỗi ngoài IELTS nằm ở hai expectation CEFR
6-level list và ba Home continue/due assertions. Không sửa các luồng ngoài scope
để ép suite xanh. Một fixture dialog thiếu source_id đã được sửa đúng source
shape; focused final25PASS. Peer read-only review không có blocker; góp ý empty
copy “Chọn bộ khác” được sửa cho IELTS không còn selector. APK buildPASS20,7s,
install-rSuccess emulator-5554; cold launch **Status:ok / 6.261 ms**, storage giữ
nguyên. Working-tree/APK secret scan0, diffcheckPASS. Không có native screenshot
của lượt này; ảnh đã xem là local raster với font app và catalog snapshot.

Phần xác nhận approval và các kết quả build bên dưới là lịch sử; giao diện hiện
tại không còn hiển thị trạng thái duyệt trong IELTS.

## Owner xác nhận đã duyệt — cập nhật hiển thị

Sau báo cáo làm sạch, owner xác nhận IELTS theo chủ đề **đã được duyệt** và yêu
cầu sửa lại màn hình. Xác nhận này thay thế trạng thái chờ owner duyệt về nội dung
của riêng `expanded_topic` trong phần lịch sử bên dưới; không suy thành mọi từ
đã có bản dịch hoặc chứng nhận expert/proofreading.

Đổi chip thành **IELTS theo chủ đề**, trạng thái danh sách/chi tiết thành **Đã
duyệt nội dung** và dòng chủ đề thành **Xem từ vựng**. Đồng bộ đường mở typed
summary qua loader và đường danh sách cũ. CEFR/IELTS Open giữ trạng thái riêng.
Đây là presentation theo xác nhận owner; không ghi Cloud hoặc thay release/
study eligibility, không phát sinh progress/assessment. Transport/source review
metadata lịch sử vẫn giữ nguyên. 25 focused tests PASS, analyzer sạch6,7s,
formatter/diff PASS, working-tree secret scan0. Peer source reread không có
blocking finding; không chạy lại tests. Debug APK build PASS19,2s, install-r
Success trên emulator-5554, giữ storage/session; APK secret scan0. Native
traversal của các nhãn chưa được xác minh độc lập.

Các phần sau mô tả bằng chứng và giới hạn của batch làm sạch trước xác nhận này.

Owner yêu cầu làm sạch các chủ đề trước, cập nhật Supabase và kết nối app. Phạm vi
là bộ `expanded_topic`: **19 chủ đề / 7.298 từ** trên project
`sxrbxlsuuqidjrpgzxwb`. CEFR và bộ IELTS cũ được giữ nguyên.

## Kết quả local

`tool/clean_topic_vocabulary.py` đọc snapshot Cloud mới, dùng explicit UUID/lesson
bindings và tái sử dụng các hàm audit/patch của công cụ hiện có. Snapshot nguồn
Word Atlas được kiểm SHA256
`c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5`;
giữ attribution CC BY 4.0 và các ID/source-sense/topic membership.

- Kiểm đủ 7.298 mục: term/definition/POS khớp source-sense; ví dụ có trong nguồn;
  projection và payload nhất quán. Không có nhóm trùng term trong bộ chủ đề.
- Chạy chuẩn hóa Unicode NFC/khoảng trắng ngoài. Bộ hiện có không phát sinh thay
  đổi nội dung vì định dạng ở bước này đã nhất quán.
- Sửa **một từ `volunteer`**: câu ví dụ động từ được thay bằng câu danh từ có sẵn
  trong snapshot, khớp nghĩa danh từ đang chọn. Đồng bộ example index/projection;
  bỏ bản dịch của câu cũ khỏi trường hiển thị, giữ before-image để hoàn tác.
- Tính lại quality flags và thêm `data_quality` cho từng mục, gồm version,
  source hash, kiểm source-sense, trường thiếu và mã cần rà soát.
- Tổng **7.303 field patches**: 7.298 trường metadata chất lượng và 5 thay đổi
  liên quan bản sửa volunteer. Tác động **19 lesson rows / 1 vocabulary row**.
  Không có 7.298 bản dịch mới hoặc 7.298 sửa lỗi ngôn ngữ.

Đủ EN definition/IPA/example không có nghĩa là đã duyệt ngôn ngữ. Vẫn còn
**6.918 mục thiếu nghĩa VI**, 2.029 mục có nhiều POS cần rà ví dụ và 276 mục có
cờ heuristic nghi vấn POS ở ít nhất một trường ví dụ. Các nhóm có thể chồng lấn;
cờ heuristic không khẳng định một mục sai. Source có AI hỗ trợ và chưa được
proofread toàn bộ. Không gọi provider hoặc tự tạo bản dịch.

Tất cả review/release gates vẫn pending. Không đổi thành approved/app_ready,
không kích hoạt Recommendation hoặc ghi tiến độ từ chế độ xem trước.

## Bản vá và bảo toàn dữ liệu

Artifact riêng, Git-ignored: `scratch/topic-cleaning/run-20261216-v2/`.
Manifest SHA256:
`75fe650967cd9526cb2e602290bc1a0135a44b754515bc41d6826aeac23301bf`.

Có 19 transaction độc lập, mỗi transaction sửa một chủ đề và projection liên
quan; lớn nhất **772.006 bytes**. Một lesson cũ vượt 4 MB nên SQL dùng character
deltas có kiểm replay chính xác, thay vì gửi lại cả lesson. Guard toàn bộ row và
hash content trước/sau; timeout/lock; rollback nghịch đảo. Không tạo payload
dang dở. Không migration, DELETE, thay ID, RLS, grants hoặc learner writes.

Nếu có lỗi giữa các transaction: các chủ đề trước đó có thể đã cập nhật. **Không
chạy lại apply hoặc rollback mù.** Đọc receipt từng batch và snapshot Cloud mới,
đối chiếu before/after từng lesson; chỉ tiếp tục/hoàn tác những batch có đúng
expected image. Đường apply mặc định yêu cầu toàn bộ preflight khớp snapshot
ban đầu, nên không tự resume sau một lần apply dở.

## Kiểm chứng

- 11 Python regressions mới PASS; 22 regressions audit/enrichment hiện hữu PASS.
- 8 nhóm actual SQL/PGlite PASS: full forward 19 batch; repeat rejection;
  inverse exact rollback; whole-row drift; content-byte drift; concurrent word
  edit; rollback drift rejection; learner progress sentinel preserved.
- SQL local chạy ở v1; **38 forward/rollback file v2 byte-identical với v1** đã
  kiểm bằng so sánh byte. V1 được giữ làm lịch sử.
- Flutter topic/browser/paging: **24 PASS**.
- `flutter analyze --no-pub`: **No issues found**, 30,3 giây.
- Secret scan working tree: **0 findings**; `git diff --check` PASS.
- Peer review chỉ đọc source phát hiện fixed SQL delimiter và khả năng overwrite
  projected example; đã sửa và thêm regression. Peer reread xác nhận resolved,
  không phát hiện lỗi mới; peer không chạy test hoặc xác minh Cloud.

**Cloud INTEGRATION_VERIFIED**: 19/19 transaction được CLI xác nhận; snapshot
`after.json` khớp chính xác toàn bộ expected courses/lessons/vocabulary, kể cả
byte content. Sáu learner aggregate/count hashes (`users`, `learner_onboarding`,
`decks`, `flashcards`, `quiz_results`, `learning_logs`) và security hash/RLS/grants
giữ nguyên. `result.json` ghi `verified=true`. Không chạy rollback trên Cloud.

## App

App đã dùng `CloudLearningCatalog.vocabularyPage` / `vocabularyTopic`, mặc định
IELTS chọn `expandedTopic`. Legacy bulk-preview live test đọc đủ 19/7.298 PASS,
nhưng **đường phân trang thực tế FAIL**: SDK `.order()` mặc định giảm dần,
`order_index.desc.nullslast,id.desc.nullslast` trả 18→9 ở trang đầu, trong khi
validator đòi 0→9. Đây là lỗi kết nối hiện hữu mà fixtures cũ không phát hiện.

Bản sửa đề xuất chỉ thêm `ascending: true` cho hai `.order()` trong
`vocabularyPage`, cùng một assertion kiểm order query trong unit test. File patch:
`scratch/topic-cleaning/app-paging-fix.patch`. Đã chuẩn bị bản sao service/test
trong scratch để kiểm thử độc lập trước quyết định bàn giao claim file gốc.
**Bản sao đề xuất: 15 tests PASS**, gồm 14 paging regressions và một live test
đọc đủ 19 chủ đề qua phân trang/detail, so toàn payload với expected sau làm sạch,
kiểm đủ 7.298 IDs/model/review status/data-quality. Đây là chứng minh bản sửa
đề xuất hoạt động; không phải xác nhận source app gốc đã sửa hoặc APK đã cài.
Owner đã **cho phép tiếp quản hai file, sửa và build app** qua trả lời rõ ràng
trong phiên này. Đã áp dụng hai dòng sort tăng dần vào source app gốc và assertion
order query vào `test/unit/vocabulary_catalog_paging_test.dart`. Cache topic là
trong RAM; pending preview/study gates giữ nguyên.

Kết quả source cuối: **25 tests PASS / 37 giây**, gồm topic UI/browser, paging và
live paged/full-payload check qua chính `CloudLearningCatalog` của app. Live check
đọc cả hai trang, 19 detail payloads; toàn bộ fields khớp `expected.json`, đủ 7.298
ID duy nhất/model/review status/data-quality. **Analyzer sạch / 6,2 giây**;
`dart format` hai file không thay đổi; scoped diff check PASS. Peer source reread
hai dòng order và assertion không có blocking finding; không chạy lại tests.

Debug APK **build PASS / 23,7 giây**, `install -r` **Success** trên emulator-5554;
giữ storage/session. SHA256:
`ab16ae8b3ca6eb20c0896ffd01fa4f59dabd014444cf268e705ec4f81cac045d`.
253 source Dart hashes không đổi trong lúc build. APK secret scan **0 findings**.

Lần `am start -W` đầu timeout 12.155 ms; sau đó `pidof` xác nhận tiến trình chạy
và `topResumedActivity` xác nhận MainActivity foreground. Lần start tiếp trả
**Status: ok / WaitTime 6 ms**, intent giao cho top-most instance hiện có.
Đây là xác minh install/foreground launch; chưa duyệt thủ công 19 chủ đề trên
native UI hoặc xác nhận linguistic approval. App source/runtime service kết nối
dữ liệu sau làm sạch đã **INTEGRATION_VERIFIED** bằng live paged test nói trên.

## Tài liệu phối hợp

Report này là trạng thái CONTENT-01/DB-01 của batch, không phải task/phase mới
hoặc Phase 6 DONE. CURRENT_STATE/TASKS/CHANGELOG đang có thay đổi và claim của
phiên trước; peer đang sống không có quyền bàn giao chúng, nên giữ nguyên các
file đó. Không commit/push, provider call hoặc mở phase khác trong batch này.

Trạng thái cuối: bounded technical cleanup/upload/app connection
**IMPLEMENTED / LOCAL_VERIFIED / INTEGRATION_VERIFIED**; build/install/launch đã
kiểm trên emulator. Ngôn ngữ và bản dịch **PARTIAL**; 6.918 nghĩa VI vẫn thiếu,
release vẫn chờ duyệt. Không tuyên bố toàn dataset hoặc Phase 6 DONE.
