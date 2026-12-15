# Onboarding flow independent review — 2026-12-15

Status: **BOUNDED SOURCE/CONTRACT REVIEW COMPLETE; LIVE COMPLETION BLOCKED**. Reviewer: studydeck-reviewer; Builder: studydeck-builder; Lead: studydeck-lead. Owner authorized review of the existing bounded onboarding rework only. No owner acceptance, app implementation, Flutter checks, Cloud request or phase opening by Reviewer.

## Stable handoff review result

Reviewed base `c0b2ba675628f770dfab19daea741a6e58cf1cbc`, branch `fix/onboarding-consistent-flow`, supplied bundle marker `ddd9e6418d59cf7a3fcadfe5da08fb6a5a1c151a3013645cba4c963dd28d3e7f`. Independently compared all **17 individual file SHA256 values** in `scratch/onboarding-review-manifest.json` with current bytes; no mismatch. The bundle marker identifies Builder's handoff; per-file hashes were the independent verification.

**R2 resolved in source.** `OnboardingQuestion.validAnswer` rejects unsupported values, incompatible goal/target pairs, multiple single-choice values and duplicate multi-select values. `OnboardingDraft.complete` and `resumePath` use that validator; question UI/progress, summary submission and `markForSync` use the same draft contract. Server restoration retains raw responses in `legacyAnswers`; goal edits keep the incompatible original target visible with an explicit repair label. Read the malformed goal/target/multi-select tests and persistence assertions without rerunning them. No additional blocking app-code finding identified in this bounded review.

**R1 remains an unresolved integration blocker.** Builder now explicitly documents the recorded deployed four-field validator and six-field payload incompatibility in `ONBOARDING_FLOW_REWORK.md`. Restricting duration does not close it; real six-question save success remains BLOCKED pending separately authorized backend work. No migration/API change or live probe by Reviewer.

Also reviewed guest-claim ordering before server restoration (avoids suppressing an unfinished guest draft), local-owner draft precedence, completed-account routing, explicit pending-sync conflict handling, summary edit/back return, retained 60-minute repair, duplicate-submit guard and server-confirmed read-back before clearing the draft. The enum extraction preserves six routes and the service re-export. The shared-header Wrap is confined to the existing header metadata and matches the reported narrow-layout repair.

Evidence limits: Builder reported the eight-file fixture run as **299 PASS / 2 FAIL**, followed by **4/4 responsive PASS** after the header edit. Those results describe different revisions; they do not establish a final complete eight-file PASS. The old +286 run remains **INTERRUPTED**. Reviewer read the final analyzer log (`No issues found!`) and APK log (`Built ...app-debug.apk`); these are Builder execution evidence, not independent Reviewer runs. No duplicate Flutter/analyzer/build/device checks were run while Builder held the slot. Native install/smoke, real Google/session/restart/Cloud completion and owner acceptance are outside this source-review conclusion. The integration harness uses fixtures and has not been certified here.

The preliminary findings and original hashes below are retained as historical evidence; the stable handoff assessment above supersedes their R2/open-revision status.

Final slot-release handoff: Builder reports unchanged stable marker, clean analyzer, fresh APK/install Success and an existing completed account visually restored directly to Home, with no logout/storage clear/real OAuth/deliberate Cloud writes. Reviewer did not observe this device run; it does not verify guest onboarding or six-answer save. Guest native smoke and integration harness remain unrun. No additional check was started after slot release; source/contract review is complete with R1 remaining BLOCKED.

## Ownership and revision

Read AGENTS.md, PROJECT_CONTEXT.md, coordination README, both state files, current state/tasks/roadmap and Builder scope before review. Builder owns app/tests and ONBOARDING_FLOW_REWORK.md. This report was absent and outside peer claims; Reviewer claimed it in its state before creating it. No app/tests/shared summary edits.

Base SHA: `c0b2ba675628f770dfab19daea741a6e58cf1cbc`. Builder is still IMPLEMENTING; this is not a stable READY_FOR_REVIEW revision. Evidence re-read before writing; later edits require fresh review.

| File | SHA256 at preliminary review |
|---|---|
| lib/services/survey_service.dart | 0B723FF8768135489BBD00A4FE23D76D9F088CE3960578FE1BA1B4A71F760F7B |
| lib/services/learner_setup.dart | C03BD5B490A8239A8B23AE596BDB81EF67588160CC6FC0AE2A6F2D4490B9337A |
| lib/app/routes/app_router.dart | 0E0E9CB14B9C3D5B7EEFD726630B50C4847A11F71277A42FB72BD8068C9FCB06 |
| lib/features/placement_test/screens/survey_summary_screen.dart | 3F2BDEA25455C3E38A36769C74AE1D76943B905E557D8689C81FD953CB22156B |

## Actionable findings sent to Builder

### R1 — High: recorded deployed contract still rejects six answers

`SurveyService.responses` emits goal/level/target/skills/time/preferences, and `LearnerSetup._sync` sends these unchanged to complete_learner_onboarding (`lib/services/learner_setup.dart:481`). Restricting time to 5/10/15/30 fixes one incompatibility only. `supabase/migrations/20261212160000_learner_profile_integrity.sql:16` requires exactly goal/level/time/referral. The existing read-only Cloud ledger in `docs/phase3/ACCEPTANCE_REVIEW_20261215.md:7` records that migration, excluding the six-answer compatibility proposal `20261214160822_phase3_assessment_finalization.sql`. Therefore the recorded deployed validator rejects the current six-answer payload even with a supported duration.

Expected: report real save completion as BLOCKED on the separately authorized server-contract dependency. Preserve six answers; do not silently translate/drop them, mutate Cloud or apply the local proposal under this UI task. Fixture HTTP success does not establish current Cloud compatibility. This is an inherited integration dependency identified by source plus previously recorded Cloud evidence, not a fresh live probe or a regression attributed to this diff.

### R2 — Medium: restored invalid choices count as complete

New `SurveyService.restoreServerAnswers` (`lib/services/survey_service.dart:291`) accepts any nonempty string up to 160 characters. `OnboardingDraft.complete` (`:46`) counts six keys plus parseable time; `resumePath` (`:58`) checks presence and time only. Summary enables submission on this weak completeness condition (`lib/features/placement_test/screens/survey_summary_screen.dart:64`), while question UI separately validates supported options (`lib/features/onboarding/screens/survey_question_screen.dart:66`).

Static reproduction: restore all six keys with goal='Công việc', level='B1', target='IELTS 6.0', skills='Reading', time='15 phút/ngày', preferences='Flashcards'. The CEFR goal has an incompatible IELTS target, yet complete is true and resumePath is /survey-summary. Unsupported goal/level labels or unknown/duplicate multi-select entries likewise bypass repair. A strict six-answer server validator rejects such payloads; a weaker validator may save inconsistent answers. The presence-only draft rule predates this diff; new server restoration makes it directly reachable from unfinished server rows.

Requested: make completion/resume/submit agree on the existing six-question contract, including goal-specific target and multi-select validity. Preserve original/legacy values for recovery instead of discarding them silently. Add Builder-owned focused cases for incompatible target, unsupported restored label, malformed multi-select, repair/resume and retained data. No production fix by Reviewer.

Herdr prompt for R1/R2 was successfully submitted once to the verified studydeck-builder foreground agent. No ACK loop or dialog auto-approval.

## Contract and edge-case review coverage

| Area | Preliminary source observation / next verification |
|---|---|
| Six questions | Existing enum preserved; options remain self-report rather than assessment results. Final regression pending. |
| Minutes | Choices and draft parser now use 5/10/15/30; 60 remains preserved with explicit reselection warning for unfinished drafts. Completed server accounts retain their saved duration. R1 remains separate. |
| Summary edits | edit=true returns to summary even when changing goal invalidates target; missing rows remain editable and submit disabled. Actual routed/widget behavior not executed by Reviewer. |
| Returning completed account | New guest-claim condition excludes completed rows; ready redirects survey routes to Home. Pending account draft conflicts still require explicit resolution. Final race/route checks pending. |
| Ownership | Restoration writes the explicit userId slot; preexisting local draft wins. Refresh uses generation/user checks after asynchronous work. No cross-user exploit established by this review. |
| Cancellation/restart/errors | Existing persistence and pending-auth/pending-sync flows retained; preservation and retry require final tests. |
| Test evidence | Android harness imports fixture tests and explicitly avoids production main, real OAuth and Supabase writes. Any engine run must be described as fixture/device evidence, not live auth/save acceptance. |

## Checks and remaining gate

Actual Reviewer actions: local instruction/state/source/SQL/test reads; git status --short, git diff, git rev-parse HEAD; rg searches; SHA256 hashes; Herdr identity/get/visible read and one findings prompt. Sandbox startup failed; approved escalated local commands were used. No tests/analyze/build/device checks run; no PASS counts borrowed from Builder or earlier revisions.

Builder retains the expensive-check slot. Await stable READY_FOR_REVIEW marker and explicit slot agreement before final checks. Re-read mutable files and compare hashes before closing findings. Live OAuth, Cloud save, restart/session/device acceptance and owner approval remain unverified; no DONE claim.
