# Tutor requests while navigating — 2026-12-30

Owner requested faster file handling and continued question processing after
leaving the chat screen, then reiterated that file answering still failed.
Bounded client changes are IMPLEMENTED / LOCAL_VERIFIED. Owner-approved function
v3 and reviewed APK are now deployed/installed. Availability is verified; native
file/draft route retention is DEVICE_VERIFIED. Real post-repair provider answering
and latency remain UNVERIFIED. Earlier candidate/approval notes are historical.

## Confirmed behavior and repair

Previously chat-screen dispose called cancelCurrentRequest for ordinary chat;
file replies were discarded by mounted/source-epoch checks after route exit.
The new TutorRequestSession owns one active request or file selection in process
memory, scoped to the current authenticated account and generation. Views detach
on Back and reattach when reopened. Requests are not resent on reattachment.

- Ordinary questions can complete and save through the existing guarded history
  service while hidden. Pending status and replies are restored on return.
- Original file bytes, document draft, pending task and bounded completed replies
  remain in process memory. Returning to the same screen does not reread a Drive
  file or upload it again automatically. Failed questions retain file and draft.
- Explicit ordinary Stop/mode change still retires that job. Logout/account
  change clears private state and rejects late results, including A→B→A.
- Reopening a completed ordinary chat rereads persisted history; it cannot revive
  a thread deleted from another screen. History corruption and explicit-clear
  recovery retain their existing guards. Document results never enter ordinary
  history or disk storage.
- Existing process memory is bounded to one attached original file (5 MB max),
  one active operation and up to 30 document replies. Existing code still bounds
  reply text. This is in-app navigation support, not an Android foreground
  service or durable job queue. Force-close/restart/OS process death loses private
  document state; OS suspension/network loss can interrupt completion.

## File preparation and actual speed limits

For files at least 128 KiB, base64 and JSON request preparation run via compute
outside Android's UI isolate. The request is sent as application/json through
the existing Functions client. The account lease is rechecked after serialization
and before transmission. Small files retain a direct path; Web compute does not
create a native worker isolate and has no claimed native responsiveness gain.

Android SAF already reads content on a worker; it was not rewritten. Large-file
serialization tests verify exact 5 MB bytes, correct legacy/partial request shape
and event-loop progress during preparation. The current pinned Functions client
already isolates JSON encoding of object bodies, while base64 construction had
previously run before that boundary on the UI isolate.

This improves preparation responsiveness and avoids reselect/reload after route
changes. It does not establish a shorter DeepSeek parse time. The observed
provider path took about 23 s in prior real calls; no new paid call/latency benchmark
was made. Each explicit document question still uploads/parses once and cleans
up; no remote file cache, automatic retry or extra provider request was added.

## Outstanding file-answering rollout

The installed TTS APK and Cloud diagnostic v2 still reject truncated responses.
The previously identified cause is answer_truncated at the 1024-token cap, with
cleanup confirmed for that invocation. The reviewed handler repair accepts
nonempty partial answers only for an opted-in client, and the UI marks them
incomplete. Token cap/quota, identity/consent, original 5 MB limit and cleanup stay.

This batch prepares a matching APK with both
ENABLE_PRIVATE_DOCUMENT_DEEPSEEK=true and
ENABLE_PRIVATE_DOCUMENT_PARTIAL_REPLIES=true, including the repaired LF audio
assets. Do not install it before the compatible handler rollout. The Cloud
replacement still requires separate owner approval under AGENTS.md; no approval
was inferred from the file-failure report. No deployment/provider request has
been performed in this batch.

## Verification record

New tests cover route pop/reopen both while pending and after hidden completion,
file selection finishing offscreen, hidden errors, duplicate suppression, account
switch and externally cleared ordinary history. Existing layout, materials,
retry, stop, corruption, owner and private-file regressions remain assertions.

An initial combined run had 91 PASS / 5 FAIL because an older layout fixture reset
SharedPreferences but reused the same account across tests without teardown;
the new process session correctly survived. The failing case passed alone.
Added explicit logout in that fixture's teardown, with assertions unchanged.
Subsequent runs verify the isolated fixtures. The history-cache privacy guard
was separately added and checked before final rerun.

No native/live background-provider acceptance is claimed from mocked tests.


Final local checks: seven-file Flutter regression 97 PASS / 0 FAIL (18 s);
Deno handler 13 PASS / 0 FAIL (885 ms); analyzer no issues (28.4 s). Formatter ran
on new files and changed service/tests; the large existing screen keeps its
surrounding style. Diff and secret scan results are recorded at checkpoint.
An earlier successful build took28.3s; the reviewed final artifact below includes
a subsequent whitespace-only clear-history indentation correction.

Final candidate build PASS (24.7 s), not installed. Ignored artifact:
`scratch/document-read-investigation/studydeck-private-background-review.apk`,
SHA256 `a7adaebfec8e694426173b150acd998fdcf3897a4abaad63115d4b98ac477741`. Both document flags are true; all24 packaged audio
JSON files match reviewed Git bytes. Existing installed TTS APK stays intact.

Required next owner decision: deploy only the reviewed partial-answer handler
to the existing private-document-chat with JWT on, then install this exact APK
preserving app data. No migration, secret/quota/token-cap change or automatic
paid retry is included. This new Cloud replacement requires explicit approval
under AGENTS.md; earlier diagnostic-only approval remains historical.


## Owner-approved rollout completed — 2026-12-30

Owner replied “go” to the concrete function replacement and matching APK install.
Only index.ts and handler.ts from reviewed commit `a4ca6b72` were deployed to the
existing private-document-chat on project sxrbxlsuuqidjrpgzxwb, verify_jwt=true.
No migration, secret update, token/quota increase or provider request was made.

- Function ID unchanged: f0f49e0e-017b-41ba-ba95-b106299a34e5; v2→v3 ACTIVE.
- Normalized source SHA256: index.ts
  452055e225bad40c6a715fe00fa4f88ff9ac3cd861564c91d32795c9d38da3ae;
  handler.ts 8468faa6aaa37daad3b57ce18440cfc5be223c96ff4cf1231694a645f95ec01d.
  Both matched the reviewed Git source before upload. Connector bundle SHA256:
  8176419c20ea92ceffc0e184a86a7edc6fd0b4f22dd2eb254d64c9ac474af730.
- Fresh typed Deno server tests: 13 PASS / 0 FAIL (866 ms).
- Pre/post snapshots: all secret fingerprints equal; all captured metadata for
  the other five functions equal; total function count remains six.
- Read-only quota definition fingerprint before/after:
  6d7abca754ffabe310cbdae6e3ed6517; authenticated EXECUTE remains true.
- Availability without session:401 invalid_session; current intended-project
  session: 200 / output.available=true. Neither path contacts DeepSeek/reserves
  quota. Session values were used in memory only, not printed/saved.
- Exact approved APK hash rechecked before replacement install:
  a7adaebfec8e694426173b150acd998fdcf3897a4abaad63115d4b98ac477741.
  adb install -r returned Success; COLD foreground launch Status ok / 7024 ms.
  Welcome→explicit Start→Home→AI Tutor reached using the retained account.
- Native Android SAF selected the existing synthetic 79 B TXT fixture, attached
  it and entered an unsent test draft. Header Back returned to AI center;
  reopening chat restored both filename and exact draft. Then removed the test
  attachment and verified both test filename/draft absent. No Send, history
  deletion, logout, storage clear or deliberately generated learner answer.
- The native check covers file/draft restoration. Offscreen request completion,
  failures, duplicates and owner isolation are locally verified with controlled
  transports; no real provider question was sent by the agent in this rollout.
  Successful real partial-answer handling and provider latency remain unverified.

Sanitized snapshots/scripts and native captures are ignored under
scratch/document-read-investigation/background-rollout-* and rollout-native-*.
No private files, session tokens, answer text or backups are included in Git.
No phase DONE/owner acceptance is inferred from deployment.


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
