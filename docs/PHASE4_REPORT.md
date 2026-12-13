# Phase 4 implementation report - 13/12/2026

Status: **PARTIAL**. DATA-01 uses the existing task ID. No Phase 5 implementation. This report covers changes from the Phase 3 local baseline; existing uncommitted Phase 2-3 work was preserved.

## Scope, findings and implementation

1. Storage inventory and cross-account risks: [full inventory](DATA_ISOLATION.md#storage-inventory-and-evidence). Bare preferences affected flashcard SRS/progress/favorites/personal decks/quiz history/streak/goals, grammar completion, reading answers/results, writing completion and AI chat. Shared profile presentation and old temporary file references were additional risks.
2. Implemented user scope: authenticated non-expired SDK user ID plus session generation; old leases fail after switching/logout/expiry, including A -> B -> A. No email/default owner or UI-supplied ownership.
3. Storage namespaces: one versioned JSON preferences envelope per owner. Existing models/logical keys reused; one buffered transaction commits related records/indexes, concurrent operations serialize. No new storage dependency.
4. Repositories: session-bound private facades, shared asset caches kept separate; remote private requests validate supplied ID against the captured authenticated owner and reject late results. RLS remains mandatory.
5. Account switching/logout: block writes at sign-out, fresh router/material subtree on scope change, drop private route extras/back stack/shell cache, dispose screens/controllers/recorders. Preserve owner-local and pending data. Auth Guard additionally rejects ready state with an invalid/mismatched/blocked session.
6. Legacy: no first-login claim, no inferred owner from email/last login. Bare progress/history remains logically quarantined in place. Only matching-ID legacy avatar is copied with a v1 marker; invalid base64 is retained/excluded. [Recovery and manual checks](LOCAL_STORAGE_MIGRATION.md).
7. Offline/sync: local learning stores remain local-authoritative. Existing onboarding readback/pendingSync retained. New typed queue foundation validates owner, stable idempotency key, exact acknowledgement, duplicate IDs, 3-attempt cap and timeout. **No production learning-event sender or automatic enqueue is connected** without a verified backend receipt contract.
8. Shared content: no copying vocabulary/exercises per owner, stable IDs retained. No 380 pending cards approved/imported. Pending previews remain labelled; remote approved-only RLS unchanged.
9. AI ownership: chat/context per user; late responses cancelled before commit; all current AI service requests validate bound scope. Gateway remains disabled; no Recommendation/RAG/Agent or fake outputs added.
10. Privacy: no new token/profile/chat logs; decoder errors redact raw private source. Preferences/media not encrypted by this work. Physical access/backups and native/plugin behavior require device review.

## Verification

Final commands were executed locally as recorded below. Baseline: 120 Flutter / 14 Python, analyze clean, debug APK successful. No existing tests removed or assertions weakened: affected fixtures explicitly declare authenticated owners and chat assertions target the new private envelope.

- Flutter tests: **141 passed** (`flutter test --no-pub`), up from 120 by 21 meaningful unit/widget cases. No deleted tests or weakened assertions. Mock fixtures now declare an owner and persistence assertions use the owner envelope.
- Flutter analyze: **clean**, no issues (`flutter analyze --no-pub`) on final source.
- Python: 14 passed (`python -m unittest discover -s tool -p 'test_*.py'`).
- SQL/RLS local: `node tool/test_database.mjs` passed all emitted groups, clean schema + upgrade/data preservation + existing onboarding + two-identity fixtures + integrity/RLS. PostgreSQL WASM, not Supabase JWT/GoTrue or real concurrency/device tests.
- Source secret scan: 0 findings with `python tool/scan_secrets.py`; scoped pattern scan, not proof that no secret ever existed.
- APK debug build: **PASS** (`flutter build apk --debug --no-pub`), output `build/app/outputs/flutter-apk/app-debug.apk` (224860427 bytes). Build emitted a nonfatal Android SDK XML compatibility warning; no device execution claimed. Final APK secret scan: **0 findings** (`python tool/scan_secrets.py --apk build/app/outputs/flutter-apk/app-debug.apk`), within scanner pattern coverage.
- Diff whitespace validation: `git diff --check` PASS (existing Git line-ending notices only).
- Markdown links: **112 valid local targets in 25 Markdown files**, no missing links (`python tool/check_markdown_links.py`); baseline 83, increased by Phase 4 documentation/cross references.

New tests cover actual stores across A/B/A, stale facade and delayed write, concurrent favorites, transaction failure preservation, wrong-owner/corrupt envelope, safe parse errors/no private logs, guest rejection, neutral initial state, reading/grammar/writing isolation, SDK account/logout/expiry, avatar migration/idempotency/invalid source, AI context/late response, queue persistence/duplicate/conflict/failure/retry/exact acknowledgement/cross-owner rejection, scoped media/source preservation and router/route-extra reset while B profile loads. Unit/widget tests use controlled identities or mocked HTTP; no real Google OAuth or Supabase JWT acceptance claimed.

## Files changed in Phase 4

New production files:

- `lib/core/storage/user_scope.dart`
- `lib/core/storage/user_scoped_storage.dart`
- `lib/core/storage/pending_operations.dart`
- `lib/core/storage/scoped_temporary_files.dart`

Updated production files:

- `lib/core/network/supabase_service.dart`
- `lib/app/app.dart`, `lib/app/routes/app_router.dart`, `lib/app/routes/user_routes.dart`
- `lib/services/auth_service.dart`, `lib/services/learner_setup.dart`, `lib/services/user_service.dart`
- `lib/services/flashcard_progress_service.dart`, `lib/services/roadmap_progress_service.dart`, `lib/services/eduwords_service.dart`
- `lib/services/flashcard_service.dart`, `lib/services/document_service.dart`, `lib/services/learning_service.dart`
- `lib/features/skills/reading/services/reading_progress_service.dart`
- `lib/features/skills/writing/data/writing_translation_repository.dart`
- `lib/features/skills/writing/screens/writing_translation_practice_screen.dart`
- `lib/features/ai_tutor/services/gemini_ai_tutor_service.dart`
- `lib/features/home/screens/home_screen.dart`
- `lib/features/profile/screens/profile_screen.dart`, `lib/features/profile/screens/edit_profile_screen.dart`
- `lib/features/skills/speaking/screens/speaking_practice_screen.dart`, `lib/features/skills/speaking/screens/speaking_shadowing_screen.dart`
- `lib/features/skills/writing/screens/writing_practice_screen.dart`
- `lib/features/skills/reading/screens/reading_result_screen.dart`
- `lib/features/skills/listening/screens/listening_dictation_screen.dart`
- `lib/features/flashcard/widgets/flashcard_pronunciation_view.dart`

New tests: `test/unit/user_scoped_storage_test.dart`, `test/unit/pending_operations_test.dart`, `test/unit/scoped_temporary_files_test.dart`, `test/features/account_switching_test.dart`.
Updated test fixtures/assertions: `test/unit/ai_security_test.dart`, `test/unit/authentication_state_test.dart`, `test/features/ai_unavailable_screen_test.dart`, `test/features/reading_sample_cluster_test.dart`, `test/features/learning_roadmap_screen_test.dart`.

Docs: CURRENT_STATE, GAP_ANALYSIS, ROADMAP, TASKS, SECURITY, CHANGELOG updated; DATA_ISOLATION, LOCAL_STORAGE_MIGRATION and this report created. Local SQL runner regenerates `docs/database_test_results.json`. Root PROJECT_CONTEXT stays in place. Old historical status paragraphs are retained with a current update, not silently deleted. No unrelated documents/migrations/data removed.

## Blockers, decisions and acceptance

- SEC-001 remains PARTIAL: key rotation unverified, backend AI Gateway incomplete, no real server-side LLM acceptance. Gateway disabled.
- Phase 3 remote migrations and staging/live acceptance remain pending; no migrations applied remotely in Phase 4. Real-device Google OAuth and real Supabase JWT RLS with two identities remain UNVERIFIED. Existing Phase 3 migration file/history details remain canonical in [supabase guide](../supabase/README.md).
- Production learning sync requires server idempotency/receipt contract and per-entity conflict policy; queue foundation is not an integrated sync engine.
- Native restart/process-kill/storage-write interruption, recording plugins, expiry/account switching on real devices and physical filesystem threat checks remain UNVERIFIED.
- Open owner decisions: optional import UX/evidence for unowned learning history, retention/export/deletion rules for legacy/media, encrypted local storage/backup requirements. No legacy deletion or automatic import while unresolved.

Core local supported-path acceptance is implemented/tested; real environment acceptance remains PARTIAL. No known tested cross-account leak is left intentionally enabled. DATA-001-011 statuses: [acceptance table](DATA_ISOLATION.md#verification-and-acceptance). Full phase is not DONE.

Proposed Phase 5: Design System & Navigation only after approval; consolidate existing tokens/components/navigation without replacing auth/scope safeguards or broadening into content import/learning engine/AI. Stop here and await owner approval.
