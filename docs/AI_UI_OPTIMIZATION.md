# AI interface and destinations — 2026-12-16

Owner-requested current-app rebuild: `flutter build apk --debug --no-pub` **PASS13.3s**; all300 library source hashes unchanged. APK remains SHA256 `69c9ad62dacbb80f4b28011dedded25270e1e29ad4c242a13ee022837fdef1db`. Installed-r **Success** on Pixel_7_Pro/emulator-5554 and issued app launch successfully. No source edits, data reset, provider/Cloud/Git action or redundant test-suite rerun in this build-only batch.

## Tutor chat customization — 2026-12-16

Latest owner refinement: removed the entire Tổng quát/Ngữ pháp/Viết/Nói mode-chip row from the composer. Keep the text field, in-chat prompt lightbulb and send/stop controls. Existing internal prompt/mode compatibility is preserved; no new service behavior. Earlier chip descriptions and61-test artifact below are historical; bounded final checks/install receipt follow for this small removal.

No-mode-row final receipt: chat-layout + unavailable-backend **7 PASS / 0 FAIL,2s**, formatter0 changes, whole analyzer **clean14.9s**, debug build **PASS29.6s**. Installed-r **Success**, launched with storage preserved. Latest APK SHA256 `69c9ad62dacbb80f4b28011dedded25270e1e29ad4c242a13ee022837fdef1db` supersedes `09f6ea06…`. Secret scan0/diffPASS. No repeat of unrelated61-test suite after this narrow UI removal; no new provider request or Cloud/Git change.

Final native screenshot confirms the mode-chip row is absent, all4 in-chat suggestions and the lightbulb/input/send controls remain. App left open on the updated Tutor screen. No prompt selected/sent during this visual check.

Final retained-history refinement: an in-composer **Gợi ý câu hỏi** lightbulb opens the same four prompt cards even when saved messages exist, without deleting history. Selecting a card closes the sheet and prefills text/mode; no request is sent. Extended the stored-message test to exercise this path. Combined final chat/unavailable/center/navigation/Learning-layout regression: **61 PASS / 0 FAIL,5s**, whole analyzer **clean9.4s**; formatter0 changes. This final run supersedes the earlier38-test revision for current source. Includes the peer's final dictation/IPA Learning shortcuts and root's additive `/listening/ipa` route to the existing screen; no new IPA logic. Build/installed-artifact receipt follows below.

Latest installed artifact: final debug build **PASS18.9s**, SHA256 `09f6ea062072efe2c6ee0fc03a1b48d81de1441eb07e586e086fac776c625cb0`. All300 lib manifest entries unchanged during build. `adb install -r` **Success**; launched without requesting a timed cold-launch measurement. Native screenshots verified the center without duplicate input/prompts, customized chat with retained stored messages and the in-chat lightbulb sheet showing all4 prompt cards. App left in the chat suggestion sheet for owner review. No card selected/question submitted, no history cleared, no provider/Cloud/Git action. Actual keyboard and new successful AI generation were not device-tested. Working-tree secret scan0/diffPASS. Supersedes intermediate chat APK `e878490c…` and earlier combined UI artifacts; intermediate timed launch returned timeout12472ms and is not claimed as a clean launch.

Final owner clarification: **the AI center has only “Mở AI Tutor”; question input and all four starter prompts belong inside chat.** Removed the overview composer/prompt grid and their controller/dispatch. Chat cards cover grammar, sentence correction, conversation and IELTS vocabulary; they only prefill editable text/mode/focus. Final four-file regression (chat layout, unavailable backend, AI navigation, route recovery): **38 PASS / 0 FAIL,5s**; final whole analyzer **clean12.6s**. This supersedes the intermediate23-test revision below. Independent peer final delta review matched overview `7DB7C32F` / chat `92591116` and found no blocking issue; no peer test rerun implied.

Owner requested customizing the chat screen. Updated only `ai_tutor_chat_screen.dart` presentation and new `test/features/ai_chat_layout_test.dart`. Existing send/history/retry/cancel/TTS/storage/gateway methods are preserved. Added editable prompt cards (prefill and focus only, no send), explicit existing-mode chips, a simpler toolbar, labelled user bubbles, bordered readable AI answers, semantic dark-mode loading surface and compact composer for small screens/large type/keyboard. Copy/speech/stop and explicit history deletion confirmation remain available; no real prompt was submitted during this batch.

Validation: formatter PASS; new layout6 + existing unavailable1 + AI navigation16 = **23 PASS / 0 FAIL, 3s**; whole analyzer **No issues found,9.6s**. Includes 320dp/2x light/dark with and without260dp keyboard inset, stored synthetic conversation rendering/actions, prompt prefill/mode selection and preservation on failed send. Two initial small-screen multiline-composer overflow cases were fixed by compact max-two-line input and hiding the redundant footer; all23 then passed. No whole-suite or actual provider success is claimed. Build/install/native visual receipt and independent source review follow when collected.

Owner requested improving the AI screen and designing appropriate destination screens. Bounded UI implementation only; existing Gemini chat/service behavior and authentication guards are preserved. No Recommendation/RAG/Agent engine, grading, plan mutation, provider call or Cloud change was added.

| Entry | Destination | Actual behavior |
| --- | --- | --- |
| Mở AI Tutor | `/ai-tutor/chat` | Existing chat, opens without sending a request |
| Question input / four starter prompts | Inside `/ai-tutor/chat` only | Prompt cards prefill editable text; sending requires the explicit send action, gated by availability |
| Lịch sử hội thoại | `/ai/history` | Separate read-only account-scoped messages stored on this device; newest first, 50 at a time |
| AI Learning Agent | `/ai/tools/agent` | Capability/status screen; unavailable, no created plan; links to existing Learning/Tutor |
| AI Recommendation | `/ai/tools/recommendation` | Capability/status screen; unavailable, no fabricated ranked content; links to Learning/Tutor |
| Luyện viết | `/ai/tools/writing` → `/writing` | Explains actual practice and explicitly unavailable AI scoring, then existing catalog |
| Luyện nói | `/ai/tools/speaking` → `/speaking` | Explains actual practice and explicitly unavailable AI scoring, then existing catalog |
| Unknown tool ID | Typed detail fallback | Visible recovery to AI center |

Overview uses existing semantic purple/pastel tokens, BeVietnamPro and responsive grids. Added one typed detail-screen implementation for all four tools and a separate history screen using the existing `GeminiAiTutorService`/`UserScopedStorage`; no duplicate persistence schema or fake conversation sessions. History reloads after returning from chat, clears rendered messages on scope changes, and rejects stale asynchronous reads. Error/retry/empty and older-message actions are included. Global router guards still protect these routes.

Validation:

- Formatter PASS for overview, new screens, routes and new navigation tests.
- `flutter test --no-pub test/features/ai_center_navigation_test.dart test/features/route_recovery_test.dart test/features/main_tab_presentation_test.dart --reporter expanded`: **49 PASS / 0 FAIL, 21s**. Includes tool destinations, separate history/empty state, real synthetic stored message visibility and account-switch clearing, unknown ID, narrow 320dp/2x light/dark detail layouts and existing prompt submission. Initial run had 5 new fixture failures (browser URI assertion for imperative pushes and missing scoped storage transaction); fixtures corrected before final passing run.
- Whole `flutter analyze --no-pub`: **No issues found, 16.7s**.
- Existing peer independently reviewed overview/history/detail/routes and their storage dependencies at hashes `DE00EDE6`/`64FD7EE3`/`4C74B3CC`/`393874D1`: **no blocking finding**. No independent test rerun or live/device acceptance implied.
- `flutter build apk --debug --no-pub`: **PASS, 33.8s**. Build includes current Home, Learning and AI presentation. Install/launch receipt follows when collected.

Status **IMPLEMENTED / LOCAL_VERIFIED**. No authenticated native Home/AI traversal, real Gemini request, Cloud sync acceptance, Git publication or phase DONE is inferred from widget tests/build. Existing [Home](HOME_UI_OPTIMIZATION.md) and peer-owned [Learning](LEARNING_UI_OPTIMIZATION.md) reports retain their bounded evidence.

Owner then explicitly requested running the new Home in the app. Combined debug APK SHA256 `34ea325678a5e673712463853de6297257ea865ef407d2402e1d0a9cfe2c1145` installed with `adb install -r`: **Success**, preserving app storage. `am start -W` reported **timeout11714ms**, not a successful timed launch; subsequent `dumpsys` confirmed StudyDeckAI top-resumed and screenshot showed the real Home loading state and four-tab shell. Final data-loaded visual observation is separate from installation/launch evidence. No logout/reset/provider request was performed.

Final bounded native smoke: preserved signed-in account reached the **new Home with real lesson/time/progress values**; AI tab opened the updated center; tapping Agent opened its actual unavailable-status detail screen. Screenshots inspected locally under ignored scratch. Returned to Home afterward. No study completion, prompt submission, provider call or plan mutation. Other tool/history native journeys remain unverified. Final source hashes still match peer review; working-tree secret scan0 and diff check PASS.
