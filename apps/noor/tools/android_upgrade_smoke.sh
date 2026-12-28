#!/usr/bin/env bash
# Upgrade-install smoke test for the release APK.
# Keep the complete test in one Bash process: android-emulator-runner may
# execute multiline script entries in separate shells.
set -Eeuo pipefail

readonly RUNNER_TMP="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
readonly EVIDENCE="${RUNNER_TMP}/rafeeqak-android-qa"
readonly PREVIOUS_APK="${RUNNER_TMP}/RAFIQAK-Android-previous.apk"
readonly RELEASE_APK="apps/noor/build/app/outputs/flutter-apk/app-x86_64-release.apk"
readonly DEVICE="${ANDROID_SERIAL:-emulator-5554}"
readonly PREVIOUS_APK_URL="https://github.com/sofbflt-cloud/Jsjdjdjdjdjd/releases/download/rafeeqak-v1.2.0-ci.96/RAFIQAK-Android-x86_64.apk"

mkdir -p "${EVIDENCE}"
test -s "${RELEASE_APK}"

adb start-server >/dev/null

# The emulator can briefly report "offline" while Android finishes booting.
# Treat that as a transient state rather than failing the test immediately.
boot_complete=0
for attempt in $(seq 1 120); do
  device_state="$(adb -s "${DEVICE}" get-state 2>/dev/null || true)"
  if [[ "${device_state}" == "device" ]]; then
    boot_state="$(adb -s "${DEVICE}" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)"
    if [[ "${boot_state}" == "1" ]]; then
      boot_complete=1
      break
    fi
  fi
  sleep 2
done

if [[ "${boot_complete}" -ne 1 ]]; then
  echo "Android emulator did not become ready within 240 seconds."
  adb devices -l > "${EVIDENCE}/devices.txt" 2>&1 || true
  exit 1
fi

curl --fail --location --retry 5 --retry-all-errors --retry-delay 2 \
  "${PREVIOUS_APK_URL}" --output "${PREVIOUS_APK}"
test -s "${PREVIOUS_APK}"

adb -s "${DEVICE}" install "${PREVIOUS_APK}" 2>&1 | tee "${EVIDENCE}/previous-install.txt"
adb -s "${DEVICE}" install -r "${RELEASE_APK}" 2>&1 | tee "${EVIDENCE}/update-install.txt"

adb -s "${DEVICE}" shell am force-stop com.saip.awan
adb -s "${DEVICE}" logcat -c
adb -s "${DEVICE}" shell monkey -p com.saip.awan -c android.intent.category.LAUNCHER 1 2>&1 | tee "${EVIDENCE}/launch.txt"

sleep 12
pid="$(adb -s "${DEVICE}" shell pidof com.saip.awan | tr -d '\r')"
if [[ -z "${pid}" ]]; then
  adb -s "${DEVICE}" logcat -d -t 4000 > "${EVIDENCE}/logcat.txt" 2>&1 || true
  echo "The app process did not remain alive after launch."
  exit 1
fi

printf 'PID=%s\n' "${pid}" | tee "${EVIDENCE}/process.txt"
adb -s "${DEVICE}" shell dumpsys activity activities > "${EVIDENCE}/activities.txt"
adb -s "${DEVICE}" logcat -d -t 4000 > "${EVIDENCE}/logcat.txt"

if grep -E 'FATAL EXCEPTION|Process: com\.saip\.awan' "${EVIDENCE}/logcat.txt"; then
  echo "AndroidRuntime fatal exception detected after launch."
  exit 1
fi

adb -s "${DEVICE}" shell screencap -p /sdcard/rafeeqak-dashboard.png
adb -s "${DEVICE}" pull /sdcard/rafeeqak-dashboard.png "${EVIDENCE}/dashboard.png"
echo "Previous APK installed, release updated over it, and app process remained alive."
