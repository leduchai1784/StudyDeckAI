# Owner-authorized Git checkpoint — 2026-12-17

Owner requests publishing the latest preserved work and automatically committing
and pushing after each completed work batch. This confirms the standing
checkpoint workflow in PROJECT_CONTEXT.md section 19. Run relevant checks,
review the exact diff and scan for secrets before publication. Future work
remains subject to existing phase, Cloud, deployment and data-access limits.

Checkpoint scope: material-progress center, stable vocabulary checkpoints,
explicit-response progress, exact IPA attempt restoration, Tutor chat
presentation/input improvements and server-only Tutor policy, with related tests
and reports. Existing source changes were preserved; no new product feature was
implemented during checkpoint preparation. Live Herdr discovery showed this
session working and the other session idle; no additional agents were started.

Fresh validation for this checkpoint:

- `flutter analyze`: PASS, no issues (77.9s).
- Six changed/new Flutter test files: 30 PASS (37s): ai_chat_layout_test,
  ipa_practice_flow_test, material_roadmap_test, flashcard_study_response_test,
  material_ipa_cache_test and material_progress_test.
- Cached Deno `test --no-remote` on handler_test.ts and tutor_prompt_test.ts:
  25 PASS, including type checking; provider transport is mocked.
- `python tool/scan_secrets.py`: zero findings in working tree. This is the
  repository's bounded pattern scanner, not proof of absence of every secret.
- `git diff --check`: PASS before staging.
- `flutter build apk --debug`: PASS (Gradle 66.3s); SDK XML-version warning.
  `adb install -r`: Success on Pixel 7 Pro / emulator-5554.
  Cold launch: Status ok, TotalTime 10506ms; live PID and topResumedActivity
  confirmed MainActivity. Existing app storage/session retained.

Full Flutter suite was not rerun; historical failures remain documented.
Real Gemini behavior, native Vietnamese IME composition, full seven-module
checkpoint acceptance and remote integration remain unverified. No Cloud
migration, backend deployment or real-provider request was performed.

Publish to the existing main branch with a normal push. Record the resulting
commit and confirmed remote status in the owner-facing completion message.
