#!/bin/bash
# Builds dist/BuzzMaster.app for Apple and Intel Macs, plus a zip to pass on.
# Needs only Apple's Command Line Tools: xcode-select --install
set -euo pipefail
cd "$(dirname "$0")"

programs=()
for cpu in arm64 x86_64; do
  options=(-c release --product BuzzMaster --triple "$cpu-apple-macosx13.0" --scratch-path ".build/$cpu")
  swift build "${options[@]}"
  programs+=("$(swift build "${options[@]}" --show-bin-path)/BuzzMaster")
done

app=dist/BuzzMaster.app
rm -rf dist
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" dist/AppIcon.iconset
lipo -create "${programs[@]}" -output "$app/Contents/MacOS/BuzzMaster"
cp Support/Info.plist "$app/Contents/Info.plist"
for size in 16 32 128 256 512; do
  sips -z $size $size Support/AppIcon.png --out "dist/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) Support/AppIcon.png --out "dist/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns dist/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
rm -rf dist/AppIcon.iconset

# Signed for this Mac only. Other Macs ask once, until there is an Apple Developer ID.
codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" dist/BuzzMaster.zip
echo "Ready: $app"
