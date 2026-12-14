# UI consistency screenshot evidence

`before/` preserves the 26 captures taken by the preceding Codex before presentation edits. `after/` contains 29 captures from the real Flutter widgets on Pixel 7 Pro (`emulator-5554`), using the test-only synthetic identity/local transport in [the harness](../../../integration_test/phase5_visual_test.dart). No real account identity, OAuth session or backend acceptance is established by these screenshots.

Reproduce after captures:

```powershell
flutter test --no-pub integration_test/phase5_visual_test.dart -d emulator-5554 --dart-define=UI_CAPTURE_PHASE=after --no-uninstall
python tool/collect_ui_screenshots.py after
```

Matched examples: [Grammar before](before/grammar_lesson.png) / [after](after/grammar_lesson.png), [Flashcards before](before/deck_list.png) / [after](after/deck_list.png), [Listening before](before/listening.png) / [after](after/listening.png), [Reading before](before/reading.png) / [after](after/reading.png), [Writing before](before/writing.png) / [after](after/writing.png).

Additional catalog captures have no matching before image: [IELTS](after/learning_ielts.png), [CEFR](after/learning_cefr.png), [Grammar catalog](after/learning_grammar.png). Grammar advanced wrapping was corrected after these captures and then verified by the full 60-case widget matrix; no advanced-tab screenshot acceptance is implied.

Horizontal theory tables intentionally retain horizontal scrolling with an instruction. Widget matrices separately exercise five sizes and text scales 1/2; the emulator screenshots represent its current size/scale only. Native audio/recording, TalkBack, physical devices and real backend behavior remain unverified.
