#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$PWD/build/FinderPath.app"
DEST="${1:-/Applications}/FinderPath.app"
STAGING="${DEST%.app}.installing.app"
[ -d "$APP" ] || { echo 'Bitte zuerst scripts/build.sh ausführen.' >&2; exit 1; }
codesign --verify --strict "$APP"
if [ -e "$DEST" ]; then
  [ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$DEST/Contents/Info.plist")" = de.local.FinderPath ] || { echo 'Am Ziel liegt eine fremde App.' >&2; exit 1; }
  "$APP/Contents/MacOS/FinderPath" --quit-running
fi
[ ! -e "$STAGING" ] || { echo "Temporäres Ziel existiert bereits: $STAGING" >&2; exit 1; }
ditto "$APP" "$STAGING"
codesign --verify --strict "$STAGING"
BACKUP=""
if [ -e "$DEST" ]; then
  mkdir -p "$PWD/build/previous-installation"
  BACKUP="$PWD/build/previous-installation/FinderPath-$(date +%Y%m%d-%H%M%S).app"
  mv "$DEST" "$BACKUP"
fi
if ! mv "$STAGING" "$DEST"; then
  if [ -n "$BACKUP" ]; then mv "$BACKUP" "$DEST"; fi
  exit 1
fi
open "$DEST"
echo "Installiert: $DEST"
