# Chạy thử Flutter Web trên máy

Phạm vi: cấu hình và kiểm tra bản Web của ứng dụng hiện có. Không triển khai
hosting, thay đổi Supabase Cloud hoặc mở phase mới.

## Khởi động

Yêu cầu Flutter và Chrome đã cài, `flutter` có trong PATH. Từ thư mục dự án:

```cmd
tool\run_web.cmd
```

Script tự chuyển đến thư mục gốc, chạy Chrome tại `http://localhost:7357` và giữ
mã thoát của Flutter. Có thể truyền thêm tham số Flutter sau tên script.
Giữ terminal đang chạy; `r` hot reload, `R` hot restart, `q` dừng.
Trong VS Code, chọn **StudyDeck AI — Web (localhost:7357)** rồi F5.
Các cờ Flutter nằm trong `toolArgs` theo
[Dart Code launch configuration](https://dartcode.org/docs/launch-configuration/).

Lệnh tương đương:

```cmd
flutter run -d chrome --web-hostname localhost --web-port 7357
```

Để dùng trình duyệt đang mở, chạy server rồi tự truy cập URL:

```cmd
flutter run -d web-server --web-hostname localhost --web-port 7357
```

Nếu port bị chiếm, dừng terminal Web cũ hoặc chọn port khác bằng lệnh Flutter
trực tiếp và cập nhật redirect URL tương ứng. Dùng nhất quán `localhost`, không
đổi qua `127.0.0.1` vì đây là origin khác đối với dữ liệu trình duyệt/OAuth.

## Google OAuth

Web gửi `redirectTo` về origin hiện tại, không đưa query/fragment của callback
vào redirect mới. Android vẫn dùng `studydeckai://login-callback`.

Nếu đăng nhập trả về website khác, kiểm tra trên Supabase Dashboard của dự án
**StudyDeckAI / sxrbxlsuuqidjrpgzxwb**:

1. Authentication → URL Configuration → Redirect URLs.
2. Thêm chính xác `http://localhost:7357/` nếu chưa có, rồi lưu.
3. Giữ nguyên Site URL và các URL Android/production hiện có.

Đây là bước Dashboard để chủ dự án thực hiện nếu cần; đợt cấu hình local này
không thay đổi Cloud. Google provider tiếp tục dùng callback Supabase hiện có;
không tạo OAuth secret/client mới trong Flutter. Xem
[Supabase Redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls).

Browser có phiên đăng nhập, khảo sát nháp và tiến độ lưu cục bộ riêng với Android.
Chỉ dữ liệu đã được dịch vụ hiện có xác nhận đồng bộ mới có thể dùng liên thiết
bị; không suy ra rằng local storage trên emulator tự xuất hiện trên Web.

## Cấu hình và giới hạn

- Giữ `record` 5.x và interface 1.2.0 hiện có; ghim `record_web` 1.1.9 tương
  thích. Bản 1.3.0 được giải trước đó đòi API `streamBufferSize` không tồn tại
  trong interface bị ghim. Không nâng cả bộ native recorder trong tác vụ này.
- Metadata Web dùng tên StudyDeck AI, tiếng Việt và token tím `#5145E5` hiện có.
  Giữ các icon/assets hiện có.
- Build dùng JavaScript mặc định (`flutter build web`). Wasm chưa được xác nhận;
  dry-run đang cảnh báo cast JS interop trong `flutter_tts`.
- Những màn ghi âm/upload còn dùng `dart:io`/file tạm native chưa được chuyển
  sang browser Blob. Build Web không chứng minh các luồng này hoạt động.
- Không bật/bỏ qua auth, consent, RLS hay các cổng AI hiện có. Không gọi provider
  thật để kiểm tra giao diện. Full-suite và toàn bộ tính năng không mặc nhiên
  được nghiệm thu từ smoke test Web.

## Kết quả kiểm tra

Ngày 2026-12-17, với dependency cuối cùng (`record_web` 1.1.9):

- `flutter pub get`: PASS; lockfile chỉ thay phiên bản `record_web` so với đầu
  tác vụ. Giữ nguyên interface/native recorder.
- `flutter build web --no-pub`: PASS /46.2s; có cảnh báo Wasm của TTS nêu trên.
- `tool\run_web.cmd --no-pub`: Flutter mở Chrome debug, kết nối debug service,
  chạy `main`, log Supabase khởi tạo thành công. `http://localhost:7357` trả
  HTTP200 và title StudyDeck AI. Phiên Chrome này sau đó kết thúc. Đã chạy server
  độc lập bằng `flutter run -d web-server --no-pub --web-hostname localhost
  --web-port 7357` (34s), xác nhận lại HTTP200 và để chạy cho chủ dự án thử.
  Server này không phụ thuộc cửa sổ Chrome; dùng launcher Chrome cho lần phát
  triển tiếp theo sau khi dừng server cũ.
- `flutter analyze --no-pub`: PASS, no issues /135.0s.
- Hai test file hiện có `login_screen_test.dart` và
  `speaking_and_writing_upload_test.dart`: 4 PASS /7s trên VM; đây là kiểm tra
  hồi quy bằng fixture, không phải OAuth thật hay kiểm tra mic/upload trên Web.
- JSON manifest/VS Code parse PASS; `git diff --check` PASS; secret scanner
  working tree không có phát hiện.
- Thử chạy một test widget sẵn có bằng `flutter test --no-pub --platform chrome
  test/features/ai_chat_layout_test.dart --plain-name "Prompt cards prefill
  editable text and mode without sending" --reporter expanded`: kẹt ở loading
  trong vài phút, đã chủ động dừng (exit1); chưa có assertion nào được xác nhận.
  Đây là giới hạn kiểm thử browser hiện tại, không được ghi là PASS.

Chưa kiểm tra Google OAuth thật/allowlist Cloud, ghi âm/upload, đầy đủ catalog
hoặc đồng bộ liên thiết bị. Kênh native screenshot và browser automation host
đều unavailable; chưa quan sát ảnh giao diện Chrome thực tế. Log startup/HTTP
không được coi là nghiệm thu đầy đủ giao diện hay toàn bộ tính năng Web.
