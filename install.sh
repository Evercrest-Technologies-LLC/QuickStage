#!/bin/bash
# Installs or updates QuickStage:
#   curl -fsSL https://raw.githubusercontent.com/Evercrest-Technologies-LLC/Evercrest-Island/main/install.sh | bash
# It downloads the newest release from GitHub, puts the app in Applications and opens it.
# To remove it later, quit the app and drag it to the Trash.
set -euo pipefail

main() {
  local name="QuickStage" repo="${QUICKSTAGE_REPO:-Evercrest-Technologies-LLC/Evercrest-Island}" folder="/Applications" work
  fail() { echo "$1" >&2; exit 1; }

  [ "$(uname)" = "Darwin" ] || fail "$name is a Mac app."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || fail "$name needs macOS 14 or later."

  if [ ! -w "$folder" ]; then folder="$HOME/Applications"; mkdir -p "$folder"; fi
  work="$(mktemp -d)"
  trap "rm -rf '$work'" EXIT

  echo "Downloading $name..."
  curl -fL --progress-bar "https://github.com/$repo/releases/latest/download/$name.zip" -o "$work/$name.zip" || fail "The download did not work. Check your connection and try again."
  ditto -xk "$work/$name.zip" "$work"
  codesign --verify --deep --strict "$work/$name.app" || fail "The download is damaged. Try again."

  # Quit the running copy, then swap it. The old one stays until the new one is in place.
  pkill -x "$name" 2>/dev/null && sleep 1 || true
  if [ -d "$folder/$name.app" ]; then mv "$folder/$name.app" "$work/old.app"; fi
  if ! mv "$work/$name.app" "$folder/"; then
    if [ -d "$work/old.app" ]; then mv "$work/old.app" "$folder/$name.app"; fi
    fail "Could not write to $folder."
  fi
  open "$folder/$name.app"
  echo "$name is installed in $folder. Rest the pointer on the notch to open it."
}
main
