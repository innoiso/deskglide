#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
target="${1:-DeskGlide}"
case "$target" in
  DeskGlide) name=DeskGlide; id=com.innoiso.deskglide.host; privacy='<key>NSLocalNetworkUsageDescription</key><string>Pair with your phone on this network to receive pointer events.</string><key>NSBonjourServices</key><array><string>_deskglide._tcp</string></array>' ;;
  LiveCameraCheck) name="DeskGlide Camera Check"; id=com.innoiso.deskglide.check; privacy='<key>NSCameraUsageDescription</key><string>Run a ten-second local test on the built-in camera. No images are saved or sent.</string>' ;;
  *) echo "Unknown product" >&2; exit 2 ;;
esac
identity="${GLIDE_SIGN_IDENTITY:-}"
distribution="${GLIDE_DISTRIBUTION:-0}"
if [[ "$distribution" == 1 ]]; then
  [[ "$target" == DeskGlide && "$identity" == "Developer ID Application: "* ]] || {
    echo "For distribution select DeskGlide and a Developer ID Application identity." >&2
    exit 2
  }
  out="$PWD/dist/macos/$name.app"
  [[ ! -e "$out" ]] || { echo "Move the previous distribution app before rebuilding." >&2; exit 2; }
  slices=()
  for arch in arm64 x86_64; do
    # Swift Build places both architectures at the same path unless isolated.
    args=(-c release -j 4 --product "$target" --triple "$arch-apple-macosx14.0"
          --scratch-path "$PWD/.build/distribution-$arch" -debug-info-format none)
    swift build "${args[@]}" -Xswiftc -file-prefix-map -Xswiftc "$PWD=." -Xcc "-ffile-prefix-map=$PWD=."
    slices+=("$(swift build "${args[@]}" --show-bin-path)/$target")
  done
else
  swift build -c release -j 4 --product "$target"
  out="$PWD/build/$name.app"
fi
mkdir -p "$out/Contents/MacOS" "$out/Contents/Resources"
swift scripts/render-icons.swift
iconutil -c icns -o "$out/Contents/Resources/DeskGlide.icns" build/DeskGlide.iconset
binary="$out/Contents/MacOS/$target"
if [[ "$distribution" == 1 ]]; then
  xcrun lipo -create "${slices[@]}" -output "$binary"
  xcrun strip -S -x "$binary"
  case "$(xcrun lipo -archs "$binary")" in
    "arm64 x86_64"|"x86_64 arm64") ;;
    *) echo "Expected both Apple silicon and Intel code." >&2; exit 1 ;;
  esac
else
  cp ".build/release/$target" "$binary"
fi
cp LICENSE "$out/Contents/Resources/DeskGlide-LICENSE.txt"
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
if [[ "$distribution" == 1 ]]; then
  codesign --force --options runtime --timestamp --sign "$identity" "$out"
else
  codesign --force --sign "${identity:--}" --timestamp=none "$out"
fi
codesign --verify --strict "$out"
echo "$out"
