# Writing Task 2 private pilot: client and server contract

This branch wires a real route **only for a permitted private pilot**. Default builds do not enable it and there is no live Edge deployment. The existing Tutor chat and all OAuth/secret/shared permission settings are unchanged.

## Exact single-source QA scope (2026-12-29)

The only eligible pilot prompt is `task2_115` (text Task 2, minimum 250
words, no image). The owner-authorized original repository prompt and live
Supabase read-only projection were verified to match **122 UTF-8 bytes**,
SHA-256 `9d12a476ebe6a272953fb514384b15fa0335caa9ff635041c5e825cfdec47b9d`.
The existing publication has nine distinct ordered rows (0–8), ready
`reference_study` release metadata, and exactly one matching prompt. The raw
course/lesson statuses remain pending/reference, not expert-approved. Prior
owner approval covered the bounded catalog import, **not** transfer to a
model provider. This verification is not approval to activate or send.

The isolated client sends only prompt ID and SHA-256 to
`writing_availability`; no prompt text or essay. The server requires the
exact embedded QA identity, explicit matching `WRITING_RUBRIC_QA_PROMPT_SHA256`,
finite expiry and the same isolated release-row pin. It reads current
learner-RLS catalogue metadata and verifies the exact source text hash even
for availability. Other Task 2 prompts, changed text, wrong metadata, missing
pin, expired grant or revoked source all fail closed. The private reservation
RPC checks the same prompt ID and digest atomically with audience/consent/quota;
it cannot reserve another prompt. No parent or unrelated source status changes
are needed or authorized. The pending SQL remains outside migration paths.
Before any live request, obtain explicit dedicated QA/source-transfer/provider
approval and follow the operator checklist; a valid digest or compile flag
alone authorizes nothing.

## User flow and boundaries

Học tập → Luyện viết IELTS → Task 2 → draft at least 250 words (or prompt minimum) → optional **Chấm bài bằng AI** → explicit one-draft consent → four criterion estimate with exact evidence excerpts and optional corrections. Ordinary **Nộp bài** still opens the local review, including Task 1 and short draft. The text stays in the editor on failure/retry, and editing or signout invalidates the previous result. No file/attachment/OCR is sent. The result is only a formative estimate displayed within that writing session; it is not official IELTS and not stored as learner proficiency.

- The compile gate `ENABLE_WRITING_RUBRIC=true` plus HTTPS StudyDeck production host and live capability probe are required. Default false; the separate endpoint is `ai-writing-rubric-pilot`; no fallback to ordinary chat. The Android pilot is not wired in this revision: validate native endpoint origin and signed-in behavior before making it available in APK.
- The backend uses the existing configured Gemini key/model, but no provider call is performed during CI or packaging. Model scoring validity and actual availability are **unverified**. The server requires a short explicit expiry (<=24 h), authenticated account, allowlisted and enabled audience, current onboarding consent and per-request essay-sharing consent. Dedicated reservation checks duplicate ID and quota (global 6/day, per user 2/day, 1/min) atomically; no use of ordinary chat quota. It verifies an exact released, RLS-visible Task 2 catalog prompt; no official score, sample essay, unrelated histories, attachments, or account metadata sent to provider. JSON only; strict server + client validation, exact excerpts, matching request/prompt IDs, deterministic rounded mean. No logs or essay storage in the handler.
- `writing_rubric_reservation.sql.pending` is outside auto migration paths. Only an owner-approved scoped deployment may apply it, inspect exact effective ACL and rollback on mismatches. It creates new private tables, separate wrappers, RLS, default-off and empty audience. It does not alter existing schemas/tables/policies/shared privileges. Enrollment and date setting require approval; no impersonation.
- Package without deployment via `bash tool/package_writing_rubric_pilot.sh NEW_DIR`. The manifest records exact files for review. Before enabling, verify the actual existing Supabase deployment, provider data-handling terms and billing tier (Google's [model pricing](https://aistudio.google.com/docs/models/gemini-3.5-flash-lite#pricing) distinguishes product-improvement use on free vs paid plans; current key tier is unknown), and the model initially only with synthetic essays. No real learner essays/audio before approved data handling. Obtain independent human reference ratings and measure criterion agreement, MAE, grounding errors and calibration; also verify output format, failures, latency, quotas, and signed-in Web source/prompt access; no claim from mock scores. Retain rollback: disable SQL release, expire config, turn compile flag off/remove temporary endpoint. Do not call paid AI or activate via this PR. Progress/history integration should follow validated provider evidence and must identify AI practice estimates separately.

## Speaking and Task 1 are separate, not scored by a text rubric

The current Speaking practice collects native recording or chosen local audio, and displays session completion; Web is text-only here. The shadowing route has a legacy `evaluateShadowingAudio` call, but `AiGateway.supabaseChat()` rejects the operation before transport (no working live scoring). Neither text nor a timer measures pronunciation/fluency. Before a dedicated audio pilot: obtain explicit per-attempt upload consent, check real captured playable audio, bound bytes/duration and accepted MIME/codec on server, verify allowed prompt/source access, authenticate/account scope and separate quota; reject silent/unusable audio; use model/transcription capability verified on actual samples across supported devices. Text-only or transcription-only can assess limited language features but must not receive pronunciation/fluency or complete speaking score. Compare criterion ratings against human-rated consented/synthetic audios, log only aggregate accuracy/latency; provide actionable evidence, label practice scores, and keep review on no score. A later endpoint must have its own explicit release and test gate, not send audio to chat or Writing. Task 1 requires exact visual source, authoritative prompt and relevant criteria.

## What tests prove

Injected Deno tests cover default-off expiry, authenticated/audience paths, exact prompt, request consent, quota and replay denial, no provider before checks, strict evidence and score validation, revocation; PGlite uses isolated fixture to test exact pending SQL, denies access outside audience and preserves private requests. Flutter route tests at 320/390 validate consent/cancel, invalid/failed results, retry, draft preservation and stale-account denial using mocked transport. CI does not make any live provider calls or deploy SQL/functions; tests do not establish real grader quality.
