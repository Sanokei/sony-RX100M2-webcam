#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build dist
work=$(mktemp -d build/mac.XXXXXX)
stage="$work/volume"
app="$stage/Sony Webcam.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" "$work/Webcam.iconset"
cp macOS/Info.plist "$contents/"
cp LICENSE "$contents/Resources/"
plutil -lint "$contents/Info.plist"

xcrun swift macOS/Icon.swift "$work/Webcam.iconset"
iconutil -c icns "$work/Webcam.iconset" -o "$contents/Resources/Webcam.icns"
for arch in arm64 x86_64; do
    xcrun swiftc -O -target "$arch-apple-macos14.0" macOS/{App,Bridge,Video}.swift -o "$work/$arch"
done
binary="$contents/MacOS/SonyWebcam"
lipo -create "$work/arm64" "$work/x86_64" -output "$binary"
lipo -verify_arch arm64 x86_64 "$binary"
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
ln -s /Applications "$stage/Applications"
cp macOS/Start\ Here.txt "$stage/"
dmg="dist/SonyWebcam-Mac.dmg"
hdiutil create -ov -volname "Sony Webcam" -srcfolder "$stage" -format UDZO "$dmg"
hdiutil verify "$dmg"
shasum -a 256 "$dmg"
