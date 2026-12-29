# Reading Cam 15 Test 3 — isolated pending candidate (not approved)

Issue #12, DOT ONE, base `1969545eedc709600c6f4ff6d4e2ab384bdd5c5f`.
This is an **offline-only**, separate pending scorer. It does not authorize
grading the exam or change any app routes, data, schema, grants or deployments.
Do not run the pending SQL against any live project. No key bank, content text
or SQL containing private answers is generated or saved.

## Immutable candidate metadata

| Field | Candidate |
|---|---|
| exam / scope | cam-15-3 exclusively |
| source SHA256 | c7a57b4d777e004d71413b7f1c18f40e18b2d5338dc9108ca124e2c969c7d17b |
| catalog fingerprint (JSONB incl. sanitized group block config) | 74dca6e9be93c857af788061e25b80c066989cb88bf163ac64837ea60ed5ebde |
| release fingerprint (source + catalog + private map) | ea9225f33a979ef3d10cb7c2533ca95ec81b7d08a03e2ec5190543ce35624f4c |
| identity | 3 passages / 40 distinct cam-15-3_q1…q40 |
| q1–7 | TFNG, exact allowed truth domain |
| q8–13, q21–26 | plain exact text; no inferred alternate forms |
| q14–20 | shared heading bank, ten explicit Roman options i–x; exact source IDs |
| q27–31 | shared sentence-ending bank, six explicit A–F choices |
| q32–36 | shared summary bank, nine explicit A–I choices, uniquely mapped source labels |
| q37–40 | four each explicit A–D single choices |
| status | source-derived structural mapping only, not linguistic/rights reviewed |

The hashes are computed from the existing source and one separately pinned
private q6 and q34 explanation amendments in disposable PGlite 0.6.3;
they are **candidate fingerprints**, not owner/lecturer approval or live
catalog verification. SQL rejects any other source, catalog or release hash
including a structurally valid changed key, and never rewrites a release.
Review semantics are exact case/outer-space normalization; no guessed
aliases, paired selection, language inference, extra points, IELTS band, or
score on viewing the answer.

## Isolated implementation and boundaries

- `tool/prepare_reading_cam15_3.py` reuses the existing preview projection
  and validates source identity, question order, explicit Roman labels/group
  membership, matching group ranges, sentence-ending bank, and summary
  options; default CLI prints metadata only. Private mapping exists only
  within the subprocess captured by a disposable test.
- `tool/reading_scoring_drafts/cam15_3_exact_v1.sql.pending` adapts the
  existing exact scorer with new names only, hard-pins the candidate and
  requires all forty canonical IDs. Separate release/audience/attempt tables
  and explicit response codes. Default disabled, audience-only (no public
  switch), consent checked each time, private object effective ACLs fail
  closed without altering shared schema permissions. The pending DTO,
  score and review include the exact release SHA. Owner-only submitted
  review; idempotent begin, same-answer replay returns the same receipt,
  changed replay and foreign account rejected.
- Existing cam-15-4 RPCs, release, receipts, catalog, and private privileges
  remain unchanged. This is not a generalized admission gate or a migration.
  This describes the original SQL draft, not current client readiness.
  The dedicated cam-15-3 client is now implemented on main; see
  [the exact client contract](READING_CAM15_3_CLIENT.md). It remains
  fail-closed without a deployed, approved and eligible release.

## Disposable evidence

```sh
python -m unittest discover -s tool -p test_prepare_reading_cam15_3.py
python tool/prepare_reading_cam15_3.py
# Use the pinned PGlite dependency installed in the Reading scoped CI job.
node tool/test_reading_cam15_3.mjs
```

Fixture imports exact public source projections for both cam-15-4 and
cam-15-3 into an in-memory database, executes both pending SQL files there
only, and verifies the old release and zero-score receipt survive unchanged.
For cam-15-3 the exact source-derived canonical submission scores 40/40;
a separate blank attempt 0/40, and two correct / two wrong selected choices
2/40. No user attempts are involved. Explicit test-audience enable is local
to the disposable DB, not a real activation. Test guards for changed key,
source, catalog, unknown option, owner/consent, no review before submission,
replay conflict, audience revocation, config drift and inherited grant
rollback. Only counts and hashes are emitted, and raw source errors are
suppressed.

## Still required before real grading

Owner must separately verify permission to grade and independently check all
40 answer/explanation semantics and instructions (including heading and sentence
bank labels). Authorized read-only production catalog fingerprint parity and
privacy/ACL review, exact 320/390 Flutter gate and actual authenticated
limited-audience Web/Android smoke, and an explicit operator decision on the
exact reviewed release are mandatory. The client is implemented; do not
replace its pinned release or relax checks merely to display a grade. Any mismatch requires a fresh reviewed
candidate, not relaxing pins. AAA owns review/integration and all real release
operations. Other Cambridge exams stay view-only. No live SQL, no activation,
no production deployment, no live scores or learning progress evidence here.

## Release checklist (29 December 2026)

AAA read-only production metadata check at 16:39 VN: 12 Reading tests /
441 questions; 11 full forty-question candidates have sanitized public keys
and explanations (zero exposed). Only existing cam-15-4 private release was
present, enabled/public with 40-key map. The dedicated cam15-3 release table
was absent. These are metadata counts, not semantic review or permission to
activate.


- [ ] Verify the live `cam-15-3` catalog contains exactly three passages,
  forty unique canonical IDs and all pinned group/order/option labels. Compute
  catalog fingerprints from answer-free DTO in memory; compare both SQL and
  Dart projections, without outputting question text or keys.
- [ ] Independently review all 40 key/instruction/explanation semantics against
  the authorized existing source; compare the exact source SHA and release
  fingerprints above. No inferred variants or unreviewed replacements.
- [ ] Separately approve installation of the pending SQL and exact private
  candidate; confirm default-disabled, no learner grants on private tables,
  correct effective ACLs and consent/audience restrictions. Verify existing
  cam-15-4 release/receipts unchanged. Never install as an automatic migration.
- [ ] Separately approve a limited consented learner and exact release SHA.
  Verify absent/denied and eligible states in the actual app, plus blank,
  completed, wrong-owner, same-answer replay, changed-answer rejection,
  post-submit review, independent receipt and no IELTS band. Use an isolated
  authorized QA account/session; preserve ordinary learner history.
- [ ] Review current exact Flutter/SQL CI and actual Web/Android smoke. The
  four-RPC dedicated transport and fixtures do not establish live eligibility.

## Private question 6 citation amendment (29 December 2026)

Read-only production inspection at **19:16 VN** verified exactly three
passages, forty questions, forty distinct canonical IDs and the same
answer-free SQL catalog fingerprint `74dca6e9be93c857af788061e25b80c066989cb88bf163ac64837ea60ed5ebde`.
The cam-15-3 private release table was absent. No source text/key was output
and no production data, schema, review flag or permission changed.

The stored q6 source answer was independently plausible against the original
passage. Its existing explanation presented a non-verbatim paraphrase in
quotation marks. The pending private-map preparation now replaces only that
quoted segment with a source-faithful Vietnamese paraphrase explicitly labeled
as such. No other explanation, answer, question ID, option bank, prompt,
passage or source byte changes. The original explanation and amended
explanation each have immutable SHA-256 pins; any mismatch or quote-count
change fails closed.

| Fingerprint | SHA-256 |
|---|---|
| Original unchanged repository source | `c7a57b4d777e004d71413b7f1c18f40e18b2d5338dc9108ca124e2c969c7d17b` |
| Unchanged live answer-free catalog | `74dca6e9be93c857af788061e25b80c066989cb88bf163ac64837ea60ed5ebde` |
| Original q6 explanation | `20e590483c5087f53afb15c274cc4f2761d3caee234c712f885b09c9cdbde599` |
| Amended private q6 explanation | `548e96af640e9fe8dc13d1755dbec5807644378d83bf74932d4b39bd9774966e` |
| Superseded candidate release (not activated) | `23aac363225eab66015b11fa0470843c1a9c8eec7b29472a276650090832d90a` |
| New exact pending release | `49ee770d77c9e1325d4bdf6f4e8de670ebba6be742d4aad47236d8df130b0be8` |

The separate client pins the new candidate only; the superseded release is
not admitted. Existing cam-15-4 release/receipt/transport is unchanged.
No original cam-15-3 release or learner receipts have been activated.
Disposable tests reproduce the old pin and reject the old private map,
verify the exact new release and all existing key/option/owner/replay
contracts. This is a correction to citation fidelity, not a claim of expert
language grading or authorization; all remaining explicit release gates stay.

## Private q34 evidence amendment (30 December 2026)

Independent read-only inspection found the source key plausible, but its explanation cited only the stability of certain episodes, omitting the actual finding that events and characters change at comparable rates and that the flexibility of events is comparable across story sections. The private explanation now labels a source-faithful paraphrase of those findings. The original source asset, answer, bank, other explanations (including corrected q6), and answer-free catalog remain unchanged.

- Original q34 explanation SHA: `82e45056d68c281eb3b99729065200a0857085c5c7bb7e68eb5f8e7c79b812b4`
- Amended q34 explanation SHA: `fff19165bd29196c6f3437e2dc4ab55374f8edaf193e045fabdab0cdafb8e413`
- Superseded q6-only release SHA: `49ee770d77c9e1325d4bdf6f4e8de670ebba6be742d4aad47236d8df130b0be8`
- Current pending release SHA: `ea9225f33a979ef3d10cb7c2533ca95ec81b7d08a03e2ec5190543ce35624f4c`

Both earlier candidate maps are rejected. This does not confer grading rights, install SQL, change the audience-only gate, or open scoring. A separate reviewed consent-gated all-signed-in release is still required for general availability.
