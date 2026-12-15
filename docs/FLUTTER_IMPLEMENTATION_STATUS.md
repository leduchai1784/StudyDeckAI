# Codex 2 — Flutter Functional MVP

2026-12-15. **UI-01 / Phase 5: IMPLEMENTED, local verification and bounded device
smoke; owner acceptance pending. Functional MVP end-to-end remains PARTIAL.**
No phase is marked DONE. This is the Flutter state/task/changelog handoff to the
sole shared-summary writer; it does not replace the Phase 0–15 roadmap.

## Ownership and preserved work

Codex 2 owns Flutter, client services, local storage and Learning Engine. Codex 1
owns SQL, RLS, Edge/backend/AI, shared summary appends and
[BACKEND_API_CONTRACT.md](BACKEND_API_CONTRACT.md). Existing onboarding/import/
catalog/SRS work was inspected and retained. Extended vocabulary cleaning is
paused; audit, candidate, canonical sidecar and142 patches remain unchanged.
No backend, provider, migration, RLS, source dataset, Git publication or deployment
change by this Flutter slice. Tests use explicit development-only fixtures.

## Implemented in this slice

- `lib/app/routes/route_arguments.dart`: typed optional data. Wrong types, missing
  extras, blank IDs and negative indices no longer become blind casts/default
  learning identities. Existing source IDs and typed models are retained.
- `lib/app/routes/user_routes.dart`: missing/invalid topic/deck/review/quiz/
  grammar/listening/speaking/writing payloads recover to their existing catalog.
  No silent A1, arbitrary grammar lesson or first shadowing exercise is selected.
  Optional title/mode/index data is read safely. IELTS/CEFR topic shape is checked
  before rendering. Session/consent/profile redirect rules remain intact.
- `lib/shared/widgets/route_error_screen.dart` and `app_router.dart`: unknown
  links show the existing theme/state components, with working Learning/Home
  recovery. Exception strings, private extras and session data are not displayed.
- `lib/features/learning/widgets/learning_overview.dart`: searching Flashcards
  finds the actual personal-deck library. Search describes skill/tool lookup,
  not full vocabulary search. CEFR copy does not promise unavailable C1/C2 content.
- `lib/features/ai_tutor/widgets/ai_center_overview.dart`: empty/whitespace prompt
  cannot open chat; send enables only for nonblank input. Existing chat transport
  unchanged. No prompt/provider request was sent during smoke tests.
- `lib/shared/layouts/mobile_scaffold.dart`: root-tab Back is handled before
  branch history. Home selection/Back resolves the Home root, while actual detail
  routes delegate to their Navigator. Uses the matched route rather than the
  browser URL, which can omit imperative detail pushes.

The real primary remains **#5145E5**, with existing Be Vietnam Pro, light/dark
ColorScheme, shared spacing/cards/states. Older Phase5 design reports referring
to #4F46E5/light-only are historical; this slice does not replace current tokens.
Four tabs remain Home/Learning/AI/Profile with the same shared implementation.

## Regression and device evidence

New tests: `test/unit/route_arguments_test.dart` and
`test/features/route_recovery_test.dart`. Covers malformed extras, ten detail
fallbacks, unknown-link recovery at320dp/2x, Flashcards lookup, nonblank AI
navigation, root-tab system Back and detail-first popping. Existing design,
account-switching, entry, draft and auth tests are reused.

`test/features/learning_navigation_flow_test.dart` contained a stale RPC-only
vocabulary mock and ready six-level/legacy-list expectations. Updated it to the
existing GET vocabulary transport and pending four-level/Open preview. Kept
exact saved-index resume, due-card, empty, retry, source-license and missing-ID
assertions; additionally asserts pending preview cannot start official study.
No production transport/approval was changed to satisfy the fixture.

Initial combined run:65 PASS/11 stale-fixture failures. After fixture repair:
77 navigation/design/account tests PASS,109 entry/onboarding/auth/draft tests
PASS. First native APK exposed Profile Back→Learning despite earlier limited
widget coverage; this was not counted as native Back PASS. A stronger regression
also caught the first dispatcher draft consuming detail Back; fixed by using
the actual matched route. Focused final Back/design/account suite55 PASS.

Final all-in-one regression on the stable source: **187 PASS,0 FAIL,56s**, across
11 files (route arguments/recovery, design/navigation, learning flow, account
switching, login, onboarding/layout, draft and authentication state). Log:
`scratch/codex2-final-regression.log`. Final analyzer: **No issues found,7.5s**,
`scratch/codex2-accepted-source-analyze.log`. Format/scoped diff checks PASS.

Final normal production-entry debug APK build **PASS27.8s**, install-r **Success**,
cold launch **Status ok /7006ms** on emulator-5554. APK:
`build/app/outputs/flutter-apk/app-debug.apk`, SHA256
`4aafde24db1f665ff4d93d82142a60d3f9bbb3a09462240d28deababc2f8508f`.
All311 Flutter source/test/manifest files matched the stable bundle before and
after build: `0eb517e2f289a6d3aca47206b30907d891cc7071f1708f0678b8a938f0eaf73c`.
Manifest: `scratch/codex2-source-marker-back-final.json`.

**DEVICE_VERIFIED bounded navigation:** existing authenticated account opens Home;
Learning, AI and Profile open, and hardware Android Back from each returns Home.
All4 checks PASS using actual selected-tab semantics from Android UI hierarchy,
not a simulated callback. Receipt/screenshots stay private/ignored in
`scratch/codex2-native-back-final/`. Final app left on Home. Earlier initial-APK
smoke also verified Flashcards search→existing personal library, with the real
zero-word default deck and no created sample cards. The final shell preserves
that search/detail flow in the187-test suite; no new learning progress fabricated.

Native session/storage retained; no logout, storage clear, fresh OAuth,
assessment submission, prompt/provider request or deliberate backend write.
Existing app startup still uses its normal authenticated services; this is not a
network-isolated native fixture. No Cloud schema/catalog/admin action performed.
Fresh guest→Google/cancellation/restart, content module completion, scoring,
cross-device sync and physical-device acceptance remain unverified.

## Current functionality and next acceptance boundaries

| Owner sequence / phase | Existing implementation reused | Remaining acceptance/work |
|---|---|---|
| Phase5 Design/navigation | Four tabs, centralized theme/states, four-question survey, Google-only auth UI, scoped account router | This slice fixes recovery/Back; fresh native guest OAuth/cancel/restart and complete responsive/dark/a11y review remain unverified |
| Phase7 Learning Hub | Vocabulary/grammar and imported Reading/Listening/Writing/Speaking services/screens; personal decks | Verify each module natively and content eligibility. Current expanded namespace preview eagerly reads word payloads; summary/detail paging and bounded client caching still need implementation. No memory-efficiency acceptance claimed |
| Phase8 Learning Engine/SRS | FlashcardProgressService, local scoped progress/answer callers, resume/due UI | Canonical session/events, trustworthy attempts, history/mistakes, durable dedup/owner sync not accepted. Do not equate self-rating/local progress with server-scored mastery |
| Phase9 Personalization | Existing user profile, local target/preferences presentation | Targets remain self-set, not measured IELTS/CEFR scores; no invented skill mastery or learning path |
| Phase11 Home | Existing continue/due/local summaries and first-lesson resolver | Real daily plan/Recommendation integration and accepted event-derived streak still require contracts/evidence |
| Phase14 AI Center | Existing chat/history UI, unavailable Recommendation/Agent labels | No deployed Recommendation/RAG/Agent API in new backend handoff. Chat is not automatically grounded RAG/Agent. Do not supply production fixtures |

Phase5 owner review is the next sequential checkpoint under AGENTS.md; later
rows describe dependencies/targets, not newly opened implementation phases.

## Client contract requests and blockers

Read and reuse [RECOMMENDATION_EVENT_CONTRACT.md](RECOMMENDATION_EVENT_CONTRACT.md)
and the new backend handoff. Requirements published to Codex1 in own coordination
state and one bounded Herdr message; no duplicate endpoint invented.

1. Paged catalog summaries must omit full words/exercise bodies, carry stable
   content/source/lesson/version refs, eligibility/preview and an opaque cursor;
   detail resolves exactly that version and pages large subunits separately.
   Existing grammar RPC is not a universal summary API. Pending remains pending.
2. Events need a durable authenticated endpoint: stable event UUID/payload across
   retries, server-derived owner/current consent, accepted/duplicate timestamps,
   409 conflict and no successful fallback if storage fails. Keep queued payloads
   attached to original owner/lease; never retag A→B or infer correctness locally.
3. Trusted assessment begin/submit/review RPCs are absent in Codex1's fresh Cloud
   inspection. Client must show unavailable; never fetch raw answer material or
   award trusted Cloud scores as a fallback.
4. Recommendation/RAG/Agent DTOs are local preparation, not live endpoints. Real
   content IDs/reasons/citations, tool execution states and server-bound mutation
   confirmation must be provided before production client integration.

Local source-backed cleaning, Word Atlas status and draft translations do not
establish expert approval. This work does not activate pending data or transfer
ownership of backend changes to Flutter.
