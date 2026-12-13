# Local storage migration - Phase 4

Task DATA-01. Version **private envelope v1**. This version changes where new private data is written; it does not assign old unowned progress to the first authenticated account.

## Legacy inventory and classification

See the complete [storage inventory](DATA_ISOLATION.md#storage-inventory-and-evidence).

| Category | Evidence | Action |
|---|---|---|
| A: verified ownership | `avatar_{SDK user.id}` written by UserService from actual auth ID | Copy only matching authenticated ID into its v1 envelope; version marker; keep source |
| B: transferable guest draft | SurveyService v1 guest draft with explicit owner-confirmed claim/conflict flow | Retain existing Phase 3 workflow; finishSync only after server readback |
| C: unknown ownership | bare studydeck progress/decks/favorites/card stats/quiz/history, reading_results, writing progress, raw user_name/email/avatar cache | Logical quarantine in place; never read as current user's data; never delete/claim automatically |
| D: shared | assets and device display/accent/TTS preferences | Retain shared/device scope; do not duplicate content |
| E: invalid | malformed envelopes, wrong envelope owner, malformed legacy values | Fail closed, retain source; no destructive recovery |

An email, profile presentation marker or last logged-in account is not proof of ownership for bare learning history. A user's verbal assertion/import UI is an Open Decision, not an implemented automatic ownership rule.

## Procedure and states

1. Restore/validate SDK session. Capture user ID + generation. Guest cannot open authenticated write scope.
2. Open `user:{URI-encoded ID}:private:v1`. Missing = initialize empty **in memory**, not fabricated learning history. Existing schemaVersion/ownerId must match.
3. All new private reads/writes use only this envelope. Unowned old keys are logically quarantined and remain byte-for-byte in their original preferences entries.
4. UserService copies only the matching legacy avatar on first profile operation if its v1 marker is absent. Marker and copied value commit with the profile cache. Marker prevents repeated copies; original retained. Oversized or invalid-base64 avatar sources are retained with a quarantined-invalid marker and excluded from the profile cache. New writes use the scoped envelope.
5. A transaction failure or session change discards buffered changes. Retry with a new valid facade; do not delete the source first.
6. No learning-history import is performed. The v1 namespace itself identifies the applied storage version; avatar marker tracks that specific verified copy. Guest drafts retain their own existing schemaVersion, statuses and sync confirmation.

No separate payload backup duplicates all legacy personal data. Preservation consists of leaving original keys/files untouched. There is no destructive schema rewrite, database reset, production migration or remote update.

## Idempotency, interruption and recovery

- New writes serialize per owner in the app isolate; indexes and related records commit as one preferences value.
- A duplicate pending event with the same ID and content is unchanged. Different content under the same ID is rejected; no merge or silent overwrite.
- If app code throws before commit, existing envelope and source remain unchanged. If process dies during native preferences persistence, recover from the OS/native store; fsync durability and multi-process atomicity require device testing and are not claimed.
- If a response arrives after account switching, reject it. Pending events remain with their original owner; no resend under another account.
- If the envelope is corrupt/wrong-owner/version-unsupported, stop the operation. Preserve the raw envelope for authorized recovery. Never automatically reset it to empty or import legacy fallback data.
- Avatar copy does not remove source. If copy/commit fails, the marker does not commit and retry can copy again. Already committed profile data is preserved on repeated reads.
- Legacy audio outside new owner/session directories remains unowned and untouched; do not associate it with a user based on filename timestamp or last login.

## Manual verification steps

Use a disposable local app profile or approved staging, never production user data:

1. Seed known unowned old keys with distinct sentinel values; record a private backup outside logs.
2. Sign in A: old history must not appear. Create favorite/progress/personal deck/reading attempt/writing completion. Restart, sign in A and verify persistence.
3. Logout, sign in B: A values must be absent. Create B data, return to A and verify A remains unchanged.
4. Delay an A write/AI mocked response/queue receipt; switch to B, release response. B state must remain unchanged; no A event dispatched under B.
5. Interrupt before commit, retry twice, verify no duplicate and no source removal. Test malformed/wrong-owner envelope in a disposable profile; expect safe failure.
6. Verify matching-ID avatar copy, repeat, and confirm raw source still exists. Wrong account must not read it.
7. Inspect pending data only via owner-scoped accessor; verify attempts cap and exact server receipts in a staging contract before enabling real dispatch.
8. Verify external picked source remains untouched, app copy sits under matching owner/session directory, logout removes its UI references. Do not publish actual recordings/tokens in reports.

## Open decisions / blockers

- Owner-approved UX and evidence for optional import of unowned learning history. Until approved, leave quarantined.
- Retention/deletion/export policy for quarantined preferences and recordings; no automatic deletion implemented.
- Encrypted local database/backup policy if physical-device threat protection is required. No encryption claim currently.
- Learning-event remote idempotency/receipt schema, conflict rules and staging tests before connecting the outbox to a sender.
- Real restart/process-kill/plugin filesystem/device and two-account Supabase JWT acceptance remain UNVERIFIED.
