# Learning roadmap & material progress — 2026-12-17

Status: IMPLEMENTED / bounded LOCAL_VERIFIED; full seven-module checkpoint
acceptance remains PARTIAL. This supersedes the three-stage directory in
`PROFILE_MATERIAL_ROADMAP.md`. It does not open AI generation or change phases.

## Entry and design

Entry remains **Cá nhân → Thư viện cá nhân → Lộ trình & học liệu** at
`/profile/roadmap`. The Profile screen and four main tabs are unchanged.
The existing `MaterialRoadmapScreen` was the actual routed screen; the separate
`LearningRoadmapScreen` serves Learning catalog discovery and is preserved.

The center, module and topic modes share the same existing screen class and
route stack; the fourth screen reuses `FlashcardReviewScreen`. All subroutes
use push/pop and refresh local progress on return. No second catalog, backend,
progress persistence system, account identifier or bottom navigation was added.

Design uses the app's primary/semantic tokens, Be Vietnam Pro,20px mobile
padding,16–20px cards and light/dark surfaces. Components:
`LearningProgressBar`, `ModuleProgressCard`, `LessonProgressTile`,
`LearningSessionProgressHeader`, `ProgressStatusIndicator`. The overview has
goal/plan availability, recent resumable activities, seven modules, separate
review metrics, and truthful AI-path unavailability. No invented IELTS band,
verified level, plan, recommendation, denominator or percentage.

## Source audit and implementation

| Area | Existing source reused | Actual support and remaining limit |
|---|---|---|
| Vocabulary | `FlashcardProgressService`, `UserDeckProgress`, `CardLearningStat`, `CloudLearningCatalog` | Per-word saved-response counts, scoped progress, stable-word checkpoint, source recheck before study. CEFR resolves current combined level; IELTS uses stored collection + lesson UUID. Old unbound IELTS must be opened from Learning once to establish a real binding. |
| Grammar | `RoadmapProgressService.getAllCompletedLessonIds` | Existing local completed-lesson history only; no question-level draft/restore. Historical IDs can be displayed when title metadata was never stored. Opens the existing lesson repository; no new approval is granted and its cache freshness is not established here. |
| Reading | `ReadingProgressService.getAllResults` | Saved submitted-result history; counts nonempty answers rather than correctness. No resumable per-question draft is claimed. |
| Listening | `IpaProgressService` / `IpaPracticeAttempt` | Latest original practice per sound-pair; retries do not become extra lessons. Exact attempt UUID/cursor restored through the existing IPA screen after current source matching. Existing outbox acknowledgement/pending/conflict labels retained. Other Listening activity is outside this ledger. |
| Writing / Speaking | Existing study destinations | No reliable stored completion/checkpoint contract found. Module details show unavailable/empty states and a link to existing materials. No percentage or resume is invented. |
| AI path | Existing `/ai/tools/agent` status | No confirmed-path API; stage goals/progress/next lesson/reasons and adjustment are unavailable. |

`MaterialProgressRepository` is a read projection over those stores. Overview
and module calculations never download catalog word payloads. Denominators are
explicitly the tracked local scope, **not the full catalog or an AI plan**.
Unknown/legacy counts remain unknown. Local history is not proof of current
catalog approval: only the selected vocabulary topic is fetched and rechecked
through the existing publication gate, again at every resume. Missing binding,
revocation, source mismatch and network failure cannot unlock study.

The existing UserDeckProgress envelope now optionally holds title, lesson UUID,
collection, content word IDs and last-viewed word ID. This is compatible with
old local records, not a Supabase migration. A cursor save does not record an
answer, study day, streak or completion. Explicit persisted responses count
distinct actual word IDs; correctness/self-rated mastery stays separate. A last
card answer after skipped cards cannot finish the deck. The session returns to
an unanswered card instead of displaying a false completion state.

Checkpoint restoration uses stable word ID; if that word was removed, the UI
explicitly reports restarting at current content. Per-topic details re-count
only word IDs in the current allowed payload. Old max-index completion counts
are not converted into verified answered counts or deleted.

Review due counts deduplicate word IDs from existing scoped card stats. The
old ledger cannot distinguish first study from SRS review today, so that exact
metric is **unknown**; a separately labelled interaction count is available.
SRS reviews never add completed lessons. Vocabulary completion is not mastery.

IPA `load(synchronize:false)` reads the existing local cache without remote
fetch, write or pending-outbox sync. Existing practice keeps the default sync
behavior. The progress center does not silently synchronize data just to render.

## Verification

- Initial focused4-file run17 PASS: new projection/count/security tests, new
  screen flow/privacy/error/large-text checks, existing flashcard entry and IPA.
- Updated app-font390×844 visual run7 PASS /3s. Four fixture captures inspected:
  overview, module, topic, existing study screen.320px/2× light/dark checks pass.
- Whole Flutter analyzer clean /66.4s at its recorded revision; final subsequent
  checks/build/native receipt will be appended below.
- Initial capture run stalled in test-zone image capture; moved rendering/PNG
  work to runAsync and reran successfully. A temporary invalid tooltip parameter
  on OutlinedButton was fixed before the passing visual run.

No mock data is used by production UI. Synthetic fixtures and screenshot
artifacts remain local in `scratch/material-progress-*.png`. Native evidence,
remote integration and owner acceptance are distinct from these widget checks.

No Cloud migration, RLS/schema change, pending-content activation, provider
request, fake score/history, Git publication or deployment is part of this work.
The previous full-suite557-failure baseline is not waived or claimed fixed.

## Final local checks and APK — 2026-12-17

Fourteen-file combined Flutter regression: **108 PASS /31s**. Includes projection,
read-only IPA cache, persisted responses, scoped storage/account switching,
publication revocation, four-screen flow, stable-ID reorder/browse behavior,
exact IPA attempt restoration, existing Flashcard modes, route recovery and
concurrent frozen Tutor UI. Final whole analyzer clean /27.5s, diff check PASS,
working-tree secret scan zero findings. These are selected regression results;
the historical failing full suite was not rerun or declared fixed.

Debug APK build PASS /90.5s, with the existing Android SDK XML-version warning.
All261 Dart library hashes unchanged during build, including frozen Tutor UI.
APK SHA256 `9136f332d72a59ca835966843469a83285594bcc0ad7c69bfb2abb30b0cb6a16`.
`adb install -r` SUCCESS on emulator-5554. Launch `am start -W` returned
`Status: timeout /WaitTime12589ms`; this is not a successful launch-timing check.
Native foreground/UI observations are recorded separately after actual checks.

The shared ADB server was unresponsive even with approved external access.
Verified listener25396 was the Android SDK adb.exe; restarted only that server
and emulator-5554 returned online. Emulator/app storage and session were not
reset. No fake answers, progress completion, provider request or Cloud write
was performed for smoke verification.
