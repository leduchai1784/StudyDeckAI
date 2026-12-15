# Rà soát dung lượng APK và file ngoài runtime — 2026-12-15

Phạm vi: đọc cấu hình, đo ZIP của APK có sẵn, thống kê ổ đĩa và đồ thị import từ `lib/main.dart`. Không sửa ứng dụng, xóa file, build lại, cài app, thao tác Cloud hay Git. Các thay đổi chưa commit được giữ nguyên. Đây là báo cáo audit cục bộ, không mở/hoàn thành phase.

## Kết quả đo APK

Đơn vị MiB = 1.048.576 byte; dung lượng ZIP là kích thước entry đã nén/lưu, không phải dung lượng cài đặt.

| Artifact | Byte | MiB | Thời điểm file |
|---|---:|---:|---|
| `build/app/outputs/flutter-apk/app-debug.apk` | 194.204.532 | 185,21 | 15/12/2026 21:09 |
| `build/app/outputs/flutter-apk/app-release.apk` | 70.740.787 | 67,46 | 04/12/2026 14:45 |

Release cũ không đại diện mã nguồn hiện tại; không dùng hai artifact để khẳng định mức tiết kiệm của cùng một revision.

Thành phần APK debug đã đo:

| Nhóm | MiB trong ZIP |
|---|---:|
| Native `lib/arm64-v8a/` | 51,66 |
| Native `lib/x86_64/` | 38,33 |
| Native `lib/armeabi-v7a/` | 31,68 |
| `assets/flutter_assets/kernel_blob.bin` | 26,15 |
| `assets/flutter_assets/isolate_snapshot_data` | 4,20 |
| Toàn bộ `classes*.dex` | 6,43 |
| Assets do project cung cấp: ảnh, font, JSON… | 0,79 |

Ba kiến trúc native cộng lại 121,67 MiB. Riêng ba bản `libflutter.so` là 106,87 MiB. `lib/arm64-v8a/libVkLayer_khronos_validation.so` thêm 14,53 MiB. Debug kernel/snapshot cộng khoảng 30,35 MiB; đây là nguyên nhân chính cùng việc gộp nhiều ABI. Assets học liệu không phải phần nặng chính.

Tổng payload entry ZIP là 160,98 MiB; phần chênh với toàn file là 24,23 MiB, gồm overhead/khoảng trống đóng gói. Chưa phân tích nguồn gốc từng khoảng trống; không quy toàn bộ phần này cho mã ứng dụng hoặc dữ liệu.

Release cũ cũng gộp cả ba ABI, native chiếm 64,20 MiB trong tổng 67,46 MiB. Vì thế chỉ chuyển debug sang release vẫn chưa loại bỏ chi phí gộp kiến trúc.

## File không nằm trong APK Android

| Đường dẫn | Dung lượng đo trên ổ | Vai trò và xử lý |
|---|---:|---|
| `build/` | 4.181,66 MiB | Sản phẩm build/cache trung gian; có thể tạo lại, nhưng phải giữ APK/bằng chứng cần dùng và tránh dọn khi build đang chạy. |
| `.dart_tool/` | 2.529,37 MiB | Cache/cấu hình sinh bởi Dart/Flutter; có thể tạo lại bằng công cụ. |
| `scratch/` | 3.716,05 MiB | Dữ liệu nguồn, log, bản sao APK, môi trường thử nghiệm, worktree và backup; cần phân loại riêng, không xóa cả thư mục. |
| `android/.gradle/`, `tool/__pycache__/`, `backend/**/__pycache__/` | Chưa đo riêng | Cache công cụ; không phải runtime APK. |
| `docs/` | 51,04 MiB | Báo cáo, hướng dẫn, bằng chứng kiểm thử. |
| `test/`, `integration_test/` | 0,37 MiB cộng lại | Kiểm thử, không cần trên thiết bị chạy bản app chính. |
| `tool/` | 8,29 MiB | Script import/export/audit; giữ cho vận hành và tái lập dữ liệu. |
| `backend/`, `supabase/` | 0,33 MiB cộng lại | Mã/cấu hình server và migration, không đóng gói vào APK nhưng có liên quan hệ thống. |
| `web/`, `windows/`, `ios/` | Khoảng 0,16 MiB cộng lại | Các nền tảng khác; không làm APK Android tăng dung lượng. |
| `.git/`, `.agents/`, `.idea/`, `.vscode/` | Không cộng vào APK | Lịch sử, phối hợp và cấu hình công cụ; không coi là rác để xóa. |
| Các báo cáo `.md`, `IELTS_CHO_GIANG_VIEN_DUYET.csv`, `SUPABASE_CONTENT_AUDIT.json`, `supabase_seed_eduwords.sql`, `supabase_seed_grammar.sql` ở root | Chưa đo riêng | Tài liệu/dữ liệu phục vụ quản trị, không được khai báo là Flutter asset. |

Ba thư mục `build/` + `.dart_tool/` + `scratch/` cộng khoảng 10,18 GiB. Dọn chúng giúp ổ đĩa, không trực tiếp giảm kích thước APK được build từ cùng cấu hình.

Chi tiết đáng chú ý trong `scratch/`:

- `scratch/worktrees/`: 2.802,55 MiB. `git worktree list` xác nhận ba worktree `dataset`, `phase3-6-handover`, `screenshot-ui`; không xóa bằng thao tác thư mục thông thường.
- `scratch/ui-sizing-symmetry-normal.apk`, `scratch/ui-sizing-entry-normal.apk`: mỗi file khoảng 185,21 MiB, là bản APK riêng ngoài artifact chính.
- `scratch/expanded-vocab/`: 302,86 MiB; `scratch/vocab_cefr/`: 51,20 MiB; `scratch/vocab_by_topic/`: 32,11 MiB. Đây là dữ liệu nguồn/công cụ, không phải assets đang đóng gói.
- `scratch/backups/`: giữ riêng tư và bảo toàn; không đưa vào Git/assets.

## Assets và mã cũ cần phân biệt

`pubspec.yaml:75` khai báo cụ thể các JSON được bundle; không khai báo toàn bộ `assets/data/`. Kiểm tra trực tiếp APK debug xác nhận bốn file sau không có trong bundle hiện tại:

- `assets/data/grammar_lessons.json`: 7,064 MiB.
- `assets/data/dictation_archive_lessons.json`: 1,573 MiB.
- `assets/data/reading_tests.json`: 0,784 MiB.
- `assets/data/grammar_sample_cluster.json`: khoảng 0,002 MiB.

Các file trên vẫn được tooling/test/nguồn cũ tham chiếu, nên không kết luận có thể xóa. Release ngày 04/12 còn chứa ba ngân hàng Grammar/Dictation/Reading; không dùng artifact cũ này thay bản phát hành đã kiểm tra ranh giới dữ liệu hiện tại.

Đồ thị import/export/part tĩnh từ `lib/main.dart` tại thời điểm rà soát có 153 file tới được và 83 Dart file ngoài đồ thị. Ví dụ: các `cambridge_*_mock_data.dart` trong Listening, `listening_mock_data.dart`, `dictation_archive_repository.dart`, dữ liệu Reading cũ, `document_service.dart`, `recommendation_service.dart`, `subscription_service.dart`. Đây là ứng viên rà soát mã cũ; không phải chứng nhận xóa an toàn. File có thể được test/tool dùng, phục vụ công việc đang dang dở hoặc entry point khác. Không suy ra mức tiết kiệm APK từ kích thước mã nguồn ngoài đồ thị.

Không thấy import trực tiếp `google_fonts`, `dio`, `cupertino_icons` trong `lib/` mặc dù được khai báo ở pubspec. Có thể đánh giá bỏ dependency trực tiếp sau khi rà soát toàn bộ entry point và dependency bắc cầu. Chưa đổi dependency hoặc đo mức giảm. Không kỳ vọng việc này giải quyết phần 121,67 MiB native/debug nói trên.

## Hướng giảm dung lượng

Ưu tiên build release tách ABI cho bản chia sẻ/cài thực tế:

```powershell
flutter build apk --release --split-per-abi
```

Chọn APK đúng thiết bị; `arm64-v8a` dành cho thiết bị ARM64, `x86_64` dành cho thiết bị tương ứng. Nếu chỉ cần ARM64:

```powershell
flutter build apk --release --target-platform android-arm64
```

Đo một build mới để biết con số thực tế; chưa build nên không cam kết APK sẽ còn bao nhiêu MiB. Muốn phân tích sâu mã release:

```powershell
flutter build apk --release --target-platform android-arm64 --analyze-size
```

Không sửa Gradle hay xóa asset để thực hiện audit này. Cấu hình release hiện dùng debug signing (`android/app/build.gradle.kts:37`); đây là giới hạn phát hành hiện tại, không phải nguyên nhân chính làm APK nặng.

## Kiểm chứng và giới hạn

- Đọc ZIP bằng Python `zipfile`: đã đo entry/compressed size/ABI, không chạy APK.
- Thống kê file bằng filesystem; số liệu logic, không phải dung lượng block thực chiếm trên ổ.
- `python -B tool/check_assessment_boundary.py`: PASS, không có ngân hàng đáp án thuộc danh sách kiểm tra trong đồ thị production hoặc manifest; file nguồn được bảo toàn.
- Không chạy analyze/test/build vì không sửa ứng dụng. Source có thể đang được phiên khác thay đổi; đồ thị import là snapshot, không xác nhận toàn bộ mã hiện tại khớp APK lúc 21:09.
- Lệnh trợ giúp Flutter được thử nhưng không trả kết quả trong thời gian chờ; không coi là kiểm chứng build hay kích thước dự kiến.
- Herdr discovery gặp lỗi quyền truy cập server; không điều khiển peer, sửa state của peer hay các tài liệu tổng hợp đang có chủ sở hữu.
