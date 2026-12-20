#!/bin/bash
# Emulator only. Install and supply a QR via ADB. Pointer traffic always uses TLS over the virtual LAN.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
: "${ANDROID_SERIAL:?Set ANDROID_SERIAL to an Android emulator, e.g. emulator-5554}"
[[ "$ANDROID_SERIAL" =~ ^emulator-[0-9]+$ ]] || { echo "Requires a local emulator." >&2; exit 2; }
adb_test() { adb -s "$ANDROID_SERIAL" "$@"; }
[[ "$(adb_test shell getprop ro.kernel.qemu | tr -d '\r')" == 1 ]] || { echo "No emulator connected." >&2; exit 2; }
camera=no
pilot=no
touch=no
case "${1:-}" in
  --camera) camera=yes ;;
  --pilot) camera=yes; pilot=yes ;;
  --trackpad) camera=yes; pilot=yes; touch=yes ;;
  "") ;;
  *) echo "Usage: $0 [--camera|--pilot|--trackpad]" >&2; exit 2 ;;
esac
mkdir -p test-results
swift build --build-tests -j 3
variant=debug
if [[ "$pilot" == yes ]]; then
    variant=pilot
    (cd android && ./gradlew -PpilotTests --max-workers=3 :app:assemblePilot :app:assemblePilotAndroidTest)
else
    (cd android && ./gradlew --max-workers=3 :app:assembleDebug :app:assembleDebugAndroidTest)
fi
adb_test install --user 0 -r "android/app/build/outputs/apk/$variant/app-$variant.apk"
adb_test install --user 0 -r "android/app/build/outputs/apk/androidTest/$variant/app-$variant-androidTest.apk"
if [[ "$camera" == yes ]]; then
    : "${ANDROID_HOME:?Set ANDROID_HOME to your local Android SDK}"
    macro="$ANDROID_HOME/emulator/resources/macros/Walk_to_image_room"
    [[ -f "$macro" ]] || { echo "Missing the Android emulator image-room macro." >&2; exit 2; }
    adb_test shell dumpsys package com.innoiso.deskglide | grep 'android.permission.CAMERA: granted=true' >/dev/null || {
        echo "Allow Camera in the test emulator before using --camera." >&2; exit 2;
    }
    adb_test emu automation play "$macro"
    sleep 14
fi
temp="$(mktemp -d "$PWD/test-results/qr.XXXXXXXX")"
pkg=com.innoiso.deskglide
clean() {
    if [[ "$camera" == no ]]; then adb_test shell run-as "$pkg" rm -f cache/offer-{1,2}.png cache/offer.part >/dev/null 2>&1 || true; fi
    if [[ "$camera" == yes ]]; then
        adb_test emu automation stop-play >/dev/null 2>&1 || true
        adb_test emu virtualscene-image wall >/dev/null || true
    fi
    rm -f "$temp"/offer-{1,2}.png "$temp/shift.ready"
    rmdir "$temp" || true
}
trap clean EXIT
if [[ "$camera" == no ]]; then
    adb_test shell run-as "$pkg" mkdir -p cache
    adb_test shell run-as "$pkg" rm -f cache/offer-{1,2}.png cache/offer.part
fi
GLIDE_IOS_PREVIEW=no GLIDE_WIFI_TOUCH="$touch" GLIDE_WIFI_SCENE="$camera" GLIDE_WIFI_TEST_DIR="$temp" swift test --skip-build --filter WifiPreviewTests > test-results/wifi-mac.txt 2>&1 &
mac=$!
# Start the phone only after the listener has produced its first QR. SwiftPM can
# be busy with another native build, and the scanner timeout begins at launch.
for i in {1..600}; do
    if [[ -s "$temp/offer-1.png" ]] || ! kill -0 "$mac" 2>/dev/null; then break; fi
    sleep 0.1
done
if [[ ! -s "$temp/offer-1.png" ]]; then
    wait "$mac" || true
    cat test-results/wifi-mac.txt
    exit 1
fi
method=WifiTests#emulatorMacPreview
if [[ "$camera" == yes ]]; then method=PixelTests#scanVirtualMacCode; fi
if [[ "$touch" == yes ]]; then method=PixelTests#scanVirtualTrackpad; fi
adb_test shell am instrument --user 0 -w -e class "$pkg.$method" -e scene "$camera" -e wifi yes "$pkg.test/androidx.test.runner.AndroidJUnitRunner" > test-results/wifi-android.txt &
app=$!
result=0
for cycle in 1 2; do
    image="offer-$cycle.png"
    for i in {1..300}; do
        if [[ -s "$temp/$image" ]] || ! kill -0 "$app" 2>/dev/null || ! kill -0 "$mac" 2>/dev/null; then break; fi
        sleep 0.1
    done
    if [[ ! -s "$temp/$image" ]]; then result=1; break; fi
    if [[ "$camera" == yes ]]; then
        adb_test emu virtualscene-image wall "$temp/$image"
        if [[ "$touch" == yes ]]; then break; fi
        for i in {1..300}; do
            if [[ -s "$temp/shift.ready" ]] || ! kill -0 "$app" 2>/dev/null; then break; fi
            sleep 0.08
        done
        if [[ -s "$temp/shift.ready" ]]; then
            adb_test emu automation play "$ANDROID_HOME/emulator/resources/macros/Track_vertical_plane"
        fi
        break
    fi
    adb_test exec-in run-as "$pkg" tee cache/offer.part < "$temp/$image" >/dev/null
    adb_test shell run-as "$pkg" mv cache/offer.part "cache/$image"
done
wait "$app" || result=1
wait "$mac" || result=1
cat test-results/wifi-android.txt
cat test-results/wifi-mac.txt
grep -q '^OK (1 test)' test-results/wifi-android.txt || result=1
if [[ "$camera" == yes ]]; then
    if [[ "$touch" == yes ]]; then
        grep -q "Android trackpad" test-results/wifi-mac.txt || result=1
    else
        grep -q "Android virtual camera" test-results/wifi-mac.txt || result=1
    fi
    clients="$(adb_test shell dumpsys media.camera | tr -d '\r' | awk '/Active Camera Clients/ {reading=1} reading {print} /\]/ {reading=0}')"
    [[ "$clients" == *"Active Camera Clients"* ]] || result=1
    echo "$clients"
    if grep -Fq "$pkg" <<< "$clients"; then
        echo "DeskGlide has an active camera client after Stop." >&2
        result=1
    fi
else
    grep -q "Android emulator → Mac preview 2" test-results/wifi-mac.txt || result=1
fi
if [[ "$touch" == yes ]]; then
    cp test-results/wifi-mac.txt test-results/trackpad-mac.txt
    cp test-results/wifi-android.txt test-results/trackpad-android.txt
fi
exit "$result"
