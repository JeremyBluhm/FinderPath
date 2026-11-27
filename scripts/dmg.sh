#!/bin/bash
# Repeatable, dependency-free disk image: app plus the standard Applications shortcut.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="${1:-$PWD/build/FinderPath.app}"
[ -d "$APP" ] || { echo 'Build the app with scripts/build.sh first.' >&2; exit 1; }
codesign --verify --strict "$APP"
STAGING="$(mktemp -d "${TMPDIR:-/tmp}/finderpath-dmg.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
ditto "$APP" "$STAGING/FinderPath.app"
ln -s /Applications "$STAGING/Applications"
cp docs/INSTALL.txt "$STAGING/Read me first.txt"
mkdir -p build
hdiutil create -fs HFS+ -volname FinderPath -srcfolder "$STAGING" -format UDZO -ov build/FinderPath.dmg
hdiutil verify build/FinderPath.dmg
echo "$PWD/build/FinderPath.dmg"
