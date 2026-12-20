# Using DeskGlide

[Back to the project](../README.md) · [Build instructions](Development.md) · [Test guide](Testing.md)

## Install the public preview

Download both apps from [DeskGlide 1.4 on GitHub](https://github.com/innoiso/deskglide/releases/tag/v1.4.0-beta.1). The ZIP and APK in the release assets are ready to use. The separate source archives are for developers. No USB cable, developer mode or account is needed for regular use.

- **Mac** · Open `DeskGlide-1.4-macOS-universal.zip`, drag **DeskGlide** to **Applications** and launch it from there. It supports Apple silicon and Intel Macs running macOS 14 or later. The developer is **Innoiso LLC**. Allow local networking if prompted. Preview works without Accessibility permission.
- **Android** · Open `DeskGlide-1.4-Android.apk` in Downloads on a 64-bit phone running Android 12 or later. If Android prompts you, allow installs from the app opening the file, install DeskGlide, then turn that permission back off under **Settings → Apps → Special app access → Install unknown apps**. Names vary by device. Keep Play Protect on. If a security or device policy blocks installation, respect the block.
- **Earlier Android pilots** · Private test builds used a different signing key. If Android reports a conflicting package, export anything you want to keep through **Saved tests → Export tests** before uninstalling that old build. Uninstalling removes local settings and saved tests. Future public builds using the same release key can update in place.
- **iPhone** · The iPhone app currently requires an [Xcode build](Development.md#iphone).

See [how to verify the downloads](../SECURITY.md#verify-a-download). For updates, check [GitHub Releases](https://github.com/innoiso/deskglide/releases). Exit DeskGlide on the Mac before replacing it. Reopen it from Applications and pair again. The preview has no automatic updater.

## First connection

1. Open DeskGlide on the Mac and the phone.
2. Join the same private Wi-Fi on both devices. Click **Pair phone** in DeskGlide on the Mac.
3. On the phone, choose **Pair with Mac** to use the camera mouse. For finger control, choose **Trackpad → Pair with Mac**. Scan the Mac code inside DeskGlide. Allow Camera and Local Network access if asked.
4. Try it in the **Mac preview**. The system cursor stays under your control until you choose **Enable Mac control** on the Mac.

Each code is single-use and expires in three minutes. Keep it private. Use **Pair phone** again after a stop, disconnection or lock. The phone can change modes on the same connection. The Mac receiver releases any held button and returns to preview when the source changes.

For local practice, choose **Trackpad** or **Setup & tests → Start camera**. **Mouse mode** by itself lets you try the grip and buttons with the phone display clear.

## Trackpad

Leave the phone on the desk. No spacer is needed. The camera stays off in local practice and closes after scanning a pairing code.

| Gesture | Result |
| --- | --- |
| Slide one finger | Move the pointer. Lift and place your finger anywhere to keep moving. |
| Tap | Left click |
| Tap with two fingers | Right click |
| Swipe vertically with two fingers | Scroll |
| Hold one finger still briefly, then slide | Drag until you lift your finger |
| **Mouse mode** while paired | Turn on the camera mouse without scanning again |
| **Disconnect** | Release any held button and end the connection |

<img src="screens/mac-trackpad.png" alt="Mac preview connected to the phone’s Trackpad with system control off" width="440">

## Getting the surface right

Open **Setup guide** on the phone to replay the short animation. On first use, the rear-camera mouse shows it automatically. **Pause** shows the assembled setup. A flush camera can be dark and too close to focus. Choose **Surface setup** on the Mac to see the same animation and open the [printable tracking mat](DeskGlide-Mat.pdf). An ordinary matte page with irregular text or pictures also works.

<img src="screens/mac-surface.png" alt="Leave a gap between the lens and a textured surface" width="500">

- Choose any stable support that slides easily on a printed page. A small box, wide lid or two equal-height rails can work. Start with **2–3 cm of height**. Place the phone screen up with the camera and flashlight over the edge. Make sure it stays level and moves with the support. Some lenses need more height to focus. If the phone wobbles or the image stays blurry, try **Trackpad**.
- Use **Setup & tests → Start camera → Lens view**. Sharp detail is more useful than brightness alone. Try **Flashlight** on a supported rear lens. If you see a bright reflection, move a lamp to the side or use matte paper.
- Android defaults to **Close-up**. Try **Main** if the camera rejects a physical lens. If the rear lens cannot focus close enough, choose the front camera and slide the phone under a stationary printed pattern above it.
- To correct reversed or rotated motion, start the camera, wait for tracking and tap **Calibrate → Learn axes**. Slide 5 cm right, tap **Next**, then slide 5 cm away and tap **Finish**. Adjust speed to taste. Use **Reset drift** while still. Save different directions per lens.

## Mouse mode

| Action | Gesture |
| --- | --- |
| Point | Slide the phone over the surface. |
| Left or right click | Tap the matching button. |
| Move or enlarge the buttons | Tap **Adjust**. Drag the two keys together or use **Position** and **Height**. Tap **Done** to keep the layout or **Reset** to return to the top. Tracking and clicks pause while editing. |
| Switch to finger input | Tap **Trackpad**. This releases the camera and flashlight. |
| Drag | Hold Left, slide the phone, then release. |
| Scroll | Swipe vertically on Right. |
| Lift and reposition | Hold both buttons, move the phone, then release both. |
| More controls | **Exit mode** keeps the camera on and shows lens and calibration controls. |
| End the session | **Stop** in Mouse mode disconnects, releases held input and shuts down the camera and torch. |

Mouse mode hides the cursor preview. Only the keys and control strip accept input. Rest your palm in the blank area. The phone still recognizes its system navigation and notification gestures.

<img src="screens/android-adjust.png" alt="Position and height sliders with tracking paused during editing" width="235">

## Optional Mac control

Only **Enable Mac control** in the Mac window can arm system input. It requires a fresh touch signal or usable camera frame, an available emergency shortcut and permission in **System Settings → Privacy & Security → Accessibility**. If asked, allow the exact installed app and press Enable again. **Return to preview** releases a drag immediately. Reconnecting always starts in preview.

**Control + Option + G** stops the session globally. Press **Esc** in the Mac window, click **Disconnect**, close the window or tap **Stop** on the phone. Loss of tracking cancels a drag. A stalled stream times out. Lock and sleep stop the receiver. If the phone reports camera release is unconfirmed, close the app and check its camera indicator before restarting.

## Test a surface

From **Setup & tests**, run **10s test**. Hold still for six seconds, then slide right and away for four. The first two seconds let tracking settle. The report separates captured frames, usable frames, stationary drift, movement, a known synthetic offset and camera shutdown. Zero movement on a blank surface cannot pass as stable tracking.

Android also has a separate **Record 10s** action for troubleshooting. It saves a silent 160 × 160 grayscale MP4 of the tracker crop after confirmation. **Saved tests** lets you inspect, watch or delete a result. **Export tests** saves a ZIP to Downloads, with an explicit choice to include video. Copies in Downloads are independent of the originals.

## Troubleshooting

| Symptom | What to try |
| --- | --- |
| No connection | Use the same home network. Guest isolation, VPNs or a firewall can prevent local connections. Allow DeskGlide on your LAN, request **New code** and scan again. |
| Scanner does not read the code | Hold the phone up to the Mac display, fit the full square inside the guides and avoid reflections. Use the app's own scanner. |
| Camera denied | Local Trackpad practice works without access. To pair or track the desk, allow Camera in the app’s settings. |
| Jitter or pauses | Inspect **Lens view**, try more clearance, add light and let the phone settle. Avoid glossy or repeating patterns. |
| Lift while sliding | Keep the phone level on its support. Use the lift detection switch in calibration to compare with optical-only tracking. |
| Mac control disabled | Verify the phone is tracking and release any held key. Run one receiver at a time so its emergency shortcut is available. |
