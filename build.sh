#!/bin/bash
set -euo pipefail

source_dir="$(cd "$(dirname "$0")" && pwd)"
build_dir="${1:-$source_dir/build}"
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$source_dir/Info.plist")"
archive="$build_dir/iPhone-Location-$version.zip"
stage="$(/usr/bin/mktemp -d "${TMPDIR:-/private/tmp}/usb-location.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
staged_app="$stage/iPhone 定位.app"
mkdir -p "$staged_app/Contents/MacOS" "$staged_app/Contents/Resources" "$stage/module-cache" "$build_dir"

arch="$(uname -m)"
/usr/bin/xcrun swiftc -swift-version 6 -O -target "$arch-apple-macos26.0" \
    -sdk "$(/usr/bin/xcrun --sdk macosx --show-sdk-path)" \
    -module-cache-path "$stage/module-cache" \
    "$source_dir"/Sources/*.swift -o "$staged_app/Contents/MacOS/USBLocation"
/usr/bin/xcrun swift -module-cache-path "$stage/module-cache" \
    "$source_dir/Artwork/DrawAppIcon.swift" "$stage/AppIcon.iconset"
/usr/bin/iconutil -c icns "$stage/AppIcon.iconset" -o "$staged_app/Contents/Resources/AppIcon.icns"
cp -X "$source_dir/Info.plist" "$staged_app/Contents/Info.plist"
/usr/bin/codesign --force --sign - "$staged_app"
/usr/bin/codesign --verify --strict "$staged_app"
/usr/bin/ditto -c -k --norsrc --keepParent "$staged_app" "$archive"
cp -X "$stage/AppIcon.iconset/icon_512x512@2x.png" "$build_dir/iPhone-Location-Logo.png"
printf '%s\n' "$archive"
