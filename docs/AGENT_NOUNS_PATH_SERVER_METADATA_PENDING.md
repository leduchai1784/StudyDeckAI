# Nouns path: immutable server metadata proposal (pending only)

The current exact scoring RPC returns an immutable score but local receipt
history has a device-side acknowledgement timestamp and limit 20. A previously
completed server attempt can be replayed; it must not count as a new completed
lesson merely because a local acknowledgement is newer. This separate proposal
supplies the missing read-only evidence, without changing scorer semantics.

## RPC

`get_grammar_nouns_path_metadata(p_section text,p_attempt_id uuid default null)`.
Only an existing six-section Nouns release, current actor consent, valid
authenticated non-anonymous JWT session ID matching a current unexpired
`auth.sessions` record, and existing exact release/audience/source checks may
proceed. With no attempt ID, return only `section_id, release_sha,
question_count, checked_at` (server statement timestamp). With an attempt ID,
add `attempt_id, submitted_at, score` for the same actor, section and current
release. No question/answer data, submission key, owner/session IDs or
enumeration of history. Existing direct table ACLs and scoring are unchanged.
Security definer with empty search path and explicit execute grant to
authenticated only. No stage, activation, catalog or learner data update.

## Client integration contract

- At nomination capture the exact current section release hash and server
  `checked_at` as the time anchor. Device clock is not completion authority.
- When a new local acknowledged receipt arrives, verify its known attempt ID
  via metadata on the same section and release. Score/count must exactly match.
  Advance only if immutable server `submitted_at` is strictly later than
  nomination anchor, with fewer than two misses; ties, old replay, mismatch,
  missing session or source/release drift hold the current plan. New weak score
  keeps review in same section; don't fabricate progression.
- Before unlocking next section, verify its own current release and capture a
  fresh server anchor. No advance on theory view, elapsed minutes, browser Back,
  day changes, local clock manipulation or replay.
- Scope cursor to owner in device storage; client auth lease must remain current
  on response. Server metadata is a bounded read within its statement snapshot;
  a later revocation cannot retroactively revoke a returned result; revalidate
  at launch/advance. No new cross-device path claim.
- Explicit goal/priority change may replan and preserve receipts. Daily budget
  edit updates timebox only. Independent ordinary Learning remains open.

## Evidence and rollout

This pending SQL is outside Supabase migrations, not yet installed or deployed.
Existing exact Nouns scorer, consent, release/source metadata and Auth session
schema must match at deployment. Child test helper extends the existing
isolated PGlite Nouns scorer fixture and exercises denied unauthenticated,
foreign, expired, revoked, unsubmitted, wrong section, disabled and drifted
requests; exact projection-only response and immutable old vs new timestamp.
No production traffic, new learner score or provider call. Request review on
exact SHA and obtain explicit production authorization separately. Client
integration and actual canonical Web evidence remain separately required.
