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
# Every gesture below is based on the currently visible application hierarchy,
# not a coordinate from a reference screenshot. Missing/ambiguous semantics are
# a failed interaction, never a reason to tap a guessed point.
fresh_ui() {
  local file="$1"
  timeout 5 adb shell rm -f /sdcard/studydeck-smoke.xml &&
    timeout 18 adb shell uiautomator dump /sdcard/studydeck-smoke.xml >"$file.dump.txt" 2>&1 &&
    timeout 8 adb exec-out cat /sdcard/studydeck-smoke.xml >"$file"
}
ui_assert() {
  python3 - "$1" "$pixels" "$pkg" "$2" <<'PY'
import re, sys
import xml.etree.ElementTree as ET

root = ET.parse(sys.argv[1]).getroot()
width, height = map(int, sys.argv[2].split("x"))
nodes = []
for node in root.iter("node"):
    if node.get("package") != sys.argv[3]:
        continue
    bounds = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds", ""))
    if not bounds:
        continue
    x1, y1, x2, y2 = map(int, bounds.groups())
    if not (0 <= x1 < x2 <= width and 0 <= y1 < y2 <= height):
        continue
    label = " ".join((node.get("text", "") + " " + node.get("content-desc", "")).split())
    nodes.append((node, label, (x1, y1, x2, y2)))

def matches(label):
    return [item for item in nodes if item[1] == label]

def unique(items, reason):
    assert len(items) == 1, reason + f"; found {len(items)}"
    return items[0]

def tap_point(label, button=False):
    item = unique([item for item in matches(label) if
                   item[0].get("clickable") == "true" and
                   item[0].get("enabled") == "true" and
                   (not button or item[0].get("class") == "android.widget.Button")],
                  "expected unique enabled clickable " + label)
    x1, y1, x2, y2 = item[2]
    assert x2 - x1 >= 88 and y2 - y1 >= 88, "target clipped below 44dp"
    print((x1+x2)//2, (y1+y2)//2)

mode = sys.argv[4]
if mode == "cta":
    tap_point("Bắt đầu ngay", button=True)
elif mode in ("scroll-down", "scroll-up"):
    _, _, (x1, y1, x2, y2) = unique(
        [item for item in nodes if item[0].get("class") == "android.widget.ScrollView"
         and item[0].get("scrollable") == "true"], "expected one visible scrollable Welcome")
    x = (x1+x2)//2
    top = y1 + (y2-y1)//5
    bottom = y2 - (y2-y1)//5
    print(x, bottom if mode == "scroll-down" else top,
          x, top if mode == "scroll-down" else bottom)
elif mode in ("consent", "close"):
    # Flutter merges the disabled OutlinedButton.icon with the Google image
    # node on Android API 34. Its live role in APK #39 was ImageView,
    # not Button. Match only those roles, separately from the title.
    google, _, (x1, y1, x2, y2) = unique(
        [item for item in matches("Tiếp tục với Google")
         if item[0].get("class") in ("android.widget.Button", "android.widget.ImageView")],
        "Google control not found")
    assert google.get("enabled") == "false" and google.get("clickable") == "false", \
        "Google must be disabled before consent"
    assert x2 - x1 >= 88 and y2 - y1 >= 88, "Google control clipped below 44dp"
    title, _, _ = unique([item for item in matches("Tiếp tục với Google")
                          if item[0].get("class") == "android.view.View"],
                         "missing or ambiguous login title")
    assert title.get("enabled") == "true" and title.get("clickable") == "false", \
        "login title is not static"
    for label in ("Đồng ý với chính sách bảo mật và điều khoản sử dụng",
                  "Xác nhận điều kiện độ tuổi đăng ký"):
        checkbox, _, _ = unique([item for item in matches(label)
                                  if item[0].get("checkable") == "true"],
                                 "missing consent checkbox " + label)
        assert checkbox.get("checked") == "false" and checkbox.get("enabled") == "true", \
            "expected enabled, unchecked consent checkbox: " + label
    if mode == "close":
        tap_point("Đóng")
    else:
        print("Observed Google consent title, both unchecked choices and disabled Google button.")
elif mode == "welcome":
    assert not matches("Tiếp tục với Google"), "consent is still visible"
    assert any("Học tiếng Anh theo cách của bạn" in label for _, label, _ in nodes), \
        "welcome header not visible"
    assert any("Ghi nhớ từ vựng hiệu quả" in label for _, label, _ in nodes), \
        "welcome learning tile not visible"
    print("Observed Welcome again with no Google consent.")
else:
    sys.exit("unknown UI assertion: " + mode)
PY
}
assert_png() {
  python3 - "$1" "$pixels" <<'PY'
import struct, sys
from pathlib import Path
data = Path(sys.argv[1]).read_bytes()
assert data[:8] == b"\x89PNG\r\n\x1a\n", "screenshot is not PNG"
assert struct.unpack(">II", data[16:24]) == tuple(map(int, sys.argv[2].split("x"))), "wrong screenshot dimensions"
print("Verified actual emulator screenshot:", sys.argv[1])
PY
}
capture_interaction_frame() {
  local name="$1"
  timeout 10 adb exec-out screencap -p >"$output/$name.png"
  assert_png "$output/$name.png"
  timeout 10 adb shell pidof "$pkg" | tr -d '\r' >"$output/pid-$name.txt"
  timeout 15 adb shell dumpsys activity activities >"$output/activity-$name.txt"
  grep -Eq '^[0-9]+([[:space:]]+[0-9]+)*[[:space:]]*$' "$output/pid-$name.txt"
  grep -E 'topResumedActivity|mResumedActivity' "$output/activity-$name.txt" | grep -Fq "$pkg/"
}

for viewport in 320x640 390x844; do
  case "$viewport" in
    320x640) pixels=640x1280 ;;
    390x844) pixels=780x1688 ;;
  esac
  adb shell am force-stop "$pkg"
  adb shell wm size "$pixels"
  adb shell wm density 320
  # am start -W is merely the framework's bounded first-display wait. A timeout
  # is retained verbatim; it is not a pass and does not skip the actual UI gate.
  # Explicit launch errors, unlike slow display, are immediately fatal.
  set +e
  timeout 35 adb shell am start -W -n "$activity" | tr -d '\r' | tee "$output/start-$viewport.txt"
  launch_status=${PIPESTATUS[0]}
  set -e
  printf 'launch_exit=%s\n' "$launch_status" >>"$output/start-$viewport.txt"
  if grep -Eiq 'Error:|Exception|Permission Denial|Activity class .* does not exist' "$output/start-$viewport.txt"; then
    capture_diagnostics "launch-$viewport"
    exit 1
  fi
  if ! { [[ "$launch_status" == 0 ]] && grep -Fxq 'Status: ok' "$output/start-$viewport.txt"; } &&
     ! grep -Fxq 'Status: timeout' "$output/start-$viewport.txt" && [[ "$launch_status" != 124 ]]; then
    capture_diagnostics "launch-$viewport"
    exit 1
  fi

  # Require the installed process, correct foreground, and actual visible
  # onboarding semantics, not simply an app window or a splash PNG. Header
  # and first tile are above the fold at both tested sizes. XML is retained
  # together with each screenshot; the interactive flow follows this gate.
  deadline=$((SECONDS + 150))
  observed=0
  while (( SECONDS < deadline )); do
    if ! kill -0 "$emulator_pid" 2>/dev/null; then
      break
    fi
    timeout 10 adb shell pidof "$pkg" | tr -d '\r' >"$output/pid-$viewport.txt" || true
    timeout 10 adb shell dumpsys activity activities | tr -d '\r' >"$output/activity-$viewport.txt" || true
    if [[ -s "$output/pid-$viewport.txt" ]] &&
       grep -E 'topResumedActivity|mResumedActivity' "$output/activity-$viewport.txt" | grep -Fq "$pkg/"; then
      # Delete stale XML on the device first. A failed dump must not reuse
      # evidence from the prior viewport or prior attempt.
      if timeout 5 adb shell rm -f /sdcard/studydeck-smoke.xml &&
         timeout 18 adb shell uiautomator dump /sdcard/studydeck-smoke.xml >"$output/uiautomator-$viewport.txt" 2>&1 &&
         timeout 8 adb exec-out cat /sdcard/studydeck-smoke.xml >"$output/onboarding-$viewport.xml" &&
         python3 - "$output/onboarding-$viewport.xml" "$pixels" "$pkg" <<'PY'
import re, sys
import xml.etree.ElementTree as ET

try:
    root = ET.parse(sys.argv[1]).getroot()
except (OSError, ET.ParseError):
    sys.exit(1)
width, height = map(int, sys.argv[2].split("x"))
labels = []
for node in root.iter("node"):
    if node.get("package") != sys.argv[3]:
        continue
    bounds = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds", ""))
    if not bounds:
        continue
    x1, y1, x2, y2 = map(int, bounds.groups())
    if not (0 <= x1 < x2 <= width and 0 <= y1 < y2 <= height):
        continue
    labels.append(" ".join((node.get("text", "") + " " + node.get("content-desc", "")).split()))
assert any("Học tiếng Anh theo cách của bạn" in label for label in labels), "welcome header not visible"
assert any("Ghi nhớ từ vựng hiệu quả" in label for label in labels), "welcome learning tile not visible"
print("Observed onboarding header and learning tile in live Android accessibility tree.")
PY
      then
        observed=1
        break
      fi
    fi
    sleep 3
  done
  if [[ "$observed" != 1 ]]; then
    capture_diagnostics "$viewport"
    echo "No confirmed onboarding frame at $viewport within bounded startup wait." >&2
    exit 1
  fi
  # Capture the successful frame immediately; these required evidence calls
  # must succeed. Best-effort diagnostics above are never acceptance proof.
  timeout 10 adb exec-out screencap -p >"$output/screenshot-$viewport.png"
  timeout 10 adb shell pidof "$pkg" | tr -d '\r' >"$output/pid-$viewport.txt"
  timeout 15 adb shell dumpsys activity activities >"$output/activity-$viewport.txt"
  timeout 20 adb logcat -d -v threadtime -b main -b system -b crash -b events >"$output/logcat-$viewport.txt"
  timeout 15 adb logcat -d -b crash >"$output/crash-$viewport.log"
  timeout 15 adb shell dumpsys activity processes >"$output/processes-$viewport.txt" 2>&1 || true
  timeout 15 adb shell dumpsys activity lastanr >"$output/lastanr-$viewport.txt" 2>&1 || true
  # Re-check foreground/process on the captured frame, then validate the
  # actual screenshot. On timeout or failure, diagnostic PNG keeps its own
  # name and is never mislabeled as a passed onboarding frame.
  grep -Eq '^[0-9]+([[:space:]]+[0-9]+)*[[:space:]]*$' "$output/pid-$viewport.txt"
  grep -E 'topResumedActivity|mResumedActivity' "$output/activity-$viewport.txt" | grep -Fq "$pkg/"
  cp "$output/screenshot-$viewport.png" "$output/onboarding-$viewport.png"
  python3 - "$output/onboarding-$viewport.png" "$pixels" <<'PY'
import struct, sys
from pathlib import Path
data = Path(sys.argv[1]).read_bytes()
assert data[:8] == b"\x89PNG\r\n\x1a\n", "screenshot is not PNG"
assert struct.unpack(">II", data[16:24]) == tuple(map(int, sys.argv[2].split("x"))), "wrong screenshot dimensions"
print("Verified actual emulator screenshot:", sys.argv[1])
PY
  # App-specific fatal/ANR detection. Logcat buffers are not cleared between
  # viewports: a fatal startup event in either viewport invalidates the run.
  if grep -Fq "Process: $pkg," "$output/crash-$viewport.log" ||
     grep -Fq "ANR in $pkg" "$output/logcat-$viewport.txt" ||
     grep -E 'am_anr.*[,[:space:]]com[.]example[.]studydeck_ai[,[:space:]]' "$output/logcat-$viewport.txt"; then
    echo 'App process crash or ANR detected' >&2
    exit 1
  fi
  # Require a real Welcome -> consent transition. At a compact viewport
  # the CTA is below the fold: scroll only from the measured ScrollView.
  cta_point=""
  for attempt in $(seq 1 4); do
    cta_xml="$output/cta-$viewport-$attempt.xml"
    if fresh_ui "$cta_xml"; then
      if cta_point="$(ui_assert "$cta_xml" cta 2>"$cta_xml.assert.txt")"; then
        break
      fi
      if swipe="$(ui_assert "$cta_xml" scroll-down 2>>"$cta_xml.assert.txt")"; then
        read -r sx sy ex ey <<<"$swipe"
        timeout 10 adb shell input swipe "$sx" "$sy" "$ex" "$ey" 450
      fi
    fi
    sleep 2
  done
  test -n "$cta_point"
  read -r tap_x tap_y <<<"$cta_point"
  printf 'Welcome CTA: live XML coordinates %s,%s\n' "$tap_x" "$tap_y" | tee "$output/cta-$viewport.txt"
  capture_interaction_frame "cta-$viewport"
  timeout 10 adb shell input tap "$tap_x" "$tap_y"
  consent_observed=0
  for attempt in $(seq 1 4); do
    consent_xml="$output/consent-$viewport-$attempt.xml"
    if fresh_ui "$consent_xml" &&
       ui_assert "$consent_xml" consent >"$consent_xml.assert.txt" 2>&1; then
      consent_observed=1
      break
    fi
    sleep 2
  done
  test "$consent_observed" = 1
  cat "$consent_xml.assert.txt"
  capture_interaction_frame "consent-$viewport"
  # Never accept either choice or tap Google. Exercise the X at the smaller
  # viewport, and the OS Back action at the larger viewport.
  if [[ "$viewport" == 320x640 ]]; then
    close_point="$(ui_assert "$consent_xml" close)"
    read -r tap_x tap_y <<<"$close_point"
    printf 'Close consent: live XML coordinates %s,%s\n' "$tap_x" "$tap_y" | tee "$output/close-$viewport.txt"
    timeout 10 adb shell input tap "$tap_x" "$tap_y"
  else
    timeout 10 adb shell input keyevent KEYCODE_BACK
  fi
  returned=0
  for attempt in $(seq 1 4); do
    returned_xml="$output/returned-$viewport-$attempt.xml"
    if fresh_ui "$returned_xml"; then
      if ui_assert "$returned_xml" welcome >"$returned_xml.assert.txt" 2>&1; then
        returned=1
        break
      fi
      # Verify it's the scrolled Welcome (not a failed dismissal) before
      # restoring the header. Never swipe unknown or consent screens.
      if ui_assert "$returned_xml" cta >/dev/null 2>>"$returned_xml.assert.txt" &&
         swipe="$(ui_assert "$returned_xml" scroll-up 2>>"$returned_xml.assert.txt")"; then
        read -r sx sy ex ey <<<"$swipe"
        timeout 10 adb shell input swipe "$sx" "$sy" "$ex" "$ey" 450
      fi
    fi
    sleep 2
  done
  test "$returned" = 1
  cat "$returned_xml.assert.txt"
  capture_interaction_frame "returned-$viewport"
  test "$(adb shell settings get global airplane_mode_on | tr -d '\r')" = 1
  # Refresh the original crash/ANR evidence after every interaction. Preserve
  # the startup logs independently so no interaction can overwrite a fault.
  timeout 20 adb logcat -d -v threadtime -b main -b system -b crash -b events >"$output/logcat-interaction-$viewport.txt"
  timeout 15 adb logcat -d -b crash >"$output/crash-interaction-$viewport.log"
  if grep -Fq "Process: $pkg," "$output/crash-interaction-$viewport.log" ||
     grep -Fq "ANR in $pkg" "$output/logcat-interaction-$viewport.txt" ||
     grep -E 'am_anr.*[,[:space:]]com[.]example[.]studydeck_ai[,[:space:]]' "$output/logcat-interaction-$viewport.txt"; then
    echo 'App process crash or ANR detected during interaction' >&2
    exit 1
  fi
done
adb shell am force-stop "$pkg"
printf 'Android API 34 x86_64; install, cold start, foreground, visible Welcome header/tile, live CTA tap, Google consent disabled/unchecked, dismissal and return, no observed app fatal/ANR and 320/390 dp screenshots passed. Offline; no Google sign-in, mic, TTS or real-device verification.\n' | tee "$output/result.txt"
