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

## Local verification and original pause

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

## Resumed device verification — 2026-12-30

Status: IMPLEMENTED / LOCAL_VERIFIED, with DEVICE_VERIFIED limited to the flows
below. Owner resumed work; the earlier pause/blocker above is historical.
No general phase acceptance or full-app acceptance is claimed.

The host could resolve the Supabase hostname and reach the unauthenticated health
endpoint (401), while the emulator initially returned unknown host. Restarted
Pixel_7_Pro through visible CMD with userdata preserved. DNS subsequently
resolved on the emulator and the existing account reached Home through Start.
An early held-path launch failed to verify metadata and displayed the existing
safe retry state; a later launch completed after connectivity recovered. These
observations do not establish a permanent network fix; no auth/Cloud bypass or
network configuration change was made.

Observed on Pixel_7_Pro, 1440×3120, density 560, font scale 1.0:

- AI → Lộ trình opens the compact summary. Finding today's plan displays real
  review/timebox choices. The held Nouns path also rendered with its existing
  receipt; no learner score was created for this review.
- Edit opens the existing goal sheet; dismissing its scrim returns to the path.
- Tapping a locked future section leaves the same current path displayed.
- Học ngay opens the matching Countable & Uncountable Nouns theory screen.
  Back reloads and preserves the current path, previous receipt and locks.
- AI → Gợi ý opens the initial find state. The explanation expands/collapses.
  Find and refresh choose the expected resume/due priority for this account.
- Về Trang chủ reaches the existing Home tab; reopening Gợi ý works. Tự chọn
  học liệu reaches the existing Learning tab and AI can be reopened afterward.

Native visual review found the priority Home action less prominent than the
secondary controls. Changed only that card's TextButton.icon to
FilledButton.icon, keeping the callback and centralized theme. Final checks:
41 suggestion tests PASS (8 seconds); flutter analyze clean (99.7 seconds);
debug APK PASS (32.5 seconds); install -r Success; cold start Status ok, 5685 ms.
The final APK was opened through Welcome/Start, AI, Gợi ý, Find; the primary
green Home action was visually inspected and tapped successfully. The previous
157 PASS / 2 skips run remains prior broader evidence, not a rerun after this
one-line follow-up. No additional code or Cloud deployment is required here.

Local evidence is under ignored scratch/ai-redesign-native and
scratch/walkthrough-20261229-redesign-*. Screenshots/XML contain local account
state and are excluded from Git. Early snapshots included uncontrolled screen
changes; successful action checks use a fresh expected-screen/target check and
before/after captures. No AI/provider request was made.

Remaining limits: native testing used one account in light mode. A new-lesson
result card, empty-result state, account-switch isolation and completed
assessment/unlock transitions remain fixture-test evidence rather than live
device acceptance. Dark/320/390 dp/150% text coverage remains the earlier widget
and raster evidence. Intermittent connectivity can still delay verification.
The older full-app walkthrough remains separate and was not resumed.
