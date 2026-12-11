#!/bin/sh
# Builds build/DeskNotch.app (ad-hoc signed, runs on this Mac).
set -e
cd "$(dirname "$0")"
swift build -c release
.build/release/DeskNotch --selftest
APP=build/DeskNotch.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/DeskNotch "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "built $APP"
