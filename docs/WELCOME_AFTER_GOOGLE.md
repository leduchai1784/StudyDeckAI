# Welcome after Google sign-in — 2026-12-18

## Standalone consent screen removed

Owner explicitly removed the separate confirmation page. A signed-in account
missing current server consent now stays on Welcome. Start opens the existing
login bottom sheet in consent mode, using its existing two controls and explicit
submit. There is no separate confirmation page or logout action. Legacy /consent
links redirect to Welcome. Closing the sheet stays on Welcome and writes nothing.
Server consent/version/ownership checks remain intact. Normal accepted Google
login retains the existing automatic authenticated consent write/read-back.
Auth/login regression 67 PASS (31s); includes missing-consent restore, retired
route, dismiss/reopen sheet and explicit confirmation. No Cloud change.
Final route adjustment additionally passed login widget flow1 (3s), whole analyzer
clean (3.9s), format/diff checks. Debug APK built36.8s, install-r Success and cold
launch Statusok4853ms on emulator-5554 preserving storage. Full native Google /
consent interaction not exercised; no Git publication or Cloud mutation.

## Delayed callback consent repair

Reproduced duplicate consent: automatic OAuth timeout closed the sheet while
Google's callback was pending. Widget disposal called the explicit cancellation
path and cleared the accepted-before-Google intent. The callback then routed to
/consent despite the user having checked both controls. Regression failed with
actual /consent versus expected Welcome before the fix.

Automatic disposal/timeout now preserves process-memory consent intent. Explicit
sheet close still revokes it. Consent is still written through the authenticated
RPC and checked on server read-back; no bypass or persisted client consent flag.
Process death loses the unsent intent and may legitimately require consent again.
The screenshot's exact device sequence has not been independently observed.
Final local verification: login delayed-callback regression plus authentication
suite 66 PASS (38s), analyzer clean (15.6s), format/diff checks PASS. No native
reinstall, live consent write, Cloud modification or Git publication in this fix.

Latest owner refinement supersedes the success-message requirement below:
remove the success notice, account-ready text and Google helper sentence.
Welcome retains its Start CTA and identical second-Start routing.
The owner also removed the Welcome login sheet description about saving progress.

Owner request: Start opens Google sign-in. After successful authenticated
profile/consent checks, return to Welcome with a visible, accessible success
message. The next Start continues to the account's server-derived destination:
incomplete setup resumes survey; completed/skipped/verified learner goes Home.
Account age is not used to infer completion. Errors and required consent remain
blocking, rather than displaying false success.

The continuation gate is process-memory-only, scoped to the authenticated account
and armed by interactive Welcome login. It is cleared on explicit continuation
or sign-out. Restored sessions continue through the existing routing checks.
No extra OAuth request, profile write or survey save occurs on the second Start.
Final-save-only optional survey and no survey logout remain unchanged.

Final verification: five-file Flutter regression 158 PASS (30s), whole analyzer
clean (6.3s), real-migration local PostgreSQL 7 groups PASS, secret scan 0 findings,
format/diff checks PASS. Mock transport/platform test exercises new account,
configured account, cancellation/error/retry, account switching and restored
session routing. Initial test exposed a sheet left open after auth; explicitly
returning the sheet to Welcome corrected it before final regression.
No fresh native build/install or live Google acceptance in this task.
No migration/Cloud/deployment/phase acceptance.
Git checkpoint includes the earlier uncommitted Google-first optional survey and
session-only storage work, which this behavior depends on.
