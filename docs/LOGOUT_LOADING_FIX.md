# Logout loading fix — 2026-12-18

Owner reported a loading card after logout. Source routed signed-out events into
the generic profile initialization flow, which awaited presentation-cache cleanup
before switching to guest. A controlled delayed-cache regression reproduced
SetupStatus.loading instead of guest without an extra manual refresh.

After the SDK ends the session, LearnerSetup now immediately invalidates old
async work, clears account presentation/survey session state and selects guest.
Cache cleanup continues in the background. Explicit logout routes to Welcome;
expired/revoked sessions keep the reauthentication distinction. No survey save,
profile write or learning-history deletion is introduced.

The regression checks navigation and unchanged profile-read, survey-write and
consent-write counters. This establishes the reproduced local failure, not the
exact timing/cause of the owner's device screenshot. Final auth/login regression
67 PASS (29s), whole analyzer clean (31.5s), format/diff checks PASS.
Initial regression compile was blocked by concurrent listening edits; peer fixed
its obsolete exception type before the failing reproduction and passing rerun.
No Cloud/Git or phase acceptance in this task. Native build/install receipt below.

Debug APK built successfully (261.6s), installed with adb install -r on
emulator-5554 preserving storage. First cold start timed out (17839ms); later
pidof and topResumedActivity confirm the app foreground, repeat am start Status
ok (326ms). Native logout traversal remains unverified. This build also contains
the peer's stable, separately authorized listening source changes; it does not
establish native acceptance for those features.
