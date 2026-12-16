# Google-first optional setup — 2026-12-16

## Resumed checkpoint verification — 2026-12-16

The owner requested continuation after the rollback checkpoint below. No application source edits were needed. Fresh `flutter test --no-pub test/unit/guest_claim_flow_test.dart test/unit/authentication_state_test.dart test/unit/entry_check_sync_test.dart test/unit/entry_check_rpc_test.dart test/features/entry_check_screen_test.dart --reporter expanded`: **90 PASS / 0 FAIL, 41s**, log in ignored `scratch/resume-20261216-tests.log`. All **298** manifest entries match `scratch/guest-claim-apk-source-before.json`; working-tree secret scan **0 findings**, diff check PASS. Initial sandbox Flutter invocations produced no output and were interrupted; the successful fixture run used elevated SDK/cache access.

No build/install/device action, Cloud migration, sync activation, provider request or Git publication occurred in this batch. The restored debug artifact and its existing native evidence below remain the latest rollback artifact. Actual Google/new-account/cancel/restart/account-switch acceptance remains unverified; entry-check sync is default OFF, migration unapplied, and real two-account Cloud verification requires separately authorized deployment. No phase DONE is inferred.

Final `flutter analyze --no-pub`: **No issues found, 26.0s**, log in ignored `scratch/resume-20261216-analyze.log`. Final documentation diff check PASS. No whole-suite, fresh build or new real-device acceptance is claimed.

## WITHDRAWN by owner — rollback checkpoint

Owner cancelled this flow and requested running the app again and saving progress. Both existing Codex panes restored their owned files; **all lib files now exactly match the previous guest-claim APK source fingerprint**, including original schema4, mandatory survey/auth routing, previous Home/Profile and entry-check code. The old “Lưu kết quả khảo sát?” screen remains removed as previously requested. Current optional source was backed up locally before rollback. Cancelled optional tests, SQL migration and SQL test tool were moved to ignored `scratch/optional-rollback`; the migration was never applied to Cloud. No app data reset, Git publication or Cloud/provider action. Historical implementation/verification notes below do not describe the active app. Rebuild/run receipt follows when complete.

Saved rollback build: `flutter build apk --debug --no-pub` **PASS142.7s**. This is the restored app, not the cancelled optional release. No long test suite rerun; source comparison found **0 mismatches** across all lib files against the previously verified guest-claim checkpoint. Working-tree diff check PASS. Active artifact: `build/app/outputs/flutter-apk/app-debug.apk`; install/run receipt retained with this saved checkpoint.

Rollback install-r **Success**. First `am start -W` timed out after14585ms (do not report a clean timed cold launch); subsequent `dumpsys` confirmed StudyDeckAI as top-resumed activity and native screenshot showed the restored Welcome screen. App is open. Debug APK SHA256 `db29965c37db335ba81974816811d02da17b314e1a863f7a420e5644a48d2006`. Session/app storage were not cleared. Progress saved locally, no commit/push.

This owner decision supersedes the previous guest-first/mandatory survey flow.

- Welcome opens Google sign-in first. Consent remains an authentication requirement.
- New accounts enter four optional questions. Each has **Bỏ qua** and **Bỏ qua khảo sát**. Answer/skip/visit persist the exact cursor. Four skipped questions or whole-survey skip save an explicit terminal decision and go Home without a test invitation.
- With at least one supported answer, **Xem lại thiết lập** shows only selected answers. **Lưu thiết lập** saves that subset and offers the existing entry check. Invitation CTA is **Làm bài**; **Để sau** goes Home. Android keeps the existing verified 12-question form/audio, actual results and real lesson routing.
- Existing server-completed accounts and locally saved/skipped accounts go Home at sign-in; an old pending entry invitation never forces a redirect at login/restart. Profile offers setup editing and explicit test/result opening. Editing preserves the previous terminal decision; unfinished editing is not forced on later login.
- Home uses saved choices/results when present and otherwise requests a real starter grammar lesson without assigning a level or score. Missing study time remains nullable; no selected-time claim or duration ranking is made without it. Profile reads an explicitly stored IELTS target instead of displaying the old implicit6.5 default.

## Persistence and Cloud boundary

Schema5 adds optional cursor/skipped steps and independent `decision:<owner>` saved/skipped snapshots; schemas1–4 and legacy APIs remain readable. Choices are device-local SharedPreferences scoped by authenticated owner. No fabricated four-answer payload is sent to the old mandatory completion RPC, and local decisions do not set the server onboarding-completed flag. Survey/summary widgets capture owner leases; stale callbacks cannot select the next account's survey. Editing visits are persisted too.

Historical only: cross-device restoration was not implemented/accepted. The prepared optional learner-setup migration is now archived locally, outside active migrations, and was never applied. Client sync was never wired/enabled. Existing entry-check migration/sync remain separately OFF/unapplied. No Cloud/provider/Git publication or new phase acceptance.

## Bounded verification

- Peer:12 optional-store +12 existing legacy-draft cases **24 PASS**;8 new optional-auth contracts **8 PASS**, zero old mandatory completion RPC writes. Includes partial save/invite/defer, whole/all skip, exact cursor, restart/login decisions, old account pending-test suppression and editing isolation.
- SQL: `node tool/test_optional_setup.mjs` **11 groups PASS**, disposable PGlite/synthetic JWT only. Existing profile rows unchanged, partial/skip snapshots, mutation dedup/CAS, second-owner read denial, direct-write/anonymous/no-consent rejection. An initial fixture missed the existing `public.users` parent and was corrected. No real Cloud/PostgREST/concurrency acceptance.
- Focused UI/recommendation run: initial26 PASS/4 FAIL, three setup-reason copy expectations plus an old mock missing new nullable getters. Corrected bounded rerun17 PASS/1 FAIL; the remaining actual selected-time/all-correct reason case was corrected and rerun alone **1 PASS**. Other tests were not repeated. Old mandatory/guest-first integration expectations are historical and were not run as a complete suite for this new contract; no whole-suite PASS is claimed.
- Final formatter PASS; whole `flutter analyze --no-pub` **No issues found,9.4s**. Final release build **PASS86.3s**,62.9MB. All lib hashes unchanged during build.
- APK `build/app/outputs/flutter-apk/app-release.apk`, SHA256 `5796674cfce32d6a817b61472f8cb57f737d3cf63f3ff1ee560bfd45e02fc989`. Install-r **Success**, cold launch **Status ok4212ms** on emulator-5554, no storage clear/logout command. Native Welcome observed; sign-in had not been completed in this run. Full native authenticated optional survey/test traversal remains unverified. Private captures/logs stay in ignored scratch.

Relevant current guidance: [Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security), [database functions](https://supabase.com/docs/guides/database/functions). Migration created by the installed CLI, not applied to any server. Remaining production gates include approved Cloud rollout, client transport/restore, real authenticated verification and any pending entry-check sync dependency.

Final native follow-up: observed Welcome primary opening the real consent/Google sheet before any survey. No checkboxes accepted or Google login performed. The existing sheet's all-device-sync promise was replaced with truthful optional-survey/test copy (one string only). Incremental release rebuild **PASS90.2s** and install-r **Success**. **Latest APK SHA256 `7e1796ab9a6028f6067c71ee3053a92c99d3557e925e964e14b121d44d8d887e` supersedes the earlier5796 artifact above.** Analyzer/tests were not redundantly rerun for this string-only edit; release compilation succeeded. Final working-tree secret scan0 findings and diff check PASS. No tracked dependency/Android changes, Cloud/Git publication or new authenticated/device acceptance.
