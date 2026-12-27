# Speaking completion metadata (local, not grading)

The current Speaking Part 1/2/3 catalogue and active four-card Roulette route
can record explicit answer confirmation without retaining learner answers.
Only the actual prompt identity is accepted: for forecast, the complete
current 112-topic / 576-prompt catalogue and exact question/part/cue point
projection; for Roulette, the exact active card and hints. The ordered
canonical source projection is SHA-256 identified so reused IDs across changed
releases do not silently become current completion.

A confirmed response must contain typed content and/or a local recording
whose source preparation or playback succeeded. This is a completion
indicator, not proof of actual speech, pronunciation, fluency, grammar,
content correctness, CEFR or IELTS band. A selected but unreadable audio
attachment does not count as recorded. A valid text answer can still be
confirmed independently. The local self-assessment remains session-only.

One versioned key inside existing `UserScopedStorage` stores only
`sourceRelease, topicId, promptId, part, confirmedAtUtc, kind`. No answer text,
recording bytes/path/name, transcript, score, checklist choices or provider
output is retained. Owner scope/generation is checked at entry, within and
after the transaction; guest and unknown/unavailable catalogue prompts write
nothing. The first confirmed prompt per exact source release wins; repeated
review/confirmation does not inflate counts. Invalid or duplicate records
fail closed without rewriting. No cloud sync, migration or external request
is introduced. The UI preserves the draft on failed local save and permits
retry or explicit session-only continuation. Summary states how many
confirmed prompts have corresponding saved metadata.

`SpeakingCompletionStore().read()` provides immutable strict receipts;
`readCompletedPromptCount()` provides historical distinct release+prompt
count for the Profile reader. It is not a denominator or an aggregate score;
current catalogue availability and parity must be established separately
before any percentage is presented. Shadowing recording-only sessions
remain separate and do not enter this answer completion count.

The optional `readVerifiedCurrentCoverage()` checks exact current source release
and all receipt IDs independently per Forecast and Roulette. Forecast must
already be loaded and complete (112 topics / 576 prompts); the function never
fetches it. Static Roulette can be verified without a network request. A
verified current catalogue may report zero when no receipts exist. Any old
release or unknown current ID for that source yields null measured coverage
while preserving the historical count. Guests have no measured coverage.

`readVerifiedForecastTopicCoverage()` uses the same exact source-release
validation and projects distinct confirmed prompts per original topic and
actual Speaking Part. It never fetches the catalogue and returns null for
unknown/pending/mismatching source or guest, allowing catalogue cards to
show verified true zero separately from unavailable progress.
