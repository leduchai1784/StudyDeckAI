# Phase 2 — Security Hardening

## Current accepted boundary — 2026-12-14

**Phase 2 DONE after final SEC-001–004 review; Phase 3 Database & Authentication active/PARTIAL by owner instruction.** Current chat boundary: Flutter authenticated SDK→Supabase Edge `ai-gateway` v5→server Gemini. Handler verifies bearer online with Auth, rejects anonymous/body identity, bounds input/history/output/deadlines, returns safe errors and reserves consent-gated durable duplicate/quota before generation. No privileged client/direct Flutter provider credential; non-chat AI business operations unavailable. `verify_jwt=false` leaves verification with the reviewed handler, not anonymous access. Historical diagnostic Python requires no deployment.

[Final evidence and limitations](PHASE2_COMPLETION_REPORT.md): 9 executed live negative/method probes PASS; fresh authenticated subset unexecuted without saved emulator session, prior real integration retained. Source/log/existing APK scans zero findings within coverage; historical rotation owner-attested. No paid generation or Cloud write here. **Dated disabled-client/no-Edge/no-quota/active-Phase-2 statements below are historical, superseded by this section.**

## Current authority — strict Phase 2 (2026-12-13)

Only Phase 2 security infrastructure is authorized. Flutter AiGateway.disabled remains unchanged; no actual provider adapter/call, real AI output or paid operation is enabled. Owner confirms historical exposed-key revocation/rotation; this is owner-attested, not a provider account audit. Current architecture and security acceptance are below; older cloud-staging/deployment proposals are historical. [Phase 2 completion report](PHASE2_COMPLETION_REPORT.md).

### Current gateway architecture — security infrastructure only

Audit found no existing Python HTTP backend to reuse; `backend/gateway.py` adds one minimal FastAPI diagnostic service. Existing Python translation/import tools are administrative utilities, not a client-facing AI backend. This section is the architecture source; [backend/README.md](../backend/README.md) owns local commands/operating limits. No duplicate architecture document is created.

The intended boundary remains Flutter → authenticated backend → approved server provider adapter. Currently Flutter has no transport and stays disabled; backend has no production provider adapter and readiness/diagnostic report unavailable. Test-only injected probes are never user AI results. No model/URL/prompt proxy, business evaluation, recommendation/RAG/agent pipeline or Cloud mutation is introduced.

| Control | Actual local implementation / evidence boundary |
|---|---|
| Server environment | Validated HTTPS Supabase issuer and nonempty server credential; constant startup failure, secret field excluded from repr. No provider key in Flutter/assets or source defaults |
| JWT trust | Fixed RS256/ES256 allowlist; issuer-derived HTTPS JWKS URL, no redirects or token-supplied jku/jwk/x5u/crit trust; bounded fetch/key count/cache. Verify signature, issuer, configured authenticated audience, exp/iat/sub and authenticated nonanonymous UUID identity |
| Ownership | Session subject is authority; diagnostic path owner must match verified subject; extra body user_id rejected. No service-role bypass or database access |
| Input/resource bounds | Strict diagnostic-only schema; streamed byte/header/token/request/JWKS/probe limits. No arbitrary provider operation; safe constant response codes, no raw validation/exception payload |
| Rate/duplicate controls | Atomic per-user local window and idempotency cache, concurrent duplicate rejection/cached terminal response, bounded maps. Single process only, cleared on restart; not durable/multi-instance/project-spend enforcement |
| Retry/timeouts | Explicit timeouts; zero automatic retries is intentional bounded behavior. No provider side effect is repeated by an error fallback |
| Health/readiness | Liveness contains no config/secrets; readiness fails unavailable while provider adapter is absent. API docs disabled; no anonymous diagnostic access |
| Logging | Fixed status/error event codes; no authorization headers, tokens, bodies, key values or exception text. Loopback Uvicorn command disables access logging; external ingress/platform logging/TLS not certified |
| Verification | Generated signed local tokens and real crypto/claims checks, controlled JWKS/probe dependencies. Not actual Supabase-issued JWT, OAuth, RLS, provider output or public deployment acceptance |

Do not deploy publicly, enable client AI, or add paid provider operations on these in-memory quota controls. A future adapter/deployment requires a separately accepted durable atomic quota/idempotency/budget and actual identity/transport review. The current scope deliberately cannot make a paid provider request. Historical durable-quota target below remains a deployment requirement, not a claim implemented by local maps.

### Current secrets and acceptance authority

Owner has confirmed all historically exposed LLM keys revoked/rotated. This clears the missing-owner-confirmation gate only; no provider API/console audit or automatic rotation was performed. History still reports revoked historical locations, with values withheld. Existing public Supabase publishable/anon key remains legitimate client configuration. No service-role token is used as a learner identity.

Source, history, eligible local logs and APK use separate scanner scopes. Operator env/private backups/caches are excluded from source traversal; tracked env and private Flutter asset declarations remain checked. APK complete key material is distinguished from a crypto parser's delimiter strings. These bounded rules cannot prove absence of all binary/obfuscated/private-data formats. Final commands/results and current task acceptance are maintained in [completion report](PHASE2_COMPLETION_REPORT.md).


## Phase 5 UI/security regression - 13/12/2026

UI-only foundation preserves AiGateway.disabled, owner-scoped stores, draft conflict rules and session-derived identity. Four-tab navigation reuses Phase 4 router reset; A-B-A test verifies no private route extras/search cache survive an account change. Profile presentation removed unsupported score/count fallbacks. Blocked/expired ready scope now allows only public /reauth and /login to avoid a reauth-sheet loop; private routes remain denied. Added explicit regression and retained existing AI/isolation tests.

[Phase 5 report](PHASE5_REPORT.md), [UI flow](USER_FLOWS.md). Actual emulator screenshots use synthetic identity and MockClient in integration_test only; final APK is rebuilt from lib/main.dart, scanned with 0 secret findings (source and APK) and verified to exclude integration-test fixture identifiers (0 hits across 615 APK entries). Font assets have OFL/license hashes and are not private learning data. No new secret/provider call or production mutation. SEC-001 and all Phase 2-4 cloud/native blockers remain PARTIAL/BLOCKED; no physical/native storage or signed-JWT certification.


## Phase 4 isolation/security regression - 13/12/2026

DATA-01 adds owner/session leases, fail-closed versioned preferences, stale-response rejection, fresh navigation scope, owner-scoped temporary media and bounded owner-specific outbox foundation. Profile presentation is no longer read from unowned raw cache keys. Unowned learning history remains excluded, with no implicit import on login. Decoder failures use fixed messages without embedding private source. [Privacy boundaries and inventory](DATA_ISOLATION.md), [migration recovery](LOCAL_STORAGE_MIGRATION.md), [verification](PHASE4_REPORT.md).

No encryption claim: preferences, SDK-managed local auth storage and temporary media still require native/device threat review. No service-role/OAuth/LLM secret added, no direct LLM client request, AI Gateway remains disabled. SEC-001 rotation/backend/live LLM blockers remain PARTIAL/BLOCKED. Existing RLS stays enforced; local SQL claim fixtures do not prove real JWT authorization.


## Cập nhật regression Phase 3 — 12/12/2026

Owner chấp nhận Phase 2 local PARTIAL và cho phép Phase 3 độc lập với AI Gateway. **SEC-001 không đổi**: rotation chưa xác minh, server gateway/live LLM chưa nghiệm thu; client vẫn disabled, không thêm provider key/direct request/fake fallback. 120 Flutter tests (giữ 102 baseline), 14 Python, analyze/APK debug đạt; source/APK historical-key comparison không phát hiện trong giới hạn scanner. Báo cáo lệnh cuối tại CHANGELOG.

Phase 3 thêm session-derived profile RPC, strict onboarding readback/idempotency, nullable/self-assessed fields, role/audit column restrictions và approved-only catalog RLS trong migration local; không apply remote. Live metadata/grants và 35 FK orphan checks chỉ đọc. Local anon/A/B SQL tests dùng PostgreSQL WASM auth fixtures, không chứng nhận live JWT/GoTrue. Auth errors không trả raw exception; presentation cache clear khi identity đổi; toàn bộ local history isolation vẫn Phase 4. Storage chưa có bucket/policy, không mở public để né lỗi.

Xem [auth flow/acceptance](AUTHENTICATION_FLOW.md) và [migration guide](../supabase/README.md). Nội dung Phase 2 dưới đây là lịch sử bàn giao; trạng thái chờ phê duyệt Phase 3 ở cuối đã được owner thay bằng approval Phase 3, và hiện dừng trước Phase 4.

Ngày: 12/12/2026. Nguồn phê duyệt: yêu cầu “APPROVAL – ROADMAP & PHASE 2: SECURITY HARDENING” trong phiên làm việc. **Trạng thái chung: PARTIAL; chưa đóng SEC-001 vì backend và owner rotation còn BLOCKED.** Đã thực hiện các thay đổi local bên dưới; dừng trước Phase 3.

## 1. Phạm vi và bằng chứng audit

Đã đọc AGENTS, PROJECT_CONTEXT ở gốc, CURRENT_STATE/GAP_ANALYSIS/ROADMAP/TASKS; giữ mọi thay đổi chưa commit của các phiên trước. Báo cáo bao gồm phần AI đã sửa ở phiên Codex trước và phần bổ sung trong phiên này, không nhận các thay đổi auth/onboarding cũ là thành quả Phase 2.

| Khu vực | Kết quả kiểm tra |
|---|---|
| Flutter AI | `GeminiAiTutorService` là service được consumer thật dùng. Singleton production dùng `AiGateway.disabled`; không provider URL/key, không HTTP transport production. `forTesting` chỉ nhận transport giả do test truyền vào; không có cấu hình env để bật provider |
| Backend API | `lib/core/network/api_client.dart` trả map rỗng; `EnvDev/EnvProd` và `ApiEndpoints.aiTutor` chỉ là chuỗi cấu hình, không chứng minh có backend. `AiTutorService`, Writing/Speaking services dùng chung là placeholder |
| Supabase | Repo có config/migrations/tests/seed; không có `supabase/functions/` hoặc mã endpoint LLM. Công cụ Supabase hiện có chỉ hỗ trợ database/docs, không có inventory/deploy Edge Functions. Không khẳng định remote không có function; trạng thái đó UNVERIFIED, chưa có endpoint đủ bằng chứng để tái sử dụng |
| Python | `tool/translate_ielts_vi.py` là CLI quản trị có gọi provider, không phải web backend cho Flutter. Chỉ dùng env do operator cấp; thiếu cấu hình thì dừng, không đọc khóa Flutter. Không chạy dịch hoặc gọi provider trong phiên |
| Config/build | `.gitignore`, `.env.example`, pubspec assets, app config, Android Gradle/manifests, iOS generated config và platform files được đối chiếu. Không thấy env provider đóng gói; service-role JWT không được phát hiện theo scanner. Public Supabase anon key được giữ nguyên. Android release hiện dùng debug signing: chưa đạt release readiness, thuộc PLATFORM-01 |
| Logs | Production AI không in exception/payload/prompt/token. AppLogger chỉ debug và các caller hiện có dùng thông báo cố định hoặc runtimeType. Công cụ dịch bỏ raw model/error output; seed utilities chỉ in runtimeType khi lỗi, không chạy seed |
| Nguy cơ secret | Scanner mở rộng cho SQL/text/build/native/TS/JS config; kiểm tra asset env/credential, env đã tracked, provider/service-role env trong `lib`. File env operator chưa tracked không bị đọc; scanner chỉ báo vị trí/rule, không in match |

Đây là audit source/config và kiểm chứng local; không phải penetration test, cloud secret inventory, kiểm chứng RLS thực tế hoặc chứng nhận release.

## 2. Vấn đề và xử lý

| Vấn đề | Xử lý / rủi ro còn lại |
|---|---|
| Khóa LLM dự phòng base64 từng nằm trong client | Đã bỏ getter/fallback/direct requests. History scanner vẫn phát hiện vị trí lịch sử; owner cần revoke/rotate. Không dùng khóa để thử hiệu lực |
| Client gọi provider không kiểm soát quota/quyền server | Vô hiệu hóa đường gọi; không chuyển secret sang Flutter env/dart-define. Server an toàn chưa có: BLOCKED |
| Writing trả band 6.5 khi lỗi; Speaking suy điểm theo số từ hoặc transcript mẫu | Đã bỏ nhánh tạo kết quả. `AiEvaluationParser` bắt buộc score/feedback đúng kiểu, range và bước band; pronunciation cần audio. Bài làm/bản thu không bị xóa bởi lỗi AI |
| Reading diagnostic fallback phần trăm và total=10 | Count lấy từ câu trả lời thật, không suy số đúng từ phần trăm model; response thiếu/sai trả lỗi |
| Shadowing/flashcard phát âm dùng điểm/word match mẫu | Đánh giá phải từ response hợp lệ; từ/độ dài/status/confidence/score được kiểm tra. Không có response thì không có đánh giá |
| Placement mô phỏng | `ai_assessment_screen.dart` báo unavailable; không tạo trình độ/plan AI giả |
| Xử lý lỗi không thống nhất | `AiException` + `AiErrorCode` và thông báo an toàn dùng ở Tutor, Writing, Speaking, OCR, shadowing, flashcard, Reading/Listening diagnostic |
| False recording success | Khởi động recorder lỗi không bật timer giả. Không gọi setState sau await transcription nếu screen đã dispose |
| Thông báo Tutor “Sẵn sàng 24/7” sai trạng thái | Đổi thành “AI hiện chưa khả dụng”; dispose hủy kết quả chat đang chờ |
| Asset hoặc env bị commit có thể lọt scanner | Asset guard và scan env tracked đã thêm regression; ignore bổ sung private signing/key formats. `.gitignore` không tự gỡ file đã tracked; scanner vẫn cần chạy |

Các sample essay/answer do người dùng chủ động chọn có nhãn mẫu/demo; nguồn bài học/đáp án và so sánh chính tả theo dữ liệu thật không bị xóa. Không còn dùng chúng để tự thay AI response thất bại. Profile analytics F05 vẫn là vấn đề riêng ở PROFILE-01; không tuyên bố mọi con số trong app đã được xác thực.

## 3. Kiến trúc gọi LLM sau sửa

```mermaid
flowchart LR
    UI[Flutter AI consumers] --> S[GeminiAiTutorService]
    S --> G[AiGateway.disabled]
    G --> E[Service unavailable và giữ input]
    T[Tests] --> F[Transport giả qua forTesting]
    F --> V[Strict response parser]
```

Không có LLM network request nào từ production client hiện tại. Các lỗi không được thêm thành chat thành công; Writing/Speaking/diagnostics chỉ nhận kết quả sau validation. Không có đường persist mastery/history/progress từ failure trong các consumer AI đã audit. Không xóa lịch sử cũ hoặc dữ liệu người dùng để che lỗi.

Phương án đề xuất khi đủ đầu vào: tái sử dụng Supabase Auth và bổ sung **một Supabase Edge Function**, không dựng thêm service trả phí. Flutter chỉ gửi session + operation/payload tới endpoint server; provider secret nằm ở server. Cơ chế auth và quản lý secrets được đối chiếu với [Supabase function auth](https://supabase.com/docs/guides/functions/auth) và [server secrets](https://supabase.com/docs/guides/functions/secrets). Đây là đề xuất, chưa phải implementation/deployment.

| Yêu cầu trước khi bật endpoint | Contract cần nghiệm thu |
|---|---|
| Authentication | Xác minh access token Supabase phía server; missing/expired/invalid bị từ chối trước gọi provider |
| Authorization/user scope | Identity từ session đã xác minh; bỏ qua/reject forged user ID. Đọc/ghi DB và storage theo owner/RLS; không nhận unrestricted SQL/URL/tool |
| Input validation | Whitelist operation/schema/kiểu/độ dài/history; media có size/MIME phù hợp; validate trước gọi provider. Client media hiện giới hạn 8 MiB, không thay thế server validation |
| Rate limiting | Giới hạn bền vững, atomic theo user + ngân sách toàn dự án trước gọi provider; không dùng Map trong memory cho distributed quota. Chọn giải pháp phù hợp Supabase hiện có, không tự thêm Redis trả phí. [Tài liệu rate limiting](https://supabase.com/docs/guides/functions/examples/rate-limiting) là tham khảo, không phải cấu hình đã triển khai |
| Timeout/retry | Deadline server/provider hữu hạn, hủy upstream khi quá hạn; client timeout hiện 30s. Chỉ retry có giới hạn cho tác vụ an toàn; không tự retry tạo mutation/charge trùng |
| Error handling | Envelope thành công `output`; lỗi chuẩn hóa 401/403, 408/504, 429, 422, 5xx; không chuyển raw provider error/prompt/stack/key tới UI/log |
| Secrets/logging | Env/secret manager server; owner cấp key mới sau rotation; logs chỉ request ID, operation, safe error code và duration, không nội dung nhạy cảm |
| Verification | Test anon/expired/forged owner/quota concurrency/payload/media/timeout/malformed output; staging live với key và budget do owner duyệt; chỉ bật client sau nghiệm thu |

## 4. Error states và dữ liệu

Loading và success là state của từng screen; empty/network/timeout/unauthorized/rateLimited/invalidResponse/serviceUnavailable/insufficientContext/cancelled là typed errors. Không auto retry loop. Tutor trả input về ô nhập sau failure; người dùng gửi lại thủ công. Writing/OCR giữ văn bản và file đính kèm; Speaking/shadowing giữ file đang có sau AI failure. Chọn ghi lại/reset là thao tác người dùng, không phải fallback.

`AiGateway` test từ chối reply nếu user đổi trong request. Việc đó không giải quyết local history/caches cũ dùng chung: **DATA-01 còn mở**, không triển khai Phase 4 ở đây.

## 5. Kiểm thử và acceptance

| Kiểm tra đã chạy trong phiên | Kết quả |
|---|---|
| `flutter analyze --no-pub` | PASS, No issues found |
| `flutter test --no-pub` | PASS, 102 tests, không xóa test hoặc làm yếu assertion cũ |
| `python -m unittest discover -s tool -p 'test_*.py'` | PASS, 14 tests |
| `flutter build apk --debug --no-pub` | PASS, `build/app/outputs/flutter-apk/app-debug.apk` |
| `python tool/scan_secrets.py` | 0 findings trong source/config được quét |
| `python tool/scan_secrets.py --history` | Có historical findings; exit 1 là cảnh báo thật, không phải PASS/sạch lịch sử |
| `python tool/scan_secrets.py --apk build/app/outputs/flutter-apk/app-debug.apk` | 0 match của encoded/decoded historical fallback trong APK debug mới |
| Markdown local target checker | PASS: 21 Markdown files, 51 local targets, 0 missing. Không kiểm tra anchors hoặc mọi external URL |

Baseline Phase 0–1 là 73 Flutter và 4 Python tests. Hiện tăng **29 Flutter** (28 test AI unit + 1 widget test unavailable/retry/persistence) và **10 Python** (7 secret scanner tests + 3 translation/security tests thêm so baseline); không bớt test. Phiên tiếp nối trước có 98/9; phiên này thêm 4 Flutter và 5 Python.

12 nhóm regression yêu cầu được bao phủ: chat success; timeout; network/5xx failure; unauthorized/session switch; malformed/empty output; rate limit; no fake Writing/Speaking scores; no fake transcription/shadowing; failure không persist chat/history; giữ snapshot preferences/mastery; provider/service-role không vào client config/assets; safe error text và không log raw diagnostics. Success dùng transport giả, không chứng minh provider thật hoặc backend authorization thật.

Widget test mới ban đầu lỗi do thiếu GoRouter rồi chọn nhầm icon gửi trùng trong prompt cards; đã sửa harness/router và dùng key xác định nút gửi. Test retry đợi snackbar đóng và xác nhận lỗi mới hiển thị, không tắt hit-test warning để che thao tác bị chặn.

Acceptance client local đạt: bỏ secret/fallback unsafe; không fake AI error result; lỗi rõ; failure không persist; regression/static analysis đạt; manual actions ghi rõ. **Acceptance server chưa đạt**: chưa có endpoint auth/quota/secrets và chưa xác minh rotation. Phase 2 không được đánh DONE toàn bộ. UI/recording thực trên thiết bị và release artifact chưa kiểm chứng trong phiên này.

Scanner là công cụ pattern hữu hạn, không bảo đảm phát hiện mọi secret/obfuscation. APK check chỉ so khóa fallback lịch sử, không chứng nhận mọi ABI/release/web/iOS. File env operator và thư mục build/scratch/cache không nằm trong source scan; APK được kiểm riêng. Không tải secret hay upload source lên dịch vụ quét ngoài.

## 6. Trạng thái task và hành động thủ công

| Task | Trạng thái | Phần còn lại |
|---|---|---|
| SEC-001 (SEC-01 cũ) | PARTIAL / backend + rotation BLOCKED | Owner xác định provider/model/budget/staging; inventory endpoint remote nếu có; implement và nghiệm thu server trước bật AI; owner revoke/rotate khóa LLM đã commit |
| SEC-002 (AI-01 cũ) | DONE trong phạm vi AI fallback đã audit | Live scoring quality/device checks chưa chứng nhận, không coi mock success là provider thật |
| SEC-003 | DONE trong phạm vi client local | Endpoint error contract phải test lại khi server được duyệt |
| SEC-004 | DONE trong phạm vi config local | Không chứng nhận cloud secrets; owner giữ key mới ngoài Flutter/Git |

Khóa cần thu hồi là **khóa provider LLM fallback lịch sử của GeminiAiTutorService**. Không in giá trị; không cần thu hồi public Supabase anon key chỉ vì nó là public. Chưa tìm thấy service-role key trong client theo công cụ hiện có. Owner cần thu hồi khóa cũ, xem usage/billing và xác nhận hoàn tất; APK/source/commit cũ vẫn có thể chứa khóa. Không dùng/rotate key, sửa cloud, rewrite history hay phát hành build trong phiên này.

## 7. Tài liệu trùng/mâu thuẫn và links

| Tài liệu | Xung đột / xử lý |
|---|---|
| AGENTS vs root context | AGENTS trỏ `docs/PROJECT_CONTEXT.md` không tồn tại. Theo phê duyệt dùng root; không sửa AGENTS hoặc tạo bản sao. Đề xuất owner cập nhật tham chiếu khi muốn |
| PROJECT_CONTEXT mục 15 | Phase 2 từng là theme; giữ bản yêu cầu lịch sử, ROADMAP hiện hành đổi Phase 2 thành security theo phê duyệt |
| CURRENT_STATE/GAP_ANALYSIS | Giữ snapshot audit và findings F01–F18; thêm trạng thái sau sửa để không dùng mô tả lỗi cũ làm trạng thái mới |
| DOI_CHIEU_SUPABASE_VA_AI, SUPABASE_CONTENT_AUDIT.json, KE_HOACH_BANG_SUPABASE_MOI, Database Schema | Có snapshot/schema đích/cấu hình cũ khác thời điểm. Đề xuất giữ làm nguồn lịch sử, dùng CURRENT_STATE + migrations cho hiện trạng; không tự xóa hoặc coi schema doc là live database |
| design-system và THEME_STANDARDS | Cả hai tự nhận “single source of truth”, có quy chuẩn radius/token cần thống nhất. Đề xuất UI-01 Phase 5 quyết định nguồn chính; không đổi Global Theme ở đây |
| USER_GUIDE | Các mô tả AI trước đây quá mức trạng thái thực; thêm ghi chú AI chưa khả dụng và links hiện trạng/security, giữ nội dung lịch sử |
| WORD_ATLAS_LICENSE | Hai link tương đối `LICENSE` không tồn tại trong bản snapshot local; đổi đích sang LICENSE upstream đã mở kiểm tra, không thay nội dung cấp phép |

Markdown checker chỉ đọc tài liệu trong repo, bỏ cache/scratch/agent internals; xác minh file đích local của inline links. Tài liệu cũ không bị xóa. Nguồn ngoài cần thiết cho phương án server và link giấy phép đã mở trực tiếp; không tuyên bố mọi external link đã được kiểm.

## 8. Files và bước tiếp theo

Phần AI kế thừa đã sửa: `lib/features/ai_tutor/services/{gemini_ai_tutor_service,ai_gateway,ai_error,ai_response,ai_evaluation_parser,ai_diagnostics}.dart`, các consumer Tutor/placement/Writing/Speaking/Reading/Listening/flashcard và scanner/tests. Phiên này bổ sung: Tutor trạng thái/dispose/key; OCR typed errors; Python model validation/logging; scanner asset/tracked-env/config; seed utility error types; ignore/env example; tests và Markdown checker; USER_GUIDE, license links, CURRENT_STATE/GAP_ANALYSIS/ROADMAP/TASKS/SECURITY/CHANGELOG.

Đề xuất **Phase 3 — Database & Authentication**: review schema/migration hiện có, quy trình seed an toàn DB-02, grants/RLS và onboarding/OAuth staging; không chạy production migration. DATA-01 là Phase 4 theo thứ tự mới. Đề xuất này chưa được thực hiện; dừng chờ chủ dự án phê duyệt Phase 3 và xử lý blockers của SEC-001.
