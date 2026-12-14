# Gemini connection check — 2026-12-14

Owner narrowed the initial broader audit/migration request to checking the Supabase key and trying the connection in the app. This report records that bounded outcome, not acceptance of all AI features.

## Actual result

- Supabase MCP OAuth completed; function-list permission verified for project `sxrbxlsuuqidjrpgzxwb`. Initial list was empty. Deployed one `ai-gateway` function, ACTIVE version 1; no pre-existing function was replaced.
- Authenticated HTTP invocation returned HTTP 200 with `connected: true` and `provider_http_status: 200`. Edge Function reads `Deno.env.get("GEMINI_API_KEY")` and performs a real Gemini `GET /v1beta/models?pageSize=1`. This verifies key/API access, **not generateContent, model quota or chat output**.
- Built and installed the debug APK with `adb install -r`, retaining the signed-in account/data. Opened AI tab and tapped **Kiểm tra kết nối Gemini**. The actual emulator screenshot showed **Kết nối Gemini thành công.** This is DEVICE_VERIFIED for this narrow check on the emulator only; screenshot retained privately in ignored scratch.
- Live missing-session and invalid-session requests both returned HTTP 401. Tokens were read from the owner's existing emulator session into memory only; no key/token value was printed or persisted by the probe.

## Changes and limits

`supabase/functions/ai-gateway/index.ts` accepts only the connectivity operation, rejects unsupported input, validates the bearer online with Supabase Auth `/user`, and rejects anonymous users. Platform `verify_jwt` is false because the handler performs its own online user verification before reading the provider key. No service-role credential or database query is used. Errors return fixed codes and numeric provider status only, without raw provider bodies or exception details. Timeout is 10 seconds; request body limit 512 bytes.

Rate limiting is **two requests per user per minute per running isolate**, with a bounded 1000-entry map. It resets on isolate restart and is not distributed or durable. No production budget/idempotency certification is claimed. The endpoint does metadata reads only; enabling paid generation still requires accepted shared quota/budget protection. Streamed-body reads are byte-bounded but do not have a separate read deadline beyond platform request limits.

`lib/features/ai_tutor/services/ai_gateway.dart` adds a separate authenticated SDK connectivity probe with 20-second timeout, session-scope validation and safe error mapping. `ai_center_overview.dart` adds the button, pending state, duplicate-click prevention and actual-result message. Learning/assessment transport remains `AiGateway.disabled()`; no chat, feedback, Writing/Speaking evaluation, transcription, OCR, shadowing or Reading/Listening diagnosis is enabled by this check.

Audit found those existing operations already routed through the same disabled `GeminiAiTutorService` gateway, with an empty legacy `lib/services/ai_tutor_service.dart`. No direct client provider key/fallback/transport was found; none was removed again. Python `backend/gateway.py` remains the existing diagnostic-only server and does not read Supabase Edge Secrets. Cloud `ai-gateway` is the only new function.

No migration, database write, RLS change, learner-data transmission to Gemini, reset, Git commit/push or phase advance occurred. The temporary empty migration draft was removed before application. The original ten-item request is not reported fully complete: AI business migration/generation and durable quotas remain outside this narrowed connection check.

## Verification actually run

- Deno 2.6.3 type check of deployed TypeScript: PASS.
- Flutter debug APK build: PASS; install/start: PASS; real emulator button result visually verified.
- `flutter analyze --no-pub`: two pre-existing info diagnostics in `ai_tutor_chat_screen.dart:58` and `:66` (`curly_braces_in_flow_control_structures`); no reported errors. No unrelated lint edits made.
- Before the new probe changes: existing AI security suite 29 PASS, Python gateway suite 61 PASS and source secret scan zero findings. These are baseline checks, not tests of the new Edge Function. The post-change live results above are the evidence for that function.

References consulted: [Supabase authentication](https://supabase.com/docs/guides/functions/auth), [Secrets](https://supabase.com/docs/guides/functions/secrets), [rate limiting](https://supabase.com/docs/guides/functions/examples/rate-limiting). No provider-generation success is inferred from a model-list request.
