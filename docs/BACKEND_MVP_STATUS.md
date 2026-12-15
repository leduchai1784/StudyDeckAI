# Backend Functional MVP — 2026-12-15

**Phase 3 remains PARTIAL. Local Auth fixes and independent Recommendation preparation are LOCAL_VERIFIED; Cloud rollout, fresh real-account/device acceptance, RAG and Agent integration remain blocked.** Owner prioritizes functional delivery and permits independent module preparation without opening production. No phase is marked DONE.

## Preserved scope and coordination

Codex 1: backend/SQL/Edge/AI and shared append-only reporting. Codex 2: Flutter/client/Learning Engine/local storage and its analyze/test/APK/emulator slot. Read both original coordination files and Codex 2's current state; one bounded Herdr scope handoff sent to the verified peer, no extra agents created. No `lib/` or Flutter test edits by Codex 1.

Extended vocabulary cleaning is paused. Existing audit, canonical mapping, cleaned candidate, 142 field patches and all `offline_recommendation/` files were left unchanged. No source approvals, pending-content promotion, dataset rewrite, Cloud write, provider call, deployment, Git commit/push or paid service occurred.

## Fresh read-only Cloud evidence

Single project `sxrbxlsuuqidjrpgzxwb` only. Metadata inspection returned five ledger entries: `20261212044447`, `20261212150900`, `20261212160000`, `20261214033009`, `20261215142040`.

- Current onboarding priority, legacy completion, consent, profile sync and bounded grammar catalog RPCs exist. A pure `valid_onboarding` call using synthetic answers accepted real Vietnamese Unicode. Older missing-priority/grammar-RPC findings are superseded for these paths only.
- `begin_assessment_attempt`, `submit_assessment_answers`, `get_assessment_review` remain absent. No actual learner records or answer material were fetched.
- Both anon/authenticated still hold SELECT privileges on raw lesson content and sensitive answer/transcript columns. This grant inventory alone is not proof of a content-read exploit; RLS controls row visibility. Cloud protection cannot be certified from local remediation tests.
- Read-only function-definition inspection confirmed missing anonymous-Auth checks in the legacy completion, consent and profile-sync functions. The legacy completion updates raw responses without the priority projection maintained by the newer wrapper.
- The old `docs/phase3/PROPOSED_CLOUD_APPLY.sql` manifest expects four ledger versions and predates the new priority/catalog state. It must not be treated as a current rollout package. Its fail-closed ledger check is retained.

## Implemented local Auth change

CLI-created migration `supabase/migrations/20261215161426_backend_auth_guard.sql`:

- Rejects anonymous Auth on legacy completion, consent and profile synchronization, including an anonymous claim with email.
- Projects `practice_priority` to `preferred_skills`/onboarding version through the legacy completion RPC too; the priority wrapper remains compatible.
- Retains `auth.uid()` ownership, expected-account comparison, row lock, consent, exact retry, explicit profile-replacement conflict checks, parameter names and grants. User-editable metadata never assigns server role.
- No row backfill, table drop or data deletion. Legacy stored answers remain untouched. A prerequisite assertion rejects deployment without the current priority validator/RPC. It applies after the current priority migration and all older assessment proposals, not before them.

`tool/test_backend_mvp.mjs` executes actual PostgreSQL roles/transactions in disposable PGlite. The baseline reproduced legacy priority and anonymous-entry bypasses; dependent checks also failed after the deliberately unguarded baseline write. One role-label test expectation was corrected to the actual `Learner` enum. These baseline failures are not seven distinct vulnerabilities. The final two isolated upgrade paths each pass 16 checks, including replay, stale replacement, cross-owner denial, consent, old referral compatibility and migration replay preservation.

## Independent Recommendation / event preparation

`supabase/functions/_shared/recommendation.ts` ports the existing Python formula/eligibility/sorting/reasons into Deno. The original offline implementation/weights and all 40 tests remain unchanged. It is a pure module with no serving entry point, production data adapter, provider call or deployment. All 171 exported synthetic golden cases match Python identities/order/reasons/version/score breakdown within numeric tolerance `1e-12`; two additional invalid-input/duplicate checks pass. This establishes tested local parity, not online integration or recommendation quality.

`backend-contracts.ts` supplies proposed summary/reference/page/event DTOs and strict client-event validation. Thirteen tests cover retry identity, forged owner/correctness, invalid timestamps/durations and missing recommendation references. It returns no simulated acknowledgement. Durable idempotent ingestion and accepted real event features remain dependencies.

Handoff: [API contract and DTO availability](BACKEND_API_CONTRACT.md). Synthetic golden fixture is explicitly research/test only. Real pending catalog approval is unchanged; empty eligible results must remain empty.

## Executed checks

| Command | Result / scope |
|---|---|
| `node tool/test_backend_mvp.mjs` | 16 PASS, deployed-source subset + new local guard |
| `node tool/test_backend_mvp.mjs --all-migrations` | 16 PASS, complete sorted source migration chain + new guard |
| `node tool/test_schema_remediation.mjs` | 49 PASS, existing local answer/transcript/scorer/RLS boundary |
| `node tool/test_onboarding_priority.mjs` | 4 assertion groups PASS, existing priority migration |
| `python -B -m unittest offline_recommendation.test_engine offline_recommendation.test_readiness` | 40 PASS, original offline implementation |
| `python -B tool/export_recommendation_parity.py` | 171 reproducible synthetic cases exported from original Python |
| Deno `test --allow-read=docs/fixtures supabase/functions/recommendation/contract_test.ts` | 173 PASS, typecheck included |
| Deno `test supabase/functions/recommendation/events_test.ts` | 13 PASS, typecheck included |
| Deno `test --allow-env supabase/functions/ai-gateway/handler_test.ts` | 10 PASS, mocked transport/quota; zero actual provider requests |
| Deno `fmt` on four new TypeScript files | PASS |
| Deno `lint` on four new TypeScript files; Node syntax; Python AST; scoped Git/new-file whitespace | PASS |
| `python -B tool/check_assessment_boundary.py` | PASS, 155 reachable sources, no reachable key banks/bundled key assets; static scope only |
| `python -B tool/scan_secrets.py` | 0 findings, working-tree pattern scope |

Deno executable is the existing cached 2.6.3 binary; Supabase CLI 2.78.1 generated the migration locally. An initial `npx --no-install` CLI lookup failed on sandbox DNS; existing cached CLI completed the required local generation without installing/upgrading anything. No Cloud CLI command ran. Flutter build/device checks belong to Codex 2 and are not claimed here. Local diff/security review was performed by Codex 1; no independent backend review or real-session acceptance is claimed. Final handoff is in the own coordination state; the peer was blocked in Herdr, so no approval input or interrupt was sent.

## Blockers and concrete continuation

1. **Phase 3 / DB-03:** review/reconcile the current five-entry ledger and independently installed grammar helper against the old assessment proposal. A new rollout must preserve all recently imported catalog payloads and current priority behavior; the old four-ledger package cannot be reused. Review backup/recovery and the exact SQL/hash before any separately owner-authorized Cloud apply. The new Auth guard is a bounded reviewable local artifact; it is not applied by this report.
2. **AUTH-01:** fresh two-account Google login/cancel/session-expiry/restart/profile-save tests need the owner-controlled accounts/device slot. Existing historical two-account evidence is retained, not rerun or relabelled. No passwords/tokens should be sent in chat or logs. On an agreed device window: sign into A, verify consent/profile save and reopen; cancel/restart a guest draft; sign into B, verify B profile and no A state; exercise expiry/network failure and confirm draft retention. Record redacted outcomes and each actual account UUID only in private evidence.
3. **Phase 4 / DATA-01:** server local ownership checks pass, but client account switching, stale requests, queue flushing and SRS/progress sync await Codex 2 implementation/evidence and accepted durable event storage. No new production history is synthesized.
4. **Phase 10 / REC-01:** local port/parity is ready for review. An online handler still requires trusted normalized catalog/profile bindings, accepted consent/session authorization, eligible approved content and durable exposure/event contracts. Approved production candidates remain an independent blocker; do not relax eligibility to display results.
5. **Phase 12 / RAG-01:** existing document chunks are 1536-dimensional, user-document scoped and lack approved-catalog provenance/model/review metadata. Authorized indexed corpus, embedding model/dimensions, retrieval schema and quota permission are missing. No ingestion, embedding or grounded-generation claim is made. Reuse the existing authenticated/quota gateway after those prerequisites; ordinary chat is not RAG.
6. **Phase 13 / AGENT-01:** accepted profile/progress/events/recommendation and durable plan/confirmation storage are missing. Tool execution and important writes must wait for that authorization/persistence design. A client boolean or in-memory token cannot establish safe confirmation/replay semantics.

Supabase guidance consulted for the distinction between grants, RLS and session ownership: [Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security). Current metadata and local test results above are repository/session evidence, not assertions of live acceptance.
