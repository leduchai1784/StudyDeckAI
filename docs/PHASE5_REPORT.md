# Phase 5 - Design System, UI Foundation & Navigation

## Runtime review — 2026-12-13

Phase 5 remains PARTIAL. Normal emulator startup exposed a confirmed cloud API blocker: HTTP 404 / PGRST205 for public.learner_onboarding. Authenticated profile loading is blocked; generic connectivity copy obscures the backend configuration failure. Local checks rerun: analyze clean, 159 Flutter tests PASS, debug build/install/launch successful. Live readiness is not established by mocked visual tests. No remote migration or app-code change performed. Findings, limits and remediation acceptance: [Phase 5 review](PHASE5_REVIEW.md).


13/12/2026. **UI-01 / Phase 5: PARTIAL overall; implementation and local/emulator acceptance completed in the tested foundation scope.** Physical-device acceptance, comprehensive legacy-screen accessibility/performance profiling and the existing Phase 2-4 cloud/native blockers remain unverified. No Phase 6 implementation.

The source now has a consistent readable brand theme, shared survey/state/card/layout primitives, truthful onboarding/auth contexts and four main tabs. Home/Profile use scoped actual data rather than invented analytics. Existing module routes remain available. [Design specification](../design-system.md), [screen ledger](SCREEN_SPECIFICATIONS.md), [flows](USER_FLOWS.md), [screenshots](screenshots/phase5/README.md).

## 1. Audit and design decisions

- 56 Flutter screen files audited statically; 49 literal route patterns plus seven loop-declared entry/password aliases. Dynamic skill dispatch and native Navigator/embedded screens are documented in the [JSON inventory](ui_inventory_phase5.json). Classifications: 38 KEEP, 11 RESTYLE (including two FlashcardReview color compatibility edits), 3 REFACTOR, 4 BLOCKED. Shared survey/auth reuse merges presentation; deprecated password redirect paths remain supported. No existing Phase 2-4 deletion is attributed to Phase 5.
- Baseline syntax inventory: 2040 Color/Colors expressions and 900 TextStyle constructors across screen files and AppTheme, not unique colors/styles. Duplicated survey choice cards, global radius/theme mismatch, five-tab IA and unverified marketing/analytics were the main actionable findings. KEEP legacy screens still have inline overrides; not all were redesigned or certified.
- Existing Material 3, Flutter/GoRouter, Material icons, actual logo and exact **#4F46E5** primary preserved. Old design documents prescribed five tabs and tiny type/radii; new approval takes precedence. Root design-system.md is canonical with old v1 retained as history. THEME_STANDARDS.md points to it; no duplicate docs/DESIGN_SYSTEM.md or PROJECT_CONTEXT created.
- Be Vietnam Pro kept and bundled at four existing weight roles for offline Vietnamese foundation UI. OFL notice and source/hash manifest included. No UI dependency/provider/routing framework added. Font assets are licensed design resources, not learning-content import.

## 2. Tokens, components and states

ColorScheme/TextTheme/Material component themes standardized. Semantic LearningArea pastel pairs, 4/8/12/16/20/24/32/40 spacing, 20-24dp page padding, 8/12/14/20/24 radii, 52dp buttons and >=48dp padded targets. Body 14-16dp, labels/captions >=12dp. Readable selected navigation colors, dark text on light containers, safe error color, darkened green/amber text. The old amber pair failed 4.5:1 at 4.496:1; implementation changed, assertion retained.

Extended existing CustomButton/StitchBentoCard/SurveyProgressHeader; added shared LearningPage/Section/Grid/Hero/Stat/StatePanel and SurveyStepLayout. No redundant button/card/auth framework. Primitive states cover initial/loading/refreshing/empty/offline/error/unauthorized/expired/unavailable/permission denied, with real callbacks for retry. Loading hides snapshots; zero is data, not a loading placeholder. Actual data-fetch errors are not masked with mock results.

Existing darkTheme only aliased light; app explicitly remains light-only. No complete dark mode or universal legacy token migration is claimed.

## 3. Screen and flow changes

- Welcome: actual brand/logo, natural-wrapping requested headline, truthful flashcards/goals/AI development cards, one primary Start CTA and secondary login. No 24/7 working AI promise.
- Onboarding: four existing questions/options/save methods/schema retained; shared selected-state semantics, responsive scrolling, back/continue and saving/error behavior. Header shows question position rather than a misleading assessment-progress percentage. No extra questions or fake placement.
- Result: actual draft answers and edit actions; preliminary study-time suggestion explicitly not AI-generated; unchanged save-and-start action and account explanation.
- Authentication: one existing sheet/screen with returning/new/expired titles, existing Google/consent loading/error/cancel. No checkbox preselection, age/version/policy change or draft deletion. Two existing widget assertions now expect the exact approved new headings; no assertion removed/weakened.
- Navigation: Home `/`, Learning `/learning`, AI `/ai`, Profile `/profile`. Flashcards remain `/flashcards` under Learning entry; chat/history remains `/ai-tutor` and existing alias. Grammar points to the existing grammar catalog view, IELTS/CEFR views remain available. Missing required Reading/Speaking/Writing payloads return to their hub rather than throwing on deep links.
- Back/state: same-account search/tab state preserved. Android back at non-Home root returns Home; details pop normally. Owner generation recreates router/subtree and drops private extras/search state. Extended A -> B -> A -> logout widget flow passes, including B loading and correct profile owner.
- Home: actual current-user greeting, time goal, completed lesson counter, streak, due count and continuing deck when data exists. Compact Bento stats, real skill/catalog links, explicit unavailable AI shortcut. No fake daily task list/recommendation. Home skips unused next-grammar lookup and vocabulary catalog preload; existing goal/progress formulas are unchanged.
- Learning: UI directory/search of skill/tool entries within the existing LearningRoadmap screen, existing IELTS/CEFR/grammar entry chips and working module destinations. Not a full new catalog search or Phase 7 engine. No content imported; 380 pending cards not approved.
- AI Center: unavailable Agent hero, Recommendation/RAG statuses and real practice/history entry points. Overview avoids chat/TTS initialization. Gateway remains disabled and no provider call enabled.
- Profile: actual owner avatar/name, clearly local target goal, real favorite/activity/completed-deck values, a drilldown of actual saved study dates and explicitly A1 quiz history. Removed fixed 280-word fallback, percent-to-IELTS-band conversion and hardcoded skill scores. No mastery/achievement/analytics engine invented.
- Retained starting-point view: explicit placement unavailable, real survey/Home actions; no pretend three-minute test. Settings no longer reports a fake notification toggle success or asserts unverified 24/7 support/phone/email. Terms/privacy text unchanged; legal/support decisions remain open.

## 4. Verification and visual review

| Evidence type | Command / method | Result / limit |
|---|---|---|
| Static analysis | flutter analyze --no-pub | PASS - No issues found on final source |
| Flutter unit/widget | flutter test --no-pub -r expanded | PASS, 159 passed (baseline 141 + 17 foundation + 1 blocked-scope auth-guard regression; saved full log in scratch/anty-phase5-output.log); mocked identities/HTTP, no live OAuth/cloud calls |
| Emulator integration | flutter test --no-pub integration_test/phase5_visual_test.dart -d emulator-5554 --no-uninstall | PASS, 1 integration test; 12 actual screenshots, mock identity/HTTP, no cloud calls |
| Python unit tests | python -m unittest discover -s tool -p 'test_*.py' | 14 PASS |
| SQL/RLS local regression | node tool/test_database.mjs | PASS clean/upgrade/preservation/ownership/role/onboarding groups; PostgreSQL WASM claims, not Supabase JWT |
| Normal production-entry debug APK | flutter build apk --debug --no-pub -t lib/main.dart | PASS (built immediately before handoff; `build/app/outputs/flutter-apk/app-debug.apk`, 224,855,161 bytes); verified to exclude integration-test fixture identifiers (0 hits across 615 APK entries) |
| Source secret scan | python tool/scan_secrets.py | PASS, 0 findings; scanner coverage limits unchanged |
| Final normal APK scan | python tool/scan_secrets.py --apk build/app/outputs/flutter-apk/app-debug.apk | PASS, 0 findings within scanner pattern coverage |
| Markdown links / diff whitespace | python tool/check_markdown_links.py / git diff --check | PASS, 29 Markdown files, 227 valid local targets, 0 missing; `git diff --check` clean (existing Windows LF/CRLF notices only) |

Unit/widget suite grows from 141 to 159 (+18): 17 foundation theme/contrast/components/search/responsive/a11y/navigation cases and one explicit blocked-scope public-reauth/private-denial regression. Existing account-switching test adds four-tab preservation, missing-payload safety, A/B/A cache reset, truthful Settings/support and real logout. Existing long guest/OAuth-mock/draft/conflict/sync test remains; copy assertions updated to new required headings. Existing AI/local storage tests retained.

Responsive checks: 320x568, 360x800, 390x844, 412x915 and 800x1280 at text scales 1 and 2, covering directory/AI/Home/Profile/survey/retained placement entry. Four-tab phone-width navigation also tested at 2x. No render overflow in the tested matrix. Android labelled 48dp target guidelines and keyboard focus pass for shared directory controls; contrast unit checks cover used semantic pairs. This does not certify all legacy content screens, native keyboards, TalkBack/VoiceOver or physical devices.

Actual Pixel 7 Pro emulator screenshots are unedited at 1440x3120. Before available for Welcome only; after includes Welcome/survey/result/two auth contexts/Home/Learning/AI/Profile/loading/empty/error. All 12 final after screenshots (plus before/welcome.png) were individually inspected and confirm clean Vietnamese Be Vietnam Pro rendering, zero layout overflow/clipping, truthful zero/empty/unavailable/loading/error states, exact #4F46E5 active navigation styling and no exposed real email or JWT. See [visual review index](screenshots/phase5/README.md). Private states use a synthetic test identity with empty scoped data through a test-only harness, not production fixtures or real OAuth. Loading/error states are driven by held/failed mock profile requests and retry returns ready. First runner auto-cleanup removed its test sandbox before extraction; explicit --no-uninstall reruns retained artifacts. Native data retention across install/uninstall remains unverified, not inferred from this test.

Post-review corrections: compact mobile statistics become two columns when text fits, one at enlarged text; active tab uses exact brand primary. The reauth redirect loop exposed by the extended logout test was fixed by allowing public login/reauth while keeping private routes denied. SemanticsHandle test cleanup was corrected; no tests or thresholds relaxed.

## 5. Security, ownership and blockers

No client LLM/provider/OAuth/service-role secret added; no AI request path re-enabled; fake AI failure outputs remain removed. Auth/session/onboarding/storage architecture from Phases 2-4 retained. Home/Profile loaders use captured leases and request versions before publishing state. Private repository/namespace implementations were not rewritten. SDK user IDs remain authority; no email/default owner introduced. No remote migration, production data write/deletion, paid service, commit, push or deploy.

Carry forward unchanged: **SEC-001 PARTIAL**, LLM key rotation unverified, AI Backend Gateway incomplete/disabled, pending remote migrations, staging database validation, real Supabase JWT/RLS verification, real-device Google OAuth, backend sync and physical-device acceptance. Phase 2, Phase 3 and Phase 4 remain PARTIAL. SQL/WASM and mocked identities are not live authorization acceptance.

Other open limits: full legacy inline-style/a11y review; physical TalkBack/VoiceOver/native input/media tests; no measured FPS/GPU/memory benchmark; legal text/guardian/retention/contact decisions; no complete dark mode; no new offline synchronization or analytics. These are not hidden with placeholder results.

## 6. Task/acceptance status

| Acceptance group (existing task UI-01) | Status |
|---|---|
| UI-001 audit | DONE local static inventory/evidence, broad runtime certification UNVERIFIED |
| UI-002 tokens / UI-003 components | DONE in updated foundation scope; legacy overrides documented |
| UI-004 Welcome / UI-005 onboarding / UI-006 result | DONE local/widget/emulator |
| UI-007 auth UI | DONE presentation/mocked flows; real OAuth remains unverified |
| UI-008 four-tab navigation | DONE local: routes/back/state/guard/logout/A-B-A tests |
| UI-009 Home / UI-010 Learning / UI-011 AI / UI-012 Profile | DONE UI foundation only; real engines not implemented or implied |
| UI-013 states | DONE shared primitives and actual tested failures/retries; not every legacy screen certified |
| UI-014 responsive/accessibility | PASS scoped automated/emulator; physical screen reader/native keyboard UNVERIFIED |
| UI-015 performance | Source/lazy-init/disposal review complete; native profiling UNVERIFIED |

Brand/theme/components/flow/four-tab organization/no-fake-data/isolation/no-overflow/scoped accessibility/tests/docs/emulator visual criteria met within the documented local scope. APK alone is not UI acceptance. **Overall Phase 5 remains PARTIAL rather than asserting full physical/legacy production acceptance.** No existing blocker marked DONE.

## 7. Files changed

Existing production files modified in Phase 5 (baseline hashes captured before edits, preserving earlier uncommitted work):

- `lib/app/app.dart`
- `lib/app/theme.dart`
- `lib/app/routes/app_router.dart`
- `lib/app/routes/route_names.dart`
- `lib/app/routes/user_routes.dart`
- `lib/features/ai_tutor/screens/ai_tutor_chat_screen.dart`
- `lib/features/auth/login/screens/login_screen.dart`
- `lib/features/flashcard/screens/flashcard_review_screen.dart`
- `lib/features/home/screens/home_screen.dart`
- `lib/features/learning/screens/learning_roadmap_screen.dart`
- `lib/features/onboarding/screens/onboarding_screen.dart`
- `lib/features/placement_test/screens/survey_current_level_screen.dart`
- `lib/features/placement_test/screens/survey_goal_screen.dart`
- `lib/features/placement_test/screens/survey_referral_screen.dart`
- `lib/features/placement_test/screens/survey_starting_point_screen.dart`
- `lib/features/placement_test/screens/survey_summary_screen.dart`
- `lib/features/placement_test/screens/survey_time_screen.dart`
- `lib/features/profile/screens/profile_screen.dart`
- `lib/features/profile/screens/settings_screen.dart`
- `lib/services/roadmap_progress_service.dart`
- `lib/shared/layouts/mobile_scaffold.dart`
- `lib/shared/widgets/custom_button.dart`
- `lib/shared/widgets/stitch_bento_card.dart`
- `lib/shared/widgets/studydeck_logo_header.dart`
- `lib/shared/widgets/survey_progress_header.dart`

New production presentation files:

- `lib/features/ai_tutor/widgets/ai_center_overview.dart`
- `lib/features/learning/widgets/learning_overview.dart`
- `lib/shared/widgets/learning_ui.dart`
- `lib/shared/widgets/survey_step_layout.dart`

Other changes: pubspec.yaml font declarations; assets/fonts/be_vietnam_pro (four original TTFs, OFL, source/hash manifest); tool/fetch_design_fonts.py; tool/audit_phase5_ui.py; test/features/design_foundation_test.dart; extended test/features/login_screen_test.dart, account_switching_test.dart and test/unit/authentication_state_test.dart; test-only integration_test/phase5_visual_test.dart. Docs: root design-system/THEME_STANDARDS, SCREEN_SPECIFICATIONS, USER_FLOWS, PHASE5_REPORT, ui_inventory_phase5.json and screenshot index/artifacts; CURRENT_STATE/GAP_ANALYSIS/ROADMAP/TASKS/CHANGELOG and auth/security notes updated. SQL runner regenerated database_test_results.json; no SQL migration changed.

No new duplicate root context, database schema, migration guide, auth service or storage technology. Old UI specifications retained as historical with current precedence clearly stated.

## 8. Proposed Phase 6 (not started)

CONTENT-01 - Content Foundation: inventory existing content/provenance/licenses, stable IDs and metadata validation; reviewer approval gate, small eligible catalog and idempotent preservation rules. Do not automatically approve the 380 pending IELTS cards, import/crawl content, index RAG or enable AI. Keep cloud/native security blockers visible. **Stop and await owner approval for Phase 6.**
