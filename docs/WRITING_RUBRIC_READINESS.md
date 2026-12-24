# Writing rubric readiness (Task 2, isolated mock contract)

Historical adapter-only readiness note. See [private pilot integration](WRITING_RUBRIC_PILOT.md) for the new separate gated route and remaining live-validation prerequisites; default builds still do not score essays.

## Why not enable AI scoring yet?

- `supabase/functions/ai-gateway/handler.ts` accepts `chat` (plus metadata-only connectivity). The Dart `AiGateway.supabaseChat()` accepts `chat` / `rag_chat` only. The dormant `evaluateWriting` call operates on a disabled action. Sending essays as ordinary chat prompts would not be a validated scoring route.
- The existing Writing screen deliberately keeps AI unavailable. Submitting an essay opens local review, preserves the account-scoped draft, and says explicitly that no AI assessment exists. No change to routes or flags is made here.
- Task 1 charts/maps/process diagrams need the actual authoritative visual and relevant descriptors, not just question text. The isolated adapter only accepts Task 2 text of at least 250 words (and the prompt's own minimum). This conservative v1 avoids pretending to grade a fragment or missing image.

## Adapter contract

`WritingRubricAdapter` default constructor uses a disabled gateway and cannot send a real essay. `forTesting` injects a test transport only; production screens do not instantiate it. The operation is `writing_rubric_v1` with rubric version `studydeck-writing-task2-v1`. Input:

- random request ID; exact prompt ID; rubric version; task type (`task2`);
- prompt text and the learner's own essay text (no model essay, answer key, arbitrary attachment or unrelated history);
- word count computed from the submitted draft.

Expected mock response: wrapper `output` is a strict object containing matching `request_id`, `prompt_id`, `rubric_version`, `task_type`, `assessment_kind: practice_estimate`, exactly four unique criterion rows, `line_corrections` (0–8), and `general_feedback`.

Criterion rows must include `id` (`task_response`, `coherence`, `lexical`, `grammar`), numeric half-step score from 1–9, an exact excerpt of the learner's text, and nonempty limited feedback. Corrections must quote original learner text, suggest a different bounded string and provide an explanation; duplicate originals or invented excerpts reject the entire response. Any missing or extra response field is rejected. The practice estimate is the equal-weight mean of the validated four numbers rounded to the nearest half step, not a second independent provider number. It is a formative estimate, **not a certified IELTS band**. Matching excerpts are necessary evidence of source use, not a guarantee of rubric correctness.

Account lease checks invalidate late responses even if the same account logs in again. A duplicate in-flight request is rejected. Provider failure/rate limit/timeout gives no score; retry leaves the draft untouched. The adapter does not persist feedback, attach it to progress, or generate any score locally when a response is invalid.

## Required before live use

1. Implement a dedicated authenticated server endpoint with account consent, quotas, request-ID dedup/replay protection, prompt catalog eligibility, body and response limits, exact rubric/model/version identifiers, and structured evidence validation server-side. Do not repurpose ordinary Tutor chat or ship keys to the app.
2. Validate the model's scores and comments against a held-out, consented or synthetic rubric test suite with human reference judgments; report agreement/MAE and evidence errors separately from latency. A mocked response returning numbers proves transport validation only, not grader quality.
3. Add Task 2 UI explicit practice-estimate label, draft-retention/failure paths, exact current draft + prompt + lease checks, and optional score receipt only once real results are valid. Task 1 and IELTS Speaking require separate evidence contracts.
4. Run private test-account end-to-end with actual provider and approved prompt; verify model/consent/latency, stale response and Google account switch, then deploy only when approved. No new Supabase project, provider key, OAuth setting or permission change is performed by this branch.
