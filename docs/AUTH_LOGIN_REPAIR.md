# Google login repair — 2026-12-13

Owner requested fixing the real post-Google login failure and approved the exact Cloud apply through the command approval prompt. Scope: deploy the existing onboarding/profile contract required by the current app, then retry on the running emulator. This is a narrow DB-01/AUTH-01 operational exception; no general Phase 3 expansion, AI enablement or phase acceptance.

## Current result

Both listed migrations applied successfully through CLI migration history. Fresh read-only verification confirms 33 public tables with RLS enabled on all 33, four onboarding/consent/profile RPCs with fixed empty search_path, no anonymous RPC execution, authenticated owner-only onboarding SELECT and no direct authenticated INSERT/UPDATE. One account, one profile and one current consent exist. All original table counts are unchanged; the only new table has one onboarding record. All 36 FKs validate with zero orphans. Catalog review migration remains pending; no review columns added. Public onboarding probe returns 401/42501 (anonymous access denied), replacing 404/PGRST205.

The same real Google session recovered by tapping Retry into authenticated survey. Owner completed their own survey and confirmed completion. Fresh count-only SQL verifies one current consent and one completed onboarding record. Actual Learning/settings screens were observed; opening the normal app again successfully loads Home from the persisted session with no schema error or repeated onboarding. No personal answers, identity values, tokens or screenshots are included in this report. This real account/emulator path (Google return -> consent -> survey save -> Cloud readback -> private screens/Home -> reopen Home) is INTEGRATION_VERIFIED/DEVICE_VERIFIED. Full auth matrix, cross-user real JWT/RLS, process-kill behavior, Phase 3 and cryptographic gateway-token acceptance remain unaccepted. Emulator left running at Home. No data or consent was fabricated.

## Verified failure and prepared change

Normal app returns after owner-assisted Google authentication but cannot load its learner profile. Public API probe: HTTP 404/PGRST205. Fresh administrative read-only preflight confirms missing `learner_onboarding`, only initial migration applied, 1 Auth account/1 profile, 32 public tables, 35 validated FKs without orphans, no learning-history rows in consent-restricted tables and no Storage objects.

Apply only these unchanged existing migrations, using the isolated Git-ignored `scratch/auth-repair` CLI workdir:

| File | SHA-256 |
|---|---|
| `20261212150900_learner_onboarding.sql` | `45d902622e92f7929df6ef38871521dab03e7ef3e8df185aadb7ab46fe9cbec7` |
| `20261212160000_learner_profile_integrity.sql` | `8935ec9c4cf4ce6f11eb4d1c97f9c8c6bc3a20bd72bf069d49ef5ab04d02f102` |

CLI 3.6.0 dry-run against **StudyDeckAI / sxrbxlsuuqidjrpgzxwb / Free** returned exactly those two files, zero seeds and zero roles. `--skip-vault` excludes Vault changes. Initial schema will not replay; `20261212161000_approved_catalog_access.sql` is excluded from this repair. No new Cloud project or paid provider is needed.

The change adds the owner-scoped onboarding table, consent/completion/profile-sync functions and validation, restricts profile audit-field writes and requires consent for existing private learning tables. Existing data is retained; catalog grants/review status are untouched. Consent is never fabricated or backfilled as accepted. A returning user may need to confirm consent again and complete the survey before Home.

## Validation and approval boundary

- Fresh `node tool/test_database.mjs`: PASS, including clean/upgrade, ownership, consent visibility, data preservation, idempotency and rollback tests. PostgreSQL WASM fixtures do not certify Cloud Auth/RLS.
- Current app regression before repair: 171 Flutter unit/widget PASS, 1 mocked emulator UI PASS, analyze clean. No application source change is needed for the missing schema.
- Read-only logical backup CREATED at 2026-12-13 11:46:41 UTC: 602700 bytes, SHA-256 `11f818846f457fb09e13d8f2ea7f66a0bffea5bf7e371cb606f8852ed70e9e0c`. Full pg_restore decoding and Auth/migration-history entries verified. Stored only under ACL-restricted Git-ignored `scratch/auth-repair/private-backup/20261213-184530`. Not encrypted; actual restore drill remains UNVERIFIED. Archive decoding is not tested disaster recovery.
- AGENTS.md requires explicit action-specific Cloud migration authorization. Prior blanket staging-only guidance is historical under current single-project governance; this narrow production exception still needs approval. Existing backup encryption/isolated-restore acceptance has not been established and must remain explicit in the operational decision.

Approved and successfully executed apply command:

```powershell
& 'C:/Users/lehai/AppData/Local/npm-cache/_npx/aa8e5c70f9d8d161/node_modules/@supabase/cli-windows-x64/bin/supabase.exe' db push --workdir scratch/auth-repair --remote=sxrbxlsuuqidjrpgzxwb --skip-vault --yes
```

After approval/apply: re-read migration history, table/RLS/RPC/grants and counts; probe the API; retry the real app; have owner confirm actual consent/answers where needed; verify routing and session retention. No token extraction, reset, history repair, automatic survey answers, fabricated scores or RLS bypass.

Each file is transactional. On failure, inspect actual history and rollback state before proceeding. After commit use a reviewed forward fix, retaining new data; no destructive rollback or automatic restore. Unrelated catalog migration remains pending. No commit/push/deploy or full phase acceptance follows from fixing login.
