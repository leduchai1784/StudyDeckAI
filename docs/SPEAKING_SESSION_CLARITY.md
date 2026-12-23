# Speaking practice session clarity and account isolation

## Current flow

Học tập → Luyện nói IELTS → Part 1 topic/compulsory or Part 2–3 cue card → Luyện tập / direct question → type or native recording/file selection → save current answer in memory → next question → summary → review answer → return.

Previous labels used the same "Lưu câu và tiếp tục" on final question. Progress was a bar with screen-reader counts only, and summary plain list; local file selection was described as an upload/recording even though no cloud upload occurs. A scoped media lease guarded recorder/file operations, but the in-memory practice route did not listen to scope changes: if the route remained mounted after change of account, previously saved text/media state could remain visible.

Changes: show numeric progress per session (direct-start at final question is 0/1 then 1/1), final CTA "Lưu câu và xem tổng kết", explain memory-only answers and no IELTS score/sync, confirm before accidentally leaving an active session. Summary uses LearnHub card and review list. Native action "Chọn tệp âm thanh", distinct chosen-file status and unknown duration instead of false zero; preserve selected file if decoder fails and offer playback retry. Web remains text-only. Native recording/speech APIs retained; no scoring or persistence changes. Subscribe to UserScope generation invalidation: invalidate the old route, clear private answer/media UI, stop playback/recording and deny late operations; relogging same owner does not restore the expired session.

## Verification

The existing route/widget fixture exercises 320 and 390 dp and 320 dp at larger text, all with simulated TTS/audio/recorder platform channels. It covers denied permission, retry after no recording, recording transitions, playback and deletion, text preservation, direct question and full session progress, summary and review, accidental-leave cancellation and actual confirmed exit. New checks exercise local file selection through injected picker with actual fixture file copied into scoped temporary storage, honest unknown duration and disabled seek, and account A→B→A while reviewing an audio/text answer. The route must display only session-ended state after invalidation; no old text or audio controls. Delayed platform examiner speak, playback resume and recorder start are released after scope invalidation to check late stop behaviour. No cloud calls, physical mic/audio or live sign-in verification from these fixtures. Real Web and Android device tests remain distinct release checks.

The path-scoped Speaking fixture workflow captures 320/390 dp PNGs from the actual Flutter widget with synthetic data and fake platform media; these are not a signed-in or device screenshot. They expire after seven days.
