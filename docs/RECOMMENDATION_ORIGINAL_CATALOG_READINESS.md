# Original practice recommendation and REC-01 evidence boundary

The current StudyDeck runtime uses deterministic, owner-scoped rule suggestions.
This is separate from the offline Python / TypeScript REC-01 hybrid ranker.
There is no model training, inferred CEFR/IELTS level, or calculated
learning-effectiveness score in the original-practice routes.

## Why the original catalog is not currently admissible to REC-01

Read actual `supabase/functions/_shared/recommendation_evidence.ts` and
`recommendation.ts`: the evidence adapter accepts six Cloud deck/lesson
namespaces with UUID content IDs and a verified source payload hash.
The original local practice source identities below intentionally are not
Cloud lesson UUIDs.

| Original source | Source identity / inventory | Duration evidence | Eligibility gap |
|---|---|---|---|
| Reading quick | studydeck-reading-quick-v1, 6 questions | none; question count only | local bundled source |
| Reading extended | studydeck-reading-extended-v1, 3 passages / 40 questions | none | local receipt content SHA, no Cloud curator registry |
| Listening | studydeck-listening-original-v1 and studydeck-listening-original-02-v1, 8 scripts / 80 questions | source declares 0 (unknown), fixed machine voice | local authored source and stored synthetic clips, no curator registry |
| Grammar | 30 exact lesson IDs / 162 section IDs; 278 distinct authored prompts, 23 mixed reviews | none per original section | original manifest is not server source scoring approval |
| Dictation | studydeck-dictation-v1-{station,campus,market}, 3 themes × 5 exact sentences | clip durations only, no course duration | authored source, fixed machine audio and owner-local exact first-check receipt, no curator registry |
| Writing Task 1 | studydeck-original-task1-community-visits-v1 | 20-minute practice target, not measured completion | original task/chart, no REC-01 curator evidence |

Exact app routes and authored answer mappings make these useful for local
practice, but do not establish a verified CEFR level, duration to completion,
expert approval, prerequisite registry, current authenticated Cloud access,
or the REC-01 namespace/UUID binding. Therefore **none of these original
identities is admissible to the existing TS Hybrid gate**. This statement
does not re-audit the entire live Cloud catalog. Do not flip evidence flags,
substitute an approximate CEFR level, map IELTS bands to CEFR, treat question
count as minutes, invent a UUID mapping, or turn on the Hybrid ranker to
produce a number.

## Safe user-facing runtime behavior

- Reading starter uses the independently authored six-question practice
  directly rather than the first imported Cambridge preview row. The source
  count is factual; no claim that 6 questions take a certain number of minutes.
- Listening starter opens the original 40-question script practice, explicitly
  labelled machine voice; its existing playback gate controls scoring.
- A recent original Reading 40-question receipt with at least two actually
  incorrect answered items can suggest the same practice. The device-local
  content fingerprint and owner are checked, and the latest receipt is
  revalidated at route opening. Blank-only/future/stale/conflicting receipts
  do not imply weakness and cannot become a review recommendation.
- An original Grammar section with an actual incorrect answered item may be suggested for review. The latest result per exact section and exact section fingerprint/owner are checked, not a percentage aggregated across unlike drills; a newer clean or blank-only attempt for that section suppresses older misses. Mixed reviews remain distinct practice sections. The original grammar direct route does not reopen or grant access to the pending source assessment.
- A recent exact original Dictation receipt with an actually incorrect checked sentence may suggest the same independently authored theme on Home. The latest retained per-theme receipt must match the current source fingerprint and owner, and is revalidated at route entry. A newer clean, incompatible, future or simultaneous conflicting receipt does not support an older weak claim. The reason states exact checked/correct counts only, not which words were wrong, and never treats unattempted sentences as wrong. This separate support exercise is considered only for explicitly selected Dictation or no preference, not as an IELTS Listening skill result. The older optional caller contract remains unchanged.
- Existing eligible server-exact practice and vocabulary recommendations
  remain separate. Competing review candidates are ordered by observed
  completion/receipt recency, never by comparing correctness percentages
  from unlike exercises.
- Resume and real due-card priorities remain unchanged; no catalog score,
  learning plan, receipt, provider request, Supabase write or calendar
  operation is created by making a suggestion.
- The direct practice route participates in existing actual active-learning
  time tracking. Time spent is not an estimated duration or a mandatory
  completion target. The existing deterministic Learning Agent draft
  validator continues to admit only trusted positive duration metadata;
  unestimated local practice is not inserted as a fabricated planned lesson.

## Evaluation boundary

The default Reading starter regression was demonstrated RED before the
route fix; current tests exercise actual registered routes, owner-switch and
receipt freshness, local practice rendering at 320/390 dp in both themes,
and existing publication/owner gates. Device-local fixture results do not
represent actual learner outcomes, physical audio playback, or a provider
benchmark. A future hybrid deployment requires reviewed versioned metadata
and request access evidence, plus a valid offline/online learning study.
