# Build and design notes

For the public downloads, see [installation and setup](Usage.md#install-the-public-preview). To build from source, compile the Mac receiver and one phone app. The commands below start at the repository root. Keep signing keys, pairing codes, device reports and any recordings private. The repository includes the Gradle wrapper, design assets, tests and a [printable mat](DeskGlide-Mat.pdf).

## Mac receiver

Use macOS 14 or later and Xcode with Swift 5.10 or later. Select Xcode as the developer directory. Run from the repository root.

```sh
./scripts/build-mac.sh
open build/DeskGlide.app
```

The script builds for the current Mac architecture. It signs locally with an ad hoc identity by default. To use your installed Apple development identity, set `GLIDE_SIGN_IDENTITY` to its name or identity hash before building. The default local build has no Developer ID notarization. For a universal signed build, see [Mac distribution](#mac-distribution). For a stable Accessibility permission, keep one copy in a stable location with consistent signing. On a rebuild, remove the old entry in Accessibility and add the new app if macOS no longer recognizes it.

The receiver requires no Mac camera access. Pairing may ask for Local Network or incoming connections. The optional real cursor path asks for Accessibility only when you click **Enable Mac control**. If another application reserves Control + Option + G, live control stays disabled. Closing the receiver stops the session.

## Android pilot

Minimum Android 12 (API 31). The tested targets are arm64 phones and 64-bit Android emulators. Use JDK 17, the Android SDK with platform 36, NDK 27.1.12297006 and CMake 3.22.1. Set `ANDROID_HOME` or supply the standard untracked `android/local.properties`. Gradle downloads dependencies on the first build.

```sh
cd android
./gradlew --max-workers=3 :app:assemblePilot
```

Open `android/app/build/outputs/apk/pilot/app-pilot.apk` on the phone from Files. If Android asks, allow installation from that source only if you trust the APK, then turn that permission off again. Managed devices can prohibit sideloading. The app uses Camera, network state and sockets for local pairing. There is no microphone or broad storage permission.

The pilot is non-debuggable and hides the developer tunnel. It uses your local debug keystore. An in-place upgrade needs the same signing key as the installed app. Export any private tests before removing an existing installation. Do not use the pilot signing configuration for store distribution. The separate `debug` build exposes the optional ADB test connection.

## iPhone

Requires a physical iPhone with iOS 17 or later for live frames, Xcode, XcodeGen and a development team.

```sh
cd ios
xcodegen generate
open DeskGlide.xcodeproj
```

Select the **DeskGlide** scheme and the **DeskGlidePhone** target. Choose your development team under **Signing & Capabilities**, set a unique bundle identifier your team can sign and choose your iPhone. Keep permanent project changes in `ios/project.yml`. Build and run, then allow Camera, Local Network and motion access as prompted. The Simulator can exercise UI logic, denial and teardown. It cannot validate this capture pipeline with a physical lens.

## Building release packages

The [public preview](https://github.com/innoiso/deskglide/releases) includes a universal Mac ZIP and a signed Android release APK. The developer builds above use different signing identities. Signing keys, Apple credentials and local test data stay outside the repository.

### Mac distribution

Use a Mac with Xcode and a Developer ID Application identity. The distribution build compiles both architectures separately, embeds the license and applies a timestamped hardened runtime signature. Start with an empty `dist/macos` folder.

```sh
GLIDE_DISTRIBUTION=1 GLIDE_SIGN_IDENTITY="$DEVELOPER_ID_APPLICATION" ./scripts/build-mac.sh
app=dist/macos/DeskGlide.app
codesign --verify --all-architectures --strict --deep "$app"
ditto -c -k --sequesterRsrc --keepParent "$app" dist/submit.zip
```

Submit `dist/submit.zip` to [Apple’s notary service](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow) with your team credentials. After Apple accepts the submission, attach the ticket to the app and create the download ZIP.

```sh
xcrun stapler staple "$app"
xcrun stapler validate "$app"
ditto -c -k --sequesterRsrc --keepParent "$app" dist/DeskGlide-macOS.zip
```

Extract the final archive into a new folder. Run `spctl --assess --type execute --verbose=4` and `syspolicy_check distribution` on the extracted app. Check both architectures with `xcrun lipo -archs DeskGlide.app/Contents/MacOS/DeskGlide` and open the app in preview.

### Android distribution

Use a dedicated release keystore outside the checkout. Keep a secure backup for updates. With Android SDK Build Tools on your path, set `ANDROID_RELEASE_KEYSTORE` to the keystore path and `ANDROID_RELEASE_ALIAS` to its alias. Let `apksigner` prompt for the password.

```sh
mkdir -p dist
(cd android && ./gradlew --max-workers=3 :app:assembleRelease :app:testReleaseUnitTest :app:lintRelease)
unsigned=android/app/build/outputs/apk/release/app-release-unsigned.apk
zipalign -c -P 16 4 "$unsigned"
apksigner sign --ks "$ANDROID_RELEASE_KEYSTORE" --ks-key-alias "$ANDROID_RELEASE_ALIAS" \
  --v4-signing-enabled false --out dist/DeskGlide-Android.apk "$unsigned"
apksigner verify --verbose --print-certs dist/DeskGlide-Android.apk
zipalign -c -P 16 4 dist/DeskGlide-Android.apk
```

Confirm the package, signing certificate, version and permissions. Check the license files under `assets/licenses` and test the signed APK on a clean device or emulator. The pilot and debug APKs use a local development key. Only upload the signed release APK, the final Mac ZIP and their checksums.

## How it works

- `Sources/GlideFlow` contains the shared C estimator. Camera2 and AVFoundation sample a centered, box-filtered 160 × 160 luma crop. Local contrast normalization reduces a stationary flashlight hotspot. A coarse-to-fine translation search with normalized correlation, subpixel refinement and regional agreement rejects unclear matches and major rotation. Dark, blown-out, flat and ambiguous frames produce no movement.
- `GlideTouch.c` handles relative pointing, tap slop, hold and drag, two-finger centroid scroll, click recognition and cancellation for both platforms. Only relative deltas reach the receiver. Idle Trackpad answers each receiver ticket with a zero-motion touch sample. Its optional `touch` field preserves the original packet shape for older optical clients. Touch packets carry zero camera metrics. The updated receiver disarms on source changes.
- `Sources/GlideCore` and Android's `Optics`, `MotionGate` and `Mapping` estimate the noise floor while stationary. Small coherent steps can accumulate against a temporary reference. A gap, lift or manual clutch clears the old reference. Gravity, vertical acceleration and rotation can veto motion. No acceleration is integrated into position. A two-axis calibration maps physical sweeps to screen directions.
- `Sources/GlideCamera` handles AVFoundation. Android's `CameraRig` owns a dedicated camera thread and releases each image. A timed test can explicitly enable `TestClip`. Normal use and QR scanning have no video encoder. Saved reports and clips are app-private, excluded from backup and named per test. ZIP export writes to Android Downloads only after user selection.
- `Sources/GlideLink` uses Network.framework. Android uses ZXing on the phone and the Bouncy Castle TLS client. A Mac-generated QR contains a random service label and a fresh 32-byte pre-shared key. DG2 adds up to three local IPv4 hints and a port. DG1 uses Bonjour. The phones validate the code and scope numeric hints to local interfaces. Only the label is advertised using `_deskglide._tcp`. No login, cloud relay or permanent pairing key is needed.
- Both sides require TLS 1.2 with `TLS_PSK_WITH_AES_128_GCM_SHA256`. The Mac closes its offer after one connection or three minutes. The QR is a bearer credential, so keep it off screen shares. There is no persistence or unattended reconnection. Every reconnect needs a new code and a fresh local decision to enable system input. The Android pilot and public release hide the ADB pairing menu.
- `Sources/GlideHost` accepts bounded, ordered messages with a short-lived Mac-issued ticket. Changes in authorization invalidate outstanding tickets. The Mac sends a ticket every 100 ms and rejects input older than 400 ms. Gestures require a usable touch or optical sample within 250 ms. A 550 ms sample outage after startup ends the link. A camera handoff may send paused samples for up to four seconds. Only real frames continue an established optical stream. Quality loss, lift, disconnect, authorization loss and explicit stop release any held button. A 20-second hold limit disarms the receiver. `QuartzPointer` is the only real output sink.

### Related platform references

Camera focus metadata is device-dependent. See [Apple minimum focus distance](https://developer.apple.com/documentation/avfoundation/avcapturedevice/minimumfocusdistance) and [Android lens characteristics](https://developer.android.com/reference/android/hardware/camera2/CameraCharacteristics#LENS_INFO_MINIMUM_FOCUS_DISTANCE). Treat the reported distance as a starting point. Confirm texture in Lens view.

For network changes, review [Apple peer-to-peer networking](https://developer.apple.com/documentation/Network/building-a-custom-peer-to-peer-protocol), [the Android local network permission guide](https://developer.android.com/privacy-and-security/local-network-permission) and [Bouncy Castle PSKTlsClient](https://downloads.bouncycastle.org/java/docs/bctls-jdk18on-javadoc/org/bouncycastle/tls/PSKTlsClient.html). Android currently targets API 36. Recheck runtime local-network permissions before raising the target.

## Rebuilding design assets

`swift scripts/render-guide.swift` rebuilds the six transparent guide layers under `art/LiftGuide`. iOS, Android and macOS animate the same assets locally. Each 4.5-second pass demonstrates a single support, first a small box and then a wide lid. Reduced motion shows the assembled setup with the box. For a nine-second demo of the Mac setup panel, use `swift run DeskGlide --ui-check --guide-frames`. This renders 216 numbered PNGs under `test-results/screens` for playback at 24 fps.

`swift scripts/render-icons.swift --mobile` renders the iPhone icon and Android fallback PNG files. Mac builds render the iconset automatically. The app's adaptive Android icons are vector resources. The checked-in US Letter tracking mat is deterministic. Regenerate with `python3 scripts/make-mat.py` in an environment with ReportLab installed and rerun `swift test --filter MatTests`.

## Separate simulator

`cd simulator && npm start` serves the browser simulator on `127.0.0.1:4173` using Python 3. No pairing, camera, native code or Mac input is involved. Its profile JSON is illustrative.
