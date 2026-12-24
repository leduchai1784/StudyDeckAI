# Remaining Reading 40-question readiness (metadata only)

Read-only audit requested in issue #12, starting base `4e2a82e6697f1b5352cdeebafe910c71d6292f64`; publication base `dc6822ed2106184029939c992f23687013c140ed` has identical Reading blobs. Source Git blob `ba9e42c60f4ceab1d3ba701bd2b2dd96ba533176` in [assets/data/reading_tests.json](../assets/data/reading_tests.json).

**11 source exams / 33 passages / 440 questions, including cam-15-4.** Thus
10 Cambridge full exams remain. The earlier [import receipt](READING_CATALOG_IMPORT.md)
records 12/34/441 in Cloud because it includes a preexisting one-question demo;
that is not a 40-question candidate, and Cloud was not queried in this audit.
All 11 source exams declare 40; original numeric IDs are scoped to each exam,
canonical `testId_qN` IDs are unique, passage IDs are unique, each exam has parts
1–3, and each exam has ordered numbers 1–40. No new content/keys are generated.
This is **not linguistic validation, publisher permission, Cloud acceptance,
release approval, or evidence of actual scored attempts**.

Run offline:
```sh
node --test tool/test_audit_remaining_reading.mjs
node tool/audit_remaining_reading.mjs
```
Only counts, IDs, types, blocker question numbers, and source SHA are printed.
No passages, answer values, explanations, or generated SQL are emitted. A
structural row has a nonempty key, explanation and individual prompt,
unambiguous group range and structurally consistent relevant option/key
mapping under this deliberately conservative audit. It does not mean the
source answer is correct. A v1-shaped row also lacks the specific new type
obstacles below. It does NOT mean the existing v1 release can be opened for
that exam, or that partial grading is allowed; v1 is exam-specific. A missing
individual prompt may be representable through reviewed group context but
the current SQL requires individual context. Do not infer it.

| Source ID | TFNG | YNNG | Fill | MC | Matching | Groups | Structural rows / 40 | v1-shaped rows / 40 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| cam-10-1 | 10 | 5 | 13 | 4 | 8 | 8 | 2 | 2 |
| cam-10-2 | 6 | 5 | 14 | 4 | 11 | 8 | 1 | 1 |
| cam-10-3 | 9 | 5 | 12 | 5 | 9 | 10 | 0 | 0 |
| cam-14-1 | 5 | 4 | 22 | 4 | 5 | 9 | 31 | 26 |
| cam-14-2 | 11 | 0 | 16 | 0 | 13 | 7 | 0 | 0 |
| cam-14-3 | 0 | 8 | 20 | 2 | 10 | 9 | 21 | 16 |
| cam-14-4 | 17 | 0 | 14 | 5 | 4 | 9 | 30 | 30 |
| cam-15-1 | 3 | 0 | 22 | 10 | 5 | 10 | 28 | 23 |
| cam-15-2 | 0 | 4 | 21 | 5 | 10 | 8 | 28 | 24 |
| cam-15-3 | 7 | 0 | 22 | 4 | 7 | 7 | 40 | 28 |
| cam-15-4 | 11 | 5 | 20 | 4 | 0 | 9 | 38 | 38 |

## Per-question blockers (number ranges inclusive)

An item may appear in multiple categories; the 14 paired-selection rows are
fourteen question rows, not fourteen independent groups. No partial score
or failed question numbers are fabricated. For cam-15-4, two alternate
syntax rows remain deliberately flagged by the generic audit; the actual
existing release has a separately [reviewed prefix policy](READING_PREFIX_POLICY.md).
Do not interpret this audit as revoking that policy.

### cam-10-1

- `missing_individual_prompt`: 1–5, 7–8, 10–13, 15–30, 32–40 (36).
- `variant_policy_needs_review`: 10, 12 (2).
- `heading_bank_missing_or_mismatch`: 14–21 (8).
- `v1_matching_not_supported`: 14–21 (8).
- `choice_bank_missing_or_invalid`: 27–30 (4).
- `group_choice_bank_missing_or_mismatch`: 31–35 (5).
- `v1_group_choice_not_prepared`: 31–35 (5).

### cam-10-2

- `heading_bank_missing_or_mismatch`: 1–7 (7).
- `v1_matching_not_supported`: 1–7, 14–17 (11).
- `missing_individual_prompt`: 2–17, 19–22, 24–26, 28–40 (36).
- `section_label_mapping_needs_review`: 14–17 (4).
- `group_choice_bank_missing_or_mismatch`: 18–22 (5).
- `v1_group_choice_not_prepared`: 18–22 (5).
- `variant_policy_needs_review`: 24 (1).
- `summary_bank_missing_or_mismatch`: 27–31 (5).
- `choice_bank_missing_or_invalid`: 32–35 (4).

### cam-10-3

- `heading_bank_missing_or_mismatch`: 1–4 (4).
- `v1_matching_not_supported`: 1–4, 14–18 (9).
- `missing_individual_prompt`: 2–10, 12–18, 20–26, 28–40 (36).
- `variant_policy_needs_review`: 11, 19 (2).
- `section_label_mapping_needs_review`: 14–18 (5).
- `choice_bank_missing_or_invalid`: 26, 32–35 (5).
- `summary_bank_missing_or_mismatch`: 27–31 (5).

### cam-14-1

- `section_label_mapping_needs_review`: 14–18 (5).
- `v1_matching_not_supported`: 14–18 (5).
- `paired_selection_needs_pair_scorer`: 19–22 (4).
- `v1_group_choice_not_prepared`: 27–31 (5).

### cam-14-2

- `missing_key`: 1–40 (40).
- `missing_explanation`: 1–40 (40).
- `section_label_mapping_needs_review`: 14–18 (5).
- `v1_matching_not_supported`: 14–18, 27–34 (13).
- `heading_bank_missing_or_mismatch`: 27–34 (8).

### cam-14-3

- `section_label_mapping_needs_review`: 1–3, 14–20 (10).
- `v1_matching_not_supported`: 1–3, 14–20 (10).
- `group_choice_bank_missing_or_mismatch`: 7–13 (7).
- `v1_group_choice_not_prepared`: 7–13, 27–31 (12).
- `paired_selection_needs_pair_scorer`: 21–22 (2).

### cam-14-4

- `variant_policy_needs_review`: 1 (1).
- `section_label_mapping_needs_review`: 14–17 (4).
- `v1_matching_not_supported`: 14–17 (4).
- `paired_selection_needs_pair_scorer`: 23–26 (4).
- `choice_bank_missing_or_invalid`: 40 (1).

### cam-15-1

- `section_label_mapping_needs_review`: 14–18 (5).
- `v1_matching_not_supported`: 14–18 (5).
- `paired_selection_needs_pair_scorer`: 23–26 (4).
- `v1_group_choice_not_prepared`: 33–37 (5).
- `variant_policy_needs_review`: 38–40 (3).

### cam-15-2

- `section_label_mapping_needs_review`: 1–6, 14–17 (10).
- `v1_matching_not_supported`: 1–6, 14–17 (10).
- `variant_policy_needs_review`: 21–22 (2).
- `v1_group_choice_not_prepared`: 23–26 (4).

### cam-15-3

- `v1_matching_not_supported`: 14–20 (7).
- `v1_group_choice_not_prepared`: 27–31 (5).

### cam-15-4

- `variant_policy_needs_review`: 6, 8 (2).

## Next candidate: cam-15-3, not enabled

The only remaining exam with 40/40 conservative structural rows. It has no
paired-choice rows or unreviewed alternate syntax. Questions 14–20 share
one matching-heading group with ten explicit Roman-code options, labels
consistent with the source heading config, and seven keys all in the domain.
Questions 27–31 share six explicit A–F sentence-ending options, labels
consistent with the sentence-ending config, and five keys in-domain.
Questions 32–36 share nine explicit summary options with a one-to-one
key-to-label mapping (top-level and group phrase config agree); questions
37–40 each have a valid four-option single-choice bank. This is a
**mapping report**, not authorization to grade.

Remaining independent release work after approval:

1. Have the owner verify rights for grading, actual answer/explanation
   semantics, instructional constraints, heading labels and canonical passage
   text for this exam. Compare exact read-only authorized Cloud catalog
   fingerprints before any staging. The imported preview attestation alone
   is not a grading review.
2. Keep the existing cam-15-4 release and all receipts unchanged. The
   [pending v1 SQL](../tool/reading_scoring_drafts/20261221013000_reading_full_exam_v1.sql.pending)
   hardcodes cam-15-4 (table check, stage catalog, IDs, release and audience
   setters), rejects matching types and Roman option values, and only allows
   option arrays for MC/fill. Do not remove these guards globally. Build a
   separately reviewed exam-scoped immutable release mapping, binding the
   source/catalog/answer fingerprints, with default disabled and explicit
   audience/consent/owner checks. For heading rows preserve exact Roman
   option IDs (do not infer alphabetic aliases), and validate each in-domain
   value; for sentence-ending rows validate the shared first-row bank and
   all five identities. Reuse the existing exact-match normalization and
   idempotent frozen-attempt receipt/review semantics, not a new invented
   grading algorithm.
3. [ReadingFullExam.parse](../lib/features/skills/reading/models/reading_full_exam.dart)
   already accepts matching-info/matching-heading with verified options and
   one selection, but a matching row without verified options fails closed.
   [ReadingFullScoreRepository](../lib/services/reading_full_score_repository.dart)
   pins testId/releaseId to cam-15-4; a second exam requires an explicit
   per-exam release receipt binding (not broadening to any server payload).
   Test q14–20 Roman options and q27–31 shared bank at 320/390dp, blank and
   wrong rows, submit/Back/Retry/dedupe, same-account review, attempt freeze,
   foreign account, release mismatch, disabled/default, and preservation
   of cam-15-4. Use server grades only, no fake IELTS band or progress
   for viewing. AAA owns authenticated QA and any later activation/deploy.

No runtime, content, schema, credentials, OAuth, Supabase, or Vercel settings
are changed here. All other exams remain view-only unless separately
approved. The audit tool never contacts a network or writes a file.
