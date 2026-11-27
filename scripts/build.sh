#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIGURATION="${FINDERPATH_CONFIGURATION:-release}"
swift build -c "$CONFIGURATION"
APP="$PWD/build/FinderPath.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/$CONFIGURATION/FinderPath" "$APP/Contents/MacOS/FinderPath"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ ! -f Resources/AppIcon.icns ]; then swift scripts/icon.swift; fi
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
if [ "${FINDERPATH_SIGN_IDENTITY+x}" = x ]; then
  IDENTITY="$FINDERPATH_SIGN_IDENTITY"
else
  IDENTITY="$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID Application/ {print $2; exit}')"
  IDENTITY="${IDENTITY:--}"
fi
SIGN_ARGS=(--force --sign "$IDENTITY" --identifier de.local.FinderPath)
if [ "${FINDERPATH_DEBUG_SIGNING:-0}" = 1 ]; then
  SIGN_ARGS+=(--entitlements Resources/Debug.entitlements)
else
  SIGN_ARGS+=(--entitlements Resources/Release.entitlements)
fi
codesign "${SIGN_ARGS[@]}" "$APP"
codesign --verify --strict "$APP"
echo "$APP"
