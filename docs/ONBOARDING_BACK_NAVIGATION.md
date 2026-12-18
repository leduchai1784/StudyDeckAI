# Back navigation — 2026-12-18

Owner requested a review from Welcome through account entry. Existing data,
final-save-only behavior, optional whole-survey skip and consent checks remain.

| Location | Header / Android Back behavior |
|---|---|
| Welcome root | Standard platform exit; no logout or account write |
| Google / consent sheet | Close sheet to Welcome; explicit OAuth dismissal clears unsent consent intent; late automatic callback handling remains distinct |
| Survey question 1 | Welcome, retaining current account and in-memory draft |
| Survey question 2–4 | Previous question, including a restored question opened as the root route |
| Editing from review | Return to review, retaining draft answers |
| Review | Question 4 |
| Selection/final submission pending | Disable header Back and ignore system pop until operation settles |
| Home after final save/skip | No survey/login pages beneath Home |
| Other tab roots / detail routes | Existing tab-to-Home and detail-pop behavior retained |

Reproduced: question-1 header Back redirected to the survey again instead of
Welcome. Survey now uses canonical routes for normal steps and explicit Back
handlers via PopScope; only review editing pushes a temporary page. A valid
incomplete account can return to Welcome and resume without another OAuth launch.
Welcome-return state does not change authentication, consent or server records.

Login sheet platform pops explicitly cancel pending local OAuth intent, while
automatic route replacement preserves the earlier delayed-callback fix. Header
close marks the dismissal before notifying listeners to avoid duplicate closes.

New regression coverage: platform/header Back with draft retention; root-question
resume; review/edit return; disabled Back during delayed final save; clean Home
stack; Google sheet Android Back; valid-session Welcome return without OAuth.
Existing tab/detail/entry-check tests are included in the bounded regression.

Final seven-file regression 209 PASS (34s), whole analyzer clean (6.5s), format /
diff checks PASS. Red reproduction showed question-1 Back staying in the survey;
green checks include actual widget platform-pop dispatch and route-stack assertions.
The initial pending-submit check used a Tooltip finder as an IconButton; corrected
the finder. A later restored-consent sheet staying open was reproduced/fixed by
explicitly navigating after successful confirmation, with account guards.
No live Google/device/whole-browser-history acceptance, Cloud mutation, deployment
or Git publication implied. Native build/install receipt follows when available.

Debug APK build PASS (32.0s), adb install -r Success, cold launch Status ok
(6396ms) on emulator-5554 preserving storage. Full native Back/OAuth traversal
remains unverified; the Back assertions above are automated widget/route checks.
