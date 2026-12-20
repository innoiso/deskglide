#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
target="${1:-DeskGlide}"
case "$target" in
  DeskGlide) name=DeskGlide; id=com.innoiso.deskglide.host; privacy='<key>NSLocalNetworkUsageDescription</key><string>Pair with your phone on this network to receive pointer events.</string><key>NSBonjourServices</key><array><string>_deskglide._tcp</string></array>' ;;
  LiveCameraCheck) name="DeskGlide Camera Check"; id=com.innoiso.deskglide.check; privacy='<key>NSCameraUsageDescription</key><string>Run a ten-second local test on the built-in camera. No images are saved or sent.</string>' ;;
  *) echo "Unknown product" >&2; exit 2 ;;
esac
swift build -c release -j 4 --product "$target"
out="$PWD/build/$name.app"
mkdir -p "$out/Contents/MacOS" "$out/Contents/Resources"
swift scripts/render-icons.swift
iconutil -c icns -o "$out/Contents/Resources/DeskGlide.icns" build/DeskGlide.iconset
cp ".build/release/$target" "$out/Contents/MacOS/$target"
if [[ "$target" == DeskGlide ]]; then
  cp art/LiftGuide/glide-*.png "$out/Contents/Resources/"
  cp docs/DeskGlide-Mat.pdf "$out/Contents/Resources/DeskGlide-Mat.pdf"
fi
cat > "$out/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleDisplayName</key><string>$name</string>
<key>CFBundleIconFile</key><string>DeskGlide.icns</string>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleExecutable</key><string>$target</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>6</string>
<key>CFBundleShortVersionString</key><string>1.4</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
$privacy
</dict></plist>
PLIST
plutil -lint "$out/Contents/Info.plist"
identity="${GLIDE_SIGN_IDENTITY:-}"
codesign --force --sign "${identity:--}" --timestamp=none "$out"
codesign --verify --strict "$out"
echo "$out"
