# Phase 3 / DB-01, DB-03 — catalog publication gate, 2026-12-16

Subsequent owner-authorized cleanup physically removed 14,385 incomplete
expanded vocabulary records. Current counts and restoration evidence are in
[Vocabulary pruning](VOCABULARY_PRUNING.md); the preflight/public-read counts
below describe the earlier group-1 rollout and are not current catalog totals.

Group 1 is IMPLEMENTED / LOCAL_VERIFIED / INTEGRATION_VERIFIED for the bounded
database rollout. Phase 3 remains PARTIAL; no new phase or trusted grading/AI
capability is accepted. Owner requested sequential deployment and then explicitly
approved the cleaned material already running in the app.

## Applied scope

Single Cloud project: StudyDeckAI / `sxrbxlsuuqidjrpgzxwb` / Free.
Cloud migration ledger version: `20261216082653`, `catalog_publication_gate`.
Local source: `supabase/migrations/20261216082653_catalog_publication_gate.sql`.

All 18 existing catalog tables now have `review_status`, `catalog_access`,
`review_basis`, and a restrictive SELECT policy. Newly inserted content defaults
to pending/hidden. Existing owner-published/reference rows retain reference
access, without being declared reviewed. Rejected rows are hidden even when
previously published; child access also requires a visible parent. Existing
permissive policies and client grants are retained. Clients cannot approve or
publish. The existing private grammar reader now enforces the parent/child gate
while preserving its exact release pin and answer-removal projection.

Only these explicitly bound vocabulary rows received owner approval:

| Active collection | Approved | Still pending |
| --- | ---: | ---: |
| Original CEFR | 180 | 0 |
| Expanded CEFR | 334 | 7,467 |
| Expanded topic | 380 | 6,918 |
| Total in this approval scope | 894 | 14,385 |

The six required fields are title, Vietnamese meaning, English definition, part
of speech, transcription and example; blank/placeholder values are excluded.
Original numeric IDs must match explicit UUID bindings and the same lesson,
term and meaning. This records owner approval, not independent expert review.
The old IELTS legacy/open rows and other catalog containers remain pending
review with their prior reference access; they were not included in this new
approval. Do not equate pending with safe-to-delete.

No source JSON, lesson payload, word mapping, release description, translation
status, expert-approval flag, learner record or learning history was rewritten.
Embedded source review flags remain unchanged, so existing app preview/study
guards are not automatically unlocked by this database approval. Previously
authorized pending reference content remains readable; this is not a claim that
all pending content is in a private quarantine. New pending/hidden rows are
denied. Trusted assessments and AI eligibility remain separately gated.

## Deployment and preservation

The reviewed package pins the five-entry preflight migration ledger, 33 public
table names/counts/content aggregates and absence of conflicting columns. It
locks public writes with bounded lock/statement timeouts, applies the gate and
checks exact 180/334/380 approval counts plus all original row hashes before
commit. Any failed assertion aborts the transaction. No generic db push was run.

An independent postflight confirmed all 33 tables' original-column counts and
aggregate hashes unchanged. Public role reads retain 10 courses, 267 lessons,
15,960 vocabulary rows, 12 Reading tests and 42 Listening tests. The grammar
projection returns a ten-item page. `authenticated` has no UPDATE privilege on
approval/publication columns. These are real database role checks through the
management connection, not two-account OAuth/JWT acceptance.

Ignored private receipts are in `scratch/phase3-catalog/`: baseline aggregates,
original policies/grants/grammar function, exact SQL, manifest and postflight.
These are not a full database backup or a tested full restore. No private rows
or secrets were exported into the report. Transaction rollback was the atomic
deployment recovery boundary; any later reversal must be separately reviewed.
Do not delete learner/catalog rows or blindly replay this package.

The initially generated filename was `20261216082030`; it was renamed to the
actual Cloud-assigned ledger version after success. Applied source SHA256 was
`6ba8818797dd4b5cefdd0517164d059ed3305c8eac8e01d66da2fa6e31a5c9a3`;
the exact guarded package SHA256 was
`7bc7513cf4e1440221e1fcf4d94535b66dc920f8ca4ce54b5213db214beee28e`.
After application, the local source additionally tolerates the historical local
catalog bootstrap's existing review column/restrictive policy. This changes no
deployed schema or behavior on the inspected Cloud baseline; it allows a fresh
sorted source chain to run. Local source SHA256 is
`59ab60baaf2a46b6a032fb0283e741c9f9400cb965803a8198f563f0d5ddb765`.
The original applied statement remains in the Cloud ledger and private receipt;
no migration history entry was rewritten. Raw SQL text equality is not claimed.
Historical pending files remain unsuitable for generic Cloud db push.

## Validation and remaining work

- `node tool/test_catalog_publication_gate.mjs`: 12 PASS, disposable PostgreSQL;
  required-field exclusions, source preservation, client denials, new hidden
  content, parent rejection and privileged grammar sanitization/gating.
- `node tool/test_backend_mvp.mjs --all-migrations`: 16 PASS including the sorted
  historical/source chain; synthetic identities, not live OAuth acceptance.
- `python tool/scan_secrets.py`: zero working-tree findings before rollout.
- Read-only exact Cloud eligibility query: 894 rows before rollout.
- Atomic apply returned success; fresh ledger and independent original-content
  hashes verified after commit. Role-read results recorded above.
- `flutter test --no-pub test/unit/cloud_learning_catalog_live_test.dart
  --dart-define=LIVE_CATALOG_READ=true`: 4 PASS / 24s against the real public
  app transport after rollout: 334 expanded CEFR words, all 19/7,298 topic
  reference records, 860 original words and 31 answer-free grammar lessons.
  This is transport verification, not native visual or learning acceptance.
- Security advisors show the same preexisting categories/findings before/after:
  private quota table without policies, exposed legacy definer functions and
  password-leak protection setting. No new finding category was introduced.
  See [Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security)
  and [advisors](https://supabase.com/docs/guides/database/database-linter).

Group 2 answer/transcript grants and trusted assessment APIs are not deployed
by this group. Groups 3–5 and real-account/device acceptance remain separate.
No Flutter source change, provider request, APK build, deletion, commit or push.
The owner later asked whether unclean records can be deleted; that was answered
as a feasibility question, not executed as a deletion instruction.

Coordination: both original peer states were read. Live Herdr names were absent
and inherited pane ID was stale; no guessed peer routing/renaming/new agents.
The only other live pane was idle with UI ownership. Peer/shared summary files
were preserved; this standalone report records this bounded rollout instead.
