# Phase 3 — Database & Authentication

Latest narrow login repair (2026-12-13): owner-approved onboarding/profile migrations 20261212150900 and 20261212160000 now applied on the single Cloud project. Owner-assisted Google return/consent/survey save/Cloud readback/private screens/Home and normal app reopen to Home verified on Pixel 7 Pro emulator. Catalog migration remains pending; no general Phase 3 approval or full auth-matrix acceptance. [Current evidence and limits](AUTH_LOGIN_REPAIR.md). Earlier missing-table statements below describe pre-repair history.

## Phase 5.1B — 2026-12-13: cloud staging selected

Owner selected separate Supabase cloud staging; production migration remains explicitly prohibited. Production read-only snapshot: 32 tables, 1 Auth account/1 public profile, 18 catalog rows, 0 consent-restricted learning rows, 43 policies, 35 validated FKs/0 orphans, 0 Storage buckets/objects. Backup API lists no restore points; PITR false, actual billing tier and restore capability unverified. No confirmed staging ref yet; older StudyDeck project is not staging. LOCAL tests do not establish CLOUD STAGING/DEVICE acceptance. See [staging report](PHASE5_1_STAGING_REPORT.md) and [production gate](PRODUCTION_MIGRATION_CHECKLIST.md). Phase 5.1/5.1B and SEC-001 remain PARTIAL; AI disabled, Phase 6 unstarted.


## Phase 5.1 — 2026-12-13

Final local verification: 171 Flutter tests PASS (+12 over 159), final analyze clean, 18 Python PASS, SQL local PASS, final APK build/install/start PASS (Welcome only), source/APK scans 0 findings, 250 Markdown links valid. Live schema rollout/OAuth/two-JWT/device acceptance remain BLOCKED or UNVERIFIED. 

Phase 5.1 current acceptance: live learner_onboarding and consent/completion/sync RPCs are absent on configured production; three pending migrations confirmed. Existing mocked/unit results do not establish live readiness. Follow the Phase 5.1 report for safe error behavior, real API harness, Google Dashboard checks and device scenarios. See [Phase 5.1 report](PHASE5_1_REPORT.md).


## Phase 5 presentation/navigation update - 13/12/2026

Canonical authentication business rules below remain. One existing LoginScreen/LoginSheetPage now uses the approved returning/new-user titles. Survey selection UI is shared; four existing answers, persistence, draft conflicts, consent checkboxes/versions/age, Google SDK and profile synchronization unchanged.

Four-tab router still resets per UserScope generation. During a blocked/expired ready scope, public /login and /reauth remain permitted while every private route redirects to reauthentication. This prevents the logout reauth-sheet push loop found by the new regression; it does not grant Home access without a valid profile/session. A-B-A/search-state/route-extra reset/logout tested with mocked identities. [UI flows](USER_FLOWS.md), [Phase 5 evidence](PHASE5_REPORT.md). Real OAuth/allowlist/JWT/device acceptance remains unverified.


Ngày 12/12/2026. **PARTIAL**: source và SQL local đã triển khai/kiểm chứng; các migration onboarding/profile/catalog chưa chạy trên Supabase live; chưa nghiệm thu OAuth thật. Phase 2/SEC-001 vẫn PARTIAL, AI Gateway disabled. Phase 4 chưa được triển khai.

Tài liệu schema hiện hành được bổ sung vào [Database Schema ở gốc](../StudyDeckAI_Database_Schema.md), không tạo bản sao DATABASE_SCHEMA. [supabase/README.md](../supabase/README.md) là migration/recovery guide duy nhất, không tạo thêm MIGRATION_GUIDE trùng chức năng. PROJECT_CONTEXT giữ ở gốc.

## 1. Luồng và state

```mermaid
flowchart TD
    E[Khởi động và restore session] --> V{Session hợp lệ?}
    V -->|Không có session| W[Welcome]
    W -->|Bắt đầu ngay| S[Khảo sát khách và lưu draft từng bước]
    S --> R[Kết quả khảo sát thực tế]
    R --> L[Lưu lộ trình và bắt đầu học]
    W -->|Đăng nhập| O[Google OAuth và hai checkbox]
    L --> O
    O --> P[Đọc onboarding theo session user ID]
    V -->|Có session| P
    P --> C{Consent hiện hành?}
    C -->|Thiếu| A[Xác nhận consent rồi RPC lưu]
    A --> P
    C -->|Đủ| D{Hồ sơ và draft}
    D -->|Guest draft phù hợp| Q[Xác nhận gắn vào tài khoản]
    Q --> D
    D -->|Hồ sơ cũ và draft mới| F[Giữ hồ sơ hoặc xác nhận thay thế]
    D -->|Cần onboarding| S
    D -->|Cần sync| T[RPC transaction rồi đọc lại xác minh]
    T --> H[Home khi dữ liệu đã xác nhận]
    D -->|Đã hoàn thành| H
    P -->|Lỗi mạng/schema| X[Lỗi và retry, giữ session/draft]
```

Không có placement thật: không chèn điểm/CEFR/IELTS giả vào luồng. Welcome giữ một CTA chính và inline login. Auth dùng cùng LoginSheetPage/LoginScreen với entry welcomeLogin/onboardingCompleted/sessionExpired; không sửa Global Theme.

`LearnerSetup` dùng SetupStatus typed (loading/guest/consent/survey/claimDraft/conflict/ready/error). Getter AuthenticationPhase diễn giải initializing, unauthenticated, authenticating, authenticated-awaiting-consent, sessionExpired, profileLoading, profileIncomplete, onboardingRequired, ready, error. `oauthBusy` và `sessionExpired` chỉ là tín hiệu bổ sung, không thay server readiness bằng boolean local.

- Supabase init được await trước router; route đầu `/entry`, loading về `/setup-loading`, không dùng cache `is_logged_in` để cho vào Home.
- Session hết hạn được SDK refresh trước đọc profile. Refresh token bị từ chối được đưa về reauth; lỗi tạm thời giữ session ở error/retry, không tự coi là tài khoản mới.
- SDK refresh nền thất bại sau khi token hết hạn cũng vô hiệu hóa ready guard, giữ session ở error/retry; có regression riêng cho trường hợp app đang mở.
- `_generation` + identity check hủy ảnh hưởng của async response cũ; initialSession trùng trong lúc đang loading không khởi động lại refresh vô hạn.
- AuthService.isAuthenticated chỉ true khi session chưa hết hạn; token persistence/refresh dùng SDK chính thức, không chép token vào SurveyService/log.
- AppRouter.redirectFor là cùng logic được GoRouter sử dụng và unit tests gọi; guest/private/deep links, thiếu consent, lỗi profile và onboarding đều có gate. Redirect tới chính trạng thái đích trả null, tránh loop.

## 2. Draft, consent và profile synchronization

| Bước | Quy tắc thực thi |
|---|---|
| Guest persistence | SurveyService.storageKey v1; draft ID, status, answers, timestamps, scope guest/account/archive. Serialized writes; malformed/unknown schema giữ dữ liệu gốc, không dựng câu trả lời |
| Input | Câu trả lời không rỗng, tối đa 160 ký tự; thời gian phải đúng 5/10/15/30 phút/ngày. Raw level là tự khai, không quy ra CEFR/IELTS |
| OAuth cancel/failure/restart | Không xóa draft. Browser return/cancel cho retry hữu hạn; không âm thầm hoàn thành onboarding |
| Identity | Từ Supabase session; RPC so p_expected_user_id với auth.uid. Email không làm khóa sở hữu |
| Guest claim | Có màn xác nhận tài khoản đích. Draft đã claim ở A không tự sang B; guest bị defer ghi dismissedBy; draft account cũ được archive khi người dùng chủ động claim bản khác |
| Existing profile | Không tự overwrite. completed_draft_id so với expected ID; conflict cần xác nhận replace hoặc giữ hồ sơ. Legacy chỉ backfill từ activity thật, không dựng khảo sát/consent |
| Consent | Hai checkbox mặc định false; age declaration giữ `over16_or_guardian_consent`, terms/privacy version 1. Timestamp server; retry không thay timestamp khi cùng version. Không tin user_metadata để cấp quyền |
| Completion | RPC transaction khóa row, kiểm consent/input/ownership và CAS; cùng draft ID + cùng payload idempotent; cùng ID + payload khác bị từ chối |
| Read after write | Client đọc lại user_id, draft ID, answers, minutes, completion timestamp. Chỉ finishSync/xóa draft sau xác minh; acknowledgement rỗng, mất mạng hoặc response không khớp giữ draft và báo retry |
| Profile edit | Auth metadata được cập nhật qua SDK; `sync_learner_profile()` đọc auth.users phía server và upsert public.users theo auth.uid, không nhận owner/role từ client. Giữ role/level/target/history hiện có |
| Partial failure | Auth metadata và public profile ở hai API khác nhau, không có transaction xuyên GoTrue/Postgres. Nếu RPC sau updateUser thất bại, UI báo chưa sync đầy đủ; retry idempotent, không báo thành công giả |
| Presentation cache | Cache tên/email/avatar được xóa khi identity đổi, gắn profile_cache_user_id khi ghi; late response kiểm owner. Không xóa/migrate learning history, flashcard progress hoặc AI history — DATA-01 Phase 4 còn mở |

## 3. OAuth configuration thực tế và manual setup

Public settings GET đã trả HTTP 200, `external.google=true`, signup không bị disable; xem [public settings snapshot](auth_public_settings_20261212.json). Điều này không xác minh client secret, allowlist hay OAuth exchange thật.

| Nơi | Cấu hình cần kiểm tra bằng tài khoản quản trị của owner |
|---|---|
| Google Cloud OAuth Web client | Authorized redirect URI cho project hiện tại: `https://sxrbxlsuuqidjrpgzxwb.supabase.co/auth/v1/callback`. Consent screen/test users/domain phù hợp môi trường nghiệm thu |
| Supabase Google provider | Giữ provider Google; client ID/secret chỉ ở Dashboard server. Không đưa Google secret vào Flutter, repository hoặc chat |
| Supabase URL Configuration | Allow đúng `studydeckai://login-callback`; cấu hình Site URL và web origin/callback theo deployment đã được owner chọn. `supabase/config.toml` local không chứng minh Dashboard đã cấu hình |
| Android | applicationId `com.example.studydeck_ai`; MainActivity exported/singleTop; VIEW+BROWSABLE cho scheme studydeckai, host login-callback; flutter_deeplinking_enabled=false để app_links/Supabase xử lý callback. AuthService dùng signInWithOAuth và prompt=select_account |
| iOS | Repo thiếu scaffold/Info.plist hoàn chỉnh cho nghiệm thu; không khẳng định iOS OAuth hoạt động. Cần URL scheme và cấu hình Xcode sau khi chọn platform, ngoài bản Android hiện tại |
| Web | redirectTo=null dùng hành vi SDK trên origin thực tế; chưa có origin release được nghiệm thu hoặc web build/smoke. Phải chọn HTTPS origin và allowlist chính xác trước nghiệm thu |

Đã đối chiếu [Google sign-in](https://supabase.com/docs/guides/auth/social-sign-in/auth-google) và [mobile deep links](https://supabase.com/docs/guides/auth/native-mobile-deep-linking). Đây là browser OAuth hiện hữu; không chuyển sang native GoogleSignIn/package khác. Không tự suy rằng cần OAuth Android client hoặc SHA fingerprint của native SDK khi app đang dùng browser flow.

Changelog đã kiểm tra: SDK Flutter v3 và CLI v3 có breaking changes; app tiếp tục giữ lock supabase_flutter 2.18.5, không nâng SDK trong phase này. CLI tạo file migration local là 3.6.0; xem migration guide cho giới hạn môi trường thử.

## 4. Verification và giới hạn

| Loại bằng chứng | Đã kiểm tra | Không được suy thành |
|---|---|---|
| Live read-only | Catalog 32 bảng, grants/constraints/policies, 35 FK orphan counts = 0, public Google enabled | Migration đã áp dụng; RLS live với hai JWT thật; OAuth production PASS |
| SQL local | PostgreSQL WASM, schema sạch + upgrade chứa dữ liệu, giữ dữ liệu 32 bảng, RLS anon/A/B, role escalation, constraints/FK/unique/CAS/idempotency/failed transaction | Supabase GoTrue/PostgREST/storage stack thật; mô hình concurrency đa connection hoặc migration production |
| Flutter mocked | Baseline guest→Google callback→consent→conflict/retry/logout/expiry; thêm 17 auth/session/sync/guard/model cases và 1 draft validation case | Google Cloud callback hoặc signed JWT authorization đã nghiệm thu |
| Device | adb thấy emulator-5554; chưa thực hiện OAuth tương tác/account switch trên thiết bị trong phiên | Physical-device hoặc real Google OAuth certification |

Kết quả lệnh cuối và regression Phase 2 tại CURRENT_STATE/CHANGELOG; SQL evidence tại [database_test_results.json](database_test_results.json). Live metadata là PostgreSQL 17.12, PGlite là PostgreSQL 19.0; auth.uid/auth.jwt và auth.users là fixtures. Đây không phải cùng server version hoặc dịch vụ GoTrue thật; vẫn cần staging nghiệm thu. SDK auto-retry HTTP có giới hạn; tests lỗi 503 vẫn giữ session/draft và kết thúc, không tạo loop ứng dụng.

Manual matrix sau khi có staging được duyệt: hai tài khoản Google riêng; new/returning/consent-expired; cancel/browser back/offline/relaunch; valid/expired/revoked session; sync fail sau commit/retry; conflict giữ/thay có xác nhận; logout và A→B khi request A đang chờ. Xác minh DB bằng ID session của từng tài khoản, không đưa JWT/refresh token vào chat/log. Không thực hiện matrix ghi dữ liệu trên production ở phiên này.

## 5. Task mapping và acceptance

Giữ IDs hiện hữu: **DB-01** onboarding migration; **DB-02** migration/seed safety; **DB-03** schema/RLS/integrity audit; **AUTH-01** Google/session/draft/profile/guard/consent. DB-001–005 và AUTH-001–007 trong phê duyệt là các nhóm acceptance của những task đó, không tạo backlog trùng lặp.

| Nhóm | Trạng thái |
|---|---|
| DB-001 audit (DB-03) | DONE cho metadata 32 bảng + orphan checks + đối chiếu source; storage data access không có bucket để test |
| DB-002 migrations (DB-02) | DONE quy trình/file/test local; staging/live execution UNVERIFIED, production chưa chạy |
| DB-003 onboarding (DB-01) | PARTIAL: schema/RPC/client readback + SQL local đạt; chưa áp dụng lên môi trường nghiệm thu |
| DB-004 RLS (DB-03) | PARTIAL: live policies/grants reviewed, PostgreSQL WASM anon/A/B PASS; chưa live signed-identity tests |
| DB-005 integrity/performance (DB-03) | DONE trong phạm vi audit/constraints/auth queries local; không có load/performance benchmark |
| AUTH-001 Google | PARTIAL: provider enabled và source configuration, mocked callback đạt; real OAuth/allowlist BLOCKED manual staging/account setup |
| AUTH-002–006 | DONE trong phạm vi local source/mocked tests; cần staging/device nghiệm thu session/draft/profile/guard |
| AUTH-007 consent | PARTIAL: UI/RPC versions/timestamps/explicit action local đạt; nội dung pháp lý/retention/contact/guardian vẫn POLICY-01 open decision, không tự đổi tuổi |

Không đánh dấu Phase 3 DONE chỉ bằng source local. Blockers: staging/production rollout chưa được duyệt; allowlist/Google console chưa kiểm chứng; chưa real OAuth/two-user live authorization; inactive legacy model/table mismatches và approved asset governance còn ghi ở schema/GAP. Phase 2 rotation/server gateway vẫn BLOCKED độc lập, không chặn hoàn tất phần local Phase 3.

## 6. Thay đổi và đề xuất Phase 4

Files source: AuthService, LearnerSetup, SurveyService, UserService, AppRouter, UserProfileModel và LearnerOnboarding mới. Tests: login mock giữ baseline, authentication_state_test mới, draft regression, SQL phase3 và runner PostgreSQL WASM. Thêm probe public Auth không in key. Hai migration additive mới; migration initial đã applied không sửa, onboarding pending cũ giữ nguyên. Metadata và kết quả test được lưu bằng JSON không có user rows.

Đề xuất **Phase 4 — User Data Isolation**: inventory/scope toàn bộ local progress, SRS/history/AI chat theo identity, xử lý late writes và ownership của legacy records có quyết định rõ; không clear toàn bộ preferences. Chưa triển khai Phase 4 và dừng chờ phê duyệt.
