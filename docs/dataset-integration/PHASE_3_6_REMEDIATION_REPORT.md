# Phase 3.6 security and contract remediation — 2026-12-13

## Approved handover status - 2026-12-13

The owner acknowledged Phase 3.6 local testing and approved handing the remediation to Dots for offline Phase 4, limited to two units and ten existing lesson IDs. Offline Pilot Authoring remains **CONDITIONAL GO**; Staging Integration **NO GO**; Production Publishing **NO GO**. [Authoritative scope and acceptance](HANDOVER_TO_DOTS.md).

Publication branch: `review/phase-3-6`, based on application commit `63fb01d917ebffe8a2bda7c8a0613ad3c6618cb9` already pushed by the owner. Local execution results below were recorded before that packaging commit; this documentation publication does not claim a new runtime test. Earlier pending-owner wording is historical and superseded only for this handover/offline scope. Staging, upstream dataset fixes and all production restrictions remain unchanged. No Phase 4.5 execution is authorized.

---

**IMPLEMENTED / LOCAL_VERIFIED within the boundaries below; overall PARTIAL, owner acceptance pending.** No staging, production migration/import, deployment, provider call, dataset edit, commit or push occurred. Dataset Phase 3.6 is this owner-requested remediation label, not a new application roadmap phase. Main Phase 0–15 acceptance/strict phase gates remain unchanged.

Application branch main / `42a49eee9dd1ef161309becd42a515420d25dbc1`; dataset worktree dataset / `0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951`, clean. Large pre-existing application changes preserved. Task 0 used all 19 existing review documents; no complete new audit was performed. Reproduced all three security failures and all three RAG failures before edits: [security before](evidence/phase3_6/security-before.json), [contract before](evidence/phase3_6/contract-before.json).

| Work | Result / practical limit |
|---|---|
| Answer security | New additive migration quarantines keys/transcripts and column grants, private scorer stores, RLS/invoker public DTO, nested JSON checks; client question DTO no longer carries correctAnswer. LOCAL_VERIFIED, not Cloud rollout |
| Reading integrity | Session/consent-derived attempt and deterministic exact-answer DB scorer, immutable private attempt snapshot, one result per attempt, replay conflict/expiry/revocation checks. No auto-enable of existing content or fabricated IELTS band |
| RAG semantics | Three original probes rejected by application guard and additional regression tests; original dataset validator still accepts them: **PENDING_DOTS** |
| Identity | Typed UUID/int FK bridge and transactional binding migration + Python parameter adapter; legacy history preserved locally; no content import/device-state migration |
| Agent | Exact missing tools get_knowledge_mastery/get_assessment_results; four proposed schemas/eight fixtures, no tools executed |
| Mapping | All 41 rows reconciled; row 27 locally mitigated, row 35 design-resolved/shared corpus still future, row 41 runtime BLOCKED |
| Hash | Python/Dart/Postgres hash identical canonical/file bytes identically (28 comparisons); native serializers disagree in 5/22 comparisons. Python v1 remains authority; no algorithm change |
| Runtime | STAGING_SECURITY_NOT_VERIFIED; opt-in production-denying HTTP script and checklist prepared; not executed against Cloud |

New pending CLI-created migrations: [security](../../supabase/migrations/20261213120638_assessment_security_remediation.sql), [typed identity](../../supabase/migrations/20261213120639_typed_content_identity.sql). Both require explicit later rollout review and all earlier dependencies. CLI migration creation was local only. Actual Supabase advisory/REST/auth/storage acceptance remains BLOCKED; no Cloud fallback. Separately recorded login repair in ../AUTH_LOGIN_REPAIR.md is not an action of this task.

Regression: 178 Flutter PASS (171 preserved + 7 new), analyze clean; 61 backend PASS; 41 tool tests PASS (25 preserved + 16 new); 102 dataset fixtures/5 unit methods PASS; 49 SQL security/identity checks PASS; existing clean/upgrade/consent/RLS SQL suite PASS; 8 baseline SQLite identity invariants and 4 model observations PASS; 3 application guard probes and 8 Agent proposal fixtures PASS. Dataset's three extra semantic requirements remain pending, and native canonicalization has five measured mismatches. [Full test results](REGRESSION_TEST_RESULTS.md).

Source changes are confined to security migrations, public QuestionModel/DTO, the unconnected ReadingService submission boundary, explicit pinned crypto dev dependency (already installed transitively), focused tests/tool prototypes and docs. Existing local Reading practice/cache remains legacy/untrusted; it is not uploaded as a trusted result. Legacy keys in practice assets are not removed or promoted to real placement content. Production placement/AI stays unavailable.

Decision: Offline Pilot Authoring **CONDITIONAL GO** for exactly the two units/10 existing lesson IDs in [handover](HANDOVER_TO_DOTS.md), owner acceptance required. Staging Integration **NO GO**, Production Publishing **NO GO**. Stop here; no automatic dataset Phase 4 or application phase advancement.
