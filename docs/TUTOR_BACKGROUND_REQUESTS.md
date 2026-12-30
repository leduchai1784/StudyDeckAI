# Tutor requests while navigating — 2026-12-30

Owner requested faster file handling and continued question processing after
leaving the chat screen, then reiterated that file answering still failed.
Bounded client changes are IMPLEMENTED; final local checks and candidate build
are recorded below. Installed app/Cloud are not yet updated by this batch.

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
