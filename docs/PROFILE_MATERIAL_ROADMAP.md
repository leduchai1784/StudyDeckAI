# Profile — Lộ trình & học liệu, 2026-12-16

Superseded2026-12-17: owner rejected the directory approach and requested a
personal material-progress center. Current implementation, four-screen flow
and actual data/verification limits: [progress center](MATERIAL_PROGRESS_CENTER.md).
The remainder below is historical evidence for the replaced screen.

Owner requested designing this destination in Profile. Previously its library
row switched to the Learning tab. It now pushes `/profile/roadmap`, preserving
the return path to Profile. Existing Learning/catalog screens remain shared.

The page uses the actual primary purple, existing typography, semantic green,
purple and amber accents, and a connected three-stage rail: build foundations,
practice skills, and review. Each stage opens existing CEFR/grammar/IELTS/skill,
personal-deck or Quiz-history destinations. Stages explain a study approach;
they are not prerequisites, evaluated levels or a generated personal plan.

The saved-material section reads favorite IDs, custom decks and completed deck
records through `FlashcardProgressService`. Counts are local, account-scoped,
and labelled as such. Empty/error/loading/retry states are explicit. Returning
from a destination refreshes counts. UserScope lease changes immediately hide
old counts; stale async results cannot repopulate the page.

Files: new `lib/features/profile/screens/material_roadmap_screen.dart`, one
Profile row callback and additive import/route in `user_routes.dart`. No content
approval, learning algorithm, backend, storage schema or provider change.

Validation: **21 tests PASS / 9s** across new `material_roadmap_test.dart` and
existing `navigation_completion_test.dart`. Covers actual Profile-to-roadmap
route and Back, real saved counts/account switching, destination return refresh,
and full-page scrolling at320px/2× text in light/dark modes. Initial checks found
hidden ListTile ink surfaces and intrinsic-height overflow at large text; both
were repaired before the passing run. Formatting applied to changed Dart files.
Whole-project `flutter analyze --no-pub`: no issues /26.0s. Diff check PASS;
working-tree secret scan zero findings. No phase DONE.

Debug APK build PASS /24.9s;258 Dart library hashes unchanged during build.
APK SHA256 `413ad6dac674b1a94d554a2e2d053e16d6fc5c6b937900db6bfdee52498594a6`.
Installed with `adb install -r` SUCCESS on emulator-5554; existing account/data
preserved. Actual Profile library entry opened the new page. Top hero, all three
stages, skill chips, and saved-material section visually inspected while scrolling.
Native dark mode, enlarged text/account switch and every destination were not
individually exercised; those checks above are local widget evidence. Private
screenshots in `scratch/material-roadmap-native-*.png`; no learner data published.
No Cloud mutation, provider call, rating, completion or storage reset performed.
