# Listening full-exam readiness (not activated)

The regular Cambridge catalogue remains ungraded reference practice. The legacy
`_assessmentAvailable` constant is untouched. A separate exact server-graded
Listening route is visible only after an authenticated current-user
`is_listening_full_exam_available('cam17_test1')` response. A missing or denied
RPC produces no scored CTA. The hidden route uses 4 sections, 40 unique
questions, HTTPS original audio, frozen answers, idempotent server submission
and review after submission only. No official IELTS band is computed.

## Actual data blockers (24 December 2026 read-only operator audit)

- 42 published Listening tests; **0 approved**. 30 had four numbered nonempty
  audio URLs and a 40-question keyed legacy projection, but **0/30** met the
  stricter all-40 response-shape check used in the audit.
- Candidate Cambridge 17 Test 1 (`cam17_test1`): 34/40 passed the original
  structural audit. For questions 12 and 26, the legacy multiple-choice key
  does not map to an option label. Questions 27–30 use matching format; the
  bundled reference source contains another missing key label in that group.
  Do not guess replacement keys or convert ambiguous choices to text blanks.
- Another top structural candidate, Cambridge 19 Test 2, likewise has mismatched
  multiple-choice key labels at questions 12 and 29 and matching-format questions
  25–28 requiring review. Its four repository transcript fields are also placeholders.
- The repository's Cam17 reference fixture also has four placeholder
  transcript strings, not full transcripts. The live audit counted nonempty
  transcript metadata only; that does not establish transcript content or
  quality. Audio URLs have not been played or independently checked.
- The private Listening key/transcript tables and general secure assessment
  source were absent in that live read-only audit. The additional effective ACL
  audit confirmed **anon and authenticated can each directly SELECT all four
  legacy question columns** (correct_answer, alternative_answers, explanation,
  transcript_evidence) and **full_transcript** on listening_sections. No key
  contents were read. The pending stage refuses this state. Do not toggle the
  existing client-scored legacy route or apply broad unrelated migrations.

No external material was fetched or copied for this change. No actual questions,
keys, URLs or transcripts from the candidate are included in the new tests.
They use synthetic fixture content only.

## Reproducible offline repository metadata audit (25 December 2026)

Run `dart run tool/audit_listening_reference.dart` after resolving the
repository dependencies, or the regression via
`flutter test --no-pub test/unit/listening_reference_audit_test.dart`.
The audit reads `ListeningMockData.allTests` only, emits aggregate metadata
(and source candidate identity/counts), and never prints answers, question
text, transcripts, or URLs. It performs no network or Supabase requests.

| Repository source metadata | Count |
|---|---:|
| Exams / sections / questions | 41 / 164 / 1,636 |
| Exact numbered 4 × 10-question exams | 40 |
| Four HTTPS-formatted reference URLs | 31 |
| Complete numbered exams with four HTTPS references | 30 |
| Four substantial transcript fields without known placeholder markers | 10 |
| Four HTTPS references **and** four substantial transcript fields | **0** |
| 40-question structural response-shape candidates | 1 |
| Complete structural + media-metadata candidates | **0** |

The only source structural candidate is `cam17_test3` (40/40 response
shapes satisfy the pending SQL's letter/label, option identity and variant
checks; 11 matching-format items still need human semantic review). It has 4
HTTPS-formatted references but 0 qualifying transcript fields: all four are
placeholders. The reference URL check is syntax only, not proof of a
recording's availability, authenticity, license, or actual playback. The
transcript-length/placeholder-marker check is likewise not proof of a complete,
accurate transcript. No source material was reconstructed or fetched.

This is a **repository-only** finding. The separate 24 December operator audit
above was of 42 published database exams (41 imported source exams plus the
pre-existing demo). Its 0 approved / 0 of 30 safe-candidate result and effective
legacy-column ACL are not re-tested here. The shape-only repository candidate
is not a correction of those live results, nor an approval to change the
isolated `cam17_test1` release. No exact release can be cleared until source
mapping, transcript/audio review, permissions and authenticated acceptance are
independently confirmed.

## Pending operator sequence (requires separate owner approval)

`tool/listening_scoring_drafts/listening_full_exam_v1.sql.pending` is an isolated
exact-candidate proposal, not an automatic migration. Before any stage:

1. Obtain documented source rights for the actual exam/media and independently
   reviewed exact question-option-key mappings, including every ambiguous row.
   Confirm actual complete transcripts, and play each of four original audio
   tracks in Web and Android. Record source-review and media-review artifact
   SHA-256 hashes. A hash is an operator binding, not proof review occurred.
2. Inspect effective access to legacy sensitive answer/alternative/explanation/
   transcript columns for anon/authenticated, including inherited roles. If
   any access remains, a separately authorized Listening-only remediation is needed.
   Actual reference query compatibility must be verified; do not revoke schema
   usage or unrelated grants. The separate pending ACL operator contract
   described below restores only the documented safe SELECT column grants
   after exact review; the full-exam proposal itself never changes the shared
   ACL or existing learning data.
3. Require all test/section/question review_status fields approved, 4 numbered
   sections with real media/transcripts, exact 1–40 question mapping and
   complete validated keys/variants. Require the existing private key and transcript tables, their effective ACLs
   and exact parity with the retained legacy source rows; the scorer reads
   only independently quarantined private keys, never a legacy fallback.
   Compute the private catalogue SHA without exposing key material; stage
   only that exact hash plus the two review
   artifact hashes. Stage remains disabled and private by default.
4. Verify object/function grants and RLS, exact staged release hash and absence
   of pre-submit key material, separately approve a named authorized QA
   account, enable the release only for that audience. Perform real signed-in
   app/browser and Android smoke using the original audio; check score,
   review, replay, denial, account isolation and remaining reference catalogue.
5. Only after QA and explicit owner approval switch the exact release public
   (authenticated consented learners). Disable the exact release if regression
   or source drift; do not activate any other exam.

The server returns a bounded last-20 score evidence via
`ListeningFullExamRepository.evidence()` for later Profile integration. It is
account-bound and distinct from legacy unverified scores; no new result rows
are written into unrelated legacy public tables. Evidence remains available
after release disable without exposing answer material. The Profile consumer
must use this source distinctly until it is explicitly integrated.

The local tests validate the synthetic SQL contract and mocked actual catalog
route. They do not demonstrate live source correctness, recording playback,
Supabase activation, or a learner's proficiency.

## Listening-only ACL compatibility proposal (29 December 2026)

The current app already reads only explicit answer-free reference columns:

- `ListeningService.fetchTests` keeps the existing published test metadata;
  `fetchCatalogParts` reads test ID/Part number only.
- `fetchTestDetail` selects section ID/test/part/title/instructions/audio URL
  and question ID/section/number/type/prompt/options/timestamp only, and drops
  unexpected fields even if a response contains them. It does not request
  the legacy key/explanation/transcript columns. Machine-read material is
  usable only through the existing explicitly approved caller; missing
  transcript is not regenerated from the legacy fields. No client score
  is enabled by reference projection.
- The historical migration 20261213120638 defined private
  `listening_answer_keys` and `listening_transcripts`, effective column-grant
  quarantine, and a restrictive policy rejecting answer-bearing option JSON.
  The reported live ACL/absence drift must not be treated as that local
  migration having been deployed.

`tool/listening_scoring_drafts/listening_reference_acl_v1.sql.pending` is
outside automatic migrations. Installing its private security-invoker
operator functions and inaccessible pure predicate is inert; it does not
change table grants, RLS policies, or source rows.
After separate authorization, inspect the exact ACL/policy/effective-column
fingerprint using `studydeck_private.listening_reference_acl_snapshot_v1()`.
An independently reviewed operator must pass that exact fingerprint to
`restore_listening_reference_acl_v1(text)`. The action restores the documented
safe reference SELECT columns on only `listening_sections` and
`listening_questions`, removes independent table/column SELECT grants to the
app roles/PUBLIC, verifies the effective allowlist, and rolls back on omitted
or inherited access. It does not change write grants, review flags, parent
RLS/policies, shared schema usage, other skills, or any content. It fails
closed if the private source tables or prerequisite policies are absent,
if learner grants still reach private source, or if the exact ACL fingerprint
changed. No endpoint exposes the operator functions to learners.

The pending full scorer now checks effective private source RLS/ACLs,
reads key, variant, explanation/evidence and transcript from the existing
private source tables, and compares exact mirrored legacy values solely to
reject drift or missing source. Private-source fields enter the release
fingerprint but not learner content DTOs. The scorer remains disabled on
stage and never creates or repairs missing keys. An absent/mismatched
private source requires a separately approved, exact source preparation;
no auto-copy or release is performed by the full scorer.

Disposable PGlite fixtures exercise inert installation, wrong fingerprint,
inherited SELECT rollback, existing explicit answer-free query compatibility
as each app role, blocked raw-column and private source reads, preserved
parent visibility and option filtering, missing/drifted private source, and
existing stage/owner/review/replay/evidence guards. They do not establish
actual database ACL remediation, current source mapping, media availability,
rights or scoring readiness. No production SQL or data operation authorized.

### Separate private source preparation (proposal only, default off)

`tool/listening_scoring_drafts/listening_private_source_v1.sql.pending`
installs two private security-invoker operator functions without creating
source tables or copying content. The read-only snapshot emits only
question/section counts and a SHA-256 of a canonical sorted JSONB array
versioned `studydeck.listening.private.source.v1`. It binds exact question IDs,
section associations/numbers, legacy answer/alternative/explanation/evidence
and section IDs, test associations/Part numbers, and entire existing transcript
values, without revealing any raw value. SQL uses explicit C collation on IDs.

When and only when separately authorized, an operator passes the precise
current digest and both counts to `prepare_listening_private_source_v1`.
It locks source tables, rejects drift, creates both private source tables
atomically only when both are absent, verifies RLS and effective inherited/
column grants before copying any values, copies the existing source exactly,
and checks full ID/count/value parity. If both tables are already present,
it is validation-only; any partial/differing source fails without repair.
No public data/legacy ACL/approval/release/audience is modified. This step
is quarantine/source preparation, not semantic review. The two app roles
cannot execute these functions or read their private source. The separate
ACL operator step still requires exact current fingerprint and approval.

Tests use only generated synthetic fixture rows: inert install, bad digest
and count, changed source, partial pre-existing table, inherited-default grant
rollback, exact idempotent source quarantine, private drift refusal, and
independent subsequent ACL work. No actual public answer is displayed in
logs and no live source operation is performed.

### Live metadata recheck at 18:07–18:12 VN, 29 December (AAA read-only)

- `studydeck_private.listening_answer_keys`, `listening_transcripts`, and
  `listening_full_releases` were all absent. Public Listening test, section,
  and question tables each had RLS enabled. Anon/authenticated still had
  sensitive column SELECT as well as safe prompt reads. No source key was
  displayed and no write was made.
- Exact legacy source snapshot: **1,637 question rows / 165 section rows**;
  SHA-256 `bfb913a76d98ef6f293366278582496ec514d331e8ee4f43bc062a948513a00d`
  using the above canonical operator version. This fingerprint is time-bound,
  not review/approval; recheck immediately before any authorized operation.
- Existing Listening question policy set: permissive `read_catalog` and
  restrictive `approved_catalog_required`, both SELECT to anon/authenticated
  with parent-section visibility. The generic public payload checker and
  restrictive `no_keys_in_listening_options` were absent. Do not apply a
  broad multi-skill migration merely to acquire them.
- Exact proposed Listening-only shape heuristic: 1,637 options rows, 906
  SQL/JSON-null, 731 string arrays, **0 unsafe** (no non-string elements,
  structured payload, sentinel or labeled embedded scoring marker under
  the predicate). Counts prove compatibility with this heuristic only,
  not that every string semantically lacks answer material.

The Listening-only pending helper is a pure predicate, initially inaccessible
to app roles. `listening_reference_option_snapshot_v1()` emits only counts.
After separate authorization, `install_listening_reference_option_guard_v1`
requires the exact ACL snapshot and exact current question count, and zero
unsafe options, before adding only the new Listening-specific restrictive
SELECT policy and granting the pure predicate to the two app roles. It never
replaces either parent policy or an existing generic guard. If any row would
be newly excluded by this predicate, the operation refuses rather than
silently reducing available reference content. The original generic guard
path is still supported if already installed and independently reviewed.

**Ordered future actions, each requiring separate approval:** verify the
live source fingerprint/counts and private table absence; prepare exact
private source (no review flags); verify count and compatibility; install
Listening-only option guard (when historical guard absent); re-read exact
ACL snapshot and restore safe SELECT columns; verify signed-in/guest reference
catalog and denied sensitive-column access before requesting a dedicated
Cambridge candidate release. No stage or release may be based on the
reference metadata alone. No production action has happened.
