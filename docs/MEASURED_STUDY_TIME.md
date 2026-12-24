# Measured daily study time

The learner's 5/10/15/30-minute goal is cumulative actual foreground practice time, not a minimum lesson length or a conversion into a required number of completed lessons. The progress bar uses measured milliseconds; the displayed whole minutes are rounded down. Completed lesson IDs and counts are retained separately. No history is reconstructed from estimated durations.

## Local tracker
- One tracker per authenticated account's app root. A route must be explicitly marked as an active lesson or assessment. The initial GoRouter-marked routes are entry check, deck quiz, flashcard review, grammar lesson, Speaking practice/shadowing, and Writing practice/translation practice.
- A topmost unmarked route, modal, background or inactive app stops the clock. Entering a learning route starts a foreground session; pointer scroll/move/down or keyboard activity extends it. An idle cutoff of five minutes permits passive reading/listening within that window; after that, interaction is required to resume. This is an estimate of active foreground use, not proof of concentration or score.
- Monotonic elapsed milliseconds are split by local civil dates; unexplained gaps over 30 seconds and wall-clock jumps are conservatively omitted. Ten-second periodic commits and route/lifecycle flush persist deltas into the existing account-scoped device store. Accounts cannot see one another's totals, and an expired lease cannot write. Failed writes remain pending for retry while the scope exists. Force-kill before commit or sign-out during a pending write may omit the last small interval.
- No cross-device synchronization or cross-browser-tab arbitration. This is a device-local activity measure, not server-verified learning duration.

Direct practice routes for Speaking, Writing, Reading and Listening review screens are marked. IPA starts only on loaded detail/practice/review, Reading reference only on a loaded selected passage, vocabulary word detail only when there is material to study. Actual AI Tutor chat requires an interaction after entering, excluding untouched chat and AI overview. Closing a dialog or returning from a non-study route does not double count. A local date is refreshed on route/interaction/lifecycle events.

Pending separate entry-marker changes: new/legacy Listening exam entry (owned by Listening PR), Dictation library/next/retry and CEFR/IELTS direct practice (owned by parallel scoring PRs). Do not imply complete route coverage before those changes merge.
