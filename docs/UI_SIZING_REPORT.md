# Global UI sizing report

Status: IMPLEMENTED / LOCAL_VERIFIED; named emulator fixture states DEVICE_VERIFIED. Overall acceptance PARTIAL pending owner review and wider verification stated below. [Root-cause audit](UI_SIZING_AUDIT.md). The owner explicitly authorized the global sizing repair while preserving the existing design language and all business boundaries. Main phase acceptance is unchanged. [Resume checkpoint](UI_SIZING_CHECKPOINT.md).

Implemented: AppDimensions in the existing theme; existing compact/mobile/tablet/expanded breakpoints; shared icon/card/logo/avatar/button/input geometry; Welcome viewport-fill/scroll behavior; Theme.of(context).textTheme in ordinary feature UI; bounded retained screen bodies; content-height study-mode/IPA/criteria grids; wrapping control labels and consent links. No palette/font/framework/dependency, route, auth callback or data contract change.

## Prompt conformance recheck — 2026-12-14

Rechecked the original 15-section request against current source, actual test definitions and runtime capture inventory, including a fresh visual comparison of the saved Welcome pair. This was a review; no new Flutter test run or application source change was made. The previously passing 1161 tests are a whole-suite count, not 1161 distinct screens or proof of complete prompt acceptance.

| Requested section | Evidence / remaining scope |
|---|---|
| 1. Bounded sizing repair | Implemented presentation changes; current brand/design language retained. Owner visual acceptance pending. |
| 2. Read source and reuse | Inventory and shared implementations recorded; existing theme/responsive/component system extended. |
| 3. Scaling/root-cause audit | Mechanisms and retained exceptions documented. DPR and logical viewport metadata exist for two emulators. |
| 4. Global dimensions | AppDimensions and theme minimum constraints implemented. This does not prove every interactive instance meets its target in every state. |
| 5. Typography | Canonical TextTheme remains 12–36dp with documented content exceptions. Cross-screen visual hierarchy still needs wider manual acceptance. |
| 6. Responsive architecture | Existing breakpoints and 960/640 bounds reused; no global viewport scale or new framework. Wide-bound test covers the shared primitive, not every screen at expanded width. |
| 7. Welcome first | Shared natural-height cards, 48dp logo, scrollable viewport-fill layout, flexible CTA placement and login preserved. Dedicated 8-size/4-scale/DPR matrix and runtime comparison available. |
| 8. Entire application | Source changes span the named feature families, but all screen/state combinations are not verified. Native splash runtime scale and detailed Quiz/Test/Result states remain incomplete acceptance coverage. |
| 9. Shared components | Existing controls/layouts normalized. Tap-target semantics checked for LearningOverview; no claim that this checks every shared component instance. |
| 10. Responsive testing | Requested sizes/scales exercised for selected views. Legacy matrix covers 17 views. Bottom navigation has a separate four-width/2x test, not the full 8x4 matrix. Keyboard/SafeArea matrix covers CreateFlashcard only; login/chat/writing native keyboard interactions remain unverified. DPR varies in matrices but is not a complete cross-product for every view. Overflow exception checks do not establish absence of all visual ellipsis, clipping or horizontal scroll. |
| 11. Runtime visual evidence | 29 matched Pixel 7 pairs and 29 Pixel 9 enlarged-text captures. No Pixel 9 baseline; no complete runtime image matrix for all eight viewports or all screens. Metadata is stored per image. |
| 12. Regression checks | Final source analyze and 1161 tests passed; diff check passed. These checks do not close the visual coverage gaps above. |
| 13. Business boundaries | Presentation scope preserved; no auth/routing/data/API/Supabase implementation change by this task. |
| 14. Reports | Audit, report, checkpoint, inventories and dimension documentation saved. |
| 15. Direct source repair | Implemented, and final normal APK installed/launched on Pixel 7. Complete global visual acceptance remains PARTIAL. |

Required follow-up for full prompt acceptance: expand targeted sizing assertions and visual inspection to uncovered Quiz/Test/Result/content states; verify keyboard, SafeArea and navigation overlap in the actual login/chat/writing flows; verify native splash at runtime; finish cross-screen typography/alignment review on the requested compact and tablet layouts. Use existing local fixtures for automated UI testing only; do not invent production learning data or bypass unavailable AI features to obtain screenshots. Physical devices/iOS/web and assistive technology remain additional unverified limits, not automatically new scope requirements from this review.

## Root causes and repair

### Follow-up: Login/consent and Start flow — 2026-12-14

Owner clarified that the Login/terms sheet and Start -> survey -> summary branch still looked uneven. Login used a manually composed row for policy consent and CheckboxListTile for age consent, giving different alignment and vertical behavior; policy links inherited primary-button padding and broke into widely spaced fragments. The Google button retained a local 48dp minimum overriding the theme's 52dp role. Survey options had independently varying content heights and vertically centered icons; the progress Wrap shrank to content width and centered its label group; summary used a different heading role and vertically centered short content.

Both declarations now use the same top-aligned checkbox/text composition. Policy links retain 48dp touch height and system text scaling with 4dp horizontal padding; age text still toggles its checkbox. Google inherits the 52dp minimum and uses the existing 20dp icon role. Responsive page padding is reused. Existing declarations, consent conditions, OAuth callbacks and submission/navigation logic are preserved.

SurveyStepLayout measures actual title/subtitle text at the current constrained width, locale, direction and TextScaler to establish a shared **minimum** card height per option group. This keeps vertically repeated choices equal while permitting growth; no fixed pixel height, line limit or font reduction is introduced. Icons/radios and text begin at a consistent top inset. Progress metadata uses full available width, header-to-question spacing is 24dp, and summary uses the same headline role and top alignment. Existing shared survey screens reuse this change.

Added entry_sizing_test.dart: 32 viewport/scale cases, each exercising all three Login entry variants, consent-only mode and a varied long-text survey group. Assertions check checkbox/text alignment, 48dp targets, Google minimum 52dp, option dimensions and 12dp option gaps. Existing login behavior regression remains intact. Focused tests **162 PASS**, analyze **no issues**; complete suite and runtime capture results are recorded in the latest checkpoint. Integration captures now also include each survey step and both actual policy sheets. Earlier captures/test counts below describe earlier source revisions.

Final current-source results: full suite **1226 PASS**, final analyze **no issues**, normal build exit 0, runtime fixture harness **1 PASS**. Saved 34 runtime images/metadata under screenshots/ui-sizing/after/entry, including all survey steps and both policies. Inspected [Login](screenshots/ui-sizing/after/entry/auth_returning_user.png) and [survey](screenshots/ui-sizing/after/entry/onboarding.png). Normal APK restored on Pixel 7 with install -r, launched successfully, and copied back to the standard artifact path. Owner requested shorter turnaround; no further checks are running.

### Follow-up: sibling-card symmetry — 2026-12-14

The owner requested repair of uneven paired and vertically repeated UI. Confirmed cause: LearningGrid used Wrap, which gave neighboring cards independent heights; long labels on Home/Profile produced uneven lower edges. StitchBentoCard also carried a 12dp list margin inside grids, making the visible vertical gap 28dp versus the 16dp horizontal gap.

LearningGrid now groups its existing responsive columns into content-height rows, using IntrinsicHeight and stretched children to match sibling heights without fixing a pixel height. A final incomplete row retains normal column widths and left alignment. One-column layouts remain natural-height. This updates all nine grid call sites, including Home/Profile stats, Learning/AI cards, study modes, IPA, speaking criteria and personal-deck actions. StitchBentoCard keeps its existing list margin by default and accepts an explicit margin; the three grid callers use zero so the grid alone owns its 16dp gaps. No theme, content or navigation changes.

Added `test/features/symmetric_grid_test.dart`: 32 size/text-scale cases for paired widths/bottom edges, 16dp row/column spacing, odd final rows and long Vietnamese labels; one additional Bento test checks visible spacing and equal sibling heights. Verification results and installed APK status are recorded in the current checkpoint. Earlier screenshot sets document the previous sizing pass and do not certify this follow-up source revision.

Current follow-up verification: focused suite **763 PASS**, complete `flutter test --no-pub -r expanded` **1194 PASS** (exit 0, `scratch/ui-sizing-symmetry-full.log`); `flutter analyze --no-pub` **no issues**, exit 0 (`scratch/ui-sizing-symmetry-analyze-final.log`). The new 33 tests account for the increase over the earlier 1161-test source. Normal APK generation completed despite the existing Android SDK XML-version warning emitted on stderr; PowerShell reported exit 1 for that warning, while Flutter printed Built APK, and installing that artifact succeeded. Runtime fixture captures and final normal-app restoration are documented in the checkpoint.

Follow-up runtime harness: **1 PASS**, 29 screenshots/metadata saved separately under `screenshots/ui-sizing/after/symmetry`, Pixel 7 DPR 3.5/text scale 1.0. [Home](screenshots/ui-sizing/after/symmetry/home.png) confirms equal-height stat cards. These use synthetic test identity/local transport. Restored the saved normal APK with install -r (Success) and launched normal MainActivity (Success). No app-data clear or account mutation. The tables below retain the earlier global-pass results; the follow-up evidence above supersedes their source revision for affected grids.

No ScreenUtil/whole-screen viewport scaling was present. Physical screenshot dimensions were sometimes confused with logical UI size: Pixel 7 DPR is 3.5 and Pixel 9 DPR is 3.0. Actual problems were inconsistent inline typography/icon geometry, fixed short text/control heights, text-card aspect ratios, unconstrained tablet bodies, shrinking FittedBox labels and metadata/action rows without a wrapping strategy.

AppDimensions extends the existing theme with icon/container/avatar/logo/button/input/navigation roles. It does not change the palette, TextTheme scale, Be Vietnam Pro, AppSpace, AppRadius, LearningArea or Material 3. See the [used dimension contract](../design-system.md#component-dimensions-logical-pixels). Existing breakpoints gained compact=360; mobile/tablet thresholds remain 600/1024. ResponsiveContent extends the existing responsive utility and shares LearningPage's 960/640 bounds.

Welcome is the sizing reference: 48dp logo, inherited headline/body/title roles, the same naturally growing feature-card component with 48dp icon containers and 16dp padding, consistent section gaps and a minimum-safe-viewport column. A flexible gap puts CTA near the bottom when content fits; SingleChildScrollView exposes it when content is taller. Login and survey actions/callbacks remain intact. The intermediate sliver version failed existing login-scroll behavior and was replaced rather than weakening its test.

Ordinary UI uses Theme.of(context).textTheme. Controls grow above minimum dimensions; button/input/modal radii use existing canonical roles. Study modes, IPA and criteria cards use content-height LearningGrid. Metadata and action groups wrap rather than shrinking type. Question tiles retain deliberate grid geometry with accessible minimums. Consent links use normal wrapping Material buttons, avoiding both inline WidgetSpan double scaling and an explicit noScaling child; checkbox/policy/auth logic and wording are preserved. Policy sheets scroll title/content/action together on small screens.

## Changed scope and files

The source inventory covers all 138 Dart files under lib/features, lib/shared and lib/app. **81 source files differ from this task's starting tree**, including the sibling-symmetry follow-up and inherited files further adjusted for sizing. [Exact paths and source comparison](ui_sizing_summary.json), [baseline](ui_sizing_before.json), [current inventory](ui_sizing_after.json). Source hashes distinguish the task baseline from earlier uncommitted UI work; no earlier changes were discarded.

| Area | Concrete changes / evidence |
|---|---|
| Theme/shared/responsive | AppDimensions, existing breakpoints, ResponsiveContent, card/button/logo/back/navigation/input dimensions; inherited text theme |
| Welcome/onboarding/survey/auth | Viewport-fill Welcome and shared feature cards, adaptive page padding/logo, naturally growing labels and consent links; existing callbacks/routes retained |
| Home/AI Center/Profile/Settings | Shared foundation geometry, inherited typography, consistent profile avatar diameter, bounded retained bodies; unavailable features stay unavailable |
| Vocabulary/Flashcards/Grammar | Control minimums, study-mode content grid, wrapping titles/metadata/actions, question-tile geometry, typography/width bounds |
| Listening/Speaking/Reading/Writing | Catalog/list/practice/result presentation roles and width bounds, wrapping metadata/actions, IPA/criteria natural-height grids, readable control labels |
| Dialogs/sheets | Scrollable sign-out dialog/policy sheet, accessible labels/close controls, minimum question/navigation targets |
| Native splash | Existing actual logo assets/Android density configuration retained; no regenerated splash or asset redesign |

No diff in lib/app/routes, lib/core, lib/services, lib/models, supabase, backend, pubspec.yaml or lib/app/app.dart was introduced by this task. No dependency, API, state management, data contract or routing/authentication workflow changes. Result/prompt/scoring models and learning data are unchanged.

Same lexical inventory scope before → after: fixed numeric dimension expressions **2396 → 845**, inherited-theme references **343 → 542**, AppDimensions references **0 → 432**, FittedBox **19 → 1**, text-card aspect ratios **4 → 0**. These counts include valid geometry/line-height expressions and are not defect totals or conformance percentages.

## Responsive verification

| Check | Executed result |
|---|---|
| `flutter analyze --no-pub` | No issues, exit 0 on current source after final progress-row correction |
| `flutter test --no-pub -r expanded` | **1161 PASS**, exit 0 on current source, including the keyboard matrix and final progress-row correction |
| Legacy matrix | **544 PASS**: 17 catalog/list/practice/modal initial-state views × 8 sizes × 4 scales; included in full suite |
| Welcome/Survey/dialog/policy/max-width | **129 PASS**, included in full suite; Welcome varies DPR 1 and 3.5; explicit 1440dp width test checks 960/640 caps |
| Keyboard/SafeArea form matrix | **32 PASS**, separate run and included in final full-suite rerun; 280dp keyboard + 24dp safe areas at DPR 2 |
| Final DeckList matrix | **32 PASS** after the final progress-row correction, all requested sizes/scales |
| Pixel 7 Pro emulator harness | **1 PASS**, DPR 3.5, text scale 1.0; 29 after screenshots + metadata |
| Pixel 9 Pro emulator harness | **1 PASS**, DPR 3, text scale 1.5; 29 after screenshots + metadata |
| Source secret scan | 0 findings in scanner scope |
| `git diff --check` | PASS, Git LF/CRLF notices only |

Sizes: 320×568, 360×640, 360×800, 375×812, 390×844, 412×915, 430×932, 800×1280. Text scales: 1, 1.3, 1.5, 2. Catalog/Grammar/Flashcard/foundation matrices were expanded rather than deleting or weakening assertions. The two earlier full-suite failures (Flashcard sheet header overflow and Welcome login scrolling) and two policy-sheet matrix failures were corrected and then covered by passing reruns.

Detailed logs are Git-ignored under scratch/ui-sizing-*.log. Full suite and affected matrices are automated UI/local evidence, not real backend/provider/recording acceptance. The final two-line DeckList change restores a full-width progress row after screenshot review found adjacent labels; no font size or business logic was changed. Its 32-case matrix passed, then both emulator capture runs were refreshed and PASSed on final source (scratch/ui-sizing-pixel7-current.log and scratch/ui-sizing-pixel9-current.log).

## Runtime screenshots

[Capture index and commands](screenshots/ui-sizing/README.md). Pixel 7 before/after have **29 exact viewport/DPR/text-scale matched pairs**, validated from per-image JSON. Physical 1440×3120 = logical 411.43×891.43 at DPR 3.5, text scale 1.0. Pixel 9 images are separate: physical 1280×2856 = logical 426.67×952 at DPR 3, actual scale 1.5. They are additional-device evidence, not same-viewport before/after pairs.

Reviewed Welcome, catalog, settings, Home and Flashcards runtime captures. At enlarged text, cards become taller and grids reduce columns; vertical scrolling is expected. No mockup or generated visual replaces runtime evidence. The harness uses synthetic test identity/local transport; no real user session or production progress was fabricated or copied into documentation.

## Preserved geometry and limits

Retained fixed geometry: divider/progress thickness, drag handles, circular affordances, actual image/media proportions, recording control/pulse geometry, game canvas/letter-tile FittedBox and large learning-headword/IPA/timer emphasis. Reading font controls remain an explicit user content preference; system text scaling still applies. Layout-only header/grid sizing derived from text scale is not a second whole-app scale factor.

Unverified: physical devices, iOS/web render paths, TalkBack/VoiceOver, native microphone/audio upload/playback, exhaustive result-state/native keyboard interactions and real backend/OAuth/provider acceptance. Initial-state fixture matrices and two emulator runs do not establish every screen/state on every device. Native splash launch scale was inspected via existing configuration, not regenerated or physically certified.

2026-12-14 handoff check: the final normal-entry APK build succeeded, and scanning that exact APK returned 0 findings. Markdown validation checked 748 local links with none missing; `git diff --check` passed. The previous final installation was interrupted, so installed-build verification was still pending when the owner reported seeing no change. ADB initially listed no devices; the owner identified Pixel 7 Pro as their target. Opened its existing AVD and installed the final APK using `install -r` (Success). Restarted normal MainActivity and inspected its Home runtime screenshot; the existing session was preserved. Android reports lastUpdateTime 2026-12-14 07:19:29. Pixel 9 is not connected and final normal-APK restoration on that AVD remains unverified. See [current checkpoint](UI_SIZING_CHECKPOINT.md). Overall phase/task DONE is not asserted; owner acceptance remains separate. No commit, push, Cloud mutation, provider request or deployment occurred.
