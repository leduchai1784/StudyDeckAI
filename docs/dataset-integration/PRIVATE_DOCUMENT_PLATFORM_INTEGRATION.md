# Unified Tutor local document platform integration (draft)

One attachment button in the existing Tutor composer. Web: UTF-8 TXT,
supported text-only DOCX and PDF, maximum 256 KiB. Android: TXT/DOCX via the
direct native Storage Access Framework stream without cache or persistent
URI grants. Android PDF and iOS are not claimed. Scanned-only PDF and
password-protected PDF are rejected, not OCR or remote fallback.

PDF pages are parsed in a real local Web Worker from integrity-pinned PDF.js
assets packaged with the Flutter Web release. A small same-origin bootstrap
loads the library only on selection. The worker URL has a narrowly scoped
CSP, including connect-src none. The file, its filename, its question and
its retrieval result remain ephemeral in the current owner/attachment
generation; no chat history, Supabase, Gemini, or DeepSeek transmission.
Async parsing rechecks the same owner and generation before UI changes.
Citations are exact parser-extracted snippets, with original PDF page
numbers preserved across blank pages; no cross-page evidence combination.

Testing: #667 genuine browser hostile-input worker fixtures and #670
bounded native JVM/Dart APK gate remain separate evidence. The integrated
browser fixture is a synthetic separately targeted Flutter build using
the real file picker, parser and local retrieval with genuine generated
PDF, not an actual authenticated production learner. Existing unified Tutor
widget tests cover owner switch and composer isolation. Device SAF selection,
real Android content providers, native iOS and actual production acceptance
are separate; no physical-device claim.
