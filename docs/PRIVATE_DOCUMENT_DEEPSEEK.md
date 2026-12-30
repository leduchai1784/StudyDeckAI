# Private documents through DeepSeek — local preparation, 2026-12-30

Owner clarified that attachments should be read by DeepSeek, with a 5 MB
original-file app limit. This is a bounded attachment workflow; it does not
open a general ingestion/RAG/Agent phase or replace ordinary Gemini chat.

Status: IMPLEMENTED / LOCAL_VERIFIED; isolated function DEPLOYED and review APK
INSTALLED after owner authorization. Actual DeepSeek file processing remains
UNVERIFIED. Owner requested saving progress before the live request was made.
No real provider request was made; the approved one-file/one-question allowance
has not been consumed. See activation checkpoint below.

## Behavior prepared

- With `ENABLE_PRIVATE_DOCUMENT_DEEPSEEK=true` in the Flutter build, selecting
  TXT/DOCX (and the existing Web PDF input) retains the original bytes after
  filename/5 MB checks. It skips the local DOCX XML/paragraph/chunk parser.
- Sending asks for explicit consent to share that file and question with
  DeepSeek. Cancel keeps both draft and attachment. Ordinary conversation
  history is excluded. Responses are ephemeral and labeled as DeepSeek answers;
  no synthetic citations, scores, progress or persisted learning history.
- A separate `private-document-chat` Edge handler validates the current actor
  online through the existing project's Auth endpoint, rejects anonymous users,
  validates the original file size, and reuses atomic `reserve_ai_chat_request`
  admission for consent/quota/duplicate protection. Identity never comes from
  request-body user_id. No service-role key or new migration is required.
- Credentials stay server-side in the existing DeepSeek `API_TUTOR` secret.
  The server gate is also `ENABLE_PRIVATE_DOCUMENT_DEEPSEEK=true`; missing
  configuration fails closed. No existing secret value was inspected or changed.
- One admitted question uploads the file once and requests one answer from
  `deepseek-flash`. TXT uses `user_data`; DOCX/PDF use
  `rich_layout_recognition`. No local decompressed XML-size/paragraph limit is
  applied in this path. DeepSeek still enforces its own format/context limits.
- After an upload returns an ID, cleanup runs on success or failure. File IDs
  never reach the app. A one-hour expiry is included at upload time, covering
  disconnects/timeouts without an ID and failed deletion. Cleanup failures are
  reported honestly. No file or question logging is added.

This intentionally stateless first implementation uploads/parses again for
each question. Consent explains the possible per-page and token charges.
There is no silent retry, cross-account file cache or permanent provider file.
Figure detection is performed by DeepSeek and is not guaranteed to find every
image. See the current [File Parsing guide](https://api-docs.deepseek.com/guides/document_parsing/)
and [upload/expiry contract](https://api-docs.deepseek.com/api/create-file/).

Without the build flag, the previous local-only lookup remains in place.
Its resource guards are unchanged; typed complexity and specific TXT/unsupported
document messages now replace the misleading generic error where possible.

## Verification and review artifacts

- Red/green checks reproduced incorrect DOCX complexity reporting, missing
  consent UI and missing provider transport before implementation.
- Final focused Flutter tests: 34 PASS, 16 seconds. Includes old local document
  lookup, native channel boundaries, DOCX/PDF, raw 5 MB forwarding, consent,
  cancel/draft retention and owner-change isolation. New UI covers 320/390 dp,
  light/dark, 150% text with mocked transport; it is not a live provider run.
- Separate ordinary Tutor mode/retry regression: 18 PASS, 6 seconds. Existing
  mode grants, drafts, pending requests and history separation remain covered.
- Deno 2.6.3: 10 server tests PASS; fmt/lint/check PASS. Tests cover actor/quota
  order, exact 5 MB versus oversized input, invalid consent/schema, provider
  failure, cleanup failure, wrong/refused/truncated results and expiry fields.
- flutter analyze --no-pub: clean, 8.8 seconds. DeepSeek-mode debug APK build:
  PASS, 52.1 seconds. No package dependencies were added to the project.
- Native SAF successfully attached synthetic small TXT and DOCX in the earlier
  installed local build. A private local probe confirmed the supplied complex
  DOCX exceeds the legacy XML budget; the source remains unmodified/private.
  Native DeepSeek-mode admission and real OCR/layout quality remain unverified.
- At the local-preparation checkpoint, no Cloud migration, deployment, live
  provider call or provider account change had been made. Deployment/install
  follow-up is recorded below; no live provider request has yet run.

Ignored local artifacts:

- `scratch/document-read-investigation/studydeck-private-deepseek-review.apk`
  SHA256 `7e3a8e74117b1e9c969d2715e5908184cb404a9507ccb069326ad46aab3ff381`.
- `scratch/document-read-investigation/deepseek-edge-review/private-document-chat/`
  contains only handler.ts, index.ts and SHA256SUMS. Source handlers are tracked
  under `supabase/functions/private-document-chat/`.
- Private documents, extracted text, native XML/screenshots and logs remain
  under ignored scratch and are excluded from Git/assets.

## Original activation proposal

Owner approved this bounded proposal with “làm đi”; the following scope is
retained as the activation plan, with actual execution recorded separately:

1. Use only project StudyDeckAI / `sxrbxlsuuqidjrpgzxwb`. Verify the existing
   `API_TUTOR` secret name and existing quota RPC availability without displaying
   credentials. Missing configuration is a blocker, not authorization to rotate
   keys or modify the database.
2. Set only the new server flag and deploy only `private-document-chat` from the
   reviewed source bundle. Retain gateway JWT verification and the handler's
   online Auth check; do not disable either check to force a successful test.
   The usual CLI command is `supabase functions deploy private-document-chat
   --project-ref sxrbxlsuuqidjrpgzxwb` (one command on a single line).
   Do not deploy or alter ai-gateway/shared-catalog functions.
3. Install the reviewed APK with replacement install, preserving app data. Use
   the current account and the one owner-supplied DOCX. Verify attachment/consent
   then perform at most one upload/layout-parse and one short question, followed
   by cleanup. Suggested question: “Tài liệu này có những chủ điểm ngữ pháp nào?
   Tóm tắt ngắn gọn.” The server output cap is 1024 tokens. This consumes provider
   parsing/token charges and therefore needs explicit quota authorization.
4. Record statuses, timing, provider identity and cleanup result, not credentials
   or private document/answer content. If auth, quota, provider permissions or
   deployment compatibility fails, stop and report that exact blocker.

No phase or owner acceptance is implied by local preparation.

## Activation checkpoint — owner requested saving progress, 2026-12-30

Source: main `d3b8c257`. Only the previously reviewed new handler/index were
uploaded, using Supabase CLI 2.79.0 and `--use-api`; no prune or JWT-disable flag.
The newer CLI 3.8.0 has changed targeting flags, so the known project CLI version
was pinned for this operation.

- Read-only preflight: target project matches, existing `API_TUTOR` secret name
  present, new server flag absent, new function slug absent, five existing
  functions. Secret values were not printed or saved.
- Read-only database metadata confirmed `public.reserve_ai_chat_request(uuid)`
  exists and authenticated callers can execute it. Definition fingerprint at
  preflight: `6d7abca754ffabe310cbdae6e3ed6517`. No reservation was invoked;
  postflight database comparison has not run.
- Set only `ENABLE_PRIVATE_DOCUMENT_DEEPSEEK=true`. Existing secret fingerprints
  remained unchanged; this flag was the only added secret name.
- Deployed only `private-document-chat`: function ID
  `f0f49e0e-017b-41ba-ba95-b106299a34e5`, version 1, ACTIVE, `verify_jwt=true`.
  Its code still performs the additional online Auth check before quota/provider.
- The secret update also increased each existing function's version by one:
  public-examples 3→4, synthesis 34→35, action-selector 1→2, catalog-lookup 31→32,
  ordinary ai-gateway 39→40. Their captured IDs, names, status, JWT settings and
  created/updated timestamps remained unchanged. No existing function code was
  uploaded. A strict full-metadata equality check failed on these version-only
  changes; do not report all function metadata as unchanged or claim a before/
  after source hash comparison, which was not captured.
- Installed the hash-reviewed DeepSeek-mode APK using `adb install -r`: Success.
  Brought MainActivity forward: Status ok / WARM / 8882 ms. No data reset or
  logout was performed. No native screenshot/attachment/consent test of this
  newly installed mode has yet run.
- Work stopped for the owner's save request before unauthenticated/authenticated
  availability checks, actual file upload, chat request or cleanup verification.
  No DeepSeek parse/chat charge was initiated by this agent.

Resume within existing authorization: first verify gateway rejection without a
session and authenticated availability without contacting a provider; confirm
the quota definition still matches preflight. Then select the owner-provided
DOCX on Pixel 7, verify the new consent, and use at most the already approved one
upload/layout parse plus one short question and cleanup. Do not repeat a costly
request automatically after an uncertain timeout. Record the exact outcome and
limits. No further authorization is needed for this already approved scope.

Sanitized deployment snapshots/operator code are in ignored
`scratch/document-read-investigation/activation-before.json`,
`activation-after.json`, `activation-quota-before.json`, `activation_operator.py`.


## Resume verification — 2026-12-30

Owner requested continuation. Fresh bounded checks against the existing function:

- POST availability without a session: HTTP 401 / invalid_session.
- POST availability with the current, unexpired session for the intended project:
  HTTP 200 / output.available=true. No document or question was sent by these
  checks; the availability branch returns before quota/provider calls.
- Read-only SQL: quota definition fingerprint remains
  `6d7abca754ffabe310cbdae6e3ed6517`; authenticated EXECUTE remains true.
- Native Pixel 7: explicit Start reached Home with the retained account; opened
  AI Tutor and Android SAF, then the existing Drive document list. No logout,
  storage reset, redeployment, secret update or migration was performed.
- A first local availability probe selected a stale token belonging to the old
  project and returned 401. The probe was corrected to select only the exact
  current-project preference key; the current token is unexpired and succeeds.
  Tokens were read only in process memory and never printed or saved.

The Drive list contains two original grammar DOCX candidates (approximately
723 kB and 2.02 MB). The saved handoff does not identify which is the authorized
source. A filename clarification is pending before selecting/uploading either.
The one-file/one-question provider allowance remains UNUSED. Native DeepSeek
attachment/consent, real parsing/answer and cleanup remain UNVERIFIED.
