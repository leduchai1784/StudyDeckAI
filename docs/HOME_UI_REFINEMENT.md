# Home visual refinement — 2026-12-18

Owner selected Home as the first screen to optimize, then explicitly requested
less purple. This is a bounded presentation change; no phase expansion.

Design direction: the next learning action stays first, followed by actual daily
metrics and existing learning shortcuts. White/gray surfaces carry the content;
purple identifies the primary learning button. Green marks completion/review,
amber marks the learning streak and today's activity. Keep the existing
BeVietnamPro type roles, 20px card padding and responsive shared layout.

Palette reuses existing tokens: primary `#5145E5`, surface `#FFFFFF`, background
`#F8F9FC`, text `#191936`, green `#166534` on its existing pastel container and
amber `#92400E` on `#FDF1DD`. Theme-derived surface/text roles adapt to dark mode.
The distinguishing visual is a quiet activity card with one clear primary CTA,
rather than a large saturated panel. No global brand/theme token changes.

`HomeFoundation` now uses a neutral next-action card, neutral goal/time labels,
avatar and secondary shortcuts, with small green/amber metric icons. Sections
use clearer distinct headings. Empty goal/time rows no longer reserve a gap;
the redundant secondary catalog action is omitted when the primary action
already opens the catalog. First-lesson selection, continuing/review priority,
route payloads, refresh, data reads and all account/security gates stay intact.
No progress, scores or recommendations are invented.

Verification:

- Existing Home priority, main-tab presentation and shared foundation tests:
  **64 PASS**, 8 seconds. Includes six start-action branches, 320/390/800 widths,
  enlarged text and existing semantics/navigation checks.
- `flutter analyze --no-pub`: **No issues found**, 11.2 seconds.
- Ignored local visual harness: **2 PASS**, 2 seconds; light/dark screenshots
  rendered with bundled fonts and inspected. Named learner, goal/counts in those
  screenshots are explicit synthetic fixtures, never production records.
- Changed Dart file formatted, exact diff whitespace check passed, secret scan
  **0 findings**. Calculated existing light-mode primary button contrast 6.30:1
  and muted text on white 4.83:1; this is not an exhaustive accessibility audit.

Debug APK built (32.8s), installed on emulator-5554 (5.1s), files synchronized
(2414ms). `flutter run --no-resident` exited 0 but printed “Lost connection to
device” after sync. Follow-up ADB confirmed a live app process (PID 16053),
`am start -W` Status ok (14ms) and MainActivity foreground. No storage clear,
logout, deliberate learner-data write or Cloud action. Native Home visual/data
traversal remains unverified; screenshots above render local fixture UI.

Logs/screenshots remain ignored under `scratch/home-*`. Full-suite, native Home
traversal, live-account metrics and phase acceptance are outside these checks.
