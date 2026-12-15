# Checkpoint — viết lại Design System / onboarding

> **Đã tiếp tục sau lệnh “tiếp tục” — foundation LOCAL_VERIFIED, chờ owner nghiệm thu.** Analyzer sạch; full suite 1,325 PASS / 0 FAIL / 7 SKIPPED; 12 ảnh Light/Dark capture PASS; APK build/install PASS. Nội dung bên dưới là snapshot lúc tạm dừng, không còn mô tả source hiện tại. Component canonical và theme picker/persistence đã hoàn thiện; xem [DESIGN_FOUNDATION_REPORT.md](DESIGN_FOUNDATION_REPORT.md) cho file, lệnh, bằng chứng và giới hạn. Onboarding 6 bước vẫn chưa bắt đầu; không chạy lại các script codemod từ checkpoint. Báo cáo trạng thái chung được bàn giao cho Codex backend theo ranh giới phối hợp.

Ngày lưu: 2026-12-14, Asia/Saigon. **Dừng theo yêu cầu chủ dự án “hết token rồi, lưu tiến trình”.** Không tiếp tục sửa source hoặc chạy kiểm thử sau checkpoint. Nhánh hiện tại: `fix/learning-navigation`. Tất cả thay đổi vẫn ở working tree, chưa commit/push.

## Yêu cầu mới nhất, có thẩm quyền

- Chủ dự án muốn **viết lại giao diện và luồng onboarding theo đặc tả mới**, không tiếp tục vá giao diện cũ. Giữ phần Auth/Supabase/dữ liệu đang hoạt động để kết nối vào UI mới. Không làm prototype riêng bằng Figma/MagicPath làm điều kiện bắt buộc.
- Làm Design Foundation trước; chỉ sang Authentication/Onboarding sau khi foundation đạt acceptance. Không tuyên bố DONE từ implementation hoặc mock tests.
- Giữ roadmap gốc 0–15 và IDs UI-01/QA-01/AUTH-01. “Phase 1/2” trong brief mới là thứ tự hai phần công việc, không thêm phase trùng hay tự mở rộng backend/Cloud.
- Be Vietnam Pro; primary #5145E5; Light/Dark thật; responsive/SafeArea/accessibility; reusable components. Không fake kết quả, AI call cho survey hoặc lộ secret.

## Đặc tả còn phải thực hiện sau foundation

Welcome: logo/tagline, CTA chính “Tiếp tục với Google”, CTA phụ “Khám phá lộ trình học”, links policy/terms; dùng Google OAuth chính thức, cancel/error/offline rõ.

Onboarding mới gồm 6 bước (chưa triển khai):

1. Goal: Chinh phục IELTS / Giao tiếp tiếng Anh / Công việc / Du học / Nâng cao trình độ.
2. Current level: A1/A2/B1/B2/C1/C2/Chưa xác định.
3. Target: IELTS band hoặc CEFR tùy goal.
4. Priority skills: Vocabulary/Grammar/Listening/Reading/Writing/Speaking, multi-select.
5. Duration: 5/10/15/30/60 phút.
6. Preferences: Flashcards / Quizzes and exercises / AI conversations / In-depth lessons, multi-select.

Mỗi bước cần Back/progress/title/description/validation/Continue và giữ đáp án khi quay lại. Guest draft local, sync theo session, returning completed → Home, incomplete → bước thiếu đầu tiên, completed-before-auth không lặp. Thay đổi typed draft/schema và hợp đồng server phải kiểm tra riêng khi được sang phần này; **chưa sửa** các hợp đồng đó, không apply Cloud tự động.

## Đã làm trong lượt foundation đang dang dở

Các file mới:

- `lib/app/design_system/app_colors.dart`: brand/skill constants và hai ColorScheme thật. Dark surface #1A1D30, nền #101223, text sáng, primary sáng hơn để đọc trên dark.
- `app_typography.dart`: type ramp chung theo ColorScheme, BeVietnamPro.
- `app_spacing.dart`: AppSpacing canonical; AppSpace là typedef compatibility, không hai implementation.
- `app_radius.dart`: chuyển AppRadius hiện có thành nguồn dùng chung.
- `lib/app/theme_mode_provider.dart`: Riverpod StateProvider<ThemeMode>, mặc định system; chưa có picker/persistence.
- `lib/shared/widgets/foundation_buttons.dart`: PrimaryButton/SecondaryButton hiện **vẫn extends CustomButton cũ**, cần tiếp tục viết implementation canonical mới theo chỉ thị viết lại; GoogleSignInButton đã tách phần UI, không chứa OAuth logic.
- `selection_card.dart`: controlled radio/multi choice, semantics, loading-disable qua onPressed null, giảm motion theo accessibility.
- `skill_chip.dart`: skill palette theo Light/Dark; controlled selection.
- `onboarding_progress_bar.dart`: segmented progress với semantics.
- `app_states.dart`: Loading/Empty/Error/Offline dùng chung LearningStatePanel hiện có; đây cũng mới là adapter, cần review hướng viết lại canonical.
- `design_system.dart`: barrel export.

Các điểm nối đã sửa:

- `lib/app/theme.dart`: dùng AppColors/AppTypography, tạo light/dark qua một builder; giữ API màu cũ để compatibility. Thêm LearningArea.foregroundFor/backgroundFor(context), ipaStyle(context: ...) để resolve màu theo theme.
- `lib/app/app.dart`: ProviderScope + Consumer và themeModeProvider thay khóa light. Chưa kiểm chứng runtime.
- SurveyStepLayout dùng SelectionCard + PrimaryButton; SurveyProgressHeader dùng OnboardingProgressBar; LoginScreen dùng GoogleSignInButton. Đây là tái sử dụng presentation, **chưa phải 6 bước onboarding mới**.
- Đã chuyển **1,123 color lookups trong 67 file presentation** từ AppTheme màu cố định sang AppColors.of(context)/backgroundOf(context), bỏ const bao quanh biểu thức động khi cần. Không chủ ý sửa logic, routes, SRS hoặc dữ liệu.
- Review manifest: `scratch/foundation-color-migration.json`; snapshot trước đổi màu: `scratch/foundation-colors-baseline/lib/**/*.dart.snapshot` (private/ignored, không đưa vào Git/assets). Không coi toàn bộ git diff là thay đổi của lượt này vì có nhiều work trước và work đồng thời.

## Lỗi đã gặp và trạng thái kiểm chứng THẬT

- Analyze trước color migration: không errors nhưng còn 8 warning/info; chưa acceptance.
- Analyze sau migration (`scratch/foundation-migration-analyze.log`) FAIL: có lỗi context trong field initializers/enum/custom painter và hàng nghìn lỗi do snapshot vô tình có đuôi .dart. **Không phải app có hơn 5,000 lỗi thực.**
- Snapshot đã đổi sang `.dart.snapshot`, không đổi analyzer excludes để che source.
- Đã sửa một số lỗi source sau analyze đó: `_levelDecksConfig`/`_partHeaders` thành getter để dùng context; `_presetColors` giữ màu user lưu ổn định; enum study-mode giữ màu brand constant; artwork white trong custom painters giữ AppColors.surface constant, không lookup context trong paint(). IPA callers nhận context.
- **CHƯA chạy lại analyze sau các sửa lỗi này. Không biết current source đã compile sạch hay chưa.**
- `dart fix --dry-run --code=prefer_const_constructors,curly_braces_in_flow_control_structures lib` hoàn tất: đề xuất 33 fixes/11 files; **chưa apply**.
- Formatter chạy sớm có session bị hủy khi dừng; không coi mọi source đã format.
- **Chưa chạy tests/build/install/visual review cho foundation mới.** APK trên emulator vẫn là bản UI refinement trước foundation, không đại diện source hiện tại.
- Các kết quả 207 PASS + 6 capture PASS/analyzer 1 warning 3 infos ở [báo cáo trước](DIRECT_UI_UPDATE.md) chỉ thuộc revision trước; không dùng để chứng nhận foundation hiện tại.

## Việc phải làm khi tiếp tục

1. Đọc checkpoint, PROJECT_CONTEXT/AGENTS/current state và `git status`; bảo toàn mọi uncommitted work. Kiểm tra source thực tế, không chạy lại generator một cách mù quáng.
2. Hoàn thiện component implementation canonical mới. CustomButton/StatePanel cũ chỉ là adapter để tránh hai bộ UI song song; không thay Auth/Supabase đang hoạt động.
3. Chạy `flutter analyze --no-pub`, sửa lỗi context/const còn lại. Kiểm tra riêng header logo: wordmark theo onSurface, chữ AI trên amber cần dark foreground; kiểm tra các màu pastel/hardcoded và AppTheme.textTheme còn lại trên dark. Các sửa script tự động cần review diff, không giả định đúng.
4. Chạy formatter; apply lint có chọn lọc trong source scope nếu hợp lý. Sửa 1 warning unused router và braces infos trong test khi cần để đạt analyzer sạch, không disable lint.
5. Theme picker/system mode và context-aware roles đầy đủ; Settings không được tiếp tục ghi “Sáng · cố định” khi app đã dùng system. Không mở bật dark nửa vời hoặc claim hoàn chỉnh khi chưa review các màn legacy.
6. Viết tests foundation cho Light/Dark, contrast, loading/disabled/retry, selection radio/multi, long labels/text 200%, safe areas, RTL nếu có, theme switching/Riverpod và kiểm tra không thay persisted deck colors.
7. Chạy full `flutter test --no-pub` và xử lý failure đúng nguyên nhân. Ví dụ test `design_foundation_test.dart` vẫn đòi primary #4F46E5; brief mới #5145E5 là nguồn chuẩn. Catalog tests cần phân biệt fixtures (`USE_CLOUD_CATALOG=false`) và Cloud contracts, không bỏ assertion để ép xanh.
8. Build APK và kiểm tra ảnh/widget/native sáng/tối. Không tự đăng nhập Google/khai báo tuổi; real OAuth riêng. Báo trạng thái thực rồi dừng gate, chưa sang viết 6 bước onboarding khi foundation chưa đạt.

## Scripts local — không chạy lại thiếu kiểm tra

- `scratch/build_design_foundation.py`: tách theme; không idempotent, cần marker cũ.
- `scratch/reuse_foundation_components.py`: thay một số block cũ; không rerun sau đã thay.
- `scratch/migrate_theme_colors.py`: codemod đầu; snapshot/report đã lưu. Không chạy lại để đè manifest/bản trước.
- `scratch/finish_theme_migration.py`: đã chạy; rerun có thể chèn trùng `context:` vào IPA calls.
- `scratch/rename_foundation_snapshots.py`: đã đổi đuôi snapshots.

Không có commit/push, Cloud migration/deployment, provider call, credential hoặc tài khoản mới trong lượt foundation. Không xóa phần cũ hay snapshot để “làm sạch” working tree. Không tiếp tục các phase khác khi chỉ tiếp nhận checkpoint.

## Câu dùng để tiếp tục

“Đọc docs/DESIGN_FOUNDATION_CHECKPOINT.md và tiếp tục phần viết lại Design Foundation. Hoàn tất analyzer/tests/Light-Dark trước, chưa sang onboarding.”
