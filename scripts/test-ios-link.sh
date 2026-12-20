#!/bin/bash
# A synthetic QR travels via the simulator's app sandbox. The real receiver stays in preview.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
: "${GLIDE_IOS_SIMULATOR_ID:?Select a dedicated iPhone simulator by its UUID}"
sim="$GLIDE_IOS_SIMULATOR_ID"
[[ "$sim" =~ ^[0-9A-Fa-f-]{36}$ ]] || exit 2
mkdir -p test-results
app=com.innoiso.deskglide.phone
booted=no
owned=
temp="$(mktemp -d "$PWD/test-results/ios-qr.XXXXXXXX")"
cleanup() {
    if [[ -n "$owned" ]]; then rm -f "$owned"; fi
    rm -f "$temp/offer-1.png"
    rmdir "$temp" || true
    if [[ "$booted" == yes ]]; then xcrun simctl shutdown "$sim" || true; fi
}
trap cleanup EXIT
if xcrun simctl list devices available | grep -F "$sim" | grep -q '(Shutdown)'; then
    xcrun simctl boot "$sim"
    booted=yes
fi
xcrun simctl bootstatus "$sim" -b
swift build --scratch-path build/ios-preview-tests --build-tests -j 3
(cd ios && xcodegen generate)
args=(-project ios/DeskGlide.xcodeproj -scheme DeskGlide -configuration Debug
      -derivedDataPath build/DerivedData -jobs 3 -disableAutomaticPackageResolution
      -destination "platform=iOS Simulator,id=$sim" -parallel-testing-enabled NO
      -only-testing:DeskGlideTests/LinkTests/testMacTrackpad)
xcodebuild "${args[@]}" -quiet build-for-testing
xcrun simctl install "$sim" build/DerivedData/Build/Products/Debug-iphonesimulator/DeskGlide.app
container="$(xcrun simctl get_app_container "$sim" "$app" data)"
[[ -d "$container/Documents" ]] || exit 2
fixture="$container/Documents/glide-test-offer.png"
if [[ -e "$fixture" ]]; then echo "A prior test QR exists. Check this test simulator."; exit 2; fi
GLIDE_IOS_PREVIEW=yes GLIDE_WIFI_SCENE=no GLIDE_WIFI_TOUCH=yes GLIDE_WIFI_TEST_DIR="$temp" \
    swift test --scratch-path build/ios-preview-tests --skip-build --filter WifiPreviewTests > test-results/iphone-link-mac.txt 2>&1 &
host=$!
for i in {1..200}; do
    if [[ -s "$temp/offer-1.png" ]] || ! kill -0 "$host" 2>/dev/null; then break; fi
    sleep 0.1
done
result=0
if [[ -s "$temp/offer-1.png" ]]; then
    cp -n "$temp/offer-1.png" "$fixture"
    owned="$fixture"
    xcodebuild "${args[@]}" test-without-building > test-results/iphone-link-app.txt 2>&1 || result=1
    tail -24 test-results/iphone-link-app.txt
    grep -Eq 'testMacTrackpad.*passed' test-results/iphone-link-app.txt || result=1
else
    result=1
fi
wait "$host" || result=1
cat test-results/iphone-link-mac.txt
grep -q 'iPhone simulator → Mac preview' test-results/iphone-link-mac.txt || result=1
exit "$result"
