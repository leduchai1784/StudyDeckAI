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
   usage or unrelated grants. This pending SQL never changes the shared ACL or existing learning data.
3. Require all test/section/question review_status fields approved, 4 numbered
   sections with real media/transcripts, exact 1–40 question mapping and
   complete validated keys/variants. Compute the private catalogue SHA without
   exposing key material; stage only that exact hash plus the two review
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
