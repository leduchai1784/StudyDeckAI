# Remaining Grammar exact-scoring proposal (pending only)

**Not deployed, not staged, not activated.** Existing Nouns release (`grm_02_nouns`, six sections/340 items) and any Nouns score attempts remain completely separate. This proposal covers only the remaining 30 source lessons.

## Verified source and live reference boundary

- Existing owner-uploaded catalog course `75b34a76-7492-499e-a123-56bfc82ad887`; pinned repository blob `ae79256777c67cbebd95fbf59533b9d0bdf5b38d`, source file SHA-256 `5d30e555af7044bf4bab32ccdf08f19cfe2eda762961081a28bc119003aa7821`, 31 lessons / 168 sections / 7,246 globally unique question IDs. Root-level questions duplicate the exact flattened section array in all 31 lessons, so sanitization must remove metadata recursively from both copies.
- Remaining inventory: 30 lessons, 162 globally unique section IDs, 6,906 structurally keyed questions; each key is an integer within existing option indices, all option text/explanation fields structurally present. Largest section: 200 questions. No missing answer values generated. This proves structural integrity and identity, **not** expert validation, content rights beyond recorded owner metadata, external test validity, or learner mastery.
- `remaining_grammar_manifest.json` records only exact IDs, positions, counts and source/projection hashes, not answer values. Each section hash is reconstructed from the source and included in the original envelope pin; exact live equality is checked independently. Live catalog currently reference/pending, not an approved high-stakes assessment. Direct raw lesson SELECT exposure is legacy; answer material also exists in the public repository, so even a private scoring RPC is self-practice, not anti-cheat or official IELTS/CEFR scoring.

## Pending SQL scope

Installation creates isolated manifest, original source, release, audience and attempt storage plus four new RPCs. New private tables have RLS and no learner grants; effective table/column/function ACLs are verified. Existing Nouns objects, catalog grants, course/lesson review state, OAuth, secrets, other skills are untouched. No stage, learner assignment or release enabling runs on install. SQL is outside automatic migrations.

- Private stage `stage_grammar_remaining_lesson(external_id, original_sha, public_sha)` locks one exact lesson and validates course/source/payload/section hashes/counts, duplicate root question snapshot, existing key-free reference projection and matching IDs. Stores original raw envelope privately, validates every section, then updates exactly that one lesson content field to existing recursive sanitizer result. Reference API page must be byte-canonical identical before and after; mismatch or update fault rolls the whole transaction back. Idempotent replay rechecks exact source and release metadata. No automatic restoration; disable release first, verify current exact pins/backup and obtain separate operator approval for any restore.
- Stage returns disabled per-section release hashes. Separate private operator release setter requires external ID, exact section ID and release SHA; audit and consented audience first; public activation requires separate explicit decision. No bulk live stage/enable. Any catalog/hash drift blocks servicing; operator can disable even during drift.
- Public RPC family: `get_grammar_remaining_section(external_id,section_id)` returns key-free content; `begin_grammar_remaining_attempt(external_id,section_id,submission_key)` returns opaque attempt ID and exact total; `submit_grammar_remaining_answers(attempt_id,answers)` requires the full exact answer set, server scores equal indexed matches, immutable same-payload retries, no hidden client score or official band; `get_grammar_remaining_review(attempt_id)` returns prior submission and key/explanation only to the owning consented learner after submit while release remains valid.
- Nouns remains routed through its existing dedicated RPC family; generic remaining calls reject Nouns IDs, and old generic assessments are not overwritten. Cross-lesson/section pairing and submission-key reuse across resources are denied.

## Dedicated client adapter (implemented separately on main; release still pending)

1. `lib/services/grammar_remaining_assessment_service.dart` uses the exact remaining ID/section count allowlist and the same owner lease pattern as Nouns. The current `GrammarLessonDetailScreen` routes new remaining lesson attempts only to the new RPC family, never inferred local answer keys or old generic RPC fallback. Exact Nouns and prior generic attempts keep their original transport.
2. Before answer selection, `_checkExactSection` compares the authenticated server projection's IDs/order/question text/options to the current public lesson snapshot. Missing, mismatched or disabled release stays reference/preview only, with a retry and no numeric zero-score claim. Keep theory browseable and preserve selected draft data without grading.
3. The screen persists an explicit `assessmentBackend: grammar_remaining_v1` marker with submission key before begin; after reopening, verify idempotent begin matches the exact opaque attempt before submitting. A submitted attempt retries review only. Owner lease invalidates old asynchronous results. Only exact `server_exact_v1` scores go to the existing GrammarScoreRepository with lesson/subtopic/fingerprint; legacy receipts remain unchanged. No wrong-only retry gets a new original score and no historical score backfill. Review shows answer keys only after verified submit.
4. Existing tests cover exact service identity, count, key leak, drift and stale owner, plus route-level unavailable/mismatch, submission and review at 320/390. Before learner release: verify exact current CI and test 320/390 dp existing LearnHub theme, long titles/loading/reference/error/retry, enabled full score/zero/review, section independence, account switch, retry/reopen, existing Nouns regression; report mocked vs actual auth/device evidence separately. Stage all further lessons only with explicit approval per exact release scope, independently verify live safe review and data parity; public activation remains separate. Main-only deployment policy applies.

No claim of completion based on this proposal, local mocked tests or a disabled staged release. No official band or generalized level inference.

## Release checklist (29 December 2026)

AAA read-only production metadata check at 16:39 VN: 31 Grammar lessons,
none marked approved; existing Nouns release was enabled/public (6 sections,
340 items). The separate remaining Grammar release table was absent. This
confirms the remaining adapter is gated, not an active assessment; source
structural inventory is separate from live reviewed approval.


- [ ] Read live course and lesson metadata and compare exact IDs, order,
  31/168/7246 total and remaining 30/162/6906 structural candidate counts;
  compare original envelope and public projection hashes to the existing
  manifest in memory. Count alone does not prove answer semantics.
- [ ] Choose one complete existing lesson for independent instructional and
  authorization review. Check every source question's option order, unique
  correct index, explanation and intended interpretation. Reject content or
  manifest drift; do not invent or infer missing keys.
- [ ] Separately approve pending SQL installation. Confirm the new exact
  private objects expose no keys, enforce effective grants, preserve existing
  Nouns and legacy receipt identities, and default to disabled.
- [ ] Separately approve staging that single reviewed lesson using its exact
  original/public SHA, then compare reference API projection byte-canonically.
  Confirm all section releases remain disabled and counts/fingerprints match.
- [ ] Separately approve exact section SHA and consented test audience; confirm
  actual client unavailable and eligible states, independent section attempts,
  frozen answer replay, prior-owner rejection, review and receipt. Preserve
  learning drafts and old user records; no bulk enable or mastery/band claim.
- [ ] Verify exact Flutter/SQL CI and real Web/Android test before a broader
  release decision. If any prerequisite fails, keep the affected section
  reference-only while theory and the existing Nouns route remain available.
