#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${ANDROID_SERIAL:?Set ANDROID_SERIAL to the Pixel shown in adb devices -l}"
mkdir -p test-results
swift build -j 4 --build-tests
(cd android && ./gradlew --max-workers=4 :app:assembleDebug :app:assembleDebugAndroidTest)
adb install --user 0 -r android/app/build/outputs/apk/debug/app-debug.apk
adb install --user 0 -r android/app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk
adb shell am instrument --user 0 -w -e class 'com.innoiso.deskglide.PixelTests#liveMacPreview' -e live yes -e link yes -e torch "${GLIDE_TORCH:-no}" com.innoiso.deskglide.test/androidx.test.runner.AndroidJUnitRunner > test-results/pixel-link-android.txt &
phone_pid=$!
for i in {1..28}; do
  if adb shell run-as com.innoiso.deskglide test -s files/deskglide-link; then break; fi
  sleep 0.25
done
result=0
GLIDE_PIXEL_LINK=1 swift test --skip-build --filter PixelLinkTests 2>&1 | tee test-results/pixel-link-mac.txt || result=1
wait "$phone_pid" || result=1
cat test-results/pixel-link-android.txt
grep -q '^OK (1 test)' test-results/pixel-link-android.txt || result=1
adb shell dumpsys media.camera | grep -A1 'Active Camera Clients'
if adb forward --list | grep -q 'localabstract:deskglide-'; then
  echo "A DeskGlide forward is still present" >&2
  result=1
fi
exit "$result"
