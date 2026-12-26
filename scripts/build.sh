#!/bin/bash
# Builds the app into build/, for Apple silicon and Intel. Needs Xcode 26 and cmake.
set -euo pipefail
cd "$(dirname "$0")/.."
source app.env
APP="build/$APP_NAME.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# The media helper, pinned to one reviewed commit.
ADAPTER=.build/mediaremote-adapter
ADAPTER_COMMIT=14eed9389241d06e29f7326c19e9ebc6ec8a5f36
if [ ! -d "$ADAPTER/.git" ]; then git clone -q https://github.com/ungive/mediaremote-adapter "$ADAPTER"; fi
git -C "$ADAPTER" checkout -q "$ADAPTER_COMMIT"
cmake -S "$ADAPTER" -B "$ADAPTER/build" -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build "$ADAPTER/build" >/dev/null
cp "$ADAPTER/bin/mediaremote-adapter.pl" "$APP/Contents/Resources/"
cp -R "$ADAPTER/build/MediaRemoteAdapter.framework" "$APP/Contents/Resources/"

for arch in arm64 x86_64; do swift build -c release --triple "$arch-apple-macosx14.0"; done
lipo -create .build/arm64-apple-macosx/release/Island .build/x86_64-apple-macosx/release/Island -output "$APP/Contents/MacOS/$APP_NAME"
strip -STx "$APP/Contents/MacOS/$APP_NAME"

swift scripts/icon.swift build/icon.png
mkdir build/AppIcon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon.png --out "build/AppIcon.iconset/icon_${s}x$s.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) build/icon.png --out "build/AppIcon.iconset/icon_${s}x$s@2x.png" >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

sed -e "s|@APP_NAME@|$APP_NAME|" -e "s|@BUNDLE_ID@|$BUNDLE_ID|" -e "s|@VERSION@|$VERSION|" -e "s|@REPO@|$REPO|" assets/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"
cp LICENSE THIRD-PARTY.md "$APP/Contents/Resources/"

codesign --force --sign - "$APP/Contents/Resources/MediaRemoteAdapter.framework"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
ditto -c -k --keepParent "$APP" "build/$APP_NAME.zip"
echo "Built $APP and build/$APP_NAME.zip"
