# Equal survey cards and practice-priority grid — 2026-12-16

Owner asked Codex to continue the right-hand Antigravity session's survey
layout task. Live session and `.agents/coordination/hub_modules_audit.md`
confirmed it stopped at planning because of quota, before source edits, at
`5ca6b54`. This bounded UI-01/QA-01 continuation keeps four questions, existing
answer codes, draft/navigation/auth behavior, theme and fonts.

## Implementation

- `lib/shared/widgets/survey_step_layout.dart`: sibling cards use a shared
  minimum height measured from their actual title/subtitle typography, available
  width and system text scaling. Longer content grows the whole group. Compact
  spacing applies to all four questions below 900 logical pixels of available
  height; goal subtitles retain their existing accessibility hints there.
- Practice priority uses three two-column rows for the six skills, followed by
  the full-width seventh choice. The grid needs at least 280 logical pixels
  after accounting for text scaling; narrower/larger-text layouts use a vertical
  list. Scrolling remains available for small screens, notices and enlarged text.
- `test/features/onboarding_goal_layout_test.dart`: all four real questions,
  real Be Vietnam Pro fonts, light/dark, safe areas and 360×800 / 390×844 /
  412×915. Checks full labels and Continue initially visible, zero scroll extent,
  minimum 48px targets, equal card heights and the final full-width grid choice.
  Additional 280/320px, 200% priority cases check vertical fallback and reachability.
- `test/features/entry_sizing_test.dart`: existing 32 screen/text-scale cases now
  assert the owner's equal-height requirement instead of natural unequal heights.

## Verification status

Initial run: 53 PASS / 4 FAIL. All failures were 360×800 goal/level scroll extent
of 4–8px, resolved by removing the compact trailing spacer while retaining page
padding. Subsequent four-file survey/draft/responsive regression: 122 PASS.
Final four-file regression **124 PASS / 0 FAIL, 9s**; real-font raster capture
**7 PASS, 3s**. Inspected goal, level and priority images at 390×844. Analyzer
**No issues found, 64.8s**; formatter and diff checks PASS; working-tree secret
scan **0 findings**. Logs/images remain private in ignored `scratch/agy-survey-*`
and `scratch/entry-equal-cards-*.png`.

Stable layout source SHA256:
`4d53eb90567d50d1e6bd76e3eee60bd97288e2b5b320d4f426561451b33b225b`.
Release APK build **PASS, 83.0s**, `build/app/outputs/flutter-apk/app-release.apk`
(62.4 MB), using the existing signing configuration. Source hash above is
unchanged after build. No install performed. Widget/raster evidence does not establish
native-device or OAuth/Cloud-save acceptance. No Cloud, provider, data or
phase-acceptance change. Antigravity is quota-blocked; no independent second
review of this continuation is claimed. Shared summary documents remain owned
by the existing peer; this report and the Flutter report are the handoff.
