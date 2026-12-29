#!/usr/bin/env bash
# Dedicated real Android emulator integration fixture; no learner account, no
# cloud/provider calls. Host may fetch pinned SDK/build deps; emulator offline.
set -euo pipefail
out="${1:?evidence output directory required}"
mkdir -p "$out"
test -e /dev/kvm
sudo chmod 666 /dev/kvm
export PATH="$ANDROID_HOME/platform-tools:$PATH"
if [[ -x "${JAVA_HOME_17_X64:-}/bin/java" ]]; then
  export JAVA_HOME="$JAVA_HOME_17_X64"
  export PATH="$JAVA_HOME/bin:$PATH"
fi
flutter --version >"$out/flutter-version.txt"
git rev-parse HEAD >"$out/source-revision.txt"
image='system-images;android-34;google_apis;x86_64'
sdkmanager_path="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
if [[ ! -x "$sdkmanager_path" ]]; then
  sdkmanager_path="$(find -L "$ANDROID_HOME/cmdline-tools" -type f -name sdkmanager | sort -V | tail -n 1)"
fi
avdmanager_path="$(dirname "$sdkmanager_path")/avdmanager"
test -x "$sdkmanager_path"
test -x "$avdmanager_path"
"$sdkmanager_path" --install emulator "$image"
export ANDROID_AVD_HOME="$(mktemp -d "${RUNNER_TEMP:-/tmp}/studydeck-cefr-avd.XXXXXX")"
export ANDROID_USER_HOME="$ANDROID_AVD_HOME/user"
export ANDROID_EMULATOR_HOME="$ANDROID_USER_HOME"
mkdir -p "$ANDROID_USER_HOME"
echo no | "$avdmanager_path" create avd --force --name studydeck_cefr_fixture --package "$image" -p "$ANDROID_AVD_HOME/studydeck_cefr_fixture.avd"
"$ANDROID_HOME/emulator/emulator" -list-avds | tee "$out/avd-list.txt"
grep -Fxq studydeck_cefr_fixture "$out/avd-list.txt"
"$ANDROID_HOME/emulator/emulator" -avd studydeck_cefr_fixture -port 5554 -no-window -no-audio -no-snapshot -no-boot-anim -gpu swiftshader_indirect >"$out/emulator.log" 2>&1 &
emulator_pid=$!
export ANDROID_SERIAL=emulator-5554
cleanup() {
  local status=$?
  trap - EXIT
  if (( status != 0 )); then
    timeout 20 adb logcat -d -v threadtime -b main -b system -b crash >"$out/failure-logcat.txt" 2>&1 || true
  fi
  adb emu kill >/dev/null 2>&1 || true
  kill "$emulator_pid" >/dev/null 2>&1 || true
  exit "$status"
}
trap cleanup EXIT
for attempt in $(seq 1 180); do
  if ! kill -0 "$emulator_pid" 2>/dev/null; then cat "$out/emulator.log" >&2; exit 1; fi
  if [[ "$(adb get-state 2>/dev/null || true)" == device &&
        "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)" == 1 ]]; then
    break
  fi
  sleep 2
done
test "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1
test "$(adb shell getprop ro.build.version.sdk | tr -d '\r')" = 34
adb shell input keyevent 82
adb shell cmd connectivity airplane-mode enable
adb shell svc wifi disable
adb shell svc data disable
test "$(adb shell settings get global airplane_mode_on | tr -d '\r')" = 1
adb shell wm size 780x1688
adb shell wm density 320
{
  adb shell getprop ro.build.version.sdk
  adb shell getprop ro.product.model
  adb shell wm size
  adb shell wm density
  adb shell settings get global airplane_mode_on
} | tr -d '\r' >"$out/android-device.txt"
flutter devices --machine >"$out/flutter-devices.json"
python3 - "$out/flutter-devices.json" <<'PY'
import json, sys
devices = json.load(open(sys.argv[1]))
assert any(d.get("id") == "emulator-5554" and
           d.get("targetPlatform", "").startswith("android") for d in devices), devices
PY
# This is an Android instrumented integration target, not a host or browser
# widget test. No live Supabase/auth credentials supplied.
flutter test --no-pub -d emulator-5554 integration_test/cefr_android_grading_test.dart --reporter expanded 2>&1 | tee "$out/android-integration.log"
python3 - "$out/android-integration.log" "$out/summary.json" <<'PY'
import json, re, sys
text = open(sys.argv[1], encoding="utf-8", errors="replace").read()
rows = [json.loads(m) for m in re.findall(r"CEFR_ANDROID_ROUND (\{[^\n]+\})", text)]
reports = [json.loads(m) for m in re.findall(r"CEFR_ANDROID_SUMMARY (\{[^\n]+\})", text)]
assert len(rows) == 6 and len(reports) == 1, "Missing or ambiguous Android evidence"
report = reports[0]
assert report["platform"] == "android", report
assert report["rounds"] == rows, report
assert report["questionsChecked"] == report["classificationMatches"] == 30, report
assert report["expectedCorrectChoices"] == report["observedCorrectFeedback"] == 15, report
assert report["scoreReceiptRouteChecks"] == 6 and not report["learnerProficiencyMeasurement"], report
assert [r["levelRoute"] for r in rows] == ["A1", "A2", "B1", "B2", "C1", "C2"], rows
assert [r["oracleCorrect"] for r in rows] == [5, 4, 3, 2, 1, 0], rows
assert all(r["answered"] == 5 and r["classificationMatches"] == 5 and
           r["oracleCorrect"] == r["observedCorrectFeedback"] == r["observedReceiptCorrect"] and
           r["receiptSourceMatch"] and r["backRoutePassed"] for r in rows), rows
with open(sys.argv[2], "w", encoding="utf-8") as f:
    json.dump(report, f, ensure_ascii=False, indent=2)
print("Native Android grading evidence verified: 30/30 classifications; 6/6 score/receipt/back routes.")
PY
