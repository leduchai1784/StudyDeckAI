# Học thử Phase 4 trên máy phát triển

Từ thư mục gốc, dùng Flutter tương thích với pubspec.lock và Python 3.

```sh
flutter pub get
python3 tool/prepare_phase4.py
cd .dart_tool/phase4_web
flutter pub get --offline
flutter run --no-pub --debug --no-web-resources-cdn -d chrome -t lib/main_phase4.dart --dart-define-from-file=../phase4-debug.json
```

Runner web cục bộ dùng cùng source màn Học tập, adapter và widget của app, chỉ đăng ký các dependency cần cho preview. Chạy lại script sau khi sửa source. Trên máy chưa có Flutter web artifacts, chạy `flutter precache --web` trong lúc còn mạng.

Sau khi chuẩn bị SDK, dependencies và gói dữ liệu, có thể ngắt Internet. Trong màn **Học tập**, chọn **Học thử Phase 4 · offline**, mở một trong hai unit rồi chọn bài. Điểm khởi động riêng dùng màn Learning của app và bỏ qua khởi tạo tài khoản, Supabase, provider và tiến độ. Khi chạy app thông thường với cùng define trong debug, lối vào cũng xuất hiện tại tab Học tập.

Script đọc Git object ở commit `a5ea47a3b5f2b6cf417f9af786fd8cdee5591502`. Nếu thiếu, nó fetch đúng SHA từ GitHub. File sinh ra nằm trong `.dart_tool/`, ngoài assets và ngoài Git. Build mặc định dùng `lib/main.dart` và không truyền file define. Adapter chỉ chấp nhận SHA-256 của bản chiếu đã duyệt trong mã. Khi sửa bản chiếu phải kiểm tra lại nội dung trước khi đổi fingerprint.

Mỗi bài có mục tiêu và hoạt động. Gói có từ vựng, ngữ pháp, đoạn đọc và đề nói/viết. Hai bài nghe có hoạt động chuẩn bị và thông báo thiếu audio. Phần hỏi đáp có chấm, transcript, lời giải và hướng dẫn người chấm được loại khỏi gói. Học liệu vẫn là bản nháp chờ duyệt.

```sh
# Từ thư mục gốc của repo
python3 -m unittest discover -s tool -p test_prepare_phase4.py -v
flutter test test/features/phase4_pilot_test.dart
flutter test --dart-define-from-file=.dart_tool/phase4-debug.json test/features/phase4_pilot_test.dart
flutter analyze
```
