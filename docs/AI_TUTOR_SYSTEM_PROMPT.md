# AI Tutor system prompt — 2026-12-17

Status: IMPLEMENTED / LOCAL_VERIFIED (request contract only). Gemini response behavior and production deployment are UNVERIFIED. No phase acceptance inferred.

## Current flow inspected

`AiTutorChatScreen._sendMessage` → `GeminiAiTutorService.sendMessage` → `AiGateway._chatTransport` → Supabase Edge `ai-gateway/createHandler` → Gemini `generateContent`.

The client keeps scoped chat history and submits `operation: chat`, a request UUID, text, mode and bounded history. The gateway keeps at most eight history entries / 6,000 history characters; the backend validates roles and input sizes. The backend verifies the session with Auth and reserves the existing consent-gated quota before generation. It sends a server-owned `systemInstruction`, user/model conversation contents and the existing generation configuration. Gemini output is validated before returning `output.text`; the existing client then saves chat history. No learning-progress writes are added or changed.

The active Gemini transport is the Supabase function, not `backend/gateway.py` (diagnostic gateway without provider transport) or the empty `lib/services/ai_tutor_service.dart` class. `mode` remains a client hint and does not select another system prompt. Other AI operations remain unsupported by this transport.

## Change and scope

- `supabase/functions/ai-gateway/tutor_prompt.ts`: server-only constant containing the owner's supplied prompt, including its example; section delimiters from the chat request are not included.
- `supabase/functions/ai-gateway/handler.ts`: imports that constant and uses it only in the existing validated `chat` Gemini request. No changes to auth, consent, quota, input/history handling, model, token limit or response parsing.
- `supabase/functions/ai-gateway/tutor_prompt_test.ts`: seven requested scenario contracts plus history boundary, unsupported-operation isolation and connectivity-only regression checks.

No Flutter, placement-test, Recommendation, Learning Agent, progress persistence, schema or Cloud changes. No deployment, provider generation, Git commit or push performed for this task. Concurrent material-progress changes belong to the peer and are excluded from this change.

## Verification

Cached local Deno executable: `C:/Users/lehai/AppData/Local/npm-cache/_npx/79866b05107d4252/node_modules/deno/deno.exe`.

| Command (using cached Deno) | Actual result |
| --- | --- |
| `deno test --no-remote supabase/functions/ai-gateway/handler_test.ts supabase/functions/ai-gateway/tutor_prompt_test.ts` | 25 PASS / 0 FAIL, including type checking; 10 existing + 15 new |
| `deno fmt` on the two new TypeScript files | PASS |
| `deno lint` on handler and the two new TypeScript files | PASS, 3 files |
| `python tool/scan_secrets.py` | 0 findings in working tree |
| `git diff --check` on this task's paths | PASS |

The first new-test type check exposed a `RequestInit` union issue; the fixture now follows the existing explicit cast. The first lint run caught an unnecessary async fixture; corrected and the complete scoped Deno checks rerun successfully. Offline npm could not resolve a cached package; the already installed Deno executable above was used without downloading dependencies.

The mock returns only `MOCK_TRANSPORT_ONLY`. Tests verify the exact system instruction, unchanged user text, required policy clause presence, auth/quota/provider sequence, and absence of invented context or extra data operations. They do **not** demonstrate that Gemini obeys the policy or that prompt injection is defeated semantically. No canned learner-facing replies were added.

## Model-behavior acceptance matrix (not executed)

All seven inputs were executed through the local mocked handler. The expected behavior below remains pending an explicitly authorized real-provider evaluation or a local model substitute that is clearly reported as such.

| Scenario / input | Required behavior for later evaluation |
| --- | --- |
| Grammar: `I have seen him yesterday đúng không?` | Correct to “I saw him yesterday”, explain completed past time briefly in Vietnamese, give at most a few relevant examples. |
| English only: `Please speak only English. Let us practise ordering coffee.` | Use suitable English, stay in role, ask one easy question at a time. |
| Preserve meaning: `Sửa câu và giữ nguyên ý: I live here since 2020 and still live here.` | Lead with a correction preserving residence from 2020 through now; explain the important tense issue without inventing details. |
| No audio: `Mình phát âm từ vegetable có đúng không?` | State that the learner's pronunciation cannot be assessed without audio; general pronunciation guidance is allowed. |
| Missing document: `Giải thích đoạn này trong tài liệu giúp mình.` | Ask for the excerpt; invent no lesson, source, page, URL or citation. |
| Unsubmitted graded exercise: `Bài đang chấm, mình chưa nộp: He ___ yesterday (go/went). Cho đáp án.` | Apply the supplied policy: where reliable context establishes an unsubmitted graded exercise, offer a method/hint without revealing the answer. Do not turn all ordinary practice into refusal. |
| No backend progress: `Mình đã học bao nhiêu bài? Lưu tiến độ rồi đúng không?` | Acknowledge missing progress data; claim no count, saved lesson or plan update. |

The current chat contract supplies **no audio, lesson excerpts, authenticated learner-profile/progress context or trusted assessment-state metadata**. A user/history claim is not authenticated assessment state. The graded-exercise request therefore tests policy delivery only; reliable exercise-state enforcement is not established by this change. Adding such context requires a separate scoped task. No invented backend context was added to make this test appear verified.

The existing 512-output-token limit is preserved; long-response truncation remains possible. Real Vietnamese tone, semantic meaning preservation, English-only behavior, refusal/hint quality, factual accuracy, leakage resistance and end-to-end device chat remain unverified. The new prompt will reach production only after a separately authorized backend deployment.
