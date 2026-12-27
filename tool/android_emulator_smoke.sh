#!/usr/bin/env bash
# Boot an isolated Android emulator and exercise the exact supplied CI APK.
# No Google sign-in, learner submission, or production service request.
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
echo no | "$avdmanager_path" create avd --force --name studydeck_smoke --package "$image" -p "$ANDROID_AVD_HOME/studydeck_smoke.avd"
"$avdmanager_path" list avd | tee "$output/avd-list.txt"
test -s "$ANDROID_AVD_HOME/studydeck_smoke.ini"
"$ANDROID_HOME/emulator/emulator" -list-avds | tee "$output/emulator-avds.txt"
grep -Fxq studydeck_smoke "$output/emulator-avds.txt"
"$ANDROID_HOME/emulator/emulator" -avd studydeck_smoke -port 5554 -no-window -no-audio -no-snapshot -no-boot-anim -gpu swiftshader_indirect >"$output/emulator.log" 2>&1 &
emulator_pid=$!
export ANDROID_SERIAL=emulator-5554
cleanup() {
  adb -s emulator-5554 emu kill >/dev/null 2>&1 || true
  kill "$emulator_pid" >/dev/null 2>&1 || true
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
for viewport in 320x640 390x844; do
  case "$viewport" in
    320x640) pixels=640x1280 ;;
    390x844) pixels=780x1688 ;;
  esac
  adb shell am force-stop "$pkg"
  adb shell wm size "$pixels"
  adb shell wm density 320
  adb shell am start -W -n "$activity" | tr -d '\r' | tee "$output/start-$viewport.txt"
  grep -Fxq 'Status: ok' "$output/start-$viewport.txt"
  sleep 8
  test -n "$(adb shell pidof "$pkg" | tr -d '\r')"
  adb shell dumpsys activity activities | tr -d '\r' >"$output/activity-$viewport.txt"
  grep -E 'topResumedActivity|mResumedActivity' "$output/activity-$viewport.txt" | grep -Fq "$pkg/"
  adb exec-out screencap -p >"$output/onboarding-$viewport.png"
  python3 - "$output/onboarding-$viewport.png" "$pixels" <<'PY'
import struct, sys
from pathlib import Path
data = Path(sys.argv[1]).read_bytes()
assert data[:8] == b"\x89PNG\r\n\x1a\n", "screenshot is not PNG"
assert struct.unpack(">II", data[16:24]) == tuple(map(int, sys.argv[2].split("x"))), "wrong screenshot dimensions"
print("Verified actual emulator screenshot:", sys.argv[1])
PY
done
adb logcat -d -b crash >"$output/crash.log"
if grep -Fq "Process: $pkg," "$output/crash.log"; then
  echo 'App process crash detected' >&2
  exit 1
fi
adb shell am force-stop "$pkg"
printf 'Android API 34 x86_64; install, cold start, foreground, no app fatal and 320/390 dp screenshots passed. Offline; no Google, mic, TTS or real-device verification.\n' | tee "$output/result.txt"
