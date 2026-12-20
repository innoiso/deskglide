#!/bin/bash
# Default regression gate for macOS. No phone, ADB, camera, UI interaction or real pointer.
set -euo pipefail
cd "$(dirname "$0")/.."
unset GLIDE_PIXEL_LINK GLIDE_WIFI_TEST_DIR GLIDE_WIFI_SCENE GLIDE_WIFI_TOUCH GLIDE_IOS_PREVIEW GLIDE_REPLAY_LUMA GLIDE_EXPECT_MOTION
mkdir -p test-results
swift test -j 3
swift run -j 3 DeskGlide --ui-check
(cd simulator && npm test)
./scripts/build-mac.sh
cmp docs/DeskGlide-Mat.pdf build/DeskGlide.app/Contents/Resources/DeskGlide-Mat.pdf
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
(cd android && ./gradlew --max-workers=3 :app:testDebugUnitTest :app:lintDebug \
    :app:assembleDebug :app:assembleDebugAndroidTest :app:assemblePilot)
cd ios
xcodegen generate
args=(-project DeskGlide.xcodeproj -scheme DeskGlide -configuration Debug
    -derivedDataPath ../build/DerivedData -jobs 3 -disableAutomaticPackageResolution -quiet)
if [[ -n "${GLIDE_IOS_SIMULATOR_ID:-}" ]]; then
    xcodebuild "${args[@]}" -destination "platform=iOS Simulator,id=$GLIDE_IOS_SIMULATOR_ID" \
        -parallel-testing-enabled NO test
else
    xcodebuild "${args[@]}" -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
    echo "iOS built. For simulator tests set GLIDE_IOS_SIMULATOR_ID."
fi
echo "DeskGlide regression checks passed. Camera and hardware tests are separate opt-ins."
