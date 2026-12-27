# Android local StudyDeck reminder

The learner opens Settings → Nhắc nhở học tập, selects a local wall-clock hour
and minute, and explicitly enables one approximate daily notification. Android
may delay alarms because of Doze, battery saver or manufacturer restrictions.
There is no exact alarm or full-screen permission; Android 13+ asks for the
notification runtime permission only on that explicit action. Denied permission
or disabled notification channels do not become a successful opt-in. A web
browser or another platform displays that background reminders are not
supported. No provider, backend or Supabase config is involved.

Native Android uses an inexact `AlarmManager` RTC wakeup with an explicit
non-exported receiver; a second non-exported receiver restores the opted-in
schedule after reboot, clock/timezone change or app update. It calculates the
next civil-date time, not a fixed 24-hour duration, and suppresses stale/duplicate
deliveries. The only notification is generic (no learner name or study history).
The alarm state is in app-private no-backup storage and identifies an owner only
by a domain-separated opaque hash. Observed UserScope logout/switch (including same-owner
relogin) clears the prior opt-in and cancels its alarm/notification. A remote
auth revocation while the app is not running cannot be observed until the app
opens again; the local notification is generic. Android force-stop can suppress
alarms until the app is opened again. No claim of exact delivery.

References: [Android scheduled alarms](https://developer.android.com/develop/background-work/services/alarms),
[Android notification permission](https://developer.android.com/develop/ui/compose/notifications/notification-permission),
[manifest broadcast exceptions](https://developer.android.com/develop/background-work/background-tasks/broadcasts/broadcast-exceptions),
[Flutter platform channels](https://docs.flutter.dev/platform-integration/platform-channels).

## Tests and device acceptance

- Flutter service/channel fixtures: read, explicit permission denial/grant,
  schedule/update/cancel, guest, scope changes/stale async, unsupported platform.
- Flutter widget fixtures at mobile 320/390 dp light/dark with 150% text:
  chooser, explicit enable/deny, save/disable, error/retry, guest, unsupported.
- Native Kotlin unit tests: next local time, same-date dedup/late delivery,
  DST gap, timezone change, owner generation reset and stale alarm identity. Android debug workflow compiles/tests/builds the APK and checks the seven native test results.

These are fixtures + a build, not proof of actual device alarm delivery. On an
authorized Android QA device/account: confirm passive settings open does not show
a permission dialog; choose a time a few minutes ahead and deny once (stays off);
explicitly enable/grant, leave the app, wait for the approximate notification;
tap to open StudyDeck; disable then verify no further alarm; verify reboot and
timezone changes reschedule; switch/logout and confirm old opt-in is cleared.
Physical-device/OS permission behavior is reported separately from CI.
