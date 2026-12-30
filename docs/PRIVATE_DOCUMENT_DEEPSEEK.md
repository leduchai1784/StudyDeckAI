# Private documents through DeepSeek — local preparation, 2026-12-30

Owner clarified that attachments should be read by DeepSeek, with a 5 MB
original-file app limit. This is a bounded attachment workflow; it does not
open a general ingestion/RAG/Agent phase or replace ordinary Gemini chat.

Status: IMPLEMENTED / LOCAL_VERIFIED; owner-approved partial-answer function v3
is DEPLOYED and the combined reviewed APK is INSTALLED. Session availability and
native file/draft Back/reopen are verified. No real provider question was sent by
the agent after rollout; successful partial answering and latency remain
UNVERIFIED. Historical diagnostic/candidate notes below are dated receipts.

## Behavior prepared

- With `ENABLE_PRIVATE_DOCUMENT_DEEPSEEK=true` in the Flutter build, selecting
  TXT/DOCX (and the existing Web PDF input) retains the original bytes after
  filename/5 MB checks. It skips the local DOCX XML/paragraph/chunk parser.
- Pressing Send directly authorizes sharing that file and question with
  DeepSeek; the composer names the destination. No second dialog appears.
  Pending submission prevents duplicates; errors keep draft and attachment.
  Ordinary conversation history is excluded. Responses are ephemeral and labeled as DeepSeek answers;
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


## Owner refinement: direct Send — 2026-12-30

Owner explicitly requested no second confirmation after pressing Send. Removed
only the extra document confirmation dialog and its transient state. The
attachment notice now says that Send shares the file/question with DeepSeek.
The existing service consent value is supplied by this explicit action; server
account consent, session/owner checks, quota and original 5 MB limit remain.
No automatic send on attachment selection, retry or startup was added.

Focused verification and installed-build results are recorded below. Real
provider processing remains unverified and the source-file clarification from
the earlier resume remains pending; this UI request does not pick a file or
consume the approved provider allowance.


### Actual follow-up evidence and pending deployment

- Owner reported file reading still failing. Read-only Cloud function request
  metadata shows a document-sized request (964,694 bytes) at 11:15:30 Asia/Saigon,
  HTTP 502 after 23,089 ms. This was a real invocation beyond the earlier availability
  probes; do not continue claiming no live invocation exists. The agent did not
  initiate/replay it. Provider charge and cleanup outcome cannot be recovered
  from the captured metadata.
- Deployed v1 uses the same `invalid_response` code for malformed upload metadata
  and invalid/refused/truncated answer results. Therefore the old logs do not
  establish the exact failed branch. The observed 502 is not evidence of a 5 MB
  rejection. Official Files API/parsing request structure was rechecked against
  https://api-docs.deepseek.com/guides/document_parsing/ and
  https://api-docs.deepseek.com/guides/files_api/ ; no schema mismatch established.
- Local-only diagnostic update replaces that generic code with
  `invalid_upload_response`, `invalid_answer_response`, `answer_truncated` and
  `answer_refused`. Existing validation/rejection/cleanup and 1024-token cap stay.
  Server failure logs contain only fixed event/code/status and cleanupPending;
  no filename, question, answer, file/user identifier or credential. No upload,
  chat retry, model substitution or provider-secret access is introduced.
- Final Flutter tests: 10 PASS in 2 s, including 320/390 dp light/dark at 150% text,
  direct single-send, pending duplicate protection, retained draft on error and
  late-answer isolation. Analyzer clean, 113.4 s. Test file formatted; source kept
  existing style to avoid unrelated whole-file reformatting.
- DeepSeek-enabled debug APK built in 45.8 s, replacement install Success; foreground
  launch Status ok / WARM / 7076 ms and Welcome observed. Account data/session retained.
  Native direct-send provider interaction is UNVERIFIED; widget coverage uses
  mocked transport. No provider replay performed.
- Server diagnostic red checks: 9 PASS / 2 FAIL before implementation; final typed
  Deno 2.6.3 run: 11 PASS / 0 FAIL, formatter/lint PASS. An intermediate test type error
  was fixed before final typed run. Local tests do not certify provider behavior.

Next concrete action: deploy only the reviewed diagnostic update to existing
`private-document-chat`, preserving JWT/auth/secrets/quota and every other
function. This is a new Cloud replacement action and needs separate owner
approval under root AGENTS.md. No automatic replay of the observed real request:
confirm a specific file/question and bounded provider allowance before a new
charged attempt. The previous unused-allowance notes above are historical;
actual live file answering and cleanup are currently BLOCKED/UNVERIFIED.


## Diagnostic rollout completed — 2026-12-30

Owner approved the prepared diagnostic-only deployment with “làm đi”. Uploaded
only index.ts and handler.ts from reviewed commit `7914cee0` through the Supabase
connector, targeting the existing project and function with verify_jwt=true.
No secret update, migration, app install or provider document request was made.

- Function ID remains `f0f49e0e-017b-41ba-ba95-b106299a34e5`; version 1→2,
  status ACTIVE, JWT verification true.
- Normalized SHA256: index.ts
  `452055e225bad40c6a715fe00fa4f88ff9ac3cd861564c91d32795c9d38da3ae`;
  handler.ts `fc03ae7d69bfdb77b3b1b799031ccd7fbffa896a835779966dde5fc5e19da4fb`.
  Both matched the reviewed Git source before deployment. Connector returned
  bundle SHA256 `3e6ab8a55bd9eb082b0a236ab78fde65d6a3b9bda0b10dea7d390a192f051404`.
- Fresh typed Deno 2.6.3 server tests: 11 PASS / 0 FAIL (926 ms).
- Before/after sanitized snapshots: all secret fingerprints equal; all captured
  metadata of the five other functions equal; total function count remains six.
- Read-only quota checks before/after: definition fingerprint
  `6d7abca754ffabe310cbdae6e3ed6517`, authenticated EXECUTE true.
- Post-deployment availability: without session HTTP 401 invalid_session;
  current valid intended-project session HTTP 200 / output.available=true.
  These probes do not reserve quota or call DeepSeek.
- No diagnostic failure was deliberately generated with a real document. Exact
  cause of the earlier 502 remains unknown. A subsequent explicit user send can
  now distinguish malformed upload/answer metadata, truncation and refusal in
  bounded server logs. No automatic retry or charged replay was initiated.

Ignored operator artifacts: diagnostic-before.json, diagnostic-after.json and
bounded preflight/postflight scripts under scratch/document-read-investigation/.
No credentials, session values, private files or answers are included in Git.
No phase acceptance or full live file-answering acceptance is implied.


## Confirmed root cause and local fix — 2026-12-30

Owner reported the requested retry had already been sent. Read-only logs for
11:22–11:28 Asia/Saigon show v2 document request 964,687 bytes at 11:26:15,
HTTP 502 after 23,803 ms. The bounded server event is exactly:
`private_document_failure / answer_truncated / status502 / cleanupPending=false`.
Thus this invocation passed the upload-response stage and reached the completion
length limit. The 1024-token output cap caused a truncated completion, and the
handler deliberately rejected that finish reason. This explains the displayed
failure; the original file-size/local-parser gate is not the failing branch.
The cleanup response was checked successfully for this invocation. Private
answer text was neither logged nor retained, so the earlier answer cannot be
recovered from these logs. The agent made no provider request or automatic retry.

Small bounded repair prepared locally:

- A new client sends `accept_partial:true`. Only this exact boolean opt-in permits
  a nonempty length-limited answer with `truncated:true` in the response.
- Flutter displays that received text with “Câu trả lời chưa đầy đủ do đạt giới
  hạn độ dài.” The flag is typed/validated; no continuation is fabricated.
- Clients without the opt-in still receive the previous truncation error, so an
  older UI cannot silently show a partial answer as complete. The matching APK
  must be installed only after the new server contract is deployed.
- The original 1024-token cap, quota, identity/consent, 5 MB checks and cleanup stay.
  Refused, empty, oversized or wrong-provider answers remain rejected. No provider
  retry, second completion or quota increase is added.
- Tests first reproduced old behavior: server 11 PASS / 2 FAIL, Flutter lacked the
  required reply flag and the incomplete label. Final checks are recorded below.

This is a local repair within the existing attachment scope, not phase expansion.
A new replacement of private-document-chat needs owner action-specific deployment
approval under AGENTS.md; approval for diagnostic v2 did not authorize this
behavior change. Until rollout, the installed/deployed behavior remains v2.


Local verification: final focused Flutter 13 PASS / 0 FAIL (6 s), including the
partial label, single-send, failure draft retention, account isolation, legacy
unflagged replies and malformed flag rejection. Typed Deno 2.6.3 server 13 PASS /
0 FAIL (666 ms), formatter/lint PASS; opted-in partial responses preserve the
1024-token cap and cleanup, while legacy clients/refusals/empty/wrong-model
responses retain rejection. Analyzer clean (70.1 s). No paid/live request was
made by the agent, and logs contain only the previously bounded metadata.

DeepSeek-enabled debug APK build PASS (39.0 s). Reviewed candidate is ignored
`scratch/document-read-investigation/studydeck-private-partial-review.apk`,
SHA256 `7d42c1ee7bc188f9353ae4425af12c34606945c9ce1d674e3ba8b14e7d48cb9c`. It is NOT installed; Cloud remains v2.
Pending owner action: deploy only reviewed private-document-chat repair with JWT
verification retained, then install this exact APK preserving app data. This
approval does not need to include a paid replay; the agent will not auto-send.


### Subsequent TTS repair compatibility note — 2026-12-30

The TTS task restored exact LF audio JSON packaging and installed its APK.
Partial-answer request opt-in now additionally requires build flag
`ENABLE_PRIVATE_DOCUMENT_PARTIAL_REPLIES=true`; default false preserves the
current deployed v2 request shape. The TTS APK has DeepSeek mode enabled but
partial replies disabled. No document Cloud update/provider replay occurred.
The prior partial review APK is superseded by the audio fix and must be rebuilt
with both flags true after separately approved handler rollout. Do not install
that older candidate and reintroduce broken audio packaging.
[Audio evidence and installed build](TTS_PLAYBACK_AUDIT.md).


### Navigation/preparation follow-up — 2026-12-30

The new client session keeps the selected file and active question while leaving
and returning to chat in the same process. Preparing large base64/JSON now uses
an Android worker isolate, with identity rechecked before transmission. Each
explicit question still uploads/parses once; navigation never retries it.
[Checks, candidate and limits](TUTOR_BACKGROUND_REQUESTS.md).

Cloud remains diagnostic v2. The combined candidate requires the already
reviewed partial-answer handler and both build flags true. The candidate from
the navigation report supersedes older partial APKs. No live provider request
or new deployment has been performed, and successful real answering after the
truncation repair remains unverified.


### Combined repair activated with owner approval — 2026-12-30

Owner “go” authorized deploying the reviewed partial-answer handler and installing
the exact combined background-request APK. Function v3 is ACTIVE with JWT on;
APK a7adaebfec8e694426173b150acd998fdcf3897a4abaad63115d4b98ac477741 is installed
with both document flags enabled and corrected audio packaging retained.
Quota definition/EXECUTE, secret fingerprints and other-five-function captured
metadata are unchanged; availability401/200 verified. Native synthetic-file and
unsent draft restoration after Back/reopen passed and test state was cleared.
No provider replay was performed; real file answering after the fix remains
unverified. [Exact rollout receipt and limits](TUTOR_BACKGROUND_REQUESTS.md).


## Owner pause before real-provider send — 2026-12-30

Owner explicitly authorized one real test of the previously used723kB grammar
DOCX, one short question and cleanup. The agent selected that file through the
existing Drive/Android SAF source and typed a short draft. The native keyboard's
Vietnamese composition/autocorrection altered some English wording; inspect and
correct the draft before any future send rather than assuming its text matches
the intended question.

Owner then requested saving progress. Send was NOT pressed. No DeepSeek upload,
parse, chat or cleanup operation was initiated by the agent in this test. The
new one-file/one-question authorization remains UNUSED and persists; work is
PAUSED until the owner explicitly continues. No automatic send/retry is allowed
from restoring this checkpoint. Earlier owner-initiated requests are separate
historical evidence; post-v3 real answering/latency remain UNVERIFIED.

Current app remains open with selected file/draft in account-scoped process
memory only. Closing/restarting or account change can discard that state; the
private file/answer/draft is not written into Git, assets or a durable job queue.
Installed reviewed APK and deployed v3 stay as recorded in the rollout receipt.
No code edit, deployment, migration, installation or credential change in this
paused test preparation. Native XML evidence remains in ignored scratch.

On explicit resumption: read this receipt/current state and coordination first;
inspect the live app/account/file/draft without sending, correct IME-altered
wording, then at most one authorized Send. Verify offscreen continuation/result
and cleanup if the run returns; do not replay after an uncertain timeout.


## Resumed real document test — 2026-12-30

Owner explicitly continued the paused task. Reused the installed combined APK,
retained account and previously selected approximately 723 kB DOCX. Corrected
the IME-altered draft using native Select all; verified the final short question
before tapping Send exactly ONCE at 12:30:35 Asia/Saigon (05:30:35 UTC).
The one-file/one-question allowance is now CONSUMED. No replay, second question,
new deployment, migration, installation, key or quota change occurred.

Native evidence on emulator-5554 / Pixel 7:

- Loading observed after Send; header Back reached AI center while pending.
- Reopening around 29 seconds still showed loading, with attachment/question
  retained. Left again while pending; reopening by 12:31:45 showed one document
  reply, three numbered items, 349 characters including its provider label.
  Completion occurred between the pending observation and the approximately
  70-second result observation; exact provider latency was not measured.
- A second Back/reopen retained the exact same reply with no loading, additional
  Send or duplicate document exchange. No incomplete-answer label was displayed.
- No pending-cleanup/one-hour-expiry notice appeared. The typed successful reply
  requires a boolean cleanupPending; current UI displays that notice when true.
  Thus the received client state indicates cleanupPending=false (handler checked
  the deletion response). Provider file inventory was not independently queried;
  do not equate this with an independent deletion audit.

The real upload/parse/answer path and navigation/result restoration are
DEVICE_VERIFIED for this one invocation. Response structure was checked; factual
faithfulness against the original document was not independently evaluated.
Live truncated-response handling, exact latency, account switching, process
death recovery, other files and other devices remain UNVERIFIED. No general
phase completion or owner acceptance is inferred. No source changes or suite
reruns were needed for this verification/documentation batch.

Native XML, single-send marker and sanitized result metadata remain ignored in
scratch/document-read-investigation/. Private document, reply, account/session
data and captures are excluded from Git. Existing CSV deletion and untracked
SRT are preserved and excluded from the checkpoint.
