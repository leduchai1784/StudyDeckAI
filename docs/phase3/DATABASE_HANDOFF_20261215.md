# Database handoff — 2026-12-15

**Phase 3: PARTIAL / NOT PASS; Cloud apply: BLOCKED.** Đây là read-only review gói SQL hiện có, không mở phase mới. Phase 0–2 giữ nguyên owner-accepted DONE. Dùng các task DB-01/DB-02/DB-03/QA-01 hiện hữu; Auth/UI do Codex khác phụ trách.

## Phạm vi và nguồn bằng chứng

Đã đọc `AGENTS.md`, `PROJECT_CONTEXT.md`, `docs/CURRENT_STATE.md`, `docs/ROADMAP.md`, `docs/TASKS.md`, `docs/phase3/ACCEPTANCE_REVIEW_20261215.md`, manifest, SQL package, các migration liên quan, runner local và hợp đồng client. PROJECT_CONTEXT là target, không phải bằng chứng triển khai; chỉ dẫn single-project hiện hành ưu tiên hơn hướng dẫn staging cũ trong `supabase/README.md` và `docs/PRODUCTION_MIGRATION_CHECKLIST.md`.

Chỉ ghi file handoff này. Không sửa app/schema/SQL/manifest/JSON bằng chứng/tài liệu tổng hợp; không Cloud request/write, deploy, login, LLM, commit hoặc push. Working tree có rất nhiều thay đổi sẵn khi bắt đầu; không stash/reset/restore hay ghi đè chúng. Các kết luận Cloud dưới đây kế thừa acceptance review ngày 15/12, **không phải truy vấn Cloud mới của phiên này**.

## Phát hiện và blockers

### 1. BLOCKED — source finalization không khớp manifest/package

`tool/prepare_phase3_cloud_package.py::package()` được gọi trong bộ nhớ, không gọi `main()` vì main ghi SQL/manifest. Kết quả đối chiếu thực tế:

| Artifact | SHA-256 |
|---|---|
| Package đang lưu `docs/phase3/PROPOSED_CLOUD_APPLY.sql` | `108cbb8fd767a5efcb3f0f1e36f9cf6f2ee6fc3af48863e7e32de5fda6710843` |
| Package SHA trong manifest | Khớp package đang lưu |
| Finalization source SHA trong manifest | `0849094086f61ea31497ef7fb5b8458a99e1e7bd7bc4ff0b317ead949a79ad16` |
| Finalization source SHA đọc thực tế | `dc690b646cb6834300f2466c088c0a681f0835ea5f6f8df7da789c113f7d104a` |
| Package tạo trong bộ nhớ từ source hiện tại | `49995b137a1197baa135f992ae96f10bfc313d421dfc9929f7a4dfe82ca52970` |

Hai source catalog/remediation khớp manifest. Source finalization khác cả nội dung, không chỉ line endings. Stored package thiếu:

- `supabase/migrations/20261214160822_phase3_assessment_finalization.sql:307`, `studydeck_private.assessment_source`: reject answer chuẩn dài hơn 512 ký tự. Submit chỉ nhận string tối đa 512; package cũ có thể nhận source đáp án không thể gửi khớp hoàn toàn qua hợp đồng này.
- Cùng file, `public.get_server_assessment` tại dòng 450: guard kind/resource ID, bao gồm resource ID 1–128 ký tự, trước khi gọi source builder.

Embedded migration statement và delimiter hash trong ledger insert cũng mang revision cũ. **52 PASS dưới đây kiểm thử stored package, không xác nhận revision source hiện tại đã được áp dụng/test đồng nhất.** Không tái tạo file để che drift trong phiên read-only này. Cần owner giao một lượt reconcile package rồi review lại exact hashes trước mọi apply.

### 2. BLOCKED — Cloud còn thiếu hợp đồng client và constraint 60 phút

Theo `docs/phase3/ACCEPTANCE_REVIEW_20261215.md`, Cloud ledger chỉ có bốn version baseline ở bảng dưới, không có sáu RPC catalog/assessment; `learner_onboarding_study_minutes_check` chỉ cho 5/10/15/30. `lib/services/survey_service.dart::SurveyDraft.studyMinutes` và `lib/features/onboarding/domain/onboarding_questions.dart` cho phép 60. New six-answer v2 còn phụ thuộc validator mới, vì validator đã triển khai trước đó chỉ nhận v1 bốn khóa; không chỉ riêng lựa chọn 60 bị ảnh hưởng.

Client paths: `lib/services/cloud_learning_catalog.dart` gọi `get_catalog_lessons`; `lib/services/assessment_service.dart::AssessmentService` gọi năm assessment RPC. Mock PASS không đóng mismatch với Cloud. Không sửa client/Auth/UI trong nhiệm vụ này.

### 3. BLOCKED — answer/transcript grants và real authorization chưa nghiệm thu Cloud

Acceptance review ghi nhận anon/authenticated còn SELECT trên `questions.correct_answer`, `reading_questions.correct_answer`, `listening_questions.correct_answer`, `listening_sections.full_transcript`, `listening_questions.transcript_evidence`. RLS vẫn quyết định row visibility; metadata grants **không tự chứng minh đã đọc lộ dữ liệu**.

SQL local có boundary phù hợp trong baseline fixture:

- `20261213120638_assessment_security_remediation.sql`: copy keys/transcript sang `studydeck_private.*`; giữ nguyên bản gốc, revoke cả independent column grants; allowlist cột public; `public_questions` dùng security_invoker/security_barrier; restrictive JSON policies.
- `20261214160822_phase3_assessment_finalization.sql`: revoke raw lesson content và target dictation/IPA; public DTO đệ quy; normalize camelCase/underscore trong JSON guard. Thu hẹp INSERT/UPDATE/DELETE cả table và column cho kết quả, gồm Writing/Speaking; `learning_logs` chỉ cấp lại INSERT event fields, không `is_correct`.
- Private tables bật RLS, không có client table grants. `grant usage` private schema và EXECUTE `demo_release` không tự cấp quyền đọc keys. RPC mutation/review dùng `auth.uid()`, consent, reject anonymous Auth; empty search_path. `p_expected_user_id` onboarding chỉ là assertion session, không chọn owner tùy ý.

Điểm cần bổ sung review trước apply: remediation revoke table privileges trên bốn bảng question/section từ anon/authenticated, nhưng không ghi PUBLIC trong statement table-level tại dòng 42; column-level revoke có PUBLIC. Nếu schema thực tế có PUBLIC/inherited table SELECT thì column revoke không đủ. Chưa có bằng chứng Cloud có grant này; cần snapshot effective grants/role membership và comprehensive postcheck, không kết luận baseline đã bị exploit. Package footer chỉ spot-check một số privilege, không thay kiểm tra tất cả cột/role/view/function.

### 4. PARTIAL — continuity/eligibility và coverage còn giới hạn

`studydeck_private.demo_release` cho phép bốn namespace/hash owner-published sẵn giữ visibility khi review_status=pending; không đổi thành approved. Local fixture giữ 4 course/71 lesson/860 word. Hàm so sánh hash trong release metadata; **không tự hash lại toàn bộ lesson/vocabulary payload**. Không suy diễn pending translation đã được chuyên gia duyệt, cũng không tự mở CONTENT/Recommendation/RAG.

`list_server_assessments` chỉ list reading/listening/dictation/IPA; begin/submit hỗ trợ thêm grammar/quiz. Đây là phạm vi khác nhau có chủ ý trong implementation, cần giữ rõ hợp đồng. List chủ yếu xét parent status/reading enablement; `get_server_assessment` gọi `assessment_source` để kiểm tra sâu child/key/type. Vì vậy listed item vẫn có thể trả Scoring unavailable. Runner 52 checks chưa trực tiếp gọi `list_server_assessments`; chưa chứng nhận list→detail trên dữ liệu thật.

`studydeck_private.public_lesson_json` là denylist serializer, không phải chứng minh mọi free-text/HTML không chứa đáp án; bộ alias không hoàn toàn trùng `question_payload_is_public` (ví dụ correctOptionIds/privateRubric). Chưa thấy bằng chứng key đó trong catalog fixture; cần review payload/DTO cho loại học liệu được duyệt trước khi mở rộng. Không sửa SQL hoặc tự thêm nội dung.

## Migration inventory và dependencies

| Thứ tự | Version/file dưới `supabase/migrations/` | Trạng thái/bổ sung |
|---|---|---|
| Baseline 1 | `20261212044447_studydeck_initial_schema.sql` | Đã deployed theo review; không replay initial trên DB đang có |
| Baseline 2 | `20261212150900_learner_onboarding.sql` | Đã deployed; consent + onboarding RPC/table |
| Baseline 3 | `20261212160000_learner_profile_integrity.sql` | Đã deployed; tạo private schema/validator/profile fields/CAS contract |
| Baseline 4 | Cloud `20261214033009` | Quota đã deployed; local source tương ứng `20261214032212_ai_chat_quota.sql`; không replay local timestamp |
| Pending 1 | `20261212161000_approved_catalog_access.sql` | SHA `358846569dc87a52a2a00d3cdb9de8ee365d9661f89b80d94240e172b3613918`; thêm review_status/restrictive parent visibility |
| Pending 2 | `20261213120638_assessment_security_remediation.sql` | SHA `362bed28a143406e93f848fdc41141379ce502765d007b7698e98f434eecb283`; cần catalog columns/policies và private schema/consent baseline; tạo key stores/attempt ledger |
| Pending 3 | `20261214160822_phase3_assessment_finalization.sql` | Cần cả hai pending và onboarding/profile; thay validator/constraint, public DTO/RPC, mở rộng existing attempt ledger; hash drift ở trên |
| Excluded | `20261213120639_typed_content_identity.sql` | Không cần cho package; không tự apply |

Manifest `expected_deployed_versions` khớp hằng DEPLOYED của generator; đây là so sánh local, không xác nhận ledger Cloud hiện thời. Ledger Cloud baseline được apply theo lịch sử, không theo cách chạy lại mọi file hiện có bằng timestamp. **Không dùng `db push` toàn thư mục** để giải quyết hai pending version cũ nằm trước quota đã deployed.

Package là single transaction: exact ledger guard + kiểm tra schema pending chưa tồn tại; lock public tables SHARE ROW EXCLUSIVE; snapshot count/hash các trường cũ; thực thi ba body theo thứ tự trên; kiểm tra preservation/RLS/grants; insert ba ledger entries chứa SQL source; notify PostgREST schema reload; commit. Chạy lại package bị từ chối bởi ledger guard, không phải idempotent apply. Ledger guard không tự xác minh project ref, baseline body/hash hay toàn bộ Cloud schema/grants; operator phải xác minh riêng. Lock timeout 5s, statement timeout 120s và string_agg toàn bảng cần đánh giá theo kích thước thực tế/maintenance window, chưa có load test Cloud.

## Onboarding v1/v2 và 60 phút

`studydeck_private.valid_onboarding` finalization giữ v1 đúng bốn khóa goal/level/time/referral với 5/10/15/30; không nhận v1 60. V2 đúng sáu khóa goal/level/target/skills/time/preferences, kiểm tra enum, unique selections, time string khớp integer; cho 60. IELTS target 4.0–9.0 theo nửa band là mục tiêu tự khai, không phải assessed score. Goal khác dùng CEFR target.

`public.complete_learner_onboarding(uuid,text,jsonb,integer,boolean,text)` giữ signature cũ và grant authenticated qua CREATE OR REPLACE. Row lock, same-draft/same-payload retry và replacement CAS được giữ; completed/legacy profile không bị ghi đè nếu thiếu explicit replace/expected draft. Update version 1/2, target columns, preferred_skills; placement_result không được dựng. Existing rows không bị backfill/đổi answer. `lib/services/learner_setup.dart:470` gửi cùng parameter names và đọc lại confirmed draft trước khi clear local draft.

Local checks xác minh validator v1, RPC v2/60, repeat idempotency, cross-owner deny, conflict và invalid target/duplicate/extra score/time mismatch. **Chưa chạy full legacy v1 RPC→v2 replacement/device flow trong lượt này**; source inspection và fixture validation không thay native draft upgrade/cancel/restart của Auth/UI.

## Kiểm tra local thực tế trong phiên

Runtime sẵn có: Node `v24.12.0`, Python `3.11.9`; PGlite/pgvector dependencies dưới `scratch/phase3-db/node_modules` đã có, không cài thêm.

| Kiểm tra | Kết quả thực tế | Giới hạn |
|---|---|---|
| Runner `tool/test_phase3_finalization.mjs` qua stdin Node module, output JSON writes bị bỏ trong source copy ở bộ nhớ | **52 PASS / 0 FAIL**, process exit 0 | Không sửa runner; exact stored SQL package; auth roles/claims synthetic, PGlite in-memory; không GoTrue/PostgREST/real JWT/concurrency |
| `package()` in-memory đối chiếu manifest/source/package | **FAIL** source hash và generated package equality; stored package hash PASS; expected ledger constants PASS | Không gọi generator main, không ghi lại package/manifest |
| `python -B tool/check_assessment_boundary.py` | **PASS**, 135 reachable files, 0 key banks, 0 bundled key assets; original files preserved | Static imports/pubspec, không inspect fresh APK/runtime |

Runner được thực thi bằng PowerShell here-string pipe `node --input-type=module`: đọc nguyên file runner, resolve hai imports PGlite thành absolute file URLs và root về workspace, bỏ đúng `mkdirSync`/`writeFileSync` report cuối; assert không còn hai call ghi output rồi import data URL. Mọi assertion SQL/backup/restore giữ nguyên. Không chạy command nguyên bản vì nó ghi `docs/phase3/finalization-tests.json`, trái giới hạn chỉ ghi handoff.

Lần hash assertion đầu dừng bằng AssertionError ở source-files equality; shell vẫn chạy static audit tiếp theo nên exit tổng cuối 0 **không có nghĩa hash check PASS**. Chạy tiếp diagnostic hash/diff chỉ đọc đã xác định drift nêu trên. Không cập nhật các JSON report để hợp thức hóa kết quả. 52 checks bao gồm upgrade preservation, anon/A/B key/composite deny, six assessment kinds, score/idempotency/ownership, expiry/content changes, RLS, onboarding v2 và physical PGlite backup/restore. Không cộng kết quả với historical 49 schema checks hay 118 Flutter tests trong acceptance review; các kết quả đó không được rerun ở đây.

Kiểm tra cuối đọc lại xác nhận ba source hashes và stored package vẫn đúng các giá trị ghi ở trên. `git diff --check` toàn working tree báo blank line at EOF tại `docs/CHANGELOG.md:268`, `docs/CURRENT_STATE.md:331`, `docs/TASKS.md:352` và cảnh báo LF/CRLF; không sửa các file ngoài scope. Handoff là file mới/untracked nên git diff thông thường không bao phủ nó; kiểm tra whitespace riêng bằng Python read-only.

## Backup/recovery: PARTIAL, chưa đủ Cloud acceptance

Local test `local_physical_backup_restores_exact_premigration_data_and_grants` dumpDataDir trước package, restore engine PGlite khác, so mọi row/field cũ và kiểm tra grant/RPC trước migration. PASS là bằng chứng recovery fixture; không phải restore Supabase Cloud, Auth login hay Storage.

`docs/AUTH_LOGIN_REPAIR.md` ghi backup cũ 13/12 đã decode, chưa encrypted và chưa actual restore drill. Không mở/private-copy backup trong phiên này; không xác minh lại sự tồn tại/ACL hoặc coi nó là snapshot trước apply ngày 15/12. `docs/PRODUCTION_MIGRATION_CHECKLIST.md` có checklist backup/recovery hữu ích nhưng phần bắt buộc tạo Cloud staging thứ hai là lịch sử dưới governance single Cloud Free hiện hành.

Trước rollout cần private backup mới ngoài Git/assets, encryption/access control/checksum/capture time/retention/operator; bao phủ schema/data, Auth, migration ledger, RLS/grants/RPC, private schema, Storage bytes nếu có và platform/OAuth config tách riêng. Owner phải duyệt phương án restore rehearsal ở môi trường compatible local nếu khả thi; không tự tạo Cloud thứ hai hoặc mua PITR. Nếu chưa có recovery drill, giữ BLOCKED/UNVERIFIED và trình owner quyết định, không đánh dấu DONE.

Lỗi trước commit: transaction rollback; kiểm tra schema/history sau failure, không tự repair ledger. Sau commit: ưu tiên reviewed forward fix giữ dữ liệu; restore là hành động riêng cần approval, downtime và đánh giá mất dữ liệu mới. Không khôi phục broad answer grants/tắt RLS để cứu client cũ; rollback APK không hoàn tác database security boundary. Preservation hashes là phát hiện thay đổi trong transaction, **không phải backup**.

## Các bước owner cần duyệt tiếp theo

1. Giao reconcile **đúng ba file pending** với source/manifest/package và review lại SHA; không approve package hash hiện tại như thể nó là source mới. Bổ sung list RPC/legacy replacement/negative grants tests theo gaps trên, không sửa trong phiên này.
2. Chốt compatibility/maintenance: client dùng DTO/RPC mới, legacy direct score writes sẽ bị deny; pending content/unsupported assessment có empty/unavailable đúng dự kiến; không blanket approve học liệu. Xác định operator, thời gian, lock/timeouts và tiêu chí dừng.
3. Duyệt kế hoạch backup/recovery cụ thể; thực hiện backup mới và rehearsal theo điều kiện được chấp thuận, báo rõ giới hạn còn lại. Không dùng yêu cầu Cloud staging thứ hai cũ để vượt single-project policy.
4. Sau đó mới xin **action-specific Cloud migration approval** cho StudyDeckAI / `sxrbxlsuuqidjrpgzxwb` / Free, exact reconciled hashes, ba ledger writes + schema reload và tác động grants/onboarding/catalog. Nhiệm vụ review này không cấp quyền đó. Dashboard: chọn đúng project, kiểm tra Settings/General project ref và tier; SQL Editor chỉ chạy whole reviewed package sau approval, không chạy từng fragment, seed/reset/db push toàn thư mục.
5. Trước thao tác, operator read-only đối chiếu ledger đúng bốn version; metadata constraints/columns/policies, effective table+column grants của PUBLIC/anon/authenticated/inherited roles, RPC overloads/proconfig, dependencies và backup manifest. Dừng/re-audit nếu khác baseline hoặc có partial pending schema; không tự ghi history để ép khớp.
6. Sau apply được duyệt: xác minh bảy ledger entries, six RPC signatures/grants và PostgREST schema cache, constraint 60; anon có thể đọc DTO an toàn, không đọc raw answers/transcripts/composite rows/private tables; A/B consent/attempt ownership, forged identity/score, retries, changed-content/expiry, submitted-only review và catalog continuity. Mutation tests cần phạm vi/account/data được owner duyệt riêng; không chạy synthetic auth seed trên Cloud live.
7. Codex Auth/UI hoàn tất real onboarding v1/v2/60, existing-account conflict/consent, failure/retry và restart/session matrix. Tổng hợp kết quả thực tế rồi xin owner acceptance Phase 3; không mở Phase 4 hay phase khác từ handoff này.

Không yêu cầu owner thực hiện thao tác trong phiên read-only này; danh sách trên là các gate cho lượt công việc tiếp theo. Chưa có Cloud apply/restore hoặc Phase 3 acceptance được thực hiện.
