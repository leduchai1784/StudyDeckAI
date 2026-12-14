# Global UI sizing audit

Owner-authorized presentation scope. Existing uncommitted UI work is preserved. No design-system replacement, authentication/routing/state/API/database change or phase acceptance is part of this task.

## Evidence and actual scaling

Read AGENTS/context, canonical design-system and historical THEME_STANDARDS, screen specifications, Phase 5 report/current state, AppTheme, StudyDeckApp and pubspec. Reviewed all 138 Dart files under lib/features/shared/app through the [baseline inventory](ui_sizing_before.json), then inspected the sizing/scaling call sites. Reproduce using `python tool/audit_ui_sizing.py before` on the pre-change tree; do not overwrite the preserved baseline afterward. The tool records expressions and source hashes, not defect counts.

- Flutter logical pixels are used. No ScreenUtil dependency, .w/.h/.sp/.r dimension extensions or whole-screen 390×844 transform was found.
- Real Pixel 7 Pro: physical 1440×3120, density 560, DPR 3.5, logical 411.43×891.43. Pixel 9 Pro: physical 1280×2856, density 480, DPR 3, logical 426.67×952. Large PNG dimensions reflect physical pixels; they do not prove double UI scaling.
- Existing `ResponsiveBuilder` breakpoints are 600/1024; added compact threshold 360 there. Existing AppSpace owns 960 page/640 reading widths and 20/24 page padding. LearningGrid changes column count for available width/text size; it does not multiply fonts/icons by viewport size.
- NavigationBar height and Grammar tab/table header heights reserve space for actual user text scaling. These are local layout accommodations, not a second global scaling system.
- Card Blast Transform.scale and letter-tile FittedBox are animation/canvas behavior, preserved. Pronunciation recording pulse is likewise animation. Sheet height fractions are viewport bounds for scrolling, not global scale factors.

## Confirmed causes

1. Legacy inline TextStyle/GoogleFonts sizes compete with canonical TextTheme. Similar metadata ranges from 8–15dp and card titles from 12–20dp. Typography migration retains emphasis/colors and large headword/IPA exceptions, and uses Theme.of(context).textTheme for ordinary UI roles.
2. Shared card icon boxes were 46dp, header logos 26/32, AI navigation icon 26 versus other 24, and profile avatar 64. Dimension roles were missing even though spacing/radius tokens existed.
3. Welcome is a short natural-height column with fixed top gaps and no viewport-fill rule. CTA position depended on content height. It now uses a scrollable minimum-viewport-height column and flexible remaining space; text cards retain natural height.
4. Fixed aspect ratios in study-mode/IPA/criteria cards constrain long text. Fixed short button/input wrappers constrain scaled labels. These are changed to content-height grids and minimum constraints where appropriate.
5. Legacy Scaffolds expand to the full tablet width and repeat 16dp page padding. Retained bodies now reuse one constrained-content primitive in the existing responsive utility; root scroll padding uses AppSpace while cards retain their own padding.
6. FittedBox around button/tab labels silently shrinks accessibility text. Removed for ordinary controls; actual game canvas use retained.
7. Consent policy links used WidgetSpan with a noScaling child. SDK WidgetSpan already scales its child layout: removing noScaling alone would double-scale it. Replaced the inline-widget mechanism with normal wrapping TextButton links instead; consent values/callbacks/policy wording are unchanged.

## Valid fixed geometry retained

Divider thickness, progress bars, sheet handles, waveform/canvas geometry, timed recording controls, material radio/check affordances and decorative backgrounds are not text containers. Media aspect ratios, actual logo assets, IPA/headword and timer numeral emphasis remain explicit content-specific exceptions. No blanket rule declares every hardcoded number defective.

## Verification scope

Eight requested logical sizes and text scales 1/1.3/1.5/2 are exercised by expanded foundation/catalog/Grammar/Flashcard tests. Welcome additionally varies DPR 1/3.5; other matrices include DPR 2/3. Before runtime captures and their per-image JSON metadata are preserved under screenshots/ui-sizing/before. Final results, matching after captures, changed files and unverified native/accessibility states are recorded in [report](UI_SIZING_REPORT.md).
