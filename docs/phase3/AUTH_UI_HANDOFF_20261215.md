# Auth / Onboarding QA handoff — 2026-12-15

**Kết luận: IMPLEMENTED / LOCAL_VERIFIED trong focused suite; Phase 3 vẫn PARTIAL / NOT PASS.** Không suy ra integration/device acceptance hoặc owner acceptance từ mock tests. Không mở phase mới.

Phạm vi owner giao: audit Auth/Welcome/survey hiện tại và chạy tests sẵn có; chỉ ghi file này. Không sửa app/tests/schema/SQL/tài liệu tổng hợp, không đăng nhập, Cloud write/read mới, LLM, build/install/reset app, commit hoặc push. Working tree đầu phiên đã có nhiều thay đổi tracked/untracked; không stage, revert, format hay dọn chúng. Codex Database giữ quyền review SQL/Cloud package; báo cáo này chỉ đối chiếu client contract với bằng chứng đã có.

## Nguồn và mốc thời gian

Đã đọc `AGENTS.md`, `PROJECT_CONTEXT.md`, phần liên quan trong `docs/CURRENT_STATE.md`, `docs/ROADMAP.md`, `docs/TASKS.md`, cùng:

- [Acceptance review 15/12](ACCEPTANCE_REVIEW_20261215.md): bằng chứng Cloud được kế thừa, không phải probe mới của lượt này.
- [Foundation checkpoint](../DESIGN_FOUNDATION_CHECKPOINT.md), [foundation report](../DESIGN_FOUNDATION_REPORT.md): snapshot foundation; report ghi ảnh survey **4 bước**, Welcome/6 bước chưa triển khai ở thời điểm đó. Không dùng câu này làm trạng thái source hiện tại.
- [Contract coordination](../PHASE3_CONTRACT_COORDINATION.md): ghi nhận source sau đó có schema v2/`setAnswer`; lỗi undefined method trong ghi chú trước đã được giải quyết. Contract v2 Cloud vẫn là đề xuất chưa apply theo acceptance review.
- [Applied UI / selection progress](../SCREENSHOT_UI_APPLIED.md), [navigation checkpoint hiện tại](../NAVIGATION_UI_CHECKPOINT.md): cập nhật ngày 15/12, có bằng chứng UI mới; các đoạn historical/STOP trong checkpoint không được lẫn với current outcome.
- `docs/SCREEN_FLOW_AUDIT.md`, `docs/DIRECT_UI_UPDATE.md`: lịch sử UI/finder; không coi failure cũ hoặc PASS cũ là kết quả rerun hiện tại.

Một số đoạn CURRENT_STATE còn mô tả four-step survey/foundation chưa compile. Đó là lịch sử chồng lớp; source và focused result bên dưới là căn cứ của handoff này. Không sửa tài liệu chung theo ranh giới owner giao.

## Source thực tế / path và symbol

| Luồng | Path / symbol | Hành vi quan sát trong code |
|---|---|---|
| Welcome | `lib/features/onboarding/screens/onboarding_screen.dart`: `OnboardingScreen`, `_openLogin` | Google → shared login sheet; “Khám phá lộ trình học” → `survey.resumePath`; policy mở nội dung thật trong sheet. Guest startup vẫn về Welcome, không tự nhảy vào câu dở. |
| Sáu bước | `lib/services/survey_service.dart`: `SurveyStep`; `lib/features/onboarding/domain/onboarding_questions.dart`: `OnboardingQuestion.forStep` | Goal → level → target → skills → time → preferences. IELTS target 4.0–9.0 theo nửa band khi goal IELTS; goal khác dùng CEFR A1–C2. Level có “Chưa xác định”; skills/preferences multi-select; 5/10/15/30/60 phút. Tự khai, không phải assessment/IELTS score. |
| Route compatibility | `lib/app/routes/user_routes.dart`: `userRoutes`; `survey_goal_screen.dart`, `survey_current_level_screen.dart`, `survey_time_screen.dart` | Các màn tên cũ là wrapper của `SurveyQuestionScreen`; `/survey-referral` redirect preferences, alias `SurveyStep.referral` không tạo bước thứ bảy. Comment “Step 1/4” còn sót không mô tả runtime. |
| Validation/presentation | `lib/features/onboarding/screens/survey_question_screen.dart`: `_select`, `_back`, `build`; `application/onboarding_controller.dart`: `load`, `select` | Chưa chọn thì Continue disabled; save lỗi có retry, không publish lựa chọn vào controller trước khi lưu thành công. Multi-select có thể bỏ hết; thứ tự join ổn định bằng ` · `. Progress xét lựa chọn hợp lệ, không chỉ vị trí route. Back giữ đáp án. |
| Draft | `lib/services/survey_service.dart`: `OnboardingDraft`, `SurveyService` | Schema v2, ID/status/timestamps/answers/legacyAnswers; SharedPreferences key vẫn `studydeck_onboarding_drafts_v1`. Serial `_writes`; mỗi lần sửa sinh draft ID mới, OAuth/retry giữ snapshot ID. Scope guest/account/archive; không lưu SDK token trong draft. |
| Restart/cancel | `SurveyService._restore`, `prepareGoogle`; `LoginScreen.didChangeAppLifecycleState`, `dispose`; `LearnerSetup.returnedWithoutAuthentication` | Khôi phục đáp án/intent sau service reload; cancel sheet không xóa draft. Browser resume có timer 2 giây để bỏ busy, giữ intent callback; dispose thu hồi consent tạm. Timer không chứng minh native callback race đã được nghiệm thu. |
| Summary | `lib/features/placement_test/screens/survey_summary_screen.dart`: `_continue`, `build` | Liệt kê sáu câu và edit; guest mở sheet entry=survey, authenticated gọi submit. Completed guest quay lại Welcome rồi Explore mở summary, không lặp survey. Không sinh kế hoạch/assessment/AI output. |
| Consent/OAuth | `lib/features/auth/login/screens/login_screen.dart`: `LoginSheetPage`, `_consentControls`; `lib/services/auth_service.dart`: `signInWithGoogle` | Hai checkbox mặc định false; Google chỉ bật khi đủ policy + tuổi, disabled khi busy. Đọc policy không tự tick. Supabase SDK OAuth Google với `prompt=select_account`; không form credential tự làm. |
| Consent server | `lib/services/learner_setup.dart`: `_refresh`, `acceptConsent`; `lib/models/learner_onboarding.dart`: `hasConsent` | Version terms/privacy=1, age=`over16_or_guardian_consent`; cần version và timestamps đúng. Consent có sẵn không ghi lại. Consent tạm trước Google ở RAM; kill/restart có thể cần xác nhận lại nếu server chưa lưu. |
| Claim/conflict | `LearnerSetup.resolveGuestDraft`, `resolveConflict`; `lib/features/auth/login/screens/learner_setup_screen.dart`: `LearnerSetupScreen` | Hiển thị tài khoản/email trước claim; không tự đẩy guest draft vào account. Draft account cũ được archive khi claim mới. Existing completed server profile cần quyết định giữ/thay; replace có expected draft ID. |
| Sync | `LearnerSetup.submitSurvey`, `_sync`; `LearnerOnboarding.confirmsDraft`; `SurveyService.finishSync` | Mark pendingSync; RPC rồi đọc lại owner/draft ID/responses/minutes/completion. Chỉ clear đúng local snapshot ID+updatedAt đã xác nhận; mất response giữ draft để retry. Không dùng RPC ACK đơn thuần để mở Home. |
| Routing | `lib/app/routes/app_router.dart`: `create`, `redirectFor`; `LearnerSetup._refresh` | Loading → setup-loading; lỗi → setup-error; thiếu consent → consent; claim/conflict → setup-conflict; incomplete → bước thiếu đầu tiên trong draft local; ready + valid session → Home khi vào entry/auth. Network/schema lỗi không bị coi thành new user. Không cho guest/incomplete đi private deep link. |
| Account/expiry isolation | `lib/core/storage/user_scope.dart`: `UserScope`, `UserLease`; `lib/app/app.dart`: `_scopeChanged`; `LearnerSetup._current`; `AuthService.signOut`, `clearProfilePresentation` | Session SDK quyết định owner; generation bỏ response cũ A sau chuyển B. Đổi scope tạo router mới, bỏ route extras/back stack/branch cache; sign-out block private scope trước SDK call. Giữ draft/learning data, chỉ clear presentation cache. Expired session refresh hoặc fail closed/reauth. |

## Contract gửi từ Flutter và giới hạn Cloud

Không đọc/sửa SQL trong lượt này. Client đọc `learner_onboarding` bằng `user_id` từ session, parse với `expectedUserId`; cột yêu cầu nằm trong `LearnerOnboarding.columns`.

- `accept_learner_consent`: `p_expected_user_id`, `p_terms_version`, `p_privacy_version`, `p_age_declaration`.
- `complete_learner_onboarding`: `p_expected_user_id`, `p_draft_id`, `p_responses`, `p_study_minutes`, `p_replace`, `p_expected_draft_id`.
- `p_responses` v2 có `goal`, `level`, `target`, `skills`, `time`, `preferences`; giá trị là labels, multi-select nối ` · `. `p_study_minutes` là số, không suy từ chuỗi bất kỳ.
- `p_expected_user_id` là assertion client lấy từ session, không phải quyền cho caller chọn identity khác. Server phải derive identity từ authenticated session và enforce RLS/CAS/idempotency; mocks không chứng minh điều này trên Cloud.

Theo [acceptance review](ACCEPTANCE_REVIEW_20261215.md), Cloud đang có constraint phút 5/10/15/30; **60 phút UI là blocker integration đã ghi nhận**. [Coordination](../PHASE3_CONTRACT_COORDINATION.md) còn ghi Cloud RPC cũ nhận v1 bốn câu; tính tương thích đầy đủ của sáu labels/v2 phải được Database reviewer xác nhận với deployed contract. Không chỉ sửa constraint rồi coi onboarding đã tương thích.

Cũng theo acceptance review, catalog/assessment RPCs hiện dùng trong source chưa có trên Cloud. Đây là dependency của trải nghiệm sau Home, không phải kết quả focused Auth tests. Không lặp review Database hoặc suy ra mọi private feature hoạt động vì auth routing ready.

## Commands / kết quả thực chạy trong lượt này

Shell PowerShell, cwd `C:\BC_TotNghiep\StudyDeckAI`. Manifest xác nhận Flutter/Dart, GoRouter, Riverpod, SharedPreferences, Supabase Flutter; không đổi dependencies.

```text
flutter test --no-pub test/unit/authentication_state_test.dart test/unit/onboarding_draft_test.dart test/features/account_switching_test.dart test/features/onboarding_six_steps_test.dart test/features/login_screen_test.dart test/features/google_consent_sheet_test.dart --reporter compact
```

**PASS — 121 passed, 0 failed, 0 skipped, exit 0; reporter kết thúc 00:44 “All tests passed!”.** Một lần chạy, không cộng dồn các mốc 74/118/124/700 của báo cáo khác. Kết quả lấy từ tool transcript; không ghi thêm test log vào repository để giữ phạm vi chỉ một tài liệu.

Coverage thực: sáu bước/Back/reload/multi-select/60 phút/progress colors; Light/Dark, 320/390/800px, text scale 100/200%; consent sheet layout; full mock guest→Google callback→claim→sync failure/retry; consent version; completed returning/conflict; A→B route/cache isolation; expired/revoked refresh; schema/network errors; ACK không persist; mất readback sau commit; duplicate submit; owner mismatch.

Các dependencies đều controlled: SharedPreferences mock, Supabase HTTP MockClient/test sessions, URL launcher mock. “restart” trong tests là service/widget recreation với mock storage; không phải Android process kill hoặc SDK session restore thật. Callback PKCE trong widget test là callback giả; không login vào Google hay gọi Cloud.

Read-only inspection đã dùng `git status --short`, `rg --files`, `rg -n`, `Get-Content -Encoding utf8` trên các path nêu trên, và `pubspec.yaml`. `flutter --version` được thử nhưng không trả output và đã Ctrl-C (exit 1); không có version result để chứng nhận. Không chạy analyzer/full suite/APK/device/live probe ở lượt này; kết quả cũ trong report chỉ là bằng chứng kế thừa. Không có formatter hoặc sửa tests để làm suite xanh.

## Lỗi và khoảng trống còn lại

1. **BLOCKED — Cloud contract:** 60 phút và six-step v2 chưa có live acceptance. Giữ draft khi lỗi là hành vi cần thiết nhưng không khắc phục mismatch. Database reviewer kiểm tra contract/recovery package; mọi apply cần owner authorization riêng.
2. **PARTIAL — semantic validation của draft persist:** `OnboardingDraft.parse` nhận title không rỗng <=160, `complete` chỉ đếm sáu keys + phút hợp lệ, `resumePath` chỉ tìm key thiếu/phút sai. Trong khi đó UI/progress dùng exact options. Draft legacy hoặc chuỗi sai nhưng đủ keys có thể được xem complete, resume summary và bật submit dù option không hợp lệ. `onboarding_draft_test.dart` thậm chí dùng “Mục tiêu thật”/“Tự đánh giá” để kiểm persistence. Đây là finding đọc code, chưa có dedicated failing regression và chưa chứng minh bypass server; không sửa trong scope QA.
3. **PARTIAL — resume xuyên thiết bị:** `_readOnboarding` đọc server completion/consent nhưng không hydrate câu trả lời dở vào draft; draft dở nằm SharedPreferences local. Incomplete account trên thiết bị mới bắt đầu bước goal khi không có local draft. Không hứa khôi phục exact current screen sau kill: resumePath là bước thiếu đầu tiên, không phải route cuối đang xem.
4. **UNVERIFIED — native OAuth lifecycle:** chậm callback hơn timer, browser cancel, kill trong OAuth, callback sau đóng sheet/đổi tài khoản và session revocation thực cần manual matrix. Mock tests không đóng khoảng trống này.
5. **PARTIAL — policy/product acceptance:** `StudyDeckPolicy.show` là nội dung policy/terms nội bộ, không phải published URL. PROJECT_CONTEXT yêu cầu real terms/privacy links; legal/product review, retention/guardian wording và cam kết đồng bộ mọi thiết bị chưa được nghiệm thu ở đây. Chỉ ghi mismatch, không tự đổi rule tuổi hay kết luận pháp lý.
6. **UNVERIFIED — ready route edge:** `AppRouter.redirectFor` nhánh ready chặn entry/auth/setup routes nhưng vẫn cho URL survey trực tiếp. Completed returning startup đã về Home; hành vi completed account mở survey deep link cần owner xác định là edit chủ động hay phải redirect. Không gọi đây là auth bypass; private session vẫn được kiểm.
7. **PARTIAL — malformed storage recovery:** malformed JSON/version không biết bị bỏ qua trong RAM, giữ raw đến explicit save; save tiếp theo thay envelope. Có tests cho hành vi này, không có recovery UI/export. Không tuyên bố phục hồi được nội dung hỏng.

## Mock, live và device evidence

| Mức | Bằng chứng | Giới hạn |
|---|---|---|
| LOCAL_VERIFIED mới | 121 focused tests ở trên | Controlled storage/network/OAuth; không live writes hoặc device. |
| INTEGRATION kế thừa, phạm vi hẹp | Acceptance review dẫn `real-auth.json`: hai account Google, tám profile/onboarding RLS checks | Review ghi `restored_sdk_session_server_validated=false`, post-restart markers trống; không nghiệm thu native restart/consent-sync hiện tại. Không lấy lại token hoặc replay evidence. |
| Device kế thừa, phạm vi hẹp | Navigation checkpoint: onboarding Light/Dark/back trong package cô lập; screenshot UI report: native Welcome | Không phải full survey→Google→server sync hiện tại, không physical-device acceptance; không thao tác emulator trong lượt này. |
| Historical | Foundation 1,325 tests/ảnh survey bốn bước; login repair trước đó | Không chứng nhận source sáu bước/Cloud v2 ngày 15/12. |

## Manual acceptance matrix — CHƯA thực hiện trong lượt QA này

Matrix là hướng dẫn cho owner/QA khi có authorization login/Cloud writes riêng; không phải yêu cầu thực thi ngay. Dùng project StudyDeckAI hiện có, account QA A/B được owner chọn; không clear app data hoặc thay existing profile để dựng case. Trường hợp cần server state đặc biệt dùng account phù hợp hoặc owner-authorized preparation. Ghi app revision/package/device/OS, expected/actual, screenshot an toàn và read-only server verification do Database reviewer thực hiện; không lưu token/email đầy đủ trong evidence công khai.

| Case | Thao tác cụ thể | Expected / bằng chứng bắt buộc | Hiện trạng |
|---|---|---|---|
| Guest restart | Welcome → Explore, trả lời 1–3 bước; force-stop rồi mở app bình thường | Welcome → Explore vào bước thiếu đầu tiên; đáp án trước còn, Back hiển thị đúng | Mock PASS; native pending |
| Completed guest | Hoàn thành sáu bước, quay Welcome/restart rồi Explore | Summary sáu câu, không hỏi lại; không có fake score/plan | Mock PASS; native pending |
| Cancel/login error | Từ summary mở/đóng sheet; mở Google rồi hủy; thử offline rồi retry | Draft giữ ID/answers khi chưa edit; busy nhả; không consent/sync nhầm; retry không submit trùng | Mock PASS; native pending |
| Kill trong OAuth | Sau mở browser, kill app; hoàn tất hoặc hủy browser rồi mở lại | Session/intent được xử lý an toàn; nếu cần consent lại thì rõ; không tự gắn draft sai account | Pending |
| Slow/late callback | Callback đến sau timer 2 giây hoặc sau đóng sheet | Không treo/duplicate route; không ghi consent khi ý định đã bị thu hồi; draft còn để claim | Pending |
| New A + draft | Chọn Google A, đọc/xác nhận policy/tuổi, xác nhận claim account | Consent đúng A; complete RPC/readback khớp sáu responses; clear draft sau verify; Home | Mock PASS; live pending |
| Decline claim | Login A rồi “Để kết quả trên thiết bị”, restart/login lại A | Guest còn; dismissal nhớ theo A; không âm thầm overwrite server; B được xét riêng | Local coverage; live pending |
| Returning complete | Login A đã completed/current consent; có thêm guest draft riêng | Home theo server; không ghi consent lại, không auto-overwrite; draft intentional claim có conflict | Mock PASS; live pending |
| Incomplete | Login account chưa complete, có/không có draft local; thử private deep links | Đến bước thiếu local hoặc goal nếu không có draft; không vào Home/private | Mock PASS; native pending |
| Consent version | Account thiếu/stale consent; đọc policy, chỉ tick một ô rồi đủ hai ô | Một ô không submit; đủ mới gọi RPC; current consent không hỏi lại sau restart | Mock PASS; live pending |
| Account A→B→A | Đang có private route/draft A, logout/login B, rồi A | Không flash dữ liệu A ở B; route extras/back stack/cache bỏ; draft scoped còn đúng owner | Mock PASS; native/live pending |
| Sync error/lost ACK | Ngắt mạng khi save/readback, mở lại/retry | Chưa verify thì không clear draft/ready; không tạo duplicate; readback khớp snapshot mới clear | Mock PASS; live pending |
| Existing conflict | Completed A + guest mới, chọn giữ; rồi thử replace có xác nhận trong case riêng | Giữ không đổi server; replace chỉ sau consent/claim/conflict, CAS chặn stale change | Mock PASS; live pending |
| 5/10/15/30/60 | Mỗi duration với responses hợp lệ, kiểm readback | Không truncate 60 thành 30/15; sáu fields giữ đúng; server cho phép contract được duyệt | 60 BLOCKED theo Cloud review; toàn matrix live pending |
| Session restore/expiry | Restart account ready; thử revoked/expired session, có/không có mạng | Đợi server guard; valid → Home; lỗi → retry/reauth; không new-user reset hoặc loop | Mock PASS; restored SDK live acceptance pending |
| UI/accessibility | Sáu bước/summary/sheet/claim/conflict/error ở Light/Dark, màn nhỏ, chữ 200%, screen reader | CTA/chọn/Back dùng được; focus/labels/policy links đọc được; không overflow hoặc mất lựa chọn | Widget matrix PASS; native/physical pending |

Không đánh DONE hoặc đóng AUTH-01/UI-01 bằng báo cáo này. Bước tiếp theo là owner/Database reviewer quyết định contract đang deploy và nghiệm thu các dòng live/device còn thiếu; không tự sửa app/schema, apply Cloud hoặc mở phase khác.
