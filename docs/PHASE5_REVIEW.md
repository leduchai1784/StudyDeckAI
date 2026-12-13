# Phase 5 review — 2026-12-13

## Phase 5.1 — 2026-12-13

Follow-up Phase 5.1: direct remote metadata now confirms the table is absent in all schemas and only initial migration applied. The earlier cache-versus-migration uncertainty is resolved: three pending migrations are the cause. Remote deployment remains unapproved. See [Phase 5.1 report](PHASE5_1_REPORT.md).


Verdict: PARTIAL. Local UI foundation checks pass; the configured cloud backend currently blocks authenticated startup. This is a pre-existing Phase 3 deployment dependency exposed during Phase 5 runtime review, not evidence of a new theme regression.

## Findings

1. **P1 — Authenticated startup blocked by backend schema/API mismatch.** The normal `lib/main.dart` debug build starts and initializes Supabase, but the supplied screenshot `test/anh/Screenshot 2026-12-13 121606.png` shows the profile error guard. A read-only request to the configured project's `/rest/v1/learner_onboarding?select=user_id&limit=0`, using only the public API key, returned HTTP 404 / PGRST205: table `public.learner_onboarding` absent from the schema cache. This establishes API unavailability; it does not independently distinguish an unapplied migration from a stale cache or exposure configuration. `LearnerSetup._readOnboarding` requires this table, `refresh` enters `SetupStatus.error`, and `AppRouter.redirectFor` routes to `/setup-error`. Retrying cannot fix a persistent backend schema mismatch. Review remote migration history and schema/cache configuration before applying the existing versioned migrations. Production migration execution requires owner approval; none performed.

2. **P2 — Profile error copy incorrectly suggests connectivity for schema errors.** `LearnerSetup.refresh` catches all failures with the same connection/retry message. The screenshot is this expected guard, not a crash or layout overflow. Distinguish backend configuration, transient connectivity and session failures using safe typed classifications; retain private-route denial, session and drafts. Add a regression for PGRST205 and recovery after backend repair. This remediation is pending; no application code changed in this review.

3. **P2 — Mocked acceptance cannot establish live startup readiness.** `integration_test/phase5_visual_test.dart` provides its own `learner_onboarding` response through MockClient. Its PASS and screenshots remain valid UI evidence, but do not cover the configured project's schema, real OAuth or RLS. Add a separate authorized staging acceptance gate for schema/RPC availability and authenticated consent/profile reads before declaring runtime readiness. Do not weaken mocks or bypass the guard to hide the backend failure.

## Checks actually rerun in this session

- `flutter analyze`: PASS, no issues.
- `flutter test --no-pub`: PASS, 159 tests.
- `git diff --check`: PASS, existing LF/CRLF notices only (before this documentation update).
- `cmd.exe /c tool\open_pixel_7.cmd`: Pixel 7 Pro opened.
- `flutter run --no-pub -d emulator-5554 -t lib/main.dart`: debug APK built, installed and launched; Supabase initialized. Authenticated startup subsequently blocked as above. Build/start success is not end-to-end acceptance.
- Read-only public REST schema probe: HTTP 404 / PGRST205. No user token, user profile data or secret was accessed or printed.

Python, SQL, secret scans and the emulator integration suite were not rerun in this review; earlier results in PHASE5_REPORT remain historical evidence. Debug startup emitted skipped-frame warnings; no release-mode performance conclusion is supported.

## Next acceptance

Review remote migration history and the three pending Phase 3 migrations against the target schema, prepare a non-destructive deployment/recovery plan, obtain production approval, then verify real-session onboarding read/consent/sync and retry recovery. Preserve RLS and existing user data. Keep Phase 5 PARTIAL and Phase 6 unstarted.
