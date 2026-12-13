# Production migration gate — Phase 5.1B

Current narrow exception (2026-12-13): owner subsequently approved exact two-file onboarding/profile apply; both are now in Cloud history. [Repair report](AUTH_LOGIN_REPAIR.md) records tests, backup limits and actual device recovery. Historical three-file/catalog rollout gates below were not all satisfied and are not retroactively marked PASS. Remaining catalog migration and broader rollout remain unapproved.

**NO-GO (2026-12-13). No production migration is authorized in this session.**
Target `sxrbxlsuuqidjrpgzxwb` is production. Owner chose separate Supabase cloud staging first. The older `ddbvzrzsqoaacsprlmah` project is not designated staging. [Current staging/preflight report](PHASE5_1_STAGING_REPORT.md) is the evidence/status source; [existing migration guide](../supabase/README.md) remains canonical for SQL semantics/recovery.

## Required gates before requesting production approval again

- [ ] Owner confirms a separate cloud staging ref and actual organization plan/quota; no implicit paid creation, branching, PITR or repurposing existing projects.
- [ ] Staging baseline matches unchanged initial migration `20261212044447` and relevant production schema/grants; synthetic representative data only.
- [ ] Three pending migration hashes match the reviewed [Phase 5.1 snapshot](phase5_1_backend_audit.json); no applied-file edits or migration repair.
- [ ] Staging dry-run identifies exactly `20261212150900`, `20261212160000`, `20261212161000`, in that order.
- [ ] All three apply successfully on staging, with metadata/history validation after each step; no production mutation.
- [ ] Before/after catalog counts, approved/pending/rejected and real anon/A/B visibility measured; pending-parent behavior verified and existing progress/card references remain intact.
- [ ] Catalog continuity decision approved: remote catalog can be empty with all existing rows pending. No automatic approval of catalog/380 IELTS cards and no RLS bypass.
- [ ] Consent new/legacy/valid/version-mismatch/refusal behaviors verified. Consent absence hides learning data without deleting history; survey draft preserved.
- [ ] Staging Google OAuth A/B flows, cancellation, actual profile synchronization/Home, restart/refresh/logout/A→B→A and network/retry pass on actual staging APK/device.
- [ ] Two real independent JWTs pass own/cross ownership and RPC/idempotency checks; approved positive fixtures and pending negative fixtures exist so empty results do not create false PASS.
- [ ] Approved staging app configuration is separate from production defaults/session storage; no service-role or OAuth secret in client and no hardcoded staging key.
- [ ] Actual production backup plan/tier verified in Dashboard. Current API returned no listed restore points and PITR false; WAL-G true does not satisfy this gate.
- [ ] Full recovery manifest covers schema/data/Auth/migration history/RLS/RPC/grants and Storage bytes if any, plus platform/OAuth config separately. Schema-only dump is insufficient.
- [ ] Backup is encrypted, access-controlled and outside Git/repository; owner/retention/checksum and capture time recorded without secrets.
- [ ] Isolated restore succeeds on a separate compatible PG17/Supabase environment; counts/FKs/policies/RPC/history/login and files checked. PGlite migration tests are not restore verification.
- [ ] Final regression/scans/links pass; secret/PII/backup exclusion and overlapping dirty-worktree hunks reviewed. Separate commit/push/deploy approval remains required.
- [ ] Maintenance window, lock/timeout strategy, responsible operator and forward-fix/recovery decision owner confirmed.
- [ ] New explicit production approval records exact target, exact migration files/hashes and expected consent/catalog/client impact.

## Safe cloud staging sequence after ref confirmation

Use the inspected Supabase CLI 3.6.0 or re-read help if changed. Every hosted command must carry an explicit confirmed ref; do not change the current repository link to choose staging. Before any apply, stop if the ref equals `sxrbxlsuuqidjrpgzxwb`, is empty, is the unapproved older project or differs from owner confirmation.

For a newly created empty staging project, prepare an ignored isolated workdir containing `supabase/config.toml` with seed disabled and **only** the unchanged initial migration. Verify the project has no existing application tables/history, preview and apply that baseline on staging. If it already has data/schema/history, stop for comparison; never reset/repair to manufacture a baseline. Then use a separate reviewed workdir containing the four original migration files, recheck history and preview exactly the three pending files before applying. Record project ref, versions, checksums and counts; do not store keys or account rows in reports.

Illustrative commands (placeholders must be replaced only after staging confirmation):

```powershell
$studydeckCli = 'C:/Users/lehai/AppData/Local/npm-cache/_npx/aa8e5c70f9d8d161/node_modules/@supabase/cli-windows-x64/bin/supabase.exe'
$studydeckStagingRef = '<owner-confirmed-staging-ref>'
if ($studydeckStagingRef -eq 'sxrbxlsuuqidjrpgzxwb' -or $studydeckStagingRef -eq 'ddbvzrzsqoaacsprlmah' -or $studydeckStagingRef -notmatch '^[a-z]{20}$') {
    throw 'Stop: target is not an approved separate staging project.'
}
& $studydeckCli migration list --remote=$studydeckStagingRef
& $studydeckCli db push --remote=$studydeckStagingRef --dry-run --skip-vault
# Only after baseline/history/pending-list confirmation on staging:
& $studydeckCli db push --remote=$studydeckStagingRef --skip-vault
```

The commands above do not initialize an empty project's baseline for you; follow the isolated baseline step first. Do not include seed, roles, --include-all, --yes or a production fallback. Scope of existing owner approval covers staging after confirmation; an unfamiliar CLI confirmation about a different target/cost is a stop condition.

## Future production commands — prepared, prohibited in this session

After every gate above and a new explicit production approval, the operator must rerun read-only preflight and verify its fresh results. The reviewed future apply sequence is:

```powershell
& $studydeckCli db query --remote=sxrbxlsuuqidjrpgzxwb --read-only --file supabase/tests/phase5_1b_preflight.sql
& $studydeckCli migration list --remote=sxrbxlsuuqidjrpgzxwb
& $studydeckCli db push --remote=sxrbxlsuuqidjrpgzxwb --dry-run --skip-vault
# PROHIBITED NOW: needs new production approval and all gates above.
& $studydeckCli db push --remote=sxrbxlsuuqidjrpgzxwb --skip-vault
& $studydeckCli db query --remote=sxrbxlsuuqidjrpgzxwb --read-only --file supabase/tests/phase5_1_readonly_audit.sql
```

Exact migration set: `20261212150900_learner_onboarding.sql` → `20261212160000_learner_profile_integrity.sql` → `20261212161000_approved_catalog_access.sql`. If preview includes anything else, stop. Do not replay initial migration, alter history, apply individual ad-hoc table creation or run cache reload to conceal missing schema.

## Expected impact and recovery

Current read-only production snapshot: 1 Auth user, 1 public profile, 18 catalog rows (one in each affected table), 0 rows in the 13 consent-restricted learning tables, 0 Storage buckets/objects; this must be recounted before any future approval. Existing catalog rows become pending and unavailable to anon/authenticated until individually reviewed. Existing users must explicitly accept consent; private learning remains hidden while invalid/missing consent. Profile grants narrow, so old clients need compatibility checks.

Each migration has a transaction. On failure, inspect rollback/history and leave data intact; do not mark it applied or repair history. After a committed migration, use a reviewed forward fix preserving added data/statuses. Do not DROP/TRUNCATE/reset tables, delete learner data, regrant broad permissions or disable RLS. Restoring from backup is a separately approved operational action, with downtime and potential newer-data loss; it must use a tested restore point and manifest. No restore against production is authorized by this checklist.
