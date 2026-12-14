# UI consistency audit

Owner-requested presentation-only scope, based on main `63fb01d`. Existing `test/anh` reference images are untracked and preserved. Phase 2 remains active/PARTIAL; no phase acceptance, Cloud or auth change is part of this work.

Canonical reference: root [design-system.md](../design-system.md), Phase 5 section only. Historical v1 is not applied. Keep Material 3, Be Vietnam Pro, primary #4F46E5, current Light Mode and four tabs.

Baseline rerun: `python tool/audit_phase5_ui.py` reports 56 screen files, 49 literal routes; historical action classifications 38 KEEP/11 RESTYLE/3 REFACTOR/4 BLOCKED are retained for traceability, not current conformance claims. Fresh expanded scope (feature screens/widgets and shared widgets) counts **2252 Color/Colors, 983 TextStyle constructors, 95 BoxShadow**. Machine-readable baseline: [counts](ui_consistency_before.json). These scope counts differ from historical screen/theme-only counts and are never presented as comparable counts without the same scope.

Baseline `flutter analyze --no-pub`: clean. `flutter test --no-pub -r expanded`: 178 PASS. Test-only emulator harness passed before source edits; first run did not retain screenshots due to default test-runner uninstall. Reproduction uses `--no-uninstall` and explicit before/after output directories.

## Context classification

1. Foundation Home, four tabs, survey, login/guards and shared page/state components: retain existing behavior/layout; only demonstrable missing conformance is changed.
2. Direct indigo/neutral values: use exact canonical brand/surface/border/text roles. Secondary copy must not use pale grey text on white.
3. Legacy label/body TextStyles: reuse the existing canonical TextTheme; retain emphasis/italic/decoration and large learning headword/numeral overrides. Caption minimum 12; body 14–16.
4. Answer correctness/attempt state, charts, media scrims, transparent fills, circular avatars/progress and word-game motion: semantic/content-specific, not arbitrary card shapes. Preserve learning behavior; document explicit remaining overrides.
5. Accessible positive/error status roles: central aliases of existing palette in AppTheme; no parallel palette/theme/component library.
6. AI evaluation, placement, document pipelines: remain unavailable, never replaced by generated output or fabricated progress.

## Execution ledger

Direct continuation completed the next Learning Catalog/four-skill-hub batch after the owner's reaffirmation. Existing Grammar/Flashcard changes preserved. See [implementation and checks](UI_CONSISTENCY_REPORT.md) and [screen ledger](UI_CONSISTENCY_SCREEN_LEDGER.md); broader detail-screen review remains pending. No scope confirmation is pending for the inherited presentation task.

Per-screen before/changes/after/runtime/status ledger and occurrence-level classification will be emitted by the final audit. Implementation batches: shared library -> Grammar -> Flashcards/Vocabulary -> catalog -> skills -> AI/Profile/Settings -> responsive/emulator -> regression/docs. Each batch runs static/relevant functional checks before proceeding. Native media/device/backend acceptance is always separate from widget/fixture evidence.
