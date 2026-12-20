#!/bin/bash
# This script only drives an explicitly selected virtual Android device.
set -euo pipefail
cd "$(dirname "$0")/.."
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
: "${ANDROID_SERIAL:?Select a dedicated AVD by setting ANDROID_SERIAL=emulator-PORT}"
[[ "$ANDROID_SERIAL" =~ ^emulator-[0-9]+$ ]] || { echo "Refusing a physical device." >&2; exit 2; }
device() { adb -s "$ANDROID_SERIAL" "$@"; }
[[ "$(device shell getprop ro.kernel.qemu | tr -d '\r')" == 1 ]] || { echo "No emulator selected." >&2; exit 2; }
flags=()
case "${1:-}" in
    "") ;;
    --virtual-camera) flags=(-e live yes -e scan yes -e record yes) ;;
    *) echo "Usage: $0 [--virtual-camera]" >&2; exit 2 ;;
esac
mkdir -p test-results
scripts/test-wifi.sh
if [[ "${1:-}" == --virtual-camera ]]; then
    device shell dumpsys package com.innoiso.deskglide | grep 'android.permission.CAMERA: granted=true' >/dev/null || {
        echo "Allow Camera in DeskGlide on the virtual scene AVD first." >&2; exit 2;
    }
fi
runner=com.innoiso.deskglide.test/androidx.test.runner.AndroidJUnitRunner
log=test-results/emulator-instrumentation.txt
device shell am instrument --user 0 -w -e export yes ${flags[@]+"${flags[@]}"} "$runner" | tee "$log"
grep -q '^OK (' "$log"
grep -q 'Local Downloads export verified' "$log"

# Exercise a narrow phone without resetting a pre-existing display override.
old="$(device shell wm size | tr -d '\r' | awk '/Override size/ {print $NF}')"
density="$(device shell wm density | tr -d '\r' | awk '/density/ {dpi=$NF} END {print dpi}')"
[[ "$density" =~ ^[0-9]+$ && "$density" -gt 0 ]] || exit 2
restore() { device shell wm size "${old:-reset}" >/dev/null; }
trap restore EXIT
device shell wm size "$((2*density))x$((568*density/160))"
sleep 1
class=com.innoiso.deskglide.PixelTests
methods="$class#primaryActionsStayVisible,$class#mouseKeysAndPalmRejection"
if [[ "${1:-}" == --virtual-camera ]]; then
    methods="$methods,$class#mouseLiveLayout"
    grep -q 'Camera released' "$log"
    grep -q 'Private MP4 verified' "$log"
fi
small=test-results/emulator-small.txt
device shell am instrument --user 0 -w -e class "$methods" ${flags[@]+"${flags[@]}"} "$runner" | tee "$small"
grep -q '^OK (' "$small"
restore
trap - EXIT
if [[ "${1:-}" == --virtual-camera ]]; then
    scripts/test-wifi.sh --pilot
    cp test-results/wifi-mac.txt test-results/optical-mac.txt
    cp test-results/wifi-android.txt test-results/optical-android.txt
    scripts/test-wifi.sh --trackpad
fi
