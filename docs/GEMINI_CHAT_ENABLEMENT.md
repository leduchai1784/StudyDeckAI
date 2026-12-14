# Gemini chat enabled — 2026-12-14

Owner explicitly requested chat, then separately approved `20261214032212_ai_chat_quota.sql` and the proposed trial limits. This is bounded chat enablement, not acceptance of a main roadmap phase or implementation of other AI features.

## Result and changes

- Reused `ai-gateway`, now ACTIVE version 4, with `index.ts` and `handler.ts`. Online Auth validation rejects invalid/anonymous sessions. Provider credentials remain in Edge Secrets; no privileged Supabase client is used.
- Real authenticated Gemini generation with `gemini-3.5-flash-lite` returned HTTP 200 and **Hello, and welcome to your English learning session today!** Initial `gemini-2.5-flash` generation returned 404 despite being listed in the model catalog; that attempt was not successful and was not refunded/retried automatically.
- `AiGateway.supabaseChat()` uses the authenticated Supabase SDK, random request UUID, bounded history, safe errors and 30-second timeout. Default `GeminiAiTutorService()` now uses it. The transport rejects non-chat operations: assessments, OCR, transcription, shadowing and other AI business operations remain unavailable.
- Existing owner-scoped history, cancellation, successful-output validation and late-reply checks are retained. Chat entry/input is enabled. Built and installed updated debug APK without clearing app data/session; AI center and AI Tutor composer opened successfully.

## Approved quota migration

Applied only `supabase/migrations/20261214032212_ai_chat_quota.sql`. It adds a private metadata table with RLS and no direct client table privileges, a bounded private SECURITY DEFINER function, and an authenticated-only public SECURITY INVOKER RPC. No existing tables, policies or data were altered.

RPC derives identity from `auth.uid()` and checks current terms/privacy/age consent plus completed onboarding. A transaction advisory lock makes reservation, duplicate detection and quota checks atomic across function isolates. Limits: **3 attempts per rolling minute/user, 10 per UTC day/user, 20 per UTC day/project**. Duplicate user/request UUID returns 409. Attempts are reserved before dispatch; provider failure/timeout consumes an attempt. No automatic retry. Only user UUID/request UUID/time are stored, not messages, keys or tokens. Read-only post-check: two reservations, quota table RLS enabled. No cleanup/deletion/refund mutation was performed.

These are durable request caps, not a measured currency budget. Additional server bounds: 2000 characters per message, 8 history entries/8000 combined input characters, 32 KiB request, 512 output tokens, 64 KiB provider response and a 25-second deadline including streamed-body cancellation. The connectivity-only metadata operation retains its separate per-isolate limiter and does not generate content.

## Actual checks and limits

- Disposable local PostgreSQL quota/consent/duplicate/access checks: **13 PASS**. Cloud concurrent-session behavior was not load-tested.
- Deno auth/quota/input/provider-error/response checks: **10 PASS** with mocked HTTP, explicitly local verification.
- Flutter AI security and failed-request UI regressions: **31 PASS**. UI regression now pumps the input-listener rebuild before Send; a chat-only transport test confirms assessments stay unavailable.
- Real Cloud generation: HTTP 200 and actual text above. Earlier connection check verified missing/invalid sessions return HTTP 401; this is not a full new live hostile-token matrix.
- Debug APK build/install/start and enabled composer: PASS. Completed Flutter UI send/reply exchange remains **UNVERIFIED**; the real generation evidence is authenticated HTTP using the existing owner session, with credentials held in memory only. Do not infer device chat acceptance merely from opening the composer.
- Analyze: two inherited `curly_braces_in_flow_control_structures` info diagnostics in `ai_tutor_chat_screen.dart:58` and `:66`; no reported errors. The new gateway lint was fixed.

Owner can test **AI → enter a question → Send**. Earlier connection-only reports are historical and superseded for chat availability. No Git commit/push, reset, existing-data deletion or existing-RLS change occurred. Main phase/task acceptance is unchanged.

References: [Gemini generateContent](https://ai.google.dev/api/generate-content), [Supabase auth](https://supabase.com/docs/guides/functions/auth), [secrets](https://supabase.com/docs/guides/functions/secrets).
