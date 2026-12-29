#!/usr/bin/env bash
# Boot isolated API34 emulator and exercise the synthetic document fixture APK.
# No Google sign-in, learner submission, user files, or production requests.
set -euo pipefail
apk="${1:?path to verified APK required}"
output="${2:?evidence output directory required}"
pkg=com.example.studydeck_ai
activity="$pkg/.MainActivity"
image='system-images;android-34;google_apis;x86_64'
test -s "$apk"
mkdir -p "$output"
test -e /dev/kvm
sudo chmod 666 /dev/kvm
# Hosted runners expose ANDROID_HOME but do not guarantee the CLI binaries
# are on PATH. Resolve both from the actual installed SDK, not a guessed
# external download or runner action.
export PATH="$ANDROID_HOME/platform-tools:$PATH"
if [[ -x "${JAVA_HOME_17_X64:-}/bin/java" ]]; then
  export JAVA_HOME="$JAVA_HOME_17_X64"
  export PATH="$JAVA_HOME/bin:$PATH"
fi
sdkmanager_path="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
if [[ ! -x "$sdkmanager_path" ]]; then
  sdkmanager_path="$(find -L "$ANDROID_HOME/cmdline-tools" -type f -name sdkmanager | sort -V | tail -n 1)"
fi
avdmanager_path="$(dirname "$sdkmanager_path")/avdmanager"
test -x "$sdkmanager_path"
test -x "$avdmanager_path"
test -x "$ANDROID_HOME/platform-tools/adb"
"$sdkmanager_path" --install emulator "$image"
# The hosted runner's AVD manager and emulator used different default homes.
# Pin both to one fresh absolute directory and verify the descriptor is visible.
export ANDROID_AVD_HOME="$(mktemp -d "${RUNNER_TEMP:-/tmp}/studydeck-avd.XXXXXX")"
export ANDROID_USER_HOME="$ANDROID_AVD_HOME/user"
export ANDROID_EMULATOR_HOME="$ANDROID_USER_HOME"
mkdir -p "$ANDROID_USER_HOME"
echo no | "$avdmanager_path" create avd --force --name studydeck_document_eval --package "$image" -p "$ANDROID_AVD_HOME/studydeck_document_eval.avd"
"$avdmanager_path" list avd | tee "$output/avd-list.txt"
test -s "$ANDROID_AVD_HOME/studydeck_document_eval.ini"
"$ANDROID_HOME/emulator/emulator" -list-avds | tee "$output/emulator-avds.txt"
grep -Fxq studydeck_document_eval "$output/emulator-avds.txt"
"$ANDROID_HOME/emulator/emulator" -avd studydeck_document_eval -port 5554 -no-window -no-audio -no-snapshot -no-boot-anim -gpu swiftshader_indirect >"$output/emulator.log" 2>&1 &
emulator_pid=$!
export ANDROID_SERIAL=emulator-5554
# Diagnostics run even if boot, install, launch, or a viewport assertion fails.
capture_diagnostics() {
  local suffix="$1"
  timeout 20 adb logcat -d -v threadtime -b main -b system -b crash -b events >"$output/logcat-$suffix.txt" 2>&1 || true
  timeout 15 adb logcat -d -b crash >"$output/crash-$suffix.log" 2>&1 || true
  timeout 15 adb shell dumpsys activity activities >"$output/activity-$suffix.txt" 2>&1 || true
  timeout 15 adb shell dumpsys activity processes >"$output/processes-$suffix.txt" 2>&1 || true
  timeout 15 adb shell dumpsys activity lastanr >"$output/lastanr-$suffix.txt" 2>&1 || true
  timeout 10 adb shell pidof "$pkg" >"$output/pid-$suffix.txt" 2>&1 || true
  timeout 10 adb exec-out screencap -p >"$output/screenshot-$suffix.png" 2>/dev/null || true
}
cleanup() {
  local status=$?
  trap - EXIT
  if (( status != 0 )); then
    capture_diagnostics failure
  fi
  adb -s emulator-5554 emu kill >/dev/null 2>&1 || true
  kill "$emulator_pid" >/dev/null 2>&1 || true
  exit "$status"
}
trap cleanup EXIT
# Detect a dead emulator immediately instead of waiting for ADB until timeout.
for attempt in $(seq 1 180); do
  if ! kill -0 "$emulator_pid" 2>/dev/null; then
    cat "$output/emulator.log" >&2
    exit 1
  fi
  if [[ "$(adb get-state 2>/dev/null || true)" == device &&
        "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)" == 1 ]]; then
    break
  fi
  sleep 2
done
test "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1
adb shell input keyevent 82
adb shell cmd connectivity airplane-mode enable
adb shell svc wifi disable
adb shell svc data disable
test "$(adb shell settings get global airplane_mode_on | tr -d '\r')" = 1
adb install "$apk" | tee "$output/install.txt"
grep -Fxq Success "$output/install.txt"
adb logcat -c -b crash
python3 tool/test_private_document_android_emulator.py "$output"
capture_diagnostics completed
