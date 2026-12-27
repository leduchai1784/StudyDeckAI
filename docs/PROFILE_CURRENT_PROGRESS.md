# Profile progress evidence contract

Profile progress counts study activity (not CEFR level, official IELTS band,
or knowledge mastery). Read-only, current signed-in owner; no server writes or
attempt sync from this screen. Account generation must remain unchanged from
the first ledger read through metadata validation and UI publication.

## Current IPA coverage

Only the dedicated Profile progress entrypoint opts in. The existing Home and
Roadmap local summary retain their low-cost historical count. Profile requests
current account-visible catalog identity:
- At most 64 categories (65-row overflow sentinel), `id,total_questions`.
- At most 800 choices (declared-total + 1 sentinel), strictly matching
  `id,category_id,word_a,word_b,target_word`.
- 2-second timeout per request, no automatic retry; no summaries/explanations, audio, or full
  practice payload and no persistent or cross-owner cache.
- Exact positive declared count per category, unique category/question IDs,
  matching category ancestry, valid distinct choices, valid target. Require
  server exact-count headers to agree with returned rows; a server-side
  result cap must never shrink the denominator. Any
  unavailable, malformed, ambiguous, or incomplete catalog keeps the
  historical count, never a reduced denominator.
- Current completion of a pair requires an original non-conflicting completed
  local attempt with exactly the current question IDs, target snapshots, and
  valid recorded responses. A 0 correctness score may be completed activity;
  duplicate attempts, incomplete practice, wrong-only review, removed pairs,
  and changed question identity do not add coverage.
- A disputed current original without a different exact completed original
  blocks the current percentage; historical evidence stays separately labeled.
  If disputed history itself cannot establish a count, show a read error.

## Remaining denominator requirements

| Area | Current app receipt | Required current denominator / identity |
|---|---|---|
| CEFR vocab / IELTS vocab | Verified deck word interactions (local historical count) | Existing public catalog summary exposes only source lesson ID, title/order and release description, not exact per-deck word IDs or counts. Need bounded release-backed distinct card manifest keyed by actual logical deck ID + word ID; combined CEFR must verify both source releases, deduplicate actual combined word IDs, and not include pending/unplayable rows. Do not fetch every topic payload from Profile. |
| Grammar | Completed lesson IDs joined to current lesson list | Existing valid lesson identity set; only measured when current catalog succeeds. |
| IELTS Reading | Existing retained local result and acknowledged exact receipts; current submission count | Current playable/scorable exact exam list, not all reference previews. Any full exam receipt must match its canonical test ID/source release, and completion differs from submitted with blanks. |
| IELTS Listening | No general completion ledger; exact score evidence is separate from study coverage | Current playable and reviewed distinct test release IDs + owner-attributed exact attempt coverage, not metadata for all preview tests. |
| IELTS Speaking / Writing | Session-only or separate translation exercise counts; no equivalent exam completion ledger | Stable session/topic/test receipt with source identity, complete actual response provenance and current accessible catalog. Never infer official score from activity completion. |
| Writing translation | Account-scoped completed sentence indices per exercise | Bounded current manifest keyed by canonical exercise ID + exact current sentence identity/version; mutable positional indices alone cannot prove parity. Existing count is intentionally count-only. |
| Dictation | Strict original receipts; newest 20 retained, exact fully checked exercise count | Current exercise IDs plus exact sentence/audio version fingerprint and owner-retained completion ledger beyond the 20-history window. Do not claim complete lifetime progress from bounded receipt history. |

These are requirements for future measurement, not claims that unavailable data
has been computed. Optional local original-practice releases should have
separately labeled coverage based only on their own canonical versioned
receipt; do not mix with IELTS certification results.

## Original practice coverage and score history

- Original Reading: current bundled canonical 40-question source; show the largest answered count of one retained submission, not a union of retakes. Retake partial results do not erase earlier full coverage.
- Original Listening: current authored set manifest, each independent canonical 40-question source. Sum first-submission answered counts across exact source IDs against the sum of declared totals (currently 80), never infer later retakes. Separate score history identifies the source title and its first submission.
- Original Grammar: exact current authored section manifest and receipt fingerprint, 162 distinct canonical (lesson ID, section ID) pairs. Completion requires all questions in the section answered; duplicate full attempts count once, partial attempts do not complete a section. Mixed review sections are section activity, not unique knowledge claims.
- These are Profile-only source groups; ordinary IELTS Reading/Listening and server Grammar totals remain unchanged. Score history displays actual earned counts, wrong/blank, date, and source label; no official band or CEFR mapping. Typed readers validate the originating owner lease and publish errors, not false zeros, for malformed sources. History UI paginates retained records without deleting them.

## Completion-only Speaking, Shadowing and Writing

- Speaking: exact learner-confirmed answer receipt (typed/recorded/both) tied to source release, topic and prompt ID. Current Forecast and Roulette source manifests are verified by their own service, without a Profile Cloud load. Combined percentage appears only when both cohorts are verified; otherwise overall historical count-only and any separately verified current subpart shown explicitly. No Band or pronunciation score.
- Shadowing: independent verified recording confirmation metadata. Native currently playable canonical sentence manifest can provide exact coverage; Web recording capability or stale source parity may leave historical count-only. It never contributes to Speaking answer counts or scores.
- Writing: explicit authored Task 1 prompt completion only from signed-in owner confirmation. Match canonical prompt ID and current content+visual fingerprint, currently seven original prompts. A valid historical/revised mismatch preserves the historical distinct prompt count without a percentage. Read errors are not zero. Draft saves, word-count text, rubric calls and score estimates are not completion receipts, and none is exposed here. No official IELTS Writing coverage is inferred.
- Chép chính tả: newly authored exercises continue using the existing bounded first-check score receipts (up to 20 retained). This is not a lifetime completion ledger and a whole-catalog or even pack completion percentage must not be inferred from it.
