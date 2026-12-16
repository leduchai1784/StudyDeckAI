# StudyDeck AI — Roadmap đã duyệt, triển khai từng phase

## Latest owner cancellation — 2026-12-16

The optional Google-first proposal below was withdrawn. Restore the prior bounded AUTH-01 implementation; no roadmap phase advance or Cloud change. [Rollback checkpoint](OPTIONAL_SETUP_FLOW.md).

## Bounded AUTH-01 owner-final flow — 2026-12-16

Google-first/optional survey and test is the current owner requirement; old mandatory/guest-first rules are superseded. App local implementation delivered, bounded verification recorded; account-wide Cloud restoration/client sync remains PARTIAL pending separate approval/implementation, no general phase advance. [Evidence](OPTIONAL_SETUP_FLOW.md).

## Bounded expanded import continuation — 2026-12-15

Existing CONTENT-01/DB-01 scope only: owner-authorized import **INTEGRATION_VERIFIED** via authenticated CLI, local snapshot comparison and 217 transactions in 51 bounded calls. Added 15,099 records; actual totals 7 courses / 95 lessons / 15,960 vocabulary. **25/25 Cloud verification calls PASS**, old catalog and learner aggregates unchanged; local transport/comparison 8 PASS. Pending_review/expert review/app activation and phase acceptance remain separate; no phase advance or migration. [Completion checkpoint](EXPANDED_VOCABULARY_IMPORT.md).

## Final security acceptance → Phase 3 active — 2026-12-14

**Phase 2 DONE; Phase 3 Database & Authentication active, PARTIAL**, under the owner's conditional approval after SEC-001–004 review. Existing Edge v5/server Gemini/durable quota satisfy the server boundary; no FastAPI deployment/new infrastructure needed. Current checks: 31 Flutter, 10 Deno, 13 PostgreSQL quota, 14 scanner PASS; 9 executed live rejection/method probes PASS; source/log/existing-APK scans zero findings. Fresh authenticated subset unexecuted (no saved emulator session); prior Google/Gemini success reused. Analyzer: 0 errors/1 warning/3 infos. [Final matrix and limitations](PHASE2_COMPLETION_REPORT.md).

Phase 3 began with read-only Cloud inventory (33 public tables/all RLS, 57 policies, 36 validated FKs) and 29 recorded local SQL checks PASS. These tests apply all seven source migrations; Cloud has four. **DB-03 blocker:** answer/transcript SELECT grants remain for anon/authenticated; existing quarantine/DTO remediation is local only. Review RLS/dependencies/compatibility before separately authorized rollout; grants alone are not a demonstrated content-read exploit. Next: AUTH-01 session/error/restart matrix, DB-01 schema/ledger reconciliation, DB-03 real JWT/RLS/RPC, DB-02 recovery evidence. Preserve Phase 0–15/task IDs and existing work. No Cloud write/migration, paid generation, commit/push/deploy or Phase 4–15 implementation. Word evidence target 20/12; remaining defense checks 30/12. Earlier no-Phase-3-Go statements below are historical.

## Recommendation preparation evidence — 2026-12-14

Owner-requested local data audit only: Vocabulary/Grammar has ingredients for offline baseline/content-based evaluation; learned personalization remains unverified pending metadata, relevance labels and real-event evidence. No implementation, new phase/task IDs or acceptance change. [Audit](RECOMMENDATION_DATA_READINESS.md).

## Current owner decision — Phase 2 DONE, 2026-12-14

Owner explicitly accepted the delivered Phase 2 scope and requested a documentation/Git update. **Phase 0–2: DONE, owner-accepted.** Phase 3–5 retain their recorded PARTIAL states; no next phase is opened automatically. Preserve the existing Phase 0–15 roadmap/task IDs and the explicit verification limits in the [Phase 2 decision](PHASE2_COMPLETION_REPORT.md). Older dated active/PARTIAL/no-acceptance statements below are historical, not the current owner decision.

## Explicit owner catalog publication exception — 2026-12-14

After the audit, owner confirmed ownership and explicitly requested upload. Bounded vocabulary/grammar import and existing-screen Cloud connection IMPLEMENTED/INTEGRATION_VERIFIED; limited Android emulator smoke DEVICE_VERIFIED. No migration, user-state import, AI expansion or general phase acceptance. Keep existing CONTENT-01/DB-01/HUB-01 IDs and unresolved governance/security acceptance; do not auto-open another phase. [Result](CONTENT_CLOUD_IMPORT.md).

## Bounded owner-requested large content audit — 2026-12-14

Owner requested audit → Supabase import → app connection for the larger existing catalog and excluded the small pilot. Completed read-only inventory and local review preparation only; import/application work is BLOCKED pending review/rights and concrete migration acceptance. This request does not accept prior phases or create parallel phase/task IDs. Reuse CONTENT-01, DB-01 and HUB-01 for the existing catalog dependencies. [Actual scope, status and next gates](CONTENT_IMPORT_REVIEW.md).

## Bounded owner-authorized chat integration — 2026-12-14

Owner explicitly requested enabling existing chat and separately approved its private quota migration. Chat transport/real Gemini generation are integrated; this exception does not accept Phase 2 or open general later-phase work. Other AI business operations stay unavailable. [Actual scope and acceptance limits](GEMINI_CHAT_ENABLEMENT.md).

## Owner-requested security/data-contract remediation - 2026-12-13

Dataset Phase 3.6 remediation is implemented/local-verified within its reported scope; it does not add/open a main roadmap phase or change owner acceptance. [Report](dataset-integration/PHASE_3_6_REMEDIATION_REPORT.md), [regressions](dataset-integration/REGRESSION_TEST_RESULTS.md), [Dots handover](dataset-integration/HANDOVER_TO_DOTS.md). Pending security/typed-ID migrations were tested locally only, original answer/score exploits denied locally; upstream RAG validator changes await Dots and staging remains unverified. Offline pilot CONDITIONAL GO recommendation, staging/production NO GO. Existing task IDs/statuses retained; no bulk schema, Cloud apply, import, AI engine or dataset edit.


## Owner-requested dataset schema review - 2026-12-13

The owner authorized a bounded dataset Phase 3.5 audit/design review. This is not a new phase in the main 0-15 roadmap and does not accept Phase 2 or open later implementation. Review: [report](dataset-integration/PHASE_3_5_REVIEW.md), [tests](dataset-integration/TEST_RESULTS.md), [Dots handover](dataset-integration/HANDOVER_TO_DOTS.md). Dataset commit 0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951 verified; final offline 102 fixtures/5 units pass after Windows environment correction. Critical local answer-key/score findings and staging security remain blockers. Offline authoring CONDITIONAL GO is a recommendation pending owner approval; staging/production NO GO. No source/database/deployment/import or phase acceptance change. Existing CONTENT-01, DB-01/02, AUTH-01, REC-01, RAG-01, AGENT-01, EVAL-01 and QA-01 retain their implementation status; review evidence is attached without duplicate task IDs.


Narrow owner-approved login repair (2026-12-13): two existing onboarding/profile migrations applied to the single Cloud project after backup/local tests/dry-run and action-specific command approval. Real Google session/consent now reaches survey. This fixes a Phase 3 dependency without opening general Phase 3 work or changing active Phase 2/PARTIAL acceptance. Catalog migration remains pending. [Evidence](AUTH_LOGIN_REPAIR.md).

## Historical authority — strict Phase 2 (2026-12-13; superseded by acceptance above)

Strict sequential Phase 0–15 roadmap applies. Only Phase 2 Security Hardening is open. Complete implementation, tests, review and owner acceptance before requesting Phase 3. Single Supabase Cloud Free project sxrbxlsuuqidjrpgzxwb; no requirement for a second Cloud staging. Earlier below-phase approvals/staging instructions are retained only as history. [Current task/evidence/acceptance](PHASE2_COMPLETION_REPORT.md).

| Main phase | Current state / next gate |
|---|---|
| 0 Audit / 1 Documentation | DONE, owner-accepted baseline |
| 2 Security Hardening | **DONE, final SEC-001–004 review accepted 2026-12-14**; evidence/limits above |
| 3 Database & Authentication | **Active, PARTIAL** by explicit owner instruction; read-only/local SQL verified, real auth/RLS/recovery gates remain; no Cloud apply |
| 4 User Data Isolation | Historical PARTIAL; existing scoped stores/tests preserved, native/real integration acceptance deferred |
| 5 Design System & Navigation | Historical PARTIAL; local/emulator presentation preserved, comprehensive real/device acceptance deferred |
| 6 Approved Content | TODO/BLOCKED by strict phase gate; no imports/approvals |
| 7 Learning Hub / 8 Learning Engine & SRS / 9 Personalization | TODO/BLOCKED target phases; reuse existing catalog/progress code later, no implementation now |
| 10 Recommendation / 11 Daily Learning / 12 RAG / 13 Agent | TODO/BLOCKED; no models/pipelines/tools/generation now |
| 14 AI Center / 15 Evaluation | TODO/BLOCKED business/evaluation targets; reuse existing UI and regression tools later |

Historical Phase 5.1/5.1B deliverables are not extra active phases: database/auth and real JWT/RLS → Phase 3; account/local-state isolation → Phase 4; error/navigation/responsive/device UI → Phase 5. Detailed task mapping is in the completion report. A source implementation never implies integration or owner acceptance. Next phase is requested only after active Phase 2 is accepted; no automatic transition.


## Phase 5.1B — 2026-12-13: cloud staging selected

Owner selected separate Supabase cloud staging; production migration remains explicitly prohibited. Production read-only snapshot: 32 tables, 1 Auth account/1 public profile, 18 catalog rows, 0 consent-restricted learning rows, 43 policies, 35 validated FKs/0 orphans, 0 Storage buckets/objects. Backup API lists no restore points; PITR false, actual billing tier and restore capability unverified. No confirmed staging ref yet; older StudyDeck project is not staging. LOCAL tests do not establish CLOUD STAGING/DEVICE acceptance. See [staging report](PHASE5_1_STAGING_REPORT.md) and [production gate](PRODUCTION_MIGRATION_CHECKLIST.md). Phase 5.1/5.1B and SEC-001 remain PARTIAL; AI disabled, Phase 6 unstarted.


## Phase 5.1 — 2026-12-13

Phase 5.1 approved: Authentication Integration & Backend Stabilization, before Phase 6. DB-01/02/03, AUTH-01, DATA-01, UI-01 and QA-01 remain scoped existing tasks. Phase 6 remains unstarted pending live authentication acceptance. See [Phase 5.1 report](PHASE5_1_REPORT.md).


## Phase 5 approved implementation - 13/12/2026

Current stage **UI-01 / Phase 5 PARTIAL**: Design System, UI Foundation & Navigation implemented and tested locally/on emulator; [acceptance and limits](PHASE5_REPORT.md). Primary/logo preserved, four tabs, existing routes and scoped data architecture retained. Root design-system.md is current canonical UI spec; older conflicting rules retained as history.

Phase 2, Phase 3 and Phase 4 remain PARTIAL; their cloud/native blockers are unchanged. **Phase 6 - Content Foundation / CONTENT-01 is proposed, NOT started and awaiting owner approval.** Prioritize provenance/license/reviewer/stable IDs on existing material; do not bulk approve 380 pending cards or start RAG/Recommendation/Agent. No rollout, migration or deployment approval implied.


## Phase 4 approved implementation - 13/12/2026

Current stage: **Phase 4 / DATA-01 PARTIAL**. Local storage foundation implemented, acceptance and blockers at [Phase 4 report](PHASE4_REPORT.md). Priority remains Security -> Database & Authentication -> User Data Isolation -> Design System -> Approved Content -> Learning Hub -> Learning Engine -> Personalization -> Recommendation -> Daily Learning -> RAG -> Learning Agent -> AI Center -> Evaluation.

Phase 2 remains PARTIAL; Phase 3 remote acceptance remains PARTIAL. No AI re-enable, remote migration or deployment. **Stop before Phase 5 - Design System & Navigation**, pending owner approval. Proposed next scope: central design tokens/components and navigation consistency, preserving the new auth/scope boundary and approved-content policy. Do not use Phase 5 to bypass outstanding security/live acceptance.

Earlier phase approval paragraphs are historical snapshots, superseded by this update for Phase 4.


Cập nhật 12/12/2026: chủ dự án phê duyệt incremental refactoring và thứ tự bên dưới; đã chấp nhận Phase 2 local PARTIAL và **duyệt Phase 3 Database & Authentication độc lập với AI Gateway**. Phase 2/SEC-001 không đổi trạng thái. Phase 3 source/SQL local đã triển khai, **PARTIAL** do chưa staging rollout/real OAuth/live signed-identity RLS. Phase 4 trở đi chờ phê duyệt riêng; xem [AUTHENTICATION_FLOW.md](AUTHENTICATION_FLOW.md).

Context chuẩn là [PROJECT_CONTEXT.md ở gốc](../PROJECT_CONTEXT.md). Số phase trong Context gốc là đề xuất lịch sử; bảng dưới đây thay thế thứ tự đó theo phê duyệt mới. Không tạo bản sao context, không thay AGENTS.md.

Nguồn: `../AGENTS.md`, toàn bộ `../PROJECT_CONTEXT.md`; bằng chứng tại [CURRENT_STATE.md](CURRENT_STATE.md), rủi ro tại [GAP_ANALYSIS.md](GAP_ANALYSIS.md), acceptance tại [TASKS.md](TASKS.md).

## 1. Quyết định thiết kế nền

1. Giữ Flutter, GoRouter, Supabase SDK và kiểu tổ chức features/services hiện tại. Không ép chuyển toàn bộ sang Riverpod/Bloc hoặc tái thiết kế schema.
2. Nội dung được phép/được duyệt + learning events thật là điều kiện của personalization. Chat có gọi LLM không tương đương Recommendation, RAG hoặc Agent.
3. Tái sử dụng bảng/model/repository phù hợp trước khi đề xuất bảng mới. Mỗi migration cần schema comparison, impact, rollback/backup, quyền và owner approval cho production.
4. Làm từng vertical slice hoàn chỉnh (ví dụ Reading/Grammar → submit → history → recommendation → daily task), giữ các màn kỹ năng hiện tại chạy được. Không chặn toàn dự án để redesign.
5. Mọi phase có đầu ra review được, test theo rủi ro và cập nhật bốn tài liệu. Mọi metric phải có dữ liệu, phương pháp và phiên bản tái chạy được.

## 2. Thứ tự được phê duyệt

Security → Database & Authentication → User Data Isolation → Design System → Approved Content → Learning Hub → Learning Engine → Personalization → Recommendation → Daily Learning → RAG → Learning Agent → AI Center → Evaluation. Task IDs cũ được giữ; SEC-001–004 là các acceptance groups của Phase 2.

```mermaid
flowchart TD
    A[0–1 Audit và docs] --> S[2 Security]
    S --> B[3 Database và Authentication]
    B --> U[4 User Data Isolation]
    U --> D[5 Design System]
    D --> C[6 Approved Content]
    C --> H[7 Learning Hub]
    H --> E[8 Learning Engine]
    E --> M[9 Personalization]
    M --> R[10 Recommendation]
    R --> P[11 Daily Learning]
    P --> T[12 RAG]
    T --> X[13 Learning Agent]
    X --> I[14 AI Center]
    I --> V[15 Evaluation]
```

Đánh giá và regression diễn ra trong từng phase; Phase 15 tổng hợp kết quả. Không tự bắt đầu công việc phụ thuộc trước khi phase tương ứng được duyệt. Readiness/phát hành sau Evaluation vẫn cần kế hoạch và phê duyệt deploy riêng.

## 3. Deliverables và cổng nghiệm thu

| Phase | Đầu ra trong phạm vi | Tái sử dụng / phụ thuộc | Điều kiện qua phase |
|---|---|---|---|
| 0 — Audit | Inventory stack/routes/data, live metadata/RLS, tests/risk evidence | Working tree + MCP read-only | Mỗi kết luận có path/symbol; phân biệt local/live/mock; không đổi application |
| 1 — Documentation | CURRENT_STATE/GAP_ANALYSIS/ROADMAP/TASKS | AGENTS + context gốc | Owner xem và duyệt roadmap; đường dẫn context và quyết định mở được ghi rõ |
| 2 — Security Hardening | SEC-001–004; giữ SEC-01/AI-01 làm ID liên kết | Gemini service, typed parsers, scanner và tests hiện có | Client không secret/fake result; lỗi rõ; tests đạt; backend/rotation còn chặn phải ghi BLOCKED/PARTIAL |
| 3 — Database & Authentication | DB-01/02/03, AUTH-01; staging schema/auth review | Supabase SDK, migrations và LearnerSetup hiện hữu | Không mất dữ liệu; grants/RLS, retry/idempotency và OAuth staging có bằng chứng; production migration cần duyệt riêng |
| 4 — User Data Isolation | DATA-01 | Các progress services, local caches/history | A→B không rò dữ liệu; async writes giữ owner; legacy ownership có quyết định rõ |
| 5 — Design System | UI-01 | Giữ AppTheme/logo/routes và components | Semantic tokens, responsive/accessibility, 4-tab khi được duyệt; không rewrite |
| 6 — Approved Content | CONTENT-01 | Assets/repositories/import tools | Source/license/reviewer/version; chỉ approved đủ điều kiện; import idempotent |
| 7 — Learning Hub | HUB-01 | Catalog và screens hiện hữu | Search/filter/content ID/route thống nhất; loading/empty/error |
| 8 — Learning Engine | ENGINE-01, SRS-01 | Progress services + events/contracts đã duyệt | Attempts/reviews/mistakes/idempotency và SRS formula có tests |
| 9 — Personalization | PROFILE-01 | Learning events, UserService/ProfileScreen | Mastery có formula/no-data; không quy % thành IELTS band |
| 10 — Recommendation | REC-01 | Approved catalog + profile/events | Baseline/ranking/reasons/version thật; metrics tái chạy được |
| 11 — Daily Learning | PLAN-01 | Home + REC + engine | Tasks thật theo time budget; lưu/đọc/idempotency đúng |
| 12 — RAG | RAG-01 | Approved sources + server AI boundary | Retrieval/citations thật; no-evidence; chống cross-user/injection |
| 13 — Learning Agent | AGENT-01 | Contracts profile/rec/plan/RAG | Typed bounded authorized tools; xác nhận mutation |
| 14 — AI Center | CENTER-01 | Cùng services/screens đã nghiệm thu | Không tạo integration trùng; sources/reasons/history thật |
| 15 — Evaluation | QA-01, EVAL-01 | Versioned datasets/tests | Expected/actual/model/version/metrics/limitations; phân biệt mocked/live |
| Sau Evaluation — readiness | PLATFORM-01, POLICY-01 và thesis/runbook | Các gates trước | Deploy/build release/platform, content notices và vận hành cần duyệt riêng |

## 4. MVP và phạm vi giữ lại

MVP đề xuất: guest/auth/consent an toàn; approved vocabulary + grammar và cụm Reading/Listening khả thi; exercises/events; SRS; goals/progress/no-data analytics; Recommendation có đo; daily plan thật; RAG có evidence; Agent đề xuất và lưu kế hoạch sau xác nhận.

Giữ các màn Writing/Speaking/upload/recording hiện có, nhưng phản hồi lỗi phải trung thực. Advanced scoring validation, full mock exam, real-time voice, mở rộng pronunciation/gamification/subscription là hậu MVP trừ khi owner đổi ưu tiên. Không xóa chức năng hiện có để đạt deadline.

Không tự crawl hoặc import hàng loạt. Không mở quyền catalog riêng tư hoặc tắt RLS để demo. Không xem bảng recommendations, extension vector hoặc UI Agent là bằng chứng engine hoạt động.

## 5. Quyết định cần chủ dự án chốt

| ID | Cần duyệt | Đề xuất dựa trên audit |
|---|---|---|
| D01 | ĐÃ CHỐT canonical path | PROJECT_CONTEXT.md ở gốc; giữ AGENTS.md, ghi nhận tham chiếu docs cũ tại SECURITY |
| D02 | ĐÃ DUYỆT thứ tự | Theo mục 2; Phase 3 được duyệt độc lập SEC-001, không bật AI Gateway |
| D03 | Target pilot | Android trước vì có cấu hình/màn hoạt động đã kiểm tra; web/iOS cần platform checks riêng |
| D04 | 4-tab IA | Home/Learning/AI/Profile; Flashcards là mục của Learning và shortcut Home, giữ route compatibility |
| D05 | Học liệu/giấy phép/người duyệt | Chọn corpus nhỏ, người duyệt cụ thể; pending và nguồn chưa rõ không vào production/RAG |
| D06 | AI provider/budget/security | Server-side authenticated endpoint và quota; chủ dự án quyết định rotation khóa đang có và môi trường dịch vụ |
| D07 | SRS/mastery | Chốt baseline mô tả đúng hoặc SM-2/FSRS dựa trên nhu cầu; mastery là chỉ báo học, không quy thành IELTS band |
| D08 | Chính sách/tuổi/consent | Xác nhận văn bản/phiên bản chính thức, 16/guardian mechanism, privacy retention và contact support |
| D09 | Thời gian/MVP/evaluation | Chốt deadline, người gán nhãn và rubric trước ước lượng; chưa đưa ngày hoàn thành thiếu căn cứ |

## 6. Trạng thái bàn giao

- Phase 0: hoàn thành audit trong phạm vi bằng chứng và giới hạn đã công bố; không bao gồm penetration/load/full-device/content-linguistic audit.
- Phase 1: tài liệu đã có; hướng incremental và thứ tự mới đã được duyệt. Các quyết định ngoài D01/D02 vẫn cần chốt theo từng task, không suy thành phê duyệt toàn bộ chi tiết.
- Phase 2: đã sửa và kiểm chứng local theo SECURITY; SEC-001 còn PARTIAL/BLOCKED backend và owner rotation. Không đánh dấu toàn phase DONE.
- Phase 3: local source/migrations/RLS đã kiểm, **PARTIAL**; live onboarding dependency và nghiệm thu OAuth/RLS thật còn chặn, không tuyên bố DONE.
- Phase 4 trở đi: **NOT STARTED / WAITING FOR APPROVAL** trong phiên này.
- Phê duyệt roadmap chỉ mở phạm vi triển khai được chọn; không tự suy thành quyền deploy production hoặc chạy migration production.

## Owner Functional MVP direction — 2026-12-15

Latest explicit owner scope: prioritize Phase3 Database/Auth, then Phase4 isolation, Phase10 Recommendation, Phase12 RAG and Phase13 Agent; preserve main0–15 IDs. Independent module preparation is allowed while dependencies await acceptance; production opening and DONE still require their gates. Codex1 backend/Codex2 Flutter split supersedes historical onboarding Builder/Reviewer implementation ownership for this task. Extended cleaning paused with artifacts/142 patches preserved. Active Phase3 local auth guard verified16+16; independent Phase10 Deno parity171+2 and event DTO13 verified, original REC40 unchanged. No online endpoint/production advance. Current Cloud assessment package and fresh real-account/recovery acceptance remain blocked; RAG/Agent prerequisites detailed in [backend status](BACKEND_MVP_STATUS.md). No Cloud/provider/Git publication authorized or performed.
