# App functional smoke — 2026-12-13

Subsequent owner-approved repair resolved the missing onboarding schema and same-session Retry now reaches authenticated survey; actual consent persisted. The blocked result below describes the earlier pre-repair test. [Current repair status](AUTH_LOGIN_REPAIR.md).

Owner requested opening the Android emulator and testing existing functionality. Verification only; no application code, Cloud schema, provider calls or phase acceptance changed.

## Executed checks

| Check | Result | Scope |
|---|---|---|
| Pixel 7 Pro / emulator-5554 | PASS | Visible emulator, Android boot completed |
| `flutter test --no-pub --reporter compact` | PASS, 171 tests | Existing unit/widget suite; includes flashcard modes, sample reading/grammar, content repositories, onboarding/auth guards and account isolation. Not every test exercises an entire feature end to end. |
| `flutter analyze --no-pub` | PASS, no issues | Static analysis |
| `flutter test --no-pub integration_test/phase5_visual_test.dart -d emulator-5554 --reporter expanded` | PASS, 1 test | Actual emulator UI with synthetic identity and mocked HTTP: survey/result, auth sheets/cancellation, Home/Learning/AI/Profile, empty/loading/error and retry. No real OAuth or Cloud authorization acceptance. |
| `flutter run --no-pub -d emulator-5554 -t lib/main.dart` | PASS build/install/start | Normal application entry; Supabase initialization succeeded for configured StudyDeckAI project. Does not establish authenticated API readiness. |
| Manual normal-app navigation | PASS within inspected scope | Welcome rendered; returning-user sheet opened and closed; consent/age checkboxes initially unchecked and Google CTA disabled; start CTA opened survey step 1. No answers submitted or real account consent granted. |

The normal application replaced the test-harness APK after the integration run. Emulator and normal app are left running at Welcome for owner use. No device app-data reset was performed.

## Limits and observations

- Initial smoke did not exercise a signed-in session. The later owner-assisted Google test below supersedes that limit for its stated scope; authenticated Cloud profile functionality and cross-user RLS remain unaccepted.
- AI remains disabled. No real AI inference, scoring, transcription or provider quota was used.
- Microphone recording, audible playback/TTS, camera/file picker, process-kill persistence and complete lesson-to-server progress flows were not manually verified in this run.
- Debug startup logged skipped frames (361 and 116). This is an observed debug-emulator startup issue, not a measured release-performance conclusion. Gradle also warned about SDK XML version compatibility; both builds completed successfully.
- Overall Phase 2 remains PARTIAL with existing acceptance gates. Later-phase implementations remain preserved and frozen.

## Owner-assisted real Google sign-in follow-up

Owner explicitly requested real Google login testing, then performed consent/account authentication directly on Pixel 7 Pro and reported completion. Normal app returned from that flow to the signed-in profile-loading guard, displaying **Hệ thống chưa sẵn sàng** and **Hiện chưa thể tải hồ sơ học tập. Vui lòng thử lại sau.** Retry reproduced the same screen. No password, OTP, user identity or session token was read, printed or copied by the agent.

Read-only availability probe against the configured project's `/rest/v1/learner_onboarding?select=user_id&limit=0`, using public client configuration only, returned **HTTP 404 / PGRST205**. No user rows were requested. This confirms the onboarding API remains unavailable; previous migration audit documents absent pending schema. The public probe alone does not independently prove the exact authenticated request or distinguish absent schema from stale API cache.

Result: real owner-assisted Google return to app was observed, but end-to-end login into Home is **BLOCKED by backend profile availability**. No claim of complete OAuth matrix, token cryptographic acceptance, consent persistence, RLS or account-switch integration acceptance. No migration or guard bypass performed. App left at the real error screen with session retained; no logout requested. Existing DB-01/AUTH-01 Phase 3 dependency remains open under strict Phase 2 governance.
