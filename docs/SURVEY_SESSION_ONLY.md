# Survey answers stay in the current session — 2026-12-18

The owner explicitly requested removing device storage for surveys after a shared
device exposed an old guest summary through “Bắt đầu ngay” after sign-out. This
supersedes earlier survey draft recovery after app restart. It does not change
the roadmap phase, authentication, consent or ownership rules.

## Resulting behavior

- Survey answers and Google claim intent remain in process memory while the app
  is running. Back navigation and cancellation within that process keep choices.
- A new app process starts without an unsent survey. If Android kills the process
  during OAuth, unsent answers are lost; this follows the owner's storage choice.
- Signing out or switching authenticated accounts clears all in-memory survey
  drafts, including deferred guest results. An epoch check rejects old queued
  operations so they cannot recreate answers after sign-out.
- The guest-to-authenticated transition keeps the current in-memory draft for the
  existing authorized submission flow. Existing server-profile conflict and
  consent checks remain in place.
- Authenticated onboarding profiles still load from their own server rows. No
  schema, RPC, RLS or server-record changes are included.
- At initialization, remove only obsolete `studydeck_onboarding_drafts_v1` and
  `studydeck_survey_*` preferences. Never import their old answers. Preserve SDK
  session storage, learning history, theme settings and unrelated preferences.
- Survey loading/error and sign-out copy no longer promises device retention.

## Implementation and tests

`SurveyService` owns memory-only changes, account-boundary invalidation and old
survey-key cleanup. Its public load/update/claim/sync methods remain compatible
with their current callers. Existing serialization validation remains available;
it no longer implies preference persistence.

Six regression cases failed against the original implementation and passed after
the change: no preference writes, no restart restore, no deferred guest/account
answers after sign-out, no queued-write resurrection, targeted old-key removal
with session/settings retained, and account-specific server-answer restoration.

Existing tests were updated only where they required the removed disk recovery
or retained drafts across sign-out/account switches. Server response validation,
same-session answer repair, OAuth claim/sync, idempotency and routing checks remain.
An explicit mocked-auth regression covers completed account A → sign-out → fresh
guest survey → account B loading its own saved profile without rewriting A.

## Verification status

- Initial focused suite: 118 PASS, 44 seconds, before final UI-copy changes and
  the additional explicit A/sign-out/B regression.
- Final focused suite: **146 PASS**, 42 seconds, six test files covering survey
  session, draft validation, practice priority, mocked authentication/routing,
  the four-step survey and goal-screen layout. `dart format` applied to changed
  Dart files; `flutter analyze --no-pub`: **No issues found**, 50.1 seconds.
- `flutter build apk --debug --no-pub`: **PASS**, assembleDebug 30.8 seconds.
  App build inputs matched their pre-build hashes. `adb install -r`: **Success**
  on Pixel_7_Pro / emulator-5554, without uninstalling or clearing app storage.
  Built and installed APK SHA256 both
  `c0c494bdb819d8157170036d97935807908bff5ea580674bdf9675d27d3a611f`.
- Native storage observation: **1 obsolete survey preference key before update,
  0 after app initialization**; the count of other preferences remained 9. Only
  counts were logged, never preference values or SDK tokens.
- Native visual/interaction smoke: fresh app showed Welcome, tapping “Bắt đầu
  ngay” opened **Bước 1/4** with unselected answers. Screenshot and UI hierarchy
  confirmed the first step, not a prior survey summary. Evidence stays in ignored
  `scratch/survey-session-20261218-*` artifacts.
- Initial cold `am start -W` timed out after 15814ms and the earliest UI dump was
  unavailable; after initialization, foreground MainActivity and the actual UI
  were confirmed. A follow-up launch returned **Status ok**, WaitTime8ms. This is
  a startup/survey smoke check, not native Google account-switch acceptance.
- Authentication/backend tests use mock transport; they do not establish live
  Google OAuth, cross-user Cloud acceptance or owner/phase acceptance.
- No full regression suite, account-data deletion, migrations, provider calls,
  Git publication or Cloud administration is part of this task.

The current state/task/changelog summaries have pre-existing peer claims and are
left untouched; this report and the latest PROJECT_CONTEXT owner-update note
record the new storage requirement without overwriting peer documents.
