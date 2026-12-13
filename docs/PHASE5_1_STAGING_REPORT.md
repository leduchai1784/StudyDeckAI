# Phase 5.1B — Cloud staging migration and real backend acceptance

2026-12-13. **PARTIAL / cloud staging execution BLOCKED by missing confirmed staging project. Production NO-GO.** Owner accepted local Phase 5.1 and selected a separate Supabase cloud staging environment. Production `sxrbxlsuuqidjrpgzxwb` is explicitly not approved for migration. No Phase 6, deployment, paid service, content approval or AI Gateway enabling.

## Environment separation and current result

| Environment | Evidence / status |
|---|---|
| LOCAL | Flutter/Python/PGlite verification only; PostgreSQL WASM auth claims are fixtures, not real JWT/OAuth |
| CLOUD STAGING | No staging project ref has been confirmed; no cloud migration, seed, OAuth configuration or JWT test has been executed |
| DEVICE | Existing emulator can run the production-configured debug APK; this phase has no staging-configured authenticated device acceptance |
| PRODUCTION | Read-only SQL metadata/counts and backup/project-list inspection; initial migration only; onboarding table/RPCs remain absent |

CLI 3.6.0 lists two healthy cloud projects: `sxrbxlsuuqidjrpgzxwb` (StudyDeckAI, production) and `ddbvzrzsqoaacsprlmah` (older StudyDeck). **The older project is not approved staging and was not repurposed or modified.** CLI project-list reports no linked target, while the previous cached linked-project record names production; all inspection commands explicitly specify the production ref and do not rely on that cache. No link command was executed. Docker daemon is unavailable; owner explicitly chose cloud, so Docker/local Supabase is not the acceptance route.

Actual organization subscription tier is **UNVERIFIED**: project/organization CLI responses do not include it. Current official [billing documentation](https://supabase.com/docs/guides/platform/billing-on-supabase) describes two active Free projects across organizations where the user is owner/admin. Two healthy projects are already visible, so free capacity for a third must not be assumed. No project was created, paused, deleted, transferred or upgraded; no paid branching/PITR/add-on enabled.

## Production preflight — counts, not learner data

Administrative [read-only query](../supabase/tests/phase5_1b_preflight.sql) and [sanitized result](phase5_1b_production_preflight.json) contain only aggregate counts and schema/policy metadata, no email, user identity, JWT, password, private file path or profile values.

- Public application tables: **32**, all 32 verified RLS-enabled in this preflight.
- Auth accounts: **1**; existing `public.users` profiles: **1**. `learner_onboarding` table is **absent**, not an empty verified profile table.
- Migration history: **20261212044447 only**; all three requested migrations pending.
- RLS: **43 public policies**, definitions/roles/commands in the snapshot. Public function inventory: **1** (`rls_auto_enable`, returns event_trigger rather than an onboarding RPC); required consent/completion/profile-sync functions absent. Effective authenticated table-wide INSERT/UPDATE grants on users are false; UPDATE(role) is false, UPDATE(id) currently true at column level and is revoked by the pending integrity file. Existing owner WITH CHECK still governs rows; column permission alone is not permission to change identity to another account.
- Foreign keys: **35**, all validated, **0 orphan rows across all 35 checks** (including composite key equality handling).
- Storage: **0 buckets**, **0 object metadata records**. This is not proof of a tested Storage backup/restore path.

Every catalog table below has **1 existing row**. Aggregate impacted catalog rows: **18**. Production has no review_status column yet, so approved/pending/rejected counts are **not applicable before migration**, rather than invented zeros from a nonexistent column.

| Actual catalog module / tables | Existing records | Expected immediate migration state (not applied) |
|---|---:|---|
| Grammar/course path: courses, lessons, quizzes, questions | 4 | 4 pending; no default approved access |
| Vocabulary: vocabulary, eduwords | 2 | 2 pending; nullable lesson linkage respected |
| Listening: listening_tests, listening_sections, listening_questions | 3 | 3 pending; parent visibility also required |
| Dictation: dictation_exercises, dictation_sentences | 2 | 2 pending |
| IPA: ipa_categories, ipa_questions | 2 | 2 pending |
| Reading: reading_tests, reading_passages, reading_questions | 3 | 3 pending; ancestor visibility required |
| Speaking: speaking_topics, speaking_questions | 2 | 2 pending |

The other 13 learning/owned tables affected by new consent policies each contain **0 rows**: decks, flashcards, documents, document_chunks, learning_logs, recommendations, writing_submissions, quiz_results, quiz_answers, listening_results, dictation_submissions, reading_results, speaking_practice_records. Their combined affected learning rows are **0 at this snapshot**; this is time-bound, not a guarantee at rollout. No existing learning progress references are present in these tables; foreign keys remain validated. The actual legacy-activity backfill would therefore create **0 legacy onboarding rows** at this snapshot, and the one account still needs explicit consent/profile flow.

`vocabulary`/`eduwords` counts are cloud-table counts, not an inventory of all packaged IELTS/CEFR assets. Reading/listening/speaking have actual tables. Writing has a user-submission table, with prompts partly local; personal flashcards are owner/deck content and not a review_status catalog table. No new cloud Writing prompt table, IELTS score, CEFR equivalence or hidden content engine is invented. Existing pending 380 IELTS cards are untouched and unapproved.

## Independent migration review and compatibility

No migration file was modified; initial applied migration remains unchanged. Dry-run is only a deployment preview. Review below considers SQL, current Flutter contracts and executed clean/upgrade tests; the separate Codex pane review is incorporated when available.

### 20261212150900 — onboarding / consent

- Creates `public.learner_onboarding`: user_id UUID primary key/FK to public.users (cascade delete), consent versions/timestamps/age declaration, draft ID/responses/time/completion, legacy flag and created/updated timestamps. Checks constrain declaration and allowed study minutes. PK is the lookup index; no additional explicit index.
- Backfill is INSERT…SELECT from distinct existing activity-owner union joined to users, setting only legacy_learning=true. It does not invent survey answers, completion or consent. With current production counts, no rows qualify. Future preflight must recompute this.
- Enables RLS; authenticated SELECT is owner-only; direct writes are withheld from normal users and performed through typed RPCs. Adds restrictive current_consent_required policies to the 13 learning tables, retaining existing owner policies. Restrictive policies combine with existing permissive policies; they do not grant access on their own.
- Adds has_current_learner_consent, accept_learner_consent and complete_learner_onboarding. SECURITY DEFINER functions have empty search_path and qualified objects; consent/completion verify session ownership, input and versions. Helpers/RPCs revoke PUBLIC/anon execution and explicitly grant authenticated where required. Auth metadata is presentation only, not a role grant.
- A legacy user without consent sees profile/consent flow before private learning; data is hidden, not deleted. Consent refusal never becomes automatic acceptance. New activity writes are denied until current consent. Profile/users SELECT remains available for profile setup; consent is not bypassed to reach Home.
- Requires initial users and all referenced learning tables. Mid-sequence exposure is unsafe: stage as a controlled sequence with current client held until the integrity migration finishes. First completion RPC is superseded by the next file's stricter implementation.

### 20261212160000 — learner profile integrity

- Requires onboarding migration. Adds private helper schema/function with revoked public access; typed optional targets/skills/topics/placement, onboarding_version>0, generated learning_goal and self_assessed_level from survey responses.
- Adds completion invariant: a completed row requires valid draft ID, JSON answers and supported minutes. Other checks cover IELTS increments/range, CEFR enum values, skills subset, topic cardinality and placement JSON object. Optional values remain null; no fabricated placement or level conversion.
- Replaces completion RPC with stricter immutable draft/payload idempotency, row lock, explicit replacement/CAS and current consent. Does not rewrite existing answers. Existing invalid externally inserted completed rows would fail constraint validation: stop for remediation review, do not delete data or weaken the constraint.
- Adds sync_learner_profile() with identity from auth.uid/auth.users; no client-supplied owner/role. Preserves existing profile role/learning fields during metadata synchronization. Revokes client writes to ownership/audit timestamps; grants only intended editable profile columns. No new duplicate profile table/index, no bulk UPDATE/backfill.
- Flutter LearnerOnboarding columns and session-owned RPC parameter contracts require this file; applying only the onboarding table is insufficient. Two-API profile edits may leave Auth metadata updated when public sync fails; client now reports that partial state and retains retry/error classification.

### 20261212161000 — approved-only catalog

- Adds review_status TEXT NOT NULL DEFAULT pending with a three-value constraint to exactly 18 tables above. No destructive data deletion, bulk review approval or explicit new index. All existing rows read as pending immediately after commit.
- Adds restrictive SELECT policy for anon/authenticated: row must be approved and the linked parent/ancestor must be visible through its own RLS. Nullable vocabulary/quiz lesson links are explicitly handled. Existing parent FK indexes/queries need staging query-plan/performance checks; no performance guarantee follows from tiny fixtures.
- Courses/lessons/quizzes/questions, listening sections/questions, dictation sentences, IPA questions, reading passages/questions and speaking questions can be hidden by pending parent even if a child is approved. This is intentional eligibility, not a broken retry case.
- Immediate catalog impact is potentially **empty remote catalog**, even though rows/history remain intact. Personal decks/cards remain owner- and consent-scoped; pending referenced vocabulary might be unavailable to card-detail joins. Existing Flashcard/Reading/Writing/Speaking/Listening practice routes also read local assets in places, so this migration alone does not establish unified approved-content governance.
- Requires initial catalog tables; apply after the other two by version order. Do not approve all records or disable RLS to restore a populated UI. Content Foundation must later review/license a small eligible set through a separately approved workflow. No Phase 6 work is started here.

Recovery: every pending file is transactional, so verify rollback/history after a failure. After commits, prefer a reviewed forward fix preserving added answers/status/history. An app rollback does not reverse new grants/consent/catalog semantics. No DROP/TRUNCATE/reset/history repair, false applied records or permissive-policy rollback. Restore requires a separately verified full backup and isolated restore drill; none has been executed.

Independent review by the separate Codex pane found no unconditional owner-check bypass or parent-policy recursion in the reviewed source, with these additional material gates incorporated here:

- **Legacy snapshot race:** backfill occurs once before restrictive policies finish installing. A concurrent first activity write may miss legacy classification while its history survives. Quiesce writers during rollout or separately approve a reconciliation design; verify the race on cloud staging. Sequential CAS tests do not prove multi-session concurrency.
- **Referenced content visibility:** surviving progress/cards/recommendations may reference pending/rejected hidden catalog rows. Exercise details/deep links and empty states without deleting progress or fabricating content.
- **First-consent email collision:** a stale public.users email can collide with another Auth account and raise 23505. Added a disposable SQL regression after review: first consent fails without creating partial profile/consent or overwriting the old account. Local PASS does not resolve real identity drift; any repair needs explicit ownership verification.
- **Effective permissions and existing predicates:** revoking column grants does not cancel drifted table-wide grants; this preflight found no table-wide INSERT/UPDATE grant for authenticated users. Existing permissive predicates also require system vocabulary/system quizzes and published listening tests, so approved status alone does not grant access.
- **Not an atomic three-file rollout:** after onboarding commits, a later failure leaves consent restrictions active and the first, weaker completion implementation in place until integrity finishes. Hold client rollout and validate exact partial states/recovery on staging.
- **Model boundaries:** generated survey labels are self-assessment only; target numeric precision coerces before CHECK (higher-precision values may round), and topic/skill arrays do not define a complete future personalization contract. Targets are not normal public client-writable fields here. No consent revocation/history system or app-wide content governance is added.

Exact structural addition: initial onboarding contributes 14 columns and four PK/FK/CHECK constraints; the PK is the only new index. Integrity contributes 9 columns (including two generated labels) and eight CHECK constraints. Catalog contributes 18 review_status columns, 18 status CHECKs and 18 restrictive SELECT policies. Onboarding adds 13 restrictive consent policies plus one owner SELECT policy. Function signatures/grants and every modified file remain available in the unchanged SQL; the independent working review is retained in ignored scratch, not treated as live evidence.

## Executed LOCAL catalog and consent checks

Expanded `tool/test_database.mjs` records per-table pre/post catalog counts and anonymous access immediately after the upgrade, before its existing disposable approved-fixture regressions. Result: all **18 local fixture rows preserved**, all **18 pending**, approved/rejected **0**, anonymous accessible **0**. This is LOCAL simulation, not a production or cloud staging before/after measurement. Existing SQL tests also verify approved-only access and pending-parent hiding using explicit disposable fixtures; no cloud content was approved.

New [local consent regression](../supabase/tests/phase5_1b_consent.sql) verifies legacy history present → hidden without consent → visible after explicit fixture acceptance → hidden on stored version mismatch; superuser count confirms history never deleted. Invalid version acceptance is rejected, first-consent email collision rolls back without a partial profile/consent, and acceptance does not fabricate survey completion. Existing onboarding SQL tests cover new-user/no-consent denial, valid consent, duplicate consent timestamp preservation, forged-owner denial and completion/idempotency/CAS. Existing Flutter tests cover cancellation, guest draft preservation, errors and account isolation. These are not evidence of real Google consent or signed JWTs.

## Backup and recovery gate

Actual `backups list --remote=sxrbxlsuuqidjrpgzxwb` returned walg_enabled=true, pitr_enabled=false, backups=[] and no physical_backup_data. **No usable restore point is verified.** WAL-G enabled is not proof of an available or tested recovery point. Subscription plan remains unknown; do not infer Free just from an empty list or enable paid PITR.

According to current [Supabase backup documentation](https://supabase.com/docs/guides/platform/backups), paid daily-backup retention varies by plan; free projects should keep off-site logical exports. Database backups contain Storage metadata, not Storage object bytes. Custom-role passwords and external OAuth configuration also need separate recovery handling. This phase creates no personal-data backup in Git or scratch and performs no remote restore.

Required backup manifest before any future production approval:

| Component | Required coverage / verification |
|---|---|
| Schema/RLS/grants/RPCs/extensions | Reviewed logical schema/roles or supported physical backup; compare objects/signatures after isolated restore |
| Application rows | Full data export or supported physical backup; row counts/integrity and constraints restored, not schema-only dump |
| Migration history | Explicit supabase_migrations schema/data; verify all versions separately (CLI defaults may exclude managed schemas) |
| Auth | Verify supported auth schema/data coverage, identities and a test login/refresh after isolated restore; never copy real production accounts to acceptance staging just to test OAuth |
| Storage | Current metadata count 0 and bucket count 0; if changed, inventory/export actual files separately and verify byte hashes/access policies, not only storage.objects rows |
| Platform config/secrets | Secure external recovery record for Google client/allowlist/site URL/project settings; never put secrets/passwords or raw config exports in repository |

Before exporting, owner must designate encrypted access-controlled storage outside the repository with retention/access owner. CLI `db dump --help` was checked: schema/default, --role-only, --data-only/--use-copy, --schema and --remote are supported. A complete recovery set needs separate reviewed schema/role/data/managed-schema handling; do not label a default schema dump a full backup. CLI dump path normally needs Docker/pg_dump; unavailable locally at this inspection. An approved trusted backup workstation or Dashboard-supported backup path is required. No credential reset is authorized. Validate native PG17 restore compatibility; the PostgreSQL WASM tests are not a backup restore drill.

## Cloud staging setup — owner interaction required

1. Open organization Billing and verify actual plan/project quota in [Supabase Dashboard](https://supabase.com/dashboard). If no free slot is available, stop and choose an explicitly authorized cost-free arrangement; do not pause/delete the old project or buy a plan/add-on automatically.
2. Create a separate cloud project named `StudyDeckAI-staging` only if Dashboard confirms the selected arrangement has no new charge. Keep database password in your password manager, not chat. Use a compatible Postgres version/region. Do not rename or repurpose production/old project.
3. Send **only the public staging project ref** and confirm it is the approved acceptance environment. No key, JWT, client secret or password is needed in chat. Main agent will verify ref != production, project identity and baseline before any mutation.
4. New project starts empty: apply **only the unchanged initial migration** first from an isolated local workdir containing that one file, producing the same baseline version/schema as production. Use synthetic fixture accounts/content, never production PII. No seed_demo_account or pending IELTS import on cloud without review.
5. Recheck schema/history against production baseline. Dry-run the remaining three files and assert exact pending list/order. Apply on the confirmed staging ref only, recheck each migration and save metadata/counts per step. A preexisting table/version mismatch is a stop condition, not a reason for repair/reset.
6. For CLI use explicit `--remote=<confirmed-staging-ref>` on every command and a separate workdir; never change the repository production link/config to select staging. Preparation and production gates are detailed in [production checklist](PRODUCTION_MIGRATION_CHECKLIST.md). No command with a placeholder is an execution authorization for production.
7. Configure staging Google Provider in Dashboard using the staging callback `https://<staging-ref>.supabase.co/auth/v1/callback` and allowlist the existing mobile `studydeckai://login-callback`. Store Google secret locally in Dashboard only. In Google Cloud add the staging HTTPS callback to the chosen test OAuth client, check consent screen/test-user permissions and leave production callbacks intact.
8. Current Flutter backend config is static production and must not be overwritten to test staging. Before a staging APK is built, add/review an explicit environment selection with unchanged production defaults and refusal of production target in staging mode; supply staging URL/public key through an ignored local build config. This wiring is a prerequisite, not claimed implemented/tested in this audit. A staging acceptance build must identify its target in non-sensitive diagnostics and use separate app/session storage where appropriate.
9. Owner signs in with two independent Google test accounts on staging; supply short-lived JWTs only through local process environment/secret manager. Run [real API harness](../tool/verify_auth_backend.py) with approved staging ref, explicitly consented disposable accounts and known reviewed approved/pending synthetic fixture IDs. No service-role identity simulation.
10. Execute A new user, B returning user, incomplete survey, cancel, restart/refresh, logout and A→B→A, consent refusal/version handling, offline/reconnect/retry, four tabs and late-response isolation. Record build/ref/device/date and safe screenshots. Do not mark OAuth/DEVICE/JWT gates complete from startup or mocked HTTP.

No cloud migration can execute until step 3 supplies and confirms the staging target. Owner's current instruction selects cloud; it does not select or authorize mutation of the older StudyDeck project.

## Regression, Git checkpoint and remaining blockers

This phase reran 171 Flutter tests PASS, 18 Python tests PASS, analyze clean, existing SQL plus new catalog-impact/legacy-consent checks PASS. Final APK/scans/links are recorded in the verification update below. Real backend harness remains BLOCKED by absent confirmed staging/environment/two test identities; production has the known missing schema and is never used for write acceptance.

Git checkpoint before report creation: **72 tracked changed paths, including 5 deletions**, and **113 untracked individual files**. Prior Phase 2–5.1 work is retained; this is a dirty-worktree snapshot, not a new Phase 5.1B diff attribution. `git diff --stat` covers tracked paths only; untracked docs/tests/assets must be reviewed separately.

Proposed commits, only after separate approval: (1) Phase 2 security/disabled-AI contracts/scanner tests, (2) Phase 3 auth/profile/migrations and SQL contracts, (3) Phase 4 scoped storage/account-isolation and tests, (4) Phase 5 theme/fonts/components/four-tab UI and UI tests, (5) Phase 5.1 classification/harness/regressions, (6) Phase 5.1B preflight/consent/catalog diagnostics/checklists. Shared auth/routes/manifests/docs need hunk-level review because phases overlap; do not commit all files by directory blindly.

Secrets scanner has pattern limits and does not certify PII absence in binary assets/screenshots/datasets. Existing public publishable key in client is intentionally non-secret but must be explicitly reviewed under the owner's requested no-API-key commit rule before committing; no key value is copied to these reports. Exclude all backups/JWT/secret files, scratch, runtime config, test/anh personal screenshots/photos and unapproved learning datasets from proposed commits until reviewed. Do not commit user screenshots/photos automatically. No backup was created and no commit/push performed.

Go/No-Go: **NO-GO production**. Root cause still present remotely. Cloud staging, recoverable backup, isolated restore, OAuth, real two-JWT/RLS/consent, staging APK/device acceptance and catalog continuity remain open gates. SEC-001 PARTIAL, AI Gateway disabled and Phase 6 unstarted.

## Final verification and handoff

| Check executed this phase | Actual result |
|---|---|
| `flutter test --no-pub --reporter compact` | PASS, **171 tests**, no removed/weakened Flutter assertions |
| `flutter analyze --no-pub` | PASS, no issues |
| `python -m unittest discover -s tool -p 'test_*.py'` | PASS, **18 tests** |
| `node tool/test_database.mjs` | PASS, clean/upgrade/data-preservation/ownership + new catalog-impact and legacy/version/collision consent checks; **LOCAL only** |
| `flutter build apk --debug --no-pub -t lib/main.dart` | PASS; existing production-configured artifact, not a staging build |
| Source/APK secret scanner | 0 findings within scanner scope; does not certify screenshots/datasets free of PII |
| Markdown validation | PASS, **33 Markdown files / 274 local links / 0 missing** |
| Production public API harness smoke, read-only | Auth/Google configuration PASS; **FAIL at missing onboarding API** as expected. This is not a successful RLS denial or live identity acceptance |
| Cloud staging migrations / real JWT/OAuth / staging device | **BLOCKED / not run**, no staging ref/configuration/test identities |
| Backup capture / isolated restore | **NOT RUN / UNVERIFIED**, no listed restore point; no raw personal-data export |

Phase 5.1B edits: new `supabase/tests/phase5_1b_preflight.sql`, `supabase/tests/phase5_1b_consent.sql`; extended `tool/test_database.mjs`; generated `docs/phase5_1b_production_preflight.json` and existing `docs/database_test_results.json`; this report and PRODUCTION_MIGRATION_CHECKLIST; current-state/gap/roadmap/tasks/authentication/changelog/Phase5.1 report and supabase/README updates. No Flutter application or migration source file was changed in this phase. The reviewed migration hashes remain unchanged.

Next required interaction: owner creates/confirms a separate **cloud** staging project after checking actual Billing/quota/no-new-cost status, then sends only its public project ref. Pause before any environment-dependent writes until that ref is received and verified. This handoff does not request production approval: production remains explicitly prohibited for this session.
