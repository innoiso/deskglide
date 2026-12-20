# Verifying DeskGlide

Run from the repository root. See [Development](Development.md) for the native toolchains. Normal tests use a preview sink, injected permissions and generated images. They never move the system cursor. Capture, recording, local clip replay and hardware checks are explicit opt-ins.

## Default regression gate

Use the [Mac, Android and iPhone build tools](Development.md) plus Node.js 20 or later and npm for the browser simulator tests. The iOS build requires XcodeGen. A physical phone, Accessibility permission and a live camera are optional.

```sh
./scripts/test.sh
```

This builds the apps and runs Swift and Android unit tests, Android lint, the Node simulator tests and an offline native Mac window check. The Mac check renders a non-live sample QR and reads it with Vision, exercises preview and Stop and writes screenshots under `test-results/screens`. The default iPhone check is a simulator build. To run iPhone tests too, choose an available Simulator UUID from `xcrun simctl list devices available`.

```sh
GLIDE_IOS_SIMULATOR_ID=YOUR_SIMULATOR_UUID ./scripts/test.sh
```

For a quick targeted check, use `swift test -j 3`, `cd android && ./gradlew :app:testDebugUnitTest` or `cd simulator && npm test`. Opt-in Swift tests report skips until you use the matching runner. The suites cover known shifts, fractional steps, stationary noise, low-contrast grain under fixed light, blank and ambiguous scenes, padded camera buffers, calibration, lift, authorization changes, stalls, permission denial and event release. Quartz tests create native events and inspect them through an injected callback. They do not post to the desktop.

## iPhone simulator to Mac

The iOS simulator UI suite opens and replays the animated guide, tests touch input and exercises mouse layout editing across a relaunch. It checks that the first-use guide stays dismissed and the button layout returns at its saved size and position. Only the layout fixture simulates a ready camera, and its status says **Camera off**. For a connection test, run the following separately on a dedicated simulator.

```sh
GLIDE_IOS_SIMULATOR_ID=YOUR_SIMULATOR_UUID ./scripts/test-ios-link.sh
```

The Mac generates a one-time QR image for the preview receiver. The simulator reads the synthetic image in its private app container, deletes it and uses the Mac loopback route. The test drives the same touch engine, session, tickets and TLS as the app. It checks idle stability, motion, both clicks, scroll, drag, release, background disconnect, zero camera frames and no system input. This isolates transport and gestures from physical optics and LAN discovery.

## Android emulator to Mac

Use a dedicated Google APIs AVD, preferably API 36 with an arm64 or x86_64 system image. The camera suite needs the SDK's `Walk_to_image_room` and `Track_vertical_plane` macros and the rear **VirtualScene** camera. Do not point this test at a webcam. ADB is used for test installation and virtual scene control. Pointer traffic goes over the emulator's IP network. A physical phone pairs with the Mac using the normal QR screen.

```sh
export ANDROID_HOME="$HOME/Library/Android/sdk"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
emulator -avd YOUR_TEST_AVD -port 5594 -camera-back virtualscene -camera-front emulated -gpu host -no-snapshot
```

In another shell with the same SDK paths, use the emulator port chosen above.

```sh
export ANDROID_SERIAL=emulator-5594
./scripts/test-emulator.sh
```

This installs the debug test app, rejects a bad pairing key, pairs twice from temporary QR fixtures, tests disconnect during a drag, and checks touch behavior and report export. The test temporarily resizes the AVD to a compact phone and restores the previous size. It writes and removes its own synthetic report ZIP.

For the camera run, grant Camera in **DeskGlide** on that AVD, stop capture, then run the following command. It records one 10-second clip of the virtual scene in the app's private archive.

```sh
./scripts/test-emulator.sh --virtual-camera
```

The final run installs the non-debug pilot and its instrumentation. The Mac test generates a short-lived offer that points to the emulator host alias, `10.0.2.2`. The virtual wall shows its QR. The real Android camera pipeline scans the wall, enters Mouse mode, sends gestures and processes a stationary interval followed by a motion macro. The Mac preview requires no system input, at most 3 mapped pixels of initial travel, more than 4 pixels of subsequent travel, left and right clicks, scroll, drag and drop. The app checks camera closure and the runner inspects active clients. Logs are under `test-results`.

The second pilot pass (`scripts/test-wifi.sh --trackpad`) scans a fresh code from Trackpad, checks camera release and an idle link, sends gestures, switches to Mouse and back, then disconnects mid-drag. The Mac verifies the source order, zero camera frames in touch mode and an empty system event sink. Use hardware graphics for VirtualScene where available. Software rendering under load can starve the virtual camera and trigger the same failsafe as a real stalled stream.

The focused runners `scripts/test-wifi.sh`, `scripts/test-wifi.sh --camera` and `scripts/test-wifi.sh --pilot` select fixtures, virtual camera with debug APK, and virtual camera with pilot APK respectively. A passing emulator run does not verify physical focus, a real flashlight, Wi-Fi isolation, router multicast or phone sensor behavior.

## Physical phone, with no ADB

1. Start with preview only. Deny Camera once and verify the app offers recovery. Grant it from the app's settings. Use the printed mat, provide clearance, inspect Lens view and check that the rear flashlight turns on and off if available.
2. Run **Setup & tests → 10s test**. Steady the phone for 0–2 s, keep it still for 2–6 s and slide right then away over 6–10 s. The test must show fresh frames, movement, a synthetic translation control and camera release. Record a separate run on Android only if you want a diagnostic clip.
3. Pair over actual Wi-Fi. Confirm the Mac stays in preview and camera images stay on the phone. Slide both axes and try clicks, dragging, scrolling and holding both buttons. Verify Mouse mode has no preview. Move and expand the keys in **Adjust**, then tap **Done**. Touch the blank area and confirm that the Mac receives no click. Switch to Trackpad, check the camera indicator is off and try every finger gesture. Switch back without another scan.
4. Interrupt Wi-Fi during a drag. The receiver must release, disconnect and require another scan. Reconnect and use Stop on the phone, then repeat with the Mac shortcut. Verify the light and camera turn off. Locking or backgrounding should stop capture.
5. Only if explicitly testing system control, choose **Enable Mac control** locally over a harmless empty desktop. Verify direction, a controlled click, drag release, Return to preview and Control + Option + G. Reconnect and confirm the app remains in preview.

| Gate | Threshold |
| --- | --- |
| Live capture | At least 90 frames, 9.9 s and 10 fps, all delivered frames processed, no capture error and confirmed shutdown |
| Stationary | At least 25 frames, 75% usable and at most 3 tracker pixels of total path |
| Movement | At least 8 usable frames and 4 tracker pixels of travel |
| Control | Shift a copy of a live frame by (+7, -5) and require at most 0.6 pixels of error |

A partial test or a still phone can validate frame processing without passing the full optical check. The control uses a synthetic offset on a real frame. Real-world stillness and direction depend on the operator following the prompts. Tracker pixels, mapped pointer travel and physical distance are different quantities.

## Optional Android developer tools

These commands install a debug APK and instrumentation over an existing authorized ADB connection. Set `ANDROID_SERIAL` to the exact device, with the owner profile active. Use an unlocked personal test phone, allow the app's Camera permission, and close other camera apps. Check signing compatibility first. Export private tests before removing an installation.

```sh
export ANDROID_SERIAL=YOUR_DEVICE_SERIAL
./scripts/test-pixel.sh
./scripts/test-pixel.sh --live --scan --torch --record --strict
./scripts/test-pixel-link.sh
python3 scripts/pull-pixel-tests.py test-results/phone-export
```

`--live` opens the camera. `--strict` requires all four gates. Omit `--record` to avoid saving a video. Omit `--torch` for an unavailable flash. Use `--front` or `--main` to compare lenses. `--scan` tests opening and canceling the scanner twice. `--replay` decodes the last saved test without capturing new frames. The optional ADB link test is a separate developer transport and validates two preview sessions. Set `GLIDE_TORCH=yes` for its first session if needed.

The pull helper selects only the test archive and known legacy results, verifies hashes and requires a new destination directory. It does not remove files from the phone. For the pilot use **Saved tests → Export tests** and transfer the ZIP manually if desired.

## Offline video replay

Use an explicitly selected local tracker clip and FFmpeg with ffprobe. The runner accepts a 160 × 160 crop, reads luma locally, cleans up temporary raw data and uses a preview-only sink.

```sh
./scripts/test-replay.sh /path/to/test.mp4 --motion
```

`--motion` additionally requires observed travel in the last 40%. Replay uses the nominal ten-second schedule. It has no IMU data or independent proof of stillness and cannot verify physical camera release.

## Apple camera checks

An iPhone debug build accepts `--live-camera-test`, with optional `--overhead` for the front lens. It writes numeric results to `Documents/trial.json`. Copy the new result using Xcode's device container tools and run `python3 scripts/evaluate-trial.py /path/to/trial.json`. Check the file timestamp to avoid stale evidence.

`./scripts/test-live-mac.sh` builds and launches a separate local camera checker. Allow Camera if prompted, keep a printed page still for six seconds and slide the page across the built-in camera view for four. `--capture-only` requires capture and shutdown only. The Mac checker cannot certify a phone lens and never records video. A permission timeout is a failed check.
