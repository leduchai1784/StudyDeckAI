# Owner-authorized incomplete vocabulary removal — 2026-12-16

IMPLEMENTED / LOCAL_VERIFIED / INTEGRATION_VERIFIED for the bounded cleanup.
Owner first approved cleaned material running in the app, then explicitly
requested comparison and deletion of incomplete/unsuitable records on Supabase.
Phase 3 remains PARTIAL; other database/assessment groups are not accepted here.

## Current Cloud result

Single project: StudyDeckAI / `sxrbxlsuuqidjrpgzxwb` / Free.

| Expanded dataset | Before | Retained | Deleted |
| --- | ---: | ---: | ---: |
| CEFR | 7,801 | 334 | 7,467 |
| Topic IELTS | 7,298 | 380 | 6,918 |
| Total | 15,099 | 714 | 14,385 |

Original CEFR's 180 records remain, so combined CEFR still contains 514 records.
All other vocabulary datasets are preserved. Overall Cloud totals are 10
courses, 267 lessons and 1,575 vocabulary rows; 894 vocabulary rows retain the
owner approval recorded in group 1. No course/lesson identity was deleted.

## Comparison and deletion rule

The exact pre-delete Cloud snapshot was compared using original numeric IDs,
explicit original-ID/UUID bindings and lesson ownership. Mirrored title,
Vietnamese meaning, transcription, example and part of speech must agree
between payload and vocabulary projection. Every selected record must contain
non-placeholder values for title, Vietnamese meaning, English definition, part
of speech, transcription and example, using the existing app cleanup function.

Only pending records missing one or more required fields were deleted. A
reviewed/rejected candidate, projection mismatch, duplicate/broken binding or
unexpected inventory aborts preparation. Heuristic quality flags alone are not
evidence of linguistic errors and were not used to delete complete words.
This is a structural/completeness cleanup, not independent linguistic review.

Every retained word and vocabulary row is exactly equal to the corresponding
source record, including original ID, ordering, examples, translations,
provenance and source review flags. No replacement text or AI translation was
generated. Twenty-three lesson payloads and binding arrays were filtered
together, their existing word/enriched/metadata counts recomputed, and the two
release vocabulary counts updated. Release state and prior source hashes stay
unchanged; release cleanup metadata records the before/after counts and rule.
Existing app preview/study gates remain in force.

## Preservation, recovery and actual execution

Before writing, catalog-only backups, excluded-ID ledger, expected after-image,
exact SQL, hashes and restoration SQL were saved under the Git-ignored private
`scratch/vocabulary-prune-20261216/` directory. No learner rows or credentials
were exported. The original catalog snapshot is about 48.5 MB; large private
backups/SQL must never enter Git or assets.

Cloud preflight confirmed zero candidate references from flashcards, questions
or recommendations and zero application triggers on affected catalog tables.
The atomic deletion transaction locks all 33 public tables against writes,
checks every preflight count/hash, rechecks references/FK inventory, updates
payloads and course counts, and deletes exactly the pinned 14,385 UUIDs.
Any drift/reference aborts the transaction. It verifies all 30 other public
tables and the untouched portions of courses/lessons/vocabulary before commit.
No cascading delete, learner edit, schema/policy/grant change or migration-ledger
write occurred. An uncertain apply is never automatically retried.

After commit, independent snapshot comparison verified every retained row and
every affected payload/binding/count against the expected after-image. All 30
other public tables and all out-of-scope catalog rows have unchanged counts and
hashes. The actual app transport read the resulting catalog successfully.

Forward SQL SHA256:
`db15565a527109a3f24372ce21eed945508efafe7a2b81361e2633430c778e3e`.
Before snapshot SHA256:
`ea9f054f2ae090ab6e3eb37cda91f15b1c58f24cd384e96a13de348f67ef9c00`.
Private restoration SQL SHA256:
`cd1d3d4436a7ac071cd84b7ae51c076c1cb9f69552b0f222404d405df55fa9ff`.

Recovery was tested against disposable PostgreSQL using the exact original
catalog: restore reproduced every table count/hash and original content byte.
Cloud restoration was not run. The full private `restore.sql` requires a
separately authorized direct PostgreSQL connection because it exceeds the
Management API request-size limit. It rejects changed after-images/ID collisions
and runs atomically; do not blindly paste it into the Management API or replay
the deletion. Recovery after later user/catalog changes requires fresh review.

## Checks

- `python -B -m unittest tool/test_prune_incomplete_vocabulary.py -v`: 4 PASS.
- `node tool/test_prune_incomplete_vocabulary.mjs`: 5 PostgreSQL groups PASS:
  real-source filtering/equality, binding integrity, exact full restoration,
  concurrent-drift rejection and referenced-candidate rejection. Initial local
  harness failures were a Cloud-only untouched-catalog baseline and a missing
  synthetic quiz title; both harness fixtures were corrected before Cloud apply.
- `python -B tool/prune_incomplete_vocabulary.py --snapshot before`: actual
  Cloud backup, followed by pinned preparation and an independent fresh
  preflight immediately before the authorized `--apply`.
- Apply returned `INTEGRATION_VERIFIED`; private `verified.json` records exact
  14,385 removals/714 retained records, with after-image and preservation checks.
- Working-tree secret scan: zero findings. Backups/restoration SQL are ignored.
- `flutter test --no-pub test/unit/cloud_learning_catalog_live_test.dart
  --dart-define=LIVE_CATALOG_READ=true`: 4 PASS / 16s after deletion: 334 CEFR
  expanded words, 19 topic groups/380 complete words, 860 original words and
  all 31 answer-free grammar lessons. The old 7,298 topic expectation was
  updated to the owner-authorized 380-record catalog.
- Native visual traversal, APK rebuild, two-account OAuth and trusted grading
  acceptance were not performed. No app source, raw content source, provider,
  commit or push change.

This supersedes the retained-7,801/7,298 source counts in earlier CEFR/topic
cleanup reports for current Cloud storage; those reports remain historical.
The group-1 preflight package/backup describe the state before this deletion
and must not be replayed against the changed catalog.
