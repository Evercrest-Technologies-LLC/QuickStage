#!/bin/bash
# Puts a real window in full screen and checks what the island does, with the setting on and off.
set -euo pipefail
cd "$(dirname "$0")/.."
source app.env
mkdir -p build/shots
swiftc -o build/full-screen scripts/full-screen.swift
log=build/full-screen.log; bad=0
last() { grep -E "Island (visible|hidden)" "$log" | tail -1 | sed 's/.*Island //' || true; }
expect() { local now; now="$(last)"; case "$now" in $2*) echo "ok   $1: $now";; *) echo "FAIL $1: '$now'"; bad=1;; esac; }

for setting in true false; do
  defaults write "$BUNDLE_ID" fullScreen -bool $setting
  build/full-screen move 0.5 500
  ISLAND_DEMO=closed-playing "build/$APP_NAME.app/Contents/MacOS/$APP_NAME" 2>"$log" & app=$!
  sleep 2
  build/full-screen window 14 & window=$!
  sleep 5
  screencapture -x "build/shots/full-$setting-1.png"
  if [ $setting = true ]; then
    if [ -z "$(last)" ]; then echo "ok   on, it never hides"; else echo "FAIL on: $(last)"; bad=1; fi
  else
    expect "off, it hides" "hidden"
    build/full-screen move 0.2 0; sleep 1; screencapture -x "build/shots/full-$setting-2.png"
    expect "off, the top edge brings it out" "visible, closed"
    build/full-screen move 0.5 0; sleep 1.2; screencapture -x "build/shots/full-$setting-3.png"
    build/full-screen move 0.5 500; sleep 1.2; screencapture -x "build/shots/full-$setting-4.png"
    expect "off, leaving hides it" "hidden"
  fi
  wait $window
  sleep 2.5
  if [ $setting = false ]; then expect "back on the desktop" "visible"; fi
  kill $app; wait $app 2>/dev/null || true
done
defaults delete "$BUNDLE_ID" fullScreen
cat "$log"
exit $bad
