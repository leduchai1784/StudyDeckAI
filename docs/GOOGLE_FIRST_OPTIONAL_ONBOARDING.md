# Google-first optional onboarding — 2026-12-18

Status: PAUSED at owner request “lưu tiến trình”. IMPLEMENTED / LOCAL_VERIFIED;
owner-approved Cloud migration and bounded post-migration checks verified.
Native Welcome/sheet and authenticated Profile observed. Full new-account native
survey-save acceptance remains UNVERIFIED. No phase is marked DONE.

Base HEAD: `1f34e0de3e66975f501dbcf2bcf45e8b90bc68a0`.
Current branch: `main`, following the owner's latest instruction to edit and test
directly there. Existing uncommitted work was privately snapshotted before edits
and retained as the implementation baseline. No commit, push or deployment.
The initially created isolated branch `fix/google-first-optional-onboarding`
remains unused; it was neither merged nor deleted.

## Implemented behavior and files

| Area | Files and behavior |
|---|---|
| Welcome / Google | `onboarding_screen.dart`, `login_screen.dart`, `auth_service.dart`: single Bắt đầu ngay CTA, Google sheet, existing consent, cancellation back to Welcome and explicit retry |
| Routing / account state | `app_router.dart`, `learner_setup.dart`, `learner_onboarding.dart`: owned profile RPC, fail-closed read errors, resume first unresolved question, completed/skipped/verified learning evidence to Home; no creation-date heuristic or forced entry check |
| Survey draft | `survey_service.dart`, `onboarding_controller.dart`: memory-only pending selection, server-confirmed progress, separate handled/skipped markers, account generation guards; no SharedPreferences survey storage or guest import |
| Survey UI | `survey_question_screen.dart`, `survey_summary_screen.dart`, `survey_action_footer.dart`, `survey_step_layout.dart`: four existing questions, per-question skip and skip-all, editable answered-only review, retry without false success, responsive scrollable safe areas |
| Home / Profile | `home_screen.dart`, `profile_screen.dart`, `entry_check_shortcut.dart`, `first_lesson_service.dart`, `roadmap_progress_service.dart`, `entry_check_recommendation.dart`, `entry_check_screen.dart`: optional entry check, real catalog suggestions, continuing → actually due → real suggestion → Learning; no unselected daily-minute or level assignment |
| Database | `supabase/migrations/20261218080311_optional_account_onboarding.sql`: additive account state, draft/skip metadata, revision checks, two new authenticated RPCs and old-client compatibility trigger |
| Regression tests | New optional survey unit/widget tests and UI fixture helper; updated authentication, login, Home, priority, entry-check and existing survey/layout tests |

Paths above are relative to their existing `lib/` feature/service folders. Existing
session-storage removal changes in `confirm_sign_out.dart`, survey tests and
`docs/SURVEY_SESSION_ONLY.md` remain in the working tree.

Selections are pending until Continue. A confirmed per-question write does not
publish learning settings. Completed review uses “Lưu và bắt đầu học”. Skipping
the whole survey discards pending answers, records all four skipped and enters
Home. Four individual skips do the same without an empty review. The existing
60-minute value is preserved as legacy data requiring explicit re-selection in
an incomplete survey; it is never converted to 30 or offered as a new option.

## Contract and rollout

The new client requires the new migration. The owner subsequently explicitly
approved applying this specific migration and continuing live checks. It was
successfully applied to `sxrbxlsuuqidjrpgzxwb`, ACTIVE_HEALTHY/PostgreSQL17.12,
using the Supabase plugin. The server assigned version `20261218080311`; the local
filename/test references were aligned to that version without changing SQL.
The following order documents the rollout, including remaining account checks.

1. Review the additive migration and ensure prerequisite migrations through
   `20261215142040_onboarding_practice_priority.sql` exist. Keep all other existing
   migrations in their repository order. Review backups/normal release controls
   with the owner. Preflight against actual Cloud columns/history was completed.
2. Owner-authorized new migration APPLIED to the existing StudyDeckAI project
   through the migration tool/history. No new project or paid service.
3. Verify authenticated `get_learner_setup` and `save_learner_setup` using two
   real test accounts, consent, owner isolation, draft resume and old-client
   completion. Then release the Flutter client.
4. An app rollback can retain the additive database migration. Existing complete
   RPCs are unchanged; their completion trigger clears newer draft/skip metadata
   and increments the revision. Do not drop columns or restore snapshots as an
   automatic rollback.

New columns on `learner_onboarding`: `onboarding_status`, `survey_draft_id`,
`survey_draft_responses`, `survey_skipped_questions`, `survey_revision`,
`survey_operation_id`, `survey_last_action`. Final fields remain separate.
Unanswered time and priority remain null. Statuses distinguish not_started,
in_progress, completed and skipped. Repeated writes use operation identity and
compare-and-swap revision; stale concurrent updates fail instead of overwriting.

Both RPCs require a non-anonymous session and match the expected account to
`auth.uid()`. Writes require current consent and row locking. RLS remains enabled
and authenticated direct UPDATE remains denied. The SECURITY DEFINER functions
use an empty search path and fully qualified relations; private helpers are not
granted to clients. Old `legacy_learning` alone is not trusted: the read RPC checks
owned learning activity/results. No learning records or responses are fabricated.
The completion constraint is NOT VALID to preserve historical exceptions while
checking new writes; no data backfill or historical 60-minute rewrite occurs.

Migration status: APPLIED / bounded CLOUD_VERIFIED after owner approval.
Before/after: all four existing onboarding records retained, aggregate hash of
all old columns unchanged (`e79d7cc20994872339907feabfa22baa`), same owner SELECT
policy and RLS enabled. Both historical completion RPC definition hashes unchanged.
New public RPCs grant EXECUTE only to authenticated; private helpers deny anon
and authenticated; direct table UPDATE remains denied. Trigger enabled. Actual
Cloud pure validation accepts partial/skip and rejects 60-minute payloads.
Actual public REST calls to both RPCs without a session return HTTP401/42501,
confirming schema reload and permission denial. No user impersonation, fabricated
session claims or test learning writes were used on Cloud.

Project issues were checked before/after (security/performance/health complete).
Two new authenticated SECURITY DEFINER findings correspond to the intentionally
authorized, session/owner/consent-checked RPCs, with empty search paths and no anon
grant. Existing unrelated warnings remain: public `rls_auto_enable()` anon EXECUTE,
disabled leaked-password protection and three RLS init-plan performance findings.
These were not silently changed under onboarding approval. See the
[function audit rule](https://supabase.com/docs/guides/database/database-linter?lint=0028_anon_security_definer_function_executable),
[password protection](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection)
and [RLS optimization rule](https://supabase.com/docs/guides/database/database-linter?lint=0003_auth_rls_initplan).

## Verification

Final related Flutter run: **233 visible tests PASS**, 12 files, 35.3 seconds.
Loading/setup events are excluded from the counts below.

| Group | Result |
|---|---:|
| Optional survey contract: 16 answer/skip masks, skip-all at four steps, pending choice versus handled step, legacy 60 and nullable defaults | 24 PASS |
| Optional survey navigation/review/retry and 320/390 dp, 1x/2x text with keyboard | 12 PASS |
| Authentication/owned routing, cancellation/error handling, actual learning evidence, draft recovery, logout/account switch and write read-back | 65 PASS |
| Existing light/dark layouts, reachable choices/CTA and Back progress | 27 PASS |
| Home priority, preferred real content, warmup and empty catalog | 6 PASS |
| Existing question/flow regressions | 53 PASS |
| Draft parsing/compatibility | 12 PASS |
| Session-only survey storage/isolation | 6 PASS |
| Google-first sheet through partial final save/retry and another account restore (mock platform/HTTP SDK) | 1 PASS |
| Saved practice priority | 9 PASS |
| Entry-check real-content recommendations and honest result wording | 10 PASS |
| Entry-check screen/resume | 8 PASS |

Commands: `flutter test --no-pub` with the 12 related test files above (source
filenames are present under `test/unit` and `test/features`),
`flutter analyze --no-pub` (**No issues found**, 4.5s), `dart format` on changed
Dart files, and `git diff --check`.

`node tool/test_optional_onboarding.mjs`: **7 groups PASS**, including all 16
final answer/skip combinations, partial/final separation, replay/idempotency,
revision conflicts, invalid payloads/60-minute rejection, owner/anon/consent/RLS
denials, real progress bypass and old-client/migration replay compatibility.
This runs actual PostgreSQL in a disposable PGlite process with synthetic auth
claims and fixture users, not a live Supabase service or signature-verification
test. It reads the real initial/onboarding/integrity/priority migrations.

The test uses the already available ignored scratch dependency installation.
To reproduce on a fresh checkout, install only local test dependencies:

```powershell
npm install --prefix scratch/phase3-db --no-save --package-lock=false @electric-sql/pglite@0.6.3 @electric-sql/pglite-pgvector@0.1.3
node tool/test_optional_onboarding.mjs
```

`flutter build apk --debug --no-pub`: PASS, 31.9s. Installed using `adb install -r`
on Pixel_7_Pro / emulator-5554 without clearing app data. Native Welcome verified:
single Bắt đầu ngay, correct helper copy, tap opens Google bottom sheet with
existing unchecked consent/age controls and disabled Google CTA. Initial cold
launch timed out and Android recorded a system death; later relaunch rendered
Welcome/sheet correctly. No app data reset.

Chrome optional-flow widget run was interrupted while stuck loading, with zero
browser assertions completed; it is not a PASS. Native Google continuation first
showed No internet. Re-enabled emulator Wi-Fi/data and connected the existing
AndroidWifi emulator network; DNS and Supabase ping succeeded (0% loss). The owner
completed Google login; the next observed stable screen was authenticated Profile
with the existing account and optional entry-check shortcut. No survey reset or
overwrite was used. A subsequent Home-tab check captured a splash screen; stable
Home after that action was not established before the owner requested a checkpoint.

## Acceptance limits

Mocked HTTP/widget tests establish client behavior; local SQL establishes the
contract under synthetic session claims. Neither establishes Google provider
all provider settings, signed-session cross-owner RLS behavior, real cross-device
resume or a fresh-account native survey-save flow. The database rollout is complete
and the owner-operated Google login returned to authenticated Profile. New survey
writes were not exercised on the owner's existing configured account to avoid
overwriting settings. No Vercel deployment, secret rotation, Git commit or push.
Full repository regression and independent peer review were not run in this task.
Owner review remains pending.

## Resume from this checkpoint

1. Read this report, actual Git status/HEAD and private coordination state; keep
   all current dirty files. Source remains on main at base 1f34e0d. Do not reapply
   migration20261218080311 or recreate the earlier isolated branch.
2. Inspect current emulator state first (the owner may be interacting). Verify
   stable Home and reopening with a valid session without Google/survey redirects.
3. Use an owner-designated fresh test account for actual draft/save/skip/relogin
   and a second account for signed-session isolation; preserve existing user data.
   No privileged impersonation or fake progress. Unit/widget and local SQL cases
   already pass; these next checks provide native/Cloud integration evidence.
4. Investigate Chrome loading separately if needed; current browser run is
   INTERRUPTED. No active test/build/automation session remains from this run.
5. Review diff and seek owner acceptance. No commit/push/application deploy is
   authorized by the checkpoint request.
