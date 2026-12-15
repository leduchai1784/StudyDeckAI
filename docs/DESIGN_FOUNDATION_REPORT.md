# Design Foundation — StudyDeck AI

Ngày: 2026-12-14 (Asia/Saigon). Scope: phần nền tảng giao diện trong brief viết lại của chủ dự án, thuộc UI-01 / QA-01. Không tạo phase/task ID mới trong roadmap 0–15. Báo cáo này thay thế trạng thái PAUSED/UNVERIFIED trong checkpoint cũ; các kết quả UI trước foundation không được dùng để chứng nhận revision này.

**Trạng thái: IMPLEMENTED / LOCAL_VERIFIED; chờ owner visual acceptance.** Chưa DONE, chưa mở phần onboarding 6 bước. Bản debug đã cài trên Android emulator, dữ liệu app được giữ lại; native smoke chỉ xác nhận màn khảo sát đang mở, không phải toàn bộ flow.

## Implementation

- `lib/app/design_system/app_colors.dart`: nguồn màu brand #5145E5, semantic/skill tokens, ColorScheme Light/Dark riêng. Dark dùng primary sáng hơn để giữ khả năng đọc.
- `app_typography.dart`, `app_spacing.dart`, `app_radius.dart`: Be Vietnam Pro, type ramp, khoảng cách và bán kính dùng chung. AppSpace và API theme cũ được giữ làm compatibility để không buộc viết lại các feature đang chạy.
- `lib/app/theme.dart`, `lib/app/app.dart`, `lib/app/theme_mode_provider.dart`: theme theo context; Riverpod chọn system/light/dark; lưu lựa chọn trên thiết bị bằng SharedPreferences, không ghi hoặc thay dữ liệu học viên.
- `lib/shared/widgets/foundation_buttons.dart`: PrimaryButton, SecondaryButton và GoogleSignInButton. Hai action button dùng chung implementation; `custom_button.dart` là adapter. Google button chỉ là presentation, không sao chép giao diện nhập credential hoặc thay OAuth service.
- `selection_card.dart`, `skill_chip.dart`, `onboarding_progress_bar.dart`: controlled selection, màu kỹ năng, progress và semantics; selection state thuộc caller. SelectionCard tôn trọng thiết lập giảm animation.
- `app_states.dart`, `learning_ui.dart`, `learning_state_kind.dart`: LoadingState, EmptyState, ErrorState, OfflineState dùng một AppStatePanel; LearningStatePanel cũ là adapter. Retry nhận callback thực, không sinh kết quả giả.
- `theme_mode_picker.dart`, Settings: chọn Sáng/Tối/Theo thiết bị, lưu preference và phản hồi khi không lưu được.
- Kết nối component với survey layout/progress và login hiện có. Chuyển màu presentation sang theme roles trong các màn Learning/Flashcard/Skills/Home/Profile/AI. Các màu user lưu cho deck và màu minh họa được giữ ổn định; không suy luận toàn bộ working-tree diff thuộc lượt này.

## Verification

| Kiểm tra cuối | Kết quả / log |
|---|---|
| `flutter analyze --no-pub` | PASS — No issues found; `scratch/foundation-final-clean-analyze.log` |
| `flutter test --no-pub -r expanded` | **1,325 PASS, 0 FAIL, 7 SKIPPED**; `scratch/foundation-full-accepted.log`, 3 phút 26 giây |
| Light capture, `CAPTURE_ENTRY_UI=true`, `REVIEW=foundation-light` | 6 PASS; `scratch/foundation-light-capture.log` |
| Dark capture, thêm `DARK_REVIEW=true`, `REVIEW=foundation-dark` | 6 PASS; `scratch/foundation-dark-capture.log` |
| `flutter build apk --debug --no-pub` | PASS; `scratch/foundation-final-build.log`, 113.4 giây |
| `adb -s emulator-5554 install -r .../app-debug.apk` | Success; giữ nguyên dữ liệu, không clear app |
| `git diff --check` | PASS; chỉ có cảnh báo line endings Windows, không whitespace error |

7 ca skip là 6 capture opt-in (được chạy riêng như trên) và 1 live Cloud catalog opt-in chưa chạy. Không tuyên bố live catalog hoặc OAuth integration PASS. Các lượt full-suite trung gian có lỗi fixture/contract; chúng không phải bằng chứng PASS, được thay thế bởi kết quả cuối phía trên. Source dùng chung được cập nhật đồng thời trong lượt làm việc; kết quả full suite là kiểm tra working tree hiện tại, không quy toàn bộ thay đổi backend cho scope UI.

Các kiểm tra foundation mới nằm ở `test/features/design_system_components_test.dart`: 17 ca cho Light/Dark, các cặp màu chữ/nền chính, font, lựa chọn theme/persistence, selection semantics, loading/disabled/retry và layout ở 320/390/800px với text scale 100%/200%. Đây là kiểm chứng widget/local, không thay thế kiểm chứng thiết bị thật.

Fixture UI dùng Supabase MockClient với nội dung bundled, không gọi Cloud thật và không trở thành fallback production. Trong lúc làm việc, catalog dùng chung được chuyển sang RPC `get_catalog_lessons` và public DTO không có scoring keys. Fixture/test được cập nhật đúng hợp đồng mới; kiểm tra answer key/explanation vắng mặt trước review vẫn được giữ. Test resume IELTS seed đúng topic được mở vì catalog legacy/open có cùng display title; vẫn yêu cầu tiếp tục ở saved index 4.

Ảnh render Flutter, có font/icon thật, 390×844:

- Light: `scratch/entry-foundation-light-{welcome,login,goal,level,time,referral}.png` — 6 capture tests PASS.
- Dark: `scratch/entry-foundation-dark-{welcome,login,goal,level,time,referral}.png` — 6 capture tests PASS.

Đã xem ảnh Dark Welcome/Login/goal và Light Welcome. Đây là ảnh widget test, không phải native device verification hoặc owner visual acceptance. Ảnh khảo sát vẫn là flow 4 bước hiện hữu. Native screenshot `scratch/foundation-native-entry.png` đã được xem: màn khảo sát referral 4/4 đang mở, primary/padding/selection/sticky CTA hiển thị đúng, không có overflow thấy được trên viewport đó. Không có thao tác chọn hoặc gửi đáp án, đăng nhập, hay reset dữ liệu trong native smoke.

## Giới hạn và bước tiếp theo

- Chưa triển khai Welcome/CTA mới và onboarding 6 bước trong brief. Chưa đổi typed draft/schema, đồng bộ tài khoản hoặc auth routing để đáp ứng đặc tả mới; giữ hành vi hiện hữu và regression tests.
- Real Google OAuth/cancellation/network trên thiết bị, iOS và toàn bộ màn legacy ở Dark Mode chưa được xác minh trong lượt foundation. Test mock không chứng nhận integration/device acceptance.
- Không tạo assessment/progress/AI output giả; không gọi provider, thực hiện Cloud migration/deployment hoặc Git commit/push trong scope foundation này. Những thay đổi security/database có sẵn hoặc đồng thời trong working tree được bảo toàn.
- Chỉ kết luận LOCAL_VERIFIED khi kết quả cuối đạt; vẫn cần chủ dự án nghiệm thu hình thức trước khi mở phần onboarding mới. Chưa đánh dấu DONE hoặc tự chuyển phase.

## Bàn giao file chung / coordination boundary

Theo nhắc ranh giới từ chat điều phối, lượt UI chỉ ghi báo cáo `DESIGN_FOUNDATION_*`. Không cập nhật CURRENT_STATE/TASKS/CHANGELOG/ROADMAP ở cuối lượt này; Codex backend phụ trách tài liệu trạng thái chung.

- Giữ nguyên các thay đổi Auth/services/models/assessment/SQL của Codex backend. Trước khi nhận ranh giới, chạy lint đã thêm braces cho 2 vị trí trong `grammar_lesson_detail_screen.dart`, không thay logic chấm bài. Màu theme trong file này thuộc migration presentation trước đó. Không sửa thêm business logic sau nhắc ranh giới.
- Test chung có chỉnh fixture/contract trong `test/features/catalog_fixture.dart`, `grammar_lessons_repository_test.dart`, `learning_navigation_flow_test.dart`, `learning_roadmap_screen_test.dart`, `ui_consistency_test.dart`. Fixture dùng POST RPC và public DTO; bài tập chưa review phải chưa có answer key, vẫn giữ lựa chọn. Test catalog UI chờ load dữ liệu ngoài fake time trước pump thay fixed-delay để tránh timeout lần đầu.
- `test/unit/cloud_learning_catalog_test.dart` và live test được bên backend cập nhật đồng thời; không nhận là implementation của UI. Lệnh lint xác nhận không còn fix ở hai file này.
- Test UI sửa finder/label theo component và giao diện hiện tại: `account_switching_test.dart`, `design_foundation_test.dart`, `login_screen_test.dart`, `settings_grouped_test.dart`, `ui_sizing_test.dart`; giữ các assertions về auth/isolation/session/cancel và index học tiếp.
- Không còn build/test UI đang chạy ở thời điểm bàn giao. Nếu source backend tiếp tục thay đổi, kết quả trên vẫn là bằng chứng tại thời điểm chạy, cần chạy lại kiểm tra liên quan cho revision mới.
