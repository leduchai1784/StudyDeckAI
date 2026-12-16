# CEFR / IELTS flashcard entry — 2026-12-16

## Resumed build and native check — 2026-12-16

Owner requested completing the easier task first, sequentially. Fresh bounded
approval and production-route widget tests: **10 PASS / 7s**. Service SHA below
is unchanged. `flutter build apk --debug --no-pub` PASS / 55.5s; all257 Dart
library hashes unchanged during build. APK SHA256:
`a51e6804e2b300151f921ad2a4bbe6c308ac79f3a6caeae3a0afab4817a8dfa1`.
`adb install -r` SUCCESS on emulator-5554; existing session restored to Home.

Native observation: Learning → CEFR → A1 shows40 words and enabled **Học bộ thẻ**;
opens the existing card screen at1/40 (Young), and tapping flips to its real
definition/example. Learning → IELTS → Education & Learning shows20 words and
opens the same screen at1/20 (absent). No rating, completion, bookmark, audio
request, account reset or Cloud mutation was performed. Screenshots remain
private in `scratch/catalog-flashcards-*.png`. This establishes bounded Android
navigation/card presentation only; native resume, every deck, audio and learning
result persistence were not exercised. Existing widget resume coverage remains
local fixture evidence. Whole-project analysis was not rerun for this unchanged
source. Scoped diff check PASS; working-tree secret scan zero findings.

This supersedes the pending APK/native-entry wording in the historical checkpoint
below. The prior audio agent is absent; the verified current occupant explicitly
reported a new session and no slot ownership. Only the build/install slot was
used under the owner's sequential instruction; audio source claims were kept.
IPA audio recovery remains a separate unfinished task. No phase DONE, Git
publication or additional Cloud approval is inferred.

IMPLEMENTED / LOCAL_VERIFIED / public catalog INTEGRATION_VERIFIED. Owner asked
to put the flashcard interface already in the code into CEFR and IELTS. This
reuses the existing screen and routes; no new phase or trusted AI/assessment
capability is opened.

The path is Learning → CEFR or IELTS → choose a level/topic → **Học bộ thẻ**.
`IeltsTopicScreen._study` already passes the selected words and saved study
position to `/flashcard-review`, which renders `FlashcardReviewScreen` and
`FlashcardStudyCard`. That shared path serves both merged CEFR and IELTS topics.

The missing link was eligibility: source envelopes still say pending even
though the owner-approved, cleaned vocabulary rows are approved on Cloud.
`CloudLearningCatalog._fetchVocabularyTopic` now reads the current review state
from public server-owned vocabulary rows, bound by lesson ID and explicit
original-ID/UUID mappings. It queries only the selected words in batches of at
most 100. Missing/duplicate/invalid bindings or responses cannot unlock study;
network errors surface through the existing loader retry UI. A missing review
row remains pending. Rejected source content is not promoted. Legacy fixtures
without bindings keep their existing preview behavior.

The topic becomes study-eligible only when all selected words are approved.
Merged CEFR remains a preview if either source is still pending. Source review
flags are preserved as `source_review_status` in the in-memory display mapping;
no source files, Cloud payloads or review decisions are rewritten. Approved
topics recheck current decisions on reopen instead of treating a cached approval
as permanent. The page/cache bounds and stale-release checks remain intact.

The existing study screen, flip animation, exercise modes, deck IDs, resume
index, account-scoped progress and self-rating behavior are reused. No new
learning-history schema, global due-card resolver or server progress sync was
added. Local self-rating remains distinct from trusted assessment scores.

## Actual checks

- New approval transport suite: 8 PASS. Covers approved IELTS, merged CEFR,
  pending/rejected/missing approval, revocation with unchanged release,
  mismatched bindings and failed review requests.
- New widget/navigation suite: 2 PASS. Uses the actual production flashcard
  route and existing study/card widgets for CEFR and IELTS. Verifies exact
  selected IDs, saved resume index, actual card flip, and return to topic.
- Existing paging/preview suites: 20 PASS in the initial selected run. The
  initial new fixture tests failed because the mock HTTP responses lacked
  request metadata required by the SDK; that fixture was fixed and all 8 new
  tests passed in the bounded rerun. No production fallback was added.
- `flutter test --no-pub test/unit/catalog_flashcards_live_test.dart
  --dart-define=LIVE_CATALOG_READ=true`: 1 PASS / 57s. Real public read of every
  merged CEFR level and every IELTS topic: CEFR counts40/120/214/80/30/30,
  total514; IELTS19 topics/380 complete approved words. All selected topics
  return study-eligible. No account/provider request or Cloud write.
- `flutter analyze --no-pub lib/services/cloud_learning_catalog.dart
  test/unit/catalog_flashcard_approval_test.dart
  test/unit/catalog_flashcards_live_test.dart
  test/features/catalog_flashcard_entry_test.dart`: no issues,11.9s.
  This is a scoped analyzer result, not a whole-project analyzer claim.
- Changed Dart files formatted; scoped diff check PASS and working-tree secret
  scan zero findings. Service SHA256:
  `3802b1a36e8e3357d85c4cdfe5ac6634ef77203f35a36f1f22166628078d6d8f`.

## Build/device and coordination limit

APK rebuild/install and native CEFR/IELTS traversal are pending. The concurrent
IPA/audio agent owns `tts_service.dart`, the IPA playback block, and the
build/install slot. Its last state is START/slot held. The coordination rule is
“Do not run duplicate full suites, builds or emulator installs concurrently”
([local agreement](../.agents/coordination/README.md)). Live names are absent and
the inherited pane ID is stale, so no guessed peer routing, interruption,
renaming, replacement or concurrent build was attempted.

Only `cloud_learning_catalog.dart` and three new focused test files are changed
by this request; this report and own local coordination state record the work.
Peer-owned UI/audio/routes/shared summary documents were preserved. No Cloud
mutation, Git commit/push, storage reset, provider request or phase DONE claim.
The installed APK has not yet been certified to contain this connection.
