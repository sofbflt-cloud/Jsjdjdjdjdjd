#!/usr/bin/env bash
# Android emulator verification entrypoint.
# Invoke this file as one command from android-emulator-runner so multiline
# shell blocks are interpreted by Bash as a single script (not line-by-line sh).
set -euo pipefail

mkdir -p emulator-smoke/runtime

adb wait-for-device
api_level="$(adb shell getprop ro.build.version.sdk | tr -d '\r')"
abi="$(adb shell getprop ro.product.cpu.abi | tr -d '\r')"
resolution="$(adb shell wm size | tail -n 1 | tr -d '\r')"
density="$(adb shell wm density | tail -n 1 | tr -d '\r')"

{
  printf 'API level: %s\n' "$api_level"
  printf 'ABI: %s\n' "$abi"
  printf 'Resolution: %s\n' "$resolution"
  printf 'Density: %s\n' "$density"
} | tee emulator-smoke/device-config.txt

test "$api_level" -eq 34
test "$abi" = "x86_64"

# Validate the universal package first, then exercise the x86_64 split.
adb install release/RAFIQAK-Android.apk
adb shell am start -W -n com.saip.awan/.MainActivity
for attempt in $(seq 1 30); do
  if adb shell pidof com.saip.awan >/dev/null 2>&1; then
    break
  fi
  sleep 1
done
test -n "$(adb shell pidof com.saip.awan)"
adb shell am force-stop com.saip.awan
adb uninstall com.saip.awan

python3 tools/android_emulator_smoke.py \
  --previous-apk "$RUNNER_TEMP/previous-apk/RAFIQAK-Android-x86_64-previous.apk" \
  --current-apk release/RAFIQAK-Android-x86_64.apk \
  --output emulator-smoke/runtime
