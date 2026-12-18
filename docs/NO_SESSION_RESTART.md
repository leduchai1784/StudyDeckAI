# Restart without a session — 2026-12-18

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
