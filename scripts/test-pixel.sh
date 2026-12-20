#!/bin/bash
# Run against an explicitly selected, authorized personal-profile device.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${ANDROID_SERIAL:?Set ANDROID_SERIAL to the Pixel shown by adb devices -l}"
opts=()
for option in "$@"; do
  case "$option" in
    --live) opts+=(-e live yes) ;;
    --torch) opts+=(-e torch yes) ;;
    --record) opts+=(-e record yes) ;;
    --strict) opts+=(-e strict yes) ;;
    --front) opts+=(-e lens FRONT) ;;
    --main) opts+=(-e lens MAIN) ;;
    --scan) opts+=(-e scan yes) ;;
    --replay) opts+=(-e replay yes) ;;
    --link) echo "Run scripts/test-pixel-link.sh to coordinate both endpoints." >&2; exit 2 ;;
    *) echo "Unknown option $option" >&2; exit 2 ;;
  esac
done
case " $* " in
  *" --live "*) ;;
  *" --record "*|*" --torch "*|*" --strict "*|*" --scan "*) echo "Add --live to enable the camera." >&2; exit 2 ;;
esac
if [[ " $* " == *" --front "* && " $* " == *" --torch "* ]]; then
  echo "The flashlight test needs a rear camera." >&2
  exit 2
fi
if [[ "$(adb shell am get-current-user | tr -d '\r')" != 0 ]]; then
  echo "Select the phone's owner profile first." >&2
  exit 2
fi
(cd android && ./gradlew --max-workers=4 :app:testDebugUnitTest :app:assembleDebug :app:assembleDebugAndroidTest)
adb install --user 0 -r android/app/build/outputs/apk/debug/app-debug.apk
adb install --user 0 -r android/app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk
mkdir -p test-results
log="test-results/pixel-$(date +%Y%m%d-%H%M%S).txt"
adb shell am instrument --user 0 -w ${opts[@]+"${opts[@]}"} com.innoiso.deskglide.test/androidx.test.runner.AndroidJUnitRunner | tee "$log"
adb shell dumpsys media.camera | awk '/Active Camera Clients/ {reading=1} reading {print} /\]/ {reading=0}' | tee -a "$log"
grep -q '^OK (' "$log"
if [[ " $* " == *" --live "* ]]; then
  grep -q 'Frame\|processed=' "$log"
  grep -q 'Camera released' "$log"
  grep -q 'Active Camera Clients' "$log"
  if awk '/Active Camera Clients/ {reading=1} reading {print}' "$log" | grep -Fq 'com.innoiso.deskglide'; then
    echo "DeskGlide still holds the camera" >&2
    exit 1
  fi
fi
