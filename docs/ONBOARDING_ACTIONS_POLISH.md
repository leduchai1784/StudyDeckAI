# Onboarding actions — 2026-12-18

Owner selected final-save-only: Continue and Skip question update the current
account's in-memory answers without a server draft write. Closing/restarting may
lose unsaved answers. Existing historical server drafts remain readable; no data
cleanup, migration or Cloud mutation is part of this change.

Skip survey is beside the step indicator, separate from Continue / Skip question
in the footer. The shared survey header has no logout action. Review says
“Xem lại câu trả lời” and “Hoàn tất khảo sát”; loading/error copy describes survey
completion, without promising a generated learning roadmap.

Completion (or skipping the whole survey / all questions) still persists final
account status through the existing authenticated RPC and confirmed read-back.
Ownership, consent, revision checks, retry and server contracts remain in place.
The draft-saving service remains available for backwards compatibility; question
navigation no longer calls it. This supersedes per-step server-draft behavior in
GOOGLE_FIRST_OPTIONAL_ONBOARDING.md and PROJECT_CONTEXT.md.

Verification: final focused Flutter regression 158 PASS across optional survey,
login, authentication state, goal layout and existing question-flow tests (38s).
Whole flutter analyze --no-pub clean (4.9s); changed Dart format clean; git diff
--check PASS (existing unrelated CRLF warning). The first run failed on an obsolete
footer argument and old error-copy expectation; corrected before the final run.
These are widget/mocked-contract checks, not live Google/Cloud or native evidence.
No phase acceptance, Cloud changes, native build/install, deployment or Git
publication in this task.
