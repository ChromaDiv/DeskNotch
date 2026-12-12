#!/bin/sh
# Builds build/DeskNotch.app, a universal app (Apple silicon and Intel), ad-hoc signed; runs the self-test first.
# ./build-app.sh --zip also makes build/DeskNotch-mac.zip, the file attached to each GitHub release.
set -e
cd "$(dirname "$0")"
swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/DeskNotch"
"$BIN" --selftest
APP=build/DeskNotch.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP/Contents/Resources/"
# The now-playing reader for apps other than Music and Spotify (see helper/nowplaying.m).
clang -dynamiclib -fobjc-arc -O2 -arch arm64 -arch x86_64 -mmacosx-version-min=14.0 -framework Foundation helper/nowplaying.m -o "$APP/Contents/Resources/nowplaying.dylib"
codesign --force --sign - "$APP"
echo "built $APP"
if [ "$1" = "--zip" ]; then
  rm -f build/DeskNotch-mac.zip
  ditto -c -k --keepParent "$APP" build/DeskNotch-mac.zip
  echo "zipped build/DeskNotch-mac.zip"
fi
