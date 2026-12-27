# Shadowing completion metadata (local, separate from Speaking answers)

A playable, platform-decoded local recording can contribute a completion
receipt only when the learner explicitly taps **Hoàn tất** in the Shadowing
session summary. Recording, replay, self-comparison, visiting a summary or
choosing Luyện lại từ đầu do not save a receipt. The screen's original clip
validity checks and exact current exercise/sentence identities are required.
This is a recording confirmation, not evidence of actual speech, correct
pronunciation, fluency, official IELTS band or any practice score.

The current local source catalogue is fingerprinted from exercise IDs,
sentence IDs, reference text, stress markers and audio source references.
Only exact current matching display source and its recorded IDs are accepted.
Owner-scoped preferences store only source release digest, exercise ID,
sentence ID and original confirmation UTC. No answer text, actual media,
path/name, self-review, score, transcript, recording duration or cloud write.
Guest, unknown source and stale owner do not persist. The first confirmation
per exact source release/exercise/sentence wins. Corrupt or duplicate data
fails closed; if a save fails, the summary and recordings remain available
with retry or explicitly finish session-only.

`ShadowingCompletionStore().readCompletedSentenceCount()` is a strict
historical distinct local confirmation count for Profile. It does not mix
with the separate Forecast/Roulette original answer receipt count and is separate from the Forecast/Roulette answer count. Optional
`readVerifiedCurrentCoverage()` returns measured completion only against
exact currently playable static release and IDs; any historical release/ID
mismatch, guest, or unsupported Web recording yields null measured coverage
and preserves historical count. A verified source can report genuine zero;
never infer pronunciation, proficiency or an official score.
