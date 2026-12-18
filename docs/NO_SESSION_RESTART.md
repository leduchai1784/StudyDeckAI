# Restart without a session — 2026-12-18

## Latest owner refinement: Welcome for restored sessions too

Owner observed the installed app reopening directly in the survey. Its Google
session was valid and its server onboarding incomplete; the earlier no-session
fix did not affect this path. Every cold launch now records the restored account
in the existing process-memory Welcome continuation gate. After profile/consent
verification, it waits at Welcome. Start releases the gate and resumes the survey
or enters Home according to verified server state, without another Google login.
Ordinary profile refresh after Start does not reopen Welcome. A new process
reinstates the gate. No SDK session, account data or survey records are cleared.

New regression cases cover both incomplete and completed restored accounts,
private/survey route guards before Start, continuation after Start, refresh,
second process-state construction and zero consent/survey writes. Both cases
failed before the fix because the restored session skipped the Welcome gate.
Final local verification: three-file auth/login/optional-survey regression
**85 PASS** (27s); whole `flutter analyze --no-pub` clean (7.8s); two changed
Dart files formatted; secret scan **0 findings**; diff whitespace check passed.
Logs remain ignored under `scratch/welcome-startup-*`.

An expanded four-file run was **89 PASS / 21 FAIL**, all failures in the older
`guest_claim_flow_test.dart`. That file was rerun against the unchanged HEAD
LearnerSetup source: **4 PASS / 21 FAIL**, with exactly the same 21 failing test
names (including one timeout). The changed source was restored byte-for-byte in
a finally block before build. Those existing guest-flow failures remain open;
this is not full-suite acceptance, and they were not hidden or rewritten.

Bounded native verification on emulator-5554: `flutter run --no-pub
--no-resident -d emulator-5554` exited 0; debug build 35.5s, installation and file
sync succeeded. UI hierarchy confirmed Welcome / “Bắt đầu ngay”. Tapping Start
resumed question 1 with no Google sheet. Without selecting answers or submitting,
the app was force-stopped and cold-launched again: Android reported Status ok,
2939ms; UI hierarchy again confirmed Welcome. The app is left on Welcome.
Storage/session were retained; no logout/reset or intentional learner/consent
write. Captures remain ignored. This verifies the reported restored-incomplete
native path; completed-account startup is covered locally, not by a second real
account/device traversal. No phase acceptance or Cloud administration.

## Earlier no-session-only fix

Expected: initial circular loading, then Welcome / Start. No automatic Google
sheet, survey or Home while unauthenticated. Start is the explicit login action.

Reproduced a stale-cache exception: no SDK session plus is_logged_in=true set
sessionExpired and routed /entry to /reauth, which auto-opened login. The flag
stores presentation history, not authentication evidence. The no-session cold
branch now clears that stale presentation without inferring session expiry.
Actual SDK expiry/revocation during an active session retains existing security
and reauthentication handling; a refreshable valid session is not forced out.

Two regression cases cover empty and stale caches plus a second LearnerSetup /
SurveyService instance with no session, checking Welcome routing and zero profile
reads/survey/consent writes. Login widget startup checks no sheet is shown before
Start. No real user session reset, data deletion, Cloud change or Git action.
Final regression69 PASS (27s), analyzer clean (7.2s), format/diff checks PASS.
Debug APK buildPASS34.5s/install-rSuccess/coldlaunchStatusok7075ms on emulator5554.
Native UI screenshot after force-stop/reopen shows question1: the emulator still
has a restored Google session and incomplete setup, so this is the authenticated
resume case. Existing SDK session/data were preserved. No-session cold restart is
established by local tests above, not a native sign-out/reset run. Private UI
captures remain ignored in scratch. No account records or survey answers written.
