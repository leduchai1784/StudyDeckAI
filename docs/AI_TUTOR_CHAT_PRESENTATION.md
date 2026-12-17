# AI Tutor chat presentation and Vietnamese input — 2026-12-17

Status: IMPLEMENTED / LOCAL_VERIFIED. Native keyboard and installed-APK acceptance remain UNVERIFIED pending the coordinated build/device receipt. No phase acceptance.

## Changes

- `lib/features/ai_tutor/screens/ai_tutor_chat_screen.dart`: removes the per-answer Copy/Pronunciation buttons and Tutor screen's TTS initialization, listener and playback calls. Selection of answer text remains available through Flutter's standard selection behavior. Shared TTS service and other screens are untouched.
- The Tutor identity uses the existing purple container/on-container tokens; answer card, border and body use the active app theme. Bold and italic spans inherit the same body font and size instead of switching to smaller title/body styles. Inline examples use semantic theme colors and the shared font rather than a fixed grey/monospace style. Loading-stop colors now follow error-container theme tokens in light and dark modes.
- The question field keeps multiline Unicode input, adds Vietnamese/English keyboard language hints, an explicit newline action and the shared body text style/keyboard brightness. No restrictive formatter or controller listener is added, and composing text is not rewritten. Keyboard locale hints are requests to the operating-system IME, not a Vietnamese transliteration engine.
- `test/features/ai_chat_layout_test.dart`: updates obsolete action expectations, checks shared typography/theme inheritance and exercises Vietnamese composing/committed text, diacritics, multiline content and preservation after a failed send.

The existing chat history, account isolation, cancellation/retry, backend prompt and learning-progress flows are unchanged. No provider request, Cloud operation, Git publication or shared-theme modification by this session.

## Actual verification

| Check | Result |
| --- | --- |
| `dart format lib/features/ai_tutor/screens/ai_tutor_chat_screen.dart test/features/ai_chat_layout_test.dart` | PASS |
| `flutter test --no-pub test/features/ai_chat_layout_test.dart test/features/ai_unavailable_screen_test.dart test/features/ai_center_navigation_test.dart test/unit/ai_security_test.dart` | 54 PASS, 6 seconds |
| `flutter analyze --no-pub` | No issues, 9.9 seconds |
| `flutter test --no-pub scratch/tutor_presentation_capture_test.dart` | 2 PASS; final light/dark captures inspected with actual Be Vietnam Pro and MaterialIcons fonts |
| `python tool/scan_secrets.py` | 0 findings |
| Scoped `git diff --check` | PASS |

Captures `scratch/tutor-presentation-light.png` and `scratch/tutor-presentation-dark.png` use clearly isolated mock storage and example replies only; they are not native chats or real Gemini results. The first temporary capture harness stalled while encoding inside fake async; stopped that run and moved image encoding into `runAsync`. Final capture run passed. Initial captures lacked the test MaterialIcons font; final regenerated captures include it. No production code changed to produce the captures.

Stable source SHA256: chat screen `602e3b5bce31590962396ecac0a1e94b98290813840495660ecf8647c467d8a1`; test `9e55d791e32053aa41f86948e8cbf420d397a3f4b85930c8931063d53046ffea`. Source frozen; Flutter slot explicitly returned to the material-progress owner for combined checks/build/install. Shared CURRENT_STATE/TASKS/CHANGELOG are peer-owned; report link/status handed over for their coordinated update.

## Vietnamese input diagnosis and limits

Source inspection found no ASCII-only filter, no forced English locale, and no composing-value rewrite in the existing question field. Local Flutter text-input simulation successfully preserves Vietnamese diacritics and IME composing ranges. This rules out an app-level Unicode filter in the tested path; it does not prove a physical keyboard/IME is configured correctly on Android.

Direct ADB device checks failed to connect (`could not read ok from ADB Server`). A read-only process check found an ADB listener on port 5037 and the Pixel 7 Pro emulator, plus other boot-check clients. The shared ADB server was not restarted during the peer's device work. Android keyboard language/subtype and actual Vietnamese typing therefore remain unverified; no assertion that the emulator's input issue is resolved.

For manual verification once ADB/device access is stable: focus the Tutor question field, open the Android keyboard language selector, and select/add Vietnamese in the keyboard's Languages settings. If using Telex, select a keyboard/layout that supports Vietnamese Telex; the app does not transliterate `tieng Viet` itself. Test `Mình muốn hỏi tiếng Việt`, including composition edits and a newline, without sending a real-provider request. Desktop `adb shell input text` is not a reliable test of Vietnamese IME composition. If typing from a PC keyboard, also compare with the on-screen Android keyboard to isolate desktop/emulator key forwarding.

Pending: coordinated APK/install receipt, native Vietnamese IME typing, native light/dark response appearance and owner visual acceptance. No live Gemini generation is needed to validate the input field or render already saved chat history.
