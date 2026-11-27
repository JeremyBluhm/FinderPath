#!/bin/bash
set -euo pipefail
APP="/Applications/FinderPath.app"
PURGE=""
for argument in "$@"; do
  if [ "$argument" = --purge-settings ]; then PURGE=--purge-settings; else APP="$argument"; fi
done
[ -d "$APP" ] && [ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Contents/Info.plist")" = de.local.FinderPath ] || { echo 'Keine FinderPath-Installation an diesem Pfad.' >&2; exit 1; }
"$APP/Contents/MacOS/FinderPath" --quit-running
if [ -n "$PURGE" ]; then
  "$APP/Contents/MacOS/FinderPath" --uninstall --purge-settings
else
  "$APP/Contents/MacOS/FinderPath" --uninstall
fi
