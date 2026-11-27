#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$PWD/build/FinderPath.app"
[ -d "$APP" ] || { echo 'Zuerst scripts/build.sh ausführen.' >&2; exit 1; }
codesign --verify --strict "$APP"
./scripts/dmg.sh "$APP"
ditto -c -k --sequesterRsrc --keepParent "$APP" build/FinderPath-macOS-arm64.zip
tar --uid 0 --gid 0 --uname root --gname wheel -czf build/FinderPath-source.tar.gz Package.swift Sources Tests Resources scripts docs README.md CHANGELOG.md LICENSE .gitignore .github
(cd build && shasum -a 256 FinderPath.dmg FinderPath-macOS-arm64.zip FinderPath-source.tar.gz > SHA256SUMS)
echo 'App, Quellarchiv und SHA256SUMS liegen unter build/.'
