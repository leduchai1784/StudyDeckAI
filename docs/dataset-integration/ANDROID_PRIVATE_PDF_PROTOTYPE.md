# Android local PDF prototype (not active)

The normal app exposes Android TXT/DOCX only. The separately targeted **debug**
fixture APK contains a private prototype channel and local assets; normal
debug/release builds do not stage these assets and the channel is absent.
The explicit readiness probe parses a known real PDF before the prototype
SAF picker accepts application/pdf; if the installed Android WebView cannot
execute the exact module worker or local assets, it fails closed. API 26+
is a prototype minimum, not a compatibility claim; actual API 34 evidence is
required. No PDF option is added to the product app.

The parser is the same PDF.js 6.4.299 `bridge.mjs` used by the current Web
release. npm tarball integrity is pinned SHA-512 and the five package files
are independently checked by SHA-256; the dependency's LICENSE is packaged.
The fixture packages only the required static assets and verifies them
byte-for-byte in the actual APK. No new Flutter/Gradle dependencies or runtime
CDN; asset size/sha are recorded by the fixture.

The one-shot native WebView intercepts only exact GETs to the reserved
synthetic origin and its five static paths. Every other path/method refuses
access; WebView network loads, content/file access, DOM/database storage,
new windows, geolocation, permissions and downloads are disabled/denied.
CSP is served on the document and script responses, including worker
connect-src none. No JavaScriptInterface, no external navigation, no raw file
logs or app account/model transport. Input and reply use finite chunked
evaluateJavascript, never URLs or storage. The WebView is destroyed on any
result or 14-second deadline; the existing parser terminates its real worker
at ten seconds. The system/renderer may manage its own process/cache metadata,
not user document storage. No claim of cryptographic memory zeroization.

Limits: 256 KiB input, 24 pages, 32 KiB UTF-16 units/page, 256 KiB total
units, 10,000 parser text items; exact existing PDF.js encrypted/empty-password,
scanned/no-text, malformed, active script and complexity rejection.
Blank pages preserve original one-based page position. The synthetic actual
SAF fixture verifies exact page-3 quote, abstention and cross-page rejection,
failure cases, repeat after errors and no unexpected intercepted request.
This is offline Android emulator evidence, not an authenticated learner,
physical device, OCR, or coverage of all Android/WebView versions.

Production integration requires separately reviewed ready/current source,
owner and attachment-generation recheck, explicit platform feature availability,
no default-on build flag, and physical/device compatibility acceptance.
