# Changelog

## Phase 2 owner acceptance and documentation update — 2026-12-14

- Recorded explicit owner acceptance of Phase 2 as DONE; reconciled earlier local hardening evidence with later actual Auth/chat/quota reports without fabricating additional verification.
- Updated completion/current-state/gap/roadmap/backlog status and the local ignored AGENTS governance line. Historical evidence and remaining verification limits retained; no next phase automatically opened.
- Documentation-only change for owner-requested Git publication. Existing navigation edits preserved outside this commit; no application, Cloud, migration, provider or deployment action performed in this update. No tests rerun for Markdown-only changes.

## Owner-authorized vocabulary/grammar Cloud publication — 2026-12-14

- Imported 860 vocabulary rows and 71 lessons/decks in 4 courses using existing tables after explicit owner instruction; preserved old rows and original IDs/order, no schema/RLS/user-state writes.
- Connected existing vocabulary/IELTS/CEFR/grammar repositories to paginated Supabase reads, release readiness checks and error/retry states. Kept source attribution and original translation review metadata.
- Local SQL checks 8 PASS, Flutter transport/live checks 9 PASS, fixture regressions 8 PASS; APK built/installed and selected Android emulator screens verified. Two inherited analyze infos remain; full suite/web/physical-device acceptance unrun. [Report](CONTENT_CLOUD_IMPORT.md).

## Large catalog import audit — 2026-12-14

- Added local-only `prepare_content_import.py`, 7 preflight regression tests, reproducible inventory and an import review report. Prepared 891 original-ID/payload candidates under ignored scratch; no import or release transport added.
- Verified 860 vocabulary cards/31 grammar lessons and read-only live catalog schema/count/policies. Found 380 IDs exceed deployed int32 and missing review gate; recorded review/rights and app transport gaps.
- Owner excluded the small offline pilot from this batch. No source data deletion, Cloud mutation, Flutter UI change, commit, deployment or phase acceptance.

## Owner-requested Git snapshot — 2026-12-14

- Preserve existing UI, Gemini gateway, quota migration source, tests and evidence for the requested commit/push. No new deployment, Cloud migration or phase acceptance is authorized by this snapshot.
- Staged-file secret-pattern scan found no matches; `git diff --cached --check` passed. Local reference images under `test/anh/` are excluded.
- Current analyzer reports two `curly_braces_in_flow_control_structures` infos. `flutter test --no-pub --reporter compact`: 1153 PASS, 103 FAIL, including outdated text finders in catalog/entry/AI UI tests; historical PASS counts below do not establish acceptance of this snapshot. Full local log: `scratch/git-push-flutter-test.log` (ignored).

## Owner-approved Gemini chat enabled — 2026-12-14

- Reused `ai-gateway`, added validated chat generation and authenticated Flutter transport. Provider key stays server-only; non-chat operations remain unavailable.
- Applied exactly the separately approved quota migration: private metadata table, consent/identity checks, atomic shared caps and duplicate protection. Existing data/policies unchanged.
- Real Flash-Lite generation HTTP 200; debug APK installed and enabled composer opened. Local checks 13 PostgreSQL/10 Deno/31 Flutter PASS; two inherited analyzer infos. [Evidence and limits](GEMINI_CHAT_ENABLEMENT.md).

## Gemini connection checked from app — 2026-12-14

- Reauthenticated MCP and confirmed empty initial Edge Function list. Deployed one authenticated `ai-gateway` for real Gemini metadata connectivity using the Supabase secret; HTTP 200, missing/invalid sessions 401.
- Added AI-tab connection check and safe SDK call; debug APK built/installed and actual success message verified on emulator. Existing AI business gateway remains disabled. No key in client/logs, migration/database/RLS change or phase advance.
- Deno type check PASS; analyze reports two inherited info diagnostics. [Scope, checks and remaining limitations](GEMINI_CONNECTION_CHECK.md).

## Supabase/API-key connectivity audit — 2026-12-14

- Read project context, governance, manifests and Supabase/AI gateway configuration; preserved inherited edits.
- Live read-only public Auth settings: HTTP 200, Google enabled. Anonymous onboarding zero-row query: HTTP 401. An initial probe selecting `id` returned 400; corrected to `select=*&limit=0` to avoid assuming a schema column. No records retrieved.
- Dashboard secret presence/provider validity unverified; Flutter AI remains disabled and backend has no provider transport. No AI request, Cloud write, deployment or application change. Updated current state and existing-task evidence; no acceptance/phase change.

## Login/consent and Start flow sizing — 2026-12-14

- Login uses aligned checkbox/text rows, compact policy-link padding with retained 48dp touch targets, responsive page padding and inherited 52dp Google button height. Age-text tapping and existing consent/OAuth conditions remain intact.
- Survey choices share the minimum height measured from their actual text at current width/system scale; consistent top icon/text alignment, full-width progress metadata, 24dp header gap and matching summary headline role.
- Added 32 entry sizing cases across eight viewports/four scales. Focused 162 tests passed; updated runtime harness captures every survey step and both policy sheets. Latest full-suite/analyze/device results: [checkpoint](UI_SIZING_CHECKPOINT.md).

## Sibling card symmetry — 2026-12-14

- LearningGrid stretches cards within each row to the tallest natural content height; retains responsive columns, 16dp gaps and normal widths in incomplete rows.
- Home/Learning/AI Bento grid instances use zero card margin so horizontal and vertical gaps match. Standalone list cards retain their spacing.
- Added 33 alignment, spacing and long-text regression cases. Focused suite 763 PASS; full suite 1194 PASS; analyze clean. Runtime evidence and APK restoration: [checkpoint](UI_SIZING_CHECKPOINT.md).

## Global UI sizing repair

- Extended existing theme with logical-pixel AppDimensions; reused spacing/radius/palette/fonts and existing breakpoints. Standardized card/icon/button/input/logo/avatar/navigation sizing, inherited typography and retained page-width bounds.
- Welcome fills the available safe viewport and scrolls naturally, retaining login/onboarding actions. Removed fitting-based text shrinking from ordinary controls; text cards and metadata/actions grow/wrap. Fixed policy-sheet header/footer overflow without changing policy/auth behavior.
- Added/expanded viewport/DPR/text-scale, legacy, dialog/policy and keyboard matrices. Final current-source full suite **1161 PASS**, analyze clean; both refreshed emulator harnesses PASS. Source-aligned screenshots and restoration are tracked in the [checkpoint](UI_SIZING_CHECKPOINT.md). No commit, push, provider/Cloud mutation or deployment.

## 2026-12-13 — Direct UI continuation: catalog and four skill hubs

- Continued the inherited work directly at the owner's request, preserving all existing edits. Standardized catalog typography/palette, wrapped grammar/count/band metadata, reused a subtopic summary and removed decorative card shadows.
- Reused `StitchBentoCard` in Listening/Reading/Speaking/Writing hubs; moved accent controls/counts out of fixed toolbars and made matching/empty Reading search results responsive. Writing copy states AI assessment is unavailable.
- Full Flutter suite 258 PASS; final catalog/hub matrix 60 PASS after the final advanced-Grammar correction; analyze clean. Emulator fixture harness PASS with 29 after screenshots; normal APK rebuilt/installed/started. No phase acceptance or Cloud change. [Evidence](UI_CONSISTENCY_REPORT.md).

## 2026-12-13 — Left-pane continuation verification

- Read the actual Codex pane stopped by credit exhaustion; preserved existing UI edits and reference images.
- Fixed 9 informational Flashcard lints. Responsive matrix: 20 PASS; full Flutter suite before lint cleanup: 198 PASS; final analyze clean.
- UI remains PARTIAL; scope clarification requested against Phase 2 governance. Details: [checkpoint](UI_CONSISTENCY_REPORT.md). No Cloud mutation or publication.

## 2026-12-13 — Main source snapshot authorized

- Owner authorized committing/pushing the current source, migrations, tests and documentation to main. This does not apply pending Cloud migrations or authorize deployment.
- Pre-push checks: 178 Flutter tests, 61 backend tests, 49 local schema-remediation checks PASS; Flutter analyze clean; source scanner zero findings. Real owner-assisted Google onboarding/Home recovery verified separately. Scope/remaining acceptance limits remain documented above the historical reports.
- Private backups/runtime artifacts remain Git-ignored; personal reference images under test/anh are excluded from this snapshot. New catalog/assessment/identity migrations remain pending unless independently approved/applied; source publication does not change that state.

## Owner-requested security/data-contract remediation - 2026-12-13

Dataset Phase 3.6 remediation is implemented/local-verified within its reported scope; it does not add/open a main roadmap phase or change owner acceptance. [Report](dataset-integration/PHASE_3_6_REMEDIATION_REPORT.md), [regressions](dataset-integration/REGRESSION_TEST_RESULTS.md), [Dots handover](dataset-integration/HANDOVER_TO_DOTS.md). Pending security/typed-ID migrations were tested locally only, original answer/score exploits denied locally; upstream RAG validator changes await Dots and staging remains unverified. Offline pilot CONDITIONAL GO recommendation, staging/production NO GO. Existing task IDs/statuses retained; no bulk schema, Cloud apply, import, AI engine or dataset edit.


## Owner-requested dataset schema review - 2026-12-13

The owner authorized a bounded dataset Phase 3.5 audit/design review. This is not a new phase in the main 0-15 roadmap and does not accept Phase 2 or open later implementation. Review: [report](dataset-integration/PHASE_3_5_REVIEW.md), [tests](dataset-integration/TEST_RESULTS.md), [Dots handover](dataset-integration/HANDOVER_TO_DOTS.md). Dataset commit 0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951 verified; final offline 102 fixtures/5 units pass after Windows environment correction. Critical local answer-key/score findings and staging security remain blockers. Offline authoring CONDITIONAL GO is a recommendation pending owner approval; staging/production NO GO. No source/database/deployment/import or phase acceptance change. Existing CONTENT-01, DB-01/02, AUTH-01, REC-01, RAG-01, AGENT-01, EVAL-01 and QA-01 retain their implementation status; review evidence is attached without duplicate task IDs.


## 2026-12-13 — Approved Google login backend repair

- Final real owner-assisted verification PASS: survey save/Cloud readback, private screens/Home and reopening normal app to Home with persisted session. App left at Home. Full auth/cross-user matrix and whole-phase acceptance remain pending.

- Owner approved exact Cloud apply of existing onboarding/profile migrations 20261212150900 and 20261212160000, after SQL tests/dry-run and a private ACL-protected logical backup (fully decodable; no restore drill/encryption claim).
- Real Google session Retry recovers into authenticated survey; app consent RPC persists actual owner consent. Original counts preserved; 33/33 tables RLS enabled, 36 validated FKs/zero orphans, anonymous onboarding/RPC access denied. Catalog migration excluded. [Evidence and limits](AUTH_LOGIN_REPAIR.md).

## 2026-12-13 — Owner-assisted real Google sign-in check

- Owner performed consent/account authentication on Pixel 7 Pro; app returned to profile configuration error and retry reproduced it. Public zero-row learner_onboarding probe returned HTTP 404/PGRST205; Home entry remains BLOCKED. No token extraction, source fix, Cloud migration or acceptance change. [Details](APP_FUNCTIONAL_SMOKE_20261213.md#owner-assisted-real-google-sign-in-follow-up).

## 2026-12-13 — Owner-requested emulator functional smoke

- Opened Pixel 7 Pro; reran 171 unit/widget tests, 1 mocked emulator UI test and static analysis successfully.
- Built/installed/launched normal app, checked Welcome/auth-sheet cancellation/survey entry; left normal app running for owner. No source or Cloud change; real authenticated integration unverified. [Report](APP_FUNCTIONAL_SMOKE_20261213.md).

## Current authority — strict Phase 2 (2026-12-13)

Final Phase 2 local checks: 171 Flutter PASS, 25 Python tool PASS, 61 signed-token backend PASS, six real loopback HTTP checks PASS, analyze/SQL/APK build PASS, source/APK/eligible-log scans 0 findings, 288 local Markdown links valid. Owner confirms exposed-key rotation; historical locations remain documented. Actual Supabase user-token acceptance is BLOCKED until authorized local token/boundary decision, and owner acceptance is pending. No Phase 3 Go, Cloud migration/provider call/client AI enable/commit/deploy.

Owner replaced parallel PARTIAL phase progression with strict Phase 0–15 sequential gates; Phase 2 only. Merged instructions into existing AGENTS.md with explicit owner authorization, retained all prior source/history, and consolidated Phase 5.1/5.1B follow-up into Phase 3/4/5 tasks. Owner confirmed exposed LLM keys revoked/rotated. Added local backend security infrastructure, broader redacted scanners/tests and cache ignores; exact final results/limits: [Phase 2 completion report](PHASE2_COMPLETION_REPORT.md).


## 2026-12-13 — Old StudyDeck backup downloaded

- Owner requested backup of old project `ddbvzrzsqoaacsprlmah`; subsequent deletion request was explicitly cancelled, user will handle deletion manually. No cloud project deleted or modified by backup export.
- Native PostgreSQL custom archive downloaded, including public/managed schema data and Auth. Archive fully decoded successfully with pg_restore; ZIP integrity and SHA-256 verified. Roles exported without login passwords. Storage object count zero; no object files to download.
- Private bundle retained only in Git-ignored, ACL-restricted `scratch/backups/StudyDeck-old-20261213-141745.zip` (540135 bytes). Temporary connection script removed; no credentials or account rows printed or committed. Actual restore not performed; external OAuth/platform/Edge Function secrets are outside the database archive.
- This backs up the OLD project only. The StudyDeckAI production backup/restore and migration acceptance gates remain unchanged.

## Phase 5.1B — 2026-12-13: cloud staging selected

Final Phase 5.1B LOCAL regression: 171 Flutter and 18 Python PASS, analyze clean, expanded SQL consent/catalog impact PASS, APK build PASS, source/APK scans 0 findings, 274 local Markdown links valid. CLOUD STAGING/OAuth/two-JWT/DEVICE and backup restore remain BLOCKED or UNVERIFIED. No production migration or Flutter config change.

Owner selected separate Supabase cloud staging; production migration remains explicitly prohibited. Production read-only snapshot: 32 tables, 1 Auth account/1 public profile, 18 catalog rows, 0 consent-restricted learning rows, 43 policies, 35 validated FKs/0 orphans, 0 Storage buckets/objects. Backup API lists no restore points; PITR false, actual billing tier and restore capability unverified. No confirmed staging ref yet; older StudyDeck project is not staging. LOCAL tests do not establish CLOUD STAGING/DEVICE acceptance. See [staging report](PHASE5_1_STAGING_REPORT.md) and [production gate](PRODUCTION_MIGRATION_CHECKLIST.md). Phase 5.1/5.1B and SEC-001 remain PARTIAL; AI disabled, Phase 6 unstarted.


## Phase 5.1 — 2026-12-13

Final local verification: 171 Flutter tests PASS (+12 over 159), final analyze clean, 18 Python PASS, SQL local PASS, final APK build/install/start PASS (Welcome only), source/APK scans 0 findings, 250 Markdown links valid. Live schema rollout/OAuth/two-JWT/device acceptance remain BLOCKED or UNVERIFIED. 

Phase 5.1: verified production configuration/history and missing onboarding table/RPCs using read-only CLI; dry-run lists exactly three pending files. Added guarded real-API acceptance harness, safety tests and metadata audit SQL/snapshot; client remediation delegated via user-authorized Herdr. No remote migration, AI enabling, commit/push or Phase 6. See [Phase 5.1 report](PHASE5_1_REPORT.md).


## Runtime review — 2026-12-13

Phase 5 remains PARTIAL. Normal emulator startup exposed a confirmed cloud API blocker: HTTP 404 / PGRST205 for public.learner_onboarding. Authenticated profile loading is blocked; generic connectivity copy obscures the backend configuration failure. Local checks rerun: analyze clean, 159 Flutter tests PASS, debug build/install/launch successful. Live readiness is not established by mocked visual tests. No remote migration or app-code change performed. Findings, limits and remediation acceptance: [Phase 5 review](PHASE5_REVIEW.md).


## 2026-12-13 - Phase 5 / UI-01

- Audited 56 screen files and 49 literal + 7 loop route patterns; classified 38 KEEP, 11 RESTYLE, 3 REFACTOR, 4 BLOCKED with source/caller evidence. Preserved prior uncommitted changes.
- Standardized existing Material 3 theme/ColorScheme/TextTheme, spacing/radii/buttons, readable semantic category colors and offline Be Vietnam Pro assets/OFL. Kept #4F46E5 and actual logo. Canonical root design doc supersedes dated five-tab/tiny-font rules without deleting history.
- Reused buttons/cards/header; shared responsive page/grid/stat/hero/state and survey layout. Restyled Welcome, four survey steps/result and contextual auth sheet without schema/consent/OAuth implementation changes.
- Four-tab StatefulShell navigation; Flashcards/chat/skills retained. Android back to Home, detail pop, same-user tab preservation, cross-account reset and malformed payload safety covered.
- Reworked Home/Profile presentation around actual scoped data; no invented daily plan, 280-word fallback, derived band/mastery or static skill scores. AI Center explicitly unavailable; no gateway/provider/recommendation/RAG/Agent implementation.
- Retained starting-point route now clearly offers survey instead of pretend placement. Settings no fake notification success or unverified support-contact claims; policy content/age unchanged.
- Found/fixed blocked-scope logout -> reauth sheet loop while retaining private-route denial. Extended A-B-A/logout regression, including Settings and tab search-state reset. No removed/weakened assertions; two title expectations updated for approved copy.
- Final verification completed: full Flutter suite 159/159 PASS (+18 over baseline 141; full log saved in `scratch/anty-phase5-output.log`), emulator mock-identity visual integration PASS (all 12 final `after` screenshots plus `before/welcome.png` visually inspected individually), 14 Python tests PASS, local SQL/RLS regression PASS, `flutter analyze --no-pub` clean. Normal production-entry debug APK (`build/app/outputs/flutter-apk/app-debug.apk`, 224,855,161 bytes) verified with 0 secret findings and 0 integration-test fixture hits across 615 APK entries; source secret scan 0 findings; 29 Markdown files / 227 valid local links / 0 missing; `git diff --check` clean. Flutter runner first auto-uninstalled its test app; rerun uses `--no-uninstall`, native retention not inferred.
- [Report](PHASE5_REPORT.md), [screens](SCREEN_SPECIFICATIONS.md), [flows](USER_FLOWS.md), [screenshots](screenshots/phase5/README.md). Phase 5 overall PARTIAL with physical/full-legacy limits, all Phase 2-4 blockers unchanged. No Phase 6, cloud migration/write, commit, push or deploy.


## 2026-12-13 - Phase 4 / DATA-01

- Implemented SDK user/session scope, per-owner preferences envelope, serialized nested transactions and safe decoder errors.
- Isolated existing flashcard/review/favorite/deck/history/grammar/reading/writing/chat/profile stores; removed invented initial local personal word/progress/streak.
- Recreated router and widget tree per session generation; invalidated stale repositories and guarded expired/blocked sessions.
- Scoped recordings and imported media copies, retaining original/legacy sources.
- Preserved unknown-owner history in place; added versioned matching-ID avatar copy and malformed-value quarantine.
- Added bounded pending-operation foundation, with production dispatcher intentionally unconfigured until a verified server idempotency contract exists.
- Added meaningful unit/widget/SDK-mock tests and documented [storage isolation](DATA_ISOLATION.md), [legacy migration](LOCAL_STORAGE_MIGRATION.md) and [Phase 4 verification](PHASE4_REPORT.md).
- Phase 4 remains PARTIAL for live/device/sync acceptance; Phase 2-3 blockers preserved. No production migration, deletion, commit, push or deployment. Phase 5 awaits approval.


## 12/12/2026 — Phase 3 Database & Authentication

- Owner chấp nhận Phase 2 PARTIAL và duyệt Phase 3 độc lập AI Gateway; giữ SEC-001 rotation/server/live LLM BLOCKED, AI disabled. Giữ working tree cũ, không mở Phase 4.
- Live read-only audit: 32 tables, 266 columns, 99 constraints, 70 indexes, 43 policies; effective grants/role protection; 35 FK validated và 0 orphan; storage không bucket/policy app. Đọc public Auth settings xác nhận Google enabled, không login. Metadata snapshots không user rows. Platform RLS event-trigger function đã đọc definition: chỉ enable RLS trên public CREATE TABLE, fixed pg_catalog search_path.
- Tạo hai additive migrations bằng CLI, resequence file chưa applied sau dependency pending: 20261212160000 learner_profile_integrity và 20261212161000 approved_catalog_access. Không sửa initial đã applied hoặc onboarding pending cũ. Nullable targets/placement, survey labels tự khai, constraints/completion invariant, strict idempotency/CAS, profile RPC từ session và review-status pending + restrictive policies. Chưa chạy remote.
- Source: sửa UUID profile ID; thêm LearnerOnboarding typed record; sync chỉ clear draft sau readback đúng; profile sync lỗi không báo thành công; safe errors; SDK refresh/revocation/network states; auth presentation cache clear khi đổi account; guard cùng method dùng cho router/tests. Survey input và đơn vị thời gian bounded. Không scope/migrate toàn bộ learning history ở đây.
- SQL runner local: PostgreSQL WASM/PGlite0.6.3 + vector0.1.3; clean + existing schema, dependency fail/rollback, dữ liệu 32 bảng giữ nguyên, anon/A/B RLS/role/FK/unique/check/idempotency/transaction-failure tests PASS. PostgreSQL local19.0 khác live17.12; fixtures auth/JWT, không phải Supabase GoTrue stack. Docker daemon unavailable. Không test concurrency đa connection hoặc signed-JWT RLS live.
- Regression: **120 Flutter tests PASS** (baseline102 giữ nguyên +17 auth/session/sync/guard/model +1 draft input); **14 Python tests PASS**; flutter analyze sạch; APK debug build PASS. Scanner source và APK historical fallback comparison 0 findings trong giới hạn. Không khôi phục fake AI scores/transcript/placement/diagnosis hoặc log token.
- Test harness mới ban đầu thiếu request trong mock HTTP Response khiến PostgREST parser lỗi; đã sửa fixture theo SDK. Test expired session phát hiện refresh trùng initialSession trong lúc loading; đã chặn refresh trùng. RPC không params gửi JSON null, test kiểm đúng không có owner client-supplied. Không xóa/làm yếu baseline assertions.
- Bổ sung ca SDK refresh nền lỗi sau expiry khi app đã ready: chuyển error/retry, không để guard tiếp tục ready. RPC profile edit giữ last_login_at cũ thay vì ghi một lần đăng nhập giả. Build cuối có lỗi tải Maven/TLS ở lần Gradle đầu, Flutter tự retry hữu hạn và build thành công (exit 0).
- Cập nhật schema audit vào tài liệu root hiện hữu, migration/recovery guide vào supabase/README hiện hữu; tạo AUTHENTICATION_FLOW cho state/manual setup/acceptance, không nhân bản context/schema/guide. Bỏ lệnh db push legacy khỏi supported workflow; raw SQL seed nguy hiểm vẫn giữ làm lịch sử và không chạy.
- Kiểm tra Markdown cuối: 22 files, 83 local targets, 0 missing; git diff --check sạch. Supabase live PostgreSQL17.12 khác engine local19.0, được ghi rõ để không suy SQL local thành chứng nhận live.
- Phase 3 **PARTIAL**: chưa staging/production migrations, allowlist/Google Cloud config, real OAuth/device và RLS với hai signed identities. Legal/guardian/retention decisions còn mở; inactive legacy contracts và assets governance ghi trong schema/GAP. Dừng trước Phase 4 User Data Isolation; không production mutation, delete, paid cloud service, commit/push/deploy.

## 12/12/2026 — Phase 2 theo phê duyệt Security Hardening

- Xác nhận hướng incremental, canonical context ở gốc; cập nhật roadmap/thứ tự backlog, giữ IDs cũ và map SEC-001–004. Chỉ Phase 2; Phase 3 trở đi chưa triển khai.
- Audit source/config/build/logging/backend thực tế; chưa có backend LLM thích hợp trong repo, remote function chưa đủ công cụ để xác minh. Ghi đề xuất Supabase Edge Function và contract auth/owner/schema/quota/timeout/secrets trong SECURITY; giữ client disabled.
- Bổ sung OCR typed errors, Tutor unavailable/dispose cancellation; model identifier validation và safe translation logs; seed utility chỉ log exception type. Không chạy dịch/seed/provider.
- Secret scanner mở rộng extensions, provider/service-role env trong client, private asset và tracked-env guard; thêm ignore signing/private key formats và giải thích env example không dùng cho Flutter.
- Thêm 3 AI unit tests (log/retry/duplicate), 1 widget test production unavailable giữ input/prefs và retry; 3 scanner + 2 translation tests. Giữ test/assertion cũ. Widget harness ban đầu thiếu GoRouter và chọn trùng icon; đã sửa, không che exception/hit-test warning.
- Kiểm chứng: analyze sạch; toàn bộ **102 Flutter / 14 Python PASS**; APK debug PASS. Tăng từ baseline 73/4 nhờ 29/10 regression, không giảm test. Source scan 0; APK so khóa fallback lịch sử 0. History scan exit 1 với 10 encoded fallback + 59 provider-access positions lặp qua commits: yêu cầu owner rotation vẫn mở.
- Thêm local Markdown target checker: 21 Markdown files, 51 local targets, 0 missing. Sửa hai link LICENSE trong notice snapshot sang upstream đã kiểm tra, không đổi nội dung cấp phép. Registry tài liệu trùng/mâu thuẫn trong SECURITY; không xóa tài liệu cũ hoặc copy context.
- Phase 2 **PARTIAL** vì SEC-001 server/rotation còn BLOCKED; SEC-002–004 DONE chỉ trong phạm vi client/config local đã nêu. Chưa live AI/OAuth/RLS/device/release verification. Không migration, user-data delete, cloud service, rotate, commit/push/deploy hay rewrite Git history.

## 12/12/2026 — Tiếp nối gate AI client

- Tiếp nhận các thay đổi AI đang dở từ phiên Codex trước; giữ nguyên các thay đổi auth/onboarding và dữ liệu chưa commit.
- Xác minh client bỏ credential/provider access, báo chưa khả dụng khi chưa có server được nghiệm thu; strict response parsing và lỗi an toàn thay fallback điểm/transcript/placement giả. Thêm/bổ sung trong phiên trước: `ai_gateway.dart`, `ai_error.dart`, `ai_response.dart`, `ai_evaluation_parser.dart`, `ai_diagnostics.dart`, AI regression tests và secret scanner.
- Sửa thêm `speaking_practice_screen.dart`: recorder lỗi không bật timer giả; mounted guard sau transcription. Format các file Dart thuộc batch AI bằng Dart SDK thực tế (wrapper `dart format` bị treo, đã dừng và chạy SDK executable).
- Kiểm chứng: `flutter analyze --no-pub` PASS; `flutter test --no-pub` 98 PASS (gồm 25 AI tests); `python -m unittest discover -s tool -p 'test_*.py'` 9 PASS; `flutter build apk --debug --no-pub` PASS; `python tool/scan_secrets.py` và `--apk build/app/outputs/flutter-apk/app-debug.apk` 0 findings. Lần gọi unittest theo tên module ban đầu lỗi import do tool directory chưa trên sys.path; chạy discovery đúng thư mục đã PASS.
- Giới hạn: scanner mẫu hữu hạn; APK scan so sánh khóa fallback lịch sử, không kiểm chứng toàn bộ secrets. Khóa đã commit cần owner revoke/rotate. Chưa có AI server/quota/live provider, chưa test UI/recording trên thiết bị; account-scoped history/progress vẫn là DATA-01. Không migration, commit, push, deploy hoặc sửa production.
