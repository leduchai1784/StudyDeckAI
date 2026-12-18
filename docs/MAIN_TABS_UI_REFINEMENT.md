# Four main tabs: UI refinement — 2026-12-18

Owner prioritized Home, Learning, AI and Profile before other screens and asked
for less purple. This batch extends the accepted direction of the local Home
refinement, without changing service logic, routes, account data or phase status.
Home's source remains at its previous checked revision; it is included in the
combined navigation/layout checks.

Design: neutral surfaces with small contextual accents, clear section headings,
one primary action where applicable and consistent card edges. Existing purple
`#5145E5` remains the brand/action accent. Existing white/gray surfaces, dark-mode
roles, BeVietnamPro typography and semantic skill colors remain centralized.
No new palette, font dependency, gradient or decorative animation was introduced.

- Learning: IELTS card now uses the same neutral surface/border as the catalog;
  skill colors stay on small icons. Added the persistent “Tìm học liệu” input
  label; existing search, routes, filters and empty-state reset are retained.
- AI: neutral Tutor card, aligned card margins and shared section rhythm. When
  unavailable, its existing status appears before the action and the header copy
  reflects that state. Existing availability gates, connection-check action and
  unavailable Agent/recommendation/evaluation labels are preserved. No provider
  request was made for this UI work.
- Profile: neutral identity/target cards and library icons. Streak/completion use
  the same small amber/green accents as Home. Target editing, real counters,
  history, disclosure of unverified level and storage behavior are unchanged.
- All tabs: shared `LearningSection` typography/spacing; neutral bottom-bar
  background and selected pill, with existing selected icon/label color and
  native selected semantics. Tab switching and Back behavior are unchanged.

Skills used: `frontend-design` for the visual plan and critique;
`ui-ux-pro-max` for Flutter adaptive layout/TextScaler and text-contrast guidance.
Its local searches returned matching Flutter layout/large-font guidance and UX
contrast guidance (4.5:1 normal text). Pro-rules/critical checks were reviewed.
Existing owner spinner-only requirements take priority over generic skeleton
suggestions. No global theme regeneration was needed for this bounded refinement.

Verification:

- Final seven-file existing regression: **112 PASS**, 26s. Home action priorities,
  Learning tile destinations/search, Profile target picker/counters, AI unavailable
  handling, route recovery, tab Back behavior and enlarged layouts are covered.
- `flutter analyze --no-pub`: **No issues found**, 10.5s.
- Local ignored visual harness: **6 PASS**, 4s. Switched through all four real
  tab navigation branches in light/dark mode at 390×1120; also 375×844 and
  844×390 with 2× text, reduced animations and simulated safe-area insets.
  Eight screenshots were captured; layout/palette inspected. Home/Profile content
  is explicitly synthetic fixture data, never account records or real progress.
- Four changed Dart files: format check 0 changes; diff whitespace check passed;
  working-tree secret scan **0 findings**.

Logs/captures remain ignored as `scratch/main-tab*`. This is local UI verification,
not full-suite, TalkBack/device settings, real-account four-tab traversal or
phase acceptance.

Android update: `flutter run --no-pub --no-resident -d emulator-5554` exited 0;
debug build 50.8s, installation 3.1s, file sync 3.4s. Follow-up PID 17024,
`am start -W` Status ok/10ms and MainActivity foreground confirmed. App storage
and session retained. This verifies installation/launch, not authenticated native
navigation of all four tabs. No live provider request, Cloud mutation or reset.
