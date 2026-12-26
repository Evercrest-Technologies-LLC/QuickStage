#!/bin/bash
# Takes a picture of every state into build/shots, using sample content.
set -euo pipefail
cd "$(dirname "$0")/.."
source app.env
mkdir -p build/shots
shot() { # scene, wall, seconds
  ISLAND_DEMO=$1 ISLAND_WALL=$2 "build/$APP_NAME.app/Contents/MacOS/$APP_NAME" & local pid=$!
  sleep "${3:-2.5}"
  kill -0 $pid
  screencapture -x "build/shots/$2-$1.png"
  kill $pid; wait $pid 2>/dev/null || true
}
for s in closed closed-playing ride clock playing clipboard undo battery settings-general settings-island settings-alerts settings-history settings-privacy \
  alert-power alert-low alert-airpods alert-alarm alert-ride alert-trash alert-quit alert-hidden copy-text copy-link copy-color copy-photo copy-file; do shot $s blue; done
for s in playing clipboard battery alert-quit; do shot $s light; shot $s warm; done
