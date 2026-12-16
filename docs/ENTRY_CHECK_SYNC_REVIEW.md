# Entry-check Supabase sync — local implementation and Cloud approval packet

2026-12-16. **IMPLEMENTED / LOCAL_VERIFIED; Cloud rollout BLOCKED pending
action-specific owner approval.** Preserve the existing uncommitted entry-check
batch; base/head remains `e9107b9b720d359d73470b0b33175fda0590507c` on
`fix/onboarding-consistent-flow`. No commit/push/deploy or Cloud write performed.

## Actual Cloud inventory and storage decision

Read-only connected Supabase queries targeted only **StudyDeckAI /
sxrbxlsuuqidjrpgzxwb / Free**. No entry-check/placement table or entry-check RPC
exists. `learner_onboarding` and `has_current_learner_consent()` exist; the current
ledger has five recorded versions ending at20261215142040. The nullable
`placement_result` column is explicitly documented as server-written evidence
for an unenabled placement implementation; nonempty count is zero. It is not
repurposed for this self-check's pending drafts or delivery metadata.

One additive migration creates independent owner-scoped entry-check storage.
It does not update/backfill existing onboarding profiles, other assessments,
content, progress or learning history. Existing old-account routing stays intact.

## Concrete migration to approve

File: `supabase/migrations/20261216070000_entry_check_sync.sql`.
SHA256: `caff60f7842932171fafa984535e31f701ef86112daaa1df92d25f3fabcea652`.

- Creates `public.entry_check_states`: one row per authenticated owner, FK to
  `auth.users`, positive revision, operation UUID, server update time, validated
  versioned state and a derived self-check result. Partial/deferred states have
  **NULL result**, not an invented zero.
- Enables RLS; only the current eligible owner may SELECT. Anonymous and direct
  authenticated INSERT/UPDATE/DELETE are revoked. Eligibility requires a real
  authenticated/nonanonymous JWT, current consent and completed onboarding.
- Public invoker RPCs call bounded private functions with fixed empty search paths;
  default PUBLIC/anon execution is revoked. No function accepts a user ID.
- `get_entry_check_state()` returns null or
  `{state, revision, operation_id, updated_at, result}`.
- `save_entry_check_state(p_state, p_expected_revision, p_operation_id)` derives
  ownership from `auth.uid()`. Expected revision0 creates revision1. Subsequent
  changes use compare-and-swap with row/advisory locks. Current same-operation,
  same-state retry is idempotent; stale or changed-operation payloads conflict
  with `PT409`. Completed results and pinned forms cannot be downgraded/replaced.
- Only the exact five state keys, known10/12 form IDs, q1–q12/choicea–d and valid
  cursor/status combinations are accepted. Completed requires every question
  answered. Counts are computed from the fixed answer key, not client-submitted
  scores; this remains a short self-check, not official level evidence.

Apply **only this reviewed file** after approval. Do not run generic `db push`:
the repository contains unrelated pending migrations. Do not run the synthetic
fixture SQL against Cloud. Confirm no table/schema/RPC name collision, take a
private protected-row aggregate/hash snapshot, apply the reviewed transaction
with its normal migration-ledger entry, then verify signatures/grants/RLS and
unchanged protected hashes. Never create another paid/staging project.

## Client synchronization behavior

- `EntryCheckService` continues to commit each local choice/cursor first, using
  existing atomic `UserScopedStorage`. An independent metadata/outbox value
  `entry_check_sync_v1` stores a stable request snapshot, operation UUID and base
  revision. Later local edits do not retag an in-flight request.
- Reconnect/retry recognizes a committed request even when its response was lost,
  then sends the newer local snapshot. Four bounded drain rounds avoid a polling
  daemon; remaining queued work is labelled pending and can be retried. There is
  no claim of unlimited automatic background retries.
- A new device restores the owner's server state. No local/server record means
  no invitation and no score; old completed accounts are not retrospectively
  enrolled. Existing10/12 drafts retain their pinned form ID.
- Clean caches can adopt newer server revisions. Concurrent edited snapshots
  become an explicit conflict. UI offers the account/device choice when valid;
  an explicit choice preserves both snapshots in private local backup metadata.
  A completed account result or different pinned form cannot be overwritten by
  choosing an old local draft.
- `SupabaseEntryCheckRemote` validates the captured owner lease and current SDK
  session before/after RPC. Requests contain state/revision/operation only.
  Delayed A responses cannot populate B's cache. Missing RPCs, network failures,
  bad acknowledgements and permission errors retain local data without a synced
  claim. UI shows **Đã đồng bộ** only after matching acknowledgement or a fetched
  matching server snapshot.
- Onboarding saves do not wait on a premature entry RPC: the pre-save invitation
  suppresses network delivery. After onboarding read-back, restore/sync can run;
  account switches and the existing consent/error routing remain guarded.
- The main UI shows local/pending/syncing/synced/unavailable/conflict state and
  retry/choice controls. Independent review found a completion/answer-busy race;
  root removed the busy guard and added a gated widget regression proving the
  lesson suggestion appears while the original answer action is still waiting.

Rollout switch **OFF by default**:
`ENTRY_CHECK_CLOUD_SYNC=false`. Only enable/build with
`--dart-define=ENTRY_CHECK_CLOUD_SYNC=true` after the approved migration and
postflight validation. An APK built now cannot claim working Cloud sync.

## Files added/extended in this continuation

| Area | Files |
|---|---|
| Existing local service/outbox | `lib/services/entry_check_service.dart` |
| Typed RPC/envelope/sync state | `lib/services/entry_check_sync.dart` |
| Authenticated restore hook | `lib/services/learner_setup.dart` |
| Sync/conflict UI | `lib/features/placement_test/screens/entry_check_screen.dart` |
| Schema/SQL verification | Migration above; `supabase/tests/entry_check_sync.sql`; `tool/test_entry_check_sync.mjs` |
| Flutter verification | `test/unit/entry_check_sync_test.dart`; `test/unit/entry_check_rpc_test.dart`; extended `test/features/entry_check_screen_test.dart` |
| Native harness cleanup | `integration_test/entry_check_device_test.dart` removes only its own entry and sync keys |
| Reports | This report; `ENTRY_CHECK_IMPLEMENTATION.md`; `FLUTTER_IMPLEMENTATION_STATUS.md` |

## Verification and limits

- Root independently ran `node tool/test_entry_check_sync.mjs`: **20 groups PASS**
  (eight bootstrap/migration/preservation groups and twelve SQL contract/security
  groups). Covers two owners, RLS/direct-write denial, anonymous/missing JWT,
  revoked/no consent, incomplete profile,26 invalid state variants, CAS/dedup,
  pinned/terminal states, exact10/12 scores, defer-no-zero and legacy preservation.
- Reviewed sync/RPC/widget subset: **27 PASS**, including real SDK request
  serialization through a mock HTTP client and the independently found UI race.
  An initial fixture lacked `Response.request` and logout handling; corrected
  fixture errors are not claimed as production failures or live API evidence.
  One earlier pending/error UI race was corrected before the final subset.
- Independent peer reviewed outbox/ack/CAS/stale-owner/backup logic; the one
  actionable completion-lookup finding was resolved and reviewed in source.
- Final combined Flutter suite: **141 PASS / 0 FAIL, 52s**, thirteen files
  (`scratch/entry-check-sync-final-tests.log`). One subsequent analyzer-only
  brace-style info in a test was fixed; final analyzer **No issues found, 4.5s**
  (`scratch/entry-check-sync-analyze-accepted.log`). Formatter and diff checks PASS;
  working-tree secret scan0 findings.
- Subsequent injected-client factory binding in setup/screen is verified with
  `ENTRY_CHECK_CLOUD_SYNC=true` against the fake backend: **47 PASS / 0 FAIL,
  41s** (authentication, login and entry-screen tests). An initial nullable-field
  compile error and a test using the global uninitialized client were corrected.
  Setup and screen now share the supplied client; isolated scope behavior stays
  unchanged. Evidence: `scratch/entry-check-sync-enabled-contract.log`.
- Release APK built successfully in102s before that final factory binding.
  **The APK is behind current source; rebuild before distribution.** Owner asked
  to save progress at this point. Final source build/install remains pending.
  Final analyzer after the binding change: **No issues found,7.9s**; diff PASS.
- Final read-only preflight confirms no `entry_check_private` schema,
  `entry_check_states` table or colliding RPCs on Cloud, and the same five-entry
  ledger. Protected profile/onboarding aggregate counts/hashes are retained only
  in ignored local preflight evidence, without raw learner records.

Docker/Supabase Local is unavailable. SQL ran in disposable **PGlite PostgreSQL19**
with synthetic auth claims; it does not verify real GoTrue/PostgREST, real signed
two-account JWTs, actual Cloud PostgreSQL/grants or concurrent-session scheduling.
The new migration and Cloud sync have **not** been integration/device accepted.
No Cloud advisor result is claimed for unapplied objects. Keep the feature off
until the deployment gate and real authenticated postflight are satisfied.

Documentation checked before implementation:
[Supabase changelog](https://supabase.com/changelog.md),
[RLS](https://supabase.com/docs/guides/database/postgres/row-level-security),
[database functions](https://supabase.com/docs/guides/database/functions).
Current relevant guidance and existing repository migrations were followed;
no SDK/dependency upgrade was needed.
