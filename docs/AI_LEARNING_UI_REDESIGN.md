# Lộ trình và Gợi ý bài học — 2026-12-30

Bounded owner request: redesign these two screens around existing capabilities.
No new planner, model, assessment, storage contract or roadmap phase is opened.

## Presentation

Lộ trình keeps both current modes: the held six-section Nouns path and the
existing time/skill planner. The held path groups measured time with Edit,
highlights the current section and its actual receipt, and explains sequential
unlocking. Node numbers represent real section order, not decoration. The
fallback planner combines goal and measured time into one summary, followed by
today's lessons and a prominent refresh/find action. Profile/library variants
keep their existing presentation, apart from shared plan action spacing.

Gợi ý bài học puts find/open actions before the algorithm explanation. A found
lesson has a distinct card, its real title, the existing reason and an Open
button. Empty results point to retry/catalog. The explanation is expandable;
AI unavailability remains visible and existing consent controls are retained.
Loading uses a spinner, consistent with PROJECT_CONTEXT.md.

## Design contract

Reuse existing centralized theme, with no global color/font changes:
ink #293344, paper #FAF8F3, surface #FFFFFF, sky #ADD8E3, green #21C45E,
muted #505D6E. Widgets resolve semantic theme colors for dark mode.
BeVietnamPro remains the display/body/utility family, differentiated through
existing headline, title, body and label roles. Spacing uses 4/8/12/16/20/24.

Preferred layout: compact daily summary → current learning action → remaining
path/details. Rejected approach: decorative dashboard with invented percentages
or scores. The distinctive element is the actual numbered, gated Nouns path;
other sections stay quiet and use shared cards/buttons. Natural text heights and
scrolling support narrow screens and enlarged text.

## Verification

IMPLEMENTED / LOCAL_VERIFIED. Owner requested a temporary pause on 2026-12-30.

- Final focused regression: 157 PASS, 2 configuration skips, 113 seconds, across
  held path, suggestions, roadmap, study plan, goal sheets and Home sync.
  Existing goal-sheet tests emit hit-test warnings; no claim that every tap in
  that sheet was independently device-verified.
- flutter analyze --no-pub: clean, 11.9 seconds.
- Four 320/390 dp light/dark cases at 150% text per screen; real-font raster
  inspection for held path and suggestion lookup/result. Separate suggestion
  raster run: 4 PASS. These use test fixtures, not real learner results.
- Debug APK build PASS, 44.8 seconds; adb install -r Success, storage preserved.
- Pixel_7_Pro visible through CMD. Process and foreground MainActivity confirmed.
  am start -W returned timeout after 11615 ms; this is not a launch timing PASS.
  App subsequently displayed “Không thể tải hồ sơ”. One retry was initiated;
  its outcome was not inspected because the owner paused work.
- DEVICE_VERIFIED for these two screens remains BLOCKED by profile loading.
  No login bypass, session reset, Cloud change or provider call was performed.
- Secret scan: zero findings; diff whitespace check clean before pause.
  Original trial run was interrupted after old-copy assertion failures;
  only the final 157 PASS run above is accepted evidence.

Resume: inspect current device/profile state; verify both screens with the
existing account when available, then record the bounded result. Do not reopen
other phases or resume the older full-app walkthrough automatically.
