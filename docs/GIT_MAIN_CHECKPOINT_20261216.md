# Owner-authorized main checkpoint — 2026-12-16

Owner explicitly requested publishing the current project to `main` after asking
why recent work was still on `fix/onboarding-consistent-flow`. This supersedes
earlier batch-specific no-commit/no-push instructions for this Git operation.
It does not authorize deployment, Cloud migration, data changes or phase acceptance.

The checkpoint preserves all116 reviewed changed/new project files: restored
guest-survey/entry-check work, catalog approval/completeness integration,
Home/Learning/AI/Profile presentation, missing destinations, flashcard entry,
IPA practice/audio changes, tests, reviewed migration sources and evidence.
The six existing branch commits after `origin/main` are retained intact.
No history rewriting or force push. Backups, credentials, `.agents`, `scratch`,
APK/build outputs and private screenshots remain excluded by Git ignore rules.
The verified peer confirmed no active edits/tests/builds/Git operations and
held the shared worktree frozen during consolidation.

## Validation and limits

- Latest whole-project analyzer: no issues /26.0s; current debug APK build PASS
  /24.9s, installed on emulator;258 library hashes unchanged during build.
- Latest Profile roadmap/navigation checks:21 PASS. Flashcard focused checks:
  10 PASS. Detailed native/fixture boundaries remain in their individual reports.
- Fresh working-tree secret scan: zero findings; staged diff check PASS.
- Full `flutter test --no-pub` regression **fails**. Observed failures include
  pending TTS timers, missing Supabase initialization in fixtures and layout
  assertions. Their causes have not all been triaged; these are unresolved
  failures, not waived checks or evidence of a passing release. Final result:
  **1175 PASS /17 SKIP /557 FAIL**, exit1, runtime1m54s. The runner prints only
  the first few failing cases in its final list; that shortened list is not the
  full failure count.
- The first sandbox full-suite attempt did not produce results and was stopped;
  the actual regression was rerun with approved Flutter access outside sandbox.
- No new live provider/auth/Cloud/device matrix was run for this Git checkpoint.

This is a progress snapshot on owner request, not deployment readiness or a
phase DONE claim. Entry-check Cloud sync stays disabled; publishing SQL source
does not apply it. Existing verification gaps remain visible in feature reports.
