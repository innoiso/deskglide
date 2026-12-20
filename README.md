# DeskGlide

Slide your phone across a printed page to move the pointer on your Mac. The rear camera tracks the paper moving underneath. Prefer to leave your phone still? Switch to **Trackpad** and use one or two fingers.

**Experimental · Build from source · macOS 14+ · Android 12+ or iOS 17+**

[Build the apps](docs/Development.md) · [Controls and troubleshooting](docs/Usage.md) · [Print the tracking mat](docs/DeskGlide-Mat.pdf) · [Run the tests](docs/Testing.md)

![DeskGlide’s animated setup guide. A small box and a wide lid each raise the phone above a printed page, with the lens clear. The phone and support slide together.](docs/screens/setup.gif)

## Try it

1. **Build the Mac receiver** with Xcode installed. From the repository root, run `./scripts/build-mac.sh` and open `build/DeskGlide.app`.
2. **Build one phone app.** Follow the [Android instructions](docs/Development.md#android-pilot) for a locally signed APK or the [iPhone instructions](docs/Development.md#iphone) for Xcode signing.
3. **Pair on the same private Wi-Fi.** Choose **Pair phone** on the Mac. On the phone, choose **Pair with Mac** for camera tracking or **Trackpad → Pair with Mac** for touch. Scan the code inside DeskGlide. Each code works once and expires after three minutes.
4. **Try the Mac preview.** To move the system pointer, click **Enable Mac control** on the Mac and grant Accessibility permission if prompted. Switching modes releases any held button and returns to preview.

**Emergency stop** · Press **Control + Option + G** on the Mac or tap **Stop** or **Disconnect** on the phone. Reconnecting starts in preview.

There are no prebuilt downloads. To explore synthetic movement without building the apps, try the [browser simulator](simulator/README.md).

## Two ways to point

| | Mouse mode | Trackpad |
| --- | --- | --- |
| Move | Slide the phone over a textured surface | Slide one finger |
| Click | Tap **Left** or **Right** | Tap with one or two fingers |
| Drag | Hold **Left** while moving | Hold briefly, then slide |
| Scroll | Swipe vertically on **Right** | Swipe vertically with two fingers |
| Reposition | Hold both buttons while lifting | Lift and place your finger anywhere |

<p>
  <img src="docs/screens/android-mouse.png" alt="Mouse mode with two buttons and a blank palm area" width="210">
  <img src="docs/screens/android-adjust.png" alt="Button position and height controls" width="210">
  <img src="docs/screens/android-trackpad.png" alt="Trackpad practice with camera off" width="210">
</p>

**Mouse mode** hides the phone’s cursor preview and leaves space for your palm. Tap **Adjust** to move or resize the buttons. **Trackpad** works with the phone flat. Local practice needs no camera access, and pairing uses the camera only to scan the code.

## Give the camera room

Use **any stable support that slides easily**. Start with a 2–3 cm gap above a printed page. Leave the camera and flashlight over the edge and slide the support with the phone. The [printable mat](docs/DeskGlide-Mat.pdf) also works.

Check **Setup & tests → Start camera → Lens view**. If the pattern looks dark, add light. If it looks blurry, try more height. Close focus varies by phone, and some lenses need considerably more space. The [setup guide](docs/Usage.md#getting-the-surface-right) covers calibration and alternate camera positions.

## Privacy and control

- Camera frames stay on the phone during normal use. DeskGlide sends relative movement, button events and tracking status over an encrypted local connection. It requires no account or cloud service.
- Keep the pairing QR code private. Only the Mac can enable system input. A lost connection releases a held drag.
- Android’s optional **Record 10s** saves a silent grayscale clip locally after confirmation. Exporting video requires a separate choice. Keep clips and test archives out of public issues.

See the [security policy](SECURITY.md) and [technical design](docs/Development.md#how-it-works).

## Development

Run `./scripts/test.sh` on a Mac with the [required tools](docs/Testing.md#default-regression-gate). The default suite uses generated inputs and preview output. The [test guide](docs/Testing.md) separates simulator checks, hardware capture and physical movement tests.

For a tracking issue, include the phone model, OS version, lens, approximate gap, lighting and the numeric **10s test** result. Mention whether you used a physical device or a simulator.

## License

DeskGlide is available under the [MIT License](LICENSE). See [third-party notices](THIRD_PARTY_NOTICES.md) for the Gradle wrapper and Android dependencies.
