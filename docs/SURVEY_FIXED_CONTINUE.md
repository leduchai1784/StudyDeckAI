# Cố định nút Tiếp tục — 2026-12-16

## Owner yêu cầu nâng nút — điều chỉnh cuối

Khoảng đáy hiện là40px cộng safe-area hệ thống, thay cho minimum24px trước đó.
Tại390×844/inset20, mép nút ở784px (nâng36px); ảnh goal đã xem, toàn bộ lựa chọn
vẫn hiển thị. Một visual capture PASS; giữ footer chung để nút hoàn thành ngang
các bước. Không chạy lại suite rộng cho thay đổi spacing này.

## Visual refinement sau phản hồi owner — mới nhất

Bỏ spacer64px dưới nút và padding đáy đổi tại840px (16/40px). Footer hiện
dùng top16px, đáy safe-area tối thiểu24px, lề ngang theo page token. Cả bốn bước
và kết quả vẫn dùng chung footer. Khoảng trống không còn buộc lựa chọn phải
cuộn thêm chỉ để nhường chỗ cho spacer. Không thay màu, font, card hoặc handler.

Đã chụp và xem đủ4 ảnh dùng font app tại390×844 trong scratch/survey-fixed-*.png;
4 capture PASS. Kiểm gọn file layout27 PASS, analyzer sạch7,4s. Ảnh là local
Flutter raster, không phải native traversal; các kết quả batch trước là lịch sử.

## Căn ngang nút hoàn thành — cập nhật mới nhất

Owner xác nhận căn cùng vị trí theo chiều dọc. Bốn bước và màn kết quả dùng
chung `SurveyActionFooter`, cùng safe area, keyboard inset, lề và khoảng đáy.
Nút hoàn thành được đưa khỏi nội dung cuộn; chú thích tài khoản/lỗi vẫn cuộn
cùng nội dung. Không đổi xử lý lưu, điều kiện enable/loading hay điều hướng.

LOCAL_VERIFIED: 80 tests PASS (onboarding layout/flow), bao gồm so sánh rect
của hai nút trên ba kích thước sáng/tối, kiểm chữ2×/320px và keyboard.
Analyzer sạch5,3s; scoped diff check PASS. Chưa đi thủ công native.

## Điều chỉnh mới nhất — nâng nút lên

Owner yêu cầu nâng nút lên để giảm khoảng trống giữa nội dung và CTA. Tăng
khoảng đáy40px trên màn cao từ840px,16px trên màn nhỏ; bốn bước vẫn cùng vị trí
trong mỗi viewport. Bỏ trailing scroll padding12px riêng màn nhỏ để các lựa chọn
360×800 vẫn vừa, không đổi font/card/handler. Final92regressionsPASS7s, analyzer
sạch9,5s; assertion hình học cập nhật theo vị trí mới. APK buildPASS25,1s,
install-rSuccess emulator-5554 giữ dữ liệu; peer source reread không có blocker.

Owner yêu cầu nút Tiếp tục ở cùng vị trí trên các màn khảo sát. Chỉ sửa
`lib/shared/widgets/survey_step_layout.dart`: tách CTA hiện có khỏi nội dung
cuộn, đặt trong `Scaffold.bottomNavigationBar`. Footer dùng cùng chiều rộng và
lề với các lựa chọn, giới hạn reading width; SafeArea giữ nút trên vùng điều
hướng hệ thống, viewInsets đẩy nút lên trên bàn phím. Nội dung phía trên vẫn cuộn
được trên màn nhỏ/chữ lớn. Không đổi controller, câu trả lời, thứ tự bốn bước,
điều kiện enable/loading, draft, Back, OAuth hoặc Cloud.

`onboarding_goal_layout_test.dart` kiểm cùng mép đáy nút tại360×800,390×844,
412×915, light/dark; nút thẳng hàng hai bên với lựa chọn, lựa chọn không nằm sau
footer. Ở280/320px và chữ2×, scroll từng lựa chọn không làm thay đổi rect của nút.
Các test survey hiện có kiểm keyboard280px, text1×/2×, tablet800×1280, Back và
khôi phục draft.

Final **96 tests PASS**:92 regression/layout tests và4 captures dùng font app.
Đã xem ảnh goal/time; chụp riêng time1PASS bổ sung để xác nhận artifact. Ảnh là
local test raster, chưa phải native traversal. Lượt đầu90PASS/2keyboardFAIL do
footer chưa tính keyboard inset; đã sửa và chạy lại. Visual review phát hiện
footer intrinsic-width; đã giữ lại full width và thêm horizontal assertions.

Analyzer sạch4,0s, formatter/diffPASS, working-tree secret scan0. Peer chỉ đọc
source không có blocker về scroll/safe-area/keyboard hoặc state guards.
Debug APK buildPASS18,0s, install-rSuccess emulator-5554 giữ dữ liệu, APK secret
scan0; cold launch Status:ok / WaitTime6.466ms. Chưa đi thủ công bốn màn khảo sát
trên native trong batch này. Shared CURRENT_STATE/TASKS/
CHANGELOG đang có claim khác nên giữ nguyên; report riêng này ghi bounded
UI-01/QA-01, không mở phase/task mới hoặc tuyên bố phase DONE.

Không Cloud write, provider call, reset dữ liệu, commit/push hoặc thay auth flow.
