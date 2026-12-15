# Chỉnh trực tiếp giao diện Flutter — 2026-12-14

## Chỉnh lại hướng thị giác sau phản hồi chủ dự án

Chủ dự án không chấp nhận kết quả tăng kích thước/spacing trước đó và yêu cầu tham khảo app học tiếng Anh thực tế. Đây là phản hồi **chưa nghiệm thu thị giác**, dù các test trước đã PASS. Đã tra nguồn chính thức và chọn tham chiếu theo vai trò:

- [Busuu Study Plan](https://www.busuu.com/en/english/personalized-study-plan-busuu-premium): phân tách mục tiêu CEFR, thời gian học và tiến độ; tham chiếu bố cục học có cấu trúc.
- [ELSA Speak mới](https://blog.elsaspeak.com/en/discover-the-new-elsa-speak-experience/): tách Coach, AI Chats, Discover và Progress; tham chiếu nhóm công cụ AI.
- [Duolingo English exercises](https://blog.duolingo.com/how-duolingo-teaches-english/): màn bài tập tập trung vào câu hỏi và lựa chọn.

Đây là tham chiếu tổ chức/hành vi, không sao chép logo, hình minh họa, CSS hoặc bộ giao diện của bên thứ ba. Giữ logo/màu StudyDeck và dịch vụ hiện có.

Thay đổi trực tiếp trong app:

- Giảm heading chung về 24; bỏ eyebrow viết hoa và các câu quảng bá thêm ở Learning/AI/Profile/summary. Card Learning dùng icon 40 và typography gọn hơn.
- Login đưa nút đóng cùng hàng brand; các liên kết chính sách Wrap cạnh nhau khi đủ chỗ, có thể xuống hàng ở chữ lớn; vẫn là TextButton cao tối thiểu 48. Giữ nguyên điều kiện consent và Google.
- Survey dùng icon 32, title 14, mô tả 12 theo type scale hiện có; card cao tự nhiên, tối thiểu 72. Không kéo tất cả card cao bằng lựa chọn dài nhất. Đây là điều chỉnh chủ động thay yêu cầu geometry của lần sizing trước sau phản hồi thị giác mới; nội dung vẫn đầy đủ, không giới hạn dòng/cắt chữ.
- Nút “Tiếp tục” toàn chiều ngang vùng đọc, cố định dưới vùng cuộn và nằm trong SafeArea; ở tablet vẫn cùng mép với câu hỏi. Bước tiến trình dùng nhãn ngắn theo bước thay hai dòng đếm trùng nghĩa.
- `entry_sizing_test.dart`: thay assertion chiều cao bằng nhau bằng kiểm tra card tối thiểu 72, choice dài tự lớn hơn choice ngắn; giữ alignment/width/gap/overflow, thêm nút Tiếp tục trong viewport. Không bỏ auth/draft assertions.

Đã xem ảnh raster từ **widget Flutter thực**, không tạo mockup Figma: Welcome, login sheet qua router thật, goal/level/time/referral. Nguồn ảnh dùng fixture local, Be Vietnam Pro, Material Icons và logo thật; Google image được precache trước chụp. Nhìn ảnh đã phát hiện và sửa nút sticky bị co ngang trong lượt trung gian. Ảnh sau nằm ở `scratch/entry-after-{welcome,login,goal,level,time,referral}.png`; chỉ là visual harness, không phải chứng nhận native/backend.

Regression cuối **207 PASS**, gồm nhóm entry/auth 189 và main-tab responsive 18. Analyzer cuối: 0 errors, **1 warning/3 infos kế thừa**, không warning mới. Helper chụp ảnh đặt tại `test/visual_review/entry_visual_review_test.dart`, chỉ chạy khi bật `CAPTURE_ENTRY_UI=true`, mặc định skip để không ghi PNG trong regression thông thường. Log: `scratch/visual-refinement-tests.log`, `visual-refinement-analyze-final.log` và `visual-refinement-captures.log`.

APK cuối build thành công sau một lần Gradle tự retry tải artifact mạng, `adb install -r` Success; app mở Welcome quan sát được. Thao tác tiếp sang khảo sát bị input/cửa sổ người dùng xen vào nên không đánh dấu native survey cuối PASS; không tự điền khảo sát, khai báo tuổi hoặc đăng nhập thay người dùng. Những kiểm chứng native của bản trước ở phần dưới không được suy sang revision mới. Chưa chạy full suite hoặc có owner acceptance; UI-01 vẫn PARTIAL.

## Bổ sung Welcome / đăng nhập / khảo sát theo nhắc lại của chủ dự án

Chủ dự án yêu cầu hoàn tất cả entry flow, không chỉ bốn tab. Đã sửa trực tiếp:

- `onboarding_screen.dart`: dùng lại `StitchBentoCard` cho ba lợi ích, thống nhất typography/icon/spacing với app; giữ logo, minh họa và hai CTA.
- `login_screen.dart`: thêm brand header và tiêu đề nhất quán; chuyển liên kết chính sách từ TextSpan sang TextButton riêng có vùng chạm tối thiểu 48, hỗ trợ focus/semantics rõ. Hai checkbox vẫn mặc định false, điều kiện bật Google/consent và cách xử lý OAuth/cancel/session không đổi. Bỏ recognizer đã được thay thế bằng button callbacks.
- `survey_step_layout.dart`: bốn màn mục tiêu/trình độ/thời gian/nguồn biết đến dùng header chung, icon có nền riêng 48px; cập nhật phép đo chiều cao theo icon mới, giữ các card cùng nhóm cao bằng nhau và tự giãn theo nội dung/cỡ chữ. Không sửa câu trả lời, mặc định lựa chọn, draft hoặc navigation của các màn.
- `survey_progress_header.dart`: thống nhất bo góc và thanh bước 8px.
- `survey_summary_screen.dart`: header tổng kết đồng bộ, vẫn trình bày câu trả lời thật và phân biệt tự đánh giá với kiểm tra trình độ.
- `login_screen_test.dart`: sửa duy nhất nhãn entry đăng xuất cũ “Đăng Xuất Tài Khoản” thành “Đăng xuất” đúng UI hiện tại; giữ toàn bộ assertion về auth/consent/draft/idempotency/isolation.

Kiểm chứng cuối: `flutter test --no-pub test/features/login_screen_test.dart test/features/entry_sizing_test.dart test/features/ui_sizing_test.dart test/unit/authentication_state_test.dart -r expanded` → **189 PASS**, exit 0. Bao gồm Welcome/entry/survey matrix 320–800px, text 100–200%, DPR 1/3.5 ở Welcome; chuỗi khảo sát, Google callback giả lập, đọc policy, consent, retry/sync conflict và bảo toàn draft. Lượt trước có 188 PASS/1 FAIL tại nhãn đăng xuất cũ; sau sửa nhãn, cả test riêng và toàn nhóm đều PASS. Không bỏ assertion hoặc mô phỏng là OAuth thật.

Formatter 5 source files + test PASS; `git diff --check` PASS. Analyze sau thay đổi: 0 errors, 1 warning/3 infos kế thừa như phần dưới. APK debug build PASS (53.9s), `adb install -r` Success, mở Welcome và **Welcome → Bắt đầu ngay → khảo sát mục tiêu** quan sát trực tiếp trên emulator. Chưa bấm Tiếp tục hoặc điền câu trả lời vào draft thật; chưa thao tác Google/khai báo tuổi trên native. Login và ba bước khảo sát còn lại/tổng kết được kiểm tra qua widget/router fixture, chưa đánh dấu toàn bộ native flow DEVICE_VERIFIED. App được để ở màn khảo sát mục tiêu để chủ dự án xem.

Logs local: `scratch/entry-refresh-tests-final.log`, `entry-refresh-login.log`, `entry-refresh-analyze.log`, `entry-refresh-build.log`. Bộ test Welcome/entry/login từng được báo lỗi thời trong audit nay đã PASS trong nhóm nêu trên; nhận định chưa sửa ở phần bàn giao trước bên dưới là lịch sử. Chưa chạy full suite hoặc nghiệm thu toàn phase.

## Phạm vi và kết quả

Chủ dự án xác nhận không cần bước vẽ prototype riêng. Đã chuyển từ Figma/MagicPath sang chỉnh trực tiếp Flutter; không coi bản thiết kế là điều kiện bắt buộc. Lát đầu **IMPLEMENTED / LOCAL_VERIFIED**, APK build/install PASS; chưa nghiệm thu toàn bộ UI hoặc mở phase nghiệp vụ. Giữ các sửa navigation và các file đang được thay đổi bởi công việc khác.

- `lib/app/theme.dart`: primary #5145E5, primaryDark #3730A3, tint #EEEBFF, nền #F8F9FC, chữ #191936; aliases dùng chung token. Không sửa asset logo/font.
- `lib/shared/widgets/learning_ui.dart`: `LearningPageHeader` dùng cho bốn tab; `LearningSection` xếp action xuống dưới tiêu đề khi màn nhỏ/chữ lớn, sửa tràn ngang 40px phát hiện ở Home 320px/200%.
- `lib/features/learning/widgets/learning_overview.dart`: header, icon/card dễ đọc hơn, IELTS toàn chiều ngang, grid kỹ năng dùng bố cục icon phía trên chữ. Giữ nguyên route/callback/search/retry của working tree trước task.
- `lib/features/home/screens/home_screen.dart`, `lib/features/profile/screens/profile_screen.dart`, `lib/features/ai_tutor/widgets/ai_center_overview.dart`: tiêu đề và nhịp khoảng cách thống nhất. AI Tutor dùng Expanded để giữ nội dung; Agent/Recommendation ghi “Chưa khả dụng”. Giữ xử lý gửi AI, mục tiêu, tiến độ, dữ liệu và auth.
- `test/features/main_tab_presentation_test.dart`: 18 ca responsive cho Learning/AI/Home ở 320, 390, 800px × chữ 100%, 200%; Home dùng fixture tên dài/chưa học, Learning kiểm tra search empty→retry. Không tạo kết quả học trong production.

Không triển khai engine Recommendation/RAG/Agent, dark theme toàn ứng dụng hoặc các module mới trong lát này. `AppTheme.darkTheme` vẫn là compatibility alias light; không tuyên bố hỗ trợ dark mode hoàn chỉnh. Không commit/push/deploy/Cloud migration/provider request.

## Kiểm chứng thực chạy

| Kiểm tra | Kết quả |
|---|---|
| `dart format` 6 Dart source + test mới | PASS |
| `git diff --check` | PASS; có thông báo LF→CRLF ở file, không phải diff error |
| Matrix lần đầu | 17 PASS / 1 FAIL, Home 320px/200% tràn ngang |
| Matrix sau sửa LearningSection | 18 PASS |
| Regression cuối: matrix, navigation, profile/edit, keyboard, AI unavailable | **86 PASS**, exit 0 |
| `flutter analyze --no-pub` cuối | 0 errors, 1 warning + 3 infos kế thừa; exit 1 |
| `flutter build apk --debug --no-pub` cuối | PASS, 50.9 giây |
| `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk` | Success; không clear data/uninstall |
| Mở `com.example.studydeck_ai/.MainActivity` và quan sát emulator | Welcome render, logo và CTA hiển thị; không đăng nhập thay chủ dự án |

Regression cuối:

```text
flutter test --no-pub test/features/main_tab_presentation_test.dart test/features/learning_navigation_flow_test.dart test/features/profile_compact_test.dart test/features/edit_profile_compact_test.dart test/features/keyboard_sizing_test.dart test/features/ai_unavailable_screen_test.dart -r expanded
```

Logs local trong `scratch/`: `direct-ui-tests-final.log`, `direct-ui-matrix.log`, `direct-ui-analyze-final.log`, `direct-ui-build-final.log`. Không cộng lượt matrix/chạy trước thành số ca duy nhất.

Lint kế thừa từ audit trước thay đổi: `ai_tutor_chat_screen.dart:58,66` braces infos; `learning_navigation_flow_test.dart:236` braces info và `:365` unused router warning. Không thay mã/test ngoài scope chỉ để làm analyze xanh.

## Giới hạn native và bước xem kết quả

APK hiện không có phiên đăng nhập hợp lệ và mở Welcome. Script native chỉ đọc/chuyển tab (`scratch/direct_ui_smoke.py`) gặp null accessibility root ngay bước đầu, chưa tap tab hoặc chụp được ảnh; không đánh dấu bốn tab DEVICE_VERIFIED. Capture sau đó qua Computer Use cho thấy Welcome. Không thay đổi settings/mạng hoặc gửi câu hỏi AI để vượt bước này.

Chủ dự án có thể đăng nhập Google trên emulator rồi xem Trang chủ/Học tập/AI/Cá nhân. Kiểm chứng bốn tab native sau đăng nhập, backend thật, thiết bị vật lý, web và dark mode toàn ứng dụng còn chưa chạy. Test widget/router dùng fixture không thay thế các kiểm chứng này. Full suite chưa chạy; các test Welcome/entry/login lỗi thời được ghi ở [audit](SCREEN_FLOW_AUDIT.md), chưa được coi là đã sửa.

## Công cụ thiết kế

Figma đã kết nối; file/tokens/styles được giữ, không tạo thêm màn hình sau khi chủ dự án bỏ bước vẽ. MagicPath project cũ không có revision hoàn tất/không khôi phục được live code session; không xóa/tạo bản thay thế tự động. Hai công cụ không phải dependency để chạy app. [Đặc tả tham chiếu](UI_REDESIGN_BRIEF.md).
