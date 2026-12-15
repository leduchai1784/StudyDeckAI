# Phase 2 — Security Hardening completion review

## Final technical acceptance — DONE, 2026-12-14

Owner requested final SEC-001–004 verification, conditionally approved closure when their criteria pass, and authorized moving to Phase 3. **Phase 2 is DONE under that approval; Phase 3 Database & Authentication is active, PARTIAL.** Existing positive integration evidence is reused rather than repeating paid generation. The current server boundary is the existing Supabase Edge Function, not the historical diagnostic FastAPI service. No additional deployment/infrastructure is required.

| Group | Current implementation and acceptance evidence |
|---|---|
| SEC-001 / SEC-01 — ACCEPTED | `lib/features/ai_tutor/services/ai_gateway.dart`: authenticated SDK chat, no private provider credential/direct provider call; non-chat operations denied. `supabase/functions/ai-gateway/handler.ts`: online Auth `/user` verification before provider access, authenticated/nonanonymous identity, rejected body identity, bounded input/history/UUID/deadline/output, server-only Gemini key. Private quota derives `auth.uid()`, checks consent/completion and atomically locks duplicate/shared caps before generation. Cloud ACTIVE v5 inspected; deployed index/handler match local after newline/outer-whitespace normalization. Live rejections, Deno/local PostgreSQL checks below pass. Prior real authenticated Gemini HTTP 200 and Google/consent success are retained from [chat](GEMINI_CHAT_ENABLEMENT.md) / [login](AUTH_LOGIN_REPAIR.md). Historical key rotation remains OWNER_CONFIRMED, not independently provider-audited. |
| SEC-002 / AI-01 — ACCEPTED | Strict output/evaluation parsers; failed/unavailable chat, Writing, Speaking, transcription, shadowing and diagnostics cannot generate fake transcripts/scores/successful history/mastery. The 31 current Flutter regressions cover invalid output and unchanged history. Controlled replies are fixtures, not claimed provider evidence. Unsupported AI business operations remain unavailable. |
| SEC-003 — ACCEPTED | Typed safe errors, bounded timeout/cancellation, duplicate guard, manual retry, preserved input/history and late-reply owner checks. Current Flutter tests cover 401/403/408/429/422/500/503/504 and failure/retry/account changes; Edge tests cover auth/consent/duplicate/quota/input/provider/response errors. No raw provider diagnostics or automatic retry. |
| SEC-004 — ACCEPTED within documented coverage | Public Supabase anon configuration remains distinct from private secrets; asset/config ignore guards and safe logging retained. Fourteen scanner regressions pass; current source, eligible logs and existing debug APK each have zero findings. Historical exposed-key locations remain recorded, owner-confirmed revoked/rotated; no history rewrite or blanket secret-management certification. |

`verify_jwt=false` delegates verification to the handler's online Auth user check; it does not grant anonymous chat access. No service-role client or body-supplied user identity is used. Reviewed against [Supabase function authentication](https://supabase.com/docs/guides/functions/auth) and [observability](https://supabase.com/docs/guides/observability). Diagnostic Python signature/loopback results remain local historical evidence, not a requirement to deploy another backend.

### Checks actually executed for this review

| Command / inspection | Actual result |
|---|---|
| `flutter test --no-pub test/unit/ai_security_test.dart test/features/ai_unavailable_screen_test.dart --reporter expanded` | **31 PASS**, current production-service/parser/failure-UI regressions with controlled transport |
| Cached Deno 2.6.3: `deno test supabase/functions/ai-gateway/handler_test.ts` | **10 PASS**, type check PASS; mocked Auth/RPC/provider, no real generation |
| `node tool/test_ai_chat_quota.mjs` | **13 PASS**, disposable local PostgreSQL; consent/identity/duplicate/caps/access; not Cloud concurrency load |
| `python -m unittest discover -s tool -p test_scan_secrets.py` | **14 PASS** |
| `python tool/scan_secrets.py`; separate `--logs`; separate `--apk build/app/outputs/flutter-apk/app-debug.apk` | **0 findings in each scope**. Existing APK dated 2026-12-14 16:30 local was scanned, not rebuilt or certified as today's full UI build |
| `python tool/verify_phase2_edge.py` | **9/9 executed live checks PASS**: missing/malformed/public-anon/forged-signature/alg-none/forged-expired/forged-issuer/forged-audience rejected 401; GET rejected 405. [Sanitized evidence](phase2_edge_acceptance.json). Command is nonzero because the fresh authenticated subset is **UNVERIFIED**: no saved emulator SDK session. Forged claim cases also have invalid signatures, so do not independently prove signed expiry/issuer/audience validation. |
| Cloud read-only metadata/source/definition inspection | ACTIVE Edge v5; local/deployed content match; quota table RLS and postgres-only table privileges; authenticated-only public INVOKER RPC, bounded private DEFINER, empty search_path, consent checks and transaction lock inspected. Four migrations recorded; actual quota ledger version `20261214033009`, source filename `20261214032212_ai_chat_quota.sql` |
| `flutter analyze --no-pub` | **0 errors, 1 warning, 3 infos; exit 1**, not analyzer-clean. Existing AI Tutor braces infos at 58/66, preserved navigation-test braces info at 236 and unused `router` warning at 365. No unrelated lint/source changes made |
| `node tool/test_database.mjs` — Phase 3 opening | **29 recorded local SQL checks PASS** (25 printed PASS lines plus four recorded assertions): clean/upgrade/consent/ownership/RLS/data preservation. [Generated evidence](database_test_results.json). Initial sandbox run passed SQL but could not write the report; authorized rerun completed. The suite applies all seven local migrations, including three not in Cloud; it does not certify current Cloud policy behavior or real OAuth/JWT/RLS |

No full Flutter suite, new APK build, FastAPI deployment, provider-generation request, key rotation, Cloud migration/write, new account/consent, commit or push was performed. Cached Deno was reused after offline npm metadata lookup failed. The probe never sends valid generation input; its optional authenticated NULL-request RPC path returns before reservation and was not executed here. No quota reservation was requested.

### Remaining boundaries / Phase 3 handoff

**No unresolved blocker remains for the four scoped Phase 2 groups:** the formerly missing real server/identity/provider/shared-quota boundary is implemented and has prior actual successful authenticated integration. Missing fresh login does not invalidate that completed check, nor is it relabeled a new PASS. This is security-hardening acceptance, not penetration-test, currency-budget or all-device certification.

- **Phase 3 / AUTH-01, DB-01/02/03:** fresh valid-session negative-input probes, complete login/expired/cancel/restart matrix, real two-account JWT/RLS/RPC, schema/ledger reconciliation and recovery execution remain PARTIAL/UNVERIFIED. Further interactive authenticated checks require an actual owner login; never send tokens in chat. No refresh-token manipulation or fake consent attempted.
- **Phase 4 / DATA-01:** wider real account-switch/local-storage ownership isolation is not accepted here. **Phase 5 / UI-01, QA-01:** complete native chat send/reply and wider device/navigation acceptance remain unverified; existing UI work preserved.
- Cloud quota saturation/concurrent-session load and independently signed hostile-claim matrices were not run. Local behavior plus deployed locking/ACL inspection are accepted bounded security evidence, not invented live load results. Request/token caps are not a measured currency spend cap. Historical 61 signed-fixture tests are retained, not rerun or presented as live Edge tests.

Phase 3 started with **read-only Cloud inventory and existing local SQL tests only**: 33 public tables/all RLS, 57 policies, 36 validated FKs, zero unvalidated FKs, four recorded migrations. These counts alone do not prove policy correctness, zero orphans or tested recovery. Do not replay applied migrations or automatically apply pending catalog/security/identity files. Reuse DB-01/DB-02/DB-03/AUTH-01/QA-01; Phase 4–15 implementation stays closed. Prioritize reproducible schema/auth evidence for **20/12 Word submission**, then remaining integration/device evidence before **30/12 defense**. Any necessary Cloud migration/deploy/provider spend requires separate explicit authorization.

**Concrete Phase 3 database-acceptance blocker:** metadata inspection confirms both `anon` and `authenticated` still have SELECT grants on `questions.correct_answer`, `reading_questions.correct_answer`, `listening_questions.correct_answer` and `listening_sections.full_transcript`. Row visibility still depends on RLS; no learner/answer content was fetched and no successful exploit is claimed from grants alone. The existing local answer-key quarantine/DTO remediation is **not deployed**. Cloud ledger lacks `20261212161000_approved_catalog_access.sql`, `20261213120638_assessment_security_remediation.sql` and `20261213120639_typed_content_identity.sql`. Review dependencies, compatibility and published-content visibility before any separately authorized apply; local all-migration PASS does not close this live gap. This does not reopen the accepted AI credential/fallback/error/config groups, but prevents calling Phase 3 or overall production data security DONE.

Verification describes the working tree at each command's execution. Another Codex is editing UI concurrently; this review did not change UI source or freeze/certify later UI edits.

## Historical administrative acceptance — 2026-12-14

Owner explicitly stated that Phase 2 is complete and requested updating the documents and publishing that documentation to Git. **Phase 2 Security Hardening is DONE under that owner acceptance of the delivered, documented scope.** This supersedes the pending owner-acceptance/active-Phase-2 status in the dated 2026-12-13 review below. Phase 3 is not automatically opened or accepted.

| Boundary | Recorded evidence and limits |
|---|---|
| Client credentials, no fake AI success, safe errors/logs | Original local security/regression/scanner results below; historical key rotation is OWNER_CONFIRMED, not an independent provider audit |
| Diagnostic Python gateway signatures/authorization/input/rate/idempotency | 61 signed-token tests and 6 loopback checks LOCAL_VERIFIED; an actual Supabase token through this diagnostic Python path remains unverified |
| Real session/consent boundary | [Login repair](AUTH_LOGIN_REPAIR.md): one real Google account, consent/onboarding persistence, Home and session restore INTEGRATION_VERIFIED/DEVICE_VERIFIED; not a full two-user RLS matrix |
| Deployed chat gateway | [Chat enablement](GEMINI_CHAT_ENABLEMENT.md): authenticated real HTTP 200 generation; missing/invalid-session rejection recorded in [connection check](GEMINI_CONNECTION_CHECK.md). Provider secret server-only; chat transport bounded; non-chat AI unavailable |
| Durable chat quota | Existing approved private quota/RPC applied; 13 local PostgreSQL, 10 mocked Deno and 31 Flutter checks PASS in the chat report. No new tests or Cloud action performed by this status update |
| Owner acceptance | ACCEPTED: owner explicitly requested Phase 2 DONE and a documentation-only Git update |

**Acceptance is not a blanket production-security certification.** Full live hostile-token/concurrent-session matrices, two-account isolation, a complete Flutter chat send/reply device exchange and broader device acceptance remain unverified where their reports say so. These checks are not relabeled PASS, and this update does not erase an unmet technical check or weaken a security requirement. Their existing task/boundary records remain visible for subsequent authorized verification. No Phase 3–15 implementation, additional provider quota, migration or deployment is authorized by this decision.

The historical sections below retain their original evidence, counts and dates. Their statements that the gateway was disabled, Phase 2 acceptance was waiting, or Phase 2 remained active describe that earlier checkpoint; the newer bounded chat evidence and owner decision above govern current status. Whole-repository results from that checkpoint are not claimed as tests of today's UI branch. The unfinished navigation changes remain separate.

## Historical review — 2026-12-13 (superseded status, evidence retained)

2026-12-13. **Active phase: Phase 2 only. Implementation, local tests and peer review complete within the diagnostic scope. Overall status: PARTIAL pending actual Supabase-token/boundary decision and owner acceptance.** This is a completion attempt, not a claim that all acceptance criteria have passed. No Phase 3 implementation or Cloud mutation is authorized by this report.

## Authority, scope and baseline

Owner mandated strict sequential Phase 0–15 work, accepted Phase 0–1 DONE and preserved existing later-phase implementations without expanding them. The single allowed Cloud project is StudyDeckAI `sxrbxlsuuqidjrpgzxwb`, Supabase Free. Supabase Local may be used if feasible; another Cloud staging project is not required. Earlier Phase 5.1/5.1B staging requirements and independent phase approvals remain historical, superseded by this owner instruction.

Read existing AGENTS/context/current-state/gap/roadmap/tasks/security/auth and Phase 4–5.1B reports/checklist/changelog. Root PROJECT_CONTEXT describes targets; actual architecture was inspected separately. Existing working-tree edits were preserved. No reset/discard, commit/push, history rewrite, remote migration/reset/deletion, paid service, provider call or deployment occurred.

Baseline received: 171 Flutter tests, 18 Python tool tests, analyze/SQL local/APK build PASS; source/APK scoped scans 0 findings; 274 Markdown links valid. Baseline is historical until rerun below. Main Codex owns governance/scanners/full regression; second Codex in the existing Herdr pane owns backend implementation and security tests. Both use the shared working tree with separate file ownership.

## Status vocabulary and task inventory

| Status | Meaning |
|---|---|
| TODO | Authorized future work or unmet task, no implementation claim |
| IMPLEMENTED | Source exists; no implied acceptance |
| LOCAL_VERIFIED | Executed local checks pass within stated scope |
| INTEGRATION_VERIFIED | Named real integration exercised; a mocked dependency does not qualify for its real counterpart |
| DEVICE_VERIFIED | Named behavior actually exercised on stated emulator/device/backend |
| PARTIAL | Some mandatory acceptance remains open |
| BLOCKED | Missing explicit prerequisite/owner action/authorization prevents the next step |
| DONE | All mandatory criteria, implementation/testing/review and owner acceptance complete |

Existing canonical tasks are **SEC-01** (secure credential/server boundary), **AI-01** (truthful AI failures) and cross-cutting **QA-01**. Existing SEC-001–004 are acceptance groups, not new duplicate backlog IDs.

| Existing group | Previously completed work, preserved | Current evidence / remaining gate |
|---|---|---|
| SEC-001 / SEC-01 | Removed client provider key/fallback/direct call; disabled client gateway; documented server contract | New FastAPI diagnostic security boundary IMPLEMENTED/local verification tracked below; real Supabase token/deployment/production quota boundaries explicitly unresolved. Owner has confirmed key rotation. Group remains PARTIAL until mandatory boundary/acceptance decision |
| SEC-002 / AI-01 | Prior scoped DONE: fake band/transcript/placement/feedback removed; strict parse and no persisted success from failures | Preserve prior completion; rerun existing Flutter AI/parser/widget regressions. No actual evaluation/recommendation/RAG/agent implementation added |
| SEC-003 | Prior scoped DONE: typed errors, duplicate guards, timeout/cancel/manual retry and preserved input/history | Preserve prior completion; existing client tests plus new server failure/input/idempotency tests. No rewrite of Phase 3–5 error/state work |
| SEC-004 | Prior scoped DONE: public anon/publishable distinction, ignore/assets guards, safe tool errors | Broader source/history/log/APK scanners and tests; ignored server environment/backup content is intentionally outside source scan, not declared secret-free |
| QA-01 Phase 2 | Baseline automated checks and scanner tools already exist | New backend signed-token suite plus final existing full regression; real identities/provider/device claims remain separate |

Prior scoped group DONE does not make Phase 2 DONE. New gateway/scanner changes still need current owner acceptance. No task is marked real INTEGRATION_VERIFIED merely from mocked HTTP/JWKS/provider fixtures.

## Roadmap consolidation and frozen follow-up

The main roadmap remains exactly Phase 0–15: 0 audit, 1 documentation, **2 security (active)**, 3 database/authentication, 4 user data isolation, 5 design system/navigation, 6 approved content, 7 Learning Hub, 8 Learning Engine/SRS, 9 personalization, 10 recommendation, 11 daily learning, 12 RAG, 13 agent, 14 AI Center, 15 evaluation. Phases 3–5 stay PARTIAL/frozen; Phases 6–15 TODO/not opened. Earlier UI screenshot evidence remains presentation-only, not real backend acceptance.

| Historical Phase 5.1/5.1B follow-up | Existing task / responsible main phase |
|---|---|
| FIX-001–004 config/schema/PGRST205/history/migration/backup plan | DB-01/DB-02/DB-03, Phase 3 |
| FIX-005 profile/session classification and guard/session part of FIX-006–007 | AUTH-01, Phase 3; implemented local changes preserved |
| FIX-008 Google OAuth / FIX-009 real backend identities/sync | AUTH-01 + DB-01/DB-03, Phase 3 |
| FIX-010 real RLS and cross-account authorization | DB-03, Phase 3; DATA-01 ownership/isolation, Phase 4 |
| Cross-account late response/storage/restart parts of FIX-007/011 | DATA-01, Phase 4 |
| Error presentation, four-tab/responsive/a11y/device UI parts of FIX-006/011 | UI-01, Phase 5 |

No additional phase/subphase/task IDs were created. Preserve historical reports, migration files and later-phase code; do not run the three pending Cloud migrations to close Phase 2.

## Secret audit and owner confirmation

- Working source/config/assets/tracked files are scanned with path/rule/line-only output. Scanner now detects common credential assignments, database passwords in URLs, Google OAuth secrets, service-role/secret keys, private session JWTs and Bearer literals; legitimate public Supabase publishable/anon keys are allowed.
- Source scan prunes ignored cache/scratch directories before traversal, rather than entering private backups/venvs. Ignored operator `.env` is allowed server configuration and is not printed/scanned as tracked source. Flutter asset declarations still reject private config assets.
- Manual review of Flutter logging sinks found five raw asset-load exception prints in SpeakingForecastRepository/DictationArchiveRepository; these now emit runtimeType only. Their existing business/data behavior is preserved. Dart formatter normalized the two changed files; other diff lines there are formatting, not feature work. No Auth token/session/header logging sink was identified in inspected first-party call sites; SDK debug output remains disabled.
- Separate local-log scope checks text logs in scratch/build while excluding backups/private diagnostics/dependencies. This is bounded pattern coverage, not proof that every unstructured log/credential format was detected.
- APK scan compares known historical fallback bytes and additionally checks literal provider/secret keys, private JWTs, text credential assignments and complete PEM key blocks. SDK crypto-parser PEM delimiters without encoded material are not private keys; a regression distinguishes these from a real encoded key block. Binary DER/custom obfuscation/release/web/iOS are not universally certified.
- Expanded Git history scan still finds **69 historical locations: 10 encoded-fallback + 59 client provider-access locations**, repeated across commits. [Redacted history evidence](phase2_history_scan.json). No values, decoded key, credentials or account tokens appear in the report. Historical findings are not hidden, removed or called current source findings.
- **Owner explicitly confirmed all historically exposed LLM keys revoked/rotated during this session.** Status is OWNER_CONFIRMED. No provider-console verification, revocation API call or credential rotation was performed by either agent; no new secret was requested in chat.
- Old-project backup remains in ACL-restricted Git-ignored scratch/backups, outside application bundles and scanner traversal. It deliberately contains private Auth/database backup data; do not upload/commit it or claim it is secret-free. Old-project deletion was cancelled by owner; no deletion occurs in Phase 2.

Final scanner results are recorded after the final source/backend review below. Pattern scanners are not an external secret-management service, full entropy scan, complete PII audit or dependency-vulnerability certification.

## Security architecture and backend verification

Architecture is maintained in the current section of [SECURITY.md](SECURITY.md), with local operating commands in [backend README](../backend/README.md). No duplicate AI_GATEWAY_ARCHITECTURE document is created because SECURITY already owns that boundary.

Audit found Python content/admin tools but no existing FastAPI/Flask HTTP server. One minimal FastAPI service is therefore justified; no existing backend framework was replaced. Existing administrative translation scripts remain separate, not used as user-facing provider infrastructure.

The gateway is **diagnostic-only and fail-closed**, not an AI product. Flutter still uses AiGateway.disabled. No actual provider transport, URL/model proxy, prompt endpoint, business operation, generated response, recommendation, RAG, ingestion, agent tool or Writing/Speaking evaluation exists. Automated tests inject diagnostic probes; production paths return unavailable, never fake AI success.

Backend source review and executed tests establish: server-only config/startup validation; fixed trusted issuer/JWKS and RS256/ES256 allowlist; signature/issuer/audience/expiration/subject/role checks; owner from verified JWT; body extras/forged owner rejected; bounded body/header/request/JWKS/probe limits; atomic local per-user rate/idempotency; safe logs/errors and health/readiness. Zero retry is intentional bounded retry, avoiding duplicate provider operations.

Peer review found and corrected JWKS-outage negative-cache responses: repeated requests now remain 503 auth_unavailable during the cache interval, rather than becoming a false invalid-session 401. Signed NumericDates are explicitly type/finite/time validated (including bool/string/null/NaN/infinity rejection) after signature verification. Final suite covers RSA and EC signed tokens, wrong key/expired claims, unknown-kid and malformed/oversized/redirect/unavailable JWKS, chunked bodies without Content-Length, headers and encoded input. No severe unresolved finding was identified in this bounded local source/test review; it is not an all-attacks or public-deployment certification.

Limits to preserve honestly: in-memory controls are single-process, reset on restart and do not provide durable multi-worker quota or a spend cap. No paid provider operation may be enabled on those controls. Loopback-only server operating instructions and disabled provider/Flutter are deliberate safety boundaries, not production deployment acceptance. No live key/provider output/billing/JWT/OAuth/RLS certification follows from local tests.

## Phase 3 dependency and manual acceptance

Real Supabase-issued JWT acceptance needs an actual authorized user session and the current project's signing-key configuration. It is distinct from cryptographically valid locally generated RS256/ES256 fixtures with controlled JWKS. No service-role token is used to simulate a learner. Legacy HS256 is not silently accepted or resolved with a client secret. No database changes or new Cloud project are needed for local signature/claims/owner validation.

An actual public HTTPS [JWKS metadata probe](phase2_jwks_probe.json) returned 200 and one ES256/EC signing key, matching a tested algorithm; no token/key material or user identity is stored in that evidence. This establishes algorithm/endpoint availability only. Real Supabase user-token verification is **BLOCKED by missing authorized local token**, not by a requirement to apply onboarding migrations or create staging.

Prepared [read-only identity verification tool](../tool/verify_gateway_identity.py) uses the actual backend Verifier against the fixed project's JWKS, no database/provider calls. Run `python tool/verify_gateway_identity.py` after securely placing an existing learner access token into process environment `STUDYDECK_SECURITY_JWT`. Missing token returns BLOCKED/exit 2; it is not PASS. No token argument, logging or chat transfer is needed. Example local masked input (owner performs this only with an authorized account):

```powershell
$studydeckSecurityToken = Read-Host 'Existing Supabase access token (local only)' -AsSecureString
try {
    $env:STUDYDECK_SECURITY_JWT = [System.Net.NetworkCredential]::new('', $studydeckSecurityToken).Password
    python tool/verify_gateway_identity.py
} finally {
    Remove-Item Env:STUDYDECK_SECURITY_JWT -ErrorAction SilentlyContinue
    Remove-Variable studydeckSecurityToken
}
```

This is signature/claims acceptance only; it cannot certify OAuth callback/device, session restoration, consent/profile sync or RLS. Do not request those later-phase implementations or emit a real provider request as part of this tool.

Proposed owner decision: review and accept the bounded local Phase 2 security infrastructure with the app/provider still disabled; schedule actual Supabase-session/OAuth/JWKS interoperability as AUTH-01/DB-03 in Phase 3 only after separate approval. If owner requires that live identity gate inside Phase 2, keep Phase 2 BLOCKED until it can be tested without opening Phase 3 implementation. This report does not decide that dependency exception or lower criteria automatically.

Owner actions: key rotation is already confirmed; inspect the local gateway test/security results and stated limits; choose the real-identity acceptance boundary; provide no key/JWT/password in chat; supply any eventual server credentials via ignored local environment/secret manager only. Real provider quota/cost, deployment and client enabling each need separate approval. No additional Cloud staging request is made.

## Final checks, changed files and acceptance

Existing 171 Flutter/18 Python baselines are retained. New tool tests and backend suite are reported separately, not added misleadingly to the Flutter count or claimed as actual Supabase tests. Signed fixture tokens are real cryptographic signatures; JWKS/provider transports remain controlled tests.

| Completed command/check | Actual result and scope |
|---|---|
| `python -m pytest backend/tests -q -p no:cacheprovider` | **61 PASS** on final server source, independently rerun by main (25.74s); generated signed RSA/EC fixtures, controlled JWKS/provider |
| `python -m unittest discover -s tool -p 'test_*.py'` | **25 PASS**, retains 18 baseline + 7 scanner regressions |
| `python tool/smoke_security_gateway.py` | **6 real loopback HTTP checks PASS**: liveness, disabled readiness, missing/invalid token rejection, oversized body, hidden docs; its own process terminated, no actual Supabase identity/provider acceptance |
| `flutter test --no-pub --reporter expanded` | **171 PASS** on final safe-log source (00:53), no Flutter assertions removed/weakened; completed outside sandbox after SDK-cache permission failure |
| `flutter analyze --no-pub` | PASS, no issues on final source (4.8s) |
| `node tool/test_database.mjs` | PASS existing local SQL/RLS/consent/catalog/data-preservation suite; generated existing result JSON only, no Cloud mutation |
| `flutter build apk --debug --no-pub -t lib/main.dart` | PASS, normal disabled-AI production entry; no staging/deployment claim |
| `python -m compileall -q backend tool/scan_secrets.py tool/smoke_security_gateway.py` | PASS; generated bytecode is ignored |
| `python tool/scan_secrets.py` | PASS, 0 current source findings |
| `python tool/scan_secrets.py --logs` | PASS, 0 eligible-log findings; [redacted result](phase2_log_scan.json) excludes backup/private diagnostics |
| `python tool/scan_secrets.py --apk build/app/outputs/flutter-apk/app-debug.apk` | PASS, 0 findings in known-key comparison and expanded literal scans |
| `python tool/scan_secrets.py --history` | Expected exit 1: 69 historical locations, owner confirms rotation; not misreported as history-clean |
| Public Cloud JWKS probe | 200 / ES256 metadata only; no actual user JWT and no Cloud writes |
| `python tool/verify_gateway_identity.py` without private token | BLOCKED / nonzero exit, actual identity not supplied; no fake success |
| Markdown and `git diff --check` | PASS; 35 Markdown files / 288 valid local links / 0 missing; existing Windows line-ending notices only |

Phase 2 file scope: AGENTS.md; backend security service/requirements/tests/README; tool/scan_secrets.py, tool/test_scan_secrets.py, tool/smoke_security_gateway.py and tool/verify_gateway_identity.py; .gitignore Python cache rules; five safe-log substitutions and formatting in `lib/features/skills/speaking/data/speaking_forecast_repository.dart` and `lib/features/skills/listening/data/dictation_archive_repository.dart`; SECURITY/CURRENT_STATE/GAP_ANALYSIS/ROADMAP/TASKS/CHANGELOG and this completion report; redacted history/log/JWKS evidence. Existing Flutter/auth/storage/content/UI business behavior and migration source is preserved. Runtime caches, backup files and fixture private keys are not committed. No migration source or Cloud schema changed.

Commit plan is **prepared only**, not executed and not yet an acceptance claim: isolate Phase 2 backend/security tests/scanner/ignore/governance hunks from all Phase 3–5 changes; review shared docs and prior AI-service hunks individually; keep initial/pending migrations and later UI/auth/storage changes out unless separately approved. Existing AGENTS.md is ignored by prior repository policy; it was updated locally under explicit owner instruction, not force-added. Final diff/scans and owner approval are required before any commit/push.

| Acceptance criterion | Current status |
|---|---|
| No private client LLM/service-role/OAuth/database secrets within checked source/APK patterns | LOCAL_VERIFIED, 0 findings within documented pattern coverage |
| Historical exposed keys revoked/rotated | OWNER_CONFIRMED, no independent provider audit claimed |
| Security gateway infrastructure implemented | LOCAL_VERIFIED diagnostic boundary; provider/Flutter remain disabled |
| Signature/authentication/authorization/input/rate/idempotency/error safety | LOCAL_VERIFIED signed-token suite + bounded real local HTTP smoke; actual Supabase identity not claimed |
| No fake AI fallback and disabled client | LOCAL_VERIFIED existing Flutter tests and normal-entry APK scan |
| Security/regression/scans/documentation | LOCAL_VERIFIED completed commands above; no real user/provider acceptance implied |
| Severe findings resolved and limits documented | Peer review fixes tested; no severe unhandled finding identified in reviewed local scope; deployment/actual identity limits explicit |
| Owner accepts results / real-identity boundary | WAITING |
| Phase 2 DONE / Phase 3 Go | **NOT granted; NO-GO Phase 3** |


Final review note: the sandbox Flutter wrapper could not access the SDK cache lockfile and was not counted as a passing check. The completed authorized rerun supplies the final 171-test result; the stalled wrapper was stopped. Formatter used the installed native Dart SDK executable, then all Flutter checks and normal-entry APK build/scan completed on the final source. Current result remains PARTIAL pending actual Supabase-token/boundary and owner acceptance; Phase 3 NO-GO.
