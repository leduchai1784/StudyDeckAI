# Phase 5.1 — Authentication Integration & Backend Stabilization

## Phase 5.1B — 2026-12-13: cloud staging selected

Owner selected separate Supabase cloud staging; production migration remains explicitly prohibited. Production read-only snapshot: 32 tables, 1 Auth account/1 public profile, 18 catalog rows, 0 consent-restricted learning rows, 43 policies, 35 validated FKs/0 orphans, 0 Storage buckets/objects. Backup API lists no restore points; PITR false, actual billing tier and restore capability unverified. No confirmed staging ref yet; older StudyDeck project is not staging. LOCAL tests do not establish CLOUD STAGING/DEVICE acceptance. See [staging report](PHASE5_1_STAGING_REPORT.md) and [production gate](PRODUCTION_MIGRATION_CHECKLIST.md). Phase 5.1/5.1B and SEC-001 remain PARTIAL; AI disabled, Phase 6 unstarted.


2026-12-13. **PARTIAL: local remediation implemented; production schema rollout and real identity/device acceptance blocked pending separate approval and test setup.** Phase 6 is not started. SEC-001 stays PARTIAL and AI Gateway disabled.

## Scope and evidence

Owner approval covers read-only inspection, client fixes, tests, local verification and a rollout plan. It excludes remote migrations, deployment, credential rotation, project changes and commits/pushes. Existing working-tree changes from Phases 2–5 are preserved. FIX-001–011 are acceptance groups under existing DB-01/02/03, AUTH-01, DATA-01, UI-01 and QA-01 tasks.

Read root PROJECT_CONTEXT and existing phase/auth/security/schema/migration/design documents. `docs/DESIGN_SYSTEM.md` does not exist; the existing canonical [root design system](../design-system.md) is used, with no duplicate created. `docs/PROJECT_CONTEXT.md` also remains absent; root context is authoritative. No initial or pending migration was edited.

Evidence: [metadata snapshot](phase5_1_backend_audit.json), [read-only audit SQL](../supabase/tests/phase5_1_readonly_audit.sql), [earlier screenshot/review](PHASE5_REVIEW.md), [existing migration/recovery guide](../supabase/README.md).

## Root cause and configuration (FIX-001–003)

**Confirmed root cause: the required migrations have not been applied to the configured production database.** Direct read-only SQL returned `to_regclass('public.learner_onboarding') = null`, no table of that name in any schema, and no onboarding/consent/profile-sync functions. Remote migration history contains only `20261212044447`. There are zero catalog `review_status` columns and 32 public tables with RLS enabled. The REST probe returns HTTP 404/PGRST205. This is not a missing user row and cannot be repaired by retrying the same request or reloading cache while the table is absent.

Flutter's fixed HTTPS URL and the CLI linked-project record both identify `sxrbxlsuuqidjrpgzxwb` (StudyDeckAI). CLI explicitly labels this target **production**. Startup logs from the emulator match the same URL. No project mismatch found. No physical device is verified. `SupabaseService.init` uses `SupabaseConfig` for normal `lib/main.dart` initialization; no debug/release flavor or environment override is wired for the backend. `.env.example` is documentation, not runtime configuration. The configured client API key uses the public publishable-key format; no service-role key is introduced. Debug logging is disabled in SDK initialization. Release execution remains unverified; source uses the same config.

Data API is reachable. Public Auth settings return 200 and Google enabled. Existing metadata and REST access establish that `public` is used, but full Dashboard exposed-schema configuration/Google Cloud client/redirect allowlist were not independently inspected. No explicit `pgrst.db_schemas` value was found in database role settings; this is not proof of its platform default or complete exposure configuration. Schema-cache reload is not the remedy for this absent table. After an approved rollout, if metadata exists but API remains stale, investigate grants/exposure first and separately approve any cache reload (`NOTIFY pgrst, 'reload schema'`).

## Migration history and plan (FIX-002–004)

| Local version | Remote status | Changes / dependency |
|---|---|---|
| 20261212044447 | APPLIED; historical local parity checked by SQL runner | Initial schema; do not replay or edit |
| 20261212150900 | PENDING; table/RPC MISSING remotely | Creates learner_onboarding, owner SELECT RLS, consent/completion RPCs, consent restriction on learning tables; backfills legacy flag from actual activity; depends on initial |
| 20261212160000 | PENDING; columns/RPC MISSING remotely | Adds typed/nullable profile fields, generated survey labels, completion constraints, strict idempotency/CAS, sync_learner_profile RPC and narrower profile grants; depends on onboarding |
| 20261212161000 | PENDING; review columns/policies MISSING remotely | Adds pending/approved/rejected status and restrictive approved-only SELECT policies on 18 catalog tables; initial dependency, apply after profile by version order |

No version-history mismatch was observed. The mismatch is between the current client requirements and the deployed schema. No migration repair/reset was used. `migration list --remote=sxrbxlsuuqidjrpgzxwb` confirms the table above. Actual CLI `db push --remote=sxrbxlsuuqidjrpgzxwb --dry-run --skip-vault` successfully lists exactly the three pending files, no seeds and no roles. Dry-run is a preview, not proof of remote execution or compatibility with concurrent writes. CLI may initialize its temporary login role during connection; no application schema migration or user-data write was executed.

### Approval package: do not execute the apply command yet

Prefer a separately approved staging project and two disposable Google test accounts. Only production is currently linked; no approved staging URL/accounts/JWTs were supplied. Applying to the existing target therefore changes the only verified online project and requires a separate owner decision.

1. Confirm target, maintenance window, restore owner and valid recoverable backup/PITR coverage in Dashboard. Export/review current schema, migration history, grants and affected user/catalog row counts into access-controlled storage, not this repository. Verify a restore procedure on staging. No backup was created in this phase.
2. Rerun metadata audit and migration list just before execution. Stop if any version/table appeared, schemas drifted, or onboarding rows already exist outside history. Validate relevant existing activity FKs and profile grants. Review locks/timeouts and long-running transactions. Keep remote seeds disabled.
3. Run the local SQL runner and staging rollout first. Confirm legacy backfill semantics and new completion invariants. Deploy migrations in timestamp order, each transactional. No manually created duplicate table, destructive statements or initial replay.
4. Review catalog impact explicitly: all existing rows become **pending**, so catalog may appear empty until legitimate review. Do not mass-approve content. The consent restriction can hide existing learning rows until consent is actually accepted; no fabricated consent backfill. Profile grant changes can affect older clients. These are material rollout effects.
5. With explicit approval for this exact project and all three files, use the installed CLI (3.6.0, verify `--version` and help before execution):

```powershell
$studydeckSupabaseCli = 'C:/Users/lehai/AppData/Local/npm-cache/_npx/aa8e5c70f9d8d161/node_modules/@supabase/cli-windows-x64/bin/supabase.exe'
& $studydeckSupabaseCli migration list --remote=sxrbxlsuuqidjrpgzxwb
& $studydeckSupabaseCli db query --remote=sxrbxlsuuqidjrpgzxwb --read-only --file supabase/tests/phase5_1_readonly_audit.sql
& $studydeckSupabaseCli db push --remote=sxrbxlsuuqidjrpgzxwb --dry-run --skip-vault
# APPLY ONLY AFTER SEPARATE OWNER APPROVAL AND BACKUP VALIDATION:
& $studydeckSupabaseCli db push --remote=sxrbxlsuuqidjrpgzxwb --skip-vault
```

No `--yes`, `--include-all`, seed, roles, repair or reset. Recheck pending list against the exact three filenames before applying; stop on extra files. CLI's own production confirmation must also be respected.

6. Validate history includes all four versions, table columns/FKs/constraints, RLS/grants/RPC signatures and session-derived ownership using the audit SQL plus existing [validation queries](../supabase/README.md). Expect table present, four onboarding/consent/sync functions, 18 review columns and no anon private-profile access. Verify real A/B users and actual consent/sync/readback before releasing client. A zero-row response is not sufficient proof of a valid completed profile.
7. On transaction failure, verify rollback and migration history before retrying; never mark it applied manually. After a committed partial sequence, preserve new data and use a reviewed forward fix. Do not DROP/TRUNCATE/reset, reopen broad grants or disable RLS. An app rollback alone cannot undo consent/catalog policy changes. Use the tested backup recovery process only under a separately approved recovery decision.

## Client error classification and guard (FIX-005–007)

Implemented `SetupError` classifies configuration/schema (PGRST205, PGRST202/204, missing relation/column/function and backend 404), network/SocketException/HTTP client, timeout, session/JWT, permission, service-unavailable and unknown errors. A successful null onboarding row remains the distinct missing-profile/consent path; backend failures never enter it. No new duplicate repository or profile table was introduced.

`LearnerSetup` applies safe errors to profile reads, consent and completion RPCs, bounds those network requests at 20 seconds, deduplicates same-owner refresh while allowing account changes to supersede old responses, and retains generation/session ownership checks. Manual retry uses loading state to prevent duplicate taps. Configuration failure preserves session/draft, denies Home and does not create a profile. Session error exposes an explicit reauthentication action rather than automatically signing out for a backend configuration failure.

`LearnerSetupScreen` keeps the Phase 5 theme/layout and shows safe Vietnamese title/description, manual retry and session-specific “Đăng nhập lại”. Backend copy is “Hệ thống chưa sẵn sàng” / “Hiện chưa thể tải hồ sơ học tập. Vui lòng thử lại sau.” Raw SQL/error details are not rendered. Permission/network/timeout/service/unknown states have distinct copy.

`UserService` no longer turns a failed `public.users` read into metadata-only success. Profile update failure exposes a safe error kind and partial-update flag when Auth metadata may already have saved, without claiming profile synchronization succeeded. Google launch errors in `AuthService` distinguish a classified transport failure from generic/backend failures. The existing `http` dependency moves from dev to runtime dependencies for typed transport-error checks; no new package/version is introduced. Final automated results follow below.

## Real backend, OAuth and device acceptance (FIX-008–011)

[Live API harness](../tool/verify_auth_backend.py) uses stdlib HTTP and real user JWTs verified through `/auth/v1/user`. It does not fabricate identities and rejects service-role/secret keys. It validates the exact supplied project ref/HTTPS host before any request. Default mode is read-only; writes are opt-in and blocked for current production ref. No real account credentials are stored or hardcoded. No raw body/error/JWT is printed. Network timeouts are bounded, no automatic retry. Safety regression tests are [separate from live acceptance](../tool/test_verify_auth_backend.py).

Supply process environment locally through your secret manager: `STUDYDECK_TEST_URL`, `STUDYDECK_TEST_PUBLIC_KEY`, `STUDYDECK_TEST_A_JWT`, `STUDYDECK_TEST_B_JWT`. Never paste tokens/client secrets into chat, repo or shell arguments. The two JWTs must belong to independent disposable accounts on a separately approved staging project. To run read-only checks:

```powershell
python tool/verify_auth_backend.py --approved-project-ref <approved-staging-ref>
```

Read mode covers public Auth/Data API, private-profile denial for anonymous, own/cross-account profile reads, users/learning_logs/decks isolation and approved-only course visibility. Missing table fails rather than being counted as successful access denial. Exit 2 means BLOCKED/UNVERIFIED, not PASS. For separately approved staging writes only, test-account owners must confirm actual consent (`STUDYDECK_TEST_CONSENT_CONFIRMED=yes`) and run:

```powershell
python tool/verify_auth_backend.py --approved-project-ref <approved-staging-ref> --allow-test-writes
```

Write mode exercises consent/profile creation, fresh onboarding completion/readback/idempotency, profile sync/update, forged-owner RPC/insert/update/ownership denial. Both test profiles are created before denial checks; victim data must exist and remain identical when reread using the victim JWT. It retains disposable test rows for inspection; there is no destructive cleanup. A violation can modify test data, so never run with real learner accounts. Fresh accounts are required for each complete write run. Set `STUDYDECK_TEST_APPROVED_COURSE_ID` and `STUDYDECK_TEST_PENDING_COURSE_ID` to distinct known staging fixtures (with independently reviewed statuses) to verify positive catalog access and negative pending access for anonymous/A/B; without them the harness reports BLOCKED rather than claiming catalog acceptance from an empty result. No content is imported or approved by the harness. Coverage does not certify every user-owned table, token refresh, native session persistence, OAuth, concurrency or storage. Keep those explicit manual/remaining gates.

Actual run on production in **read-only mode**: public Auth/Google checks PASS, onboarding access FAIL at missing table; no JWT identity/writes executed. Two-identity live acceptance remains BLOCKED. Harness safety tests are mocks and do not count as live tests.

### Dashboard and device instructions

- Supabase target: `sxrbxlsuuqidjrpgzxwb`. Google provider is publicly enabled; Dashboard redirect allowlist and Google Cloud configuration remain UNVERIFIED. In Google Cloud verify web OAuth client and authorized callback `https://sxrbxlsuuqidjrpgzxwb.supabase.co/auth/v1/callback`. Review consent screen/test-user access without exposing client secret.
- Supabase redirect allowlist must contain the existing mobile callback `studydeckai://login-callback`. It matches `SupabaseConfig.authRedirectUrlMobile`, `supabase/config.toml` local auth setting, and Android manifest scheme `studydeckai` / host `login-callback`. Local config is not evidence the remote allowlist is set. Web OAuth currently passes `redirectTo: null`; validate the actual site URL rather than assuming the declared unused web callback is active.
- After approved schema rollout, use two test accounts and record results (PASS/FAIL/date/build/device, without identity tokens): A new learner Welcome → survey → result → explicit consent → Google → sync/readback → Home; B returning learner Welcome → login → Google → profile → Home; incomplete profile resumes onboarding; cancel OAuth preserves draft and allows retry.
- Close/reopen app and force-stop/restart; verify session restoration and real token refresh, no Home flash before profile verification. Logout then switch A→B→A; inspect real profile and local learning state for cross-account leakage and late-response contamination. Cancel sign-out confirmation preserves state.
- Verify four tabs, back navigation, offline profile loading, reconnect/manual retry, backend-configuration error, expired session/re-login, permission denial, duplicate taps and no navigation loops. Fresh-install testing must use a spare emulator/device; do not clear existing user data merely to test.
- Existing Pixel 7 Pro emulator startup/build is verified; full live OAuth/onboarding/device scenarios and physical hardware remain UNVERIFIED/BLOCKED by schema/test setup. Startup alone is not acceptance.

## Verification and remaining status

Local SQL/PGlite clean/upgrade/data-preservation/RLS groups PASS; 14 baseline Python tests PASS, expanded to 18 PASS with harness safety cases; source and final APK secret scans 0 findings; public Auth settings 200/Google enabled; remote metadata/migration list/dry-run verified.

| Check actually executed | Result / boundary |
|---|---|
| Client worker full Flutter suite | 171 PASS (+12 over baseline 159); before two final stale-kind corrections |
| Client worker final targeted auth/classification suite | 34 PASS after final corrections; existing assertions retained |
| Client worker final `flutter analyze --no-pub` | PASS, no issues after final corrections |
| Changed Dart formatting | PASS; final format covers LearnerSetup/auth regressions, earlier completed format covers other changed files |
| `flutter pub get --offline` | PASS; only http dev→main dependency role changed, version 1.6.0 retained |
| Main final full Flutter suite: flutter test --no-pub --reporter compact | PASS, 171 tests on final source (01:04); original 159 retained |
| `python -m unittest discover -s tool -p 'test_*.py'` | 18 PASS, includes four harness safety tests; not live acceptance |
| `node tool/test_database.mjs` | PASS local PostgreSQL WASM clean/upgrade/preservation/ownership/onboarding groups; JWT fixtures, not signed live identities |
| Final `flutter build apk --debug --no-pub -t lib/main.dart` | PASS after final source changes |
| Emulator `adb install -r`, force-stop/start | PASS; existing data not cleared; screenshot visually confirms Welcome, not authenticated profile error/Home |
| `python tool/scan_secrets.py` and `--apk build/app/outputs/flutter-apk/app-debug.apk` | Both PASS, 0 findings within scanner coverage |
| `python tool/check_markdown_links.py` | 31 Markdown files, 250 local links, 0 missing |
| `git diff --check` | PASS, existing Windows line-ending notices only |

Two older client-worker sandbox wrapper sessions produced no output and were excluded from success claims; completed subsequent commands supply the results above. No mocked visual integration rerun or release performance claim. The emulator currently has no verified authenticated acceptance session, so the revised backend-error UI is widget-tested but not claimed as live-device error-screen evidence. The live API harness correctly FAILs at missing onboarding schema and never reaches two-user/RPC mutation checks on production.

Phase 5.1 cannot be DONE until approved schema/API rollout, real Google login, profile synchronization/Home, session restoration, logout/account switching, two real JWT RLS and device checks pass. Phase 2–5 statuses are not automatically promoted. No Phase 6/content import/Recommendation/RAG/Agent changes.

| Acceptance group | Current status |
|---|---|
| FIX-001 configuration | VERIFIED source/CLI/emulator project match; physical/release runtime and remote Dashboard fields UNVERIFIED |
| FIX-002 migration history | VERIFIED initial applied, three pending; no history repair |
| FIX-003 PGRST205 root cause | VERIFIED absent table/RPCs and unapplied migrations; not cache-only |
| FIX-004 safe rollout | PREPARED, dry-run PASS; backup/staging/production apply BLOCKED approval |
| FIX-005 error classification | IMPLEMENTED client; automated results below |
| FIX-006 user-facing states | IMPLEMENTED scoped error UI; full device acceptance pending |
| FIX-007 auth guard | Regression scope implemented; live session/device acceptance UNVERIFIED |
| FIX-008 Google OAuth | Provider enabled/config matches source; actual Google flow/allowlist/Cloud console UNVERIFIED |
| FIX-009 real integration | Harness implemented; public read-only run detects blocker; successful identity/RPC run BLOCKED |
| FIX-010 real JWT/RLS | Harness prepared, two independent real test identities not supplied; BLOCKED |
| FIX-011 device | Emulator present and normal APK builds; real-backend end-to-end and physical device UNVERIFIED |

Phase 5.1 changed-file scope: production `lib/services/setup_error.dart`, `learner_setup.dart`, `auth_service.dart`, `user_service.dart`, `lib/features/auth/login/screens/learner_setup_screen.dart`, `pubspec.yaml` dependency role (and lock metadata if regenerated); Flutter regressions `test/unit/setup_error_test.dart`, `test/unit/authentication_state_test.dart`; tools `tool/verify_auth_backend.py`, `tool/test_verify_auth_backend.py`; SQL metadata audit `supabase/tests/phase5_1_readonly_audit.sql`; this report/metadata snapshot, CURRENT_STATE, GAP_ANALYSIS, ROADMAP, TASKS, AUTHENTICATION_FLOW, PHASE5_REVIEW, CHANGELOG and supabase/README. Existing `docs/database_test_results.json` and public Auth settings snapshot were regenerated by their existing verification tools. Other working-tree changes predate this phase and are not claimed as Phase 5.1 implementation.
