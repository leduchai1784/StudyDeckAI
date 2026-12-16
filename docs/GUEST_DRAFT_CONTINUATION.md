# Survey continuation after Google — 2026-12-16

Owner requested continuing the saved onboarding/entry-check work and removing the redundant confirmation shown after explicitly submitting a guest survey through Google. Both existing Codex panes contributed; no new agents were started.

## Behavior

`LearnerSetup.beginGoogle` remembers the exact complete pending-authentication guest draft only for `AuthEntryPoint.onboardingCompleted`. This authorization exists only in the current process/attempt and binds to the first authenticated owner. After server consent read-back, an incomplete account without saved server answers or a local account draft can claim it and use the existing confirmed onboarding save and entry-check invitation flow. There is no extra “Lưu kết quả khảo sát?” step in that normal flow.

Cancellation, launch/authentication failure and account changes invalidate the automatic claim. A persisted pending-authentication flag alone cannot authorize saving into an account. Completed/legacy profiles remain intact. Network/save failures preserve answers and retry uses the already claimed owner-scoped draft.

The owner subsequently clarified that the old confirmation screen must never appear, including restored drafts. Its text/buttons were removed. Internal `claimDraft` recovery now routes to the existing survey summary, displaying the actual guest choices. Its existing completion action explicitly saves; incomplete drafts offer continuation to the missing question; Back preserves the guest draft and resumes the account. Editing first claims the draft without submitting it. An established account draft takes precedence and the guest remains untouched. The direct setup-screen fallback also reuses the summary.

`SurveyService.claimGuestDraft` accepts optional expected-draft/current-generation guards, checked inside its serialized mutation after earlier queued writes. Installing a new APK does not invent live OAuth authorization for a restored draft; the existing summary action supplies the explicit save intent instead.

## Scope and validation

Builder owns service/router/setup/summary changes, the existing Google flow regression and shared reports. The existing right-hand Codex owns `test/unit/guest_claim_flow_test.dart` and independently reviews the implementation. Tests use synthetic HTTP/SDK fixtures; they do not establish real Google/Cloud acceptance.

Final checks/build/install results will be recorded after completion. Existing entry-check sync remains OFF and its migration unapplied. No Cloud migration, provider request, content import, Git commit/push or phase acceptance is part of this continuation. All earlier uncommitted entry-check work is preserved.

Independent review caught cancellation while preparing the draft and missing navigation after partial recovery; both were corrected. Loading can unmount the old summary during a real profile request, so recovery/edit captures the router and exact draft ID before awaiting and checks the authenticated account draft afterward. This preserves navigation without writing into a different account. Preliminary 69-test auth/draft regression and subsequent 23-test contract/widget run passed on their recorded revisions; final-source evidence below supersedes these preliminary counts.

Final independent contract/widget file: **25 PASS / 0 FAIL**, `flutter test --no-pub test/unit/guest_claim_flow_test.dart --reporter expanded`. This includes two delayed-profile cases that visibly render the loading route before recovering the intended partial-question/edit destination, and verifies editing causes no save RPC until explicit completion. Source review matched learner setup `e665e318…`, router `2d454e55…`, summary `b1682a2f…`, survey service `d86c5af4…`; final test SHA256 `9fc260828888dea4dc94918860f13198c0ae552fd2ba29f7d04ad2bd775dfbe1`. Reviewer released the check slot with no remaining blocking finding. Earlier fixture async/query/cleanup corrections and interrupted experimental runs are not counted as final production failures or passing evidence.

Root final regression: **122 PASS / 0 FAIL, 44s**, `flutter test --no-pub` on login_screen, authentication_state, onboarding_draft, account_switching, onboarding_six_steps, entry_check_screen and entry_check_service test files. Log: ignored `scratch/guest-claim-final-regression.log`. Whole-project analyzer initially reported five brace-style infos (three production/two independent fixture guards); only braces were added afterward, with no semantic change or redundant full test rerun.

Final whole-project `flutter analyze --no-pub`: **No issues found, 4.8s**. Formatter and scoped diff checks PASS. Braces-only final independent-test SHA256 `796dbe9c9d1157fb1d6d68a4ee737e66362ec0c080e72b7a98dd8ca3b97c2d91`. Release APK build is in progress; source fingerprint retained under ignored `scratch/guest-claim-apk-source-before.json` for post-build comparison.

## Final APK and native evidence

- Initial release build with `--no-pub` failed because the generated Android registrant referenced the old integration-test plugin. Regenerated dependency/plugin metadata with `flutter pub get --offline`, then normal `flutter build apk --release` succeeded (**15.0s Gradle**, 62.8MB). No tracked manifest/lockfile/Android changes. Source fingerprint comparison: **SOURCE_UNCHANGED**.
- Current artifact: `build/app/outputs/flutter-apk/app-release.apk`, SHA256 `7483818c8cb3e32a3334aabce915edf3dfdf0132b8863effc9f4619ca88e4361`. This replaces the older checkpoint APK and includes the saved entry-check client binding plus this continuation. Cloud sync was built with its default **OFF**.
- `adb -s emulator-5554 install -r` returned **Success**; cold launch **Status ok / Complete, 3758ms**. Session/storage retained; no logout or storage reset. Native screenshot/XML show the existing partial survey summary and **no obsolete prompt**. The missing practice-priority answer is displayed honestly, without selecting one for the owner.
- Tapped only **Tiếp tục khảo sát**: actual native screen resumes the missing practice-priority question. No answer selected and no onboarding-completion submission. This is bounded native restoration/resume evidence, not real new Google/cross-account/full-entry-check or Cloud-sync acceptance. Private captures stay in ignored scratch.
- Working-tree secret scan: **0 findings**. Final diff check PASS. No Git commit/push, Cloud migration/deployment, provider request or phase acceptance.
