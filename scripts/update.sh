#!/bin/bash
# Installs this build as an old version and checks that it updates itself to the newest release.
# It replaces the copy in Applications, so it only runs on GitHub's Macs.
set -euo pipefail
[ "${CI:-}" = true ] || { echo "Only for CI."; exit 1; }
cd "$(dirname "$0")/.."
source app.env
app="/Applications/$APP_NAME.app"
version() { plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist"; }
rm -rf "$app"
ditto "build/$APP_NAME.app" "$app"
plutil -replace CFBundleShortVersionString -string 0.0.1 "$app/Contents/Info.plist"
codesign --force --sign - "$app"
open "$app"
sleep 3
old=$(pgrep -x "$APP_NAME")
for _ in $(seq 1 30); do sleep 3; if [ "$(version)" != 0.0.1 ]; then break; fi; done
sleep 4
echo "Now $(version), running as $(pgrep -x "$APP_NAME" || echo nothing), was $old"
[ "$(version)" != 0.0.1 ]
new=$(pgrep -x "$APP_NAME")
[ "$new" != "$old" ]
codesign --verify --deep --strict "$app"
pkill -x "$APP_NAME"
