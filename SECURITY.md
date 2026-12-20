# Security and privacy

## Reporting a problem

Use [GitHub’s private reporting form](https://github.com/innoiso/deskglide/security/advisories/new) for security issues. If the form is unavailable, open an issue asking for a private reporting channel and leave out the details.

Include the affected commit, operating systems, whether the receiver was in preview or system control, and what happened. Keep real pairing codes, video, device IDs, network addresses and unredacted logs out of reports. This is experimental software. Please check the current main branch first.

## Verify a download

Use the APK and Mac ZIP from [this repository’s releases](https://github.com/innoiso/deskglide/releases). Compare both with `SHA256SUMS.txt` from the same release. For example, with all three files in one folder on a Mac, run `shasum -a 256 -c SHA256SUMS.txt` in that folder. Checksums help catch incomplete or changed downloads.

- On macOS the receiver is signed by **Innoiso LLC** with Developer ID and notarized by Apple. To verify it after copying to Applications, run `spctl --assess --type execute --verbose=4 /Applications/DeskGlide.app`. Expect acceptance with **Notarized Developer ID**. Do not bypass a failed security check.
- The Android release package is `com.innoiso.deskglide`. With Android SDK Build Tools, use `apksigner verify --print-certs DeskGlide-1.4-Android.apk` and compare the signing certificate’s SHA-256 digest below. This is the public certificate fingerprint. Each APK has its own file checksum.

```text
3155bb134f64c8fe429cb210a3fc34c74980917f525d7a33aadd9c86e72aba94
```

## Using DeskGlide

- Use a trusted local network. A pairing code contains a temporary credential. Keep it out of photos, screen shares and recordings. If someone else can see it, close pairing and request a new code.
- Confirm that the expected phone moves the preview before enabling system control. Grant Accessibility only to a Mac build you trust. Closing the window ends the connection.
- **Control + Option + G** stops the session on the Mac during system control. Use **Disconnect** in the receiver or **Stop** on the phone if needed. Remove the app’s Accessibility permission in System Settings when you no longer need it.
- Use **Trackpad** for local practice without the camera. The phone requests camera access for pairing and optical tracking. Regular pointing sends numeric input and status only.
- Android’s optional diagnostic recording stores a silent 160 × 160 crop for ten seconds. Treat it as an image of your surroundings. Deleting a saved test leaves separately exported copies in Downloads.
- The ADB transport is a development tool for an authorized test device. The Android pilot and public release hide it. The separate Mac camera checker is an opt-in developer test.

See [how pairing and input work](docs/Development.md#how-it-works) and [how to check disconnect and camera shutdown](docs/Testing.md).
