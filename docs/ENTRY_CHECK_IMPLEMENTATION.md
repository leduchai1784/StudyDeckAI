# Short entry check — 2026-12-16

Subsequent owner sync request: a reviewed Supabase contract, client outbox and
conflict UI are now prepared and locally verified. **Cloud migration is not yet
approved/applied; `ENTRY_CHECK_CLOUD_SYNC` remains OFF**, so active storage is
still local. See [sync review and approval packet](ENTRY_CHECK_SYNC_REVIEW.md)
for the concrete migration, updated141-test evidence and deployment gate.

## Checkout and authorized scope

Base SHA: `e9107b9b720d359d73470b0b33175fda0590507c`.
Branch: `fix/onboarding-consistent-flow`. Initial tracked/untracked status was
clean. Owner explicitly authorized implementation and parallel work with the
existing right-hand Codex; it implemented the domain/store and independent
recommendation tests/review. No replacement agents were started. Latest owner
instruction overrides standing publication preferences: **no commit, push,
deployment, Cloud migration or content import** in this batch.

Read the actual router, four-question survey/review, Google/consent/guest claim,
confirmed onboarding save, public catalog, Home and scoped progress/storage.
The old `AiAssessmentScreen` is an unavailable AI placeholder, unsuitable for
this deterministic check. The existing placement folder, theme/buttons,
back control, loading/error components and actual lesson routes are reused.

## Implemented flow

Only the new incomplete-profile save branch creates an independent local
invitation. It is persisted before the existing onboarding RPC, while normal
onboarding gates still block navigation until server read-back confirms save.
This preserves intent across a failed RPC/lost acknowledgement/retry without
changing the onboarding-completed flag. Replacement of an already completed
profile does not enroll it. Completed legacy accounts without an entry-check
record go straight Home.

After confirmed setup, `/entry-check` shows **Bắt đầu kiểm tra** / **Để sau**.
Deferring persists the decision and goes Home with the existing survey suggestion;
it creates no score and survives logout/login. Questions save by stable IDs
before advancing. App Back and Android Back decrement the displayed question
and retain choices; closing or leaving keeps the owner-scoped draft. Home offers
an optional way to reopen it. A later restart resumes the stored question/form.
Completed/deferred state is independent of onboarding and no test score marks a
lesson complete or awards trusted learning progress.

The body scrolls, question/passage/choices use existing typography/colors, and
bottom controls stay in SafeArea. Reading displays the supplied passage. Listening
has actual play/pause/replay and playback progress, never the transcript. A button
stays disabled until the current question has an answer. No countdown, “unsure”
choice, Gemini scoring, level certification or IELTS conversion.

## Forms, audio and storage

- **Android active:** `entry_check_12_v1`: 4 vocabulary, 4 grammar, 2 reading,
  2 listening questions. Enabled after the native playback/replay test passed.
- **Other targets active:** `entry_check_10_v1`: the same first 10 questions;
  Listening displays **Chưa đánh giá**. Web is explicitly excluded from the
  Android verification gate. No unverified cross-platform audio claim.
- Persisted drafts pin their form ID. A 10-question draft stays 10 after the
  Android 12-question version is enabled. Stable question IDs `q1`–`q12`, choices
  `a`–`d`; grading uses the pinned form's key and requires every question answered.
- Audio was extracted from the owner-provided
  `C:\Users\lehai\Downloads\StudyDeck-Kiem-tra-dau-vao-12-cau.html`, not generated
  by a provider: `assets/audio/entry_check_v1.mp3`, 103,827 bytes, SHA256
  `f699b4740e46f05b956d1ef3c000dbee79016025d872b56e662ae3b1cb19464f`.
  The player identifies the supplied synthetic voice. The existing asset folder
  declaration and `audioplayers` dependency suffice; no new package or manifest
  change. The HTML demo's mock lesson/roadmap screens are not copied into the app.
- No confirmed Supabase contract exists for these versioned local self-check
  drafts/results. Store them in existing `UserScopedStorage`, inside
  `user:<encoded authenticated user ID>:private:v1`, value key `entry_check_v1`.
  This is device-local isolation, not encryption or Cloud sync. UI labels local
  storage honestly. No reuse of onboarding response fields for results.
- Captured leases reject stale A→B/A mutations, queued operations are serialized,
  malformed/unknown-form state fails closed without overwrite, and the retained
  screen clears A's displayed data on account switch. Independent review found
  and root fixed a scope-only injection mismatch; the default store now uses
  the same injected scope as the screen.

## Results and actual learning content

**Nên bắt đầu từ đâu?** shows correct/total per attempted section, no fabricated
zero for skipped/absent sections. A rule-based mapper first looks for real topics
behind wrong answers and prefers a matching survey priority. Several mistakes
or missing topics fall back to available content using survey priority/goal and
real duration metadata where present. All-correct results also use setup-based
content. Empty/offline catalogs offer the existing Learning hub, never an invented
lesson ID.

Grammar opens `/grammar/lesson` with the existing lesson ID and
`initialSubtopicIndex`; vocabulary and other skills reuse current catalog
adapters/routes. **Xem lộ trình** uses the existing CEFR roadmap/catalog screen,
not a generated personalized plan. Home keeps its current order: continuing
study → due reviews → optional starting suggestion → existing catalog fallback.
Entry-test results cannot replace ongoing/due work.

Read-only verification against the actual public Supabase catalog confirmed that
q6 wrong resolves `grm_06_tenses`, subtopic index **4**, title
**Past Simple (Quá khứ đơn)**, through the existing safe grammar projection.
The first live run exposed a 6-second timeout causing setup fallback on a slow
catalog; the bounded load now allows 20 seconds, with a regression for a response
arriving after seven seconds. The second live run passed in seven seconds.
Only public IDs/titles were logged; no account/provider requests or writes.

## Files

| Responsibility | Paths |
|---|---|
| Owner-bound invitations/routing | `lib/services/learner_setup.dart`, `lib/app/routes/app_router.dart`, `lib/app/routes/user_routes.dart` |
| Versioned forms and exact scoring | `lib/features/placement_test/domain/entry_check.dart` |
| Independent local persistence | `lib/services/entry_check_service.dart` |
| Actual-content starting suggestion | `lib/services/entry_check_recommendation.dart`, `lib/features/home/screens/home_screen.dart` |
| Question/invitation/results/player | `lib/features/placement_test/screens/entry_check_screen.dart`, `lib/features/placement_test/widgets/entry_check_audio.dart`, `assets/audio/entry_check_v1.mp3` |
| Domain/store/recommendation tests | `test/unit/entry_check_test.dart`, `test/unit/entry_check_service_test.dart`, `test/unit/entry_check_recommendation_test.dart` |
| UI/auth/navigation/Home regressions | `test/features/entry_check_screen_test.dart`, `test/unit/authentication_state_test.dart`, `test/features/login_screen_test.dart`, `test/features/first_lesson_home_test.dart` |
| Real public catalog / Android | `test/unit/entry_check_catalog_live_test.dart`, `integration_test/entry_check_device_test.dart` |
| Handoff | This report and `docs/FLUTTER_IMPLEMENTATION_STATUS.md`; ignored local coordination states remain private |

## Checks and remaining limits

- Peer focused domain/store **15 PASS**; independent recommendation **10 PASS**.
- Initial root UI/auth/Home integration **48 PASS**, analyzer clean9.2s.
- Combined pre-timeout-fix regression **120 PASS**, 43s. Final regression,
  after the slow-catalog regression was added: **121 PASS / 0 FAIL, 53s** across
  eleven files (`scratch/entry-check-final-regression-v2.log`). Final whole
  analyzer **No issues found, 16.1s** (`scratch/entry-check-analyze-accepted.log`).
  Formatter/diff checks PASS; working-tree secret scan **0 findings**.
  Release APK `build/app/outputs/flutter-apk/app-release.apk`: **built, 62.7 MB**,
  65,767,285 bytes. Initial Gradle build succeeded100.3s but the redirected
  PowerShell command surfaced an SDK XML warning as a nonzero shell status.
  Direct confirmation `flutter build apk --release; exit $LASTEXITCODE` then
  **PASS / exit0, 36.6s**, same artifact SHA256
  `08c06650066e2926f01797dd4e0671adeec642a8e12f82ddffdd0f4233f81136`.
  Final normal-app install-r **Success**, cold launch **Status ok / 3867ms** on
  emulator-5554. The actual main-app UI showed Welcome (Bắt đầu ngay / Đăng nhập),
  not an entry invitation; no saved-session restoration or real logged-in Home
  claim is made. No Google login/logout or account reset was initiated manually.
- Explicit read-only live check:
  `flutter test --no-pub --dart-define=LIVE_ENTRY_CHECK_CATALOG=true test/unit/entry_check_catalog_live_test.dart --reporter expanded`:
  initial **1 FAIL** (slow-load fallback), then **1 PASS** after the bounded wait fix.
- `flutter test integration_test/entry_check_device_test.dart -d emulator-5554 --reporter expanded`:
  **1 PASS, 31s**, native debug harness at 360×640. Verified asset playback
  advancement and replay restart. A bounded host helper sent an actual
  `adb shell input keyevent 4`; UI moved q11→q10, kept q11's answer, and restored
  the selection on return. Test used an isolated local test scope and removed its
  own entry value; no real account's progress/Auth data was deliberately cleared.
- Independent final source review closed the injected-scope finding and found no
  new actionable issue in enrollment/retry/old-account/session/lease logic. Peer
  did not independently rerun root native/full tests.

Logs, native helper output and test-only local artifacts stay ignored in
`scratch/entry-check-*`. A fresh real Google/account setup → save → invitation
journey, physical-device acceptance, non-Android playback and Cloud result sync
remain unverified. The self-check is locally scored practice, not a trusted
server assessment. No phase is marked DONE or owner-accepted by this report.
