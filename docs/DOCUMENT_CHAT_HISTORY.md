# Document chat history — 2026-12-30

Owner requested saving the RAG/document conversation after the real DOCX test.
Ordinary Tutor chat already persisted through GeminiAiTutorService; document
answers were held only in TutorRequestSession process memory and disappeared
when the attachment was removed or the app restarted.

## Implemented behavior

- Successful document exchanges join the existing Tutor history value in
  UserScopedStorage. Retain question, answer, document filename, send timestamp
  and incomplete flag; no file bytes, provider file identifier or local path.
- Chat, its history sheet and the existing history page render document metadata
  and preserve the incomplete warning. Detaching a file keeps saved exchanges;
  restarting does not restore its bytes, an unsent draft or a pending request.
- Ordinary chat context excludes private_document messages, so a later ordinary
  question cannot silently forward this retained private text to a provider.
- Validate history before contacting the document service. Corrupt history is
  preserved rather than overwritten. Revalidate the owner lease at storage
  boundaries; a cleared thread revision rejects late writes.
- A failed local save keeps the received answer visible with a warning and
  “Thử lưu lịch sử lại”. This action retries storage only, without another upload,
  provider call or duplicate exchange. Stable exchange IDs make saving idempotent.
- Existing confirmed history deletion also clears completed document session
  entries; deletion is disabled while a document request/save is pending.

Storage remains device-local and account-scoped, using the existing atomic
preferences envelope. It is isolation, not encryption or Cloud backup. Signing
back into the same account on this device can read its history; another account
cannot. App data deletion/uninstall can erase it. No migration, deployment,
new provider request or general roadmap phase is included.

## Verification

- Final focused Flutter run: 36 PASS / 0 FAIL (10 s), covering service persistence,
  new-session restoration, duplicate prevention, corrupt history, account
  isolation, failed-write retry without provider resend, clear-during-request,
  private-context exclusion, chat/history rendering, incomplete labels and the
  existing Tutor mode/stop/retry behavior.
- Earlier broader navigation/draft/account regression: 44 PASS / 1 FAIL; the
  failure exposed an unintended change to legacy materials text presentation.
  Restored that presentation; the final 36-test run includes the full affected
  mode/retry file and passes. The other earlier regression results are separate,
  not a claim that the entire broader run was repeated.
- Initial new UI test used the wrong existing delete-button label; corrected
  the selector. Isolated new UI tests then 2 PASS; included in the final run.
- Final flutter analyze --no-pub: no issues (7.9 s).
- Debug APK with ENABLE_PRIVATE_DOCUMENT_DEEPSEEK=true and
  ENABLE_PRIVATE_DOCUMENT_PARTIAL_REPLIES=true: build PASS (42.0 s).
  SHA256 e63288116a388f1c417dfb34af2233d436e05488428c771ce12641658e8782e2.
  Replacement installation Success; COLD launch Status ok / 7553 ms.

The old app had already lost its process-only document exchange after detaching
the file. Recovered exactly that question/answer from the ignored native receipt
of the previously verified run. A bounded local operator appended the two typed
rows to the current account's existing history while the app was stopped:
matched the current account/history context, kept a private local backup,
verified every unrelated preference and envelope value unchanged, replaced
atomically, and re-read identical bytes. No SDK session/data reset or provider
replay. The initial stdin transfer stalled on an uncommitted temporary file;
stopped only that helper, verified the original preferences still matched the
backup, and completed the replacement using the verified stdin transport.

Native Pixel 7 / emulator-5554: Welcome -> explicit Start with retained session
-> Home -> AI -> Tutor restored the exact received answer/question after cold
launch. Visually confirmed document filename; history-sheet scrolling also
revealed the exact same saved answer. No new Send and no history deletion in
this native verification. Private recovery data, session backup, screenshots
and XML stay ignored under scratch/document-read-investigation/.

Status: IMPLEMENTED / LOCAL_VERIFIED; restoration of the recovered real exchange
is DEVICE_VERIFIED. Automatic persistence of a newly received provider answer
on Android is covered by controlled tests, not an additional charged live send.
Native failed-disk, logout/account-switch and truncated live-answer scenarios
were not executed; no browser/cross-device acceptance or owner phase DONE.
