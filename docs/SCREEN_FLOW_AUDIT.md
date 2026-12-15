# Kiểm tra giao diện và luồng màn hình — 2026-12-14

Phạm vi: yêu cầu kiểm tra của chủ dự án, trên working tree hiện tại có các sửa navigation chưa commit. Không sửa application/tests, không đổi Cloud, phiên đăng nhập, dữ liệu học tập hoặc mở/nghiệm thu phase. Đã đọc PROJECT_CONTEXT, AGENTS, CURRENT_STATE, ROADMAP, TASKS và checkpoint điều hướng.

## Kết luận

**PARTIAL**: đường Học tập → CEFR → học thẻ A1 → đóng → CEFR → Back trong giao diện → Học tập chạy được trên APK đang cài ở Pixel_7_Pro emulator. Không thấy tràn bố cục ở những màn vừa quan sát. Bản APK chưa được build lại trong lượt audit này; không suy thành kiểm chứng toàn bộ working tree hoặc thiết bị vật lý.

Đã quan sát tab Cá nhân với trạng thái chưa có lịch sử, chuyển từ Cá nhân sang Học tập thành công. Không đánh giá chất lượng nội dung, thuật toán SRS hoặc lưu kết quả học: không bấm nút tự đánh giá thẻ. Thao tác native Back qua toolbar của công cụ không thực hiện được vì tọa độ ngoài cửa sổ, vì vậy không đánh dấu native Back PASS. Một số capture ngay sau click còn là màn trước; đã đọc lại capture để xác nhận kết quả chuyển màn. Có input người dùng xen vào/cửa sổ bị che, nên không tiếp tục điều khiển desktop để mở rộng kết luận.

## Phát hiện

| Ưu tiên | Phát hiện | Bằng chứng / ảnh hưởng |
|---|---|---|
| P1 QA | Test Welcome lỗi thời | `test/features/ui_sizing_test.dart:52` đòi 3 `StitchBentoCard`; `OnboardingScreen` hiện dựng lợi ích bằng Container. 64 ca dừng ở assertion này, chưa thực hiện các assertion geometry tiếp theo. Không phải 64 lỗi layout đã chứng minh. |
| P1 QA | Test entry/login chưa theo cấu trúc chữ hiện tại | `entry_sizing_test.dart:66` tìm Text riêng “Tôi đồng ý với ”; `login_screen_test.dart:183` tìm Text riêng “Chính sách bảo mật”. `LoginScreen` dòng 287–298 dùng TextSpan và recognizer. 32 ca entry + 1 ca login dừng sớm; chưa xác nhận được chuỗi OAuth/consent/retry cuối cùng qua ca này. |
| P2 UX | “Từ vựng yêu thích” chưa mở thư viện | `profile_screen.dart:307` gọi `_libraryItem` chỉ truyền count, không truyền onTap; helper chỉ gắn hành động/mũi tên khi có callback. Hiện là hàng thống kê, nhưng nằm trong “Thư viện cá nhân” nên dễ được hiểu là đích mở. Phát hiện qua mã, chưa thử tap trên native. |
| P2 UX | Tên “Phát âm” chưa diễn đạt đúng màn đích | `learning_overview.dart` mục Phát âm trỏ `/dictation`; route mở `DictationLibraryScreen`. Cần làm rõ nhãn hoặc đích trong scope được chủ dự án yêu cầu tiếp theo. Chưa kiểm chứng màn đích native. |
| P2 QA | Analyze chưa sạch | 1 warning unused router tại `learning_navigation_flow_test.dart:365`; 3 infos braces tại test dòng 236 và `ai_tutor_chat_screen.dart:58,66`. Không tự sửa trong audit. |

## Lệnh và kết quả thực chạy

1. `flutter analyze --no-pub`: exit 1, **1 warning + 3 infos**, không analyzer error, 77.6 giây.
2. `flutter test --no-pub test/features/learning_navigation_flow_test.dart test/features/learning_roadmap_screen_test.dart test/features/login_screen_test.dart test/unit/authentication_state_test.dart -r expanded`: **43 PASS / 3 FAIL**. 16 navigation fixture và 27 authentication-state PASS; 2 roadmap FAIL do mặc định Cloud chưa khởi tạo Supabase trong fixture; 1 login FAIL như trên.
3. `flutter test --no-pub --dart-define=USE_CLOUD_CATALOG=false test/features/learning_roadmap_screen_test.dart test/features/login_screen_test.dart test/features/ui_consistency_test.dart test/features/ui_sizing_test.dart -r expanded`: **131 PASS / 65 FAIL**. Hai roadmap trước đó PASS với đúng cấu hình; 64 Welcome và 1 login FAIL như trên. Catalog/search/grammar và các ca sizing khác trong tập này PASS. Fixture không phải real Cloud/OAuth.
4. `flutter test --no-pub test/features/entry_sizing_test.dart test/features/profile_compact_test.dart test/features/edit_profile_compact_test.dart test/features/keyboard_sizing_test.dart -r expanded`: **51 PASS / 32 FAIL**, toàn bộ 32 entry FAIL ở finder trước các kiểm tra alignment phía sau. Profile/edit/keyboard PASS trong tập chọn. Log: `scratch/screen-flow-entry-current.log` (local).
5. `git diff --check`: PASS tại thời điểm kiểm tra trước cập nhật Markdown audit.

Lượt fixture bị treo không có output trong sandbox đã hủy, chạy lại ngoài sandbox mới có kết quả ở mục 3; không coi lượt hủy là PASS. `flutter devices` không thu được kết quả và đã hủy; emulator được nhận diện trực tiếp qua cửa sổ. Không cộng các lượt test thành số ca duy nhất vì có chạy lặp.

## Giới hạn và bước tiếp theo

Chưa chạy full suite/build mới, native IELTS/grammar/bốn skill/AI/Home đầy đủ, mạng lỗi→retry native, khôi phục tiến độ thật, Google OAuth mới, gửi AI, recording/audio hoặc thiết bị vật lý/web. Navigation fixture dùng `userRoutes` riêng và HTTP giả lập; authentication-state tests kiểm tra guard riêng, không thay thế production AppRouter end-to-end có backend thật. Không gọi provider hoặc phát sinh quota AI.

Ưu tiên tiếp theo: cập nhật finder/geometry tests theo UI hiện tại, chạy lại entry/login, sau đó smoke trên APK build từ đúng source cho các nhánh còn thiếu. Giữ UI-01/QA-01 PARTIAL và quyết định phase hiện hữu; audit không cấp nghiệm thu mới.
