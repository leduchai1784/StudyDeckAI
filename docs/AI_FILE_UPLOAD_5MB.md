# AI attachment limit — 2026-12-30

Owner follow-up: DeepSeek attachment reading is prepared separately, with the
same 5 MB original limit and no local XML/paragraph gate in that mode. After owner
approval, its isolated function and server flag were activated and its APK was
installed. The live file/question test remains unrun at the owner's save request.
The local-only safeguards below describe the earlier/fallback mode.
[Implementation, checks and pending activation](PRIVATE_DOCUMENT_DEEPSEEK.md).

Owner requested a 5 MB original-file limit. IMPLEMENTED / LOCAL_VERIFIED:
5 × 1024 × 1024 bytes accepted by the size guard; one byte above rejected.
TXT/DOCX Android picking and Dart parsing, plus the Web PDF bridge, use this
boundary. These attachments are processed locally; this change adds no server
upload, provider call or Cloud deployment. Android PDF support is unchanged.

Extracted text, PDF page/chunk and DOCX ZIP expansion limits remain unchanged.
A file within 5 MB may still be rejected for excessive content/complexity; the
composer now explains this separately from the original-file size error.

Verification: 21 focused Flutter tests PASS (picker boundaries, local parsing,
error copy/draft preservation, existing account isolation); Android
PrivateDocumentBytesTest PASS via Gradle; flutter analyze --no-pub clean;
Node tool/test_private_document_file_limit.mjs PASS; secret scan zero findings.
The Node check verifies the PDF byte guard, not browser PDF extraction.
Full browser extraction and real 5 MB native file selection remain unverified.
App rebuild/install completed with the owner-requested UI batch and its native
follow-up. Actual 5 MB native selection and full browser extraction remain
unverified; the UI follow-up did not expand attachment testing.
No roadmap phase acceptance or new phase opening.
